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

--- @param pos table Ground impact position
--- @param r number Core red
--- @param g number Core green
--- @param b number Core blue
--- @param hr number Highlight red
--- @param hg number Highlight green
--- @param hb number Highlight blue
--- @return nil
local function spawnLaunchShockwave(pos, r, g, b, hr, hg, hb)
	local center = VecAdd(pos, Vec(0, 0.08, 0))

	-- 1. Crisp radial ground shockwave ring (stretched glowing orbs)
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(hr, hg, hb, r, g, b)
	ParticleRadius(0.09, 0.015, "easeout")
	ParticleAlpha(0.95, 0.0, "easeout")
	ParticleEmissive(5.2, 0.0, "easeout")
	ParticleStretch(2.0, 0.25, "easeout")
	ParticleGravity(0.2)
	ParticleDrag(0.35)
	ParticleCollide(0)

	local ringCount = 36
	for i = 1, ringCount do
		local a = (i / ringCount) * math.pi * 2 + (math.random() - 0.5) * 0.08
		local ca, sa = math.cos(a), math.sin(a)
		local p = VecAdd(center, Vec(ca * 0.25, 0.02, sa * 0.25))
		local speed = 5.5 + math.random() * 2.8
		SpawnParticle(p, Vec(ca * speed, 0.35 + math.random() * 0.45, sa * speed), 0.38 + math.random() * 0.16)
	end

	-- 2. Raytraced volumetric dust cloud expanding across the ground
	ParticleReset()
	ParticleType("smoke")
	ParticleTile(0)
	ParticleColor(0.88, 0.88, 0.90, r * 0.55 + 0.35, g * 0.55 + 0.35, b * 0.55 + 0.35)
	ParticleRadius(0.24, 0.78, "easeout")
	ParticleAlpha(0.42, 0.0, "easeout")
	ParticleEmissive(0.25, 0.0)
	ParticleGravity(0.8)
	ParticleDrag(0.50)
	ParticleCollide(0, 0.4)

	for i = 1, 20 do
		local a = (i / 20) * math.pi * 2 + math.random() * 0.2
		local ca, sa = math.cos(a), math.sin(a)
		local rad = 0.25 + math.random() * 0.45
		local speed = 2.6 + math.random() * 2.4
		SpawnParticle(VecAdd(center, Vec(ca * rad, 0.05, sa * rad)), Vec(ca * speed, 0.5 + math.random() * 0.8, sa * speed), 0.55 + math.random() * 0.30)
	end

	-- 3. Upward bouncing launch sparks (Tile 4 + world collision)
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(1.0, 0.96, 0.88, r, g, b)
	ParticleRadius(0.05, 0.008, "easein")
	ParticleAlpha(1.0, 0.0, "linear")
	ParticleEmissive(6.0, 0.0, "easeout")
	ParticleStretch(2.4, 0.5, "easeout")
	ParticleGravity(-9.0)
	ParticleDrag(0.15)
	ParticleCollide(0, 0.7)

	for _i = 1, 28 do
		local a = math.random() * math.pi * 2
		local rad = 0.15 + math.random() * 0.55
		local outSpd = 1.6 + math.random() * 3.4
		local upSpd = 4.5 + math.random() * 6.5
		SpawnParticle(
			VecAdd(center, Vec(math.cos(a) * rad, 0.1, math.sin(a) * rad)),
			Vec(math.cos(a) * outSpd, upSpd, math.sin(a) * outSpd),
			0.45 + math.random() * 0.35
		)
	end
end

--- @param pid number Player ID to spawn updraft trail beneath
--- @param intensity number Intensity multiplier (0.2..2.0)
--- @param r number Core red
--- @param g number Core green
--- @param b number Core blue
--- @param hr number Highlight red
--- @param hg number Highlight green
--- @param hb number Highlight blue
--- @return nil
local function spawnUpdraftTrail(pid, intensity, r, g, b, hr, hg, hb)
	if type(pid) ~= "number" or pid <= 0 or not IsPlayerValid(pid) then return end
	local tr = GetPlayerTransform(pid)
	if type(tr) ~= "table" or type(tr.pos) ~= "table" then return end

	local pos = tr.pos
	local vel = GetPlayerVelocity(pid) or Vec(0, 0, 0)
	local baseVel = Vec(
		(tonumber(vel[1]) or 0) * 0.15,
		-math.max(2.5, math.abs(tonumber(vel[2]) or 0) * 0.30),
		(tonumber(vel[3]) or 0) * 0.15
	)

	intensity = clamp(intensity or 1.0, 0.2, 2.0)

	-- Stretched thruster streaks beneath feet
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(hr, hg, hb, r, g, b)
	ParticleRadius(0.055, 0.01, "easeout")
	ParticleAlpha(0.90, 0.0, "linear")
	ParticleEmissive(4.2, 0.0, "easeout")
	ParticleStretch(2.2, 0.4, "easeout")
	ParticleGravity(-3.5)
	ParticleDrag(0.20)
	ParticleCollide(0)

	local count = math.max(5, math.floor(12 * intensity))
	for _i = 1, count do
		local a = math.random() * math.pi * 2
		local rad = 0.08 + math.random() * 0.34
		local spawn = VecAdd(pos, Vec(math.cos(a) * rad, 0.05 + math.random() * 0.35, math.sin(a) * rad))
		local spread = Vec(math.cos(a) * (0.6 + math.random() * 1.4), -1.0 - math.random() * 2.2, math.sin(a) * (0.6 + math.random() * 1.4))
		SpawnParticle(spawn, VecAdd(baseVel, spread), 0.32 + math.random() * 0.20)
	end

	-- Rising helical plasma wisps (Tile 5)
	ParticleReset()
	ParticleType("plain")
	ParticleTile(5)
	ParticleColor(r, g, b, r * 0.55, g * 0.55, b * 0.55)
	ParticleRadius(0.13, 0.025, "easeout")
	ParticleAlpha(0.45, 0.0, "linear")
	ParticleEmissive(2.0, 0.0, "easeout")
	ParticleRotation(8, 0, "easeout")
	ParticleGravity(-1.0)
	ParticleDrag(0.35)
	ParticleCollide(0)

	for _i = 1, 4 do
		local a = math.random() * math.pi * 2
		local rad = 0.12 + math.random() * 0.25
		local spawn = VecAdd(pos, Vec(math.cos(a) * rad, 0.10 + math.random() * 0.65, math.sin(a) * rad))
		SpawnParticle(spawn, Vec((math.random() - 0.5) * 1.2, -1.2 - math.random() * 1.2, (math.random() - 0.5) * 1.2), 0.35 + math.random() * 0.18)
	end
end

--- @param pos table Feet position for superjump boot charge-up pulse
--- @param r number Core red
--- @param g number Core green
--- @param b number Core blue
--- @param hr number Highlight red
--- @param hg number Highlight green
--- @param hb number Highlight blue
--- @return nil
local function spawnChargeUpBurst(pos, r, g, b, hr, hg, hb)
	local base = VecAdd(pos, Vec(0, 0.14, 0))

	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(1.0, 0.95, 0.55, r, g, b)
	ParticleRadius(0.055, 0.01, "easeout")
	ParticleAlpha(0.95, 0.0, "easeout")
	ParticleEmissive(4.8, 0.0, "easeout")
	ParticleStretch(1.8, 0.2, "easeout")
	ParticleGravity(1.8)
	ParticleDrag(0.35)
	ParticleCollide(0)

	local ringN = 20
	for i = 1, ringN do
		local a = (i / ringN) * math.pi * 2
		local ca, sa = math.cos(a), math.sin(a)
		local p = VecAdd(base, Vec(ca * 0.72, 0, sa * 0.72))
		-- Converge inward toward boots and rise slightly
		SpawnParticle(p, Vec(-ca * 2.2, 1.4 + math.random() * 0.8, -sa * 2.2), 0.34)
	end

	ParticleReset()
	ParticleType("plain")
	ParticleTile(5)
	ParticleColor(hr, hg, hb, r, g, b)
	ParticleRadius(0.10, 0.02, "easeout")
	ParticleAlpha(0.65, 0.0, "easeout")
	ParticleEmissive(2.8, 0.0, "easeout")
	ParticleRotation(7, 0)
	ParticleGravity(2.2)
	ParticleDrag(0.4)
	ParticleCollide(0)

	for _i = 1, 8 do
		local a = math.random() * math.pi * 2
		local rad = 0.15 + math.random() * 0.35
		SpawnParticle(VecAdd(base, Vec(math.cos(a) * rad, 0.05, math.sin(a) * rad)), Vec(0, 1.8 + math.random() * 1.4, 0), 0.36)
	end
end

local Super = {}

--- @summary Spawn superjump charge-up (dir.y < 0) or seismic launch shockwave VFX.
--- @param ev table|nil The VFX event containing pid, pos, and optional dir
--- @param fx table The VFX helper table
--- @return nil
function Super.vfx(ev, fx)
	if not ev or type(ev.pos) ~= "table" then return end
	local pid = tonumber(ev.pid) or 0
	local isArm = type(ev.dir) == "table" and (tonumber(ev.dir[2]) or 1) < 0
	local r, g, b, hr, hg, hb = resolveColors(fx, pid)

	if isArm then
		spawnChargeUpBurst(ev.pos, r, g, b, hr, hg, hb)
		local lightPos = VecAdd(ev.pos, Vec(0, 0.35, 0))
		if fx.flashLight then
			fx.flashLight(lightPos, 1.0, 0.92, 0.55, 2.6, 0.28, pid)
		end
		if fx.sound then
			fx.sound("spawn/select.ogg", lightPos, 0.65, 1.28)
		end
		return
	end

	spawnLaunchShockwave(ev.pos, r, g, b, hr, hg, hb)

	local lightPos = VecAdd(ev.pos, Vec(0, 0.6, 0))
	if fx.flashLight then
		fx.flashLight(lightPos, hr, hg, hb, 5.2, 0.42, 0)
	end
	if fx.sound then
		fx.sound("throw/l0.ogg", lightPos, 0.85, 1.08)
	end
	if fx.microShake then
		fx.microShake(pid, 0.16)
	end
	if fx.screenFlash then
		fx.screenFlash(pid, { hr, hg, hb }, 0.14, 0.26)
	end
end

--- @summary Initialize a continuous superjump updraft emitter (launch) or armed boot-crackle emitter (arm).
--- @param ev table|nil The VFX event with pid and optional dir fields
--- @param _fx table The VFX helper table (unused)
--- @param allocEmitter function|nil Allocator returning a fresh emitter table
--- @return table|nil The initialized emitter, or nil if invalid
function Super.startFx(ev, _fx, allocEmitter)
	if not ev then return nil end
	local pid = tonumber(ev.pid) or 0
	if pid == 0 then return nil end

	local isArm = type(ev.dir) == "table" and (tonumber(ev.dir[2]) or 1) < 0
	local t = now()
	local em = (type(allocEmitter) == "function" and allocEmitter()) or {}
	em.id = (HS.abilities and HS.abilities.ids and HS.abilities.ids.superjump) or "superjump"
	em.pid = pid
	em.isArm = isArm
	em.startedAt = t
	if isArm then
		local def = (HS.abilities and HS.abilities.def and HS.abilities.def(em.id)) or nil
		local armDur = (def and def.cfg and tonumber(def.cfg.armSeconds)) or 6.0
		em.duration = clamp(armDur, 0.5, 12.0)
		em.untilAt = t + em.duration
		em.nextAt = t + 0.08
		em.interval = 0.08
	else
		em.duration = 0.60
		em.untilAt = t + em.duration
		em.nextAt = t + 0.03
		em.interval = 0.03
	end
	return em
end

--- @summary Tick an active superjump updraft or armed boot-charge emitter each frame.
--- @param em table The active emitter state
--- @param _dt number Delta time since last tick
--- @param nowT number The current timestamp
--- @param fx table The VFX helper table
--- @param _ctx table|nil The tick context (unused)
--- @return nil
function Super.tickFx(em, _dt, nowT, fx, _ctx)
	local pid = tonumber(em and em.pid) or 0
	if pid == 0 or not IsPlayerValid(pid) then
		em.untilAt = 0
		return
	end

	-- Stop arm crackle immediately once the player launches or the armed window clears.
	if em.isArm then
		local sh = HS.select and HS.select.shared and HS.select.shared() or nil
		local armedMap = sh and sh.abilities and sh.abilities.armedUntil and sh.abilities.armedUntil[em.id] or nil
		local armedUntil = type(armedMap) == "table" and (tonumber(armedMap[pid]) or 0) or 0
		local srvNow = tonumber(sh and sh.meta and sh.meta.serverNow) or 0
		if armedUntil > 0 and srvNow > 0 and armedUntil <= srvNow then
			em.untilAt = 0
			return
		end
	end

	local interval = tonumber(em.interval) or 0.03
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

	local r, g, b, hr, hg, hb = resolveColors(fx, pid)
	if em.isArm then
		-- Subtle kinetic boot sparks while superjump is armed and ready.
		ParticleReset()
		ParticleType("plain")
		ParticleTile(4)
		ParticleColor(1.0, 0.94, 0.55, r, g, b)
		ParticleRadius(0.038, 0.008, "easeout")
		ParticleAlpha(0.85, 0.0, "linear")
		ParticleEmissive(3.8, 0.0, "easeout")
		ParticleStretch(1.4, 0.2, "easeout")
		ParticleGravity(1.5)
		ParticleDrag(0.30)
		ParticleCollide(0)

		for _i = 1, 3 do
			local a = math.random() * math.pi * 2
			local rad = 0.20 + math.random() * 0.22
			local sp = VecAdd(pos, Vec(math.cos(a) * rad, 0.08 + math.random() * 0.22, math.sin(a) * rad))
			SpawnParticle(sp, Vec(-math.sin(a) * 0.7, 1.2 + math.random() * 1.0, math.cos(a) * 0.7), 0.28)
		end
		if fx.light then
			fx.light(VecAdd(pos, Vec(0, 0.25, 0)), 1.0, 0.90, 0.50, 1.1)
		end
	else
		local dur = math.max(0.05, tonumber(em.duration) or 0.60)
		local progress = clamp((nowT - (tonumber(em.startedAt) or nowT)) / dur, 0, 1)
		local fade = 1.0 - progress * 0.70

		spawnUpdraftTrail(pid, fade, r, g, b, hr, hg, hb)
		if fx.light then
			fx.light(VecAdd(pos, Vec(0, 0.3, 0)), hr, hg, hb, 2.2 * fade)
		end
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

register((HS.abilities and HS.abilities.ids and HS.abilities.ids.superjump) or "superjump", Super)
