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

--- @param playerId number The player ID to validate
--- @return boolean True if player is valid
local function isPlayerValid(playerId)
	return HS.infra and HS.infra.players and HS.infra.players.isValid and HS.infra.players.isValid(playerId) == true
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
	if toolId == "" or not isPlayerValid(playerId) then return false end
	if type(SetToolEnabled) ~= "function" then return false end

	SetToolEnabled(toolId, enabled, playerId)
	log("SetToolEnabled", { tool = toolId, on = enabled, pid = playerId })
	return true
end

--- @summary Get the currently equipped tool for a player.
--- @param playerId number The player ID to query
--- @return string The equipped tool ID or empty string
function T.getEquipped(playerId)
	playerId = tonumber(playerId) or 0
	if not isPlayerValid(playerId) then return "" end
	if type(GetPlayerTool) ~= "function" then return "" end

	return tostring(GetPlayerTool(playerId) or "")
end

--- @summary Force-equip a tool for a player.
--- @param playerId number The player ID
--- @param toolId string The tool to equip
--- @return boolean True if the operation succeeded
function T.setEquipped(playerId, toolId)
	playerId = tonumber(playerId) or 0
	toolId = tostring(toolId or "")
	if not isPlayerValid(playerId) then return false end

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
	if toolId == "" or not isPlayerValid(playerId) then return false end
	if type(SetToolAmmo) ~= "function" then return false end

	SetToolAmmo(toolId, ammo, playerId)
	return true
end
