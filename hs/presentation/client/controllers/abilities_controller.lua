HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.abilities = HS.cli.abilities or {}

local C = HS.cli.abilities

C.impl = C.impl or {}
C.fx = C.fx or {}

local SIDEBAR_SLOT_COUNT = 5
local SLOT_KEYS = {
	[1] = "abilityDash",
	[2] = "abilitySuperjump",
	[3] = "abilitySlot3",
	[4] = "abilitySlot4",
	[5] = "abilitySlot5",
}
local PRESS_ANIM_SECONDS = 0.16
local PRESS_ANIM_IN_FRACTION = 0.35

--- @param v number The value to clamp
--- @param a number The minimum bound
--- @param b number The maximum bound
--- @return number The clamped value
local function clamp(v, a, b)
	local n = tonumber(v) or 0
	if HS.util and HS.util.math and HS.util.math.clamp then
		return HS.util.math.clamp(n, a, b)
	end
	if HS.util and HS.util.clamp then
		return HS.util.clamp(n, a, b)
	end
	if n < a then return a end
	if n > b then return b end
	return n
end

--- @param t table The table to clear all keys from
--- @return nil
local function clearTable(t)
	for k in pairs(t) do
		t[k] = nil
	end
end

--- @summary Register an ability implementation by ID.
--- @param abilityId string The unique ability identifier
--- @param impl table The ability implementation table with vfx/startFx/tickFx methods
--- @return boolean True if registration succeeded
function C.register(abilityId, impl)
	abilityId = tostring(abilityId or "")
	if abilityId == "" then return false end
	if type(impl) ~= "table" then return false end
	C.impl[abilityId] = impl
	return true
end

if type(C._pendingImpl) == "table" then
	local pending = C._pendingImpl
	C._pendingImpl = nil
	for i = 1, #pending do
		local it = pending[i]
		if type(it) == "table" then
			C.register(it.id, it.impl)
		end
	end
end

--- @summary Lighten a team color for particle rendering.
--- @param c table|nil The RGBA color table to lighten
--- @return number, number, number The lightened r, g, b components
function C.fx.lightenColor(c)
	if type(c) ~= "table" then
		return 0.85, 0.85, 0.95
	end
	local r = clamp((c[1] or 1) * 0.35 + 0.65, 0, 1)
	local g = clamp((c[2] or 1) * 0.35 + 0.65, 0, 1)
	local b = clamp((c[3] or 1) * 0.35 + 0.65, 0, 1)
	return r, g, b
end

--- @summary Check if a world position is within VFX rendering range of the local player.
--- @param pos table The world position to test
--- @return boolean True if the position is close enough to render VFX
function C.fx.vfxInRange(pos)
	local localId = HS.engine.localPlayerId()
	if type(pos) ~= "table" then return true end
	if localId == 0 then return true end
	if HS.engine and HS.engine.isPlayerValid and not HS.engine.isPlayerValid(localId) then return true end
	local tr = GetPlayerTransform(localId)
	local localPos = (type(tr) == "table") and tr.pos or nil
	if type(localPos) ~= "table" then return true end
	local ok, dist = pcall(HS.util.vecDist, pos, localPos)
	if not ok then return true end
	return (tonumber(dist) or 0) <= 120.0
end

--- @param phase string The current game phase
--- @return boolean True if the phase is hiding or seeking
local function isActivePhase(phase)
	return phase == HS.const.PHASE_HIDING or phase == HS.const.PHASE_SEEKING
end

--- @param vm table|nil The match view model
--- @return boolean True if the local player is alive and on a team
local function isLocalActivePlayer(vm)
	if not vm or not vm.me then return false end
	if vm.me.out == true or vm.me.spectating == true then return false end
	return vm.me.team == HS.const.TEAM_HIDERS or vm.me.team == HS.const.TEAM_SEEKERS
end

--- @param vm table|nil The match view model
--- @param def table|nil The ability definition
--- @return boolean True if the ability is blocked by global hiderAbilitiesEnabled setting
local function isBlockedByGlobalSetting(vm, def)
	if not def or not vm or not vm.settings then return false end
	local defTeam = tonumber(def.team) or 0
	if defTeam ~= HS.const.TEAM_HIDERS then return false end
	return vm.settings.hiderAbilitiesEnabled == false
end

--- @param vm table|nil The match view model
--- @param def table|nil The ability definition
--- @return boolean True if the ability belongs to the local player's team
local function isAbilityForPlayer(vm, def)
	if not def or not vm or not vm.me then return false end
	local playerTeam = tonumber(vm.me.team) or 0
	-- Check admin config team override first.
	local cfg = vm.settings and vm.settings.abilitiesConfig
	local abCfg = type(cfg) == "table" and type(cfg.perAbility) == "table"
		and cfg.perAbility[tostring(def.id or "")] or nil
	if type(abCfg) == "table" and abCfg.team ~= nil then
		local AC = HS.abilities_config
		if AC and AC.teamAllowed then
			return AC.teamAllowed(abCfg.team, playerTeam)
		end
	end
	-- Fallback to definition team.
	local defTeam = tonumber(def.team) or 0
	if defTeam == playerTeam then return true end
	-- TEAM_BOTH (3) in admin config allows either team, but def.team is always
	-- a single team constant, so no match means not for this player.
	return false
end

--- @param vm table|nil The match view model
--- @param def table|nil The ability definition
--- @return boolean True if the ability is disabled by the admin abilities config
local function isAbilityAdminDisabled(vm, def)
	if not def or not vm then return false end
	local cfg = vm.settings and vm.settings.abilitiesConfig
	if type(cfg) ~= "table" or type(cfg.perAbility) ~= "table" then return false end
	local abCfg = cfg.perAbility[tostring(def.id or "")]
	if type(abCfg) ~= "table" then return false end
	if abCfg.enabled == false then return true end
	local AC = HS.abilities_config
	if AC and AC.teamAllowed and abCfg.team ~= nil then
		local playerTeam = tonumber(vm.me and vm.me.team) or 0
		if not AC.teamAllowed(abCfg.team, playerTeam) then return true end
	end
	return false
end

--- @param vm table|nil The match view model
--- @param def table|nil The ability definition
--- @return table|nil The ability state from the view model
local function abilityVm(vm, def)
	if not vm or not def or not vm.abilities then return nil end
	return vm.abilities[def.id]
end

--- @param def table|nil The ability definition
--- @return number The UI slot index for this ability
local function abilitySlot(def)
	return math.floor(tonumber(def and (def.slot or (def.ui and def.ui.slot))) or 0)
end

--- @param def table|nil The ability definition
--- @param slot number|nil The override slot index
--- @return string The input key name for triggering the ability
local function abilityInputKey(def, slot)
	slot = tonumber(slot) or abilitySlot(def)
	if slot >= 1 and slot <= SIDEBAR_SLOT_COUNT and SLOT_KEYS[slot] then
		return SLOT_KEYS[slot]
	end
	local key = tostring(def and def.key or "")
	if key ~= "" then
		return key
	end
	return ""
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

--- @param abilityId string The ability identifier
--- @param now number|nil The current timestamp
--- @return number The current press animation amount (0 to 1)
local function pressAnimAmount(abilityId, now)
	abilityId = tostring(abilityId or "")
	if abilityId == "" then return 0 end
	local anims = C._pressAnims
	if type(anims) ~= "table" then return 0 end
	local rec = anims[abilityId]
	if type(rec) ~= "table" then return 0 end

	now = tonumber(now) or HS.engine.now()
	local t0 = tonumber(rec.startedAt) or 0
	local t1 = tonumber(rec.untilAt) or 0
	if t1 <= t0 or now >= t1 then
		anims[abilityId] = nil
		return 0
	end

	local p = clamp((now - t0) / (t1 - t0), 0, 1)
	if p <= PRESS_ANIM_IN_FRACTION then
		return clamp(p / PRESS_ANIM_IN_FRACTION, 0, 1)
	end

	local outSpan = math.max(0.0001, 1.0 - PRESS_ANIM_IN_FRACTION)
	return clamp(1.0 - ((p - PRESS_ANIM_IN_FRACTION) / outSpan), 0, 1)
end

--- @param abilityId string The ability identifier
--- @param now number|nil The current timestamp
--- @return number The predicted armed-until timestamp, or 0
local function getPredictedArmedUntil(abilityId, now)
	abilityId = tostring(abilityId or "")
	local map = C._predictedArmedUntil
	if abilityId == "" or type(map) ~= "table" then
		return 0
	end
	local untilAt = tonumber(map[abilityId]) or 0
	now = tonumber(now) or HS.engine.now()
	if untilAt > 0 and now >= untilAt then
		map[abilityId] = nil
		return 0
	end
	return untilAt
end

--- @param def table|nil The ability definition with trigger and cfg
--- @param now number|nil The current timestamp
--- @return nil
local function setPredictedArmed(def, now)
	if type(def) ~= "table" then return end
	if type(def.trigger) ~= "table" then return end
	local event = tostring(def.trigger.event or "")
	if event == "" then return end
	local armSeconds = tonumber(def.cfg and def.cfg.armSeconds) or 0
	if armSeconds <= 0 then return end
	now = tonumber(now) or HS.engine.now()
	C._predictedArmedUntil = C._predictedArmedUntil or {}
	C._predictedArmedUntil[tostring(def.id or "")] = now + armSeconds
end

--- @param abilityId string The ability identifier to clear prediction for
--- @return nil
local function clearPredictedArmed(abilityId)
	abilityId = tostring(abilityId or "")
	if abilityId == "" then return end
	if type(C._predictedArmedUntil) == "table" then
		C._predictedArmedUntil[abilityId] = nil
	end
end

#include "abilities/mimic_controller.lua"

local mimicAbilityId = C._mimic.mimicAbilityId
local mimicToastKey = C._mimic.mimicToastKey
local ensureMimicSelection = C._mimic.ensureMimicSelection
local clearMimicSelection = C._mimic.clearMimicSelection
local updateMimicCamera = C._mimic.updateMimicCamera
local handleMimicAbilityInput = C._mimic.handleMimicAbilityInput
local drawMimicHighlight = C._mimic.drawMimicHighlight

--- @summary Initialize the abilities controller state.
--- @return nil
function C.init()
	C._vfxQueue = C._vfxQueue or {}
	C._emitters = C._emitters or {}
	C._emitterPool = C._emitterPool or {}
	C._pressAnims = C._pressAnims or {}
	C._predictedArmedUntil = C._predictedArmedUntil or {}
	C._mimicCamera = { active = false, prevThirdPersonKnown = false, prevThirdPerson = false }
	ensureMimicSelection()
end

--- @summary Queue a VFX event for an ability to be rendered next frame.
--- @param abilityId string The ability identifier
--- @param pos table The primary world position
--- @param dir table The direction vector
--- @param pos2 table The secondary world position
--- @param sourcePlayerId number The player who triggered the ability
--- @return nil
function C.enqueueVfx(abilityId, pos, dir, pos2, sourcePlayerId)
	C._vfxQueue = C._vfxQueue or {}
	local q = C._vfxQueue
	if #q > 14 then
		table.remove(q, 1)
	end
	q[#q + 1] = { id = tostring(abilityId or ""), pos = pos, dir = dir, pos2 = pos2, pid = tonumber(sourcePlayerId) or 0 }
end

--- @param em table The emitter to add to the active list
--- @return nil
local function addEmitter(em)
	if type(em) ~= "table" then return end
	C._emitters = C._emitters or {}
	C._emitters[#C._emitters + 1] = em
end

--- @return table A fresh or recycled emitter table
local function allocEmitter()
	C._emitterPool = C._emitterPool or {}
	local pool = C._emitterPool
	local em = pool[#pool]
	if em then
		pool[#pool] = nil
		return em
	end
	return {}
end

--- @param em table The emitter to release back to the pool
--- @return nil
local function releaseEmitter(em)
	if type(em) ~= "table" then return end
	clearTable(em)
	C._emitterPool = C._emitterPool or {}
	C._emitterPool[#C._emitterPool + 1] = em
end

--- @param dt number Delta time since last tick
--- @param ctx table|nil The tick context
--- @return nil
local function tickEmitters(dt, ctx)
	local list = C._emitters
	if not list or #list == 0 then return end

	local now = tonumber((ctx and ctx.now) or HS.engine.now()) or 0
	dt = tonumber(dt) or 0

	for i = #list, 1, -1 do
		local em = list[i]
		local id = tostring(em and em.id or "")
		local untilT = tonumber(em and em.untilAt) or 0
		if id == "" or untilT <= 0 or now >= untilT then
			releaseEmitter(em)
			table.remove(list, i)
		else
			local impl = C.impl[id]
			local fn = impl and impl.tickFx
			if type(fn) == "function" then
				local ok = pcall(fn, em, dt, now, C.fx, ctx)
				if not ok then
					releaseEmitter(em)
					table.remove(list, i)
				end
			end
		end
	end
end

--- @return nil
local function flushVfxQueue()
	local q = C._vfxQueue
	if not q or #q == 0 then return end

	for i = 1, #q do
		local it = q[i]
		local id = tostring(it and it.id or "")
		local pos = it and it.pos
		if id ~= "" and type(pos) == "table" then
			local impl = C.impl[id]
			if impl then
				local inRange = true
				local okRange, res = pcall(C.fx.vfxInRange, pos)
				if okRange then
					inRange = res == true
				end
				if inRange then
					local fn = impl.vfx
					if type(fn) == "function" then
						pcall(fn, it, C.fx)
					end

					local startFx = impl.startFx
					if type(startFx) == "function" then
						local okStart, em = pcall(startFx, it, C.fx, allocEmitter)
						if okStart and type(em) == "table" then
							addEmitter(em)
						end
					end
				end
			end
		end
		q[i] = nil
	end
end

--- @summary Process ability inputs, VFX, and mimic camera each frame.
--- @param _dt number Delta time since last tick
--- @param _ctx table|nil The tick context
--- @param vm table|nil The match view model
--- @return nil
function C.tick(_dt, _ctx, vm)
	flushVfxQueue()
	tickEmitters(_dt, _ctx)
	local now = tonumber(vm and vm.now) or HS.engine.now()
	updateMimicCamera(vm, now)

	if not vm or not vm.ready then
		clearMimicSelection()
		return
	end
	if not isActivePhase(vm.phase) then
		clearMimicSelection()
		return
	end
	if not isLocalActivePlayer(vm) then
		clearMimicSelection()
		return
	end

	local mimicId = mimicAbilityId()

	for _, def in ipairs(HS.abilities.list()) do
		if isAbilityForPlayer(vm, def) and not isAbilityAdminDisabled(vm, def) and not isBlockedByGlobalSetting(vm, def) then
			local st = abilityVm(vm, def) or {}
			local readyAt = tonumber(st.readyAt) or 0
			local serverArmedUntil = tonumber(st.armedUntil) or 0
			local predictedArmedUntil = getPredictedArmedUntil(def.id, now)
			local armedUntil = math.max(serverArmedUntil, predictedArmedUntil)
			local cd = HS.abilities.cooldownLeft(now, readyAt)
			local armed = HS.abilities.isArmed(now, armedUntil)
			local keyName = abilityInputKey(def)
			local sentUseThisTick = false

			local handledByMimic = false
			if tostring(def and def.id or "") == mimicId then
				handledByMimic = handleMimicAbilityInput(vm, def, cd, armed, now)
			end

			if handledByMimic ~= true then
				if keyName ~= "" and HS.input and HS.input.keyPressed and HS.input.keyPressed(keyName) then
					beginPressAnim(def.id, now)
					if cd <= 0 and not armed then
						if HS.app and HS.app.commands and HS.app.commands.ability then
							if HS.app.commands.ability(def.id, "use", vm.me.id) then
								setPredictedArmed(def, now)
								sentUseThisTick = true
							end
						end
					end
				end
			end

			if (armed or sentUseThisTick) and type(def.trigger) == "table" then
				local action = tostring(def.trigger.action or "")
				local event = tostring(def.trigger.event or "")
				if action ~= "" and event ~= "" then
					local pressed = false
					if HS.input and HS.input.pressed then
						pressed = HS.input.pressed(action)
					elseif HS.engine and HS.engine.inputPressed then
						pressed = HS.engine.inputPressed(action)
					end
					if pressed then
						if HS.app and HS.app.commands and HS.app.commands.ability then
							if HS.app.commands.ability(def.id, event, vm.me.id) then
								clearPredictedArmed(def.id)
							end
						end
					end
				end
			end
		end
	end
end

--- @param path string The raw icon image path to resolve
--- @return string|false The resolved path, or false if not found
local function resolveIconPath(path)
	C._resolvedIcons = C._resolvedIcons or {}
	local resolved = C._resolvedIcons[path]
	if resolved ~= nil then return resolved end
	if type(UiHasImage) ~= "function" then
		C._resolvedIcons[path] = path
		return path
	end
	if HS.engine.uiHasImage(path) then
		C._resolvedIcons[path] = path
		return path
	end
	local ext = string.sub(path, -4)
	local alt = (ext == ".jpg") and (string.sub(path, 1, -5) .. ".png")
		or (ext == ".png") and (string.sub(path, 1, -5) .. ".jpg") or ""
	if alt ~= "" and HS.engine.uiHasImage(alt) then
		C._resolvedIcons[path] = alt
		return alt
	end
	local fb = (HS.ui and HS.ui.icons and HS.ui.icons.tag) or "ui/hud/crosshair-hand.png"
	if HS.engine.uiHasImage(fb) then
		C._resolvedIcons[path] = fb
		return fb
	end
	C._resolvedIcons[path] = false
	return false
end

--- @param path string The icon image path
--- @param size number The icon display size in pixels
--- @param alpha number The opacity value (0 to 1)
--- @return nil
local function drawAbilityIcon(path, size, alpha)
	path = tostring(path or "")
	if path == "" then return end
	local resolved = resolveIconPath(path)
	if not resolved then return end
	local dim = math.max(1, tonumber((HS.ui.primitives and HS.ui.primitives.iconDim and HS.ui.primitives.iconDim(resolved)) or 1) or 1)
	UiPush()
	UiAlign("center middle")
	UiColor(1, 1, 1, alpha)
	UiScale(size / dim)
	UiImage(resolved)
	UiPop()
end

--- @param def table|nil The ability definition
--- @param slot number|nil The override slot index
--- @return string The uppercase key label for display
local function abilityKeyText(def, slot)
	local keyName = abilityInputKey(def, slot)
	if keyName == "" then return "" end
	local key = tostring(HS.input and HS.input.keys and HS.input.keys[keyName] or keyName)
	if key == "" then return "" end
	return string.upper(key)
end

--- @param defs table Array of ability definitions
--- @param slotCount number The total number of sidebar slots
--- @return table Map of slot index to ability definition
local function slotAbilityMap(defs, slotCount)
	local out = {}
	local nextAuto = 1
	for i = 1, #defs do
		local def = defs[i]
		local slot = math.floor(tonumber(def and (def.slot or (def.ui and def.ui.slot))) or 0)
		if slot < 1 or slot > slotCount or out[slot] ~= nil then
			while nextAuto <= slotCount and out[nextAuto] ~= nil do
				nextAuto = nextAuto + 1
			end
			slot = nextAuto
		end
		if slot >= 1 and slot <= slotCount then
			out[slot] = def
		end
	end
	return out
end

--- @param label string The key label text
--- @param keySize number The keycap size in pixels
--- @param teamColor table|nil The team color RGBA table
--- @param alpha number The opacity value (0 to 1)
--- @return nil
local function drawSidebarKeycap(label, keySize, teamColor, alpha)
	label = tostring(label or "")
	if label == "" then return end
	local r = tonumber(teamColor and teamColor[1]) or 0.85
	local g = tonumber(teamColor and teamColor[2]) or 0.85
	local b = tonumber(teamColor and teamColor[3]) or 0.95
	local cr, cg, cb = C.fx.lightenColor({ r, g, b, 1 })

	UiPush()
	UiAlign("center middle")
	UiColor(0, 0, 0, 0.35 * alpha)
	UiRoundedRect(keySize, keySize, 4)
	UiColor(r, g, b, 0.50 * alpha)
	UiRoundedRectOutline(keySize, keySize, 4, 2)
	UiTextShadow(0, 0, 0, 0.75 * alpha, 2.0, 0.75)
	UiColor(cr, cg, cb, 0.95 * alpha)
	UiFont(FONT_BOLD, keySize >= 24 and FONT_SIZE_20 or FONT_SIZE_18)
	UiText(label)
	UiPop()
end

--- @summary Draw the ability sidebar HUD and mimic selection overlay.
--- @param _ctx table|nil The draw context
--- @param vm table|nil The match view model
--- @return nil
function C.draw(_ctx, vm)
	if not vm or not vm.ready then return end
	if not isActivePhase(vm.phase) then return end
	if not isLocalActivePlayer(vm) then return end

	local now = tonumber(vm.now) or HS.engine.now()
	local localTeam = tonumber(vm.me and vm.me.team) or 0
	local teamC = HS.engine.teamColor(localTeam)
	local tr = tonumber(teamC and teamC[1]) or 0.85
	local tg = tonumber(teamC and teamC[2]) or 0.85
	local tb = tonumber(teamC and teamC[3]) or 0.95

	local slotCount = SIDEBAR_SLOT_COUNT
	local margin = 24
	local size = 78
	local gap = 10
	local radius = 9
	local keySize = 26
	local keyProtrusion = keySize * 0.60

	UiPush()
	UiAlign("left top")
	local allDefs = HS.abilities.list()
	local defs = {}
	for i = 1, #allDefs do
		if isAbilityForPlayer(vm, allDefs[i]) then
			defs[#defs + 1] = allDefs[i]
		end
	end
	local bySlot = slotAbilityMap(defs, slotCount)
	local totalHeight = slotCount * size + (slotCount - 1) * gap
	local x = UiWidth() - margin - size
	local y = UiHeight() * 0.5 - totalHeight * 0.5
	local minX = margin + keyProtrusion
	x = math.max(minX, x)

	local minY = margin
	local maxY = UiHeight() - margin - totalHeight
	if maxY < minY then
		y = minY
	else
		y = clamp(y, minY, maxY)
	end
	UiTranslate(x, y)

	for slot = 1, slotCount do
		local def = bySlot[slot]
		local hasAbility = def ~= nil
		local adminDisabled = hasAbility and (isAbilityAdminDisabled(vm, def) or isBlockedByGlobalSetting(vm, def)) or false

		local st = def and (abilityVm(vm, def) or {}) or nil
		local readyAt = tonumber(st and st.readyAt) or 0
		local serverArmedUntil = tonumber(st and st.armedUntil) or 0
		local predictedArmedUntil = def and getPredictedArmedUntil(def.id, now) or 0
		local armedUntil = math.max(serverArmedUntil, predictedArmedUntil)
		local cdLeft = (hasAbility and not adminDisabled) and HS.abilities.cooldownLeft(now, readyAt) or 0
		local abCfg = hasAbility and vm.settings and vm.settings.abilitiesConfig
			and type(vm.settings.abilitiesConfig.perAbility) == "table"
			and vm.settings.abilitiesConfig.perAbility[def.id] or nil
		local cdTotal = clamp(tonumber(abCfg and abCfg.cooldownSeconds) or (def and def.cooldownSeconds) or 1, 0.1, 999)
		local armed = (hasAbility and not adminDisabled) and HS.abilities.isArmed(now, armedUntil) or false
		local pressAmount = (hasAbility and not adminDisabled) and pressAnimAmount(def.id, now) or 0

		local alpha = 0.72
		if hasAbility then
			if adminDisabled then
				alpha = 0.28
			elseif cdLeft > 0 then
				alpha = 0.78
			else
				alpha = 1.0
			end
		end
		local keyText = abilityKeyText(def, slot)

		UiPush()
		UiAlign("left top")

		-- Slot background
		UiColor(0, 0, 0, 0.34 * alpha)
		UiRoundedRect(size, size, radius)

		if adminDisabled then
			-- Red-tinted background for disabled abilities
			UiColor(0.9, 0.2, 0.2, 0.08)
			UiRoundedRect(size, size, radius)
			UiColor(0.6, 0.2, 0.2, 0.35)
			UiRoundedRectOutline(size, size, radius, 3)
		else
			UiColor(tr, tg, tb, (hasAbility and 0.18 or 0.10) * alpha)
			UiRoundedRect(size, size, radius)
			UiColor(tr, tg, tb, (hasAbility and 0.55 or 0.30) * alpha)
			UiRoundedRectOutline(size, size, radius, 3)
		end

		if armed then
			UiColor(COLOR_YELLOW[1], COLOR_YELLOW[2], COLOR_YELLOW[3], 0.72)
			UiRoundedRectOutline(size, size, radius, 3)
		end

		if hasAbility then
			-- Ability icon
			UiPush()
			UiTranslate(size * 0.5, size * (0.5 + 0.03 * pressAmount))
			drawAbilityIcon(def.icon, size * (0.52 - 0.08 * pressAmount), alpha * (1.0 - 0.06 * pressAmount))
			UiPop()

			if pressAmount > 0 then
				UiColor(0, 0, 0, 0.18 * pressAmount * alpha)
				UiRoundedRect(size, size, radius)
			end

			if adminDisabled then
				-- Dark overlay + diagonal strike-through lines
				UiColor(0, 0, 0, 0.45)
				UiRoundedRect(size, size, radius)

				UiPush()
				UiTranslate(size * 0.5, size * 0.5)
				UiAlign("center middle")
				UiColor(0.9, 0.25, 0.25, 0.75)
				UiFont(FONT_BOLD, FONT_SIZE_30)
				UiTextShadow(0, 0, 0, 0.75, 2.0, 0.75)
				UiText("X")
				UiPop()
			elseif cdLeft > 0 then
				local p = clamp(cdLeft / cdTotal, 0, 1)
				if p > 0 then
					local h = size * p
					UiPush()
					UiAlign("left top")
					UiTranslate(0, size - h)
					UiClipRect(size, h)
					UiColor(0, 0, 0, 0.52)
					UiTranslate(0, -(size - h))
					UiRoundedRect(size, size, radius)
					UiPop()
				end

				UiPush()
				UiTranslate(size * 0.5, size * 0.5)
				UiAlign("center middle")
				UiColor(1, 1, 1, 0.95)
				UiTextShadow(0, 0, 0, 0.75, 2.0, 0.75)
				UiFont(FONT_BOLD, FONT_SIZE_22)
				UiText(tostring(math.ceil(cdLeft)))
				UiPop()
			end
		end

		UiPush()
		UiTranslate(-keyProtrusion, size * 0.5)
		drawSidebarKeycap(keyText, keySize, teamC, (hasAbility and not adminDisabled) and 1.0 or 0.35)
		UiPop()

		UiPop()
		UiTranslate(0, size + gap)
	end

	UiPop()

	local sel = C._mimicSelection
	if type(sel) == "table" and sel.active == true then
		local hoverBodyId = tonumber(sel.hoverBodyId) or 0
		if hoverBodyId > 0 then
			drawMimicHighlight(hoverBodyId, sel.valid == true)
		end

		local keyName = tostring(sel.keyName or "abilitySlot3")
		local keyLabel = tostring(HS.input and HS.input.keys and HS.input.keys[keyName] or keyName)
		keyLabel = string.upper(keyLabel)
		local line1 = HS.t("hs.ui.mimic.active")
		local line2 = (sel.valid == true) and HS.t("hs.ui.mimic.confirm", { key = keyLabel }) or HS.t(mimicToastKey(sel.reason))
		local line3 = HS.t("hs.ui.mimic.cancel", { key = keyLabel })

		UiPush()
		UiAlign("center top")
		UiTranslate(UiCenter(), math.floor(UiHeight() * 0.18))
		UiColor(0, 0, 0, 0.60)
		UiRoundedRect(560, 88, 10)
		UiColor(1, 1, 1, 0.14)
		UiRoundedRectOutline(560, 88, 10, 2)

		UiPush()
		UiAlign("center top")
		UiTranslate(0, 10)
		UiTextShadow(0, 0, 0, 0.75, 2.0, 0.75)
		UiColor(1, 1, 1, 1.0)
		UiFont(FONT_BOLD, FONT_SIZE_22)
		UiText(line1)
		UiTranslate(0, 24)
		if sel.valid == true then
			UiColor(0.56, 0.98, 0.63, 1.0)
		else
			UiColor(1.0, 0.58, 0.58, 1.0)
		end
		UiFont("regular.ttf", FONT_SIZE_20)
		UiText(line2)
		UiTranslate(0, 22)
		UiColor(0.84, 0.84, 0.84, 1.0)
		UiFont("regular.ttf", FONT_SIZE_18)
		UiText(line3)
		UiPop()
		UiPop()
	end
end

#include "abilities/dash.lua"
#include "abilities/super_jump.lua"
#include "abilities/mimic_prop.lua"
#include "abilities/invisibility.lua"
#include "abilities/radar.lua"
