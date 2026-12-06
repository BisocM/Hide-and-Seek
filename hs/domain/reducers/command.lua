HS = HS or {}
HS.domain = HS.domain or {}
HS.domain.reducers = HS.domain.reducers or {}
HS.domain.reducers.command = HS.domain.reducers.command or {}

local C = HS.domain.reducers.command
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

--- @param ctx table|nil The reducer context containing abilityDefs
--- @param abilityId string The ability identifier to look up
--- @return table|nil The ability definition table, or nil if not found
local function abilityConfig(ctx, abilityId)
	ctx = type(ctx) == "table" and ctx or {}
	local defs = type(ctx.abilityDefs) == "table" and ctx.abilityDefs or {}
	return defs[tostring(abilityId or "")]
end

--- @param ctx table|nil The reducer context containing playerNames
--- @param pid number The player ID to look up
--- @return string The player display name, or empty string if not found
local function resolveName(ctx, pid)
	local names = ctx and ctx.playerNames
	if type(names) ~= "table" then return "" end
	return tostring(names[tonumber(pid) or 0] or "")
end

--- @param reason string|nil The mimic failure reason code
--- @return string The toast localization key
local function mimicToastKey(reason)
	if HS.contracts and HS.contracts.abilityErrors and HS.contracts.abilityErrors.mimicToastKey then
		return HS.contracts.abilityErrors.mimicToastKey(reason)
	end
	return "hs.toast.mimicUnavailable"
end

--- @param st table The current game state (mutated in place)
--- @param seekerId number The seeker player ID performing the tag
--- @param hiderId number The hider player ID being tagged
--- @param reason string The tag reason (e.g. "tag")
--- @param ctx table|nil The reducer context with player names
--- @return table An array of resulting events
local function applyTagOutcome(st, seekerId, hiderId, reason, ctx)
	local events = {}
	local hp = st.players[hiderId]
	if not hp or hp.out == true then
		return events
	end

	if st.settings and st.settings.infectionMode == true then
		hp.team = HS.const.TEAM_SEEKERS
		hp.out = false
		events[#events + 1] = {
			type = E.SRV_PLAYER_TO_TEAM,
			payload = {
				playerId = hiderId,
				teamId = HS.const.TEAM_SEEKERS,
				revive = true,
			},
		}
	else
		hp.out = true
		events[#events + 1] = {
			type = E.SRV_PLAYER_TO_SPECTATOR,
			payload = { playerId = hiderId },
		}
	end

	if (reason or "tag") == "tag" and seekerId > 0 and seekerId ~= hiderId then
		local sp = M.ensurePlayer(st, seekerId)
		if sp and type(sp.stats) == "table" then
			sp.stats.tags = (tonumber(sp.stats.tags) or 0) + 1
		end
	end

	events[#events + 1] = E.clientFeed(
		seekerId,
		hiderId,
		reason or "tag",
		"",
		resolveName(ctx, seekerId),
		resolveName(ctx, hiderId),
		0
	)
	return events
end

--- @param st table The current game state (mutated in place)
--- @param env table The command envelope with playerId and ability payload
--- @param ctx table|nil The reducer context with now timestamp and abilityDefs
--- @return table An array of resulting events
local function handleAbility(st, env, ctx)
	local events = {}
	local payload = type(env.payload) == "table" and env.payload or {}
	local abilityId = tostring(payload.abilityId or "")
	local eventName = tostring(payload.event or "use")
	if abilityId == "" then
		return events
	end

	local p = M.ensurePlayer(st, env.playerId)
	if not p or p.out == true then
		return events
	end
	if st.phase ~= HS.const.PHASE_HIDING and st.phase ~= HS.const.PHASE_SEEKING then
		return events
	end
	-- Frozen/blinded seekers cannot activate abilities during hiding phase.
	if st.phase == HS.const.PHASE_HIDING and p.team == HS.const.TEAM_SEEKERS then
		return events
	end

	local now = tonumber(ctx and ctx.now) or 0
	local def = abilityConfig(ctx, abilityId)
	if type(def) ~= "table" then
		return events
	end

	local AC = HS.abilities_config
	if AC and AC.isAllowedForPlayer then
		if not AC.isAllowedForPlayer(st.settings, def, p.team) then
			return events
		end
	else
		local defTeam = tonumber(def.team) or HS.const.TEAM_HIDERS
		if p.team ~= defTeam then
			return events
		end
		if p.team == HS.const.TEAM_HIDERS and st.settings and st.settings.hiderAbilitiesEnabled == false then
			return events
		end
	end

	local ab = M.ensureAbilityState(p, abilityId)
	if not ab then return events end

	local mimicId = ((HS.abilities and HS.abilities.ids and HS.abilities.ids.mimicProp) or "mimic_prop")
	local superjumpId = ((HS.abilities and HS.abilities.ids and HS.abilities.ids.superjump) or "superjump")
	local invisibilityId = ((HS.abilities and HS.abilities.ids and HS.abilities.ids.invisibility) or "invisibility")
	local footprintId = ((HS.abilities and HS.abilities.ids and HS.abilities.ids.footprintTrail) or "footprint_trail")
	local mimicDef = abilityConfig(ctx, mimicId)
	local mimicCooldownSeconds = (AC and AC.cooldownFor and AC.cooldownFor(st.settings, mimicDef))
		or math.max(0, tonumber(mimicDef and mimicDef.cooldownSeconds) or 0)
	local mimicState = p.abilities and p.abilities[mimicId] or nil
	local function breakMimicByAbility()
		if abilityId == mimicId then
			return
		end
		if type(mimicState) ~= "table" then
			return
		end
		local armedUntil = tonumber(mimicState.armedUntil) or 0
		if armedUntil > now then
			mimicState.armedUntil = 0
			if mimicCooldownSeconds > 0 then
				mimicState.readyAt = math.max(tonumber(mimicState.readyAt) or 0, now + mimicCooldownSeconds)
			end
		end
	end

	local cooldownSeconds = (AC and AC.cooldownFor and AC.cooldownFor(st.settings, def))
		or math.max(0, tonumber(def.cooldownSeconds) or 0)
	if eventName == "use" then
		if now < (tonumber(ab.readyAt) or 0) then
			return events
		end
			if abilityId == superjumpId then
				local armSeconds = tonumber(def.cfg and def.cfg.armSeconds) or 6.0
				if (tonumber(ab.armedUntil) or 0) > now then
					return events
				end
				breakMimicByAbility()
				ab.armedUntil = now + armSeconds
				ab.readyAt = now + cooldownSeconds
				events[#events + 1] = {
					type = E.SRV_ABILITY_EXECUTE,
					payload = {
						playerId = env.playerId,
						abilityId = abilityId,
						event = eventName,
					},
				}
			elseif abilityId == mimicId then
				if (tonumber(ab.armedUntil) or 0) > now then
					return events
				end
				local bodyId = math.floor(tonumber(payload.mimicBodyId) or 0)
				if bodyId <= 0 then
					local key = mimicToastKey(payload.mimicReason)
					events[#events + 1] = E.clientToast({ key = key }, 1.6, nil, env.playerId)
					return events
				end
				local durationSeconds = math.max(1.0, tonumber(def.cfg and def.cfg.durationSeconds) or 10.0)
				ab.readyAt = now
				ab.armedUntil = now + durationSeconds
				events[#events + 1] = {
				type = E.SRV_ABILITY_EXECUTE,
				payload = {
					playerId = env.playerId,
					abilityId = abilityId,
					event = eventName,
					mimicBodyId = bodyId,
					mimicReason = tostring(payload.mimicReason or ""),
				},
			}
		elseif abilityId == invisibilityId then
			if (tonumber(ab.armedUntil) or 0) > now then
				return events
			end
			local durationSeconds = math.max(1.0, tonumber(def.cfg and def.cfg.durationSeconds) or 4.0)
			breakMimicByAbility()
			ab.armedUntil = now + durationSeconds
			ab.readyAt = now + cooldownSeconds
			events[#events + 1] = {
				type = E.SRV_ABILITY_EXECUTE,
				payload = {
					playerId = env.playerId,
					abilityId = abilityId,
					event = eventName,
				},
			}
		elseif abilityId == footprintId then
			local scanDuration = math.max(1.0, tonumber(def.cfg and def.cfg.scanDurationSeconds) or 6.0)
			breakMimicByAbility()
			ab.armedUntil = now + scanDuration
			ab.readyAt = now + cooldownSeconds
			events[#events + 1] = {
				type = E.SRV_ABILITY_EXECUTE,
				payload = {
					playerId = env.playerId,
					abilityId = abilityId,
					event = eventName,
				},
			}
		else
			breakMimicByAbility()
			ab.readyAt = now + cooldownSeconds
			events[#events + 1] = {
				type = E.SRV_ABILITY_EXECUTE,
				payload = {
					playerId = env.playerId,
					abilityId = abilityId,
					event = eventName,
				},
			}
		end
	elseif eventName == "trigger" then
		if abilityId ~= superjumpId then
			return events
		end
		if now >= (tonumber(ab.armedUntil) or 0) then
			return events
		end
		breakMimicByAbility()
		ab.armedUntil = 0
		events[#events + 1] = {
			type = E.SRV_ABILITY_EXECUTE,
			payload = {
				playerId = env.playerId,
				abilityId = abilityId,
				event = eventName,
			},
		}
	end

	return events
end

--- @summary Apply a command envelope to the game state, producing a new state and events.
--- @param state table The current game state
--- @param envelope table The validated command envelope
--- @param ctx table|nil The reducer context with now timestamp, abilityDefs, and playerNames
--- @return table The new game state after applying the command
--- @return table An array of events produced by the command
function C.reduce(state, envelope, ctx)
	local st = M.clone(state or {})
	local events = {}
	local T = HS.contracts and HS.contracts.commandTypes
	if not T or type(envelope) ~= "table" then
		return st, events
	end

	local ctype = tostring(envelope.type or "")
	local payload = type(envelope.payload) == "table" and envelope.payload or {}
	local playerId = tonumber(envelope.playerId) or 0
	local now = tonumber(ctx and ctx.now) or 0

	if ctype == T.TEAM_JOIN then
		if st.phase ~= HS.const.PHASE_SETUP then
			return st, events
		end
		if tostring(st.setupState or "waiting") == "locked" then
			return st, events
		end
		local teamId = M.clampTeamId(payload.teamId)
		local p = M.ensurePlayer(st, playerId)
		if not p then
			return st, events
		end
		if not I.teamJoinAllowed(st, playerId, teamId) then
			events[#events + 1] = E.clientToast({ key = "hs.toast.teamImbalance" }, 1.4, nil, playerId)
			return st, events
		end
		p.team = teamId
		if teamId == HS.const.TEAM_SEEKERS or teamId == HS.const.TEAM_HIDERS then
			p.baseTeam = teamId
		else
			p.baseTeam = 0
		end
		p.ready = false
		p.out = false
		p.late = false
		return st, events
	end

	if ctype == T.START_MATCH then
		if st.phase ~= HS.const.PHASE_SETUP then
			return st, events
		end
		local setupState = tostring(st.setupState or "waiting")
		if setupState == "countdown" or setupState == "locked" then
			return st, events
		end
		local incoming = type(payload.settings) == "table" and payload.settings or {}
		if type(incoming) == "table" then
			local normalize = HS.settings and HS.settings.normalize
			if normalize then
				st.settings = normalize(incoming, st.settings)
			else
				st.settings = M.clone(incoming)
			end
		end

		if #M.sortedPlayerIds(st) < 2 then
			events[#events + 1] = E.clientToast({ key = "hs.toast.needPlayersPerTeam" }, 1.8, nil, playerId)
			return st, events
		end

		st.setupState = "countdown"
		st.setupEndsAt = now + (HS.const.SETUP_COUNTDOWN_SECONDS or 3.0)
		return st, events
	end

	if ctype == T.REQUEST_TAG then
		if st.phase ~= HS.const.PHASE_SEEKING then
			return st, events
		end
		if not (st.settings and st.settings.taggingEnabled == true) then
			events[#events + 1] = E.clientToast({ key = "hs.toast.taggingOffEliminate" }, 1.4, nil, playerId)
			return st, events
		end
		local seeker = M.ensurePlayer(st, playerId)
		if not seeker or seeker.team ~= HS.const.TEAM_SEEKERS or seeker.out == true then
			return st, events
		end
		local targetId = tonumber(payload.targetId) or 0
		local hp = st.players[targetId]
		if not hp or hp.team ~= HS.const.TEAM_HIDERS or hp.out == true then
			events[#events + 1] = E.clientToast({ key = "hs.toast.noHiderInRange" }, 0.75, nil, playerId)
			return st, events
		end
		appendAll(events, applyTagOutcome(st, playerId, targetId, "tag", ctx))
		return st, events
	end

	if ctype == T.UPDATE_LOADOUT then
		if type(payload.loadout) == "table" then
			st.settings = st.settings or {}
			st.settings.loadout = M.clone(payload.loadout)
			if HS.log and HS.log.info then
				local lo = st.settings.loadout
				HS.log.info("loadout config received by server", {
					enabled = lo.enabled,
					tools = type(lo.tools) == "table" and #lo.tools or 0,
					from = playerId,
				})
			end
		end
		return st, events
	end

	if ctype == T.UPDATE_ABILITIES_CONFIG then
		if type(payload.abilitiesConfig) == "table" then
			st.settings = st.settings or {}
			local AC = HS.abilities_config
			local normalized = (AC and AC.normalize and AC.normalize(payload.abilitiesConfig)) or M.clone(payload.abilitiesConfig)
			st.settings.abilitiesConfig = M.clone(normalized)
			if HS.log and HS.log.info then
				HS.log.info("abilities config received by server", {
					from = playerId,
				})
			end
		end
		return st, events
	end

	if ctype == T.TIME_SYNC then
		events[#events + 1] = E.clientTimeSync(playerId, payload.seq, now, payload.clientSentAt)
		return st, events
	end

	if ctype == T.ABILITY then
		appendAll(events, handleAbility(st, envelope, ctx))
		return st, events
	end

	if ctype == T.TAUNT then
		if st.phase ~= HS.const.PHASE_HIDING and st.phase ~= HS.const.PHASE_SEEKING then
			return st, events
		end
		local p = M.ensurePlayer(st, playerId)
		if not p or p.out == true or p.team ~= HS.const.TEAM_HIDERS then
			return st, events
		end
		if now < (tonumber(p.tauntReadyAt) or 0) then
			return st, events
		end
		local cd = tonumber(HS.const and HS.const.TAUNT_COOLDOWN_SECONDS) or 5.0
		p.tauntReadyAt = now + cd
		p.lastAutoTauntAt = now
		p.stats.taunts = (tonumber(p.stats.taunts) or 0) + 1
		local variant = ((playerId * 7 + p.stats.taunts * 13 + (tonumber(st.round) or 0) * 5) % 4) + 1
		events[#events + 1] = {
			type = E.SRV_TAUNT_EXECUTE,
			payload = {
				playerId = playerId,
				variant = variant,
				auto = false,
			},
		}
		return st, events
	end

	if ctype == T.APPLY_PRESET then
		local presetId = tostring(payload.presetId or "")
		if presetId ~= "" and HS.presets and HS.presets.buildSettings then
			local nextSettings, preset = HS.presets.buildSettings(presetId, st.settings)
			if type(nextSettings) == "table" and type(preset) == "table" then
				st.settings = nextSettings
				events[#events + 1] = E.clientToast(
					{ key = "hs.toast.presetApplied", params = { name = tostring(preset.nameKey or preset.id) } },
					2.0,
					nil,
					0
				)
			end
		end
		return st, events
	end

	if ctype == "__roster_sync" then
		local added = type(payload.added) == "table" and payload.added or {}
		local removed = type(payload.removed) == "table" and payload.removed or {}
		for i = 1, #added do
			local pid = tonumber(added[i]) or 0
			if pid > 0 then
				local p = M.ensurePlayer(st, pid)
				if p and st.phase ~= HS.const.PHASE_SETUP then
					p.team = 0
					p.baseTeam = 0
					p.out = true
					p.late = true
					events[#events + 1] = {
						type = E.SRV_PLAYER_TO_SPECTATOR,
						payload = { playerId = pid },
					}
					events[#events + 1] = E.clientToast({ key = "hs.toast.lateJoin" }, 2.4, nil, pid)
				elseif p and st.phase == HS.const.PHASE_SETUP then
					events[#events + 1] = E.clientToast({ key = "hs.toast.welcome" }, 2.0, nil, pid)
				end
			end
		end
		for i = 1, #removed do
			local pid = tonumber(removed[i]) or 0
			if pid > 0 then
				st.players[pid] = nil
			end
		end
		return st, events
	end

	return st, events
end
