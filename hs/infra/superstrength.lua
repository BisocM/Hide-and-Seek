HS = HS or {}
HS.infra = HS.infra or {}
HS.infra.superstrength = HS.infra.superstrength or {}

local SS = HS.infra.superstrength

SS._active = SS._active or {}
SS._prevGrabDown = SS._prevGrabDown or {}
SS._cooldownUntil = SS._cooldownUntil or {}
SS._holstered = SS._holstered or {}

-- Teardown's base grab comfortably lifts light props up to ~35 kg.
-- Above this mass (dumpsters, safes, cars, trucks), we augment the base grab's
-- lifting constraint directly at the player's grab point without replacing it.
local BASE_GRAB_MASS = 35.0
local MIN_GRAB_MASS = 0.1
local MAX_GRAB_MASS = 100000.0
local FALLBACK_REACH = 5.5
local MAX_STRETCH_EXTRA = 7.5
local THROW_COOLDOWN = 0.25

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

--- @param pid number Player ID
--- @return boolean True if the player is valid
local function isValidPlayer(pid)
	return HS.infra and HS.infra.players and HS.infra.players.isValid and HS.infra.players.isValid(pid)
end

--- @param body number Body handle
--- @return boolean True if the body is a liftable dynamic body
local function isValidBody(body)
	body = tonumber(body) or 0
	if body <= 0 then return false end
	if type(IsHandleValid) == "function" and not IsHandleValid(body) then return false end
	if type(GetWorldBody) == "function" and body == GetWorldBody() then return false end
	if type(IsBodyDynamic) == "function" and not IsBodyDynamic(body) then return false end
	if type(IsBodyJointedToStatic) == "function" and IsBodyJointedToStatic(body) then return false end
	if type(GetBodyPlayer) == "function" and (tonumber(GetBodyPlayer(body)) or 0) > 0 then return false end
	return true
end

--- @param body number Body handle to check
--- @param ignorePid number Player ID whose own active hold should be ignored
--- @return boolean True if another player is already boosting/holding this body
local function isBodyHeldByOther(body, ignorePid)
	for pid, rec in pairs(SS._active) do
		if pid ~= ignorePid and type(rec) == "table" and rec.liftBody == body then
			return true
		end
	end
	return false
end

--- @param body number Body handle
--- @return table World-space center of mass vector
local function bodyCenterOfMassWorld(body)
	local tr = GetBodyTransform(body)
	if type(tr) ~= "table" or type(tr.pos) ~= "table" then
		return Vec(0, 0, 0)
	end
	if type(GetBodyCenterOfMass) == "function" and type(TransformToParentPoint) == "function" then
		local com = GetBodyCenterOfMass(body)
		if type(com) == "table" then
			return TransformToParentPoint(tr, com)
		end
	end
	return VecCopy(tr.pos)
end

--- @param state table Game state
--- @param pid number Player ID
--- @return boolean True if the player is eligible for seeker superstrength right now
local function isEligibleSeeker(state, pid)
	if type(state) ~= "table" then return false end
	if state.phase ~= HS.const.PHASE_SEEKING then return false end
	if not (state.settings and state.settings.seekerSuperstrength == true) then return false end
	if not isValidPlayer(pid) then return false end
	local p = state.players and state.players[pid] or nil
	if not p or p.out == true or p.team ~= HS.const.TEAM_SEEKERS then return false end
	if type(GetPlayerVehicle) == "function" and (tonumber(GetPlayerVehicle(pid)) or 0) ~= 0 then
		return false
	end
	return true
end

--- @param body number Raw body handle (may be a vehicle sub-body such as a door or bumper)
--- @param pid number Grabbing player ID
--- @return number liftBody Resolved dynamic body handle (or 0 if invalid)
--- @return number mass Mass of the resolved body
local function resolveLiftBody(body, pid)
	body = tonumber(body) or 0
	if body <= 0 then return 0, 0 end

	if type(GetBodyVehicle) == "function" and type(GetVehicleBody) == "function" then
		local veh = tonumber(GetBodyVehicle(body)) or 0
		if veh > 0 then
			local vBody = tonumber(GetVehicleBody(veh)) or 0
			if vBody > 0 then
				body = vBody
			end
		end
	end

	if not isValidBody(body) then return 0, 0 end
	if HS.infra and HS.infra.mimic and HS.infra.mimic.isBodyInUse and HS.infra.mimic.isBodyInUse(body, 0) then
		return 0, 0
	end
	if isBodyHeldByOther(body, pid) then return 0, 0 end

	local mass = (type(GetBodyMass) == "function" and tonumber(GetBodyMass(body))) or 0
	if mass < MIN_GRAB_MASS or mass > MAX_GRAB_MASS then
		return 0, 0
	end
	return body, mass
end

--- @param pid number Seeker player ID
--- @param cam table Camera transform
--- @return number liftBody Resolved heavy body handle (or 0 if none)
--- @return number mass Mass of the resolved body
--- @return table|nil hitPos World-space point where the aim ray hit the body
--- @return number hitDist Distance from camera to hitPos
local function raycastHeavyFallback(pid, cam)
	if type(QueryRaycast) ~= "function" or type(GetShapeBody) ~= "function" then
		return 0, 0, nil, 0
	end
	local fwd = VecNormalize(TransformToParentVec(cam, Vec(0, 0, -1)))
	QueryRequire("physical")
	if type(QueryRejectPlayer) == "function" then
		QueryRejectPlayer(pid)
	end
	local hit, dist, _n, shape = QueryRaycast(cam.pos, fwd, FALLBACK_REACH, 0.0, false)
	if not hit or shape == nil or shape == 0 then
		return 0, 0, nil, 0
	end
	local liftBody, mass = resolveLiftBody(GetShapeBody(shape), pid)
	if liftBody <= 0 or mass <= BASE_GRAB_MASS then
		return 0, 0, nil, 0
	end
	local hitDist = clamp(tonumber(dist) or 2.0, 0.5, FALLBACK_REACH)
	local hitPos = VecAdd(cam.pos, VecScale(fwd, hitDist))
	return liftBody, mass, hitPos, hitDist
end

--- @param vfxId string Event VFX identifier
--- @param pid number Source player ID
--- @param pos table World position
--- @param dir table|nil Direction vector
--- @return nil
local function emitVfx(vfxId, pid, pos, dir)
	if HS.domain and HS.domain.events and HS.domain.events.clientAbilityVfx
		and HS.infra and HS.infra.events and HS.infra.events.emit
	then
		local ev = HS.domain.events.clientAbilityVfx(vfxId, pid, pos, dir or Vec(0, 1, 0), pos, 0)
		if ev then
			HS.infra.events.emit(0, ev.type, ev.payload)
		end
	end
end

--- @param pid number Seeker player ID
--- @param liftBody number Resolved body handle
--- @param cam table|nil Player camera transform
--- @return table Validated world-space grab point
local function resolveNativeGrabPoint(pid, liftBody, cam)
	local camPos = (type(cam) == "table" and type(cam.pos) == "table") and cam.pos or nil
	if type(GetPlayerGrabPoint) == "function" then
		local pt = GetPlayerGrabPoint(pid)
		if type(pt) == "table" then
			if not camPos or VecLength(VecSub(pt, camPos)) <= 7.0 then
				return pt
			end
		end
	end
	return bodyCenterOfMassWorld(liftBody)
end

--- @param pid number Seeker player ID
--- @return nil
local function holsterTool(pid)
	if not isValidPlayer(pid) or type(SetPlayerTool) ~= "function" then return end
	local rec = SS._holstered[pid]
	if type(rec) ~= "table" then
		local cur = (type(GetPlayerTool) == "function" and tostring(GetPlayerTool(pid) or "")) or ""
		rec = { tool = (cur ~= "none") and cur or "", restoreAt = nil }
		SS._holstered[pid] = rec
	else
		rec.restoreAt = nil
	end
	SetPlayerTool("none", pid)
end

--- @param pid number Seeker player ID
--- @param restoreAt number Server timestamp when the holstered tool may be re-equipped
--- @return nil
local function scheduleToolRestore(pid, restoreAt)
	local rec = SS._holstered[pid]
	if type(rec) ~= "table" then return end
	rec.restoreAt = tonumber(restoreAt) or 0
end

--- @param now number Current server timestamp
--- @return nil
local function updateHolsteredTools(now)
	for pid, rec in pairs(SS._holstered) do
		local active = SS._active[pid]
		local holdingFallback = type(active) == "table" and active.mode == "heavy_fallback"
		if not isValidPlayer(pid) then
			SS._holstered[pid] = nil
		elseif holdingFallback then
			rec.restoreAt = nil
			if type(SetPlayerTool) == "function" then
				local cur = (type(GetPlayerTool) == "function" and tostring(GetPlayerTool(pid) or "")) or ""
				if cur ~= "none" then
					if rec.tool == "" and cur ~= "" then
						rec.tool = cur
					end
					SetPlayerTool("none", pid)
				end
			end
		else
			local restoreAt = tonumber(rec.restoreAt) or 0
			local useDown = type(InputDown) == "function" and InputDown("usetool", pid) == true
			if now >= restoreAt and not useDown then
				if rec.tool ~= "" and rec.tool ~= "none" and type(SetPlayerTool) == "function" then
					SetPlayerTool(rec.tool, pid)
				end
				SS._holstered[pid] = nil
			elseif type(SetPlayerTool) == "function" then
				SetPlayerTool("none", pid)
			end
		end
	end
end

--- @param pid number Seeker player ID
--- @param mode string Either "native" or "heavy_fallback"
--- @param grabBody number Native GetPlayerGrabBody handle (0 in fallback mode)
--- @param liftBody number Resolved body handle to lift/throw
--- @param mass number Body mass
--- @param cam table Player camera transform
--- @param grabPt table World-space point where the body was grabbed
--- @return table Tracking record for SS._active[pid]
local function createGrabRecord(pid, mode, grabBody, liftBody, mass, cam, grabPt)
	local bTr = GetBodyTransform(liftBody)
	local pt = (type(grabPt) == "table") and grabPt or bodyCenterOfMassWorld(liftBody)
	local localGrabPt = (type(bTr) == "table" and type(TransformToLocalPoint) == "function")
		and TransformToLocalPoint(bTr, pt)
		or Vec(0, 0, 0)
	local camLocalTarget = (type(cam) == "table" and type(TransformToLocalPoint) == "function")
		and TransformToLocalPoint(cam, pt)
		or Vec(0, 0, -2.5)
	if VecLength(camLocalTarget) > 7.0 then
		local dist = clamp(VecLength(camLocalTarget), 0.5, 6.5)
		camLocalTarget = Vec(0, 0, -dist)
	end
	local grabDist = (type(cam) == "table" and type(cam.pos) == "table")
		and clamp(VecLength(VecSub(pt, cam.pos)), 0.5, 6.5)
		or 2.5
	local needsLiftBoost = mass > BASE_GRAB_MASS

	if mode == "heavy_fallback" then
		holsterTool(pid)
		if type(SetBodyActive) == "function" then
			SetBodyActive(liftBody, true)
		end
		emitVfx("superstrength_grab", pid, pt, Vec(0, 1, 0))
	elseif needsLiftBoost and type(SetBodyActive) == "function" then
		SetBodyActive(liftBody, true)
	end

	return {
		mode = mode,
		grabBody = grabBody,
		liftBody = liftBody,
		mass = mass,
		grabDist = grabDist,
		localGrabPt = localGrabPt,
		camLocalTarget = camLocalTarget,
		needsLiftBoost = needsLiftBoost,
	}
end

--- @param pid number Seeker player ID
--- @param body number Body handle to throw
--- @param fallbackMass number Cached mass if GetBodyMass is unavailable
--- @return nil
local function launchBody(pid, body, fallbackMass)
	if not isValidBody(body) then return end
	local cam = GetPlayerCameraTransform(pid)
	if type(cam) ~= "table" or type(cam.pos) ~= "table" then return end

	local fwd = VecNormalize(TransformToParentVec(cam, Vec(0, 0, -1)))
	local right = VecNormalize(TransformToParentVec(cam, Vec(1, 0, 0)))
	local throwDir = VecNormalize(VecAdd(fwd, Vec(0, 0.16, 0)))
	local mass = (type(GetBodyMass) == "function" and tonumber(GetBodyMass(body))) or fallbackMass or 50
	local speed = clamp(28.0 - math.sqrt(math.max(0, mass)) * 0.085, 16.0, 28.0)
	local com = bodyCenterOfMassWorld(body)

	if type(ReleasePlayerGrab) == "function" then
		ReleasePlayerGrab(pid)
	end
	if type(SetBodyActive) == "function" then
		SetBodyActive(body, true)
	end
	if type(SetBodyVelocity) == "function" then
		SetBodyVelocity(body, VecScale(throwDir, speed))
	elseif type(ApplyBodyImpulse) == "function" then
		ApplyBodyImpulse(body, com, VecScale(throwDir, mass * speed))
	end
	if type(SetBodyAngularVelocity) == "function" then
		SetBodyAngularVelocity(body, VecScale(right, -2.0))
	end
	emitVfx("superstrength_throw", pid, com, throwDir)
end

--- @summary Return a map of player IDs currently holding a heavy body via superstrength fallback.
--- @return table<number, boolean> Map of playerId -> true
function SS.activeFallbackMap()
	local out = {}
	for pid, rec in pairs(SS._active) do
		if type(rec) == "table" and rec.mode == "heavy_fallback" and isValidBody(rec.liftBody) then
			out[pid] = true
		end
	end
	return out
end

--- @summary Check whether the given player is currently aiming at a liftable heavy dynamic body within reach.
--- @param pid number Player ID
--- @return boolean True if a heavy dynamic body or vehicle is under the crosshair within reach
function SS.canPickHeavyTarget(pid)
	pid = tonumber(pid) or 0
	if pid <= 0 or type(GetPlayerCameraTransform) ~= "function" then return false end
	if type(GetPlayerVehicle) == "function" and (tonumber(GetPlayerVehicle(pid)) or 0) ~= 0 then
		return false
	end
	local cam = GetPlayerCameraTransform(pid)
	if type(cam) ~= "table" or type(cam.pos) ~= "table" then return false end
	local liftBody = raycastHeavyFallback(pid, cam)
	return liftBody > 0
end

--- @summary Clear all active seeker superstrength grab records, cooldowns, and restore holstered tools.
--- @return nil
function SS.reset()
	if type(SetPlayerTool) == "function" then
		for pid, rec in pairs(SS._holstered) do
			if isValidPlayer(pid) and type(rec) == "table" and rec.tool ~= "" and rec.tool ~= "none" then
				SetPlayerTool(rec.tool, pid)
			end
		end
	end
	SS._active = {}
	SS._prevGrabDown = {}
	SS._cooldownUntil = {}
	SS._holstered = {}
end

--- @summary Track native base-game grabs, enable heavy-body lifting, and apply LMB superstrength throws.
--- @param state table Current game state
--- @param frameNow number Current server timestamp
--- @return nil
function SS.tick(state, frameNow)
	if type(state) ~= "table" then return end
	local now = tonumber(frameNow) or 0

	if state.phase ~= HS.const.PHASE_SEEKING or not (state.settings and state.settings.seekerSuperstrength == true) then
		if next(SS._active) ~= nil or next(SS._prevGrabDown) ~= nil or next(SS._holstered) ~= nil then
			SS.reset()
		end
		return
	end

	local ids = HS.domain and HS.domain.model and HS.domain.model.sortedPlayerIds and HS.domain.model.sortedPlayerIds(state) or {}
	local activeSet = {}

	for i = 1, #ids do
		local pid = ids[i]
		if isEligibleSeeker(state, pid) then
			activeSet[pid] = true

			local grabDown = type(InputDown) == "function" and InputDown("grab", pid) == true
			local grabPressed = (type(InputPressed) == "function" and InputPressed("grab", pid) == true)
				or (grabDown and SS._prevGrabDown[pid] ~= true)
			SS._prevGrabDown[pid] = grabDown

			local throwPressed = type(InputPressed) == "function" and InputPressed("usetool", pid) == true
			local curGrab = (type(GetPlayerGrabBody) == "function" and tonumber(GetPlayerGrabBody(pid))) or 0
			local rec = SS._active[pid]

			-- 1. Throw ONLY on LMB while grabbing (handles both native grab and heavy fallback,
			--    including the frame where Teardown's native throw already cleared GetPlayerGrabBody).
			if throwPressed and (grabDown or curGrab > 0) and (rec ~= nil or curGrab > 0) then
				local throwBody = 0
				local throwMass = 50
				if rec and isValidBody(rec.liftBody) then
					throwBody = rec.liftBody
					throwMass = rec.mass or 50
				elseif curGrab > 0 then
					throwBody, throwMass = resolveLiftBody(curGrab, pid)
				end
				if throwBody > 0 then
					launchBody(pid, throwBody, throwMass)
					SS._cooldownUntil[pid] = now + THROW_COOLDOWN
				end
				SS._active[pid] = nil
				scheduleToolRestore(pid, now + 0.22)

			-- 2. Native base-game grab is active: keep it intact and attach heavy-lift boost if needed.
			elseif curGrab > 0 then
				if rec and rec.mode == "native" and rec.grabBody == curGrab and isValidBody(rec.liftBody) then
					-- Already tracking this native grab.
					rec.mass = (type(GetBodyMass) == "function" and tonumber(GetBodyMass(rec.liftBody))) or rec.mass
				elseif rec and rec.mode == "heavy_fallback" and isValidBody(rec.liftBody) then
					-- Native grab attached on a subsequent frame: upgrade seamlessly while keeping anchor.
					local resolved = resolveLiftBody(curGrab, pid)
					if resolved == rec.liftBody then
						rec.mode = "native"
						rec.grabBody = curGrab
					else
						local liftBody, mass = resolveLiftBody(curGrab, pid)
						if liftBody > 0 then
							local cam = GetPlayerCameraTransform(pid)
							local pt = resolveNativeGrabPoint(pid, liftBody, cam)
							SS._active[pid] = createGrabRecord(pid, "native", curGrab, liftBody, mass, cam, pt)
						else
							SS._active[pid] = nil
						end
					end
					scheduleToolRestore(pid, now)
				else
					local liftBody, mass = resolveLiftBody(curGrab, pid)
					if liftBody > 0 then
						local cam = GetPlayerCameraTransform(pid)
						local pt = resolveNativeGrabPoint(pid, liftBody, cam)
						SS._active[pid] = createGrabRecord(pid, "native", curGrab, liftBody, mass, cam, pt)
					else
						SS._active[pid] = nil
					end
				end

			-- 3. Native grab is NOT active: either drop a released native grab, maintain a heavy fallback,
			--    or start heavy fallback if the player pressed RMB on a heavy car/prop vanilla grab refused.
			else
				if rec and rec.mode == "native" then
					-- Native grab ended cleanly on RMB release; never apply any impulse.
					SS._active[pid] = nil
				elseif rec and rec.mode == "heavy_fallback" then
					if not grabDown or not isValidBody(rec.liftBody) then
						SS._active[pid] = nil
						scheduleToolRestore(pid, now + 0.05)
					else
						local cam = GetPlayerCameraTransform(pid)
						if type(cam) == "table" and type(cam.pos) == "table" then
							local bTr = GetBodyTransform(rec.liftBody)
							local worldPt = (type(bTr) == "table" and type(TransformToParentPoint) == "function")
								and TransformToParentPoint(bTr, rec.localGrabPt)
								or bodyCenterOfMassWorld(rec.liftBody)
							if VecLength(VecSub(worldPt, cam.pos)) > (rec.grabDist + MAX_STRETCH_EXTRA) then
								SS._active[pid] = nil
								scheduleToolRestore(pid, now + 0.05)
							end
						end
					end
				elseif grabPressed and now >= (tonumber(SS._cooldownUntil[pid]) or 0) then
					local cam = GetPlayerCameraTransform(pid)
					if type(cam) == "table" and type(cam.pos) == "table" then
						local liftBody, mass, hitPos = raycastHeavyFallback(pid, cam)
						if liftBody > 0 and type(hitPos) == "table" then
							SS._active[pid] = createGrabRecord(pid, "heavy_fallback", 0, liftBody, mass, cam, hitPos)
						end
					end
				end
			end
		end
	end

	for pid in pairs(SS._active) do
		if not activeSet[pid] then
			SS._active[pid] = nil
			scheduleToolRestore(pid, now)
		end
	end
	for pid in pairs(SS._prevGrabDown) do
		if not activeSet[pid] then
			SS._prevGrabDown[pid] = nil
		end
	end

	updateHolsteredTools(now)
end

--- @summary Boost grab lifting strength on heavy objects and vehicles during each 60 Hz physics substep.
--- @param state table Current game state
--- @param _dt number Physics substep delta time (unused)
--- @return nil
function SS.update(state, _dt)
	if type(state) ~= "table" or next(SS._active) == nil then return end
	if state.phase ~= HS.const.PHASE_SEEKING or not (state.settings and state.settings.seekerSuperstrength == true) then
		SS.reset()
		return
	end
	if type(ConstrainPosition) ~= "function" then return end

	for pid, rec in pairs(SS._active) do
		if type(rec) == "table" and rec.needsLiftBoost == true and isEligibleSeeker(state, pid) and isValidBody(rec.liftBody) then
			local stillHeld = false
			if rec.mode == "native" then
				local curGrab = (type(GetPlayerGrabBody) == "function" and tonumber(GetPlayerGrabBody(pid))) or 0
				stillHeld = (curGrab == rec.grabBody and curGrab > 0)
			else
				stillHeld = (type(InputDown) == "function" and InputDown("grab", pid) == true)
			end

			if stillHeld then
				local cam = GetPlayerCameraTransform(pid)
				local bTr = GetBodyTransform(rec.liftBody)
				if type(cam) == "table" and type(cam.pos) == "table" and type(bTr) == "table" then
					local body = rec.liftBody
					local mass = (type(GetBodyMass) == "function" and tonumber(GetBodyMass(body))) or rec.mass or 100
					if type(SetBodyActive) == "function" then
						SetBodyActive(body, true)
					end

					-- Match the base game's exact grab anchor so error at grab start is 0.0m (never flings on tap!).
					local worldGrabPt = (type(TransformToParentPoint) == "function")
						and TransformToParentPoint(bTr, rec.localGrabPt)
						or bodyCenterOfMassWorld(body)
					local targetPt = (type(TransformToParentPoint) == "function")
						and TransformToParentPoint(cam, rec.camLocalTarget)
						or VecAdd(cam.pos, VecScale(VecNormalize(TransformToParentVec(cam, Vec(0, 0, -1))), rec.grabDist))

					local maxImp = math.max(80.0, mass * 2.0)
					ConstrainPosition(body, 0, worldGrabPt, targetPt, 9.0, maxImp)

					-- Gently damp runaway spin on lifted heavy bodies/cars without locking natural tilt.
					if type(ConstrainAngularVelocity) == "function" and type(GetBodyAngularVelocity) == "function" then
						local av = GetBodyAngularVelocity(body)
						if type(av) == "table" then
							local aspd = VecLength(av)
							if aspd > 0.35 then
								local axis = VecScale(av, 1.0 / aspd)
								local angImp = math.max(20.0, mass * 0.35)
								ConstrainAngularVelocity(body, 0, axis, 0, -angImp, angImp)
							end
						end
					end
				end
			end
		end
	end
end
