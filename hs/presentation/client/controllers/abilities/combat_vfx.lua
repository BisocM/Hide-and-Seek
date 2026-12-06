HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.abilities = HS.cli.abilities or {}

local C = HS.cli.abilities

--- @param id string The VFX identifier
--- @param impl table The VFX implementation table
--- @return boolean True if registration succeeded
local function register(id, impl)
	if type(C.register) == "function" then
		return C.register(id, impl)
	end
	C._pendingImpl = C._pendingImpl or {}
	C._pendingImpl[#C._pendingImpl + 1] = { id = id, impl = impl }
	return true
end

-- ============================================================
-- Tag / Elimination Impact VFX
-- ============================================================

local TagImpact = {}

--- @summary Spawn a crisp gold/team spark burst, shock ring, light flash, and chime when a player is tagged or eliminated.
--- @param ev table|nil The VFX event containing pid and pos fields
--- @param fx table The VFX helper table
--- @return nil
function TagImpact.vfx(ev, fx)
	if not ev or type(ev.pos) ~= "table" then return end
	if not fx.vfxInRange(ev.pos) then return end

	local pid = tonumber(ev.pid) or 0
	local center = VecAdd(ev.pos, Vec(0, 1.0, 0))
	local tc = fx.casterTeamColor(pid, HS.const.TEAM_HIDERS)
	local r, g, b, hr, hg, hb = 0.35, 0.72, 1.0, 1.0, 0.94, 0.75
	if fx.vividColor then
		r, g, b, hr, hg, hb = fx.vividColor(tc)
	end

	-- 1. Bright gold-to-team radial catch ring
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(1.0, 0.92, 0.55, r, g, b)
	ParticleRadius(0.085, 0.012, "easeout")
	ParticleAlpha(0.95, 0.0, "easeout")
	ParticleEmissive(5.8, 0.0, "easeout")
	ParticleStretch(2.2, 0.3, "easeout")
	ParticleGravity(-1.0)
	ParticleDrag(0.32)
	ParticleCollide(0)

	local ringN = 28
	for i = 1, ringN do
		local a = (i / ringN) * math.pi * 2
		local ca, sa = math.cos(a), math.sin(a)
		local spd = 4.2 + math.random() * 2.4
		SpawnParticle(VecAdd(center, Vec(ca * 0.25, 0, sa * 0.25)), Vec(ca * spd, 0.4 + math.random() * 1.2, sa * spd), 0.38 + math.random() * 0.16)
	end

	-- 2. Crisp rising catch sparks with world bounce
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(1.0, 0.96, 0.78, 1.0, 0.78, 0.25)
	ParticleRadius(0.048, 0.006, "easein")
	ParticleAlpha(1.0, 0.0, "linear")
	ParticleEmissive(6.5, 0.0, "easeout")
	ParticleStretch(2.4, 0.4, "easeout")
	ParticleGravity(-9.0)
	ParticleDrag(0.18)
	ParticleCollide(0, 0.7)

	for _i = 1, 24 do
		local a = math.random() * math.pi * 2
		local spd = 1.8 + math.random() * 4.2
		SpawnParticle(center, Vec(math.cos(a) * spd, 2.5 + math.random() * 5.0, math.sin(a) * spd), 0.45 + math.random() * 0.32)
	end

	-- 3. Soft vanish smoke puff
	ParticleReset()
	ParticleType("smoke")
	ParticleTile(0)
	ParticleColor(hr, hg, hb, r * 0.65, g * 0.65, b * 0.65)
	ParticleRadius(0.28, 0.80, "easeout")
	ParticleAlpha(0.42, 0.0, "easeout")
	ParticleEmissive(0.30, 0.0)
	ParticleGravity(0.7)
	ParticleDrag(0.50)
	ParticleCollide(0)

	for _i = 1, 14 do
		local a = math.random() * math.pi * 2
		local rad = 0.15 + math.random() * 0.35
		SpawnParticle(
			VecAdd(center, Vec(math.cos(a) * rad, (math.random() - 0.5) * 0.8, math.sin(a) * rad)),
			Vec(math.cos(a) * (1.2 + math.random() * 1.6), 0.6 + math.random() * 1.0, math.sin(a) * (1.2 + math.random() * 1.6)),
			0.55 + math.random() * 0.25
		)
	end

	if fx.flashLight then
		fx.flashLight(center, 1.0, 0.88, 0.55, 5.2, 0.42, 0)
	end
	if fx.sound then
		fx.sound("pickup.ogg", center, 0.80, 1.15)
	end
	if fx.microShake then
		fx.microShake(pid, 0.18)
	end
	if fx.screenFlash then
		fx.screenFlash(pid, { 1.0, 0.85, 0.45 }, 0.22, 0.35)
	end
end

-- ============================================================
-- Infection Conversion Impact VFX
-- ============================================================

local InfectImpact = {}

--- @summary Spawn a crimson seeker-conversion burst, rising plasma wisps, light flash, and alert sting.
--- @param ev table|nil The VFX event containing pid and pos fields
--- @param fx table The VFX helper table
--- @return nil
function InfectImpact.vfx(ev, fx)
	if not ev or type(ev.pos) ~= "table" then return end
	if not fx.vfxInRange(ev.pos) then return end

	local pid = tonumber(ev.pid) or 0
	local center = VecAdd(ev.pos, Vec(0, 1.0, 0))
	local tc = (HS.engine and HS.engine.teamColor and HS.engine.teamColor(HS.const.TEAM_SEEKERS)) or { 0.85, 0.22, 0.20, 1 }
	local r, g, b, hr, hg, hb = 0.90, 0.22, 0.18, 1.0, 0.58, 0.48
	if fx.vividColor then
		r, g, b, hr, hg, hb = fx.vividColor(tc)
	end

	-- 1. Expanding crimson shockwave ring
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(hr, hg, hb, r, g, b)
	ParticleRadius(0.095, 0.015, "easeout")
	ParticleAlpha(0.95, 0.0, "easeout")
	ParticleEmissive(6.0, 0.0, "easeout")
	ParticleStretch(2.4, 0.3, "easeout")
	ParticleGravity(0.0)
	ParticleDrag(0.30)
	ParticleCollide(0)

	local ringN = 32
	for i = 1, ringN do
		local a = (i / ringN) * math.pi * 2
		local ca, sa = math.cos(a), math.sin(a)
		local spd = 5.0 + math.random() * 2.5
		SpawnParticle(VecAdd(center, Vec(ca * 0.25, 0, sa * 0.25)), Vec(ca * spd, (math.random() - 0.3) * 1.2, sa * spd), 0.42 + math.random() * 0.16)
	end

	-- 2. Rising crimson energy wisps (Tile 5)
	ParticleReset()
	ParticleType("plain")
	ParticleTile(5)
	ParticleColor(1.0, 0.65, 0.45, r * 0.8, g * 0.3, b * 0.3)
	ParticleRadius(0.15, 0.025, "easeout")
	ParticleAlpha(0.85, 0.0, "easeout")
	ParticleEmissive(4.2, 0.0, "easeout")
	ParticleRotation(7.5, 1.0, "easeout")
	ParticleGravity(2.4)
	ParticleDrag(0.35)
	ParticleCollide(0)

	for _i = 1, 20 do
		local a = math.random() * math.pi * 2
		local rad = 0.15 + math.random() * 0.48
		local h = (math.random() - 0.5) * 1.2
		SpawnParticle(
			VecAdd(center, Vec(math.cos(a) * rad, h, math.sin(a) * rad)),
			Vec(math.cos(a) * 1.2, 1.8 + math.random() * 2.4, math.sin(a) * 1.2),
			0.50 + math.random() * 0.28
		)
	end

	-- 3. Dark crimson smoke cloud
	ParticleReset()
	ParticleType("smoke")
	ParticleTile(0)
	ParticleColor(r * 0.85, g * 0.35, b * 0.35, 0.18, 0.06, 0.06)
	ParticleRadius(0.30, 0.88, "easeout")
	ParticleAlpha(0.48, 0.0, "easeout")
	ParticleEmissive(0.5, 0.0)
	ParticleGravity(0.9)
	ParticleDrag(0.48)
	ParticleCollide(0)

	for _i = 1, 16 do
		local a = math.random() * math.pi * 2
		local rad = 0.15 + math.random() * 0.42
		SpawnParticle(
			VecAdd(center, Vec(math.cos(a) * rad, (math.random() - 0.5) * 0.9, math.sin(a) * rad)),
			Vec(math.cos(a) * (1.4 + math.random() * 1.8), 0.7 + math.random() * 1.2, math.sin(a) * (1.4 + math.random() * 1.8)),
			0.60 + math.random() * 0.30
		)
	end

	if fx.flashLight then
		fx.flashLight(center, 1.0, 0.25, 0.18, 6.0, 0.50, 0)
	end
	if fx.sound then
		fx.sound("light/spark0.ogg", center, 0.80, 0.95)
		fx.sound("warning-beep.ogg", center, 0.55, 1.15)
	end
	if fx.microShake then
		fx.microShake(pid, 0.22)
	end
	if fx.screenFlash then
		fx.screenFlash(pid, { 1.0, 0.22, 0.18 }, 0.28, 0.45)
	end
end

-- ============================================================
-- Hunt Start (Seekers Released) VFX
-- ============================================================

local HuntStart = {}

--- @summary Spawn a dramatic crimson unfreeze release wave and hunt horn when seekers are released.
--- @param ev table|nil The VFX event containing pid and pos fields
--- @param fx table The VFX helper table
--- @return nil
function HuntStart.vfx(ev, fx)
	if not ev or type(ev.pos) ~= "table" then return end
	local pid = tonumber(ev.pid) or 0
	local center = VecAdd(ev.pos, Vec(0, 1.0, 0))
	local tc = (HS.engine and HS.engine.teamColor and HS.engine.teamColor(HS.const.TEAM_SEEKERS)) or { 0.85, 0.22, 0.20, 1 }
	local r, g, b, hr, hg, hb = 0.88, 0.24, 0.20, 1.0, 0.55, 0.45
	if fx.vividColor then
		r, g, b, hr, hg, hb = fx.vividColor(tc)
	end

	if fx.vfxInRange(center) then
		ParticleReset()
		ParticleType("plain")
		ParticleTile(4)
		ParticleColor(hr, hg, hb, r, g, b)
		ParticleRadius(0.10, 0.015, "easeout")
		ParticleAlpha(0.95, 0.0, "easeout")
		ParticleEmissive(5.5, 0.0, "easeout")
		ParticleStretch(2.4, 0.3, "easeout")
		ParticleGravity(0)
		ParticleDrag(0.30)
		ParticleCollide(0)

		local ringN = 32
		for i = 1, ringN do
			local a = (i / ringN) * math.pi * 2
			local ca, sa = math.cos(a), math.sin(a)
			local spd = 5.5 + math.random() * 2.5
			SpawnParticle(VecAdd(center, Vec(ca * 0.35, 0, sa * 0.35)), Vec(ca * spd, 0.2 + math.random() * 0.6, sa * spd), 0.45 + math.random() * 0.15)
		end

		if fx.flashLight then
			fx.flashLight(center, hr, hg, hb, 5.5, 0.55, pid)
		end
	end

	-- Play hunt-start horn once globally (only for local player or nearest seeker)
	local localId = (HS.engine and HS.engine.localPlayerId and HS.engine.localPlayerId()) or 0
	if localId > 0 and pid == localId then
		if fx.sound then
			fx.sound("timer/game-start.ogg", center, 0.85, 1.0)
		end
		if fx.microShake then
			fx.microShake(pid, 0.14)
		end
		if fx.screenFlash then
			fx.screenFlash(pid, { hr, hg, hb }, 0.20, 0.40)
		end
	elseif fx.sound and fx.vfxInRange(center) then
		fx.sound("timer/game-start.ogg", center, 0.55, 1.0)
	end
end

-- ============================================================
-- Round Victory Celebration Fireworks VFX
-- ============================================================

local VictoryBurst = {}

--- @summary Spawn team-colored celebratory firework sparks and rotating confetti above winners.
--- @param ev table|nil The VFX event containing pid (teamId encoded in dir.x), pos fields
--- @param fx table The VFX helper table
--- @return nil
function VictoryBurst.vfx(ev, fx)
	if not ev or type(ev.pos) ~= "table" then return end
	if not fx.vfxInRange(ev.pos) then return end

	local winTeam = (type(ev.dir) == "table" and tonumber(ev.dir[1])) or HS.const.TEAM_HIDERS
	local tc = (HS.engine and HS.engine.teamColor and HS.engine.teamColor(winTeam)) or { 0.3, 0.7, 1.0, 1 }
	local r, g, b, hr, hg, hb = 0.3, 0.7, 1.0, 0.9, 0.96, 1.0
	if fx.vividColor then
		r, g, b, hr, hg, hb = fx.vividColor(tc)
	end
	local burstPos = VecAdd(ev.pos, Vec(0, 3.2, 0))

	-- 1. Radiant firework star trails (Tile 4 + Stretch)
	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(hr, hg, hb, r, g, b)
	ParticleRadius(0.11, 0.015, "easeout")
	ParticleAlpha(1.0, 0.0, "easeout")
	ParticleEmissive(7.0, 0.0, "easeout")
	ParticleStretch(2.2, 0.4, "easeout")
	ParticleGravity(-6.5)
	ParticleDrag(0.16)
	ParticleCollide(0)

	for _i = 1, 44 do
		local theta = math.random() * math.pi * 2
		local phi = (math.random() - 0.35) * math.pi
		local spd = 5.0 + math.random() * 6.5
		local vx = math.cos(theta) * math.cos(phi) * spd
		local vy = math.sin(phi) * spd + 3.0
		local vz = math.sin(theta) * math.cos(phi) * spd
		SpawnParticle(burstPos, Vec(vx, vy, vz), 0.95 + math.random() * 0.55)
	end

	-- 2. Tumbling gold & team-color confetti shards (Tile 6 + Rotation)
	ParticleReset()
	ParticleType("plain")
	ParticleTile(6)
	ParticleColor(1.0, 0.92, 0.40, r, g, b)
	ParticleRadius(0.08, 0.04, "linear")
	ParticleAlpha(1.0, 0.0, "easein")
	ParticleEmissive(2.8, 0.5)
	ParticleRotation(16.0, 4.0)
	ParticleGravity(-3.2)
	ParticleDrag(0.32)
	ParticleCollide(0, 0.6)

	for _i = 1, 32 do
		local a = math.random() * math.pi * 2
		local spd = 2.0 + math.random() * 4.5
		SpawnParticle(burstPos, Vec(math.cos(a) * spd, 2.5 + math.random() * 4.5, math.sin(a) * spd), 1.4 + math.random() * 0.8)
	end

	if fx.flashLight then
		fx.flashLight(burstPos, hr, hg, hb, 7.0, 0.65, 0)
	end
	if fx.sound then
		fx.sound("fireworks/firework-m0.ogg", burstPos, 0.70, 0.95 + math.random() * 0.2)
	end
end

-- ============================================================
-- Hider Whistle Taunt VFX
-- ============================================================

local TAUNT_SOUNDS = {
	"MOD/snd/taunts/whistle_two_tone.ogg",
	"MOD/snd/taunts/whistle_chirp.ogg",
	"MOD/snd/taunts/whistle_melody.ogg",
	"MOD/snd/taunts/whistle_slide.ogg",
}

local TauntVfx = {}

--- @summary Play a 3D positional whistle audio cue without visual effects.
--- @param ev table|nil The event containing pos and dir ({variant, autoFlag, 0})
--- @param fx table The VFX helper table
--- @return nil
function TauntVfx.vfx(ev, fx)
	if not ev or type(ev.pos) ~= "table" then return end
	if not fx.vfxInRange(ev.pos) then return end

	local pos = ev.pos
	local dir = type(ev.dir) == "table" and ev.dir or {}
	local variant = math.floor(tonumber(dir[1]) or 1)
	if variant < 1 or variant > #TAUNT_SOUNDS then
		variant = ((math.abs(variant) - 1) % #TAUNT_SOUNDS) + 1
	end

	if fx.sound then
		local pitch = 0.97 + math.random() * 0.06
		local played = fx.sound(TAUNT_SOUNDS[variant], pos, 0.45, pitch, 22.0)
		if not played then
			fx.sound("elevator-chime.ogg", pos, 0.35, 1.0, 20.0)
		end
	end
end

-- ============================================================
-- Seeker Superstrength Grab & Throw Feedback
-- ============================================================

local SuperstrengthGrab = {}

--- @summary Play a subtle heavy grab thud and micro-shake when lifting an object with superstrength.
--- @param ev table|nil Event containing pid and pos
--- @param fx table The VFX helper table
--- @return nil
function SuperstrengthGrab.vfx(ev, fx)
	if not ev or type(ev.pos) ~= "table" then return end
	if not fx.vfxInRange(ev.pos) then return end
	if fx.sound then
		fx.sound("grab0.ogg", ev.pos, 0.58, 0.78, 12.0)
	end
	if fx.microShake then
		fx.microShake(tonumber(ev.pid) or 0, 0.05)
	end
end

local SuperstrengthThrow = {}

--- @summary Play a punchy throw whoosh, subtle air burst, and camera shake when hurling an object.
--- @param ev table|nil Event containing pid, pos, and dir
--- @param fx table The VFX helper table
--- @return nil
function SuperstrengthThrow.vfx(ev, fx)
	if not ev or type(ev.pos) ~= "table" then return end
	if not fx.vfxInRange(ev.pos) then return end
	local pos = ev.pos
	local dir = (type(ev.dir) == "table" and VecLength(ev.dir) > 0.01) and VecNormalize(ev.dir) or Vec(0, 0, -1)

	ParticleReset()
	ParticleType("smoke")
	ParticleTile(0)
	ParticleColor(0.88, 0.90, 0.94, 0.65, 0.68, 0.72)
	ParticleRadius(0.24, 0.68, "easeout")
	ParticleAlpha(0.38, 0.0, "easeout")
	ParticleGravity(0.2)
	ParticleDrag(0.52)
	ParticleCollide(0)

	for i = 1, 10 do
		local a = (i / 10) * math.pi * 2
		local spread = Vec(math.cos(a) * 1.4, math.sin(a) * 1.0, math.sin(a) * 1.4)
		SpawnParticle(pos, VecAdd(VecScale(dir, 3.2), spread), 0.35 + math.random() * 0.18)
	end

	if fx.sound then
		fx.sound("throw/l0.ogg", pos, 0.72, 0.74, 20.0)
	end
	if fx.microShake then
		fx.microShake(tonumber(ev.pid) or 0, 0.16)
	end
end

register("tag_impact", TagImpact)
register("infect_impact", InfectImpact)
register("hunt_start", HuntStart)
register("victory_burst", VictoryBurst)
register("taunt", TauntVfx)
register("superstrength_grab", SuperstrengthGrab)
register("superstrength_throw", SuperstrengthThrow)
