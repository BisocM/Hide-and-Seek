HS = HS or {}
HS.domain = HS.domain or {}
HS.domain.reducers = HS.domain.reducers or {}
HS.domain.reducers.tick = HS.domain.reducers.tick or {}

local T = HS.domain.reducers.tick
local M = HS.domain.model
local I = HS.domain.reducers.internal
local E = HS.domain.events

--- @param dst table The destination array to append to
--- @param src table|nil The source array to append from
--- @return nil
local function appendAll(dst, src)
	if HS.util and HS.util.table and HS.util.table.appendAll then
		HS.util.table.appendAll(dst, src)
		return
	end
	if type(src) == "table" then
		for i = 1, #src do
			dst[#dst + 1] = src[i]
		end
	end
end

--- @param names table|nil The player names lookup table
--- @param pid number The player ID to look up
--- @return string The player display name, or empty string if not found
local function resolveName(names, pid)
	if type(names) ~= "table" then return "" end
	return tostring(names[tonumber(pid) or 0] or "")
end

--- @return string The mimic prop ability identifier
local function mimicId()
	return ((HS.abilities and HS.abilities.ids and HS.abilities.ids.mimicProp) or "mimic_prop")
end

--- @param st table|nil The game state
--- @param ctx table|nil The reducer context containing abilityDefs
--- @return number The mimic ability cooldown in seconds
local function mimicCooldownSeconds(st, ctx)
	local defs = type(ctx and ctx.abilityDefs) == "table" and ctx.abilityDefs or nil
	local def = defs and defs[mimicId()] or nil
	if type(def) ~= "table" and HS.abilities and HS.abilities.def then
		def = HS.abilities.def(mimicId())
	end
	if HS.abilities_config and HS.abilities_config.cooldownFor and type(def) == "table" then
		return HS.abilities_config.cooldownFor(st and st.settings, def)
	end
	return math.max(0, tonumber(def and def.cooldownSeconds) or 0)
end

--- @param st table The game state (mutated in place)
--- @param playerId number The player whose mimic state to break
--- @param now number The current server timestamp
--- @param cooldownSeconds number The cooldown to apply after breaking mimic
--- @return boolean True if the mimic state was active and broken
local function breakMimic(st, playerId, now, cooldownSeconds)
	playerId = tonumber(playerId) or 0
	if playerId <= 0 then
		return false
	end
	local p = st.players and st.players[playerId] or nil
	if not p or type(p.abilities) ~= "table" then
		return false
	end
	local ab = p.abilities[mimicId()]
	if type(ab) ~= "table" then
		return false
	end
	local untilAt = tonumber(ab.armedUntil) or 0
	if untilAt <= 0 then
		return false
	end
	ab.armedUntil = 0
	if tonumber(cooldownSeconds) and cooldownSeconds > 0 then
		ab.readyAt = math.max(tonumber(ab.readyAt) or 0, now + cooldownSeconds)
	end
	return true
end

--- @param st table The game state (mutated in place)
--- @param tickInput table The tick input containing hurts array and now timestamp
--- @param ctx table|nil The reducer context
--- @return table An array of events produced by processing hurts
local function handleHurts(st, tickInput, ctx)
	local events = {}
	local hurts = type(tickInput) == "table" and tickInput.hurts or nil
	local now = tonumber(tickInput and tickInput.now) or 0
	local cd = mimicCooldownSeconds(st, ctx)
	if type(hurts) ~= "table" or #hurts == 0 then
		return events
	end
	if st.phase ~= HS.const.PHASE_HIDING and st.phase ~= HS.const.PHASE_SEEKING then
		return events
	end

	for i = 1, #hurts do
		local h = hurts[i]
		local victimId = tonumber(h and h.victimId) or 0
		local attackerId = tonumber(h and h.attackerId) or 0
		local beforeHp = tonumber(h and h.before) or 1.0
		local victim = victimId > 0 and st.players and st.players[victimId] or nil
		local attacker = attackerId > 0 and st.players and st.players[attackerId] or nil
		local blocked = false

		if victim and victim.out ~= true and attacker and attackerId ~= victimId then
			if st.settings and st.settings.tagOnlyMode == true then
				blocked = true
			elseif attacker.team == victim.team then
				-- Block friendly fire between teammates.
				blocked = true
			elseif victim.team == HS.const.TEAM_SEEKERS and attacker.team == HS.const.TEAM_HIDERS then
				local graceEndsAt = tonumber(st.seekerGraceEndsAt) or 0
				local graceExpired = graceEndsAt <= 0 or now >= graceEndsAt
				local canKill = st.phase == HS.const.PHASE_SEEKING
					and st.settings
					and st.settings.allowHidersKillSeekers == true
					and st.settings.tagOnlyMode ~= true
					and graceExpired
				if not canKill then
					blocked = true
				end
			elseif victim.team == HS.const.TEAM_HIDERS and attacker.team == HS.const.TEAM_SEEKERS and st.phase == HS.const.PHASE_HIDING then
				blocked = true
			end
		end

		if blocked and victimId > 0 then
			events[#events + 1] = {
				type = E.SRV_RESTORE_HEALTH,
				payload = { playerId = victimId, health = math.max(0.1, beforeHp) },
			}
		else
			if victimId > 0 then
				breakMimic(st, victimId, now, cd)
			end
			if attackerId > 0 then
				breakMimic(st, attackerId, now, cd)
			end
		end
	end
	return events
end

--- @param st table The game state (mutated in place)
--- @param tickInput table The tick input containing deaths array and now timestamp
--- @param ctx table|nil The reducer context
--- @return table An array of events produced by processing deaths
local function handleDeaths(st, tickInput, ctx)
	local events = {}
	local deaths = type(tickInput) == "table" and tickInput.deaths or nil
	local now = tonumber(tickInput and tickInput.now) or 0
	local cd = mimicCooldownSeconds(st, ctx)
	if type(deaths) ~= "table" or #deaths == 0 then
		return events
	end
	if st.phase ~= HS.const.PHASE_HIDING and st.phase ~= HS.const.PHASE_SEEKING then
		return events
	end

	local names = tickInput and tickInput.playerNames or nil

	for i = 1, #deaths do
		local d = deaths[i]
		local victimId = tonumber(d and d.victimId) or 0
		local attackerId = tonumber(d and d.attackerId) or 0
		if victimId > 0 then
			breakMimic(st, victimId, now, cd)
			if attackerId > 0 then
				breakMimic(st, attackerId, now, cd)
			end
			local victim = st.players[victimId]
			local attacker = st.players[attackerId]
			if victim and victim.out ~= true then
				local method = "kill"
				if attackerId > 0 and attackerId == victimId then
					method = "self"
				end

				if victim.team == HS.const.TEAM_HIDERS then
					local attackerIsFriendly = attacker and attacker.team == HS.const.TEAM_HIDERS and attackerId ~= victimId
					local attackerIsSeekerInHide = attacker and attacker.team == HS.const.TEAM_SEEKERS and st.phase == HS.const.PHASE_HIDING
					if (st.settings and st.settings.tagOnlyMode == true) or attackerIsFriendly or attackerIsSeekerInHide then
						events[#events + 1] = {
							type = E.SRV_RESTORE_HEALTH,
							payload = { playerId = victimId, health = 1.0 },
						}
					elseif st.settings and st.settings.infectionMode == true then
						victim.team = HS.const.TEAM_SEEKERS
						victim.out = false
						if attacker and attackerId > 0 and attackerId ~= victimId and attacker.team == HS.const.TEAM_SEEKERS then
							local ap = M.ensurePlayer(st, attackerId)
							if ap and type(ap.stats) == "table" then
								ap.stats.kills = (tonumber(ap.stats.kills) or 0) + 1
							end
						end
						events[#events + 1] = {
							type = E.SRV_PLAYER_TO_TEAM,
							payload = {
								playerId = victimId,
								teamId = HS.const.TEAM_SEEKERS,
								revive = true,
							},
						}
						local attackerName = resolveName(names, attackerId)
						if attackerName == "" and method ~= "self" then
							attackerName = "Unknown"
						end
						events[#events + 1] = E.clientFeed(
							attackerId, victimId, method,
							tostring(d and d.cause or ""),
							attackerName, resolveName(names, victimId), 0
						)
					else
						victim.out = true
						if attacker and attackerId > 0 and attackerId ~= victimId and attacker.team == HS.const.TEAM_SEEKERS then
							local ap = M.ensurePlayer(st, attackerId)
							if ap and type(ap.stats) == "table" then
								ap.stats.kills = (tonumber(ap.stats.kills) or 0) + 1
							end
						end
						events[#events + 1] = {
							type = E.SRV_PLAYER_TO_SPECTATOR,
							payload = { playerId = victimId },
						}
						local attackerName = resolveName(names, attackerId)
						if attackerName == "" and method ~= "self" then
							attackerName = "Unknown"
						end
						events[#events + 1] = E.clientFeed(
							attackerId, victimId, method,
							tostring(d and d.cause or ""),
							attackerName, resolveName(names, victimId), 0
						)
					end
				elseif victim.team == HS.const.TEAM_SEEKERS then
					local attackerIsHider = attacker and attacker.team == HS.const.TEAM_HIDERS and attacker.out ~= true
					local graceEndsAt = tonumber(st.seekerGraceEndsAt) or 0
					local graceExpired = graceEndsAt <= 0 or now >= graceEndsAt
					local canKill = st.phase == HS.const.PHASE_SEEKING
						and st.settings
						and st.settings.allowHidersKillSeekers == true
						and st.settings.tagOnlyMode ~= true
						and graceExpired
					local isSelfOrEnv = method == "self" or attackerId <= 0 or attacker == nil
					if st.phase == HS.const.PHASE_HIDING then
						-- Seekers are frozen and invulnerable during hiding phase.
						events[#events + 1] = {
							type = E.SRV_RESTORE_HEALTH,
							payload = { playerId = victimId, health = 1.0 },
						}
					elseif attackerIsHider and canKill then
						-- Hider legitimately kills seeker
						victim.out = true
						local ap = M.ensurePlayer(st, attackerId)
						if ap and type(ap.stats) == "table" then
							ap.stats.kills = (tonumber(ap.stats.kills) or 0) + 1
						end
						events[#events + 1] = {
							type = E.SRV_PLAYER_TO_SPECTATOR,
							payload = { playerId = victimId },
						}
						local attackerName = resolveName(names, attackerId)
						if attackerName == "" then attackerName = "Unknown" end
						events[#events + 1] = E.clientFeed(
							attackerId, victimId, method,
							tostring(d and d.cause or ""),
							attackerName, resolveName(names, victimId), 0
						)
					elseif isSelfOrEnv and not (st.settings and st.settings.tagOnlyMode == true) then
						-- Seeker dies to self/environment — allow the death
						victim.out = true
						events[#events + 1] = {
							type = E.SRV_PLAYER_TO_SPECTATOR,
							payload = { playerId = victimId },
						}
						events[#events + 1] = E.clientFeed(
							attackerId, victimId, method,
							tostring(d and d.cause or ""),
							"", resolveName(names, victimId), 0
						)
					else
						-- Friendly fire, tag-only mode, or unauthorized hider kill — restore health
						events[#events + 1] = {
							type = E.SRV_RESTORE_HEALTH,
							payload = { playerId = victimId, health = 1.0 },
						}
					end
				end
			end
		end
	end
	return events
end

--- @param st table The game state (mutated in place)
--- @param now number The current server timestamp
--- @param ctx table|nil The reducer context
--- @return nil
local function pruneMimicState(st, now, ctx)
	local cd = mimicCooldownSeconds(st, ctx)
	local defs = type(ctx and ctx.abilityDefs) == "table" and ctx.abilityDefs or nil
	local mimicDef = (defs and defs[mimicId()]) or (HS.abilities and HS.abilities.def and HS.abilities.def(mimicId())) or nil
	local AC = HS.abilities_config
	if st.phase ~= HS.const.PHASE_HIDING and st.phase ~= HS.const.PHASE_SEEKING then
		for _, pid in ipairs(M.sortedPlayerIds(st)) do
			local p = st.players[pid]
			if p and p.abilities and p.abilities[mimicId()] then
				breakMimic(st, pid, now, cd)
			end
		end
		return
	end

	for _, pid in ipairs(M.sortedPlayerIds(st)) do
		local p = st.players[pid]
		local ab = p and p.abilities and p.abilities[mimicId()] or nil
		if type(ab) == "table" then
			local untilAt = tonumber(ab.armedUntil) or 0
			if untilAt > 0 then
				local allowedTeam = (AC and AC.isAllowedForPlayer and mimicDef and AC.isAllowedForPlayer(st.settings, mimicDef, p.team))
					or (p.team == HS.const.TEAM_HIDERS)
				local blockedPhase = (st.phase == HS.const.PHASE_HIDING and p.team == HS.const.TEAM_SEEKERS)
				local validRole = allowedTeam and not blockedPhase and p.out ~= true
				if not validRole or now >= untilAt then
					breakMimic(st, pid, now, cd)
				end
			end
		end
	end
end

--- @param st table The game state (mutated in place)
--- @param now number The current server timestamp
--- @return table An array of taunt execution events for eligible hiders
local function handleAutoTaunts(st, now)
	local events = {}
	if st.phase ~= HS.const.PHASE_SEEKING then
		return events
	end
	local interval = tonumber(st.settings and st.settings.autoTauntSeconds) or 0
	if interval <= 0 then
		return events
	end
	local cd = tonumber(HS.const and HS.const.TAUNT_COOLDOWN_SECONDS) or 5.0
	local roundNum = tonumber(st.round) or 0
	for _, pid in ipairs(M.sortedPlayerIds(st)) do
		local p = st.players[pid]
		if p and p.team == HS.const.TEAM_HIDERS and p.out ~= true then
			local lastAt = tonumber(p.lastAutoTauntAt) or 0
			if lastAt <= 0 then
				p.lastAutoTauntAt = now
			elseif (now - lastAt) >= interval and now >= (tonumber(p.tauntReadyAt) or 0) then
				p.lastAutoTauntAt = now
				p.tauntReadyAt = now + cd
				local variant = ((pid * 11 + math.floor(now) * 3 + roundNum * 7) % 4) + 1
				events[#events + 1] = {
					type = E.SRV_TAUNT_EXECUTE,
					payload = {
						playerId = pid,
						variant = variant,
						auto = true,
					},
				}
			end
		end
	end
	return events
end

--- @summary Apply a tick update to the game state, processing hurts, deaths, phase transitions, and round logic.
--- @param state table The current game state
--- @param tickInput table The tick input with now, hurts, deaths, and playerNames
--- @param ctx table|nil The reducer context with now timestamp and abilityDefs
--- @return table The new game state after the tick
--- @return table An array of events produced by the tick
function T.reduce(state, tickInput, ctx)
	local st = M.clone(state or {})
	local events = {}
	local now = tonumber((ctx and ctx.now) or (tickInput and tickInput.now) or 0) or 0

	appendAll(events, handleHurts(st, tickInput, ctx))
	appendAll(events, handleDeaths(st, tickInput, ctx))
	pruneMimicState(st, now, ctx)

	if st.phase == HS.const.PHASE_SETUP then
		local setupState = tostring(st.setupState or "waiting")
		local setupEndsAt = tonumber(st.setupEndsAt) or 0

		if setupState == "countdown" and setupEndsAt > 0 and now >= setupEndsAt then
			st.setupState = "locked"
			st.setupEndsAt = now + (HS.const.SETUP_LOCK_SECONDS or 2.5)
			return st, events
		end

		if setupState == "locked" and setupEndsAt > 0 and now >= setupEndsAt then
			I.ensureRoundTeams(st)
			if not I.canStartRound(st) then
				st.setupState = "waiting"
				st.setupEndsAt = 0
				events[#events + 1] = E.clientToast({ key = "hs.toast.needPlayersPerTeam" }, 1.8, nil, 0)
				return st, events
			end
			appendAll(events, I.beginRound(st, now))
			return st, events
		end

		return st, events
	end

	local seekers = M.countAlive(st, HS.const.TEAM_SEEKERS)
	local hiders = M.countAlive(st, HS.const.TEAM_HIDERS)

	if st.phase == HS.const.PHASE_HIDING then
		if seekers <= 0 then
			appendAll(events, I.endRound(st, HS.const.WIN_HIDERS, now))
			return st, events
		end
		if hiders <= 0 then
			appendAll(events, I.endRound(st, HS.const.WIN_SEEKERS, now))
			return st, events
		end
		if now >= (tonumber(st.phaseEndsAt) or 0) then
			local grace = tonumber(st.settings and st.settings.seekerGraceSeconds) or 0
			if st.settings and st.settings.allowHidersKillSeekers == true and grace > 0 then
				st.seekerGraceEndsAt = now + grace
			else
				st.seekerGraceEndsAt = 0
			end
			for _, pid in ipairs(M.sortedPlayerIds(st)) do
				local p = st.players[pid]
				if p and p.team == HS.const.TEAM_HIDERS and p.out ~= true then
					p.lastAutoTauntAt = now
				end
			end
			events[#events + 1] = I.setPhase(st, HS.const.PHASE_SEEKING, now)
			events[#events + 1] = E.clientToast({ key = "hs.toast.seekStarted" }, 1.3, nil, 0)
		end
		return st, events
	end

	if st.phase == HS.const.PHASE_SEEKING then
		if seekers <= 0 then
			appendAll(events, I.endRound(st, HS.const.WIN_HIDERS, now))
			return st, events
		end
		if hiders <= 0 then
			appendAll(events, I.endRound(st, HS.const.WIN_SEEKERS, now))
			return st, events
		end
		if now >= (tonumber(st.phaseEndsAt) or 0) then
			appendAll(events, I.endRound(st, HS.const.WIN_HIDERS, now))
			return st, events
		end
		appendAll(events, handleAutoTaunts(st, now))
		return st, events
	end

	if st.phase == HS.const.PHASE_INTERMISSION then
		if now >= (tonumber(st.phaseEndsAt) or 0) then
			local roundsToPlay = tonumber(st.settings and st.settings.roundsToPlay) or 0
			if roundsToPlay > 0 and (tonumber(st.round) or 0) >= roundsToPlay then
				events[#events + 1] = I.resetToSetup(st)
				events[#events + 1] = E.clientToast({ key = "hs.toast.matchComplete" }, 2.2, nil, 0)
				return st, events
			end
			local rot = st.settings and st.settings.teamRotation or "swap"
			if rot == "shuffle" then
				I.shuffleTeams(st)
			elseif rot == "swap" then
				I.swapTeams(st)
			end
			I.ensureRoundTeams(st)
			if not I.canStartRound(st) then
				events[#events + 1] = I.resetToSetup(st)
				events[#events + 1] = E.clientToast({ key = "hs.toast.needPlayersPerTeam" }, 1.8, nil, 0)
				return st, events
			end
			appendAll(events, I.beginRound(st, now))
		end
	end

	return st, events
end
