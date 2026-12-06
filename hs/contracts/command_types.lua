HS = HS or {}
HS.contracts = HS.contracts or {}
HS.contracts.commandTypes = HS.contracts.commandTypes or {}

local T = HS.contracts.commandTypes

T.START_MATCH = "start_match"
T.REQUEST_TAG = "request_tag"
T.ABILITY = "ability"
T.TAUNT = "taunt"
T.APPLY_PRESET = "apply_preset"
T.TIME_SYNC = "time_sync"
T.UPDATE_LOADOUT = "update_loadout"
T.TEAM_JOIN = "team_join"
T.UPDATE_ABILITIES_CONFIG = "update_abilities_config"
T.ROSTER_SYNC = "__roster_sync"

local _known = {
	[T.START_MATCH] = true,
	[T.REQUEST_TAG] = true,
	[T.ABILITY] = true,
	[T.TAUNT] = true,
	[T.APPLY_PRESET] = true,
	[T.TIME_SYNC] = true,
	[T.UPDATE_LOADOUT] = true,
	[T.UPDATE_ABILITIES_CONFIG] = true,
	[T.TEAM_JOIN] = true,
	[T.ROSTER_SYNC] = true,
}

--- @summary Check whether a value is a recognized command type.
--- @param v string|nil The command type string to check
--- @return boolean True if the value matches a known command type
function T.isKnown(v)
	return _known[tostring(v or "")] == true
end
