HS = HS or {}
HS.contracts = HS.contracts or {}
HS.contracts.schemas = HS.contracts.schemas or {}

local S = HS.contracts.schemas

S.COMMAND_SCHEMA = "hs.command.v1"
S.EVENT_SCHEMA = "hs.event.v1"
S.SNAPSHOT_SCHEMA = "hs.snapshot.v1"

--- @param v any The value to coerce to a string
--- @return string The string representation, or empty string if nil
local function safeString(v)
	return tostring(v or "")
end

--- @param v any The value to coerce to a number
--- @param fallback number|nil The fallback if v is not numeric, defaults to 0
--- @return number The numeric value or fallback
local function safeNumber(v, fallback)
	local n = tonumber(v)
	if n == nil then
		return tonumber(fallback) or 0
	end
	return n
end

--- @param v any The value to coerce to a non-negative integer
--- @param fallback number|nil The fallback if v is not numeric, defaults to 0
--- @return integer The floored non-negative integer value
local function safeInt(v, fallback)
	local n = math.floor(safeNumber(v, fallback))
	if n < 0 then
		return 0
	end
	return n
end

--- @param v any The value to coerce to a table payload
--- @return table The original table or an empty table if v is not a table
local function safePayload(v)
	if type(v) == "table" then
		return v
	end
	return {}
end

--- @summary Normalize raw input into a command envelope with safe-typed fields.
--- @param input table The raw command input table
--- @return table|nil The normalized command envelope, or nil on error
--- @return string|nil An error message if input is invalid
function S.commandEnvelope(input)
	if type(input) ~= "table" then
		return nil, "command envelope must be a table"
	end

	local env = {
		id = safeString(input.id),
		type = safeString(input.type),
		playerId = safeInt(input.playerId, 0),
		clientTime = safeNumber(input.clientTime, 0),
		payload = safePayload(input.payload),
		nonce = safeString(input.nonce),
	}

	return env, nil
end

--- @summary Normalize raw input into an event envelope with safe-typed fields.
--- @param input table The raw event input table
--- @return table|nil The normalized event envelope, or nil on error
--- @return string|nil An error message if input is invalid
function S.eventEnvelope(input)
	if type(input) ~= "table" then
		return nil, "event envelope must be a table"
	end

	local env = {
		tick = safeInt(input.tick, 0),
		type = safeString(input.type),
		payload = safePayload(input.payload),
		target = safeInt(input.target, 0),
	}

	return env, nil
end

--- @summary Create a blank snapshot with all required sections and default values.
--- @return table A fully initialized empty snapshot table
function S.emptySnapshot()
	return {
		meta = {
			version = 1,
			schema = S.SNAPSHOT_SCHEMA,
			revision = 0,
			serverNow = 0,
		},
		match = {
			phase = (HS.const and HS.const.PHASE_SETUP) or "setup",
			phaseEndsAt = 0,
			round = 0,
			lastWinner = "",
			matchActive = false,
			scoreSeekers = 0,
			scoreHiders = 0,
			hidersRemaining = 0,
			seekersCount = 0,
		},
		players = {
			teamOf = {},
			baseTeamOf = {},
			readyOf = {},
			outOf = {},
			statsOf = {},
		},
		abilities = {
			readyAt = {},
			armedUntil = {},
		},
		settings = {},
		uiHints = {},
	}
end
