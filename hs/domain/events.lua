HS = HS or {}
HS.domain = HS.domain or {}
HS.domain.events = HS.domain.events or {}

local E = HS.domain.events

E.SRV_ROUND_STARTED = "srv.round_started"
E.SRV_PLAYER_TO_SPECTATOR = "srv.player_to_spectator"
E.SRV_PLAYER_TO_TEAM = "srv.player_to_team"
E.SRV_RESTORE_HEALTH = "srv.restore_health"
E.SRV_ABILITY_EXECUTE = "srv.ability_execute"
E.SRV_TAUNT_EXECUTE = "srv.taunt_execute"
E.SRV_PHASE_CHANGED = "srv.phase_changed"

--- @summary Create a UI toast event envelope for one or all clients.
--- @param message string|table The toast message or localization key table
--- @param seconds number|nil Display duration in seconds, defaults to 1.2
--- @param params table|nil Optional parameters for message interpolation
--- @param target number|nil Target player ID, 0 for broadcast
--- @return table The toast event envelope
function E.clientToast(message, seconds, params, target)
	local types = HS.contracts and HS.contracts.eventTypes
	return {
		type = types and types.TOAST or "ui.toast",
		target = tonumber(target) or 0,
		payload = {
			message = message,
			seconds = tonumber(seconds) or 1.2,
			params = params,
		},
	}
end

--- @summary Create a UI victory event envelope announcing the round winner.
--- @param winner string The winning side identifier
--- @param target number|nil Target player ID, 0 for broadcast
--- @return table The victory event envelope
function E.clientVictory(winner, target)
	local types = HS.contracts and HS.contracts.eventTypes
	return {
		type = types and types.VICTORY or "ui.victory",
		target = tonumber(target) or 0,
		payload = { winner = tostring(winner or "") },
	}
end

--- @summary Create a kill/catch feed event envelope for the UI.
--- @param attackerId number The attacker player ID
--- @param victimId number The victim player ID
--- @param method string The elimination method ("tag", "kill", or "self")
--- @param cause string The cause of death description
--- @param attackerName string The display name of the attacker
--- @param victimName string The display name of the victim
--- @param target number|nil Target player ID, 0 for broadcast
--- @return table The feed caught event envelope
function E.clientFeed(attackerId, victimId, method, cause, attackerName, victimName, target)
	local types = HS.contracts and HS.contracts.eventTypes
	method = tostring(method or "kill")
	local v = tonumber(victimId) or 0
	local a = tonumber(attackerId) or 0
	if a <= 0 and method == "self" then
		a = v
	end
	return {
		type = types and types.FEED_CAUGHT or "ui.feed_caught",
		target = tonumber(target) or 0,
		payload = {
			attackerId = a,
			victimId = v,
			method = method,
			cause = tostring(cause or ""),
			attackerName = tostring(attackerName or ""),
			victimName = tostring(victimName or ""),
		},
	}
end

--- @summary Create a time synchronization event envelope for a specific client.
--- @param playerId number The target player ID to sync
--- @param seq number The sync sequence number
--- @param serverNow number The current server timestamp
--- @param clientSentAt number The client-side timestamp when the sync was requested
--- @return table The time sync event envelope
function E.clientTimeSync(playerId, seq, serverNow, clientSentAt)
	local types = HS.contracts and HS.contracts.eventTypes
	return {
		type = types and types.TIME_SYNC or "time.sync",
		target = tonumber(playerId) or 0,
		payload = {
			seq = tonumber(seq) or 0,
			serverNow = tonumber(serverNow) or 0,
			clientSentAt = tonumber(clientSentAt) or 0,
		},
	}
end

--- @summary Create an ability VFX event envelope for visual effect playback on clients.
--- @param abilityId string The ability identifier
--- @param sourcePlayerId number The player who used the ability
--- @param pos table|nil The origin position vector {x, y, z}
--- @param dir table|nil The direction vector {x, y, z}
--- @param pos2 table|nil An optional secondary position vector, defaults to pos
--- @param target number|nil Target player ID, 0 for broadcast
--- @return table The ability VFX event envelope
function E.clientAbilityVfx(abilityId, sourcePlayerId, pos, dir, pos2, target)
	local types = HS.contracts and HS.contracts.eventTypes
	pos = type(pos) == "table" and pos or Vec(0, 0, 0)
	dir = type(dir) == "table" and dir or Vec(0, 0, 0)
	pos2 = type(pos2) == "table" and pos2 or pos
	return {
		type = types and types.ABILITY_VFX or "vfx.ability",
		target = tonumber(target) or 0,
		payload = {
			abilityId = tostring(abilityId or ""),
			sourcePlayerId = tonumber(sourcePlayerId) or 0,
			x = tonumber(pos[1]) or 0,
			y = tonumber(pos[2]) or 0,
			z = tonumber(pos[3]) or 0,
			dx = tonumber(dir[1]) or 0,
			dy = tonumber(dir[2]) or 0,
			dz = tonumber(dir[3]) or 0,
			x2 = tonumber(pos2[1]) or 0,
			y2 = tonumber(pos2[2]) or 0,
			z2 = tonumber(pos2[3]) or 0,
		},
	}
end

--- @summary Create a targeted footprint scan VFX event envelope for a scanning player.
--- @param targetPlayerId number The scanning player ID who receives the trail data
--- @param points table Array of footprint sample tables {x, y, z, fx, fz, age, side}
--- @param durationSeconds number How long the scan overlay remains visible
--- @param maxAgeSeconds number Maximum age of footprints for color normalization
--- @return table The footprint scan event envelope
function E.clientFootprintScan(targetPlayerId, points, durationSeconds, maxAgeSeconds)
	local types = HS.contracts and HS.contracts.eventTypes
	return {
		type = types and types.FOOTPRINT_SCAN or "vfx.footprints",
		target = tonumber(targetPlayerId) or 0,
		payload = {
			points = type(points) == "table" and points or {},
			duration = tonumber(durationSeconds) or 6.0,
			maxAge = tonumber(maxAgeSeconds) or 16.0,
		},
	}
end
