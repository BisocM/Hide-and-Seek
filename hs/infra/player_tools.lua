HS = HS or {}
HS.infra = HS.infra or {}
HS.infra.playerTools = HS.infra.playerTools or {}

local T = HS.infra.playerTools

local function log(msg, data)
	if HS.log and HS.log.debug then
		HS.log.debug(msg, data)
	end
end

local function logInfo(msg, data)
	if HS.log and HS.log.info then
		HS.log.info(msg, data)
	end
end

local function logWarn(msg, data)
	if HS.log and HS.log.warn then
		HS.log.warn(msg, data)
	end
end

--- Enable or disable a tool for a specific player.
-- MP 2.0 API: SetToolEnabled(toolId, enabled, playerId)
function T.setEnabled(toolId, enabled, playerId)
	enabled = enabled == true
	toolId = tostring(toolId or "")
	playerId = tonumber(playerId) or 0
	if toolId == "" then return false end
	if playerId <= 0 then return false end

	local ok = pcall(SetToolEnabled, toolId, enabled, playerId)
	if ok then
		log("SetToolEnabled", { tool = toolId, on = enabled, pid = playerId })
		return true
	end
	logWarn("SetToolEnabled failed", { tool = toolId, on = enabled, pid = playerId })
	return false
end

--- Get the currently equipped tool for a player.
-- MP 2.0 API: GetPlayerTool(playerId)
function T.getEquipped(playerId)
	playerId = tonumber(playerId) or 0
	if playerId <= 0 then return "" end

	local ok, v = pcall(GetPlayerTool, playerId)
	if not ok then return "" end
	return tostring(v or "")
end

--- Force-equip a tool for a player.
-- MP 2.0 API: SetPlayerTool(toolId, playerId)
function T.setEquipped(playerId, toolId)
	playerId = tonumber(playerId) or 0
	toolId = tostring(toolId or "")
	if playerId <= 0 then return false end

	-- MP 2.0: parameter order is (toolId, playerId), not (playerId, toolId)
	local ok = pcall(SetPlayerTool, toolId, playerId)
	if ok then
		log("SetPlayerTool", { pid = playerId, tool = toolId })
		return true
	end
	logWarn("SetPlayerTool failed", { pid = playerId, tool = toolId })
	return false
end

--- Set ammo for a tool for a specific player.
-- MP 2.0 API: SetToolAmmo(toolId, ammo, playerId)
function T.setAmmo(toolId, ammo, playerId)
	toolId = tostring(toolId or "")
	ammo = tonumber(ammo) or 0
	playerId = tonumber(playerId) or 0
	if toolId == "" then return false end
	if playerId <= 0 then return false end

	local ok = pcall(SetToolAmmo, toolId, ammo, playerId)
	if ok then return true end
	logWarn("SetToolAmmo failed", { tool = toolId, pid = playerId })
	return false
end

