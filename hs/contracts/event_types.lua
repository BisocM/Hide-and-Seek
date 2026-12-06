HS = HS or {}
HS.contracts = HS.contracts or {}
HS.contracts.eventTypes = HS.contracts.eventTypes or {}

local T = HS.contracts.eventTypes

T.TOAST = "ui.toast"
T.VICTORY = "ui.victory"
T.FEED_CAUGHT = "ui.feed_caught"
T.ABILITY_VFX = "vfx.ability"
T.FOOTPRINT_SCAN = "vfx.footprints"
T.TIME_SYNC = "time.sync"

T.SRV_ROUND_STARTED = "srv.round_started"
T.SRV_PLAYER_TO_SPECTATOR = "srv.player_to_spectator"
T.SRV_PLAYER_TO_TEAM = "srv.player_to_team"
T.SRV_RESTORE_HEALTH = "srv.restore_health"
T.SRV_ABILITY_EXECUTE = "srv.ability_execute"
T.SRV_TAUNT_EXECUTE = "srv.taunt_execute"
T.SRV_PHASE_CHANGED = "srv.phase_changed"

local _known = {
	[T.TOAST] = true,
	[T.VICTORY] = true,
	[T.FEED_CAUGHT] = true,
	[T.ABILITY_VFX] = true,
	[T.FOOTPRINT_SCAN] = true,
	[T.TIME_SYNC] = true,
	[T.SRV_ROUND_STARTED] = true,
	[T.SRV_PLAYER_TO_SPECTATOR] = true,
	[T.SRV_PLAYER_TO_TEAM] = true,
	[T.SRV_RESTORE_HEALTH] = true,
	[T.SRV_ABILITY_EXECUTE] = true,
	[T.SRV_TAUNT_EXECUTE] = true,
	[T.SRV_PHASE_CHANGED] = true,
}

--- @summary Check whether a value is a recognized event type.
--- @param v string|nil The event type string to check
--- @return boolean True if the value matches a known event type
function T.isKnown(v)
	return _known[tostring(v or "")] == true
end
