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
	local tc = fx.casterTeamColor(pid, HS.const.TEAM_SEEKERS)
	if fx.vividColor then
		return fx.vividColor(tc)
	end
	local r, g, b = fx.lightenColor(tc)
	return r, g, b, 1, 1, 1
end

--- @param origin table Center position of the sonar wave
--- @param radius number Current ring radius in meters
--- @param speed number Outward radial velocity
--- @param fade number Opacity/intensity multiplier (0..1)
--- @param r number Core red
--- @param g number Core green
--- @param b number Core blue
--- @param hr number Highlight red
--- @param hg number Highlight green
--- @param hb number Highlight blue
--- @return nil
local function spawnSonarRing(origin, radius, speed, fade, r, g, b, hr, hg, hb)
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(hr, hg, hb, r, g, b)
	ParticleRadius(0.085 * fade + 0.02, 0.012, "easeout")
	ParticleAlpha(0.85 * fade, 0.0, "easeout")
	ParticleEmissive(4.8 * fade, 0.0, "easeout")
	ParticleStretch(1.5, 0.2, "easeout")
	ParticleGravity(0.0)
	ParticleDrag(0.35)
	ParticleCollide(0)

	local count = math.min(56, math.max(18, math.floor(14 + radius * 4.5)))
	for i = 1, count do
		local a = (i / count) * math.pi * 2
		local ca, sa = math.cos(a), math.sin(a)
		local p = VecAdd(origin, Vec(ca * radius, 0.0, sa * radius))
		SpawnParticle(p, Vec(ca * speed, 0.0, sa * speed), 0.28 + 0.14 * fade)
	end
end

local Radar = {}

--- @summary Spawn tactical sonar burst, vertical beacon spire, light pulse, and sonar ping audio.
--- @param ev table|nil The VFX event containing pid and pos fields
--- @param fx table The VFX helper table
--- @return nil
function Radar.vfx(ev, fx)
	if not ev then return end
	local pos = ev.pos
	if type(pos) ~= "table" then return end
	if not fx.vfxInRange(pos) then return end

	local pid = tonumber(ev.pid) or 0
	local r, g, b, hr, hg, hb = resolveColors(fx, pid)
	local chest = VecAdd(pos, Vec(0, 1.0, 0))

	-- 1. Initial tight sonar ring
	spawnSonarRing(chest, 0.45, 7.5, 1.0, r, g, b, hr, hg, hb)

	-- 2. Vertical sonar beacon spire rising from caster
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(1.0, 1.0, 1.0, r, g, b)
	ParticleRadius(0.06, 0.01, "easeout")
	ParticleAlpha(0.95, 0.0, "easeout")
	ParticleEmissive(5.5, 0.0, "easeout")
	ParticleStretch(2.6, 0.4, "easeout")
	ParticleGravity(0.5)
	ParticleDrag(0.25)
	ParticleCollide(0)

	for i = 1, 14 do
		local a = math.random() * math.pi * 2
		local rad = math.random() * 0.16
		SpawnParticle(
			VecAdd(chest, Vec(math.cos(a) * rad, (i - 1) * 0.08, math.sin(a) * rad)),
			Vec(math.cos(a) * 0.4, 3.2 + math.random() * 4.5, math.sin(a) * 0.4),
			0.38 + math.random() * 0.22
		)
	end

	if fx.flashLight then
		fx.flashLight(chest, hr, hg, hb, 4.8, 0.55, pid)
	end
	if fx.sound then
		fx.sound("robot/alert.ogg", chest, 0.55, 1.35)
	end
	if fx.screenFlash then
		fx.screenFlash(pid, { hr, hg, hb }, 0.12, 0.28)
	end
end

--- @summary Initialize a dual-wave expanding sonar ring emitter anchored at cast origin.
--- @param ev table|nil The VFX event with pid and pos fields
--- @param _fx table The VFX helper table (unused)
--- @param allocEmitter function|nil Allocator returning a fresh emitter table
--- @return table|nil The initialized emitter, or nil if invalid
function Radar.startFx(ev, _fx, allocEmitter)
	if not ev or type(ev.pos) ~= "table" then return nil end
	local pid = tonumber(ev.pid) or 0
	if pid == 0 then return nil end

	local t = now()
	local em = (type(allocEmitter) == "function" and allocEmitter()) or {}
	em.id = (HS.abilities and HS.abilities.ids and HS.abilities.ids.radar) or "radar"
	em.pid = pid
	em.origin = Vec(tonumber(ev.pos[1]) or 0, (tonumber(ev.pos[2]) or 0) + 1.0, tonumber(ev.pos[3]) or 0)
	em.startedAt = t
	em.duration = 0.62
	em.untilAt = t + em.duration
	em.nextAt = t + 0.045
	em.interval = 0.045
	return em
end

--- @summary Tick expanding concentric sonar wave rings.
--- @param em table The active emitter state
--- @param _dt number Delta time since last tick
--- @param nowT number The current timestamp
--- @param fx table The VFX helper table
--- @param _ctx table|nil The tick context (unused)
--- @return nil
function Radar.tickFx(em, _dt, nowT, fx, _ctx)
	local origin = em and em.origin
	if type(origin) ~= "table" then
		em.untilAt = 0
		return
	end

	local nextAt = tonumber(em.nextAt) or nowT
	if nowT < nextAt then return end

	if not fx.vfxInRange(origin) then
		em.nextAt = nowT + 0.10
		return
	end

	local dur = math.max(0.05, tonumber(em.duration) or 0.62)
	local p = clamp((nowT - (tonumber(em.startedAt) or nowT)) / dur, 0, 1)
	local pid = tonumber(em.pid) or 0
	local r, g, b, hr, hg, hb = resolveColors(fx, pid)

	-- Primary sweeping wave (ease-out expansion 0.8m -> 11m)
	local eased = 1.0 - (1.0 - p) * (1.0 - p)
	local radius1 = 0.8 + eased * 10.5
	local fade1 = clamp(1.0 - p * 0.85, 0.15, 1.0)
	spawnSonarRing(origin, radius1, 2.2, fade1, r, g, b, hr, hg, hb)

	-- Secondary echo wave trailing slightly behind
	if p >= 0.22 then
		local p2 = clamp((p - 0.22) / 0.78, 0, 1)
		local e2 = 1.0 - (1.0 - p2) * (1.0 - p2)
		local radius2 = 0.6 + e2 * 7.2
		local fade2 = clamp((1.0 - p2) * 0.65, 0.10, 0.7)
		spawnSonarRing(VecAdd(origin, Vec(0, -0.45, 0)), radius2, 1.6, fade2, r, g, b, hr, hg, hb)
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

register((HS.abilities and HS.abilities.ids and HS.abilities.ids.radar) or "radar", Radar)
