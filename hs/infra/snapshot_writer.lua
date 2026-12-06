HS = HS or {}
HS.infra = HS.infra or {}
HS.infra.snapshot = HS.infra.snapshot or {}

local W = HS.infra.snapshot

W._revision = W._revision or 0
W._lastSig = W._lastSig or nil
W._lastWrittenAt = W._lastWrittenAt or -999
W.HEARTBEAT_SECONDS = W.HEARTBEAT_SECONDS or 0.5
W.VERSION = W.VERSION or 1
W.SCHEMA = W.SCHEMA or ((HS.contracts and HS.contracts.schemas and HS.contracts.schemas.SNAPSHOT_SCHEMA) or "hs.snapshot.v1")

--- @param msg string The error message
--- @param data table|nil Optional structured data
--- @return nil
local function logError(msg, data)
	if HS.log and HS.log.error then
		HS.log.error(msg, data)
	end
end

--- @param settings table|nil The settings table to copy
--- @return table A deep copy of the settings or empty table
local function copySettings(settings)
	if HS.util and HS.util.deepcopy then
		return HS.util.deepcopy(settings or {})
	end
	return settings or {}
end

--- @param state table The current game state
--- @return table, table Maps of readyAt and armedUntil keyed by abilityId then playerId
local function collectAbilityMaps(state)
	local readyAt = {}
	local armedUntil = {}
	local ids = HS.domain.model.sortedPlayerIds(state)
	for i = 1, #ids do
		local pid = ids[i]
		local p = state.players[pid]
		if p and type(p.abilities) == "table" then
			for abilityId, ab in pairs(p.abilities) do
				abilityId = tostring(abilityId or "")
				if abilityId ~= "" then
					readyAt[abilityId] = readyAt[abilityId] or {}
					armedUntil[abilityId] = armedUntil[abilityId] or {}
					readyAt[abilityId][pid] = tonumber(ab and ab.readyAt) or 0
					armedUntil[abilityId][pid] = tonumber(ab and ab.armedUntil) or 0
				end
			end
		end
	end
	return readyAt, armedUntil
end

--- @param state table The current game state
--- @param serverNow number The current server time
--- @return table The snapshot table for shared state
local function buildSnapshot(state, serverNow)
	local players = {
		teamOf = {},
		baseTeamOf = {},
		readyOf = {},
		outOf = {},
		statsOf = {},
	}

	for _, pid in ipairs(HS.domain.model.sortedPlayerIds(state)) do
		local p = state.players[pid]
		if p then
			players.teamOf[pid] = tonumber(p.team) or 0
			players.baseTeamOf[pid] = tonumber(p.baseTeam) or 0
			players.readyOf[pid] = p.ready == true
			players.outOf[pid] = p.out == true
			local st = type(p.stats) == "table" and p.stats or {}
			players.statsOf[pid] = {
				tags = tonumber(st.tags) or 0,
				kills = tonumber(st.kills) or 0,
				survivals = tonumber(st.survivals) or 0,
				taunts = tonumber(st.taunts) or 0,
			}
		end
	end

	local seekers = HS.domain.model.countAlive(state, HS.const.TEAM_SEEKERS)
	local hiders = HS.domain.model.countAlive(state, HS.const.TEAM_HIDERS)
	local readyAt, armedUntil = collectAbilityMaps(state)

	W._revision = (tonumber(W._revision) or 0) + 1

	return {
		meta = {
			version = W.VERSION,
			schema = W.SCHEMA,
			revision = W._revision,
			serverNow = tonumber(serverNow) or 0,
		},
		match = {
			phase = tostring(state.phase or HS.const.PHASE_SETUP),
			phaseEndsAt = tonumber(state.phaseEndsAt) or 0,
			round = tonumber(state.round) or 0,
			lastWinner = tostring(state.lastWinner or ""),
			matchActive = state.matchActive == true,
			scoreSeekers = tonumber(state.scoreSeekers) or 0,
			scoreHiders = tonumber(state.scoreHiders) or 0,
			hidersRemaining = hiders,
			seekersCount = seekers,
		},
		players = players,
		abilities = {
			readyAt = readyAt,
			armedUntil = armedUntil,
		},
		settings = copySettings(state.settings),
		uiHints = {
			gameIsSetup = tostring(state.phase or "") ~= HS.const.PHASE_SETUP,
			taggingEnabled = state.settings and state.settings.taggingEnabled == true,
			tagOnlyMode = state.settings and state.settings.tagOnlyMode == true,
			setupState = tostring(state.setupState or "waiting"),
			setupEndsAt = tonumber(state.setupEndsAt) or 0,
			superstrengthHoldOf = (HS.infra.superstrength and HS.infra.superstrength.activeFallbackMap and HS.infra.superstrength.activeFallbackMap()) or {},
		},
	}
	end

--- @param v any Value to serialize deterministically
--- @param out table Output string array buffer
--- @return nil
local function serializeValue(v, out)
	local tv = type(v)
	if tv == "table" then
		out[#out + 1] = "{"
		local keys = {}
		for k in pairs(v) do
			keys[#keys + 1] = k
		end
		table.sort(keys, function(a, b)
			local ta, tb = type(a), type(b)
			if ta ~= tb then return ta < tb end
			if ta == "number" or ta == "string" then return a < b end
			return tostring(a) < tostring(b)
		end)
		for i = 1, #keys do
			local k = keys[i]
			out[#out + 1] = tostring(k)
			out[#out + 1] = "="
			serializeValue(v[k], out)
			out[#out + 1] = ";"
		end
		out[#out + 1] = "}"
	elseif tv == "number" then
		out[#out + 1] = string.format("%.4f", v)
	else
		out[#out + 1] = tostring(v)
	end
end

--- @param sh table Snapshot payload without meta
--- @return string Deterministic content signature
local function snapshotSignature(sh)
	local out = {}
	serializeValue(sh.match, out)
	serializeValue(sh.players, out)
	serializeValue(sh.abilities, out)
	serializeValue(sh.settings, out)
	serializeValue(sh.uiHints, out)
	return table.concat(out)
end

--- @summary Reset the snapshot revision counter and change-detection cache.
--- @return nil
function W.reset()
	W._revision = 0
	W._lastSig = nil
	W._lastWrittenAt = -999
end

--- @summary Build, validate, and write a snapshot to shared state when changed or on heartbeat.
--- @param state table The current game state
--- @param serverNow number The current server time
--- @return boolean True if the snapshot is valid and synchronized
function W.write(state, serverNow)
	if type(state) ~= "table" then return false end
	local nowT = tonumber(serverNow) or 0
	local sh = buildSnapshot(state, nowT)
	local sig = snapshotSignature(sh)
	local elapsed = math.abs(nowT - (tonumber(W._lastWrittenAt) or -999))
	if shared.hs ~= nil and W._lastSig ~= nil and sig == W._lastSig and elapsed < (tonumber(W.HEARTBEAT_SECONDS) or 0.5) then
		-- Undo unused revision bump when skipping an identical write within heartbeat window.
		W._revision = math.max(0, (tonumber(W._revision) or 1) - 1)
		return true
	end
	local validate = HS.contracts and HS.contracts.validate
	if validate and validate.snapshot then
		local ok, err = validate.snapshot(sh)
		if not ok then
			W._revision = math.max(0, (tonumber(W._revision) or 1) - 1)
			logError("Snapshot validation failed", { reason = tostring(err) })
			return false
		end
	end
	shared.hs = sh
	W._lastSig = sig
	W._lastWrittenAt = nowT
	return true
end
