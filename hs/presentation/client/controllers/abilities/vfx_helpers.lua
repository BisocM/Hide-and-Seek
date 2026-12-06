HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.abilities = HS.cli.abilities or {}

local C = HS.cli.abilities
C.fx = C.fx or {}

local FX = C.fx

FX._sounds = FX._sounds or {}
FX._lights = FX._lights or {}
FX._flashes = FX._flashes or {}

--- @param v number The value to clamp
--- @param a number Minimum bound
--- @param b number Maximum bound
--- @return number Clamped value
local function clamp(v, a, b)
	local n = tonumber(v) or 0
	if n < a then return a end
	if n > b then return b end
	return n
end

--- @return number Current game timestamp in seconds
local function fxNow()
	if HS.util and HS.util.time and HS.util.time.now then
		return HS.util.time.now()
	end
	return (HS.engine and HS.engine.now and HS.engine.now()) or 0
end

--- @summary Reset transient VFX lights and screen flash queues.
--- @return nil
function FX.reset()
	FX._lights = {}
	FX._flashes = {}
end

--- @summary Compute both a saturated team core color and a bright highlight tint for particle gradients.
--- @param c table|nil RGBA team color table
--- @return number r Core red
--- @return number g Core green
--- @return number b Core blue
--- @return number hr Highlight red
--- @return number hg Highlight green
--- @return number hb Highlight blue
function FX.vividColor(c)
	if type(c) ~= "table" then
		return 0.55, 0.80, 1.0, 0.90, 0.96, 1.0
	end
	local r = clamp(tonumber(c[1]) or 0.7, 0.05, 1.0)
	local g = clamp(tonumber(c[2]) or 0.7, 0.05, 1.0)
	local b = clamp(tonumber(c[3]) or 0.9, 0.05, 1.0)
	-- Bright hot core blended toward white for emissive start-of-life contrast.
	local hr = clamp(r * 0.30 + 0.70, 0, 1)
	local hg = clamp(g * 0.30 + 0.70, 0, 1)
	local hb = clamp(b * 0.30 + 0.70, 0, 1)
	return r, g, b, hr, hg, hb
end

--- @summary Play a 3D positional sound with lazy handle caching and optional audible range.
--- @param path string Sound path (built-in relative path or "MOD/..." path)
--- @param pos table|nil World position vector
--- @param volume number|nil Playback volume (default 0.7)
--- @param pitch number|nil Playback pitch multiplier (default 1.0)
--- @param nominalDistance number|nil Audible reference distance in meters (default 14.0)
--- @return boolean True if a valid sound handle was played
function FX.sound(path, pos, volume, pitch, nominalDistance)
	path = tostring(path or "")
	if path == "" or type(pos) ~= "table" then return false end
	if type(LoadSound) ~= "function" or type(PlaySound) ~= "function" then return false end
	if FX.vfxInRange and not FX.vfxInRange(pos) then return false end

	local nom = tonumber(nominalDistance) or 14.0
	local cacheKey = (nom == 14.0) and path or (path .. "@" .. tostring(nom))
	local handle = FX._sounds[cacheKey]
	if handle == nil then
		handle = LoadSound(path, nom)
		FX._sounds[cacheKey] = handle or 0
	end
	if type(handle) == "number" and handle > 0 then
		PlaySound(handle, pos, tonumber(volume) or 0.7, false, tonumber(pitch) or 1.0)
		return true
	end
	return false
end

--- @summary Trigger a subtle camera shake only if the source player is the local player.
--- @param sourcePid number|nil Player ID who triggered the effect
--- @param strength number Shake intensity (recommended 0.06 - 0.22)
--- @return nil
function FX.microShake(sourcePid, strength)
	local pid = tonumber(sourcePid) or 0
	if pid <= 0 or type(ShakeCamera) ~= "function" then return end
	local localId = (HS.engine and HS.engine.localPlayerId and HS.engine.localPlayerId()) or 0
	if localId <= 0 or pid ~= localId then return end
	ShakeCamera(clamp(tonumber(strength) or 0.1, 0.01, 0.35))
end

--- @summary Emit an immediate single-frame point light if within render range.
--- @param pos table World position vector
--- @param r number Red channel
--- @param g number Green channel
--- @param b number Blue channel
--- @param intensity number Light intensity
--- @return nil
function FX.light(pos, r, g, b, intensity)
	if type(PointLight) ~= "function" or type(pos) ~= "table" then return end
	if FX.vfxInRange and not FX.vfxInRange(pos) then return end
	local power = tonumber(intensity) or 0
	if power <= 0.01 then return end
	PointLight(pos, clamp(r, 0, 1), clamp(g, 0, 1), clamp(b, 0, 1), power)
end

--- @summary Queue a smoothly decaying dynamic point light, optionally following a player.
--- @param pos table Initial world position vector
--- @param r number Red channel
--- @param g number Green channel
--- @param b number Blue channel
--- @param intensity number Starting light intensity
--- @param duration number Decay duration in seconds
--- @param followPid number|nil Optional player ID to track each frame
--- @return nil
function FX.flashLight(pos, r, g, b, intensity, duration, followPid)
	if type(PointLight) ~= "function" or type(pos) ~= "table" then return end
	local dur = clamp(tonumber(duration) or 0.3, 0.05, 2.0)
	local nowT = fxNow()
	FX._lights = FX._lights or {}
	if #FX._lights >= 16 then
		table.remove(FX._lights, 1)
	end
	FX._lights[#FX._lights + 1] = {
		pos = Vec(tonumber(pos[1]) or 0, tonumber(pos[2]) or 0, tonumber(pos[3]) or 0),
		r = clamp(r, 0, 1),
		g = clamp(g, 0, 1),
		b = clamp(b, 0, 1),
		intensity = math.max(0.1, tonumber(intensity) or 2.0),
		startedAt = nowT,
		duration = dur,
		followPid = tonumber(followPid) or 0,
	}
end

--- @summary Trigger a brief subtle screen-edge flash pulse for the local player.
--- @param sourcePid number|nil Player ID who triggered the effect (must match local player)
--- @param color table|nil RGB color table
--- @param alpha number|nil Peak opacity (clamped to <= 0.35 so vision stays clear)
--- @param duration number|nil Duration in seconds
--- @return nil
function FX.screenFlash(sourcePid, color, alpha, duration)
	local pid = tonumber(sourcePid) or 0
	local localId = (HS.engine and HS.engine.localPlayerId and HS.engine.localPlayerId()) or 0
	if localId <= 0 or (pid > 0 and pid ~= localId) then return end
	local c = type(color) == "table" and color or { 0.6, 0.85, 1.0 }
	local nowT = fxNow()
	FX._flashes = FX._flashes or {}
	if #FX._flashes >= 4 then
		table.remove(FX._flashes, 1)
	end
	FX._flashes[#FX._flashes + 1] = {
		r = clamp(c[1] or 0.6, 0, 1),
		g = clamp(c[2] or 0.85, 0, 1),
		b = clamp(c[3] or 1.0, 0, 1),
		alpha = clamp(tonumber(alpha) or 0.16, 0.02, 0.35),
		startedAt = nowT,
		duration = clamp(tonumber(duration) or 0.30, 0.08, 1.2),
	}
end

--- @summary Update and render all active decaying point lights for this tick.
--- @return nil
function FX.tickLights()
	local list = FX._lights
	if type(list) ~= "table" or #list == 0 then return end
	if type(PointLight) ~= "function" then
		FX._lights = {}
		return
	end
	local t = fxNow()
	for i = #list, 1, -1 do
		local it = list[i]
		local elapsed = t - (tonumber(it.startedAt) or t)
		local dur = tonumber(it.duration) or 0.3
		if elapsed >= dur then
			table.remove(list, i)
		else
			if elapsed < 0 then elapsed = 0 end
			local pos = it.pos
			local pid = tonumber(it.followPid) or 0
			if pid > 0 and type(IsPlayerValid) == "function" and IsPlayerValid(pid) then
				local tr = GetPlayerTransform(pid)
				if type(tr) == "table" and type(tr.pos) == "table" then
					pos = VecAdd(tr.pos, Vec(0, 1.0, 0))
					it.pos = pos
				end
			end
			local q = 1.0 - (elapsed / dur)
			-- Quadratic ease-out feels natural for light flashes in raytraced GI.
			local power = (tonumber(it.intensity) or 2.0) * (q * q)
			if power > 0.02 and (not FX.vfxInRange or FX.vfxInRange(pos)) then
				PointLight(pos, it.r, it.g, it.b, power)
			end
		end
	end
end

--- @param r number Red channel
--- @param g number Green channel
--- @param b number Blue channel
--- @param alpha number Edge alpha
--- @param thickness number Border thickness in pixels
--- @return nil
local function drawEdgeFrame(r, g, b, alpha, thickness)
	if alpha <= 0.002 or thickness <= 0 then return end
	local w, h = UiWidth(), UiHeight()
	UiPush()
	UiAlign("left top")
	-- Layered soft edge strips approximate a crisp vignette without image dependencies.
	local bands = 3
	for i = 1, bands do
		local frac = (bands - i + 1) / bands
		local bandA = alpha * frac * frac
		local t = math.floor(thickness * (i / bands))
		UiColor(r, g, b, bandA)
		-- Top & bottom
		UiRect(w, t)
		UiPush()
		UiTranslate(0, h - t)
		UiRect(w, t)
		UiPop()
		-- Left & right
		UiRect(t, h)
		UiPush()
		UiTranslate(w - t, 0)
		UiRect(t, h)
		UiPop()
	end
	UiPop()
end

--- @summary Draw active first-person VFX overlays (cloak stealth frame and transient edge flashes).
--- @param vm table|nil The match view model
--- @param serverNow number|nil Current synchronized server timestamp for armedUntil checks
--- @return nil
function FX.drawScreenOverlays(vm, serverNow)
	local localT = fxNow()
	local srvT = tonumber(serverNow) or localT

	-- 1. Transient activation/impact edge flashes (local monotonic clock)
	local flashes = FX._flashes
	if type(flashes) == "table" and #flashes > 0 then
		for i = #flashes, 1, -1 do
			local f = flashes[i]
			local elapsed = localT - (tonumber(f.startedAt) or localT)
			local dur = tonumber(f.duration) or 0.3
			if elapsed >= dur then
				table.remove(flashes, i)
			else
				if elapsed < 0 then elapsed = 0 end
				local q = 1.0 - (elapsed / dur)
				local a = (tonumber(f.alpha) or 0.14) * (q * q)
				drawEdgeFrame(f.r, f.g, f.b, a, 28)
			end
		end
	end

	-- 2. Active invisibility stealth feedback for the local player (server-synced clock)
	if type(vm) ~= "table" or not vm.me or vm.me.out == true or vm.me.spectating == true then
		return
	end
	local invisId = (HS.abilities and HS.abilities.ids and HS.abilities.ids.invisibility) or "invisibility"
	local ab = vm.abilities and vm.abilities[invisId] or nil
	local armedUntil = tonumber(ab and ab.armedUntil) or 0
	local remaining = armedUntil - srvT
	if remaining <= 0 then
		return
	end

	local def = HS.abilities and HS.abilities.def and HS.abilities.def(invisId) or nil
	local maxDur = math.max(0.5, tonumber(def and def.cfg and def.cfg.durationSeconds) or 5.0)
	local frac = clamp(remaining / maxDur, 0, 1)
	local pulse = 0.85 + 0.15 * math.sin(localT * 5.0)
	local fadeEnd = (remaining < 0.8) and clamp(remaining / 0.8, 0.25, 1.0) or 1.0
	local tc = FX.casterTeamColor and FX.casterTeamColor(vm.me.id, vm.me.team) or { 0.3, 0.7, 1.0 }
	local r, g, b = FX.lightenColor(tc)

	drawEdgeFrame(r, g, b, 0.14 * pulse * fadeEnd, 34)

	-- Compact bottom-center cloak duration bar
	local barW = 220
	local barH = 6
	UiPush()
	UiAlign("center middle")
	UiTranslate(UiCenter(), UiHeight() - 56)
	UiColor(0, 0, 0, 0.45 * fadeEnd)
	UiRoundedRect(barW + 8, barH + 8, 6)
	UiPush()
	UiAlign("left middle")
	UiTranslate(-barW * 0.5, 0)
	UiColor(r, g, b, 0.85 * fadeEnd)
	UiRoundedRect(math.max(4, barW * frac), barH, 3)
	UiPop()
	UiPop()
end
