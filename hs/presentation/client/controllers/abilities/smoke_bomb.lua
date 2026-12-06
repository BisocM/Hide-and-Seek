HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.abilities = HS.cli.abilities or {}
HS.cli.smoke = HS.cli.smoke or {}

local C = HS.cli.abilities
local SmokeCli = HS.cli.smoke

SmokeCli._clouds = SmokeCli._clouds or {}

local POINT_BLANK_METERS = 1.35

--- @return number Current local monotonic timestamp in seconds
local function localNow()
	if HS.util and HS.util.time and HS.util.time.now then
		return HS.util.time.now()
	end
	return (HS.engine and HS.engine.now and HS.engine.now()) or 0
end

--- @summary Clear all client-side visual smoke occlusion spheres.
--- @return nil
function SmokeCli.reset()
	SmokeCli._clouds = {}
end

--- @param pos table World center vector {x, y, z}
--- @param radius number Smoke sphere radius in meters
--- @param duration number Smoke lifetime in seconds
--- @return nil
local function registerClientCloud(pos, radius, duration)
	if type(pos) ~= "table" then return end
	local t = localNow()
	SmokeCli._clouds = SmokeCli._clouds or {}
	SmokeCli._clouds[#SmokeCli._clouds + 1] = {
		pos = { tonumber(pos[1]) or 0, (tonumber(pos[2]) or 0) + 0.8, tonumber(pos[3]) or 0 },
		radius = math.max(0.5, tonumber(radius) or 4.5),
		untilAt = t + math.max(0.5, tonumber(duration) or 6.0),
	}
	if #SmokeCli._clouds > 24 then
		table.remove(SmokeCli._clouds, 1)
	end
end

--- @summary Check whether any active client smoke cloud blocks line of sight between two points.
--- @param aPos table Start position vector
--- @param bPos table End position vector
--- @return boolean True if occluded by active smoke
function SmokeCli.blocksSegment(aPos, bPos)
	local list = SmokeCli._clouds
	if type(list) ~= "table" or #list == 0 then return false end
	if type(aPos) ~= "table" or type(bPos) ~= "table" then return false end

	local t = localNow()
	for i = #list, 1, -1 do
		local c = list[i]
		if not c or t >= (tonumber(c.untilAt) or 0) then
			table.remove(list, i)
		end
	end
	if #list == 0 then return false end

	local dx = (tonumber(bPos[1]) or 0) - (tonumber(aPos[1]) or 0)
	local dy = (tonumber(bPos[2]) or 0) - (tonumber(aPos[2]) or 0)
	local dz = (tonumber(bPos[3]) or 0) - (tonumber(aPos[3]) or 0)
	if (dx * dx + dy * dy + dz * dz) <= (POINT_BLANK_METERS * POINT_BLANK_METERS) then
		return false
	end

	local hitFn = HS.util and HS.util.math and HS.util.math.segmentIntersectsSphere
	if type(hitFn) ~= "function" then return false end

	for i = 1, #list do
		local c = list[i]
		if c and hitFn(aPos, bPos, c.pos, c.radius) then
			return true
		end
	end
	return false
end

--- @param center table Smoke center position
--- @param radius number Smoke radius in meters
--- @param count number Number of puffs to emit
--- @param fade number Fade factor (0..1)
--- @return nil
local function spawnSmokePuffs(center, radius, count, fade)
	-- Outer billowing volumetric smoke
	ParticleReset()
	ParticleType("smoke")
	ParticleTile(0)
	ParticleColor(0.84, 0.87, 0.91, 0.62, 0.66, 0.72)
	ParticleRadius(0.62, 1.0, "easeout")
	ParticleAlpha(0.90 * fade, 0.0, "easeout")
	ParticleEmissive(0.08, 0.0)
	ParticleGravity(0.22)
	ParticleDrag(0.68)
	ParticleCollide(1)

	local spread = math.max(1.0, radius * 0.68)
	for _i = 1, count do
		local a = math.random() * math.pi * 2
		local r = math.sqrt(math.random()) * spread
		local h = math.random() * 2.15
		local px = center[1] + math.cos(a) * r
		local py = center[2] + h
		local pz = center[3] + math.sin(a) * r
		local swirl = 0.6 + math.random() * 1.1
		SpawnParticle(
			Vec(px, py, pz),
			Vec(math.cos(a) * swirl, 0.25 + math.random() * 0.65, math.sin(a) * swirl),
			1.55 + math.random() * 0.90
		)
	end

	-- Denser shaded core puffs to break sightlines cleanly
	ParticleReset()
	ParticleType("smoke")
	ParticleTile(0)
	ParticleColor(0.56, 0.60, 0.66, 0.42, 0.46, 0.52)
	ParticleRadius(0.70, 1.0, "easeout")
	ParticleAlpha(0.94 * fade, 0.0, "easeout")
	ParticleEmissive(0.0, 0.0)
	ParticleGravity(0.12)
	ParticleDrag(0.76)
	ParticleCollide(1)

	local coreCount = math.max(1, math.floor(count * 0.35))
	local coreSpread = math.max(0.5, radius * 0.38)
	for _i = 1, coreCount do
		local a = math.random() * math.pi * 2
		local r = math.sqrt(math.random()) * coreSpread
		local h = 0.2 + math.random() * 1.65
		SpawnParticle(
			Vec(center[1] + math.cos(a) * r, center[2] + h, center[3] + math.sin(a) * r),
			Vec(math.cos(a) * 0.5, 0.15 + math.random() * 0.35, math.sin(a) * 0.5),
			1.70 + math.random() * 0.85
		)
	end
end

local SmokeBomb = {}

--- @summary Spawn initial smoke canister pop sparks, dense opening smoke burst, light, and hiss audio.
--- @param ev table|nil The VFX event containing pid, pos, and dir ({radius, duration, 0})
--- @param fx table The VFX helper table
--- @return nil
function SmokeBomb.vfx(ev, fx)
	if not ev or type(ev.pos) ~= "table" then return end
	local pos = ev.pos
	local dir = type(ev.dir) == "table" and ev.dir or {}
	local radius = tonumber(dir[1]) or 4.5
	local duration = tonumber(dir[2]) or 6.0

	-- Always register client occlusion even if slightly far when spawned.
	registerClientCloud(pos, radius, duration)

	if not fx.vfxInRange(pos) then return end

	local pid = tonumber(ev.pid) or 0

	-- 1. Canister pop spark burst
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(1.0, 0.94, 0.72, 0.95, 0.62, 0.22)
	ParticleRadius(0.05, 0.008, "easeout")
	ParticleAlpha(1.0, 0.0, "easeout")
	ParticleEmissive(5.5, 0.0, "easeout")
	ParticleStretch(2.0, 0.4, "easeout")
	ParticleGravity(-9.5)
	ParticleDrag(0.20)
	ParticleCollide(0, 0.65)

	for _i = 1, 20 do
		local a = math.random() * math.pi * 2
		local spd = 2.0 + math.random() * 4.2
		SpawnParticle(
			VecAdd(pos, Vec(0, 0.15, 0)),
			Vec(math.cos(a) * spd, 1.8 + math.random() * 3.8, math.sin(a) * spd),
			0.35 + math.random() * 0.25
		)
	end

	-- 2. Immediate dense billowing wall of smoke
	spawnSmokePuffs(pos, radius, 26, 1.0)

	if fx.flashLight then
		fx.flashLight(VecAdd(pos, Vec(0, 0.4, 0)), 1.0, 0.82, 0.55, 3.8, 0.30, 0)
	end
	if fx.sound then
		fx.sound("throw/s0.ogg", pos, 0.80, 0.95, 18.0)
		fx.sound("gas-l0.ogg", pos, 0.75, 1.05, 20.0)
	end
	if fx.microShake then
		fx.microShake(pid, 0.10)
	end
end

--- @summary Initialize a continuous smoke plume emitter lasting for the smoke cloud duration.
--- @param ev table|nil The VFX event containing pid, pos, and dir ({radius, duration, 0})
--- @param _fx table The VFX helper table (unused)
--- @param allocEmitter function|nil Allocator returning a fresh emitter table
--- @return table|nil The initialized emitter or nil if invalid
function SmokeBomb.startFx(ev, _fx, allocEmitter)
	if not ev or type(ev.pos) ~= "table" then return nil end
	local dir = type(ev.dir) == "table" and ev.dir or {}
	local radius = math.max(1.0, tonumber(dir[1]) or 4.5)
	local duration = math.max(1.5, tonumber(dir[2]) or 6.0)

	local t = localNow()
	local emitDur = math.max(0.8, duration - 1.1)
	local em = (type(allocEmitter) == "function" and allocEmitter()) or {}
	em.id = (HS.abilities and HS.abilities.ids and HS.abilities.ids.smokeBomb) or "smoke_bomb"
	em.origin = Vec(tonumber(ev.pos[1]) or 0, tonumber(ev.pos[2]) or 0, tonumber(ev.pos[3]) or 0)
	em.radius = radius
	em.startedAt = t
	em.emitDur = emitDur
	em.untilAt = t + emitDur
	em.nextAt = t + 0.10
	em.interval = 0.11
	em.hissPlayed = false
	return em
end

--- @summary Tick the sustained smoke cloud emitter, pumping billowing puffs across the zone.
--- @param em table The active emitter state
--- @param _dt number Delta time since last tick
--- @param nowT number The current local timestamp
--- @param fx table The VFX helper table
--- @param _ctx table|nil The tick context (unused)
--- @return nil
function SmokeBomb.tickFx(em, _dt, nowT, fx, _ctx)
	local origin = em and em.origin
	if type(origin) ~= "table" then
		em.untilAt = 0
		return
	end
	if nowT < (tonumber(em.nextAt) or nowT) then return end

	if not fx.vfxInRange(origin) then
		em.nextAt = nowT + 0.25
		return
	end

	local elapsed = nowT - (tonumber(em.startedAt) or nowT)
	local dur = math.max(0.5, tonumber(em.emitDur) or 4.9)
	local frac = math.max(0, math.min(1, elapsed / dur))
	local fade = (frac > 0.78) and math.max(0.25, 1.0 - (frac - 0.78) / 0.22) or 1.0

	spawnSmokePuffs(origin, tonumber(em.radius) or 4.5, 7, fade)

	if not em.hissPlayed and elapsed >= 1.1 and fx.sound then
		em.hissPlayed = true
		fx.sound("gas-l0.ogg", origin, 0.38, 0.92, 16.0)
	end

	em.nextAt = nowT + (tonumber(em.interval) or 0.11)
end

--- @param id string The ability identifier
--- @param impl table The ability implementation table
--- @return boolean True if registration succeeded
local function register(id, impl)
	if type(C.register) == "function" then
		return C.register(id, impl)
	end
	C._pendingImpl = C._pendingImpl or {}
	C._pendingImpl[#C._pendingImpl + 1] = { id = id, impl = impl }
	return true
end

register((HS.abilities and HS.abilities.ids and HS.abilities.ids.smokeBomb) or "smoke_bomb", SmokeBomb)
