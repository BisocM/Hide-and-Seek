HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.scoreboard = HS.cli.scoreboard or {}

local SB = HS.cli.scoreboard

--- @param teamId number Team identifier
--- @return table RGBA color table
local function teamColor(teamId)
	if HS.engine and HS.engine.teamColor then
		return HS.engine.teamColor(teamId)
	end
	if teamId == HS.const.TEAM_SEEKERS then return { 0.85, 0.28, 0.22, 1 } end
	if teamId == HS.const.TEAM_HIDERS then return { 0.25, 0.58, 0.88, 1 } end
	return { 0.75, 0.75, 0.75, 1 }
end

--- @summary Check whether the scoreboard overlay should be visible on the current frame.
--- @param vm table|nil The match view model
--- @return boolean True if the scoreboard should be rendered this frame
function SB.isVisible(vm)
	if type(vm) ~= "table" or not vm.ready then return false end
	local phase = tostring(vm.phase or "")
	if phase == HS.const.PHASE_SETUP then return false end
	if HS.cli and HS.cli.admin_menu and HS.cli.admin_menu.isOpen and HS.cli.admin_menu.isOpen() then
		return false
	end
	if HS.input and HS.input.keyDown and HS.input.keyDown("scoreboard") then
		return true
	end
	if phase == HS.const.PHASE_INTERMISSION then
		local total = tonumber(vm.settings and vm.settings.intermissionSeconds) or 10
		local left = tonumber(vm.timeLeft) or 0
		local elapsed = total - left
		if total <= 4.0 or elapsed >= 2.0 then
			return true
		end
	end
	return false
end

--- @summary Build sorted Seeker, Hider, and Spectator scoreboard rows from the current view model.
--- @param vm table Match view model
--- @return table seekers Sorted seeker row entries
--- @return table hiders Sorted hider row entries
--- @return table spectators Sorted spectator row entries
function SB.collectRows(vm)
	local teamOf = type(vm.teamOf) == "table" and vm.teamOf or {}
	local baseTeamOf = type(vm.baseTeamOf) == "table" and vm.baseTeamOf or {}
	local outOf = type(vm.outOf) == "table" and vm.outOf or {}
	local statsOf = type(vm.statsOf) == "table" and vm.statsOf or {}
	local localId = tonumber(vm.me and vm.me.id) or 0
	local isIntermission = tostring(vm.phase or "") == HS.const.PHASE_INTERMISSION

	local seekers = {}
	local hiders = {}
	local spectators = {}

	local ids = {}
	for pid in pairs(teamOf) do
		local n = tonumber(pid)
		if n and n > 0 then
			ids[#ids + 1] = n
		end
	end
	table.sort(ids)

	for i = 1, #ids do
		local pid = ids[i]
		local liveTeam = tonumber(teamOf[pid]) or 0
		local baseTeam = tonumber(baseTeamOf[pid]) or 0
		local team = liveTeam
		local isOut = outOf[pid] == true
		-- On the end-of-round scoreboard, show players under the team they started
		-- the round on so hiders caught in Infection mode appear under Hiders (caught)
		-- instead of Seekers.
		if isIntermission and (baseTeam == HS.const.TEAM_SEEKERS or baseTeam == HS.const.TEAM_HIDERS) then
			team = baseTeam
			if baseTeam == HS.const.TEAM_HIDERS and liveTeam == HS.const.TEAM_SEEKERS then
				isOut = true
			end
		end
		local st = type(statsOf[pid]) == "table" and statsOf[pid] or {}
		local row = {
			id = pid,
			name = (HS.engine and HS.engine.playerName and HS.engine.playerName(pid)) or ("P" .. tostring(pid)),
			isLocal = (pid == localId),
			out = isOut,
			tags = tonumber(st.tags) or 0,
			kills = tonumber(st.kills) or 0,
			survivals = tonumber(st.survivals) or 0,
			taunts = tonumber(st.taunts) or 0,
		}
		if team == HS.const.TEAM_SEEKERS then
			seekers[#seekers + 1] = row
		elseif team == HS.const.TEAM_HIDERS then
			hiders[#hiders + 1] = row
		else
			spectators[#spectators + 1] = row
		end
	end

	table.sort(seekers, function(a, b)
		local sa = a.tags * 2 + a.kills * 2
		local sb = b.tags * 2 + b.kills * 2
		if sa ~= sb then return sa > sb end
		return a.id < b.id
	end)

	table.sort(hiders, function(a, b)
		local sa = a.survivals * 3 + a.kills * 2 + a.taunts
		local sb = b.survivals * 3 + b.kills * 2 + b.taunts
		if sa ~= sb then return sa > sb end
		return a.id < b.id
	end)

	return seekers, hiders, spectators
end

--- @param title string Team title
--- @param rows table Array of player rows
--- @param color table Team RGBA color
--- @param colW number Column width in pixels
--- @param maxRows number Maximum rows to draw
--- @return nil
local function drawTeamColumn(title, rows, color, colW, maxRows)
	local r = tonumber(color and color[1]) or 0.8
	local g = tonumber(color and color[2]) or 0.8
	local b = tonumber(color and color[3]) or 0.8

	local aliveCount = 0
	for i = 1, #rows do
		if not rows[i].out then
			aliveCount = aliveCount + 1
		end
	end

	-- Team header strip
	UiPush()
	UiAlign("left top")
	UiColor(r, g, b, 0.15)
	UiRoundedRect(colW, 38, 8)
	UiColor(0.03, 0.04, 0.06, 0.42)
	UiRoundedRect(colW, 38, 8)
	UiColor(r, g, b, 0.90)
	UiRoundedRect(5, 38, 3)

	UiPush()
	UiTranslate(16, 19)
	UiAlign("left middle")
	UiFont(FONT_BOLD, FONT_SIZE_22)
	UiColor(r, g, b, 1.0)
	UiTextShadow(0, 0, 0, 0.65, 1.5, 0.75)
	UiText(title)
	UiPop()

	UiPush()
	UiTranslate(colW - 14, 19)
	UiAlign("right middle")
	UiFont(FONT_MEDIUM, FONT_SIZE_18)
	UiColor(1, 1, 1, 0.80)
	UiText(tostring(aliveCount) .. "/" .. tostring(#rows))
	UiPop()

	UiTranslate(0, 44)

	-- Stat column layout
	local statW = 52
	local nameW = math.max(90, colW - statW * 4 - 16)
	local colOffsets = {
		nameW + 10 + statW * 0.5,
		nameW + 10 + statW * 1.5,
		nameW + 10 + statW * 2.5,
		nameW + 10 + statW * 3.5,
	}

	-- Column headers
	UiPush()
	UiFont("regular.ttf", FONT_SIZE_18)
	UiColor(1, 1, 1, 0.52)
	UiPush()
	UiTranslate(10, 0)
	UiText(HS.t("hs.ui.scoreboard.player"))
	UiPop()

	local headers = {
		HS.t("hs.ui.scoreboard.tags"),
		HS.t("hs.ui.scoreboard.kills"),
		HS.t("hs.ui.scoreboard.survivals"),
		HS.t("hs.ui.scoreboard.taunts"),
	}
	for c = 1, 4 do
		UiPush()
		UiAlign("center top")
		UiTranslate(colOffsets[c], 0)
		UiText(headers[c])
		UiPop()
	end
	UiPop()

	UiTranslate(0, 24)
	UiColor(1, 1, 1, 0.12)
	UiRect(colW, 1)
	UiTranslate(0, 6)

	local rowH = 34
	local drawN = math.min(#rows, maxRows)
	for i = 1, drawN do
		local row = rows[i]
		UiPush()
		if row.isLocal then
			UiColor(1.0, 0.88, 0.35, 0.15)
			UiRoundedRect(colW, rowH - 2, 6)
		elseif i % 2 == 0 then
			UiColor(1, 1, 1, 0.045)
			UiRoundedRect(colW, rowH - 2, 6)
		else
			UiColor(0, 0, 0, 0.18)
			UiRoundedRect(colW, rowH - 2, 6)
		end

		local alpha = row.out and 0.52 or 0.96
		UiPush()
		UiTranslate(10, rowH * 0.5 - 1)
		UiAlign("left middle")
		if row.isLocal then
			UiColor(COLOR_YELLOW[1], COLOR_YELLOW[2], COLOR_YELLOW[3], alpha)
		elseif row.out then
			UiColor(0.75, 0.75, 0.78, alpha)
		else
			UiColor(1, 1, 1, alpha)
		end
		local label = row.name
		if row.out then
			label = label .. " (" .. HS.t("hs.ui.scoreboard.out") .. ")"
		end
		if type(uiDrawTextEllipsis) == "function" then
			uiDrawTextEllipsis(label, FONT_MEDIUM, FONT_SIZE_18, math.max(40, nameW - 6), 1)
		else
			UiFont(FONT_MEDIUM, FONT_SIZE_18)
			UiText(label)
		end
		UiPop()

		local vals = { row.tags, row.kills, row.survivals, row.taunts }
		for c = 1, 4 do
			UiPush()
			UiAlign("center middle")
			UiTranslate(colOffsets[c], rowH * 0.5 - 1)
			UiFont(FONT_BOLD, FONT_SIZE_18)
			if vals[c] > 0 then
				UiColor(1, 1, 1, alpha)
			else
				UiColor(1, 1, 1, 0.35 * alpha)
			end
			UiText(tostring(vals[c]))
			UiPop()
		end
		UiPop()
		UiTranslate(0, rowH)
	end

	UiPop()
end

--- @summary Render the match scoreboard overlay when Tab is held or during round intermission.
--- @param _ctx table|nil The draw context (unused)
--- @param vm table|nil The match view model
--- @return nil
function SB.draw(_ctx, vm)
	if not SB.isVisible(vm) then return end
	if type(vm) == "table" and tostring(vm.phase or "") == HS.const.PHASE_INTERMISSION then
		SetBool("game.disablemap", true)
	end

	local seekers, hiders, spectators = SB.collectRows(vm)
	local maxTeamRows = math.max(1, math.max(#seekers, #hiders))
	local maxDisplayRows = math.min(10, maxTeamRows)

	local panelW = math.min(920, math.max(640, UiWidth() - 96))
	local headerH = 64
	local colHeadH = 74
	local rowsH = maxDisplayRows * 34
	local specH = (#spectators > 0) and 38 or 0
	local footerH = 34
	local pad = 24
	local panelH = math.min(UiHeight() - 180, pad * 2 + headerH + colHeadH + rowsH + specH + footerH)

	local seekerC = teamColor(HS.const.TEAM_SEEKERS)
	local hiderC = teamColor(HS.const.TEAM_HIDERS)

	-- Subtle dark backdrop scrim for comfortable contrast over bright skies/snow
	UiPush()
	UiAlign("left top")
	UiColor(0, 0, 0, 0.34)
	UiRect(UiWidth(), UiHeight())
	UiPop()

	UiPush()
	UiAlign("left top")
	local x = math.floor(UiCenter() - panelW * 0.5)
	local y = math.floor(UiMiddle() - panelH * 0.5 + 24)
	UiTranslate(x, y)

	-- Dark obsidian frosted glass surface (much easier on the eyes than bright white glass)
	UiPush()
	UiColor(0.04, 0.05, 0.08, 0.88)
	if type(UiBackgroundBlur) == "function" then
		UiBackgroundBlur(0.65)
	end
	UiRoundedRect(panelW, panelH, 16)
	UiColor(1, 1, 1, 0.12)
	UiRoundedRectOutline(panelW, panelH, 16, 2)
	UiPop()

	UiTranslate(pad, pad)
	local innerW = panelW - pad * 2

	-- Top Header
	UiPush()
	UiAlign("left middle")
	UiTranslate(0, 20)
	UiFont(FONT_BOLD, FONT_SIZE_30)
	UiColor(COLOR_WHITE)
	UiTextShadow(0, 0, 0, 0.7, 2.0, 0.75)
	UiText(HS.t("hs.ui.scoreboard.title"))
	UiPop()

	local roundsToPlay = tonumber(vm.roundsToPlay) or 0
	local roundStr = HS.t("hs.ui.label.round") .. " " .. tostring(tonumber(vm.round) or 0)
	if roundsToPlay > 0 then
		roundStr = roundStr .. "/" .. tostring(roundsToPlay)
	end
	UiPush()
	UiAlign("center middle")
	UiTranslate(innerW * 0.5, 20)
	UiFont(FONT_MEDIUM, FONT_SIZE_20)
	UiColor(1, 1, 1, 0.75)
	UiText(roundStr)
	UiPop()

	UiPush()
	UiAlign("right middle")
	UiTranslate(innerW, 20)
	UiFont(FONT_BOLD, FONT_SIZE_25)
	UiTextShadow(0, 0, 0, 0.7, 2.0, 0.75)
	local sScore = tostring(tonumber(vm.scoreSeekers) or 0)
	local hScore = tostring(tonumber(vm.scoreHiders) or 0)
	UiColor(hiderC[1], hiderC[2], hiderC[3], 1.0)
	UiText(hScore)
	local hw = UiGetTextSize(hScore)
	UiTranslate(-(hw + 12), 0)
	UiColor(1, 1, 1, 0.5)
	UiText("-")
	local dw = UiGetTextSize("-")
	UiTranslate(-(dw + 12), 0)
	UiColor(seekerC[1], seekerC[2], seekerC[3], 1.0)
	UiText(sScore)
	UiPop()

	UiTranslate(0, 48)
	UiColor(1, 1, 1, 0.14)
	UiRect(innerW, 2)
	UiTranslate(0, 14)

	-- Two side-by-side team tables
	local colGap = 24
	local colW = math.floor((innerW - colGap) * 0.5)

	drawTeamColumn(HS.t("hs.team.seekers"), seekers, seekerC, colW, maxDisplayRows)

	UiPush()
	UiTranslate(colW + colGap, 0)
	drawTeamColumn(HS.t("hs.team.hiders"), hiders, hiderC, colW, maxDisplayRows)
	UiPop()

	-- Spectators footer (if any)
	if #spectators > 0 then
		local specY = colHeadH + rowsH + 8
		local names = {}
		for i = 1, #spectators do
			names[#names + 1] = spectators[i].name
		end
		UiPush()
		UiTranslate(0, specY)
		UiColor(1, 1, 1, 0.08)
		UiRect(innerW, 1)
		UiTranslate(0, 10)
		UiFont("regular.ttf", FONT_SIZE_18)
		UiColor(1, 1, 1, 0.62)
		local specText = HS.t("hs.ui.scoreboard.spectators") .. ": " .. table.concat(names, ", ")
		if type(uiDrawTextEllipsis) == "function" then
			uiDrawTextEllipsis(specText, "regular.ttf", FONT_SIZE_18, innerW, 1)
		else
			UiText(specText)
		end
		UiPop()
	end

	-- Bottom hint
	UiPush()
	UiAlign("center bottom")
	UiTranslate(innerW * 0.5, panelH - pad * 2)
	UiFont("regular.ttf", FONT_SIZE_18)
	UiColor(1, 1, 1, 0.42)
	UiText(HS.t("hs.ui.scoreboard.hint"))
	UiPop()

	UiPop()
end
