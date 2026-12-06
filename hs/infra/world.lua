HS = HS or {}
HS.infra = HS.infra or {}
HS.infra.world = HS.infra.world or {}

local W = HS.infra.world

--- @param count number Maximum number of fallback ground spawns to generate
--- @return table Array of generated Transform spawn points
local function generateFallbackSpawns(count)
	local out = {}
	if type(GetBoundaryBounds) ~= "function" or type(QueryRaycast) ~= "function" then
		return out
	end

	local aabbMin, aabbMax = GetBoundaryBounds()
	if type(aabbMin) ~= "table" or type(aabbMax) ~= "table" then
		return out
	end

	local minX = tonumber(aabbMin[1]) or 0
	local maxX = tonumber(aabbMax[1]) or 0
	local minZ = tonumber(aabbMin[3]) or 0
	local maxZ = tonumber(aabbMax[3]) or 0
	if maxX <= minX or maxZ <= minZ then
		return out
	end

	-- Deterministic grid sampling across level bounds to find dry, static ground points.
	local gridN = 8
	local margin = 6.0
	local spanX = math.max(1.0, (maxX - minX) - margin * 2)
	local spanZ = math.max(1.0, (maxZ - minZ) - margin * 2)
	local startX = minX + math.min(margin, (maxX - minX) * 0.25)
	local startZ = minZ + math.min(margin, (maxZ - minZ) * 0.25)
	local hasBoundsCheck = type(IsPointInBoundaries) == "function"
	local hasWaterCheck = type(IsPointInWater) == "function"
	local hasDynamicCheck = type(IsBodyDynamic) == "function" and type(GetShapeBody) == "function"

	for ix = 0, gridN - 1 do
		for iz = 0, gridN - 1 do
			if #out >= count then
				return out
			end
			local fx = (ix + 0.5) / gridN
			local fz = (iz + 0.5) / gridN
			local x = startX + fx * spanX
			local z = startZ + fz * spanZ
			local validBounds = true
			if hasBoundsCheck then
				local inBounds, distToBoundary = IsPointInBoundaries(Vec(x, 0, z))
				validBounds = (inBounds == true) and ((tonumber(distToBoundary) or 0) > 4.0)
			end
			if validBounds then
				if type(QueryRequire) == "function" then
					QueryRequire("physical")
				end
				local origin = Vec(x, 200, z)
				local hit, dist, _n, shape = QueryRaycast(origin, Vec(0, -1, 0), 250)
				if hit and (tonumber(shape) or 0) > 0 then
					local isDyn = false
					if hasDynamicCheck then
						local body = GetShapeBody(shape)
						if (tonumber(body) or 0) > 0 then
							isDyn = IsBodyDynamic(body) == true
						end
					end
					if not isDyn then
						local p = Vec(x, 200 - (tonumber(dist) or 0) + 0.15, z)
						if not hasWaterCheck or not IsPointInWater(p) then
							out[#out + 1] = Transform(p, Quat())
						end
					end
				end
			end
		end
	end

	return out
end

--- @return table Array of transforms sampled from currently valid players
local function captureInitialPlayerSpawns()
	local out = {}
	if type(GetPlayerTransform) ~= "function" then
		return out
	end
	local ids = (HS.infra and HS.infra.players and HS.infra.players.listSorted and HS.infra.players.listSorted()) or {}
	for i = 1, #ids do
		local pid = ids[i]
		if HS.infra.players.isValid(pid) then
			local tr = GetPlayerTransform(pid)
			if type(tr) == "table" and type(tr.pos) == "table" and (tonumber(tr.pos[2]) or 0) > -100 then
				out[#out + 1] = Transform(Vec(tr.pos[1], tr.pos[2], tr.pos[3]), tr.rot or Quat())
			end
		end
	end
	return out
end

--- @summary Collect all spawn transforms from the world by querying tagged locations with safe fallbacks.
--- @return table Spawns table with seekers, hiders, spectators, and ffa arrays
function W.collectSpawns()
	local spawns = {
		seekers = {},
		hiders = {},
		spectators = {},
		ffa = {},
	}

	local ffaLocs = (type(FindLocations) == "function" and FindLocations("playerspawn", true)) or {}
	for i = 1, #ffaLocs do
		spawns.ffa[#spawns.ffa + 1] = GetLocationTransform(ffaLocs[i])
	end

	local teamLocs = (type(FindLocations) == "function" and FindLocations("teamspawn", true)) or {}
	for i = 1, #teamLocs do
		local loc = teamLocs[i]
		local tag = (type(GetTagValue) == "function" and GetTagValue(loc, "teamspawn")) or ""
		local tr = GetLocationTransform(loc)
		if tag == "1" then
			spawns.seekers[#spawns.seekers + 1] = tr
		elseif tag == "2" then
			spawns.hiders[#spawns.hiders + 1] = tr
		end
	end

	local specLocs = (type(FindLocations) == "function" and FindLocations("spectatorspawn", true)) or {}
	for i = 1, #specLocs do
		spawns.spectators[#spawns.spectators + 1] = GetLocationTransform(specLocs[i])
	end

	if #spawns.ffa == 0 and #spawns.seekers == 0 and #spawns.hiders == 0 then
		local generated = generateFallbackSpawns(16)
		if #generated > 0 then
			spawns.ffa = generated
		else
			spawns.ffa = captureInitialPlayerSpawns()
		end
	end

	if #spawns.seekers == 0 then spawns.seekers = spawns.ffa end
	if #spawns.hiders == 0 then spawns.hiders = spawns.ffa end
	if #spawns.spectators == 0 then spawns.spectators = spawns.seekers end

	return spawns
end
