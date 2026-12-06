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

--- @summary Test whether the line segment [a, b] intersects a sphere centered at c with radius r.
--- @param a table Start point vector {x, y, z}
--- @param b table End point vector {x, y, z}
--- @param c table Sphere center vector {x, y, z}
--- @param r number Sphere radius
--- @return boolean True if the closest point on segment [a, b] lies within radius r of c
function M.segmentIntersectsSphere(a, b, c, r)
	if type(a) ~= "table" or type(b) ~= "table" or type(c) ~= "table" then
		return false
	end
	local radius = tonumber(r) or 0
	if radius <= 0 then return false end

	local ax, ay, az = tonumber(a[1]) or 0, tonumber(a[2]) or 0, tonumber(a[3]) or 0
	local bx, by, bz = tonumber(b[1]) or 0, tonumber(b[2]) or 0, tonumber(b[3]) or 0
	local cx, cy, cz = tonumber(c[1]) or 0, tonumber(c[2]) or 0, tonumber(c[3]) or 0

	local abx, aby, abz = bx - ax, by - ay, bz - az
	local lenSq = abx * abx + aby * aby + abz * abz
	local t = 0
	if lenSq > 0.000001 then
		t = ((cx - ax) * abx + (cy - ay) * aby + (cz - az) * abz) / lenSq
		if t < 0 then t = 0 elseif t > 1 then t = 1 end
	end

	local px = ax + abx * t - cx
	local py = ay + aby * t - cy
	local pz = az + abz * t - cz
	return (px * px + py * py + pz * pz) <= (radius * radius)
end

HS.util.clamp = M.clamp
