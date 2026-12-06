HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.abilities = HS.cli.abilities or {}
HS.cli.footprints = HS.cli.footprints or {}

local C = HS.cli.abilities
local FPCli = HS.cli.footprints

FPCli._scan = FPCli._scan or nil
FPCli._sprites = FPCli._sprites or nil

local SPRITE_LEFT_PATH = "MOD/ui/sprites/footprint_left.png"
local SPRITE_RIGHT_PATH = "MOD/ui/sprites/footprint_right.png"
local FOOT_WIDTH = 0.24
local FOOT_HEIGHT = 0.44
local TOE_SPLAY_RAD = 0.095 -- ~5.5 deg natural outward toe angle per foot

--- @param v number Value to clamp
--- @param a number Minimum bound
--- @param b number Maximum bound
--- @return number Clamped value
local function clamp(v, a, b)
	local n = tonumber(v) or 0
	if n < a then return a end
	if n > b then return b end
	return n
end

--- @return number Current local monotonic timestamp in seconds
local function localNow()
	if HS.util and HS.util.time and HS.util.time.now then
		return HS.util.time.now()
	end
	return (HS.engine and HS.engine.now and HS.engine.now()) or 0
end

--- @param age number Footprint age in seconds
--- @param maxAge number Maximum scan age in seconds
--- @return number r Red component
--- @return number g Green component
--- @return number b Blue component
local function ageColor(age, maxAge)
	local frac = clamp((tonumber(age) or 0) / math.max(1.0, tonumber(maxAge) or 16.0), 0, 1)
	if frac <= 0.25 then
		-- Hot (<4s): crimson-red
		return 1.0, 0.22, 0.18
	elseif frac <= 0.62 then
		-- Warm (4..10s): bright amber-gold
		local u = (frac - 0.25) / 0.37
		return 1.0, 0.22 + 0.50 * u, 0.18 - 0.03 * u
	else
		-- Cooling (10..16s): electric cyan-teal
		local u = (frac - 0.62) / 0.38
		return 1.0 - 0.78 * u, 0.72 + 0.16 * u, 0.15 + 0.85 * u
	end
end

--- @summary Clear any active client-side footprint scan data and visor overlay.
--- @return nil
function FPCli.reset()
	FPCli._scan = nil
end

--- @summary Store a targeted footprint scan received from the server for timed 3D rendering.
--- @param points table|nil Array of footprint samples {x, y, z, fx, fz, age, side}
--- @param duration number|nil Scan overlay lifetime in seconds
--- @param maxAge number|nil Maximum age in seconds used for color ramping
--- @return nil
function FPCli.setScan(points, duration, maxAge)
	local t = localNow()
	local dur = clamp(tonumber(duration) or 6.0, 1.0, 15.0)
	FPCli._scan = {
		points = type(points) == "table" and points or {},
		startedAt = t,
		duration = dur,
		untilAt = t + dur,
		maxAge = math.max(1.0, tonumber(maxAge) or 16.0),
		moteNextAt = t,
	}
end

--- @return number leftHandle, number rightHandle Cached sprite handles (0 if unavailable)
local function ensureSprites()
	if type(FPCli._sprites) == "table" then
		return FPCli._sprites.left or 0, FPCli._sprites.right or 0
	end
	local leftH, rightH = 0, 0
	if type(LoadSprite) == "function" then
		leftH = tonumber(LoadSprite(SPRITE_LEFT_PATH)) or 0
		rightH = tonumber(LoadSprite(SPRITE_RIGHT_PATH)) or 0
	end
	FPCli._sprites = { left = leftH, right = rightH }
	return leftH, rightH
end

--- @param ax number Vector A x
--- @param ay number Vector A y
--- @param az number Vector A z
--- @param bx number Vector B x
--- @param by number Vector B y
--- @param bz number Vector B z
--- @return number, number, number Cross product A x B
local function cross3(ax, ay, az, bx, by, bz)
	return ay * bz - az * by, az * bx - ax * bz, ax * by - ay * bx
end

--- @param fx number Forward direction x
--- @param fz number Forward direction z
--- @param nx number Surface normal x
--- @param ny number Surface normal y
--- @param nz number Surface normal z
--- @param side number Foot side (-1 left, +1 right)
--- @return table rot Quaternion aligning sprite +Y to toe forward and +Z to surface normal
--- @return number rnx Normalized normal x
--- @return number rny Normalized normal y
--- @return number rnz Normalized normal z
--- @return number pfx Projected toe forward x
--- @return number pfz Projected toe forward z
--- @return number rx Surface right x
--- @return number rz Surface right z
local function buildFootprintBasis(fx, fz, nx, ny, nz, side)
	-- Normalize surface normal
	local nLen = math.sqrt(nx * nx + ny * ny + nz * nz)
	if nLen < 0.001 then
		nx, ny, nz = 0, 1, 0
	else
		nx, ny, nz = nx / nLen, ny / nLen, nz / nLen
	end

	-- Normalize horizontal forward + apply natural slight outward toe splay
	local fLen = math.sqrt(fx * fx + fz * fz)
	if fLen < 0.001 then
		fx, fz = 0, -1
	else
		fx, fz = fx / fLen, fz / fLen
	end
	local splay = (tonumber(side) or 1) * TOE_SPLAY_RAD
	local cs, sn = math.cos(splay), math.sin(splay)
	local baseRx, baseRz = -fz, fx
	local sfx = fx * cs + baseRx * sn
	local sfz = fz * cs + baseRz * sn

	-- Project forward onto surface tangent plane perpendicular to normal
	local dotFN = sfx * nx + sfz * nz
	local pfx = sfx - nx * dotFN
	local pfy = -ny * dotFN
	local pfz = sfz - nz * dotFN
	local pfLen = math.sqrt(pfx * pfx + pfy * pfy + pfz * pfz)
	if pfLen < 0.001 then
		pfx, pfy, pfz = 0, 0, -1
	else
		pfx, pfy, pfz = pfx / pfLen, pfy / pfLen, pfz / pfLen
	end

	-- Right = cross(fwd, normal) so that cross(normal, right) == fwd (+Y local = toe)
	local rx, ry, rz = cross3(pfx, pfy, pfz, nx, ny, nz)
	local rLen = math.sqrt(rx * rx + ry * ry + rz * rz)
	if rLen < 0.001 then
		rx, ry, rz = 1, 0, 0
	else
		rx, ry, rz = rx / rLen, ry / rLen, rz / rLen
	end

	local rot
	if type(QuatAlignXZ) == "function" then
		rot = QuatAlignXZ(Vec(rx, ry, rz), Vec(nx, ny, nz))
	else
		local yawDeg = math.deg(math.atan2(-pfx, -pfz))
		rot = QuatRotateQuat(QuatEuler(0, yawDeg, 0), QuatEuler(-90, 0, 0))
	end
	return rot, nx, ny, nz, pfx, pfz, rx, rz
end

--- @param px number Footprint center x
--- @param py number Footprint center y
--- @param pz number Footprint center z
--- @param fx number Forward x
--- @param fz number Forward z
--- @param rx number Right x
--- @param rz number Right z
--- @param r number Red color
--- @param g number Green color
--- @param b number Blue color
--- @param a number Alpha
--- @return nil
local function drawFootprintOutlineFallback(px, py, pz, fx, fz, rx, rz, r, g, b, a)
	if type(DrawLine) ~= "function" then return end
	local y = py + 0.04
	local function pt(u, v)
		return Vec(px + rx * u + fx * v, y, pz + rz * u + fz * v)
	end
	-- Forefoot oval contour
	local fore = {
		pt(0.0, 0.20), pt(0.08, 0.16), pt(0.09, 0.05),
		pt(0.05, -0.04), pt(-0.05, -0.04), pt(-0.09, 0.05), pt(-0.08, 0.16),
	}
	for k = 1, #fore do
		DrawLine(fore[k], fore[(k % #fore) + 1], r, g, b, a)
	end
	-- Heel contour
	local heel = {
		pt(0.06, -0.08), pt(0.06, -0.17), pt(0.0, -0.20), pt(-0.06, -0.17), pt(-0.06, -0.08),
	}
	for k = 1, #heel do
		DrawLine(heel[k], heel[(k % #heel) + 1], r, g, b, a * 0.85)
	end
end

--- @summary Render active 3D surface-aligned glowing bootprints and shimmer motes for the scanned trail.
--- @param _dt number Delta time since last tick (unused)
--- @return nil
function FPCli.tick(_dt)
	local scan = FPCli._scan
	if type(scan) ~= "table" then return end

	local nowT = localNow()
	local untilAt = tonumber(scan.untilAt) or 0
	if nowT >= untilAt then
		FPCli._scan = nil
		return
	end

	local pts = scan.points
	if type(pts) ~= "table" or #pts == 0 then return end

	local startedAt = tonumber(scan.startedAt) or nowT
	local elapsed = math.max(0, nowT - startedAt)
	local remaining = math.max(0, untilAt - nowT)
	local fadeIn = clamp(elapsed / 0.25, 0, 1)
	local fadeOut = (remaining < 0.9) and clamp(remaining / 0.9, 0, 1) or 1.0
	local masterAlpha = fadeIn * fadeOut
	local maxAge = tonumber(scan.maxAge) or 16.0

	local leftSprite, rightSprite = ensureSprites()
	local canDrawSprite = type(DrawSprite) == "function" and leftSprite > 0 and rightSprite > 0
	local emitMotes = nowT >= (tonumber(scan.moteNextAt) or 0)
	if emitMotes then
		scan.moteNextAt = nowT + 0.18
	end

	for i = 1, #pts do
		local pt = pts[i]
		if type(pt) == "table" then
			local px = tonumber(pt.x) or 0
			local py = tonumber(pt.y) or 0
			local pz = tonumber(pt.z) or 0
			local fx = tonumber(pt.fx) or 0
			local fz = tonumber(pt.fz) or -1
			local nx = tonumber(pt.nx) or 0
			local ny = tonumber(pt.ny)
			if ny == nil then ny = 1 end
			local nz = tonumber(pt.nz) or 0
			local side = (tonumber(pt.side) or 1) < 0 and -1 or 1

			local rot, unx, uny, unz, pfx, pfz, rx, rz = buildFootprintBasis(fx, fz, nx, ny, nz, side)

			local age = (tonumber(pt.age) or 0) + elapsed * 0.25
			local r, g, b = ageColor(age, maxAge)
			local pulse = 0.82 + 0.18 * math.sin(nowT * 4.8 - age * 0.65)
			local a = clamp(masterAlpha * pulse * (1.0 - 0.28 * clamp(age / maxAge, 0, 1)), 0.10, 1.0)

			if canDrawSprite then
				local sprite = (side < 0) and leftSprite or rightSprite
				-- Pass 1: rich alpha-blended sole print (readable even on bright sunlit surfaces)
				local posBase = Vec(px + unx * 0.022, py + uny * 0.022, pz + unz * 0.022)
				DrawSprite(sprite, Transform(posBase, rot), FOOT_WIDTH, FOOT_HEIGHT, r, g, b, a * 0.88, true, false)
				-- Pass 2: HDR additive thermal glow pass (vibrant Jackal Eyenox bloom in shadows/indoors)
				local posGlow = Vec(px + unx * 0.028, py + uny * 0.028, pz + unz * 0.028)
				DrawSprite(sprite, Transform(posGlow, rot), FOOT_WIDTH * 1.06, FOOT_HEIGHT * 1.06, r * 2.1, g * 2.1, b * 2.1, a * 0.72, true, true)
			else
				drawFootprintOutlineFallback(px, py, pz, pfx, pfz, rx, rz, r, g, b, a)
			end

			-- Subtle rising thermal shimmer motes on fresher prints
			if emitMotes and age <= maxAge * 0.50 and type(SpawnParticle) == "function" then
				ParticleReset()
				ParticleType("plain")
				ParticleTile(4)
				ParticleColor(1.0, 1.0, 1.0, r, g, b)
				ParticleRadius(0.028, 0.006, "easeout")
				ParticleAlpha(0.65 * masterAlpha, 0.0, "easeout")
				ParticleEmissive(3.2, 0.0, "easeout")
				ParticleGravity(0.22)
				ParticleDrag(0.30)
				ParticleCollide(0)
				SpawnParticle(
					Vec(px + unx * 0.04, py + uny * 0.04, pz + unz * 0.04),
					Vec((math.random() - 0.5) * 0.16, 0.26 + math.random() * 0.28, (math.random() - 0.5) * 0.16),
					0.34 + math.random() * 0.18
				)
			end
		end
	end
end

--- @summary Draw the Jackal-style tactical visor HUD overlay while a footprint scan is active.
--- @return nil
function FPCli.drawOverlay()
	local scan = FPCli._scan
	if type(scan) ~= "table" then return end

	local nowT = localNow()
	local untilAt = tonumber(scan.untilAt) or 0
	if nowT >= untilAt then
		FPCli._scan = nil
		return
	end

	local startedAt = tonumber(scan.startedAt) or nowT
	local dur = math.max(0.5, tonumber(scan.duration) or 6.0)
	local elapsed = math.max(0, nowT - startedAt)
	local remaining = math.max(0, untilAt - nowT)
	local fadeIn = clamp(elapsed / 0.22, 0, 1)
	local fadeOut = (remaining < 0.7) and clamp(remaining / 0.7, 0, 1) or 1.0
	local alpha = fadeIn * fadeOut
	local frac = clamp(remaining / dur, 0, 1)

	local w, h = UiWidth(), UiHeight()
	local pulse = 0.85 + 0.15 * math.sin(nowT * 4.5)

	-- 1. Subtle cool tactical corner brackets
	local pad = 34
	local arm = 42
	local thick = 3
	UiPush()
	UiAlign("left top")
	UiColor(0.32, 0.78, 1.0, 0.55 * alpha * pulse)
	-- Top-left
	UiPush()
	UiTranslate(pad, pad)
	UiRect(arm, thick)
	UiRect(thick, arm)
	UiPop()
	-- Top-right
	UiPush()
	UiTranslate(w - pad - arm, pad)
	UiRect(arm, thick)
	UiTranslate(arm - thick, 0)
	UiRect(thick, arm)
	UiPop()
	-- Bottom-left
	UiPush()
	UiTranslate(pad, h - pad - arm)
	UiRect(thick, arm)
	UiTranslate(0, arm - thick)
	UiRect(arm, thick)
	UiPop()
	-- Bottom-right
	UiPush()
	UiTranslate(w - pad - arm, h - pad - thick)
	UiRect(arm, thick)
	UiTranslate(arm - thick, -(arm - thick))
	UiRect(thick, arm)
	UiPop()
	UiPop()

	-- 2. Bottom-center compact scanner readout bar
	local pillW = 280
	local pillH = 44
	UiPush()
	UiAlign("center bottom")
	UiTranslate(UiCenter(), h - 42)
	if HS.ui and HS.ui.primitives and HS.ui.primitives.glassPill then
		HS.ui.primitives.glassPill(pillW, pillH, 12, alpha)
	else
		UiColor(0.05, 0.08, 0.14, 0.75 * alpha)
		UiRoundedRect(pillW, pillH, 12)
	end

	UiPush()
	UiAlign("center top")
	UiTranslate(0, -pillH + 7)
	UiFont(FONT_BOLD, FONT_SIZE_18)
	UiColor(0.55, 0.88, 1.0, 0.95 * alpha)
	UiTextShadow(0, 0, 0, 0.7 * alpha, 1.5, 0.75)
	UiText(HS.t("hs.ui.footprints.scanning"))
	UiPop()

	-- Scan progress bar
	local barW = pillW - 32
	local barH = 5
	UiPush()
	UiAlign("left middle")
	UiTranslate(-barW * 0.5, -10)
	UiColor(1, 1, 1, 0.14 * alpha)
	UiRoundedRect(barW, barH, 3)
	UiColor(0.32, 0.82, 1.0, 0.90 * alpha)
	UiRoundedRect(math.max(4, barW * frac), barH, 3)
	UiPop()
	UiPop()
end

local FootprintTrail = {}

--- @summary Spawn visor activation pulse, dynamic blue light, and high-tech scanner chime.
--- @param ev table|nil The VFX event containing pid and pos fields
--- @param fx table The VFX helper table
--- @return nil
function FootprintTrail.vfx(ev, fx)
	if not ev or type(ev.pos) ~= "table" then return end
	if not fx.vfxInRange(ev.pos) then return end

	local pid = tonumber(ev.pid) or 0
	local pos = ev.pos

	ParticleReset()
	ParticleType("plain")
	ParticleTile(4)
	ParticleColor(0.85, 0.96, 1.0, 0.25, 0.72, 1.0)
	ParticleRadius(0.055, 0.01, "easeout")
	ParticleAlpha(0.90, 0.0, "easeout")
	ParticleEmissive(4.8, 0.0, "easeout")
	ParticleStretch(1.8, 0.2, "easeout")
	ParticleGravity(0.0)
	ParticleDrag(0.35)
	ParticleCollide(0)

	local ringN = 20
	for i = 1, ringN do
		local a = (i / ringN) * math.pi * 2
		local ca, sa = math.cos(a), math.sin(a)
		SpawnParticle(
			VecAdd(pos, Vec(ca * 0.30, 0, sa * 0.30)),
			Vec(ca * 3.8, 0.0, sa * 3.8),
			0.30 + math.random() * 0.10
		)
	end

	if fx.flashLight then
		fx.flashLight(pos, 0.32, 0.78, 1.0, 3.6, 0.42, pid)
	end
	if fx.sound then
		fx.sound("robot/alert.ogg", pos, 0.48, 1.60, 14.0)
	end
	if fx.screenFlash then
		fx.screenFlash(pid, { 0.30, 0.76, 1.0 }, 0.14, 0.32)
	end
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

register((HS.abilities and HS.abilities.ids and HS.abilities.ids.footprintTrail) or "footprint_trail", FootprintTrail)
