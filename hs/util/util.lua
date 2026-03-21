HS = HS or {}
HS.util = HS.util or {}

--- @summary Get the current game time.
--- @return number The current time in seconds
function HS.util.now()
	return GetTime()
end

--- @summary Clamp a number between a minimum and maximum value.
--- @param x number The value to clamp
--- @param a number The minimum bound
--- @param b number The maximum bound
--- @return number The clamped value
function HS.util.clamp(x, a, b)
	x = tonumber(x) or 0
	a = tonumber(a) or 0
	b = tonumber(b) or 0
	if x < a then return a end
	if x > b then return b end
	return x
end

--- @summary Recursively deep-copy a value, handling circular references.
--- @param v any The value to copy
--- @param seen table|nil Internal table tracking visited references
--- @return any A deep copy of the value
function HS.util.deepcopy(v, seen)
	if type(v) ~= "table" then return v end
	seen = seen or {}
	if seen[v] then return seen[v] end
	local t = {}
	seen[v] = t
	for k, vv in pairs(v) do
		t[HS.util.deepcopy(k, seen)] = HS.util.deepcopy(vv, seen)
	end
	return t
end

--- @summary Get a sorted array of all player IDs.
--- @return table Sorted array of player IDs
function HS.util.getPlayersSorted()
	if HS and HS.engine and HS.engine.playersSorted then
		local ctx = HS.ctx and HS.ctx.get and HS.ctx.get() or nil
		return HS.engine.playersSorted(ctx)
	end
	local ids = GetAllPlayers() or {}
	table.sort(ids)
	return ids
end

--- @summary Compute the Euclidean distance between two vectors.
--- @param a table The first vector
--- @param b table The second vector
--- @return number The distance between a and b
function HS.util.vecDist(a, b)
	return VecLength(VecSub(a, b))
end

--- @summary Format a duration in seconds as a human-readable string.
--- @param sec number The duration in seconds
--- @return string Formatted string like "1:05" or "30s"
function HS.util.formatSeconds(sec)
	sec = math.max(0, tonumber(sec) or 0)
	local m = math.floor(sec / 60)
	local s = math.floor(sec - m * 60)
	if m > 0 then
		return string.format("%d:%02d", m, s)
	end
	return string.format("%ds", s)
end
