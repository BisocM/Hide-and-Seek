HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.abilities = HS.cli.abilities or {}

local C = HS.cli.abilities

--- @param v number The value to clamp
--- @param a number The minimum bound
--- @param b number The maximum bound
--- @return number The clamped value
local function clamp(v, a, b)
	local n = tonumber(v) or 0
	if HS.util and HS.util.math and HS.util.math.clamp then
		return HS.util.math.clamp(n, a, b)
	end
	if n < a then return a end
	if n > b then return b end
	return n
end

--- @return number The current timestamp
local function now()
	if HS.util and HS.util.time and HS.util.time.now then
		return HS.util.time.now()
	end
	return (HS.engine and HS.engine.now and HS.engine.now()) or 0
end

--- @param fx table The VFX helper table
--- @param pid number|nil The caster player ID
--- @return number, number, number, number, number, number Core RGB and highlight RGB
local function resolveColors(fx, pid)
	local tc = fx.casterTeamColor(pid, HS.const.TEAM_HIDERS)
	if fx.vividColor then
		return fx.vividColor(tc)
	end
	local r, g, b = fx.lightenColor(tc)
	return r, g, b, 1, 1, 1
end

--- @param pos table World anchor position of the prop
--- @param isExit boolean True when un-morphing out of a prop
--- @param r number Core red
--- @param g number Core green
--- @param b number Core blue
--- @param hr number Highlight red
--- @param hg number Highlight green
--- @param hb number Highlight blue
--- @return nil
local function spawnMorphBurst(pos, isExit, r, g, b, hr, hg, hb)
	local center = VecAdd(pos, Vec(0, 0.75, 0))

	-- 1. Spinning holographic voxel shards (Tile 6 + Rotation)
	ParticleReset()
	ParticleType("plain")
	ParticleTile(6)
	ParticleColor(hr, hg, hb, r, g, b)
	ParticleRadius(0.075, 0.012, "easeout")
	ParticleAlpha(0.95, 0.0, "easeout")
	ParticleEmissive(4.2, 0.0, "easeout")
	ParticleRotation(14.0, 1.5, "easeout")
	ParticleGravity(isExit and -4.5 or 0.6)
	ParticleDrag(0.30)
	ParticleCollide(0, 0.5)

	local shardCount = isExit and 32 or 44
	for _i = 1, shardCount do
		local a = math.random() * math.pi * 2
		local rad = 0.25 + math.random() * 0.55
		local h = (math.random() - 0.5) * 1.1
		local off = Vec(math.cos(a) * rad, h, math.sin(a) * rad)
		local tangent = Vec(-math.sin(a), 0.15, math.cos(a))
		local radial = VecNormalize(Vec(off[1], off[2] * 0.35, off[3]))
		local dir = isExit and VecAdd(VecScale(radial, 2.8 + math.random() * 2.2), Vec(0, 1.2 + math.random() * 1.6, 0))
			or VecAdd(VecScale(radial, -1.2), VecScale(tangent, 1.8 + math.random() * 1.6))
		SpawnParticle(VecAdd(center, off), dir, 0.42 + math.random() * 0.28)
	end

	-- 2. Counter-sweeping holographic scan rings (Tile 4)
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(1.0, 1.0, 1.0, r, g, b)
	ParticleRadius(0.055, 0.01, "easeout")
	ParticleAlpha(0.95, 0.0, "linear")
	ParticleEmissive(5.0, 0.0, "easeout")
	ParticleGravity(0)
	ParticleDrag(0.20)
	ParticleCollide(0)

	local ringPts = 22
	for i = 1, ringPts do
		local a = (i / ringPts) * math.pi * 2
		local ca, sa = math.cos(a), math.sin(a)
		-- Bottom ring sweeping upward
		SpawnParticle(VecAdd(pos, Vec(ca * 0.62, 0.12, sa * 0.62)), Vec(ca * 0.4, 2.4, sa * 0.4), 0.42)
		-- Top ring sweeping downward
		SpawnParticle(VecAdd(pos, Vec(ca * 0.62, 1.48, sa * 0.62)), Vec(ca * 0.4, -2.4, sa * 0.4), 0.42)
	end

	-- 3. Soft prop-hunt disguise smoke poof
	ParticleReset()
	ParticleType("smoke")
	ParticleTile(0)
	ParticleColor(hr, hg, hb, r * 0.75, g * 0.75, b * 0.75)
	ParticleRadius(0.26, 0.68, "easeout")
	ParticleAlpha(0.38, 0.0, "easeout")
	ParticleEmissive(0.35, 0.0)
	ParticleGravity(0.5)
	ParticleDrag(0.55)
	ParticleCollide(0)

	for _i = 1, 14 do
		local a = math.random() * math.pi * 2
		local rad = 0.15 + math.random() * 0.45
		local h = 0.2 + math.random() * 0.9
		SpawnParticle(
			VecAdd(pos, Vec(math.cos(a) * rad, h, math.sin(a) * rad)),
			Vec(math.cos(a) * (1.2 + math.random() * 1.6), 0.4 + math.random() * 0.8, math.sin(a) * (1.2 + math.random() * 1.6)),
			0.48 + math.random() * 0.25
		)
	end
end

local Mimic = {}

--- @summary Spawn one-shot mimic-prop holographic morph or unmorph VFX, light flash, and pop sound.
--- @param ev table|nil The VFX event containing pid, pos, and dir (dir.y < 0 means exit)
--- @param fx table The VFX helper table
--- @return nil
function Mimic.vfx(ev, fx)
	if not ev or type(ev.pos) ~= "table" then return end
	local pid = tonumber(ev.pid) or 0
	local isExit = type(ev.dir) == "table" and (tonumber(ev.dir[2]) or 1) < 0
	local r, g, b, hr, hg, hb = resolveColors(fx, pid)

	spawnMorphBurst(ev.pos, isExit, r, g, b, hr, hg, hb)

	local lightPos = VecAdd(ev.pos, Vec(0, 0.85, 0))
	if fx.flashLight then
		fx.flashLight(lightPos, hr, hg, hb, isExit and 3.2 or 4.4, 0.42, 0)
	end
	if fx.sound then
		fx.sound("spawn/spawn.ogg", lightPos, 0.75, isExit and 0.88 or 1.15)
	end
	if fx.screenFlash then
		fx.screenFlash(pid, { hr, hg, hb }, 0.12, 0.25)
	end
end

--- @summary Initialize a brief settle shimmer emitter after morphing into a prop.
--- @param ev table|nil The VFX event with pid, pos, and dir fields
--- @param _fx table The VFX helper table (unused)
--- @param allocEmitter function|nil Allocator returning a fresh emitter table
--- @return table|nil The initialized emitter, or nil if invalid or on exit
function Mimic.startFx(ev, _fx, allocEmitter)
	if not ev or type(ev.pos) ~= "table" then return nil end
	local isExit = type(ev.dir) == "table" and (tonumber(ev.dir[2]) or 1) < 0
	if isExit then return nil end
	local pid = tonumber(ev.pid) or 0
	if pid <= 0 then return nil end

	local t = now()
	local em = (type(allocEmitter) == "function" and allocEmitter()) or {}
	em.id = (HS.abilities and HS.abilities.ids and HS.abilities.ids.mimicProp) or "mimic_prop"
	em.pid = pid
	em.originPos = Vec(tonumber(ev.pos[1]) or 0, tonumber(ev.pos[2]) or 0, tonumber(ev.pos[3]) or 0)
	em.startedAt = t
	em.duration = 0.42
	em.untilAt = t + em.duration
	em.nextAt = t + 0.04
	em.interval = 0.04
	em.angle = 0
	return em
end

--- @summary Tick the brief orbiting settle motes after prop morph, then go quiet.
--- @param em table The active emitter state
--- @param _dt number Delta time since last tick
--- @param nowT number The current timestamp
--- @param fx table The VFX helper table
--- @param _ctx table|nil The tick context (unused)
--- @return nil
function Mimic.tickFx(em, _dt, nowT, fx, _ctx)
	local pos = em and em.originPos
	if type(pos) ~= "table" then
		em.untilAt = 0
		return
	end

	local interval = tonumber(em.interval) or 0.04
	local nextAt = tonumber(em.nextAt) or nowT
	if nowT < nextAt then return end

	if not fx.vfxInRange(pos) then
		em.nextAt = nowT + 0.10
		return
	end

	local dur = math.max(0.05, tonumber(em.duration) or 0.42)
	local p = clamp((nowT - (tonumber(em.startedAt) or nowT)) / dur, 0, 1)
	local fade = 1.0 - p
	local pid = tonumber(em.pid) or 0
	local r, g, b, hr, hg, hb = resolveColors(fx, pid)

	ParticleReset()
	ParticleType("plain")
	ParticleTile(6)
	ParticleColor(hr, hg, hb, r, g, b)
	ParticleRadius(0.045 * fade + 0.01, 0.006, "easeout")
	ParticleAlpha(0.85 * fade, 0.0, "linear")
	ParticleEmissive(3.5 * fade, 0.0)
	ParticleRotation(10, 0, "easeout")
	ParticleGravity(0.2)
	ParticleDrag(0.35)
	ParticleCollide(0)

	em.angle = (tonumber(em.angle) or 0) + 0.9
	local radius = 0.65 * (1.0 - p * 0.55)
	for k = 0, 2 do
		local a = em.angle + k * (math.pi * 2 / 3)
		local h = 0.25 + p * 0.95 + (k * 0.18)
		local sp = VecAdd(pos, Vec(math.cos(a) * radius, h, math.sin(a) * radius))
		SpawnParticle(sp, Vec(-math.sin(a) * 0.9, 0.35, math.cos(a) * 0.9), 0.24)
	end

	local catchup = 0
	while nowT >= nextAt and catchup < 3 do
		nextAt = nextAt + interval
		catchup = catchup + 1
	end
	em.nextAt = nextAt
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

register((HS.abilities and HS.abilities.ids and HS.abilities.ids.mimicProp) or "mimic_prop", Mimic)
