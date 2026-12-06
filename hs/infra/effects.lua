HS = HS or {}
HS.infra = HS.infra or {}
HS.infra.effects = HS.infra.effects or {}

local F = HS.infra.effects

F._cache = F._cache or {
	spectator = {},
	phase = "",
	superjump = {},
	invisActive = {},
}

--- @param msg string The warning message
--- @param data table|nil Optional structured data
--- @return nil
local function logWarn(msg, data)
	if HS.log and HS.log.warn then
		HS.log.warn(msg, data)
	end
end

--- @param pid number The player ID to check
--- @return boolean True if the player is valid
local function isValid(pid)
	return HS.infra and HS.infra.players and HS.infra.players.isValid and HS.infra.players.isValid(pid)
end

--- @param list table|nil Array of spawn transforms
--- @param playerId number The player ID used for deterministic selection
--- @param round number The round number used for deterministic selection
--- @return table|nil The selected spawn transform or nil
local function pickDeterministicSpawn(list, playerId, round)
	if type(list) ~= "table" or #list == 0 then return nil end
	local pid = math.abs(math.floor(tonumber(playerId) or 0))
	local rnd = math.abs(math.floor(tonumber(round) or 0))
	local idx = ((pid * 31 + rnd * 17) % #list) + 1
	return list[idx]
end

--- @param tr table|nil The transform to respawn at, or nil to use default spawn
--- @param playerId number The player to respawn
--- @param hp number The health value to set after respawn
--- @return nil
local function respawnAt(tr, playerId, hp)
	if not isValid(playerId) then return end
	if type(tr) == "table" and type(RespawnPlayerAtTransform) == "function" then
		RespawnPlayerAtTransform(tr, playerId)
	elseif type(RespawnPlayer) == "function" then
		RespawnPlayer(playerId)
	end
	if type(SetPlayerHealth) == "function" then
		SetPlayerHealth(tonumber(hp) or 1.0, playerId)
	end
	if type(ReleasePlayerGrab) == "function" then
		ReleasePlayerGrab(playerId)
	end
end

--- @param state table The current game state
--- @param playerId number The player ID for deterministic selection
--- @param teamId number The team ID determining spawn pool preference
--- @return table|nil The selected spawn transform, or nil if no spawns exist
local function resolveSpawnTransform(state, playerId, teamId)
	local spawns = state and state.spawns
	if type(spawns) ~= "table" then return nil end
	local round = state and state.round or 0
	local order
	if teamId == HS.const.TEAM_SEEKERS then
		order = { spawns.seekers, spawns.hiders, spawns.spectators }
	elseif teamId == HS.const.TEAM_HIDERS then
		order = { spawns.hiders, spawns.seekers, spawns.spectators }
	else
		order = { spawns.spectators, spawns.hiders, spawns.seekers }
	end
	for i = 1, #order do
		local tr = pickDeterministicSpawn(order[i], playerId, round)
		if tr ~= nil then
			return tr
		end
	end
	return nil
end

--- @param playerId number The spectator or setup player to disable and lock
--- @return nil
local function lockSpectator(playerId)
	if not isValid(playerId) then return end
	if type(DisablePlayer) == "function" then
		DisablePlayer(playerId)
	end
	if type(DisablePlayerDamage) == "function" then
		DisablePlayerDamage(playerId)
	end
	DisablePlayerInput(playerId)
	SetPlayerWalkingSpeed(0.0, playerId)
	SetPlayerCrouchSpeedScale(0.01, playerId)
	SetPlayerVelocity(Vec(0, 0, 0), playerId)
	ReleasePlayerGrab(playerId)
	if type(SetPlayerParam) == "function" then
		SetPlayerParam("disableinteract", true, playerId)
	end
end

--- @param state table The current game state
--- @param playerId number The player to move to spectator
--- @return nil
local function moveToSpectator(state, playerId)
	if not isValid(playerId) then return end
	if HS.infra and HS.infra.mimic and HS.infra.mimic.stop then
		HS.infra.mimic.stop(state, playerId, "to_spectator")
	end
	-- If the player died, respawn once at a valid surface spawn to clear the
	-- death screen and ragdoll before DisablePlayer hides and freezes them.
	if type(GetPlayerHealth) == "function" and (tonumber(GetPlayerHealth(playerId)) or 0) <= 0 then
		respawnAt(resolveSpawnTransform(state, playerId, 0), playerId, 1.0)
	end
	lockSpectator(playerId)
end

--- @param state table The current game state
--- @param playerId number The player to spawn
--- @param teamId number The team ID determining spawn location
--- @return nil
local function spawnByTeam(state, playerId, teamId)
	if not isValid(playerId) then return end
	if HS.infra and HS.infra.mimic and HS.infra.mimic.stop then
		HS.infra.mimic.stop(state, playerId, "team_change")
	end
	local tr = resolveSpawnTransform(state, playerId, teamId)
	respawnAt(tr, playerId, 1.0)
end

--- @param teamId number The team ID to get color for
--- @param playerId number The player to apply color to
--- @return nil
local function applyTeamColor(teamId, playerId)
	if teamId == 0 then
		SetPlayerColor(0.55, 0.55, 0.55, playerId)
		return
	end
	if HS.engine and HS.engine.teamColor then
		local c = HS.engine.teamColor(teamId)
		if type(c) == "table" then
			SetPlayerColor(c[1], c[2], c[3], playerId)
		end
	end
end

--- @param playerId number The player to configure movement for
--- @param phase string The current game phase
--- @param teamId number The player's team ID
--- @return nil
local function setActiveMovement(playerId, phase, teamId)
	if phase == HS.const.PHASE_INTERMISSION then
		DisablePlayerInput(playerId)
		SetPlayerWalkingSpeed(0.0, playerId)
		SetPlayerCrouchSpeedScale(0.01, playerId)
		SetPlayerVelocity(Vec(0, 0, 0), playerId)
		ReleasePlayerGrab(playerId)
		return
	end

	if phase == HS.const.PHASE_HIDING and teamId == HS.const.TEAM_SEEKERS then
		DisablePlayerInput(playerId)
		SetPlayerWalkingSpeed(0.0, playerId)
		SetPlayerCrouchSpeedScale(0.01, playerId)
		SetPlayerVelocity(Vec(0, 0, 0), playerId)
		ReleasePlayerGrab(playerId)
		return
	end

	-- Input re-enables automatically when DisablePlayerInput is not called this frame.
	if type(SetPlayerParam) == "function" then
		SetPlayerParam("disableinteract", false, playerId)
	end
	SetPlayerWalkingSpeed(7.0, playerId)
	SetPlayerCrouchSpeedScale(1.0, playerId)
end

--- @param state table The current game state
--- @param playerId number The player performing the dash
--- @return nil
local function runDash(state, playerId)
	if not isValid(playerId) then return end
	local def = HS.abilities and HS.abilities.def and HS.abilities.def((HS.abilities.ids and HS.abilities.ids.dash) or "dash") or nil
	local cfg = def and def.cfg or {}
	local duration = tonumber(cfg.durationSeconds) or 0.25
	local dist = tonumber(cfg.distance) or 5.5
	if duration <= 0.01 then duration = 0.25 end

	local cam = GetPlayerCameraTransform(playerId)
	local aimTr = (type(cam) == "table" and cam) or GetPlayerTransform(playerId)
	local dir = TransformToParentVec(aimTr, Vec(0, 0, -1))
	dir = Vec(dir[1] or 0, 0, dir[3] or 0)
	if VecLength(dir) < 0.001 then
		dir = Vec(0, 0, -1)
	else
		dir = VecNormalize(dir)
	end

	local vel = GetPlayerVelocity(playerId) or Vec(0, 0, 0)
	local speed = dist / duration
	SetPlayerVelocity(Vec(dir[1] * speed, tonumber(vel[2]) or 0, dir[3] * speed), playerId)
	ReleasePlayerGrab(playerId)

	if HS.domain and HS.domain.events then
		local pos = VecAdd(GetPlayerTransform(playerId).pos, Vec(0, 0.9, 0))
		local endPos = VecAdd(pos, VecScale(dir, dist))
		local ev = HS.domain.events.clientAbilityVfx(def and def.id or "dash", playerId, pos, dir, endPos, 0)
		if ev and HS.infra and HS.infra.events and HS.infra.events.emit then
			HS.infra.events.emit(0, ev.type, ev.payload)
		end
	end
end

--- @param state table The current game state
--- @param playerId number The player performing the superjump
--- @return nil
local function runSuperjump(state, playerId)
	if not isValid(playerId) then return end
	local def = HS.abilities and HS.abilities.def and HS.abilities.def((HS.abilities.ids and HS.abilities.ids.superjump) or "superjump") or nil
	local cfg = def and def.cfg or {}
	local boost = tonumber(cfg.jumpBoost) or 14.0
	local vel = GetPlayerVelocity(playerId) or Vec(0, 0, 0)
	SetPlayerVelocity(Vec(tonumber(vel[1]) or 0, math.max(tonumber(vel[2]) or 0, boost), tonumber(vel[3]) or 0), playerId)
	F._cache.superjump = F._cache.superjump or {}
	F._cache.superjump[playerId] = {
		untilAt = ((HS.infra and HS.infra.clock and HS.infra.clock.now and HS.infra.clock.now()) or 0) + 0.22,
		boost = boost,
	}

	if HS.domain and HS.domain.events then
		local contact, point = false, nil
		if type(GetPlayerGroundContact) == "function" then
			local c, _shape, p = GetPlayerGroundContact(playerId)
			contact = c
			point = p
		end
		local pos = (contact and point) or VecAdd(GetPlayerTransform(playerId).pos, Vec(0, -0.9, 0))
		local ev = HS.domain.events.clientAbilityVfx(def and def.id or "superjump", playerId, pos, Vec(0, 1, 0), pos, 0)
		if ev and HS.infra and HS.infra.events and HS.infra.events.emit then
			HS.infra.events.emit(0, ev.type, ev.payload)
		end
	end
end

--- @param state table The current game state
--- @param playerId number The player activating mimic
--- @param payload table The ability payload with mimicBodyId
--- @return nil
local function runMimic(state, playerId, payload)
	if not (HS.infra and HS.infra.mimic and HS.infra.mimic.start) then
		return
	end
	local bodyId = math.floor(tonumber(payload and payload.mimicBodyId) or 0)
	local ok, reason = HS.infra.mimic.start(state, playerId, bodyId)
	if ok then
		return
	end

	-- Clear armed window and cooldown so failed mimic start does not lock weapons.
	local mimicId = (HS.abilities and HS.abilities.ids and HS.abilities.ids.mimicProp) or "mimic_prop"
	local ps = state and state.players and state.players[playerId]
	if ps and type(ps.abilities) == "table" and type(ps.abilities[mimicId]) == "table" then
		ps.abilities[mimicId].armedUntil = 0
		ps.abilities[mimicId].readyAt = 0
	end

	local key = "hs.toast.mimicUnavailable"
	if HS.infra.mimic.validationToastKey then
		key = HS.infra.mimic.validationToastKey(reason)
	end
	if HS.domain and HS.domain.events and HS.domain.events.clientToast and HS.infra and HS.infra.events and HS.infra.events.emit then
		local ev = HS.domain.events.clientToast({ key = key }, 1.6, nil, playerId)
		if ev then
			HS.infra.events.emit(tonumber(ev.target) or 0, ev.type, ev.payload)
		end
	end
	logWarn("Mimic start failed after domain approval", {
		playerId = tonumber(playerId) or 0,
		bodyId = bodyId,
		reason = tostring(reason or ""),
	})
end

--- @summary Reset effects cache and mimic state.
--- @return nil
function F.reset()
	F._cache = {
		spectator = {},
		phase = "",
		superjump = {},
		invisActive = {},
	}
	if HS.infra and HS.infra.mimic and HS.infra.mimic.reset then
		HS.infra.mimic.reset()
	end
	if HS.infra and HS.infra.smoke and HS.infra.smoke.reset then
		HS.infra.smoke.reset()
	end
	if HS.infra and HS.infra.footprints and HS.infra.footprints.reset then
		HS.infra.footprints.reset()
	end
	if HS.infra and HS.infra.superstrength and HS.infra.superstrength.reset then
		HS.infra.superstrength.reset()
	end
end

--- @summary Restore all player movement/interaction overrides when unloading the gamemode.
--- @param _state table|nil The current game state (unused)
--- @return nil
function F.cleanup(_state)
	F.reset()
	local ids = (HS.infra and HS.infra.players and HS.infra.players.listSorted and HS.infra.players.listSorted()) or {}
	for i = 1, #ids do
		local pid = tonumber(ids[i]) or 0
		if pid > 0 and isValid(pid) then
			if type(SetPlayerWalkingSpeed) == "function" then
				SetPlayerWalkingSpeed(7.0, pid)
			end
			if type(SetPlayerCrouchSpeedScale) == "function" then
				SetPlayerCrouchSpeedScale(1.0, pid)
			end
			if type(SetPlayerParam) == "function" then
				SetPlayerParam("disableinteract", false, pid)
				SetPlayerParam("healthRegeneration", true, pid)
			end
		end
	end
end

--- @summary Apply side effects for a server-emitted domain event.
--- @param state table The current game state
--- @param _prevState table The previous game state (unused)
--- @param event table The domain event with type and payload
--- @param _frameNow number|nil The current frame time (unused)
--- @return nil
function F.handleServerEvent(state, _prevState, event, _frameNow)
	if type(event) ~= "table" then return end
	local t = tostring(event.type or "")
	local p = type(event.payload) == "table" and event.payload or {}

	if t == HS.domain.events.SRV_PLAYER_TO_SPECTATOR then
		local pid = tonumber(p.playerId) or 0
		if pid > 0 then
			local prevP = _prevState and _prevState.players and _prevState.players[pid] or nil
			local wasActive = prevP and prevP.out ~= true
				and (prevP.team == HS.const.TEAM_HIDERS or prevP.team == HS.const.TEAM_SEEKERS)
			if wasActive and state.phase == HS.const.PHASE_SEEKING and isValid(pid)
				and HS.domain and HS.domain.events and HS.domain.events.clientAbilityVfx
				and HS.infra and HS.infra.events and HS.infra.events.emit
			then
				local tr = GetPlayerTransform(pid)
				if type(tr) == "table" and type(tr.pos) == "table" then
					local vfxEv = HS.domain.events.clientAbilityVfx("tag_impact", pid, tr.pos, Vec(0, 1, 0), tr.pos, 0)
					if vfxEv then
						HS.infra.events.emit(0, vfxEv.type, vfxEv.payload)
					end
				end
			end
			moveToSpectator(state, pid)
			F._cache.spectator[pid] = true
		end
	elseif t == HS.domain.events.SRV_PLAYER_TO_TEAM then
		local pid = tonumber(p.playerId) or 0
		local teamId = tonumber(p.teamId) or 0
		if pid > 0 then
			if p.revive == true and isValid(pid)
				and HS.domain and HS.domain.events and HS.domain.events.clientAbilityVfx
				and HS.infra and HS.infra.events and HS.infra.events.emit
			then
				local tr = GetPlayerTransform(pid)
				if type(tr) == "table" and type(tr.pos) == "table" then
					local vfxEv = HS.domain.events.clientAbilityVfx("infect_impact", pid, tr.pos, Vec(0, 1, 0), tr.pos, 0)
					if vfxEv then
						HS.infra.events.emit(0, vfxEv.type, vfxEv.payload)
					end
				end
			end
			spawnByTeam(state, pid, teamId)
			F._cache.spectator[pid] = false
		end
	elseif t == HS.domain.events.SRV_RESTORE_HEALTH then
		local pid = tonumber(p.playerId) or 0
		if pid > 0 and isValid(pid) then
			local hp = tonumber(p.health) or 1.0
			local health = (tonumber(GetPlayerHealth(pid)) or 0)
			if health <= 0 then
				respawnAt(GetPlayerTransform(pid), pid, hp)
			else
				SetPlayerHealth(hp, pid)
			end
		end
	elseif t == HS.domain.events.SRV_ABILITY_EXECUTE then
		local pid = tonumber(p.playerId) or 0
		local abilityId = tostring(p.abilityId or "")
		local ev = tostring(p.event or "use")
		if pid > 0 and abilityId ~= "" then
			if abilityId == ((HS.abilities and HS.abilities.ids and HS.abilities.ids.dash) or "dash") and ev == "use" then
				runDash(state, pid)
			elseif abilityId == ((HS.abilities and HS.abilities.ids and HS.abilities.ids.superjump) or "superjump") and ev == "use" then
				if isValid(pid) and HS.domain and HS.domain.events and HS.infra and HS.infra.events and HS.infra.events.emit then
					local tr = GetPlayerTransform(pid)
					local pos = (type(tr) == "table" and type(tr.pos) == "table") and tr.pos or Vec(0, 0, 0)
					-- dir.y < 0 signals the arm/charge-up VFX vs launch trigger.
					local vfxEv = HS.domain.events.clientAbilityVfx(abilityId, pid, pos, Vec(0, -1, 0), pos, 0)
					if vfxEv then
						HS.infra.events.emit(0, vfxEv.type, vfxEv.payload)
					end
				end
			elseif abilityId == ((HS.abilities and HS.abilities.ids and HS.abilities.ids.superjump) or "superjump") and ev == "trigger" then
				runSuperjump(state, pid)
			elseif abilityId == ((HS.abilities and HS.abilities.ids and HS.abilities.ids.mimicProp) or "mimic_prop") and ev == "use" then
				runMimic(state, pid, p)
			elseif abilityId == ((HS.abilities and HS.abilities.ids and HS.abilities.ids.invisibility) or "invisibility") and ev == "use" then
				if isValid(pid) and HS.domain and HS.domain.events and HS.infra and HS.infra.events and HS.infra.events.emit then
					local tr = GetPlayerTransform(pid)
					local pos = (type(tr) == "table" and type(tr.pos) == "table") and VecAdd(tr.pos, Vec(0, 0.9, 0)) or Vec(0, 0, 0)
					local vfxEv = HS.domain.events.clientAbilityVfx(abilityId, pid, pos, Vec(0, 1, 0), pos, 0)
					if vfxEv then
						HS.infra.events.emit(0, vfxEv.type, vfxEv.payload)
					end
				end
			elseif abilityId == ((HS.abilities and HS.abilities.ids and HS.abilities.ids.radar) or "radar") and ev == "use" then
				if isValid(pid) then
					local casterTr = GetPlayerTransform(pid)
					local casterPos = (type(casterTr) == "table") and casterTr.pos or nil
					if type(casterPos) == "table" then
						if HS.domain and HS.domain.events and HS.infra and HS.infra.events and HS.infra.events.emit then
							local vfxEv = HS.domain.events.clientAbilityVfx(abilityId, pid, casterPos, Vec(0, 1, 0), casterPos, 0)
							if vfxEv then
								HS.infra.events.emit(0, vfxEv.type, vfxEv.payload)
							end
						end
						local casterState = state.players and state.players[pid] or nil
						local casterTeam = casterState and tonumber(casterState.team) or HS.const.TEAM_SEEKERS
						local targetTeam = (casterTeam == HS.const.TEAM_HIDERS) and HS.const.TEAM_SEEKERS or HS.const.TEAM_HIDERS
						local closest = math.huge
						for _, hid in ipairs(HS.domain.model.sortedPlayerIds(state)) do
							local hp = state.players[hid]
							if hp and hp.team == targetTeam and hp.out ~= true and hid ~= pid and isValid(hid) then
								local hTr = GetPlayerTransform(hid)
								if type(hTr) == "table" and type(hTr.pos) == "table" then
									local dist = VecLength(VecSub(hTr.pos, casterPos))
									if dist < closest then
										closest = dist
									end
								end
							end
						end
						local toastKey, toastParams
						if closest < math.huge then
							toastKey = "hs.toast.radarPing"
							toastParams = { distance = tostring(math.floor(closest + 0.5)) }
						else
							toastKey = "hs.toast.radarNoTarget"
						end
						if HS.infra and HS.infra.events and HS.infra.events.emit then
							local toastEv = HS.domain.events.clientToast({ key = toastKey, params = toastParams }, 3.0, toastParams, pid)
							if toastEv then
								HS.infra.events.emit(tonumber(toastEv.target) or 0, toastEv.type, toastEv.payload)
							end
						end
					end
				end
			elseif abilityId == ((HS.abilities and HS.abilities.ids and HS.abilities.ids.smokeBomb) or "smoke_bomb") and ev == "use" then
				if isValid(pid) then
					local tr = GetPlayerTransform(pid)
					local basePos = (type(tr) == "table" and type(tr.pos) == "table") and tr.pos or nil
					if type(basePos) == "table" then
						local def = HS.abilities and HS.abilities.def and HS.abilities.def(abilityId) or nil
						local cfg = def and def.cfg or {}
						local radius = tonumber(cfg.radius) or 4.5
						local dur = tonumber(cfg.durationSeconds) or 6.0
						local pos = VecAdd(basePos, Vec(0, 0.35, 0))
						local nowT = tonumber(_frameNow) or ((HS.infra and HS.infra.clock and HS.infra.clock.now and HS.infra.clock.now()) or 0)
						if HS.infra and HS.infra.smoke and HS.infra.smoke.add then
							HS.infra.smoke.add(pos, radius, dur, nowT)
						end
						if HS.domain and HS.domain.events and HS.domain.events.clientAbilityVfx and HS.infra and HS.infra.events and HS.infra.events.emit then
							local vfxEv = HS.domain.events.clientAbilityVfx(abilityId, pid, pos, Vec(radius, dur, 0), pos, 0)
							if vfxEv then
								HS.infra.events.emit(0, vfxEv.type, vfxEv.payload)
							end
						end
					end
				end
			elseif abilityId == ((HS.abilities and HS.abilities.ids and HS.abilities.ids.footprintTrail) or "footprint_trail") and ev == "use" then
				if isValid(pid) then
					local casterTr = GetPlayerTransform(pid)
					local casterPos = (type(casterTr) == "table" and type(casterTr.pos) == "table") and casterTr.pos or nil
					if type(casterPos) == "table" then
						local def = HS.abilities and HS.abilities.def and HS.abilities.def(abilityId) or nil
						local cfg = def and def.cfg or {}
						local scanDur = tonumber(cfg.scanDurationSeconds) or 6.0
						local maxAge = tonumber(cfg.maxAgeSeconds) or 16.0
						local maxRange = tonumber(cfg.maxRange) or 55.0
						local nowT = tonumber(_frameNow) or ((HS.infra and HS.infra.clock and HS.infra.clock.now and HS.infra.clock.now()) or 0)

						local casterState = state.players and state.players[pid] or nil
						local casterTeam = casterState and tonumber(casterState.team) or HS.const.TEAM_SEEKERS
						local targetTeam = (casterTeam == HS.const.TEAM_HIDERS) and HS.const.TEAM_SEEKERS or HS.const.TEAM_HIDERS

						local points = {}
						if HS.infra and HS.infra.footprints and HS.infra.footprints.collectNear then
							points = HS.infra.footprints.collectNear(casterPos, targetTeam, maxRange, maxAge, nowT, 72)
						end

						if HS.domain and HS.domain.events and HS.infra and HS.infra.events and HS.infra.events.emit then
							-- Private targeted footprint trail delivered ONLY to the scanning player.
							if HS.domain.events.clientFootprintScan then
								local scanEv = HS.domain.events.clientFootprintScan(pid, points, scanDur, maxAge)
								if scanEv then
									HS.infra.events.emit(pid, scanEv.type, scanEv.payload)
								end
							end
							local vfxEv = HS.domain.events.clientAbilityVfx(abilityId, pid, VecAdd(casterPos, Vec(0, 1.4, 0)), Vec(#points, scanDur, 0), casterPos, 0)
							if vfxEv then
								HS.infra.events.emit(0, vfxEv.type, vfxEv.payload)
							end
							local toastKey = #points > 0 and "hs.toast.footprintsFound" or "hs.toast.footprintsNone"
							local toastParams = #points > 0 and { count = tostring(#points) } or nil
							local toastEv = HS.domain.events.clientToast({ key = toastKey, params = toastParams }, 2.4, toastParams, pid)
							if toastEv then
								HS.infra.events.emit(pid, toastEv.type, toastEv.payload)
							end
						end
					end
				end
			end
		end
	elseif t == HS.domain.events.SRV_TAUNT_EXECUTE then
		local pid = tonumber(p.playerId) or 0
		if pid > 0 and isValid(pid) then
			local tr = GetPlayerTransform(pid)
			local basePos = (type(tr) == "table" and type(tr.pos) == "table") and tr.pos or nil
			if type(basePos) == "table"
				and HS.domain and HS.domain.events and HS.domain.events.clientAbilityVfx
				and HS.infra and HS.infra.events and HS.infra.events.emit
			then
				local pos = VecAdd(basePos, Vec(0, 1.35, 0))
				local variant = tonumber(p.variant) or 1
				local autoFlag = (p.auto == true) and 1 or 0
				local vfxEv = HS.domain.events.clientAbilityVfx("taunt", pid, pos, Vec(variant, autoFlag, 0), pos, 0)
				if vfxEv then
					HS.infra.events.emit(0, vfxEv.type, vfxEv.payload)
				end
			end
		end
	elseif t == HS.domain.events.SRV_ROUND_STARTED then
		if HS.infra and HS.infra.smoke and HS.infra.smoke.reset then
			HS.infra.smoke.reset()
		end
		if HS.infra and HS.infra.footprints and HS.infra.footprints.reset then
			HS.infra.footprints.reset()
		end
		if HS.infra and HS.infra.superstrength and HS.infra.superstrength.reset then
			HS.infra.superstrength.reset()
		end
		for _, pid in ipairs(HS.domain.model.sortedPlayerIds(state)) do
			local ps = state.players[pid]
			if ps then
				if ps.team == HS.const.TEAM_SEEKERS or ps.team == HS.const.TEAM_HIDERS then
					spawnByTeam(state, pid, ps.team)
					F._cache.spectator[pid] = false
				else
					moveToSpectator(state, pid)
					F._cache.spectator[pid] = true
				end
			end
		end
	end
end

--- @summary Synchronize engine-side player state with the domain state each frame.
--- @param state table The current game state
--- @param prevState table|nil The previous game state
--- @param _frameNow number|nil The current frame time
--- @return nil
function F.syncState(state, prevState, _frameNow)
	if type(state) ~= "table" then return end
	local phase = tostring(state.phase or "")
	local phaseChanged = phase ~= tostring(F._cache.phase or "")
	local prevPhase = tostring(F._cache.phase or "")
	local frameNow = tonumber(_frameNow) or ((HS.infra and HS.infra.clock and HS.infra.clock.now and HS.infra.clock.now()) or 0)
	F._cache.phase = phase
	F._cache.invisActive = F._cache.invisActive or {}
	local huntJustStarted = phaseChanged and prevPhase == HS.const.PHASE_HIDING and phase == HS.const.PHASE_SEEKING

	for _, pid in ipairs(HS.domain.model.sortedPlayerIds(state)) do
		if isValid(pid) then
			local p = state.players[pid]
			if p then
				if phase == HS.const.PHASE_SETUP then
					if phaseChanged then
						if HS.infra and HS.infra.mimic and HS.infra.mimic.stop then
							HS.infra.mimic.stop(state, pid, "reset")
						end
						if type(GetPlayerHealth) == "function" and (tonumber(GetPlayerHealth(pid)) or 0) <= 0 then
							respawnAt(resolveSpawnTransform(state, pid, 0), pid, 1.0)
						end
					end
					applyTeamColor(p.team, pid)
					F._cache.spectator[pid] = true
					F._cache.superjump[pid] = nil
					F._cache.invisActive[pid] = false
					lockSpectator(pid)
				else
					local spectator = p.out == true or p.team == 0
					if spectator then
						if F._cache.spectator[pid] ~= true or phaseChanged then
							moveToSpectator(state, pid)
							F._cache.spectator[pid] = true
						end
						F._cache.superjump[pid] = nil
						F._cache.invisActive[pid] = false
						lockSpectator(pid)
					else
						F._cache.spectator[pid] = false
						applyTeamColor(p.team, pid)
						setActiveMovement(pid, phase, p.team)
						if huntJustStarted and p.team == HS.const.TEAM_SEEKERS
							and HS.domain and HS.domain.events and HS.domain.events.clientAbilityVfx
							and HS.infra and HS.infra.events and HS.infra.events.emit
						then
							local str = GetPlayerTransform(pid)
							if type(str) == "table" and type(str.pos) == "table" then
								local huntEv = HS.domain.events.clientAbilityVfx("hunt_start", pid, str.pos, Vec(0, 1, 0), str.pos, 0)
								if huntEv then
									HS.infra.events.emit(0, huntEv.type, huntEv.payload)
								end
							end
						end
						if type(SetPlayerParam) == "function" then
							SetPlayerParam("healthRegeneration", state.settings and state.settings.healthRegenEnabled == true, pid)
						end
						local invulnerable = false
						if phase == HS.const.PHASE_INTERMISSION then
							invulnerable = true
						elseif state.settings and state.settings.tagOnlyMode == true then
							invulnerable = true
						elseif phase == HS.const.PHASE_HIDING and p.team == HS.const.TEAM_SEEKERS then
							invulnerable = true
						elseif phase == HS.const.PHASE_SEEKING and p.team == HS.const.TEAM_SEEKERS and (tonumber(state.seekerGraceEndsAt) or 0) > frameNow then
							invulnerable = true
						end
						if invulnerable then
							if type(DisablePlayerDamage) == "function" then
								DisablePlayerDamage(pid)
							end
							if phase == HS.const.PHASE_HIDING and p.team == HS.const.TEAM_SEEKERS
								and ((tonumber(GetPlayerHealth(pid)) or 0) < 1.0)
								and type(SetPlayerHealth) == "function"
							then
								SetPlayerHealth(1.0, pid)
							end
						end

						-- Invisibility: hide player while ability is armed, emit uncloak VFX when it ends.
						local invisId = (HS.abilities and HS.abilities.ids and HS.abilities.ids.invisibility) or "invisibility"
						local invisAb = type(p.abilities) == "table" and p.abilities[invisId] or nil
						local invisArmed = (invisAb and (tonumber(invisAb.armedUntil) or 0) > frameNow) == true
						if invisArmed and type(SetPlayerHidden) == "function" then
							SetPlayerHidden(pid)
						elseif F._cache.invisActive[pid] == true
							and (phase == HS.const.PHASE_HIDING or phase == HS.const.PHASE_SEEKING)
							and HS.domain and HS.domain.events and HS.domain.events.clientAbilityVfx
							and HS.infra and HS.infra.events and HS.infra.events.emit
						then
							local itr = GetPlayerTransform(pid)
							if type(itr) == "table" and type(itr.pos) == "table" then
								local ipos = VecAdd(itr.pos, Vec(0, 0.9, 0))
								local uncloakEv = HS.domain.events.clientAbilityVfx(invisId, pid, ipos, Vec(0, -1, 0), ipos, 0)
								if uncloakEv then
									HS.infra.events.emit(0, uncloakEv.type, uncloakEv.payload)
								end
							end
						end
						F._cache.invisActive[pid] = invisArmed

						local sj = F._cache.superjump[pid]
						if type(sj) == "table" then
							local untilAt = tonumber(sj.untilAt) or 0
							if frameNow <= untilAt then
								local boost = tonumber(sj.boost) or 14.0
								local v = GetPlayerVelocity(pid) or Vec(0, 0, 0)
								SetPlayerVelocity(
									Vec(
										tonumber(v[1]) or 0,
										math.max(tonumber(v[2]) or 0, boost),
										tonumber(v[3]) or 0
									),
									pid
								)
							else
								F._cache.superjump[pid] = nil
							end
						end
					end
				end
			end
		end
	end

	if HS.infra and HS.infra.mimic and HS.infra.mimic.sync then
		HS.infra.mimic.sync(state, frameNow)
	end
	if HS.infra and HS.infra.smoke and HS.infra.smoke.prune then
		HS.infra.smoke.prune(frameNow)
	end
	if HS.infra and HS.infra.footprints and HS.infra.footprints.recordTick then
		HS.infra.footprints.recordTick(state, frameNow)
	end
end
