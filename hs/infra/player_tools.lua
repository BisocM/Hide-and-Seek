HS = HS or {}
HS.infra = HS.infra or {}
HS.infra.playerTools = HS.infra.playerTools or {}

local T = HS.infra.playerTools

--- @param msg string The debug message
--- @param data table|nil Optional structured data
--- @return nil
local function log(msg, data)
	if HS.log and HS.log.debug then
		HS.log.debug(msg, data)
	end
end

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

--- @summary Enable or disable a tool for a specific player.
--- @param toolId string The tool identifier
--- @param enabled boolean Whether to enable or disable
--- @param playerId number The target player ID
--- @return boolean True if the operation succeeded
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

--- @summary Get the currently equipped tool for a player.
--- @param playerId number The player ID to query
--- @return string The equipped tool ID or empty string
function T.getEquipped(playerId)
	playerId = tonumber(playerId) or 0
	if playerId <= 0 then return "" end

	local ok, v = pcall(GetPlayerTool, playerId)
	if not ok then return "" end
	return tostring(v or "")
end

--- @summary Force-equip a tool for a player.
--- @param playerId number The player ID
--- @param toolId string The tool to equip
--- @return boolean True if the operation succeeded
function T.setEquipped(playerId, toolId)
	playerId = tonumber(playerId) or 0
	toolId = tostring(toolId or "")
	if playerId <= 0 then return false end

	-- MP 2.0: parameter order is (toolId, playerId), not (playerId, toolId)
	if type(SetPlayerTool) ~= "function" then return false end
	SetPlayerTool(toolId, playerId)
	log("SetPlayerTool", { pid = playerId, tool = toolId })
	return true
end

--- @summary Set ammo for a tool for a specific player.
--- @param toolId string The tool identifier
--- @param ammo number The ammo count to set
--- @param playerId number The target player ID
--- @return boolean True if the operation succeeded
function T.setAmmo(toolId, ammo, playerId)
	toolId = tostring(toolId or "")
	ammo = tonumber(ammo) or 0
	playerId = tonumber(playerId) or 0
	if toolId == "" then return false end
	if playerId <= 0 then return false end

	SetToolAmmo(toolId, ammo, playerId)
	return true
end

