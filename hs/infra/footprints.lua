HS = HS or {}
HS.infra = HS.infra or {}
HS.infra.footprints = HS.infra.footprints or {}

local FP = HS.infra.footprints

FP._trails = FP._trails or {}
FP._lastSample = FP._lastSample or {}

local SAMPLE_INTERVAL = 0.28
local MIN_STEP_DIST = 0.62
local MAX_RECORD_AGE = 20.0
local MAX_PER_PLAYER = 48

--- @param v number Value to round
--- @return number Value rounded to two decimal places
local function round2(v)
	return math.floor((tonumber(v) or 0) * 100 + 0.5) * 0.01
end

--- @param pid number Player ID to check
--- @return boolean True if the player is valid
local function isValid(pid)
	return HS.infra and HS.infra.players and HS.infra.players.isValid and HS.infra.players.isValid(pid)
end

--- @summary Clear all recorded server-side player footprint trails.
--- @return nil
function FP.reset()
	FP._trails = {}
	FP._lastSample = {}
end

--- @summary Record grounded movement footsteps for active players and prune stale samples.
--- @param state table The current game state
--- @param frameNow number The current server timestamp
--- @return nil
function FP.recordTick(state, frameNow)
	local now = tonumber(frameNow) or 0
	local phase = tostring(state and state.phase or "")
	if phase ~= HS.const.PHASE_HIDING and phase ~= HS.const.PHASE_SEEKING then
		if next(FP._trails) ~= nil then
			FP.reset()
		end
		return
	end

	-- Prune expired samples across all trails.
	for pid, trail in pairs(FP._trails) do
		if type(trail) == "table" then
			local kept = {}
			for i = 1, #trail do
				local s = trail[i]
				if s and (now - (tonumber(s.t) or 0)) <= MAX_RECORD_AGE then
					kept[#kept + 1] = s
				end
			end
			if #kept > 0 then
				FP._trails[pid] = kept
			else
				FP._trails[pid] = nil
			end
		end
	end

	local ids = HS.domain and HS.domain.model and HS.domain.model.sortedPlayerIds and HS.domain.model.sortedPlayerIds(state) or {}
	for i = 1, #ids do
		local pid = ids[i]
		local p = state.players and state.players[pid] or nil
		local active = p and p.out ~= true
			and (p.team == HS.const.TEAM_HIDERS or p.team == HS.const.TEAM_SEEKERS)
			and isValid(pid)
		if active then
			local last = FP._lastSample[pid]
			if not last or (now - (tonumber(last.t) or 0)) >= SAMPLE_INTERVAL then
				local tr = GetPlayerTransform(pid)
				local pos = type(tr) == "table" and tr.pos or nil
				if type(pos) == "table" then
					local grounded = true
					local groundY = tonumber(pos[2]) or 0
					local nx, ny, nz = 0, 1, 0
					if type(GetPlayerGroundContact) == "function" then
						local contact, _shape, pt, nrm = GetPlayerGroundContact(pid)
						grounded = (contact == true)
						if grounded and type(pt) == "table" and pt[2] ~= nil then
							groundY = tonumber(pt[2]) or groundY
						end
						if grounded and type(nrm) == "table" then
							local rnx = tonumber(nrm[1]) or 0
							local rny = tonumber(nrm[2]) or 1
							local rnz = tonumber(nrm[3]) or 0
							local nLen = math.sqrt(rnx * rnx + rny * rny + rnz * rnz)
							if nLen > 0.001 and (rny / nLen) >= 0.45 then
								nx, ny, nz = rnx / nLen, rny / nLen, rnz / nLen
							end
						end
					end

					if grounded then
						local px = tonumber(pos[1]) or 0
						local pz = tonumber(pos[3]) or 0
						if not last then
							FP._lastSample[pid] = { x = px, y = groundY, z = pz, t = now, side = 1 }
						else
							local dx = px - (tonumber(last.x) or 0)
							local dz = pz - (tonumber(last.z) or 0)
							local dist = math.sqrt(dx * dx + dz * dz)
							if dist >= MIN_STEP_DIST and dist <= 25.0 then
								local fx = dx / dist
								local fz = dz / dist
								local side = -(tonumber(last.side) or 1)
								-- Slight left/right boot stagger perpendicular to travel direction.
								local rx = -fz * 0.13 * side
								local rz = fx * 0.13 * side
								local trail = FP._trails[pid]
								if type(trail) ~= "table" then
									trail = {}
									FP._trails[pid] = trail
								end
								trail[#trail + 1] = {
									x = px + rx,
									y = groundY,
									z = pz + rz,
									fx = fx,
									fz = fz,
									nx = nx,
									ny = ny,
									nz = nz,
									t = now,
									team = tonumber(p.team) or 0,
									side = side,
								}
								if #trail > MAX_PER_PLAYER then
									table.remove(trail, 1)
								end
								last.x = px
								last.y = groundY
								last.z = pz
								last.t = now
								last.side = side
							elseif dist > 25.0 then
								-- Player respawned/teleported; reset anchor without creating a bogus stride.
								last.x = px
								last.y = groundY
								last.z = pz
								last.t = now
							end
						end
					end
				end
			end
		else
			FP._lastSample[pid] = nil
		end
	end
end

--- @summary Collect recent opponent footprints within range of an origin for a targeted scan event.
--- @param originPos table Scanner world position {x, y, z}
--- @param targetTeam number The team ID whose footprints should be returned
--- @param maxRange number Maximum distance in meters from originPos
--- @param maxAge number Maximum age in seconds of footprints to include
--- @param now number Current server timestamp
--- @param maxCount number|nil Maximum number of points to return (defaults to 72)
--- @return table Compact array of {x, y, z, fx, fz, age, side} tables sorted freshest-first
function FP.collectNear(originPos, targetTeam, maxRange, maxAge, now, maxCount)
	if type(originPos) ~= "table" then return {} end
	local ox = tonumber(originPos[1]) or 0
	local oy = tonumber(originPos[2]) or 0
	local oz = tonumber(originPos[3]) or 0
	local rMax = math.max(1.0, tonumber(maxRange) or 55.0)
	local rMaxSq = rMax * rMax
	local ageMax = math.max(1.0, tonumber(maxAge) or 16.0)
	local tNow = tonumber(now) or 0
	local cap = math.max(1, math.floor(tonumber(maxCount) or 72))

	local out = {}
	for _pid, trail in pairs(FP._trails) do
		if type(trail) == "table" then
			for i = 1, #trail do
				local s = trail[i]
				if s and tonumber(s.team) == targetTeam then
					local age = tNow - (tonumber(s.t) or 0)
					if age >= 0 and age <= ageMax then
						local dx = (tonumber(s.x) or 0) - ox
						local dy = (tonumber(s.y) or 0) - oy
						local dz = (tonumber(s.z) or 0) - oz
						if (dx * dx + dy * dy + dz * dz) <= rMaxSq then
							out[#out + 1] = {
								x = round2(s.x),
								y = round2(s.y),
								z = round2(s.z),
								fx = round2(s.fx),
								fz = round2(s.fz),
								nx = round2(s.nx ~= nil and s.nx or 0),
								ny = round2(s.ny ~= nil and s.ny or 1),
								nz = round2(s.nz ~= nil and s.nz or 0),
								age = round2(age),
								side = tonumber(s.side) or 1,
							}
						end
					end
				end
			end
		end
	end

	table.sort(out, function(a, b)
		return (tonumber(a.age) or 0) < (tonumber(b.age) or 0)
	end)

	if #out > cap then
		local trimmed = {}
		for i = 1, cap do
			trimmed[i] = out[i]
		end
		return trimmed
	end

	return out
end
