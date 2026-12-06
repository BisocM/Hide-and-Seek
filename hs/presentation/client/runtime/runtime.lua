HS = HS or {}
HS.presentation = HS.presentation or {}
HS.presentation.client = HS.presentation.client or {}
HS.presentation.client.runtime = HS.presentation.client.runtime or {}

local P = HS.presentation.client.runtime

P._vfx = P._vfx or {}

--- @return number The current timestamp
local function now()
	if HS.util and HS.util.time and HS.util.time.now then
		return HS.util.time.now()
	end
	return (HS.engine and HS.engine.now and HS.engine.now()) or 0
end

--- @param q table The queue array to trim
--- @param maxN number The maximum allowed queue length
--- @return nil
local function trimQueue(q, maxN)
	while #q > maxN do
		table.remove(q, 1)
	end
end

--- @param message string|table The message key, table with key field, or plain string
--- @param params table|nil Optional parameters for localization
--- @return string The resolved display text
local function resolveMessage(message, params)
	if type(message) == "table" and message.key and HS.t then
		return HS.t(message.key, params or message.params)
	end
	if type(message) == "string" and string.sub(message, 1, 3) == "hs." and HS.t then
		return HS.t(message, params)
	end
	return tostring(message or "")
end

--- @param t table The array to clear
--- @return nil
local function clearArray(t)
	if HS.util and HS.util.table and HS.util.table.clearArray then
		HS.util.table.clearArray(t)
		return
	end
	for i = #t, 1, -1 do
		t[i] = nil
	end
end

--- @param teamId number The team identifier
--- @return string The localized team name
local function teamName(teamId)
	if HS.select and HS.select.teamNameKey and HS.t then
		return HS.t(HS.select.teamNameKey(teamId))
	end
	if teamId == HS.const.TEAM_SEEKERS then return "Seekers" end
	if teamId == HS.const.TEAM_HIDERS then return "Hiders" end
	return "Team"
end

--- @param teamId number The team identifier
--- @return table The RGBA color table for the team
local function teamColor(teamId)
	if teamId == HS.const.TEAM_SEEKERS and type(COLOR_TEAM_2) == "table" then
		return { COLOR_TEAM_2[1] or 0.8, COLOR_TEAM_2[2] or 0.25, COLOR_TEAM_2[3] or 0.2, COLOR_TEAM_2[4] or 1 }
	end
	if teamId == HS.const.TEAM_HIDERS and type(COLOR_TEAM_1) == "table" then
		return { COLOR_TEAM_1[1] or 0.2, COLOR_TEAM_1[2] or 0.55, COLOR_TEAM_1[3] or 0.8, COLOR_TEAM_1[4] or 1 }
	end
	if HS.engine and HS.engine.teamColor then
		local c = HS.engine.teamColor(teamId)
		if type(c) == "table" then
			return { c[1] or 1, c[2] or 1, c[3] or 1 }
		end
	end
	if teamId == HS.const.TEAM_SEEKERS then return { 0.8, 0.25, 0.2, 1 } end
	if teamId == HS.const.TEAM_HIDERS then return { 0.2, 0.55, 0.8, 1 } end
	return { 1, 1, 1 }
end

--- @param map table A map with numeric keys representing player IDs
--- @return table Sorted array of player IDs
local function sortedIdsFromMap(map)
	local ids = {}
	if type(map) ~= "table" then return ids end
	for pid in pairs(map) do
		local n = tonumber(pid)
		if n and n > 0 then
			ids[#ids + 1] = n
		end
	end
	table.sort(ids)
	return ids
end

--- @param vm table The match view model
--- @return nil
local function syncSetupUiState(vm)
	if type(vm) ~= "table" then
		return
	end

	local inSetup = tostring(vm.phase or "") == HS.const.PHASE_SETUP
	local setupState = tostring(vm.uiHints and vm.uiHints.setupState or "waiting")
	if type(_hud) == "table" then
		_hud.gameIsSetup = (not inSetup) or setupState == "countdown" or setupState == "locked" or setupState == "done"
	end

	client._teamUiState = client._teamUiState or {
		teams = {},
		state = _WAITING or 1,
		maxDiff = 1,
	}
	local ts = client._teamUiState
	ts.teams = ts.teams or {}

	for i = 1, 2 do
		ts.teams[i] = ts.teams[i] or { name = "", color = { 1, 1, 1 }, players = {} }
		ts.teams[i].name = teamName(i)
		ts.teams[i].color = teamColor(i)
		ts.teams[i].players = ts.teams[i].players or {}
		clearArray(ts.teams[i].players)
	end

	ts.maxDiff = math.max(0, tonumber(vm.settings and vm.settings.maxTeamDiff) or 1)
	if inSetup then
		if setupState == "countdown" then
			ts.state = _COUNTDOWN or 2
		elseif setupState == "locked" then
			ts.state = _LOCKED or 3
		elseif setupState == "done" then
			ts.state = _DONE or 4
		else
			ts.state = _WAITING or 1
		end
	else
		ts.state = _DONE or 4
	end

	local teamOf = vm.teamOf or {}
	for _, pid in ipairs(sortedIdsFromMap(teamOf)) do
		local teamId = tonumber(teamOf[pid]) or 0
		if teamId == 1 or teamId == 2 then
			local players = ts.teams[teamId].players
			players[#players + 1] = pid
		end
	end
end

--- @summary Initialize the client-side presentation runtime and all sub-controllers.
--- @return nil
function P.init()
	P._vfx = {}
	if type(hudInit) == "function" then
		hudInit(false)
	end
	if HS.cli and HS.cli.abilities and HS.cli.abilities.init then
		HS.cli.abilities.init()
	end
	if HS.cli and HS.cli.admin_menu and HS.cli.admin_menu.init then
		HS.cli.admin_menu.init()
	end
	if HS.cli and HS.cli.spectate and HS.cli.spectate.init then
		HS.cli.spectate.init()
	end
	if HS.cli and HS.cli.toast and HS.cli.toast.init then
		HS.cli.toast.init()
	end
	if HS.cli and HS.cli.feed and HS.cli.feed.init then
		HS.cli.feed.init()
	end
	if HS.cli and HS.cli.smoke and HS.cli.smoke.reset then
		HS.cli.smoke.reset()
	end
	if HS.cli and HS.cli.footprints and HS.cli.footprints.reset then
		HS.cli.footprints.reset()
	end
	P._lastRound = 0
end

--- @summary Clean up client-side overrides and presentation state when unloading the gamemode.
--- @return nil
function P.destroy()
	P._vfx = {}
	if type(SetBool) == "function" then
		SetBool("game.disablemap", false)
		SetBool("game.disablepause", false)
	end
	if type(_hud) == "table" then
		_hud.bannerQueue = {}
		if type(_hud.settings) == "table" then
			_hud.settings.visible = false
			_hud.settings.animation = 0.0
		end
	end
	if HS.cli and HS.cli.mimic and HS.cli.mimic.cleanup then
		HS.cli.mimic.cleanup()
	end
	if HS.cli and HS.cli.admin_menu and HS.cli.admin_menu.init then
		HS.cli.admin_menu.init()
	end
	if HS.cli and HS.cli.smoke and HS.cli.smoke.reset then
		HS.cli.smoke.reset()
	end
	if HS.cli and HS.cli.footprints and HS.cli.footprints.reset then
		HS.cli.footprints.reset()
	end
end

--- @summary Process all client-side tick logic including controllers, HUD, and VFX cleanup.
--- @param dt number Delta time since last tick
--- @param ctx table The tick context
--- @return nil
function P.tick(dt, ctx)
	local sh = HS.select and HS.select.shared and HS.select.shared() or nil
	local vm = sh and HS.select and HS.select.matchVm and HS.select.matchVm(ctx, sh) or nil
	if vm then
		syncSetupUiState(vm)

		local curRound = tonumber(vm.round) or 0
		if curRound ~= (tonumber(P._lastRound) or 0) or vm.phase == HS.const.PHASE_SETUP then
			P._lastRound = curRound
			if HS.cli and HS.cli.smoke and HS.cli.smoke.reset then
				HS.cli.smoke.reset()
			end
			if HS.cli and HS.cli.footprints and HS.cli.footprints.reset then
				HS.cli.footprints.reset()
			end
		end

		-- Disable Teardown's Tab map during setup, round intermission (forced scoreboard),
		-- admin menu, or active play whenever the "Disable map" setting is enabled.
		local inPlay = vm.phase == HS.const.PHASE_HIDING or vm.phase == HS.const.PHASE_SEEKING
		local adminOpen = HS.cli and HS.cli.admin_menu and HS.cli.admin_menu.isOpen and HS.cli.admin_menu.isOpen() == true
		local mapOff = (not inPlay)
			or adminOpen
			or (vm.settings and vm.settings.mapDisabled == true)
		SetBool("game.disablemap", mapOff == true)

		if HS.cli and HS.cli.spectate and HS.cli.spectate.tick then
			HS.cli.spectate.tick(dt, ctx, vm)
		end
		if HS.cli and HS.cli.spectate and HS.cli.spectate.applyCamera then
			HS.cli.spectate.applyCamera(ctx, vm)
		end
		if HS.cli and HS.cli.abilities and HS.cli.abilities.tick then
			HS.cli.abilities.tick(dt, ctx, vm)
		end
		if HS.cli and HS.cli.footprints and HS.cli.footprints.tick then
			HS.cli.footprints.tick(dt)
		end
		if HS.cli and HS.cli.admin_menu and HS.cli.admin_menu.tick then
			HS.cli.admin_menu.tick(dt, ctx, vm)
		end
	end
	if type(hudTick) == "function" then
		hudTick(tonumber(dt) or 0)
	end
	if HS.cli and HS.cli.toast and HS.cli.toast.tick then
		HS.cli.toast.tick(tonumber(dt) or 0)
	end
	if HS.cli and HS.cli.feed and HS.cli.feed.tick then
		HS.cli.feed.tick(tonumber(dt) or 0)
	end

	local t = now()
	for i = #P._vfx, 1, -1 do
		if t >= (tonumber(P._vfx[i].untilAt) or 0) then
			table.remove(P._vfx, i)
		end
	end
end

--- @summary Draw all client-side UI including HUD, admin menu, feed, toast, and VFX particles.
--- @param ctx table The draw context
--- @return nil
function P.draw(ctx)
	local sh = HS.select and HS.select.shared and HS.select.shared() or nil
	local vm = sh and HS.select and HS.select.matchVm and HS.select.matchVm(ctx, sh) or nil
	if not vm then return end

	syncSetupUiState(vm)

	local dt = tonumber(ctx and ctx.dt) or 0
	if tostring(vm.phase or "") == HS.const.PHASE_SETUP then
		if HS.cli and HS.cli.pregame and HS.cli.pregame.draw then
			HS.cli.pregame.draw(dt, ctx, vm)
		end
	else
		if HS.cli and HS.cli.drawInGame then
			HS.cli.drawInGame(dt, ctx, vm)
		end
		if HS.cli and HS.cli.abilities and HS.cli.abilities.draw then
			HS.cli.abilities.draw(ctx, vm)
		end
		if HS.cli and HS.cli.footprints and HS.cli.footprints.drawOverlay then
			HS.cli.footprints.drawOverlay()
		end
	end

	if HS.cli and HS.cli.scoreboard and HS.cli.scoreboard.draw then
		HS.cli.scoreboard.draw(ctx, vm)
	end
	if HS.cli and HS.cli.admin_menu and HS.cli.admin_menu.draw then
		HS.cli.admin_menu.draw(dt, ctx, vm)
	end
	if type(hudDrawBanner) == "function" then
		hudDrawBanner(dt)
	end
	if HS.cli and HS.cli.feed and HS.cli.feed.draw then
		HS.cli.feed.draw()
	end
	if HS.cli and HS.cli.toast and HS.cli.toast.draw then
		HS.cli.toast.draw()
	end

	for i = 1, #P._vfx do
		local v = P._vfx[i]
		if type(v.pos) == "table" then
			ParticleReset()
			ParticleType("plain")
			ParticleRadius(0.12, 0.02, "easeout")
			ParticleAlpha(0.8, 0)
			ParticleEmissive(2.8, 0)
			ParticleColor(0.6, 0.85, 1.0)
			SpawnParticle(v.pos, Vec(0, 1.5, 0), 0.35)
		end
	end
end

--- @summary Handle a toast notification event from the server.
--- @param message string|table The toast message or localization key
--- @param seconds number|nil The display duration in seconds
--- @param params table|nil Optional localization parameters
--- @return nil
function client.hs_toast(message, seconds, params)
	if HS.cli and HS.cli.toast and HS.cli.toast.show then
		HS.cli.toast.show(message, seconds, params)
	end
end

--- @summary Handle a victory event and display the winner banner.
--- @param winner string The winner identifier (seekers, hiders, or other)
--- @return nil
function client.hs_victory(winner)
	local text
	winner = tostring(winner or "")
	if winner == HS.const.WIN_SEEKERS then
		text = resolveMessage("hs.ui.victory.seekers")
	elseif winner == HS.const.WIN_HIDERS then
		text = resolveMessage("hs.ui.victory.hiders")
	else
		text = resolveMessage("hs.toast.roundOver")
	end
	if type(hudShowBanner) == "function" then
		local c = nil
		if winner == HS.const.WIN_SEEKERS then
			c = teamColor(HS.const.TEAM_SEEKERS)
		elseif winner == HS.const.WIN_HIDERS then
			c = teamColor(HS.const.TEAM_HIDERS)
		end
		hudShowBanner(text, c or { 0.2, 0.2, 0.2, 0.85 }, { 1, 1, 1, 1 })
	end
	if HS.cli and HS.cli.toast and HS.cli.toast.show then
		HS.cli.toast.show(text, 2.4)
	end
	-- Spawn celebratory firework bursts above surviving players of the winning team.
	if HS.cli and HS.cli.abilities and HS.cli.abilities.enqueueVfx then
		local winTeam = 0
		if winner == HS.const.WIN_SEEKERS then
			winTeam = HS.const.TEAM_SEEKERS
		elseif winner == HS.const.WIN_HIDERS then
			winTeam = HS.const.TEAM_HIDERS
		end
		if winTeam > 0 then
			local sh = HS.select and HS.select.shared and HS.select.shared() or nil
			local teamOf = sh and sh.players and sh.players.teamOf or {}
			local outOf = sh and sh.players and sh.players.outOf or {}
			local spawned = 0
			for _, pid in ipairs(sortedIdsFromMap(teamOf)) do
				if spawned < 4 and tonumber(teamOf[pid]) == winTeam and outOf[pid] ~= true
					and type(IsPlayerValid) == "function" and IsPlayerValid(pid)
				then
					local tr = GetPlayerTransform(pid)
					if type(tr) == "table" and type(tr.pos) == "table" then
						HS.cli.abilities.enqueueVfx("victory_burst", tr.pos, Vec(winTeam, 1, 0), tr.pos, pid)
						spawned = spawned + 1
					end
				end
			end
		end
	end
end

--- @summary Handle a feed event for a player elimination.
--- @param attackerId number The attacker player ID
--- @param victimId number The victim player ID
--- @param method string The elimination method
--- @param attackerName string The attacker display name
--- @param victimName string The victim display name
--- @param _cause string|nil The elimination cause (unused)
--- @return nil
function client.hs_feedCaught(attackerId, victimId, method, attackerName, victimName, _cause)
	if HS.cli and HS.cli.feed and HS.cli.feed.push then
		HS.cli.feed.push(attackerId, victimId, method, attackerName, victimName)
	end
end

--- @summary Handle an ability VFX event and enqueue visual effects.
--- @param abilityId string The ability identifier
--- @param x number The X world coordinate
--- @param y number The Y world coordinate
--- @param z number The Z world coordinate
--- @param _dx number The X direction component
--- @param _dy number The Y direction component
--- @param _dz number The Z direction component
--- @param _x2 number The secondary X coordinate
--- @param _y2 number The secondary Y coordinate
--- @param _z2 number The secondary Z coordinate
--- @param _sourcePlayerId number The player who triggered the ability
--- @return nil
function client.hs_abilityVfx(abilityId, x, y, z, _dx, _dy, _dz, _x2, _y2, _z2, _sourcePlayerId)
	local id = tostring(abilityId or "")
	if HS.cli and HS.cli.abilities and HS.cli.abilities.enqueueVfx then
		HS.cli.abilities.enqueueVfx(
			id,
			Vec(tonumber(x) or 0, tonumber(y) or 0, tonumber(z) or 0),
			Vec(tonumber(_dx) or 0, tonumber(_dy) or 0, tonumber(_dz) or 0),
			Vec(tonumber(_x2) or 0, tonumber(_y2) or 0, tonumber(_z2) or 0),
			tonumber(_sourcePlayerId) or 0
		)
	end
	local hasImpl = HS.cli and HS.cli.abilities and HS.cli.abilities.impl and HS.cli.abilities.impl[id] ~= nil
	if not hasImpl then
		P._vfx[#P._vfx + 1] = {
			abilityId = id,
			pos = Vec(tonumber(x) or 0, tonumber(y) or 0, tonumber(z) or 0),
			untilAt = now() + 0.12,
		}
		trimQueue(P._vfx, 18)
	end
end

--- @summary Handle a targeted footprint scan event delivered from the server.
--- @param points table|nil Array of footprint point samples
--- @param duration number|nil Scan display duration in seconds
--- @param maxAge number|nil Maximum footprint age in seconds
--- @return nil
function client.hs_footprintScan(points, duration, maxAge)
	if HS.cli and HS.cli.footprints and HS.cli.footprints.setScan then
		HS.cli.footprints.setScan(points, duration, maxAge)
	end
end
