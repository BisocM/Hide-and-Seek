HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.abilities = HS.cli.abilities or {}

local C = HS.cli.abilities

local Invisibility = {}

--- @summary Spawn one-shot invisibility activation VFX particles.
--- @param ev table|nil The VFX event containing pid and pos fields
--- @param fx table The VFX helper table
--- @return nil
function Invisibility.vfx(ev, fx)
	if not ev then return end
	local pos = ev.pos
	if type(pos) ~= "table" then return end
	if not fx.vfxInRange(pos) then return end

	local tc = teamsGetColor(HS.const.TEAM_HIDERS)
	local r, g, b = fx.lightenColor(tc)

	ParticleReset()
	ParticleType("plain")
	ParticleTile(0)
	ParticleColor(r, g, b, r * 0.7, g * 0.7, b * 0.7)
	ParticleRadius(0.08, 0.005, "easeout", 0.0, 1.0)
	ParticleAlpha(0.70, 0.0, "linear", 0.0, 1.0)
	ParticleEmissive(2.0, 0.0, "linear", 0.0, 1.0)
	ParticleGravity(1.5)
	ParticleDrag(0.35)
	ParticleCollide(0)

	local base = VecAdd(pos, Vec(0, 0.1, 0))
	for _i = 1, 40 do
		local h = math.random() * 1.8
		local angle = math.random() * math.pi * 2
		local radius = 0.2 + math.random() * 0.35
		local spawn = VecAdd(base, Vec(
			math.cos(angle) * radius,
			h,
			math.sin(angle) * radius
		))
		local vel = Vec(
			math.cos(angle) * (0.5 + math.random() * 1.0),
			1.0 + math.random() * 2.0,
			math.sin(angle) * (0.5 + math.random() * 1.0)
		)
		SpawnParticle(spawn, vel, 0.5 + math.random() * 0.3)
	end
end

--- @summary Initialize a continuous invisibility shimmer emitter.
--- @param ev table|nil The VFX event with pid field
--- @param _fx table The VFX helper table (unused)
--- @param allocEmitter function|nil Allocator returning a fresh emitter table
--- @return table|nil The initialized emitter, or nil if invalid
function Invisibility.startFx(ev, _fx, allocEmitter)
	if not ev then return nil end
	local pid = tonumber(ev.pid) or 0
	if pid == 0 then return nil end

	local em = (type(allocEmitter) == "function" and allocEmitter()) or {}
	em.id = (HS.abilities and HS.abilities.ids and HS.abilities.ids.invisibility) or "invisibility"
	em.pid = pid
	local now = (HS.util and HS.util.time and HS.util.time.now and HS.util.time.now()) or 0
	em.untilAt = now + 0.45
	em.nextAt = now
	em.interval = 0.04
	return em
end

--- @summary Tick an active invisibility shimmer emitter each frame.
--- @param em table The active emitter state
--- @param _dt number Delta time since last tick
--- @param nowT number The current timestamp
--- @param fx table The VFX helper table
--- @param _ctx table|nil The tick context
--- @return nil
function Invisibility.tickFx(em, _dt, nowT, fx, _ctx)
	local pid = tonumber(em and em.pid) or 0
	if pid == 0 or not IsPlayerValid(pid) then
		em.untilAt = 0
		return
	end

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

	local tc = teamsGetColor(HS.const.TEAM_HIDERS)
	local r, g, b = fx.lightenColor(tc)

	ParticleReset()
	ParticleType("plain")
	ParticleTile(0)
	ParticleColor(r, g, b)
	ParticleRadius(0.06, 0.003, "easeout")
	ParticleAlpha(0.5, 0.0)
	ParticleEmissive(1.8, 0.0)
	ParticleGravity(1.8)
	ParticleDrag(0.4)
	ParticleCollide(0)

	local base = VecAdd(pos, Vec(0, 0.1, 0))
	for _i = 1, 6 do
		local h = math.random() * 1.7
		local angle = math.random() * math.pi * 2
		local radius = 0.15 + math.random() * 0.25
		local spawn = VecAdd(base, Vec(
			math.cos(angle) * radius,
			h,
			math.sin(angle) * radius
		))
		local vel = Vec(
			(math.random() - 0.5) * 0.4,
			0.8 + math.random() * 1.2,
			(math.random() - 0.5) * 0.4
		)
		SpawnParticle(spawn, vel, 0.35 + math.random() * 0.2)
	end

	em.nextAt = nowT + (tonumber(em.interval) or 0.04)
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
