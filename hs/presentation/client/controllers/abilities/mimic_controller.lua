HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.abilities = HS.cli.abilities or {}

local C = HS.cli.abilities

local SIDEBAR_SLOT_COUNT = 5
local SLOT_FALLBACK_KEYS = {
	[3] = "abilitySlot3",
	[4] = "abilitySlot4",
	[5] = "abilitySlot5",
}
local PRESS_ANIM_SECONDS = 0.16

--- @param def table|nil The ability definition
--- @param slot number|nil The override slot index
--- @return string The input key name for triggering the ability
local function abilityInputKey(def, slot)
	slot = tonumber(slot) or math.floor(tonumber(def and (def.slot or (def.ui and def.ui.slot))) or 0)
	if slot >= 3 and slot <= SIDEBAR_SLOT_COUNT then
		return SLOT_FALLBACK_KEYS[slot] or ""
	end
	local key = tostring(def and def.key or "")
	if key ~= "" then
		return key
	end
	return SLOT_FALLBACK_KEYS[slot] or ""
end

--- @param abilityId string The ability identifier
--- @param now number|nil The current timestamp
--- @return nil
local function beginPressAnim(abilityId, now)
	abilityId = tostring(abilityId or "")
	if abilityId == "" then return end
	now = tonumber(now) or HS.engine.now()
	C._pressAnims = C._pressAnims or {}
	C._pressAnims[abilityId] = {
		startedAt = now,
		untilAt = now + PRESS_ANIM_SECONDS,
	}
end

--- @return string The mimic prop ability identifier
local function mimicAbilityId()
	return (HS.abilities and HS.abilities.ids and HS.abilities.ids.mimicProp) or "mimic_prop"
end

--- @param reason string The mimic failure reason
--- @return string The localization key for the toast message
local function mimicToastKey(reason)
	if HS.contracts and HS.contracts.abilityErrors and HS.contracts.abilityErrors.mimicToastKey then
		return HS.contracts.abilityErrors.mimicToastKey(reason)
	end
	return "hs.toast.mimicUnavailable"
end

--- @return table The mimic selection state, initialized if needed
local function ensureMimicSelection()
	C._mimicSelection = C._mimicSelection or {
		active = false,
		hoverBodyId = 0,
		bodyId = 0,
		valid = false,
		reason = "no_pick",
		keyName = "",
		lastInvalidToastAt = -999,
	}
	return C._mimicSelection
end

--- @return nil
local function clearMimicSelection()
	local s = ensureMimicSelection()
	s.active = false
	s.hoverBodyId = 0
	s.bodyId = 0
	s.valid = false
	s.reason = "no_pick"
	s.keyName = ""
end

--- @param vm table|nil The match view model
--- @param now number|nil The current timestamp
--- @return boolean True if the local player has an active mimic ability
local function isLocalMimicActive(vm, now)
	if not vm or not vm.me or not vm.abilities then
		return false
	end
	if vm.me.team ~= HS.const.TEAM_HIDERS or vm.me.out == true then
		return false
	end
	local ab = vm.abilities[mimicAbilityId()]
	local untilAt = tonumber(ab and ab.armedUntil) or 0
	return untilAt > (tonumber(now) or HS.engine.now())
end

--- @param vm table|nil The match view model
--- @param now number|nil The current timestamp
--- @return nil
local function updateMimicCamera(vm, now)
	C._mimicCamera = C._mimicCamera or {
		active = false,
		prevThirdPersonKnown = false,
		prevThirdPerson = false,
	}
	local cam = C._mimicCamera
	local active = isLocalMimicActive(vm, now)

	if active then
		if cam.active ~= true and type(GetBool) == "function" then
			local ok, v = pcall(GetBool, "game.thirdperson")
			cam.prevThirdPersonKnown = ok
			cam.prevThirdPerson = ok and v == true
		end
		if type(RequestThirdPerson) == "function" then
			pcall(RequestThirdPerson, true)
		end
		if type(SetPlayerCameraOffsetTransform) == "function" then
			local off = Transform(Vec(0, 1.0, 3.4), Quat())
			local ok = pcall(SetPlayerCameraOffsetTransform, off, true)
			if not ok then
				pcall(SetPlayerCameraOffsetTransform, off)
			end
		end
	elseif cam.active == true then
		if type(RequestThirdPerson) == "function" then
			local desired = cam.prevThirdPersonKnown and cam.prevThirdPerson == true
			pcall(RequestThirdPerson, desired)
		end
		if type(SetPlayerCameraOffsetTransform) == "function" then
			local reset = Transform(Vec(0, 0, 0), Quat())
			local ok = pcall(SetPlayerCameraOffsetTransform, reset, false)
			if not ok then
				pcall(SetPlayerCameraOffsetTransform, reset)
			end
		end
	end

	cam.active = active
end

--- @param key string The toast localization key
--- @param seconds number|nil The display duration in seconds
--- @return nil
local function showToastKey(key, seconds)
	if not (HS.cli and HS.cli.toast and HS.cli.toast.show) then
		return
	end
	HS.cli.toast.show({ key = tostring(key or "") }, tonumber(seconds) or 1.2)
end

--- @param localPlayerId number The local player's ID
--- @return number The body ID under the player's crosshair, or 0
local function pickMimicBody(localPlayerId)
	local pid = tonumber(localPlayerId) or 0
	if pid <= 0 then
		return 0
	end
	local body = 0
	if type(GetPlayerPickBody) == "function" then
		local ok, v = pcall(GetPlayerPickBody, pid)
		body = ok and (tonumber(v) or 0) or 0
	end
	if body > 0 then
		return body
	end
	if type(GetPlayerPickShape) == "function" and type(GetShapeBody) == "function" then
		local okS, sid = pcall(GetPlayerPickShape, pid)
		sid = okS and (tonumber(sid) or 0) or 0
		if sid > 0 then
			local okB, bid = pcall(GetShapeBody, sid)
			bid = okB and (tonumber(bid) or 0) or 0
			if bid > 0 then
				return bid
			end
		end
	end
	return 0
end

--- @param bodyId number The body ID to validate
--- @param playerId number The player attempting to mimic
--- @return boolean, string Whether the body is valid and the failure reason
local function validateMimicBody(bodyId, playerId)
	bodyId = tonumber(bodyId) or 0
	playerId = tonumber(playerId) or 0
	if bodyId <= 0 then
		return false, "no_pick"
	end
	if HS.infra and HS.infra.mimic and HS.infra.mimic.validateBody then
		local ok, data = HS.infra.mimic.validateBody(nil, playerId, bodyId)
		if ok == true then
			return true, ""
		end
		return false, tostring(data and data.reason or "invalid")
	end
	return true, ""
end

--- @param bodyId number The body ID to highlight
--- @param valid boolean Whether the body is a valid mimic target
--- @return nil
local function drawMimicHighlight(bodyId, valid)
	bodyId = tonumber(bodyId) or 0
	if bodyId <= 0 then return end

	local r, g, b = 1.0, 0.34, 0.34
	if valid == true then
		r, g, b = 0.32, 1.0, 0.42
	end

	if type(DrawBodyHighlight) == "function" then
		pcall(DrawBodyHighlight, bodyId, r, g, b, 0.35)
	end
	if type(DrawBodyOutline) == "function" then
		pcall(DrawBodyOutline, bodyId, r, g, b, 1.0)
		return
	end

	if type(GetBodyShapes) == "function" and type(DrawShapeOutline) == "function" then
		local ok, shapes = pcall(GetBodyShapes, bodyId)
		if ok and type(shapes) == "table" then
			for i = 1, #shapes do
				if type(DrawShapeHighlight) == "function" then
					pcall(DrawShapeHighlight, tonumber(shapes[i]) or 0, r, g, b, 0.35)
				end
				pcall(DrawShapeOutline, tonumber(shapes[i]) or 0, r, g, b, 1.0)
			end
		end
	end
end

--- @param vm table The match view model
--- @param def table The mimic ability definition
--- @param cd number Cooldown time remaining
--- @param armed boolean Whether the ability is currently armed
--- @param now number The current timestamp
--- @return boolean True if the input was handled by mimic logic
local function handleMimicAbilityInput(vm, def, cd, armed, now)
	local sel = ensureMimicSelection()
	local keyName = abilityInputKey(def)

	if keyName ~= "" and HS.input and HS.input.keyPressed and HS.input.keyPressed(keyName) then
		beginPressAnim(def.id, now)
		if not sel.active then
			if cd <= 0 and not armed then
				sel.active = true
				sel.keyName = keyName
			end
			return true
		end

		if sel.valid and sel.bodyId > 0 then
			if HS.app and HS.app.commands and HS.app.commands.ability then
				if HS.app.commands.ability(def.id, "use", vm.me.id, nil, {
					mimicBodyId = sel.bodyId,
					mimicReason = "",
				}) then
					clearMimicSelection()
				end
			end
		else
			local t = tonumber(now) or HS.engine.now()
			if (t - (tonumber(sel.lastInvalidToastAt) or -999)) > 0.35 then
				sel.lastInvalidToastAt = t
				showToastKey(mimicToastKey(sel.reason), 1.25)
			end
			clearMimicSelection()
		end
		return true
	end

	if not sel.active then
		return false
	end

	local bodyId = pickMimicBody(vm and vm.me and vm.me.id)
	local valid, reason = validateMimicBody(bodyId, vm and vm.me and vm.me.id)
	sel.hoverBodyId = bodyId
	sel.bodyId = valid and bodyId or 0
	sel.valid = valid == true
	sel.reason = valid and "" or tostring(reason or "invalid")

	return true
end

-- Expose mimic helpers to the abilities controller via the module table.
C._mimic = {
	mimicAbilityId = mimicAbilityId,
	mimicToastKey = mimicToastKey,
	ensureMimicSelection = ensureMimicSelection,
	clearMimicSelection = clearMimicSelection,
	updateMimicCamera = updateMimicCamera,
	handleMimicAbilityInput = handleMimicAbilityInput,
	drawMimicHighlight = drawMimicHighlight,
}
