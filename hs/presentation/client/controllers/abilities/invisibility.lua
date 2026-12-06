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
	if n < a then return a end
	if n > b then return b end
	return n
end

--- @return number Current timestamp in seconds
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

local Invisibility = {}

--- @summary Spawn spectral cloak vanish (dir.y >= 0) or re-materialize uncloak (dir.y < 0) VFX.
--- @param ev table|nil The VFX event containing pid, pos, and optional dir fields
--- @param fx table The VFX helper table
--- @return nil
function Invisibility.vfx(ev, fx)
	if not ev then return end
	local pos = ev.pos
	if type(pos) ~= "table" then return end
	if not fx.vfxInRange(pos) then return end

	local pid = tonumber(ev.pid) or 0
	local isUncloak = type(ev.dir) == "table" and (tonumber(ev.dir[2]) or 1) < 0
	local r, g, b, hr, hg, hb = resolveColors(fx, pid)
	-- Foot anchor (server emits chest pos = feet + 0.9)
	local feet = VecAdd(pos, Vec(0, -0.85, 0))

	if isUncloak then
		-- Re-materialize: converging spectral shimmer + inward motes + soft low hiss
		ParticleReset()
		ParticleType("plain")
		ParticleTile(4)
		ParticleColor(1.0, 1.0, 1.0, r, g, b)
		ParticleRadius(0.045, 0.008, "easeout")
		ParticleAlpha(0.90, 0.0, "easeout")
		ParticleEmissive(4.5, 0.0, "easeout")
		ParticleStretch(1.6, 0.2, "easeout")
		ParticleGravity(0.2)
		ParticleDrag(0.30)
		ParticleCollide(0)

		for i = 1, 24 do
			local a = (i / 24) * math.pi * 2
			local ca, sa = math.cos(a), math.sin(a)
			local h = 0.2 + ((i % 6) / 6) * 1.45
			local sp = VecAdd(feet, Vec(ca * 0.85, h, sa * 0.85))
			SpawnParticle(sp, Vec(-ca * 2.4, 0.25, -sa * 2.4), 0.34)
		end

		ParticleReset()
		ParticleType("smoke")
		ParticleTile(0)
		ParticleColor(hr, hg, hb, r * 0.6, g * 0.6, b * 0.6)
		ParticleRadius(0.20, 0.55, "easeout")
		ParticleAlpha(0.30, 0.0, "easeout")
		ParticleEmissive(0.4, 0.0)
		ParticleGravity(0.6)
		ParticleDrag(0.50)
		ParticleCollide(0)

		for _i = 1, 8 do
			local a = math.random() * math.pi * 2
			SpawnParticle(VecAdd(feet, Vec(math.cos(a) * 0.25, 0.4 + math.random() * 1.0, math.sin(a) * 0.25)), Vec(math.cos(a) * 0.8, 0.4, math.sin(a) * 0.8), 0.42)
		end

		if fx.flashLight then
			fx.flashLight(pos, hr, hg, hb, 3.0, 0.30, pid)
		end
		if fx.sound then
			fx.sound("gas-s0.ogg", pos, 0.55, 0.85)
		end
		if fx.screenFlash then
			fx.screenFlash(pid, { hr, hg, hb }, 0.12, 0.24)
		end
		return
	end

	-- 1. Translucent dissolving smoke veil (lit by Teardown GI)
	ParticleReset()
	ParticleType("smoke")
	ParticleTile(0)
	ParticleColor(hr, hg, hb, r * 0.55, g * 0.55, b * 0.55)
	ParticleRadius(0.24, 0.72, "easeout")
	ParticleAlpha(0.40, 0.0, "easeout")
	ParticleEmissive(0.35, 0.0)
	ParticleGravity(1.1)
	ParticleDrag(0.55)
	ParticleCollide(0)

	for _i = 1, 16 do
		local a = math.random() * math.pi * 2
		local rad = 0.08 + math.random() * 0.32
		local h = 0.1 + math.random() * 1.55
		SpawnParticle(
			VecAdd(feet, Vec(math.cos(a) * rad, h, math.sin(a) * rad)),
			Vec(math.cos(a) * (0.4 + math.random() * 0.7), 0.7 + math.random() * 1.0, math.sin(a) * (0.4 + math.random() * 0.7)),
			0.55 + math.random() * 0.30
		)
	end

	-- 2. Ascending double-helix spectral wisps (Tile 5 + gentle swirl)
	ParticleReset()
	ParticleType("plain")
	ParticleTile(5)
	ParticleColor(hr, hg, hb, r * 0.65, g * 0.65, b * 0.65)
	ParticleRadius(0.11, 0.015, "easeout")
	ParticleAlpha(0.75, 0.0, "easeout")
	ParticleEmissive(2.6, 0.0, "easeout")
	ParticleRotation(5.0, 0.5, "easeout")
	ParticleGravity(1.6)
	ParticleDrag(0.42)
	ParticleCollide(0)

	for i = 1, 24 do
		local frac = (i - 1) / 24
		local h = frac * 1.85
		local angle = frac * math.pi * 4.0 + ((i % 2) * math.pi)
		local rad = 0.36 * (1.0 - frac * 0.35)
		local sp = VecAdd(feet, Vec(math.cos(angle) * rad, h, math.sin(angle) * rad))
		local vel = Vec(-math.sin(angle) * 0.9, 1.1 + math.random() * 0.7, math.cos(angle) * 0.9)
		SpawnParticle(sp, vel, 0.45 + math.random() * 0.25)
	end

	-- 3. Crisp dissolving pinpoint motes (Tile 4)
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(1.0, 1.0, 1.0, r, g, b)
	ParticleRadius(0.035, 0.005, "easeout")
	ParticleAlpha(0.90, 0.0, "linear")
	ParticleEmissive(4.0, 0.0, "easeout")
	ParticleGravity(1.8)
	ParticleDrag(0.35)
	ParticleCollide(0)

	for _i = 1, 22 do
		local a = math.random() * math.pi * 2
		local rad = 0.1 + math.random() * 0.42
		local h = math.random() * 1.75
		SpawnParticle(
			VecAdd(feet, Vec(math.cos(a) * rad, h, math.sin(a) * rad)),
			Vec((math.random() - 0.5) * 0.8, 1.2 + math.random() * 1.8, (math.random() - 0.5) * 0.8),
			0.40 + math.random() * 0.35
		)
	end

	if fx.flashLight then
		fx.flashLight(pos, hr, hg, hb, 2.8, 0.36, 0)
	end
	if fx.sound then
		fx.sound("gas-s0.ogg", pos, 0.65, 1.25)
	end
	if fx.screenFlash then
		fx.screenFlash(pid, { hr, hg, hb }, 0.15, 0.32)
	end
end

--- @summary Initialize a lingering vanish-origin mist emitter (stays at origin so it never reveals the cloaked player).
--- @param ev table|nil The VFX event with pid and pos fields
--- @param _fx table The VFX helper table (unused)
--- @param allocEmitter function|nil Allocator returning a fresh emitter table
--- @return table|nil The initialized emitter, or nil if invalid
function Invisibility.startFx(ev, _fx, allocEmitter)
	if not ev or type(ev.pos) ~= "table" then return nil end
	local isUncloak = type(ev.dir) == "table" and (tonumber(ev.dir[2]) or 1) < 0
	if isUncloak then return nil end
	local pid = tonumber(ev.pid) or 0
	if pid == 0 then return nil end

	local t = now()
	local em = (type(allocEmitter) == "function" and allocEmitter()) or {}
	em.id = (HS.abilities and HS.abilities.ids and HS.abilities.ids.invisibility) or "invisibility"
	em.pid = pid
	-- Anchor at the vanish position rather than chasing the invisible player!
	em.originFeet = Vec(tonumber(ev.pos[1]) or 0, (tonumber(ev.pos[2]) or 0) - 0.85, tonumber(ev.pos[3]) or 0)
	em.startedAt = t
	em.duration = 0.36
	em.untilAt = t + em.duration
	em.nextAt = t + 0.045
	em.interval = 0.045
	return em
end

--- @summary Tick the brief lingering mist at the vanish origin.
--- @param em table The active emitter state
--- @param _dt number Delta time since last tick
--- @param nowT number The current timestamp
--- @param fx table The VFX helper table
--- @param _ctx table|nil The tick context (unused)
--- @return nil
function Invisibility.tickFx(em, _dt, nowT, fx, _ctx)
	local feet = em and em.originFeet
	if type(feet) ~= "table" then
		em.untilAt = 0
		return
	end

	local nextAt = tonumber(em.nextAt) or nowT
	if nowT < nextAt then return end

	if not fx.vfxInRange(feet) then
		em.nextAt = nowT + 0.10
		return
	end

	local dur = math.max(0.05, tonumber(em.duration) or 0.36)
	local p = clamp((nowT - (tonumber(em.startedAt) or nowT)) / dur, 0, 1)
	local fade = 1.0 - p

	local pid = tonumber(em.pid) or 0
	local r, g, b, hr, hg, hb = resolveColors(fx, pid)

	ParticleReset()
	ParticleType("plain")
	ParticleTile(5)
	ParticleColor(hr, hg, hb, r * 0.6, g * 0.6, b * 0.6)
	ParticleRadius(0.09 * fade + 0.02, 0.01, "easeout")
	ParticleAlpha(0.45 * fade, 0.0, "linear")
	ParticleEmissive(1.8 * fade, 0.0)
	ParticleRotation(4, 0)
	ParticleGravity(1.4)
	ParticleDrag(0.45)
	ParticleCollide(0)

	for _i = 1, 5 do
		local a = math.random() * math.pi * 2
		local rad = 0.12 + math.random() * 0.30
		local h = math.random() * 1.65
		SpawnParticle(
			VecAdd(feet, Vec(math.cos(a) * rad, h, math.sin(a) * rad)),
			Vec((math.random() - 0.5) * 0.5, 0.9 + math.random() * 1.1, (math.random() - 0.5) * 0.5),
			0.32 + math.random() * 0.18
		)
	end

	em.nextAt = nowT + (tonumber(em.interval) or 0.045)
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

register((HS.abilities and HS.abilities.ids and HS.abilities.ids.invisibility) or "invisibility", Invisibility)
