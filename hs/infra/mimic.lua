HS = HS or {}
HS.infra = HS.infra or {}
HS.infra.mimic = HS.infra.mimic or {}

local M = HS.infra.mimic

M._active = M._active or {}

--- @param msg string The info message
--- @param data table|nil Optional structured data
--- @return nil
local function logInfo(msg, data)
	if HS.log and HS.log.info then
		HS.log.info(msg, data)
	end
end

--- @param msg string The warning message
--- @param data table|nil Optional structured data
--- @return nil
local function logWarn(msg, data)
	if HS.log and HS.log.warn then
		HS.log.warn(msg, data)
	end
end

--- @return number The current game time in seconds
local function now()
	if HS.util and HS.util.time and HS.util.time.now then
		return HS.util.time.now()
	end
	if HS.infra and HS.infra.clock and HS.infra.clock.now then
		return tonumber(HS.infra.clock.now()) or 0
	end
	if type(GetTime) == "function" then
		return tonumber(GetTime()) or 0
	end
	return 0
end

--- @return string The mimic ability identifier
local function mimicId()
	return (HS.abilities and HS.abilities.ids and HS.abilities.ids.mimicProp) or "mimic_prop"
end

--- @return table The mimic configuration with maxShapes, maxVoxels, maxMass, maxExtent, walkSpeedScale
local function mimicCfg()
	local def = HS.abilities and HS.abilities.def and HS.abilities.def(mimicId()) or nil
	local cfg = type(def and def.cfg) == "table" and def.cfg or {}
	return {
		maxShapes = math.max(1, math.floor(tonumber(cfg.maxShapes) or 20)),
		maxVoxels = math.max(128, math.floor(tonumber(cfg.maxVoxels) or 32000)),
		maxMass = math.max(10, tonumber(cfg.maxMass) or 450),
		maxExtent = math.max(0.5, tonumber(cfg.maxExtent) or 4.5),
		walkSpeedScale = HS.util.clamp(tonumber(cfg.walkSpeedScale) or 0.62, 0.2, 1.0),
	}
end

--- @param pid number The player ID to check
--- @return boolean True if the player is valid
local function isPlayerValid(pid)
	return HS.infra and HS.infra.players and HS.infra.players.isValid and HS.infra.players.isValid(pid)
end

--- @return table|nil The player tools API or nil
local function toolApi()
	return HS.infra and HS.infra.playerTools or nil
end

--- @param handle number The handle to check validity of
--- @return boolean True if the handle is valid
local function isHandleValid(handle)
	local h = tonumber(handle) or 0
	if h <= 0 then return false end
	if type(IsHandleValid) ~= "function" then
		return true
	end
	return IsHandleValid(h) == true
end

--- @param playerId number The player ID to pick from
--- @return number The body handle under the crosshair or 0
local function pickBodyUnderCrosshair(playerId)
	if type(GetPlayerPickBody) ~= "function" then
		return 0
	end

	playerId = tonumber(playerId) or 0
	if playerId <= 0 or not isPlayerValid(playerId) then
		return 0
	end
	local body = tonumber(GetPlayerPickBody(playerId)) or 0
	return body > 0 and body or 0
end

--- @param bodyId number The body handle
--- @return table Array of shape handles
local function safeGetBodyShapes(bodyId)
	if type(GetBodyShapes) ~= "function" or not isHandleValid(bodyId) then
		return {}
	end
	local shapes = GetBodyShapes(bodyId)
	if type(shapes) ~= "table" then
		return {}
	end
	return shapes
end

--- @param bodyId number The body handle
--- @return number The maximum axis-aligned extent of the body bounds
local function safeGetBodyBoundsExtent(bodyId)
	if type(GetBodyBounds) ~= "function" or not isHandleValid(bodyId) then
		return 0
	end
	local mn, mx = GetBodyBounds(bodyId)
	if type(mn) ~= "table" or type(mx) ~= "table" then
		return 0
	end
	local ex = math.abs((tonumber(mx[1]) or 0) - (tonumber(mn[1]) or 0))
	local ey = math.abs((tonumber(mx[2]) or 0) - (tonumber(mn[2]) or 0))
	local ez = math.abs((tonumber(mx[3]) or 0) - (tonumber(mn[3]) or 0))
	return math.max(ex, ey, ez)
end

--- @param handle number The entity handle to check
--- @return boolean True if the handle has the hs_mimic_block tag
local function hasBlockTag(handle)
	if type(HasTag) ~= "function" or not isHandleValid(handle) then
		return false
	end
	return HasTag(handle, "hs_mimic_block") == true
end

--- @param state table The current game state
--- @param playerId number The player attempting mimic
--- @param bodyId number The body handle to validate
--- @return boolean, table Success flag and validation data with reason on failure
local function parseBodyValidation(state, playerId, bodyId)
	local cfg = mimicCfg()
	local pid = tonumber(playerId) or 0
	local body = tonumber(bodyId) or 0

	local data = {
		playerId = pid,
		bodyId = body,
		shapeCount = 0,
		voxelCount = 0,
		mass = 0,
		extent = 0,
		reason = "",
	}

	if body <= 0 then
		data.reason = "no_pick"
		return false, data
	end

	if not isHandleValid(body) then
		data.reason = "invalid_handle"
		return false, data
	end

	if type(GetWorldBody) == "function" then
		local worldBody = GetWorldBody()
		if (tonumber(worldBody) or 0) == body then
			data.reason = "world_body"
			return false, data
		end
	end

	if type(IsBodyBroken) == "function" then
		if IsBodyBroken(body) == true then
			data.reason = "broken_body"
			return false, data
		end
	end

	if type(IsBodyDynamic) == "function" then
		if IsBodyDynamic(body) ~= true then
			data.reason = "not_dynamic"
			return false, data
		end
	end

	if type(GetBodyPlayer) == "function" then
		local owner = GetBodyPlayer(body)
		if (tonumber(owner) or 0) > 0 then
			data.reason = "player_body"
			return false, data
		end
	end

	if type(GetBodyVehicle) == "function" then
		local veh = GetBodyVehicle(body)
		if (tonumber(veh) or 0) > 0 then
			data.reason = "vehicle_body"
			return false, data
		end
	end

	if hasBlockTag(body) then
		data.reason = "tag_blocked"
		return false, data
	end

	local shapesRaw = safeGetBodyShapes(body)
	local shapes = {}
	local voxels = 0
	for i = 1, #shapesRaw do
		local sid = tonumber(shapesRaw[i]) or 0
		if sid > 0 then
			if not isHandleValid(sid) then
				data.reason = "invalid_shape"
				return false, data
			end
			if hasBlockTag(sid) then
				data.reason = "tag_blocked"
				return false, data
			end
			local isBroken = false
			if type(IsShapeBroken) == "function" then
				isBroken = IsShapeBroken(sid) == true
			end
			if not isBroken then
				shapes[#shapes + 1] = sid
				if type(GetShapeVoxelCount) == "function" then
					local n = GetShapeVoxelCount(sid)
					voxels = voxels + math.max(0, math.floor(tonumber(n) or 0))
				end
			end
		end
	end

	data.shapeCount = #shapes
	data.voxelCount = voxels
	if #shapes <= 0 then
		data.reason = "no_shapes"
		return false, data
	end
	if #shapes > cfg.maxShapes then
		data.reason = "too_many_shapes"
		return false, data
	end
	if voxels > cfg.maxVoxels then
		data.reason = "too_many_voxels"
		return false, data
	end

	if type(GetBodyMass) == "function" then
		data.mass = tonumber(GetBodyMass(body)) or 0
		if data.mass > cfg.maxMass then
			data.reason = "too_heavy"
			return false, data
		end
	end

	data.extent = safeGetBodyBoundsExtent(body)
	if data.extent > cfg.maxExtent then
		data.reason = "too_large"
		return false, data
	end

	data.shapes = shapes
	return true, data
end

--- @summary Check whether a body handle is currently possessed by another player.
--- @param bodyId number The body handle to check
--- @param excludePlayerId number|nil Optional player ID to exclude from the check
--- @return boolean True if another active mimic uses the body
function M.isBodyInUse(bodyId, excludePlayerId)
	local body = tonumber(bodyId) or 0
	if body <= 0 then
		return false
	end
	local exclude = tonumber(excludePlayerId) or 0
	for otherPid, active in pairs(M._active) do
		local opid = tonumber(otherPid) or 0
		local activeBody = tonumber(active and active.bodyId) or tonumber(active and active.proxyBody) or 0
		if opid > 0 and opid ~= exclude and activeBody == body then
			return true
		end
	end
	return false
end

--- @summary Validate whether a body is eligible for mimic possession.
--- @param state table The current game state
--- @param playerId number The player attempting mimic
--- @param bodyId number The body handle to validate
--- @return boolean, table Success flag and validation data
function M.validateBody(state, playerId, bodyId)
	return parseBodyValidation(state, playerId, bodyId)
end

--- @summary Get the localization toast key for a mimic validation failure reason.
--- @param reason string The validation failure reason
--- @return string The toast localization key
function M.validationToastKey(reason)
	if HS.contracts and HS.contracts.abilityErrors and HS.contracts.abilityErrors.mimicToastKey then
		return HS.contracts.abilityErrors.mimicToastKey(reason)
	end
	return "hs.toast.mimicUnavailable"
end

--- @summary Select and validate the body under a player's crosshair for mimic command.
--- @param state table The current game state
--- @param playerId number The player selecting a mimic target
--- @return table Selection result with bodyId, reason, shapeCount, voxelCount, mass, extent
function M.selectForCommand(state, playerId)
	local pid = tonumber(playerId) or 0
	local body = pickBodyUnderCrosshair(pid)
	local ok, data = M.validateBody(state, pid, body)
	if not ok then
		logWarn("Mimic target rejected", {
			playerId = pid,
			bodyId = tonumber(data and data.bodyId) or 0,
			reason = tostring(data and data.reason or "invalid"),
			shapeCount = tonumber(data and data.shapeCount) or 0,
			voxelCount = tonumber(data and data.voxelCount) or 0,
			mass = tonumber(data and data.mass) or 0,
			extent = tonumber(data and data.extent) or 0,
		})
		return {
			bodyId = 0,
			reason = tostring(data and data.reason or "no_pick"),
			shapeCount = tonumber(data and data.shapeCount) or 0,
			voxelCount = tonumber(data and data.voxelCount) or 0,
			mass = tonumber(data and data.mass) or 0,
			extent = tonumber(data and data.extent) or 0,
		}
	end
	logInfo("Mimic target validated", {
		playerId = pid,
		bodyId = tonumber(data.bodyId) or 0,
		shapeCount = tonumber(data.shapeCount) or 0,
		voxelCount = tonumber(data.voxelCount) or 0,
		mass = tonumber(data.mass) or 0,
		extent = tonumber(data.extent) or 0,
	})
	return {
		bodyId = tonumber(data.bodyId) or 0,
		reason = "",
		shapeCount = tonumber(data.shapeCount) or 0,
		voxelCount = tonumber(data.voxelCount) or 0,
		mass = tonumber(data.mass) or 0,
		extent = tonumber(data.extent) or 0,
	}
end

--- @param bodyId number The body handle
--- @param fallback boolean The fallback value if API unavailable
--- @return boolean True if the body is dynamic
local function safeBodyDynamic(bodyId, fallback)
	if type(IsBodyDynamic) ~= "function" or not isHandleValid(bodyId) then
		return fallback == true
	end
	return IsBodyDynamic(tonumber(bodyId) or 0) == true
end

--- @param bodyId number The body handle
--- @param fallback boolean The fallback value if API unavailable
--- @return boolean True if the body is active
local function safeBodyActive(bodyId, fallback)
	if type(IsBodyActive) ~= "function" or not isHandleValid(bodyId) then
		return fallback == true
	end
	return IsBodyActive(tonumber(bodyId) or 0) == true
end

--- @param bodyId number The body handle
--- @param fallbackTr table|nil The fallback transform
--- @return table The body transform or fallback
local function getBodyTransformSafe(bodyId, fallbackTr)
	bodyId = tonumber(bodyId) or 0
	if bodyId > 0 and isHandleValid(bodyId) and type(GetBodyTransform) == "function" then
		local tr = GetBodyTransform(bodyId)
		if type(tr) == "table" then
			return tr
		end
	end
	return type(fallbackTr) == "table" and fallbackTr or Transform(Vec(0, 0, 0), Quat())
end

--- @param playerId number The player ID to query
--- @return string The equipped tool ID or empty string
local function safeGetPlayerTool(playerId)
	local api = toolApi()
	if api and api.getEquipped then
		return tostring(api.getEquipped(playerId) or "")
	end
	return ""
end

--- @param playerId number The player ID
--- @param toolId string The tool to equip
--- @return boolean True if the operation succeeded
local function safeSetPlayerTool(playerId, toolId)
	local api = toolApi()
	if api and api.setEquipped then
		return api.setEquipped(playerId, toolId) == true
	end
	return false
end

--- @param playerId number The player ID
--- @param fallback number The fallback health value
--- @return number The player health, minimum 0.1
local function getPlayerHealthSafe(playerId, fallback)
	playerId = tonumber(playerId) or 0
	if playerId <= 0 then
		return tonumber(fallback) or 1.0
	end
	if type(GetPlayerHealth) ~= "function" then
		return tonumber(fallback) or 1.0
	end
	local hp = GetPlayerHealth(playerId)
	return math.max(0.1, tonumber(hp) or (tonumber(fallback) or 1.0))
end

--- @param playerId number The player ID
--- @param hp number The health value to restore
--- @return nil
local function restorePlayerHealthSafe(playerId, hp)
	playerId = tonumber(playerId) or 0
	if playerId <= 0 or type(SetPlayerHealth) ~= "function" then
		return
	end
	SetPlayerHealth(math.max(0.1, tonumber(hp) or 1.0), playerId)
end

--- @param playerId number The player ID
--- @param tr table The transform to apply
--- @return boolean True if the transform was applied
local function setPlayerTransformSafe(playerId, tr)
	playerId = tonumber(playerId) or 0
	if playerId <= 0 or type(tr) ~= "table" then
		return false
	end
	if type(SetPlayerTransform) ~= "function" then
		return false
	end
	-- MP 2.0: value first, playerId last (optional)
	SetPlayerTransform(tr, playerId)
	return true
end

--- @param a table First position vector
--- @param b table Second position vector
--- @return number The Euclidean distance between a and b
local function vecDist(a, b)
	local sp = HS.infra and HS.infra.spatial or nil
	if sp and type(sp.vecDist) == "function" then
		return tonumber(sp.vecDist(a, b)) or 0
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return 0
	end
	local dx = (tonumber(a[1]) or 0) - (tonumber(b[1]) or 0)
	local dy = (tonumber(a[2]) or 0) - (tonumber(b[2]) or 0)
	local dz = (tonumber(a[3]) or 0) - (tonumber(b[3]) or 0)
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- @param shapeIds table Array of shape handle IDs
--- @return table Map of shape IDs to their collision filter layer and mask
local function captureShapeFilters(shapeIds)
	local out = {}
	local list = type(shapeIds) == "table" and shapeIds or {}
	for i = 1, #list do
		local sid = tonumber(list[i]) or 0
		if sid > 0 and isHandleValid(sid) then
			local layer, mask = 1, 255
			if type(GetShapeCollisionFilter) == "function" then
				local l, m = GetShapeCollisionFilter(sid)
				layer = math.floor(tonumber(l) or 1)
				mask = math.floor(tonumber(m) or 255)
			end
			out[sid] = { layer = layer, mask = mask }
		end
	end
	return out
end

--- @param shapeFilters table Map of shape IDs to collision filters
--- @return nil
local function applyNoCollisions(shapeFilters)
	if type(SetShapeCollisionFilter) ~= "function" then
		return
	end
	for sid in pairs(type(shapeFilters) == "table" and shapeFilters or {}) do
		local shapeId = tonumber(sid) or 0
		if shapeId > 0 and isHandleValid(shapeId) then
			SetShapeCollisionFilter(shapeId, 0, 0)
		end
	end
end

--- @param shapeFilters table Map of shape IDs to their original collision filters
--- @return nil
local function restoreCollisions(shapeFilters)
	if type(SetShapeCollisionFilter) ~= "function" then
		return
	end
	for sid, f in pairs(type(shapeFilters) == "table" and shapeFilters or {}) do
		local shapeId = tonumber(sid) or 0
		if shapeId > 0 and isHandleValid(shapeId) then
			local layer = math.floor(tonumber(f and f.layer) or 1)
			local mask = math.floor(tonumber(f and f.mask) or 255)
			SetShapeCollisionFilter(shapeId, layer, mask)
		end
	end
end

--- @param state table|nil The current game state
--- @param playerId number The player ID
--- @param toolId string The tool identifier
--- @return boolean True if the tool is allowed by loadout settings
local function toolAllowedBySettings(state, playerId, toolId)
	toolId = tostring(toolId or "")
	if toolId == "" or toolId == "none" then
		return false
	end
	if type(state) ~= "table" then
		return true
	end

	local p = state.players and state.players[playerId] or nil
	if not p or p.out == true then
		return false
	end

	local loadout = state.settings and state.settings.loadout or nil
	if type(loadout) ~= "table" or loadout.enabled ~= true then
		return true
	end
	if not (HS.loadout and HS.loadout.allowed) then
		return true
	end

	local assign = type(loadout.assign) == "table" and loadout.assign[toolId] or nil
	if assign == nil and HS.loadout.defaultAssignFor then
		assign = HS.loadout.defaultAssignFor(toolId)
	end
	return HS.loadout.allowed(assign, tonumber(p.team) or 0) == true
end

--- @param state table|nil The current game state
--- @param playerId number The player ID
--- @param atNow number The current time to check against
--- @return boolean True if the player has an active mimic ability in state
local function isMimicActiveInState(state, playerId, atNow)
	local phase = tostring(state and state.phase or "")
	if phase ~= HS.const.PHASE_HIDING and phase ~= HS.const.PHASE_SEEKING then
		return false
	end
	local p = state and state.players and state.players[playerId] or nil
	if not p or p.out == true then return false end
	if p.team ~= HS.const.TEAM_HIDERS and p.team ~= HS.const.TEAM_SEEKERS then
		return false
	end
	if phase == HS.const.PHASE_HIDING and p.team == HS.const.TEAM_SEEKERS then
		return false
	end
	local id = mimicId()
	local def = HS.abilities and HS.abilities.def and HS.abilities.def(id) or { id = id, team = HS.const.TEAM_HIDERS }
	local ac = HS.abilities_config
	if ac and ac.isAllowedForPlayer and not ac.isAllowedForPlayer(state and state.settings, def, p.team) then
		return false
	end
	local ab = p.abilities and p.abilities[id] or nil
	local untilAt = tonumber(ab and ab.armedUntil) or 0
	return untilAt > (tonumber(atNow) or 0)
end

--- @param pid number The player ID
--- @return nil
local function setPlayerHiddenSafe(pid)
	if type(SetPlayerHidden) ~= "function" then return end
	-- SetPlayerHidden(playerId) hides for the current frame only and takes no
	-- "unhide" argument, so it must be re-issued every tick while hidden and is
	-- released simply by not calling it. See hs/infra/effects.lua for the same
	-- pattern on invisibility.
	SetPlayerHidden(pid)
end

--- @param rec table The active mimic record for the player
--- @param pid number The player ID
--- @return nil
local function tickProxy(rec, pid)
	if type(rec) ~= "table" then return end
	if not isPlayerValid(pid) then return end
	local playerTr = GetPlayerTransform(pid)
	local body = tonumber(rec.bodyId) or tonumber(rec.proxyBody) or 0
	local bodyTr = getBodyTransformSafe(body, playerTr)

	local anchorPos = type(rec.anchorPos) == "table" and rec.anchorPos or (type(bodyTr.pos) == "table" and bodyTr.pos or nil)
	if type(anchorPos) ~= "table" then
		anchorPos = Vec(0, 0, 0)
	end
	local cameraRot = (type(playerTr) == "table" and type(playerTr.rot) == "table") and playerTr.rot
		or (type(rec.cameraRot) == "table" and rec.cameraRot)
		or (type(bodyTr.rot) == "table" and bodyTr.rot)
		or Quat()
	local bodyRot = (type(rec.anchorRot) == "table") and rec.anchorRot
		or (type(bodyTr.rot) == "table" and bodyTr.rot)
		or cameraRot
		or Quat()
	rec.anchorPos = anchorPos
	rec.cameraRot = cameraRot
	if type(rec.anchorRot) ~= "table" then
		rec.anchorRot = bodyRot
	end

	if type(ReleasePlayerGrab) == "function" then
		ReleasePlayerGrab(pid)
	end

	if body > 0 and isHandleValid(body) then
		if type(SetBodyTransform) == "function" then
			SetBodyTransform(body, Transform(anchorPos, bodyRot))
		end
		if type(SetBodyDynamic) == "function" then
			SetBodyDynamic(body, false)
		end
		if type(SetBodyActive) == "function" then
			SetBodyActive(body, false)
		end
		if type(SetBodyVelocity) == "function" then
			SetBodyVelocity(body, Vec(0, 0, 0))
		end
		if type(SetBodyAngularVelocity) == "function" then
			SetBodyAngularVelocity(body, Vec(0, 0, 0))
		end
	end

	local targetTr = Transform(anchorPos, cameraRot)
	local playerPos = (type(playerTr) == "table" and type(playerTr.pos) == "table") and playerTr.pos or anchorPos
	if vecDist(playerPos, anchorPos) > 0.75 then
		local moved = setPlayerTransformSafe(pid, targetTr)
		if not moved and type(RespawnPlayerAtTransform) == "function" then
			local t = now()
			local last = tonumber(rec.lastRespawnAt) or -999
			if (t - last) > 0.45 then
				local hp = getPlayerHealthSafe(pid, 1.0)
				RespawnPlayerAtTransform(targetTr, pid)
				restorePlayerHealthSafe(pid, hp)
				rec.lastRespawnAt = t
			end
		end
	end

	setPlayerHiddenSafe(pid)
	SetPlayerWalkingSpeed(0.0, pid)
	SetPlayerCrouchSpeedScale(0.01, pid)
	SetPlayerVelocity(Vec(0, 0, 0), pid)
	if type(SetPlayerParam) == "function" then
		SetPlayerParam("disableinteract", true, pid)
	end
	safeSetPlayerTool(pid, "none")
end

--- @summary Stop an active mimic possession for a player, restoring body and player state.
--- @param stateOrPlayerId table|number The game state or player ID (overloaded)
--- @param playerIdOrReason number|string The player ID or reason string (overloaded)
--- @param reason string|nil The stop reason when first arg is state
--- @return nil
function M.stop(stateOrPlayerId, playerIdOrReason, reason)
	local state = nil
	local pid = 0
	local why = ""
	if type(stateOrPlayerId) == "table" then
		state = stateOrPlayerId
		pid = tonumber(playerIdOrReason) or 0
		why = tostring(reason or "")
	else
		pid = tonumber(stateOrPlayerId) or 0
		why = tostring(playerIdOrReason or "")
	end

	if pid <= 0 then return end
	local rec = M._active[pid]
	if type(rec) ~= "table" then return end

	local body = tonumber(rec.bodyId) or tonumber(rec.proxyBody) or 0
	if body > 0 and isHandleValid(body) then
		restoreCollisions(rec.shapeFilters)
		if type(SetBodyDynamic) == "function" then
			SetBodyDynamic(body, rec.wasDynamic == true)
		end
		if type(SetBodyActive) == "function" then
			SetBodyActive(body, rec.wasActive == true)
		end
	end

	local validPlayer = isPlayerValid(pid)
	if validPlayer and type(SetPlayerParam) == "function" then
		SetPlayerParam("disableinteract", false, pid)
	end

	local skipRestore = (why == "restart" or why == "reset" or why == "to_spectator" or why == "non_hider_team" or why == "team_change" or why == "player_invalid")
	if not skipRestore and validPlayer then
		local exitPos = (type(rec.exitSeedPos) == "table" and rec.exitSeedPos)
			or (type(rec.anchorPos) == "table" and rec.anchorPos)
			or nil
		local exitRot = (type(rec.exitSeedRot) == "table" and rec.exitSeedRot)
			or (type(rec.cameraRot) == "table" and rec.cameraRot)
			or (type(rec.anchorRot) == "table" and rec.anchorRot)
			or Quat()
		if type(exitPos) == "table" then
			local exitTr = Transform(exitPos, exitRot)
			local sp = HS.infra and HS.infra.spatial or nil
			if sp and body > 0 and isHandleValid(body) and type(sp.findSafeExitTransformAroundBody) == "function" then
				local clear = (not sp.isPointInWater(exitPos))
					and sp.hasHeadClearance(exitPos)
					and sp.hasFootroom(exitPos)
				if not clear then
					exitTr = sp.findSafeExitTransformAroundBody(body, exitTr, { preferredPos = exitPos })
				end
			end
			local moved = setPlayerTransformSafe(pid, exitTr)
			if not moved and type(RespawnPlayerAtTransform) == "function" then
				local hp = getPlayerHealthSafe(pid, 1.0)
				RespawnPlayerAtTransform(exitTr, pid)
				restorePlayerHealthSafe(pid, hp)
			end
			if type(SetPlayerVelocity) == "function" then
				SetPlayerVelocity(Vec(0, 0, 0), pid)
			end
			if type(ReleasePlayerGrab) == "function" then
				ReleasePlayerGrab(pid)
			end
		end
	end

	if not skipRestore and validPlayer and toolAllowedBySettings(state, pid, rec.prevTool) then
		safeSetPlayerTool(pid, rec.prevTool)
	end

	if not skipRestore and validPlayer
		and HS.domain and HS.domain.events and HS.domain.events.clientAbilityVfx
		and HS.infra and HS.infra.events and HS.infra.events.emit
	then
		local vfxPos = (type(rec.anchorPos) == "table" and rec.anchorPos) or Vec(0, 0, 0)
		local ev = HS.domain.events.clientAbilityVfx(mimicId(), pid, vfxPos, Vec(0, -1, 0), vfxPos, 0)
		if ev then
			HS.infra.events.emit(0, ev.type, ev.payload)
		end
	end

	M._active[pid] = nil

	logInfo("Mimic proxy removed", {
		playerId = pid,
		reason = why,
	})
end

--- @summary Start mimic possession of a body for a player.
--- @param state table The current game state
--- @param playerId number The player who will possess the body
--- @param bodyId number The body handle to possess
--- @return boolean, string|nil Success flag and error reason on failure
function M.start(state, playerId, bodyId)
	local pid = tonumber(playerId) or 0
	if pid <= 0 or not isPlayerValid(pid) then
		return false, "invalid_player"
	end

	local ok, validation = M.validateBody(state, pid, bodyId)
	if not ok then
		logWarn("Mimic start rejected", validation)
		return false, tostring(validation and validation.reason or "invalid")
	end

	if M.isBodyInUse(validation.bodyId, pid) then
		return false, "target_in_use"
	end

	M.stop(state, pid, "restart")
	if type(ReleasePlayerGrab) == "function" then
		ReleasePlayerGrab(pid)
	end

	local playerTr = GetPlayerTransform(pid)
	local entryPos = (type(playerTr) == "table" and type(playerTr.pos) == "table")
		and Vec(
			tonumber(playerTr.pos[1]) or 0,
			tonumber(playerTr.pos[2]) or 0,
			tonumber(playerTr.pos[3]) or 0
		)
		or nil
	local entryRot = (type(playerTr) == "table" and type(playerTr.rot) == "table") and playerTr.rot or nil
	local possessedBody = tonumber(validation.bodyId) or 0
	if possessedBody <= 0 or not isHandleValid(possessedBody) then
		logWarn("Mimic possession failed", {
			playerId = pid,
			bodyId = possessedBody,
			reason = "invalid_body",
		})
		return false, "invalid_body"
	end
	local bodyTr = getBodyTransformSafe(possessedBody, playerTr)
	local anchorPos = (type(bodyTr) == "table" and type(bodyTr.pos) == "table") and bodyTr.pos
		or ((type(playerTr) == "table" and type(playerTr.pos) == "table") and playerTr.pos)
		or Vec(0, 0, 0)
	local anchorRot = (type(bodyTr) == "table" and type(bodyTr.rot) == "table") and bodyTr.rot
		or ((type(playerTr) == "table" and type(playerTr.rot) == "table") and playerTr.rot)
		or Quat()

	local wasDynamic = safeBodyDynamic(possessedBody, true)
	local wasActive = safeBodyActive(possessedBody, true)
	local shapeFilters = captureShapeFilters(validation.shapes)
	applyNoCollisions(shapeFilters)
	if type(SetBodyDynamic) == "function" then
		SetBodyDynamic(possessedBody, false)
	end
	if type(SetBodyActive) == "function" then
		SetBodyActive(possessedBody, false)
	end
	if type(SetBodyVelocity) == "function" then
		SetBodyVelocity(possessedBody, Vec(0, 0, 0))
	end
	if type(SetBodyAngularVelocity) == "function" then
		SetBodyAngularVelocity(possessedBody, Vec(0, 0, 0))
	end
	if type(SetBodyTransform) == "function" then
		SetBodyTransform(possessedBody, Transform(anchorPos, anchorRot))
	end

	local hp = getPlayerHealthSafe(pid, 1.0)
	local targetTr = Transform(anchorPos, anchorRot)
	if not setPlayerTransformSafe(pid, targetTr) and type(RespawnPlayerAtTransform) == "function" then
		RespawnPlayerAtTransform(targetTr, pid)
		restorePlayerHealthSafe(pid, hp)
	end

	M._active[pid] = {
		playerId = pid,
		sourceBody = possessedBody,
		bodyId = possessedBody,
		proxyBody = possessedBody,
		anchorPos = anchorPos,
		anchorRot = anchorRot,
		cameraRot = entryRot or anchorRot,
		exitSeedPos = entryPos or anchorPos,
		exitSeedRot = entryRot or anchorRot,
		shapeFilters = shapeFilters,
		wasDynamic = wasDynamic,
		wasActive = wasActive,
		prevTool = safeGetPlayerTool(pid),
		shapeCount = validation.shapeCount,
		voxelCount = validation.voxelCount,
		startedAt = now(),
	}

	tickProxy(M._active[pid], pid)

	if HS.domain and HS.domain.events and HS.domain.events.clientAbilityVfx and HS.infra and HS.infra.events and HS.infra.events.emit then
		local pos = anchorPos or Vec(0, 0, 0)
		local ev = HS.domain.events.clientAbilityVfx(mimicId(), pid, pos, Vec(0, 1, 0), pos, 0)
		if ev then
			HS.infra.events.emit(0, ev.type, ev.payload)
		end
	end

	logInfo("Mimic possession started", {
		playerId = pid,
		bodyId = possessedBody,
		shapeCount = validation.shapeCount,
		voxelCount = validation.voxelCount,
	})
	return true, nil
end

--- @summary Stop all active mimic possessions and clear state.
--- @return nil
function M.reset()
	local pids = {}
	for pid in pairs(M._active) do
		pids[#pids + 1] = pid
	end
	for i = 1, #pids do
		M.stop(nil, pids[i], "reset")
	end
	M._active = {}
end

--- @summary Synchronize all active mimic proxies, stopping invalid ones.
--- @param state table The current game state
--- @param frameNow number|nil The current frame time
--- @return nil
function M.sync(state, frameNow)
	local nowT = tonumber(frameNow) or now()
	-- Collect keys first to avoid modifying the table while iterating
	local pids = {}
	for pid in pairs(M._active) do
		pids[#pids + 1] = pid
	end
	for i = 1, #pids do
		local pid = pids[i]
		local rec = M._active[pid]
		if rec then
			local p = tonumber(pid) or 0
			if p <= 0 then
				M._active[pid] = nil
			elseif not isPlayerValid(p) then
				M.stop(state, p, "player_invalid")
			else
				local proxyBody = tonumber(rec.bodyId) or tonumber(rec.proxyBody) or 0
				local proxyValid = isHandleValid(proxyBody)
				if not proxyValid then
					M.stop(state, p, "proxy_missing")
				elseif not isMimicActiveInState(state, p, nowT) then
					M.stop(state, p, "state_inactive")
				else
					tickProxy(rec, p)
				end
			end
		end
	end
end
