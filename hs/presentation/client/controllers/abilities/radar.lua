HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.abilities = HS.cli.abilities or {}

local C = HS.cli.abilities

local Radar = {}

--- @summary Spawn one-shot radar pulse VFX particles.
--- @param ev table|nil The VFX event containing pid and pos fields
--- @param fx table The VFX helper table
--- @return nil
function Radar.vfx(ev, fx)
	if not ev then return end
	local pos = ev.pos
	if type(pos) ~= "table" then return end
	if not fx.vfxInRange(pos) then return end

	local tc = teamsGetColor(HS.const.TEAM_SEEKERS)
	local r, g, b = fx.lightenColor(tc)

	ParticleReset()
	ParticleType("plain")
	ParticleTile(0)
	ParticleColor(r, g, b, r * 0.8, g * 0.8, b * 0.8)
	ParticleRadius(0.10, 0.015, "easeout", 0.0, 1.0)
	ParticleAlpha(0.75, 0.0, "linear", 0.0, 1.0)
	ParticleEmissive(2.5, 0.0, "linear", 0.0, 1.0)
	ParticleGravity(0.0)
	ParticleDrag(0.5)
	ParticleCollide(0)

	local base = VecAdd(pos, Vec(0, 1.0, 0))
	for _i = 1, 48 do
		local angle = math.random() * math.pi * 2
		local speed = 3.0 + math.random() * 5.0
		local spawn = VecAdd(base, Vec(
			math.cos(angle) * 0.3,
			(math.random() - 0.5) * 0.4,
			math.sin(angle) * 0.3
		))
		local vel = Vec(
			math.cos(angle) * speed,
			(math.random() - 0.5) * 1.0,
			math.sin(angle) * speed
		)
		SpawnParticle(spawn, vel, 0.4 + math.random() * 0.3)
	end
end

--- @summary Initialize a continuous radar ring emitter.
--- @param ev table|nil The VFX event with pid field
--- @param _fx table The VFX helper table (unused)
--- @param allocEmitter function|nil Allocator returning a fresh emitter table
--- @return table|nil The initialized emitter, or nil if invalid
function Radar.startFx(ev, _fx, allocEmitter)
	if not ev then return nil end
	local pid = tonumber(ev.pid) or 0
	if pid == 0 then return nil end

	local em = (type(allocEmitter) == "function" and allocEmitter()) or {}
	em.id = (HS.abilities and HS.abilities.ids and HS.abilities.ids.radar) or "radar"
	em.pid = pid
	local now = (HS.util and HS.util.time and HS.util.time.now and HS.util.time.now()) or 0
	em.untilAt = now + 0.50
	em.nextAt = now
	em.interval = 0.03
	em._ring = 0
	return em
end

--- @summary Tick an active radar ring emitter each frame.
--- @param em table The active emitter state
--- @param _dt number Delta time since last tick
--- @param nowT number The current timestamp
--- @param fx table The VFX helper table
--- @param _ctx table|nil The tick context
--- @return nil
function Radar.tickFx(em, _dt, nowT, fx, _ctx)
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

	local tc = teamsGetColor(HS.const.TEAM_SEEKERS)
	local r, g, b = fx.lightenColor(tc)

	em._ring = (em._ring or 0) + 1
	local ringRadius = em._ring * 0.6

	ParticleReset()
	ParticleType("plain")
	ParticleTile(0)
	ParticleColor(r, g, b)
	ParticleRadius(0.07, 0.005, "easeout")
	ParticleAlpha(0.6, 0.0)
	ParticleEmissive(2.0, 0.0)
	ParticleGravity(0.0)
	ParticleDrag(0.8)
	ParticleCollide(0)

	local base = VecAdd(pos, Vec(0, 1.0, 0))
	local count = math.floor(8 + ringRadius * 4)
	for i = 1, count do
		local angle = (i / count) * math.pi * 2
		local spawn = VecAdd(base, Vec(
			math.cos(angle) * ringRadius,
			0,
			math.sin(angle) * ringRadius
		))
		local vel = Vec(
			math.cos(angle) * 1.5,
			(math.random() - 0.5) * 0.3,
			math.sin(angle) * 1.5
		)
		SpawnParticle(spawn, vel, 0.25 + math.random() * 0.15)
	end

	em.nextAt = nowT + (tonumber(em.interval) or 0.03)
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
