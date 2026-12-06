--- Team selection UI — client-side only.
--- Server-side team logic lives in the domain reducers (command.lua / tick.lua).

#include "script/include/player.lua"

HS = HS or {}

--- @param key string The i18n key to translate
--- @param params table|nil Optional interpolation parameters
--- @return string The translated string or the key itself
local function hsT(key, params)
	if HS and HS.t then
		return HS.t(key, params)
	end
	return tostring(key)
end

--- @param text string|nil The text or i18n key to resolve
--- @param params table|nil Optional interpolation parameters
--- @return string The resolved text string
local function hsText(text, params)
	if type(text) == "string" and string.sub(text, 1, 3) == "hs." then
		return hsT(text, params)
	end
	return tostring(text or "")
end

--- @param teamId number The team ID to join, or 0 to leave
--- @return nil
local function requestTeamJoin(teamId)
	local localId = (HS.engine and HS.engine.localPlayerId and HS.engine.localPlayerId()) or GetLocalPlayer()
	if HS.app and HS.app.commands and HS.app.commands.teamJoin then
		HS.app.commands.teamJoin(teamId, localId)
	end
end

_WAITING = 1
_COUNTDOWN = 2
_LOCKED = 3
_DONE = 4

_teamState = { time = 0.0 }

local _spawnPos = nil

--- @summary Get a spawn point position to use as camera anchor.
--- @return table|nil A position vector inside the playable area, or nil
local function getSpawnPos()
	if _spawnPos then return _spawnPos end
	if type(FindLocations) ~= "function" or type(GetLocationTransform) ~= "function" then
		return nil
	end

	local tags = { "playerspawn", "teamspawn", "spectatorspawn" }
	for t = 1, #tags do
		local locs = FindLocations(tags[t], true)
		if type(locs) == "table" and #locs > 0 then
			local loc = locs[1]
			if type(IsHandleValid) ~= "function" or IsHandleValid(loc) then
				local tr = GetLocationTransform(loc)
				if type(tr) == "table" and type(tr.pos) == "table" then
					_spawnPos = tr.pos
					return _spawnPos
				end
			end
		end
	end
	return nil
end

client._teamState = { stateTime = 0.0, prevState = _WAITING }
client._teamUiState = client._teamUiState or { teams = {}, state = _WAITING, maxDiff = 1 }

--- @return table The client-local team selection UI state table
local function ensureClientTeamState()
	if type(client._teamUiState) ~= "table" then
		client._teamUiState = { teams = {}, state = _WAITING, maxDiff = 1 }
	end
	local st = client._teamUiState
	st.teams = type(st.teams) == "table" and st.teams or {}
	for i = 1, 2 do
		st.teams[i] = type(st.teams[i]) == "table" and st.teams[i] or {}
		if st.teams[i].name == nil then
			st.teams[i].name = (i == 1) and "hs.team.seekers" or "hs.team.hiders"
		end
		if type(st.teams[i].color) ~= "table" then
			if i == 1 then
				st.teams[i].color = { 0.8, 0.25, 0.2, 1 }
			else
				st.teams[i].color = { 0.2, 0.55, 0.8, 1 }
			end
		end
		st.teams[i].players = type(st.teams[i].players) == "table" and st.teams[i].players or {}
	end
	if st.state == nil then st.state = _WAITING end
	if st.maxDiff == nil then st.maxDiff = 1 end
	return st
end

--- @summary Get the configured color for a team.
--- @param teamId number The team ID
--- @return table RGBA color table for the team
function teamsGetColor(teamId)
	local st = ensureClientTeamState()
	if not st or st.teams[teamId] == nil then
		return _teamsGetDefaultColor(teamId)
	end
	return st.teams[teamId].color
end

--- @summary Get the team ID of a specific player.
--- @param playerId number The player ID to look up
--- @return number The team ID, or 0 if unassigned
function teamsGetTeamId(playerId)
	local st = ensureClientTeamState()
	if not st then return 0 end
	for i = 1, #st.teams do
		for p = 1, #st.teams[i].players do
			if st.teams[i].players[p] == playerId then
				return i
			end
		end
	end
	return 0
end

--- @summary Render the team selection screen UI.
--- @param dt number Delta time since last frame
--- @return nil
function teamsDraw(dt)
	local st = ensureClientTeamState()
	if not st then return end
	if st.state == _DONE then return end

	client._teamState.stateTime = client._teamState.stateTime + dt

	if client._teamState.prevState ~= st.state then
		client._teamState.prevState = st.state
		client._teamState.stateTime = 0.0
	end

	_teamState.time = _teamState.time + dt

	local sp = getSpawnPos()
	if sp then
		local angle = _teamState.time * 0.025
		local camPos = Vec(sp[1], sp[2] + 1.7, sp[3])
		local lookAt = Vec(
			sp[1] + math.sin(angle) * 10,
			sp[2] + 1.2,
			sp[3] + math.cos(angle) * 10
		)
		SetCameraTransform(Transform(camPos, QuatLookAt(camPos, lookAt)))
	else
		local cam = VecScale(Vec(math.sin(_teamState.time * 0.025), 1.0, math.cos(_teamState.time * 0.025)), 50.0)
		SetCameraTransform(Transform(cam, QuatLookAt(cam, Vec())))
	end
	SetCameraDof(0, 0)

	UiMakeInteractive()
	SetBool("game.disablemap", true)

	local teamCount = #st.teams

	local teamBoxWidth = 292
	local teamBoxHeight = 376

	local width = 10 + teamBoxWidth * teamCount + 10 * (teamCount - 1) + 10
	local height = 432

	UiPush()
		UiAlign("left top")
		UiTranslate(UiCenter() - width / 2, UiMiddle() - height / 2)
		uiDrawPanel(width, height, 16)

		UiTranslate(0, 10)

		UiPush()
			UiTranslate(width / 2, 0)
			UiColor(COLOR_WHITE)
			UiFont("bold.ttf", 32 * 1.23)
			UiAlign("center top")
			UiText(hsT("hs.ui.teams.title"))
		UiPop()

		UiTranslate(0, 36)

		UiPush()
		UiTranslate(10, 0)
		for i = 1, teamCount do
			_teamsDrawTeamBox(i, teamBoxWidth, teamBoxHeight)
			UiTranslate(teamBoxWidth + 10, 0)
		end
		UiPop()
	UiPop()

	UiPush()

	local hintY = math.max(80, UiMiddle() - height * 0.5 - 48)
	UiTranslate(UiCenter(), hintY)
	if st.state >= _LOCKED then
		uiDrawTextPanel(hsT("hs.ui.teams.starting"), 1)
	elseif st.state >= _COUNTDOWN then
		local text = hsT("hs.ui.teams.lockingIn")

		if teamsGetTeamId(GetLocalPlayer()) == 0 then
			text = hsT("hs.ui.teams.autoAssigningIn")
		end

		local countdownDuration = (HS.const and HS.const.SETUP_COUNTDOWN_SECONDS) or 3.0
		local remaining = clamp(math.ceil(countdownDuration - client._teamState.stateTime), 0.0, countdownDuration)
		uiDrawTextPanel(text .. " " .. remaining, 1)
	end

	UiPop()
end


--- @param playerId number The player ID to test
--- @param teamId number The target team ID
--- @return boolean True if adding the player would exceed the max team size difference
function _teamsWouldExceedMaxDiff(playerId, teamId)
	local st = ensureClientTeamState()
	local maxDiff = st.maxDiff
	if maxDiff == nil then return false end
	if teamId == 0 then return false end

	local teamCount = #st.teams
	if teamCount <= 1 then return false end

	local counts = {}
	local assigned = 0
	for t = 1, teamCount do
		counts[t] = #st.teams[t].players
		assigned = assigned + (counts[t] or 0)
	end

	local currentTeam = teamsGetTeamId(playerId)
	if currentTeam > 0 then
		counts[currentTeam] = math.max(0, (counts[currentTeam] or 0) - 1)
		assigned = math.max(0, assigned - 1)
	end
	if teamId > 0 then
		counts[teamId] = (counts[teamId] or 0) + 1
		assigned = assigned + 1
	end

	local totalPlayers = 0
	for _p in Players() do
		totalPlayers = totalPlayers + 1
	end
	-- With odd player counts and maxDiff == 0, allow a difference of 1 so everyone can join.
	local effectiveMaxDiff = math.max(maxDiff, totalPlayers % 2)

	local minCount = 999999
	local maxCount = -999999
	for t = 1, teamCount do
		minCount = math.min(minCount, counts[t] or 0)
		maxCount = math.max(maxCount, counts[t] or 0)
	end

	local diff = (maxCount - minCount)
	if diff <= effectiveMaxDiff then
		return false
	end

	local unassigned = math.max(0, totalPlayers - assigned)

	local targetMin = maxCount - effectiveMaxDiff
	local required = 0
	for t = 1, teamCount do
		local need = targetMin - (counts[t] or 0)
		if need > 0 then
			required = required + need
		end
	end

	return required > unassigned
end

--- @param teamId number The team ID to draw
--- @param width number Box width in pixels
--- @param height number Box height in pixels
--- @return nil
function _teamsDrawTeamBox(teamId, width, height)
	local st = ensureClientTeamState()
	UiPush()

		local players = st.teams[teamId].players

		local teamName = hsText(st.teams[teamId].name)
		local color = st.teams[teamId].color
		local bgCol = color

		UiColor(bgCol[1], bgCol[2], bgCol[3])
		UiRoundedRectOutline(width, height, 12, 4)

		UiTranslate(8, 8)
		UiRoundedRect(width - 2 * 8, 36, 4)

		UiFont("bold.ttf", 32)
		UiColor(COLOR_WHITE)
		UiPush()
			UiTranslate((width - 2 * 8) / 2, 18)
			UiAlign("center middle")
			UiText(teamName)
		UiPop()

		UiTranslate(0, 36 + 4)

		UiAlign("left middle")

		UiTranslate(0, 32 / 2)

		for i = 1, #players do

			UiPush()

			local isLocalPlayer = players[i] == GetLocalPlayer()

			if isLocalPlayer then
				UiColor(1, 1, 1, 0.2)
			else
				UiColor(1, 1, 1, 0.1)
			end

			UiRoundedRect(width - 2 * 8, 32, 4)

			UiPush()
			UiTranslate(0, -32 / 2)
			uiDrawPlayerRow(players[i], 32, width - 2 * 8, bgCol)
			UiPop()

			UiPop()

			UiTranslate(0, 32 + 2)
		end

		for i = 1, 8 - #players do
			UiColor(1, 1, 1, 0.1)
			UiRoundedRect(width - 2 * 8, 32, 4)
			UiTranslate(0, 32 + 2)
		end

		UiTranslate(0, 10)

		UiFont(FONT_BOLD, FONT_SIZE_20)

		local team = teamsGetTeamId(GetLocalPlayer())
		if team == teamId then
			if uiDrawSecondaryButton(hsT("hs.ui.teams.leave"), width - 2 * 8, st.state and st.state >= _LOCKED) then
				requestTeamJoin(0)
			end
		else
			local locked = st.state and st.state >= _LOCKED
			local tooImbalanced = _teamsWouldExceedMaxDiff(GetLocalPlayer(), teamId)

			if uiDrawSecondaryButton(hsT("hs.ui.teams.join"), width - 2 * 8, locked or tooImbalanced) then
				requestTeamJoin(teamId)
			end
		end
	UiPop()
end

--- @param teamIndex number The team index
--- @return table RGBA color table for the team
function _teamsGetDefaultColor(teamIndex)
	if teamIndex == 1 then
		return COLOR_TEAM_2
	elseif teamIndex == 2 then
		return COLOR_TEAM_1
	elseif teamIndex == 3 then
		return COLOR_TEAM_3
	elseif teamIndex == 4 then
		return COLOR_TEAM_4
	end

	return COLOR_WHITE
end
