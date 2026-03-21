HS = HS or {}
HS.util = HS.util or {}
HS.util.math = HS.util.math or {}

local M = HS.util.math

--- @summary Clamp a number between a minimum and maximum value.
--- @param x number The value to clamp
--- @param a number The minimum bound
--- @param b number The maximum bound
--- @return number The clamped value
function M.clamp(x, a, b)
	x = tonumber(x) or 0
	a = tonumber(a) or 0
	b = tonumber(b) or 0
	if x < a then return a end
	if x > b then return b end
	return x
end

HS.util.clamp = M.clamp
