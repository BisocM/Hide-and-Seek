HS = HS or {}
HS.domain = HS.domain or {}
HS.domain.model = HS.domain.model or {}

local M = HS.domain.model

--- @param v any The value to clamp
--- @param minV number The minimum allowed integer value
--- @param maxV number The maximum allowed integer value
--- @return integer The clamped integer value
local function clampInt(v, minV, maxV)
	local n = math.floor(tonumber(v) or 0)
	if n < minV then return minV end
	if n > maxV then return maxV end
	return n
end

--- @return table The default match settings table
local function defaultSettings()
	local base = (HS.settings and HS.settings.defaults and HS.settings.defaults()) or {}
	base.loadout = base.loadout or { enabled = false, tools = {}, assign = {} }
	return base
end

--- @param input table|nil The settings table to copy from
--- @return table A new settings table merged with defaults
local function copySettings(input)
	local inS = type(input) == "table" and input or {}
	local out = defaultSettings()
	for k, v in pairs(inS) do
		out[k] = v
	end
	return out
end

--- @summary Create a fresh player state with default values.
--- @return table A new player state table with team, ready, out, late, abilities, and stats fields
function M.newPlayerState()
	return {
		team = 0,
		baseTeam = 0,
		ready = false,
		out = false,
		late = false,
		tauntReadyAt = 0,
		lastAutoTauntAt = 0,
		abilities = {},
		stats = {
			tags = 0,
			kills = 0,
			survivals = 0,
			taunts = 0,
		},
	}
end

--- @summary Create a fresh game state with default match fields and optional overrides.
--- @param opts table|nil Options table with optional settings and spawns overrides
--- @return table A new game state table
function M.newState(opts)
	opts = type(opts) == "table" and opts or {}
		local st = {
			players = {},
			settings = copySettings(opts.settings),
			phase = (HS.const and HS.const.PHASE_SETUP) or "setup",
			setupState = "waiting",
			setupEndsAt = 0,
			phaseEndsAt = 0,
			seekerGraceEndsAt = 0,
			matchActive = false,
		round = 0,
		lastWinner = "",
		scoreSeekers = 0,
		scoreHiders = 0,
		spawns = type(opts.spawns) == "table" and opts.spawns or {
			seekers = {},
			hiders = {},
			spectators = {},
			ffa = {},
		},
	}
	return st
end

--- @summary Deep-copy a state table, using HS.util.deepcopy when available.
--- @param state table The state table to clone
--- @return table A deep copy of the state
function M.clone(state)
	if HS.util and HS.util.deepcopy then
		return HS.util.deepcopy(state)
	end
	-- Recursive fallback when HS.util.deepcopy is unavailable
	local function recurse(t)
		if type(t) ~= "table" then return t end
		local copy = {}
		for k, v in pairs(t) do
			copy[k] = type(v) == "table" and recurse(v) or v
		end
		return copy
	end
	return recurse(state or {})
end

--- @summary Get or create a player entry in the state, initializing defaults if needed.
--- @param state table The game state table
--- @param playerId number The player ID to look up or create
--- @return table|nil The player state table, or nil if state or playerId is invalid
function M.ensurePlayer(state, playerId)
	if type(state) ~= "table" then return nil end
	state.players = state.players or {}
	local pid = tonumber(playerId) or 0
	if pid <= 0 then return nil end
	if state.players[pid] == nil then
		state.players[pid] = M.newPlayerState()
	end
	local p = state.players[pid]
	if type(p.abilities) ~= "table" then
		p.abilities = {}
	end
	if type(p.stats) ~= "table" then
		p.stats = { tags = 0, kills = 0, survivals = 0, taunts = 0 }
	else
		p.stats.tags = tonumber(p.stats.tags) or 0
		p.stats.kills = tonumber(p.stats.kills) or 0
		p.stats.survivals = tonumber(p.stats.survivals) or 0
		p.stats.taunts = tonumber(p.stats.taunts) or 0
	end
	p.tauntReadyAt = tonumber(p.tauntReadyAt) or 0
	p.lastAutoTauntAt = tonumber(p.lastAutoTauntAt) or 0
	return p
end

--- @summary Return a sorted list of all positive player IDs in the state.
--- @param state table The game state table
--- @return table A sorted array of player ID numbers
function M.sortedPlayerIds(state)
	local ids = {}
	if type(state) ~= "table" or type(state.players) ~= "table" then
		return ids
	end
	for pid in pairs(state.players) do
		local n = tonumber(pid)
		if n and n > 0 then
			ids[#ids + 1] = n
		end
	end
	table.sort(ids)
	return ids
end

--- @summary Count the number of non-eliminated players on a given team.
--- @param state table The game state table
--- @param teamId number The team ID to count alive players for
--- @return integer The number of alive players on the team
function M.countAlive(state, teamId)
	local n = 0
	for _, pid in ipairs(M.sortedPlayerIds(state)) do
		local p = state.players[pid]
		if p and p.team == teamId and p.out ~= true then
			n = n + 1
		end
	end
	return n
end

--- @summary Clamp a team ID to the valid range [0, 2].
--- @param teamId number The team ID to clamp
--- @return integer The clamped team ID
function M.clampTeamId(teamId)
	teamId = clampInt(teamId, 0, 2)
	return teamId
end

--- @summary Get or create an ability state entry for a player, initializing defaults if needed.
--- @param player table The player state table
--- @param abilityId string The ability identifier
--- @return table|nil The ability state with readyAt and armedUntil fields, or nil if abilityId is empty
function M.ensureAbilityState(player, abilityId)
	player.abilities = player.abilities or {}
	abilityId = tostring(abilityId or "")
	if abilityId == "" then
		return nil
	end
	if type(player.abilities[abilityId]) ~= "table" then
		player.abilities[abilityId] = { readyAt = 0, armedUntil = 0 }
	end
	local ab = player.abilities[abilityId]
	ab.readyAt = tonumber(ab.readyAt) or 0
	ab.armedUntil = tonumber(ab.armedUntil) or 0
	return ab
end
