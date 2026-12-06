HS = HS or {}
HS.infra = HS.infra or {}
HS.infra.smoke = HS.infra.smoke or {}

local S = HS.infra.smoke

S._clouds = S._clouds or {}

-- Point-blank physical contact inside smoke can still tag; further away is occluded.
local POINT_BLANK_METERS = 1.35

--- @summary Clear all active server-side smoke occlusion zones.
--- @return nil
function S.reset()
	S._clouds = {}
end

--- @summary Register a new server-authoritative smoke occlusion sphere.
--- @param pos table World center vector {x, y, z}
--- @param radius number Sphere radius in meters
--- @param durationSeconds number Lifetime in seconds
--- @param now number Current server timestamp
--- @return nil
function S.add(pos, radius, durationSeconds, now)
	if type(pos) ~= "table" then return end
	local r = math.max(0.5, tonumber(radius) or 4.5)
	local dur = math.max(0.5, tonumber(durationSeconds) or 6.0)
	local t = tonumber(now) or 0
	S._clouds = S._clouds or {}
	S._clouds[#S._clouds + 1] = {
		pos = { tonumber(pos[1]) or 0, (tonumber(pos[2]) or 0) + 0.8, tonumber(pos[3]) or 0 },
		radius = r,
		untilAt = t + dur,
	}
	if #S._clouds > 24 then
		table.remove(S._clouds, 1)
	end
end

--- @summary Remove expired smoke occlusion zones.
--- @param now number Current server timestamp
--- @return nil
function S.prune(now)
	local list = S._clouds
	if type(list) ~= "table" or #list == 0 then return end
	local t = tonumber(now) or 0
	for i = #list, 1, -1 do
		local c = list[i]
		if not c or t >= (tonumber(c.untilAt) or 0) then
			table.remove(list, i)
		end
	end
end

--- @summary Check whether any active smoke zone occludes line of sight between two positions.
--- @param aPos table Start position vector (e.g. seeker camera)
--- @param bPos table End position vector (e.g. target torso)
--- @param now number Current server timestamp
--- @return boolean True if sightline is blocked by smoke
function S.blocksSegment(aPos, bPos, now)
	local list = S._clouds
	if type(list) ~= "table" or #list == 0 then return false end
	if type(aPos) ~= "table" or type(bPos) ~= "table" then return false end

	local dx = (tonumber(bPos[1]) or 0) - (tonumber(aPos[1]) or 0)
	local dy = (tonumber(bPos[2]) or 0) - (tonumber(aPos[2]) or 0)
	local dz = (tonumber(bPos[3]) or 0) - (tonumber(aPos[3]) or 0)
	local distSq = dx * dx + dy * dy + dz * dz
	if distSq <= (POINT_BLANK_METERS * POINT_BLANK_METERS) then
		return false
	end

	local t = tonumber(now) or 0
	local hitFn = HS.util and HS.util.math and HS.util.math.segmentIntersectsSphere
	if type(hitFn) ~= "function" then return false end

	for i = 1, #list do
		local c = list[i]
		if c and t < (tonumber(c.untilAt) or 0) then
			if hitFn(aPos, bPos, c.pos, c.radius) then
				return true
			end
		end
	end
	return false
end
