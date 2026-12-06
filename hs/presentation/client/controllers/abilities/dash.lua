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

--- @param dir table|any The raw direction vector to normalize
--- @return table A normalized horizontal direction vector
local function normalizeHorizontalDir(dir)
	if type(dir) ~= "table" then return Vec(0, 0, -1) end
	local d = Vec(tonumber(dir[1]) or 0, 0, tonumber(dir[3]) or 0)
	if VecLength(d) < 0.001 then
		return Vec(0, 0, -1)
	end
	return VecNormalize(d)
end

--- @param dir table Normalized horizontal direction vector
--- @return table Normalized right vector perpendicular to dir
local function horizontalRight(dir)
	local right = Vec(dir[3], 0, -dir[1])
	if VecLength(right) < 0.001 then
		return Vec(1, 0, 0)
	end
	return VecNormalize(right)
end

--- @param fx table The VFX helper table
--- @param pid number|nil The caster player ID
--- @return number, number, number, number, number, number Core RGB and bright core RGB
local function resolveColors(fx, pid)
	local tc = fx.casterTeamColor(pid, HS.const.TEAM_HIDERS)
	if fx.vividColor then
		return fx.vividColor(tc)
	end
	local r, g, b = fx.lightenColor(tc)
	return r, g, b, 1, 1, 1
end

--- @param baseFeetPos table World feet position of the dashing player
--- @param dir table Normalized dash direction vector
--- @param r number Core red
--- @param g number Core green
--- @param b number Core blue
--- @param hr number Highlight red
--- @param hg number Highlight green
--- @param hb number Highlight blue
--- @return nil
local function spawnLaunchRingAndSmoke(baseFeetPos, dir, r, g, b, hr, hg, hb)
	local right = horizontalRight(dir)
	local back = VecScale(dir, -1)
	local center = VecAdd(baseFeetPos, Vec(0, 0.95, 0))

	-- 1. Expanding kinetic launch ring perpendicular to dash vector
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(hr, hg, hb, r, g, b)
	ParticleRadius(0.08, 0.015, "easeout")
	ParticleAlpha(0.95, 0.0, "easeout")
	ParticleEmissive(5.0, 0.0, "easeout")
	ParticleStretch(2.2, 0.3, "easeout")
	ParticleGravity(0)
	ParticleDrag(0.35)
	ParticleCollide(0)

	local ringCount = 24
	for i = 1, ringCount do
		local a = (i / ringCount) * math.pi * 2
		local radial = VecAdd(VecScale(right, math.cos(a)), Vec(0, math.sin(a) * 0.85, 0))
		local p = VecAdd(center, VecScale(radial, 0.28))
		local v = VecAdd(VecScale(radial, 3.2 + math.random() * 1.4), VecScale(back, 2.0 + math.random() * 2.0))
		SpawnParticle(p, v, 0.28 + math.random() * 0.14)
	end

	-- 2. Lit volumetric air-kick smoke at feet (catches the dynamic PointLight)
	ParticleReset()
	ParticleType("smoke")
	ParticleTile(0)
	ParticleColor(hr, hg, hb, r * 0.65, g * 0.65, b * 0.65)
	ParticleRadius(0.22, 0.62, "easeout")
	ParticleAlpha(0.36, 0.0, "easeout")
	ParticleEmissive(0.4, 0.0)
	ParticleGravity(0.6)
	ParticleDrag(0.55)
	ParticleCollide(0)

	for _i = 1, 10 do
		local lat = (math.random() - 0.5) * 0.7
		local p = VecAdd(baseFeetPos, VecAdd(VecScale(right, lat), Vec(0, 0.15 + math.random() * 0.4, 0)))
		local v = VecAdd(VecScale(back, 2.5 + math.random() * 3.5), Vec((math.random() - 0.5) * 1.4, 0.4 + math.random() * 0.9, (math.random() - 0.5) * 1.4))
		SpawnParticle(p, v, 0.48 + math.random() * 0.24)
	end
end

--- @param baseFeetPos table The world position at the player's feet
--- @param dir table The horizontal direction vector
--- @param intensity number|nil The particle intensity multiplier
--- @param r number Core red
--- @param g number Core green
--- @param b number Core blue
--- @param hr number Highlight red
--- @param hg number Highlight green
--- @param hb number Highlight blue
--- @return nil
local function spawnSlipstreamAt(baseFeetPos, dir, intensity, r, g, b, hr, hg, hb)
	intensity = clamp(intensity or 1.0, 0.2, 2.0)
	dir = normalizeHorizontalDir(dir)
	local back = VecScale(dir, -1)
	local right = horizontalRight(dir)

	-- Crisp velocity-stretched slipstream streaks (Tile 4)
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(hr, hg, hb, r, g, b)
	ParticleRadius(0.065, 0.012, "easeout")
	ParticleAlpha(0.92, 0.0, "linear")
	ParticleEmissive(4.5, 0.0, "easeout")
	ParticleStretch(3.0, 0.4, "easeout")
	ParticleGravity(-1.6)
	ParticleDrag(0.25)
	ParticleCollide(0)

	local count = math.floor(18 * intensity)
	for _i = 1, count do
		local h = 0.14 + math.random() * 1.55
		local lateral = (math.random() - 0.5) * 0.48
		local behind = 0.12 + math.random() * 0.30
		local spawn = VecAdd(baseFeetPos, Vec(0, h, 0))
		spawn = VecAdd(spawn, VecAdd(VecScale(right, lateral), VecScale(back, behind)))

		local pull = VecScale(back, 5.5 + math.random() * 7.0)
		local spray = Vec((math.random() - 0.5) * 1.5, (math.random() - 0.3) * 1.4, (math.random() - 0.5) * 1.5)
		SpawnParticle(spawn, VecAdd(pull, spray), 0.30 + math.random() * 0.22)
	end

	-- Soft energy wisps (Tile 5) for body-silhouette trails
	ParticleReset()
	ParticleType("plain")
	ParticleTile(5)
	ParticleColor(r, g, b, r * 0.5, g * 0.5, b * 0.5)
	ParticleRadius(0.14, 0.03, "easeout")
	ParticleAlpha(0.42, 0.0, "linear")
	ParticleEmissive(1.8, 0.0, "easeout")
	ParticleRotation(6, 0, "easeout")
	ParticleGravity(0.4)
	ParticleDrag(0.40)
	ParticleCollide(0)

	local wispCount = math.max(3, math.floor(5 * intensity))
	for _i = 1, wispCount do
		local h = 0.25 + math.random() * 1.35
		local lateral = (math.random() - 0.5) * 0.35
		local spawn = VecAdd(baseFeetPos, VecAdd(Vec(0, h, 0), VecScale(right, lateral)))
		local vel = VecAdd(VecScale(back, 1.8 + math.random() * 2.5), Vec(0, 0.3 + math.random() * 0.6, 0))
		SpawnParticle(spawn, vel, 0.36 + math.random() * 0.18)
	end
end

local Dash = {}

--- @summary Spawn one-shot dash slipstream burst, launch ring, light flash, and 3D whoosh audio.
--- @param ev table|nil The VFX event containing pid, dir, and pos fields
--- @param fx table The VFX helper table
--- @return nil
function Dash.vfx(ev, fx)
	if not ev then return end
	local pid = tonumber(ev.pid) or 0
	local dir = normalizeHorizontalDir(ev.dir)
	local r, g, b, hr, hg, hb = resolveColors(fx, pid)

	local baseFeet = nil
	if pid ~= 0 and IsPlayerValid(pid) then
		local tr = GetPlayerTransform(pid)
		if type(tr) == "table" and type(tr.pos) == "table" then
			baseFeet = tr.pos
		end
	elseif type(ev.pos) == "table" then
		baseFeet = VecAdd(ev.pos, Vec(0, -0.90, 0))
	end
	if type(baseFeet) ~= "table" then return end

	spawnLaunchRingAndSmoke(baseFeet, dir, r, g, b, hr, hg, hb)
	spawnSlipstreamAt(baseFeet, dir, 1.4, r, g, b, hr, hg, hb)

	local lightPos = VecAdd(baseFeet, Vec(0, 1.0, 0))
	if fx.flashLight then
		fx.flashLight(lightPos, hr, hg, hb, 3.8, 0.34, pid)
	end
	if fx.sound then
		fx.sound("throw/m0.ogg", lightPos, 0.75, 1.18)
	end
	if fx.microShake then
		fx.microShake(pid, 0.10)
	end
	if fx.screenFlash then
		fx.screenFlash(pid, { hr, hg, hb }, 0.12, 0.24)
	end
end

--- @summary Initialize a continuous dash slipstream emitter.
--- @param ev table|nil The VFX event with pid and dir fields
--- @param _fx table The VFX helper table (unused)
--- @param allocEmitter function|nil Allocator returning a fresh emitter table
--- @return table|nil The initialized emitter, or nil if invalid
function Dash.startFx(ev, _fx, allocEmitter)
	if not ev then return nil end
	local pid = tonumber(ev.pid) or 0
	if pid == 0 then return nil end

	local def = (HS.abilities and HS.abilities.def and HS.abilities.def((HS.abilities.ids and HS.abilities.ids.dash) or "dash")) or nil
	local duration = (def and def.cfg and tonumber(def.cfg.durationSeconds)) or 0.25
	duration = clamp(duration, 0.08, 0.60) + 0.10

	local em = (type(allocEmitter) == "function" and allocEmitter()) or {}
	em.id = (HS.abilities and HS.abilities.ids and HS.abilities.ids.dash) or "dash"
	em.pid = pid
	em.startedAt = now()
	em.duration = duration
	em.untilAt = em.startedAt + duration
	em.nextAt = em.startedAt + 0.025
	em.interval = 0.025
	em.dirX = tonumber(ev.dir and ev.dir[1]) or 0
	em.dirZ = tonumber(ev.dir and ev.dir[3]) or -1
	return em
end

--- @summary Tick an active dash slipstream emitter each frame.
--- @param em table The active emitter state
--- @param _dt number Delta time since last tick
--- @param nowT number The current timestamp
--- @param fx table The VFX helper table
--- @param _ctx table|nil The tick context (unused)
--- @return nil
function Dash.tickFx(em, _dt, nowT, fx, _ctx)
	local pid = tonumber(em and em.pid) or 0
	if pid == 0 or not IsPlayerValid(pid) then
		em.untilAt = 0
		return
	end

	local interval = tonumber(em.interval) or 0.025
	local nextAt = tonumber(em.nextAt) or nowT
	if nowT < nextAt then return end

	local tr = GetPlayerTransform(pid)
	local pos = (type(tr) == "table") and tr.pos or nil
	if type(pos) ~= "table" then
		em.untilAt = 0
		return
	end

	if not fx.vfxInRange(pos) then
		em.nextAt = nowT + 0.10
		return
	end

	local vel = GetPlayerVelocity(pid) or Vec(0, 0, 0)
	local hv = Vec(tonumber(vel[1]) or 0, 0, tonumber(vel[3]) or 0)
	local dir
	if VecLength(hv) > 0.35 then
		dir = VecNormalize(hv)
	else
		dir = normalizeHorizontalDir(Vec(tonumber(em.dirX) or 0, 0, tonumber(em.dirZ) or -1))
	end

	local dur = math.max(0.05, tonumber(em.duration) or 0.35)
	local progress = clamp((nowT - (tonumber(em.startedAt) or nowT)) / dur, 0, 1)
	local fade = 1.0 - progress * 0.65

	local r, g, b, hr, hg, hb = resolveColors(fx, pid)
	spawnSlipstreamAt(pos, dir, fade, r, g, b, hr, hg, hb)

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

register((HS.abilities and HS.abilities.ids and HS.abilities.ids.dash) or "dash", Dash)
