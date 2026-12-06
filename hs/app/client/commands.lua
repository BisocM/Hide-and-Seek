HS = HS or {}
HS.app = HS.app or {}
HS.app.commands = HS.app.commands or {}

local C = HS.app.commands

C._seq = C._seq or 0

--- @param msg string The warning message to log
--- @param data table|nil Optional structured data for the log entry
--- @return nil
local function logWarn(msg, data)
	if HS.log and HS.log.warn then
		HS.log.warn(msg, data)
	end
end

--- @return number The current timestamp in seconds
local function now()
	if HS.util and HS.util.time and HS.util.time.now then
		return HS.util.time.now()
	end
	return (HS.engine and HS.engine.now and HS.engine.now()) or 0
end

--- @return number The local player's ID or 0 if unavailable
local function localPlayerId()
	return (HS.engine and HS.engine.localPlayerId and HS.engine.localPlayerId()) or 0
end

--- @param commandType string The command type identifier
--- @param playerId number The player ID for the envelope
--- @param payload table|nil The command payload data
--- @param clientTime number|nil The client timestamp, defaults to now()
--- @return table|nil envelope The validated command envelope, or nil on failure
--- @return string|nil err Error message if envelope creation failed
local function buildEnvelope(commandType, playerId, payload, clientTime)
	local validate = HS.contracts and HS.contracts.validate
	local T = HS.contracts and HS.contracts.commandTypes
	if not (T and T.isKnown and T.isKnown(commandType)) then
		return nil, "unknown command type"
	end

	local pid = tonumber(playerId) or 0
	if pid <= 0 then
		return nil, "invalid player id"
	end

	local t = tonumber(clientTime)
	if t == nil then t = now() end
	C._seq = (tonumber(C._seq) or 0) + 1

	local env = {
		id = string.format("cmd:%d:%d:%d", pid, math.floor(t * 1000), C._seq),
		type = commandType,
		playerId = pid,
		clientTime = t,
		payload = type(payload) == "table" and payload or {},
		nonce = string.format("%d:%d:%d", pid, math.floor(t * 1000), C._seq),
	}

	local validateFn = validate and validate.commandEnvelope
	local normalized, err
	if validateFn then
		normalized, err = validateFn(env)
	end
	if not normalized then
		return nil, err or "invalid command envelope"
	end
	return normalized, nil
end

--- @param playerId number The player ID sending the envelope
--- @param env table The validated command envelope to send
--- @return boolean True if the server call succeeded
local function sendEnvelope(playerId, env)
	if not (HS.engine and HS.engine.serverCall) then
		return false
	end
	return HS.engine.serverCall("server.hs_command", playerId, env) == true
end

--- @summary Send a command envelope to the server.
--- @param commandType string The command type identifier
--- @param payload table|nil The command payload data
--- @param playerId number|nil The player ID, defaults to local player
--- @param clientTime number|nil The client timestamp, defaults to now()
--- @return boolean True if the command was sent successfully
function C.send(commandType, payload, playerId, clientTime)
	local pid = tonumber(playerId)
	if pid == nil or pid <= 0 then
		pid = localPlayerId()
	end
	if pid <= 0 then
		logWarn("Unable to send command without local player id", { type = tostring(commandType or "") })
		return false
	end

	local env, err = buildEnvelope(commandType, pid, payload, clientTime)
	if not env then
		logWarn("Failed to build command envelope", { type = tostring(commandType or ""), err = tostring(err) })
		return false
	end
	return sendEnvelope(pid, env)
end

--- @summary Send a start_match command to begin a new match.
--- @param payload table|nil Match settings to include in the command
--- @param playerId number|nil The player ID, defaults to local player
--- @param clientTime number|nil The client timestamp
--- @return boolean True if the command was sent successfully
function C.startMatch(payload, playerId, clientTime)
	local T = HS.contracts and HS.contracts.commandTypes
	return C.send(T and T.START_MATCH or "start_match", { settings = payload or {} }, playerId, clientTime)
end

--- @summary Send a request_tag command to attempt tagging another player.
--- @param playerId number|nil The player ID, defaults to local player
--- @param clientTime number|nil The client timestamp
--- @return boolean True if the command was sent successfully
function C.requestTag(playerId, clientTime)
	local T = HS.contracts and HS.contracts.commandTypes
	return C.send(T and T.REQUEST_TAG or "request_tag", {}, playerId, clientTime)
end

--- @summary Send an ability command for the specified ability and event.
--- @param abilityId string The ability identifier
--- @param event string The ability event type (e.g. "use")
--- @param playerId number|nil The player ID, defaults to local player
--- @param clientTime number|nil The client timestamp
--- @param extraPayload table|nil Additional payload fields to merge
--- @return boolean True if the command was sent successfully
function C.ability(abilityId, event, playerId, clientTime, extraPayload)
	local T = HS.contracts and HS.contracts.commandTypes
	local payload = {
		abilityId = tostring(abilityId or ""),
		event = tostring(event or "use"),
	}
	if type(extraPayload) == "table" then
		for k, v in pairs(extraPayload) do
			local key = tostring(k or "")
			if key ~= "abilityId" and key ~= "event" then
				payload[key] = v
			end
		end
	end
	return C.send(T and T.ABILITY or "ability", payload, playerId, clientTime)
end

--- @summary Send a time_sync command for client-server clock synchronization.
--- @param seq number The sync sequence number
--- @param clientSentAt number The client timestamp when the sync was initiated
--- @param playerId number|nil The player ID, defaults to local player
--- @param clientTime number|nil The client timestamp for the envelope
--- @return boolean True if the command was sent successfully
function C.timeSync(seq, clientSentAt, playerId, clientTime)
	local T = HS.contracts and HS.contracts.commandTypes
	return C.send(T and T.TIME_SYNC or "time_sync", {
		seq = tonumber(seq) or 0,
		clientSentAt = tonumber(clientSentAt) or 0,
	}, playerId, clientTime)
end

--- @summary Send an update_loadout command to change the match loadout.
--- @param loadout table The loadout configuration to apply
--- @param playerId number|nil The player ID, defaults to local player
--- @param clientTime number|nil The client timestamp
--- @return boolean True if the command was sent successfully
function C.updateLoadout(loadout, playerId, clientTime)
	local T = HS.contracts and HS.contracts.commandTypes
	local ok = C.send(T and T.UPDATE_LOADOUT or "update_loadout", {
		loadout = type(loadout) == "table" and loadout or {},
	}, playerId, clientTime)
	if HS.log and HS.log.debug then
		HS.log.debug("updateLoadout command sent", {
			sent = ok ~= false,
			enabled = type(loadout) == "table" and loadout.enabled or nil,
		})
	end
	return ok
end

--- @summary Send an update_abilities_config command to change the abilities configuration.
--- @param config table The abilities configuration to apply
--- @param playerId number|nil The player ID, defaults to local player
--- @param clientTime number|nil The client timestamp
--- @return boolean True if the command was sent successfully
function C.updateAbilitiesConfig(config, playerId, clientTime)
	local T = HS.contracts and HS.contracts.commandTypes
	local ok = C.send(T and T.UPDATE_ABILITIES_CONFIG or "update_abilities_config", {
		abilitiesConfig = type(config) == "table" and config or {},
	}, playerId, clientTime)
	if HS.log and HS.log.debug then
		HS.log.debug("updateAbilitiesConfig command sent", {
			sent = ok ~= false,
		})
	end
	return ok
end

--- @summary Send a team_join command to join or leave a team.
--- @param teamId number The team ID to join (0 to leave current team)
--- @param playerId number|nil The player ID, defaults to local player
--- @param clientTime number|nil The client timestamp
--- @return boolean True if the command was sent successfully
function C.teamJoin(teamId, playerId, clientTime)
	local T = HS.contracts and HS.contracts.commandTypes
	return C.send(T and T.TEAM_JOIN or "team_join", {
		teamId = tonumber(teamId) or 0,
	}, playerId, clientTime)
end

--- @summary Send a taunt command for an alive hider to play an audible whistle.
--- @param playerId number|nil The player ID, defaults to local player
--- @param clientTime number|nil The client timestamp
--- @return boolean True if the command was sent successfully
function C.taunt(playerId, clientTime)
	local T = HS.contracts and HS.contracts.commandTypes
	return C.send(T and T.TAUNT or "taunt", {}, playerId, clientTime)
end

--- @summary Send an apply_preset command (host-only) to switch match rules and ability balance.
--- @param presetId string The preset identifier to apply
--- @param playerId number|nil The player ID, defaults to local player
--- @param clientTime number|nil The client timestamp
--- @return boolean True if the command was sent successfully
function C.applyPreset(presetId, playerId, clientTime)
	local T = HS.contracts and HS.contracts.commandTypes
	return C.send(T and T.APPLY_PRESET or "apply_preset", {
		presetId = tostring(presetId or ""),
	}, playerId, clientTime)
end
