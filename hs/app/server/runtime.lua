HS = HS or {}
HS.app = HS.app or {}
HS.app.serverRuntime = HS.app.serverRuntime or {}

local R = HS.app.serverRuntime
R._pendingInitEvents = R._pendingInitEvents or {}

--- @param msg string The warning message to log
--- @param data table|nil Optional structured data for the log entry
--- @return nil
local function logWarn(msg, data)
	if HS.log and HS.log.warn then
		HS.log.warn(msg, data)
	end
end

--- @param msg string The info message to log
--- @param data table|nil Optional structured data for the log entry
--- @return nil
local function logInfo(msg, data)
	if HS.log and HS.log.info then
		HS.log.info(msg, data)
	end
end

--- @return number The current timestamp in seconds
local function now()
	if HS.util and HS.util.time and HS.util.time.now then
		return HS.util.time.now()
	end
	return HS.infra and HS.infra.clock and HS.infra.clock.now and HS.infra.clock.now() or 0
end

--- @param dst table The destination array to append to
--- @param src table|nil The source array to append from
--- @return nil
local function appendAll(dst, src)
	if HS.util and HS.util.table and HS.util.table.appendAll then
		HS.util.table.appendAll(dst, src)
		return
	end
	for i = 1, #(src or {}) do
		dst[#dst + 1] = src[i]
	end
end

--- @param base table|nil The base table of fields
--- @param extra table|nil Additional fields to merge over base
--- @return table The merged table
local function mergeFields(base, extra)
	if HS.util and HS.util.table and HS.util.table.mergeFields then
		return HS.util.table.mergeFields(base, extra)
	end
	local out = {}
	local b = type(base) == "table" and base or {}
	local e = type(extra) == "table" and extra or {}
	for k, v in pairs(b) do
		out[k] = v
	end
	for k, v in pairs(e) do
		out[k] = v
	end
	return out
end

--- @param state table The current game state
--- @return table A flat table of round statistics for logging
local function roundFields(state)
	local stats = {}
	local internal = HS.domain and HS.domain.reducers and HS.domain.reducers.internal
	if internal and internal.roundFormationStats then
		stats = internal.roundFormationStats(state) or {}
	end
	return {
		phase = tostring(state and state.phase or ""),
		setupState = tostring(state and state.setupState or ""),
		round = tonumber(state and state.round) or 0,
		matchActive = (state and state.matchActive) == true,
		players = tonumber(stats.players) or 0,
		assignedSeekers = tonumber(stats.assignedSeekers) or 0,
		assignedHiders = tonumber(stats.assignedHiders) or 0,
		assignedNone = tonumber(stats.assignedNone) or 0,
		baseSeekers = tonumber(stats.baseSeekers) or 0,
		baseHiders = tonumber(stats.baseHiders) or 0,
		baseNone = tonumber(stats.baseNone) or 0,
		aliveSeekers = tonumber(stats.aliveSeekers) or 0,
		aliveHiders = tonumber(stats.aliveHiders) or 0,
		outSeekers = tonumber(stats.outSeekers) or 0,
		outHiders = tonumber(stats.outHiders) or 0,
		outUnassigned = tonumber(stats.outUnassigned) or 0,
		late = tonumber(stats.late) or 0,
		ready = tonumber(stats.ready) or 0,
		maxTeamDiff = tonumber(stats.maxTeamDiff) or 0,
	}
end

--- @param ev table The event to extract a toast key from
--- @return string The toast message key or empty string
local function eventToastKey(ev)
	local payload = type(ev) == "table" and type(ev.payload) == "table" and ev.payload or nil
	local message = payload and payload.message or nil
	if type(message) == "table" then
		return tostring(message.key or "")
	end
	if type(message) == "string" then
		return message
	end
	return ""
end

--- @param events table[] The list of events to search
--- @param key string The toast key to look for
--- @return boolean True if a toast event with the given key exists
local function hasToast(events, key)
	local types = HS.contracts and HS.contracts.eventTypes
	local toastType = (types and types.TOAST) or "ui.toast"
	for i = 1, #(events or {}) do
		local ev = events[i]
		if type(ev) == "table" and ev.type == toastType and eventToastKey(ev) == key then
			return true
		end
	end
	return false
end

--- @param events table[] The list of events to search
--- @param eventType string The event type to find
--- @return table|nil The first matching event or nil
local function findEvent(events, eventType)
	for i = 1, #(events or {}) do
		local ev = events[i]
		if type(ev) == "table" and ev.type == eventType then
			return ev
		end
	end
	return nil
end

--- @return table<string, table> A map of ability ID to ability definition
local function buildAbilityDefs()
	local defs = {}
	local list = (HS.abilities and HS.abilities.list and HS.abilities.list()) or {}
	for i = 1, #list do
		local d = list[i]
		if type(d) == "table" and d.id then
			defs[tostring(d.id)] = HS.util.deepcopy(d)
		end
	end
	return defs
end

--- @param state table The current game state
--- @return table<number, string> A map of player ID to display name
local function playerNamesMap(state)
	local out = {}
	local ids = HS.domain.model.sortedPlayerIds(state)
	for i = 1, #ids do
		local pid = ids[i]
		out[pid] = HS.infra.players.name(pid)
	end
	return out
end

--- @param event table The event to emit to the target client
--- @return nil
local function emitClientEvent(event)
	if type(event) ~= "table" then return end
	if not (HS.infra and HS.infra.events and HS.infra.events.emit) then return end
	HS.infra.events.emit(tonumber(event.target) or 0, event.type, event.payload)
end

--- @param state table The current game state after the events
--- @param prevState table|nil The previous game state before the events
--- @param events table[] The list of events to dispatch
--- @param frameNow number The current frame timestamp
--- @return nil
local function handleEvents(state, prevState, events, frameNow)
	for i = 1, #(events or {}) do
		local ev = events[i]
		if type(ev) == "table" and type(ev.type) == "string" then
			if string.sub(ev.type, 1, 4) == "srv." then
				if HS.infra and HS.infra.effects and HS.infra.effects.handleServerEvent then
					HS.infra.effects.handleServerEvent(state, prevState, ev, frameNow)
				end
			else
				emitClientEvent(ev)
			end
		end
	end
end

--- @param env table The raw command envelope to normalize
--- @param state table The current game state for context
--- @return table The envelope with normalized payload fields
local function normalizeIncomingEnvelope(env, state)
	local T = HS.contracts and HS.contracts.commandTypes
	if not T then return env end

	env.payload = type(env.payload) == "table" and env.payload or {}
	local p = env.payload

	if env.type == T.START_MATCH then
		local inSettings = type(p.settings) == "table" and p.settings or p
		local base = (state and state.settings) or ((HS.settings and HS.settings.defaults and HS.settings.defaults()) or {})
		local normalized = (HS.settings and HS.settings.normalize and HS.settings.normalize(inSettings, base)) or inSettings
		if HS.loadout and HS.loadout.normalize then
			normalized.loadout = HS.loadout.normalize(inSettings.loadout or {}, normalized.loadout)
		end
		env.payload = { settings = normalized }
	elseif env.type == T.UPDATE_LOADOUT then
		local lo = p.loadout or p
		if HS.loadout and HS.loadout.normalize then
			lo = HS.loadout.normalize(lo, state and state.settings and state.settings.loadout)
		end
		env.payload = { loadout = lo }
	elseif env.type == T.UPDATE_ABILITIES_CONFIG then
		local cfg = p.abilitiesConfig or p
		if HS.abilities_config and HS.abilities_config.normalize then
			cfg = HS.abilities_config.normalize(cfg)
		end
		env.payload = { abilitiesConfig = cfg }
	elseif env.type == T.ABILITY then
		local abilityId = tostring(p.abilityId or "")
		local eventName = tostring(p.event or "use")
		local mimicId = (HS.abilities and HS.abilities.ids and HS.abilities.ids.mimicProp) or "mimic_prop"
		env.payload = {
			abilityId = abilityId,
			event = eventName,
			mimicBodyId = math.floor(tonumber(p.mimicBodyId) or 0),
			mimicReason = tostring(p.mimicReason or ""),
		}
		if abilityId == mimicId and eventName == "use" and HS.infra and HS.infra.mimic then
			local phase = tostring(state and state.phase or "")
			local playerState = state and state.players and state.players[env.playerId] or nil
			local mimicDef = HS.abilities and HS.abilities.def and HS.abilities.def(mimicId) or nil
			local AC = HS.abilities_config
			local allowedTeam = playerState and (
				(AC and AC.isAllowedForPlayer and mimicDef and AC.isAllowedForPlayer(state.settings, mimicDef, playerState.team))
				or playerState.team == HS.const.TEAM_HIDERS
			) or false
			local blockedPhase = (phase == HS.const.PHASE_HIDING and playerState and playerState.team == HS.const.TEAM_SEEKERS)
			local canProbe = (phase == HS.const.PHASE_HIDING or phase == HS.const.PHASE_SEEKING)
				and playerState and allowedTeam and not blockedPhase and playerState.out ~= true
			if canProbe then
				local requestedBody = math.floor(tonumber(env.payload.mimicBodyId) or 0)
				if requestedBody > 0 and HS.infra.mimic.validateBody then
					if HS.infra.mimic.isBodyInUse and HS.infra.mimic.isBodyInUse(requestedBody, env.playerId) then
						env.payload.mimicBodyId = 0
						env.payload.mimicReason = "target_in_use"
					else
						local ok, data = HS.infra.mimic.validateBody(state, env.playerId, requestedBody)
						if ok then
							env.payload.mimicBodyId = tonumber(data and data.bodyId) or requestedBody
							env.payload.mimicReason = ""
						else
							env.payload.mimicBodyId = 0
							env.payload.mimicReason = tostring(data and data.reason or "invalid")
						end
					end
				elseif HS.infra.mimic.selectForCommand then
					local sel = HS.infra.mimic.selectForCommand(state, env.playerId)
					local selBody = tonumber(sel and sel.bodyId) or 0
					if selBody > 0 and HS.infra.mimic.isBodyInUse and HS.infra.mimic.isBodyInUse(selBody, env.playerId) then
						env.payload.mimicBodyId = 0
						env.payload.mimicReason = "target_in_use"
					else
						env.payload.mimicBodyId = selBody
						env.payload.mimicReason = tostring(sel and sel.reason or "")
					end
				end
			else
				env.payload.mimicBodyId = 0
				env.payload.mimicReason = "phase_or_role"
			end
		end
	elseif env.type == T.TIME_SYNC then
		env.payload = {
			seq = tonumber(p.seq) or 0,
			clientSentAt = tonumber(p.clientSentAt) or 0,
		}
	elseif env.type == T.TEAM_JOIN then
		env.payload = {
			teamId = math.floor(tonumber(p.teamId) or 0),
		}
	elseif env.type == T.REQUEST_TAG then
		local range = tonumber(state and state.settings and state.settings.tagRangeMeters) or 4.0
		local targetId = 0
		if HS.infra and HS.infra.targeting and HS.infra.targeting.findTagTarget then
			targetId = HS.infra.targeting.findTagTarget(state, env.playerId, range)
		end
		env.payload = { targetId = tonumber(targetId) or 0 }
	elseif env.type == T.APPLY_PRESET then
		env.payload = { presetId = tostring(p.presetId or "") }
	end

	return env
end

--- @param state table The current game state
--- @param frameNow number The current frame timestamp
--- @return table state The updated state after roster sync
--- @return table[] events Events produced by roster changes
local function syncRoster(state, frameNow)
	local events = {}
	local players = HS.infra and HS.infra.players
	if not (players and players.listSorted) then
		return state, events
	end

	local ids = players.listSorted()
	local present = {}
	for i = 1, #ids do
		local pid = tonumber(ids[i]) or 0
		if pid > 0 then
			present[pid] = true
		end
	end

	local added = {}
	for i = 1, #ids do
		local pid = tonumber(ids[i]) or 0
		if pid > 0 and state.players[pid] == nil then
			added[#added + 1] = pid
		end
	end

	local removed = {}
	for _, pid in ipairs(HS.domain.model.sortedPlayerIds(state)) do
		if not present[pid] then
			removed[#removed + 1] = pid
		end
	end

	if #added == 0 and #removed == 0 then
		return state, events
	end

	local nextState, rosterEvents = HS.domain.reducers.command.reduce(state, {
		type = "__roster_sync",
		playerId = 0,
		payload = {
			added = added,
			removed = removed,
			now = frameNow,
		},
	}, { now = frameNow })

	appendAll(events, rosterEvents)
	return nextState, events
end

--- @param state table The current game state
--- @param frameNow number The current frame timestamp
--- @param abilityDefs table Precomputed ability definitions
--- @param names table Precomputed player names map
--- @return table state The updated state after processing commands
--- @return table[] events Events produced by command processing
local function processCommands(state, frameNow, abilityDefs, names)
	local allEvents = {}
	local validate = HS.contracts and HS.contracts.validate
	local T = HS.contracts and HS.contracts.commandTypes
	local envelopes = (HS.net and HS.net.server and HS.net.server.drain and HS.net.server.drain()) or {}
	local hostOnly = {
		[(T and T.START_MATCH) or "start_match"] = true,
		[(T and T.UPDATE_LOADOUT) or "update_loadout"] = true,
		[(T and T.UPDATE_ABILITIES_CONFIG) or "update_abilities_config"] = true,
		[(T and T.APPLY_PRESET) or "apply_preset"] = true,
	}
	local internalOnly = {
		[(T and T.ROSTER_SYNC) or "__roster_sync"] = true,
	}

	for i = 1, #envelopes do
		local raw = envelopes[i]
		local validateFn = validate and validate.commandEnvelope
		local env, err
		if validateFn then
			env, err = validateFn(raw)
		end
		if not env then
			logWarn("Dropped invalid command", { reason = tostring(err) })
		elseif internalOnly[env.type] then
			logWarn("Dropped internal-only command from client", { type = tostring(env.type), playerId = env.playerId })
		else
			if not HS.app.commandDedupe.seen(env.playerId, env.nonce) then
				HS.app.commandDedupe.mark(env.playerId, env.nonce)
				if hostOnly[env.type] and not HS.infra.players.isHost(env.playerId) then
					allEvents[#allEvents + 1] = HS.domain.events.clientToast({ key = "hs.toast.hostOnly" }, 1.4, nil, env.playerId)
				else
					env = normalizeIncomingEnvelope(env, state)
					local nextState, events = HS.domain.reducers.command.reduce(state, env, {
						now = frameNow,
						abilityDefs = abilityDefs,
						playerNames = names,
					})
					state = nextState
					if env.type == ((T and T.APPLY_PRESET) or "apply_preset")
						and HS.settings and HS.settings.writeSavegameSettings
						and type(state.settings) == "table"
					then
						HS.settings.writeSavegameSettings(HS.persist, state.settings)
					end
					appendAll(allEvents, events)
				end
			end
		end
	end

	return state, allEvents
end

--- @summary Initialize the server runtime, reset subsystems, and build initial state.
--- @return nil
function R.init()
	if HS.net and HS.net.server and HS.net.server.init then
		HS.net.server.init()
	end
	if HS.app and HS.app.commandDedupe and HS.app.commandDedupe.reset then
		HS.app.commandDedupe.reset()
	end
	if HS.infra and HS.infra.events and HS.infra.events.reset then
		HS.infra.events.reset()
	end
	if HS.infra and HS.infra.combat and HS.infra.combat.reset then
		HS.infra.combat.reset()
	end
	if HS.infra and HS.infra.mimic and HS.infra.mimic.reset then
		HS.infra.mimic.reset()
	end
	if HS.infra and HS.infra.effects and HS.infra.effects.reset then
		HS.infra.effects.reset()
	end
	if HS.infra and HS.infra.snapshot and HS.infra.snapshot.reset then
		HS.infra.snapshot.reset()
	end

	-- Load the host's saved settings from the registry so that team balance
	-- and other rules are correct during team selection (before Start).
	-- The host IS the server, so the registry has the right values.
	if HS.settings and HS.settings.ensureSavegameDefaults then
		HS.settings.ensureSavegameDefaults(HS.persist)
	end
	local defaults
	if HS.settings and HS.settings.readHostStartPayload then
		defaults = HS.settings.readHostStartPayload(HS.persist)
	else
		defaults = (HS.settings and HS.settings.defaults and HS.settings.defaults()) or {}
	end
	local spawns = (HS.infra and HS.infra.world and HS.infra.world.collectSpawns and HS.infra.world.collectSpawns()) or {
		seekers = {},
		hiders = {},
		spectators = {},
		ffa = {},
	}

	local st = HS.domain.model.newState({ settings = defaults, spawns = spawns })
	if HS.infra and HS.infra.loadout and HS.infra.loadout.reset then
		HS.infra.loadout.reset(st)
	end
	local frameNow = now()
	local rosterEvents
	st, rosterEvents = syncRoster(st, frameNow)
	logInfo("Runtime initialized", mergeFields(roundFields(st), { now = frameNow }))
	HS.app.store.initServer(st)

	-- Teardown forbids ClientCall() inside server.init(); handle server events now
	-- and defer any client events to the first server.tick().
	R._pendingInitEvents = {}
	for i = 1, #(rosterEvents or {}) do
		local ev = rosterEvents[i]
		if type(ev) == "table" and type(ev.type) == "string" then
			if string.sub(ev.type, 1, 4) == "srv." then
				if HS.infra and HS.infra.effects and HS.infra.effects.handleServerEvent then
					HS.infra.effects.handleServerEvent(st, nil, ev, frameNow)
				end
			else
				R._pendingInitEvents[#R._pendingInitEvents + 1] = ev
			end
		end
	end

	if HS.infra and HS.infra.effects and HS.infra.effects.syncState then
		HS.infra.effects.syncState(st, nil, frameNow)
	end
	if HS.srv and HS.srv.syncShared then
		HS.srv.syncShared(st, frameNow)
	elseif HS.infra and HS.infra.snapshot and HS.infra.snapshot.write then
		HS.infra.snapshot.write(st, frameNow)
	end

	server.hs = st
end

--- @summary Clean up server runtime state, mimic proxies, loadouts, and player overrides on unload.
--- @return nil
function R.destroy()
	R._pendingInitEvents = {}
	local st = HS.app.store and HS.app.store.getServer and HS.app.store.getServer() or server.hs
	if HS.infra and HS.infra.mimic and HS.infra.mimic.reset then
		HS.infra.mimic.reset()
	end
	if HS.infra and HS.infra.superstrength and HS.infra.superstrength.reset then
		HS.infra.superstrength.reset()
	end
	if HS.infra and HS.infra.loadout and HS.infra.loadout.reset and type(st) == "table" then
		HS.infra.loadout.reset(st)
	end
	if HS.infra and HS.infra.effects and HS.infra.effects.cleanup then
		HS.infra.effects.cleanup(st)
	end
end

--- @summary Run one server-side tick: sync roster, process commands, and advance game state.
--- @param dt number The delta time since the last tick
--- @return nil
function R.tick(dt)
	local _dt = tonumber(dt) or 0
	local st = HS.app.store.getServer()
	if type(st) ~= "table" then return end

	local frameNow = now()

	-- While waiting in setup, sync host's pre-game drawer settings from registry so clients
	-- see changes in real time (e.g. maxTeamDiff). Once START_MATCH locks settings (countdown/locked),
	-- stop overwriting st.settings. Preserve server-authoritative loadout and abilitiesConfig.
	if tostring(st.phase or "") == HS.const.PHASE_SETUP
		and tostring(st.setupState or "waiting") == "waiting"
		and HS.settings and HS.settings.readHostStartPayload
		and HS.settings.normalize
	then
		local prevLoadout = st.settings and st.settings.loadout
		local prevAbilities = st.settings and st.settings.abilitiesConfig
		local drawerPayload = HS.settings.readHostStartPayload(HS.persist)
		if type(prevLoadout) == "table" then
			drawerPayload.loadout = prevLoadout
		end
		if type(prevAbilities) == "table" then
			drawerPayload.abilitiesConfig = prevAbilities
		end
		st.settings = HS.settings.normalize(drawerPayload, st.settings)
	end

	local prevState = HS.domain.model.clone(st)
	local events = {}

	if type(R._pendingInitEvents) == "table" and #R._pendingInitEvents > 0 then
		appendAll(events, R._pendingInitEvents)
		R._pendingInitEvents = {}
	end

	local rosterEvents
	st, rosterEvents = syncRoster(st, frameNow)
	appendAll(events, rosterEvents)

	local abilityDefs = buildAbilityDefs()
	local names = playerNamesMap(st)

	local commandEvents
	st, commandEvents = processCommands(st, frameNow, abilityDefs, names)
	appendAll(events, commandEvents)

	local tickInput = {
		now = frameNow,
		dt = _dt,
		deaths = (HS.infra and HS.infra.combat and HS.infra.combat.pollDeaths and HS.infra.combat.pollDeaths(st)) or {},
		hurts = (HS.infra and HS.infra.combat and HS.infra.combat.pollHurts and HS.infra.combat.pollHurts()) or {},
		playerNames = names,
	}
	local nextState, tickEvents = HS.domain.reducers.tick.reduce(st, tickInput, {
		now = frameNow,
		abilityDefs = abilityDefs,
	})
	st = nextState
	appendAll(events, tickEvents)

	local nextPhase = tostring(st and st.phase or "")
	local prevPhase = tostring(prevState and prevState.phase or "")
	local nextSetupState = tostring(st and st.setupState or "")
	local prevSetupState = tostring(prevState and prevState.setupState or "")
	local fieldsCache = nil
	local function fields()
		if fieldsCache == nil then
			fieldsCache = roundFields(st)
		end
		return fieldsCache
	end

	if prevSetupState ~= nextSetupState then
		logInfo("Setup state changed", mergeFields(fields(), {
			now = frameNow,
			from = prevSetupState,
			to = nextSetupState,
		}))
	end

	if prevPhase ~= nextPhase then
		logInfo("Phase changed", mergeFields(fields(), {
			now = frameNow,
			from = prevPhase,
			to = nextPhase,
		}))
	end

	if nextPhase ~= prevPhase and nextPhase == HS.const.PHASE_HIDING then
		if HS.infra and HS.infra.combat and HS.infra.combat.suppress then
			HS.infra.combat.suppress(0.75, frameNow)
			logInfo("Death events suppressed after round start", mergeFields(fields(), {
				now = frameNow,
				suppressSeconds = 0.75,
			}))
		end
	end

	if hasToast(events, "hs.toast.needPlayersPerTeam") then
		logWarn("Round start blocked", mergeFields(fields(), {
			now = frameNow,
			prevPhase = prevPhase,
			nextPhase = nextPhase,
		}))
	end
	if hasToast(events, "hs.toast.matchComplete") then
		logInfo("Match reset after round cap", mergeFields(fields(), { now = frameNow }))
	end

	local roundStartedType = (HS.domain and HS.domain.events and HS.domain.events.SRV_ROUND_STARTED) or "srv.round_started"
	if findEvent(events, roundStartedType) then
		logInfo("Round started", mergeFields(fields(), { now = frameNow }))
	end

	local victoryType = (HS.contracts and HS.contracts.eventTypes and HS.contracts.eventTypes.VICTORY) or "ui.victory"
	local victoryEvent = findEvent(events, victoryType)
	if victoryEvent then
		local winner = tostring(victoryEvent.payload and victoryEvent.payload.winner or "")
		logInfo("Round winner decided", mergeFields(fields(), {
			now = frameNow,
			winner = winner,
		}))
	end

	handleEvents(st, prevState, events, frameNow)
	if HS.infra and HS.infra.effects and HS.infra.effects.syncState then
		HS.infra.effects.syncState(st, prevState, frameNow)
	end
	if HS.infra and HS.infra.loadout and HS.infra.loadout.tick then
		HS.infra.loadout.tick(st)
	end
	if HS.infra and HS.infra.superstrength and HS.infra.superstrength.tick then
		HS.infra.superstrength.tick(st, frameNow)
	end

	HS.app.store.setServer(st)
	server.hs = st

	if HS.srv and HS.srv.syncShared then
		HS.srv.syncShared(st, frameNow)
	elseif HS.infra and HS.infra.snapshot and HS.infra.snapshot.write then
		HS.infra.snapshot.write(st, frameNow)
	end
end

--- @summary Run one fixed-step physics update for continuous server-side constraints.
--- @param dt number Physics substep delta time
--- @return nil
function R.update(dt)
	local st = HS.app.store and HS.app.store.getServer and HS.app.store.getServer() or nil
	if type(st) ~= "table" then return end
	if HS.infra and HS.infra.superstrength and HS.infra.superstrength.update then
		HS.infra.superstrength.update(st, tonumber(dt) or 0)
	end
end
