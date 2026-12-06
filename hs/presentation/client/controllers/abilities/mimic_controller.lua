HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.abilities = HS.cli.abilities or {}

local C = HS.cli.abilities

local PRESS_ANIM_SECONDS = 0.16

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
	if vm.me.out == true then
		return false
	end
	local team = tonumber(vm.me.team) or 0
	if team ~= HS.const.TEAM_HIDERS and team ~= HS.const.TEAM_SEEKERS then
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
	C._mimicCamera = C._mimicCamera or { active = false }
	local cam = C._mimicCamera
	local active = isLocalMimicActive(vm, now)

	if active then
		-- RequestThirdPerson is a per-frame override (arg is transition boolean);
		-- simply stop calling it on exit to restore the player's normal camera.
		if type(RequestThirdPerson) == "function" then
			RequestThirdPerson(true)
		end
		if type(SetPlayerCameraOffsetTransform) == "function" then
			SetPlayerCameraOffsetTransform(Transform(Vec(0, 1.0, 3.4), Quat()), true)
		end
	elseif cam.active == true then
		if type(SetPlayerCameraOffsetTransform) == "function" then
			SetPlayerCameraOffsetTransform(Transform(Vec(0, 0, 0), Quat()), false)
		end
	end

	cam.active = active
end

--- @return nil
local function cleanupMimicClient()
	clearMimicSelection()
	if C._mimicCamera and C._mimicCamera.active == true then
		if type(SetPlayerCameraOffsetTransform) == "function" then
			SetPlayerCameraOffsetTransform(Transform(Vec(0, 0, 0), Quat()), false)
		end
		C._mimicCamera.active = false
	end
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
	if pid <= 0 or (type(IsPlayerValid) == "function" and not IsPlayerValid(pid)) then
		return 0
	end
	if type(GetPlayerPickBody) == "function" then
		local body = tonumber(GetPlayerPickBody(pid)) or 0
		if body > 0 then
			return body
		end
	end
	if type(GetPlayerPickShape) == "function" and type(GetShapeBody) == "function" then
		local sid = tonumber(GetPlayerPickShape(pid)) or 0
		if sid > 0 and (type(IsHandleValid) ~= "function" or IsHandleValid(sid)) then
			local bid = tonumber(GetShapeBody(sid)) or 0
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
	if type(IsHandleValid) == "function" and not IsHandleValid(bodyId) then return end

	local r, g, b = 1.0, 0.34, 0.34
	if valid == true then
		r, g, b = 0.32, 1.0, 0.42
	end

	local t = (HS.engine and HS.engine.now and HS.engine.now()) or 0
	local pulse = 0.5 + 0.5 * math.sin(t * 7.5)
	local hlAmount = valid and (0.22 + 0.18 * pulse) or 0.18
	local olAlpha = valid and (0.70 + 0.30 * pulse) or 0.85

	-- Subtle holographic scan motes around a valid hovered prop (rate-limited).
	if valid == true and type(GetBodyBounds) == "function" and type(SpawnParticle) == "function" then
		local sel = ensureMimicSelection()
		if (t - (tonumber(sel._lastScanAt) or -999)) >= 0.08 then
			sel._lastScanAt = t
			local mn, mx = GetBodyBounds(bodyId)
			if type(mn) == "table" and type(mx) == "table" then
				ParticleReset()
				ParticleType("plain")
				ParticleTile(4)
				ParticleColor(0.55, 1.0, 0.65, 0.25, 0.90, 0.40)
				ParticleRadius(0.032, 0.006, "easeout")
				ParticleAlpha(0.80, 0.0, "linear")
				ParticleEmissive(3.5, 0.0, "easeout")
				ParticleGravity(0.6)
				ParticleDrag(0.35)
				ParticleCollide(0)

				local x0, y0, z0 = tonumber(mn[1]) or 0, tonumber(mn[2]) or 0, tonumber(mn[3]) or 0
				local x1, y1, z1 = tonumber(mx[1]) or 0, tonumber(mx[2]) or 0, tonumber(mx[3]) or 0
				for _i = 1, 3 do
					local px = x0 + math.random() * (x1 - x0)
					local py = y0 + math.random() * (y1 - y0)
					local pz = z0 + math.random() * (z1 - z0)
					SpawnParticle(Vec(px, py, pz), Vec(0, 0.45 + math.random() * 0.4, 0), 0.30)
				end
			end
		end
	end

	if type(DrawBodyHighlight) == "function" then
		DrawBodyHighlight(bodyId, hlAmount)
	end
	if type(DrawBodyOutline) == "function" then
		DrawBodyOutline(bodyId, r, g, b, olAlpha)
		return
	end

	if type(GetBodyShapes) == "function" and type(DrawShapeOutline) == "function" then
		local shapes = GetBodyShapes(bodyId)
		if type(shapes) == "table" then
			for i = 1, #shapes do
				local sid = tonumber(shapes[i]) or 0
				if sid > 0 and (type(IsHandleValid) ~= "function" or IsHandleValid(sid)) then
					if type(DrawShapeHighlight) == "function" then
						DrawShapeHighlight(sid, hlAmount)
					end
					DrawShapeOutline(sid, r, g, b, olAlpha)
				end
			end
		end
	end
end

--- @param vm table The match view model
--- @param def table The mimic ability definition
--- @param cd number Cooldown time remaining
--- @param armed boolean Whether the ability is currently armed
--- @param now number The current timestamp
--- @param resolvedKeyName string|nil The resolved slot input key name from abilities controller
--- @return boolean True if the input was handled by mimic logic
local function handleMimicAbilityInput(vm, def, cd, armed, now, resolvedKeyName)
	local sel = ensureMimicSelection()
	local keyName = tostring(resolvedKeyName or def.key or "abilitySlot3")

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

HS.cli.mimic = HS.cli.mimic or {}
HS.cli.mimic.cleanup = cleanupMimicClient
