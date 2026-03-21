--- HUD scoreboard, results display, and board rendering helpers.
--- Depends on globals: _hud (from hud_runtime.lua)

local endSoundPlayed = false

--- @param v number The value to clamp
--- @param a number The minimum bound
--- @param b number The maximum bound
--- @return number The clamped value
local function clamp(v, a, b)
	local n = tonumber(v) or 0
	if n < a then return a end
	if n > b then return b end
	return n
end

--- @summary Render the in-game scoreboard UI.
--- @param show boolean Whether the scoreboard should be visible
--- @param title string Scoreboard title text
--- @param columns table Array of column descriptors
--- @param groups table Array of player group descriptors
--- @return nil
function hudDrawScoreboard(show, title, columns, groups)

	if not _scoreboard_anim then
        _scoreboard_anim = {
            param = 0.0,
            last_h = 0,
            lastShow = false,
            openSound = LoadSound("shift-menu.ogg"),
            closeSound = LoadSound("shift-menu.ogg")
        }
    end

    if _scoreboard_anim.lastShow ~= show then
        _scoreboard_anim.lastShow = show
        if show then
            PlaySound(_scoreboard_anim.openSound)
        else
            PlaySound(_scoreboard_anim.closeSound)
        end
    end

	local dt = GetTimeStep()
	_scoreboard_anim.param = clamp(_scoreboard_anim.param + 7.5 * (show and dt or -dt), 0.0, 1.0)

	if _scoreboard_anim.param <= 0.0 then
		return
	end

	UiPush()
		UiTranslate(40, 40)

		UiTranslate(0, _scoreboard_anim.last_h*0.5)
		UiColorFilter(1,1,1, (_scoreboard_anim.param - 0.2) / 0.8)
		UiScale(1, smoothstep(0.0, 1.0, _scoreboard_anim.param))
		UiTranslate(0, -_scoreboard_anim.last_h*0.5)

		local w, h = _drawBoard(title, columns, groups, false, true)
		_scoreboard_anim.last_h = h
	UiPop()
end

--- @summary Render the end-of-match results scoreboard UI.
--- @param bannerLabel string Text for the results banner
--- @param bannerColor table RGBA color for the banner background
--- @param title string Scoreboard title text
--- @param columns table Array of column descriptors
--- @param groups table Array of player group descriptors
--- @param continueFunction function|nil Callback for the continue button
--- @param continueLabel string|nil Label for the continue button
--- @return number, number, number Board width, board height, animation param
function hudDrawResults(bannerLabel, bannerColor, title, columns, groups, continueFunction, continueLabel)
    if LastInputDevice() == UI_DEVICE_GAMEPAD then
        UiSetCursorState(UI_CURSOR_HIDE_AND_LOCK)
	end

	continueLabel = continueLabel or "Play Again"
	SetBool("game.disablemap", true)

	if not _scoreresults_anim or _scoreresults_anim.time == 0.0 then
		_scoreresults_anim = { time = 0.0, param = 0.0 }
	end

	local dt = GetTimeStep()
	_scoreresults_anim.time = _scoreresults_anim.time + dt

	UiPush()
	if not hudDrawResultsAnimation(_scoreresults_anim.time, bannerLabel, bannerColor) then
		UiPop()
		return 0, 0, 0
	end

	_scoreresults_anim.param = clamp(_scoreresults_anim.param + dt, 0.0, 1.0)

	for i = 1, #groups do
		if groups[i].dim == nil then
			groups[i].dim = i > 1
		end
	end
	UiTranslate(0, UiMiddle())
	UiColorFilter(1,1,1, math.sqrt(_scoreresults_anim.param))
	UiTranslate(0, -UiMiddle())

	UiPush()
		UiTranslate(UiCenter(), UiMiddle())
		local boardWith, boardHeight = _drawBoard(title, columns, groups, true, false, #groups == 1)
	UiPop()

	UiPush()
		local y = UiMiddle() + boardHeight/2 + 20
		UiAlign("center top")
		UiTranslate(UiCenter(), y)

		if IsPlayerHost() then
			UiTranslate(0, 40)
			UiMakeInteractive()

			local buttonHeight = 40
			local buttonWidth = 290

			local gap = 10
			local padding = 20

			uiDrawPanel(buttonWidth + 2*padding, padding + buttonHeight + gap + buttonHeight + padding, 16)

			UiPush()
				UiTranslate(0, 20)
				if uiDrawSecondaryButton("Game Modes", buttonWidth) then
					SetBool("game.pausemenu.gamemodes", true)
				end

				UiTranslate(0, buttonHeight + gap)

				if uiDrawPrimaryButton(continueLabel, buttonWidth) then
					if continueFunction ~= nil then
						continueFunction()
					else
						SetString("game.gamemode.next", GetString("game.gamemode"))
					end
				end

			UiPop()
		else
			uiDrawTextPanel("loc@UI_TEXT_WAITING_FOR_HOST", 1)
		end

	UiPop()

	return boardWith, boardHeight, _scoreresults_anim.param
end


--- @summary Draw a simple two-team score HUD.
--- @param team1Color table RGB color for team 1
--- @param team1Score number|string Score for team 1
--- @param team2Color table RGB color for team 2
--- @param team2Score number|string Score for team 2
--- @param alpha number|nil Opacity override
--- @return nil
function hudDrawScore2Teams(team1Color, team1Score, team2Color, team2Score, alpha)


	local a = 1.0
	if alpha then
		a = alpha
	end

	UiPush()
	UiFont(FONT_BOLD, FONT_SIZE_32)

	local width = 95
	local height = 44

	UiAlign("center middle")
	UiTranslate(UiCenter(), 40 + 26)

	UiPush()
	UiTranslate(-(138/2+width/2+10), 0)
	UiColor(team1Color[1], team1Color[2], team1Color[3], a)
	UiRoundedRect(width, height, 8)
	UiColor(COLOR_WHITE[1], COLOR_WHITE[2], COLOR_WHITE[3], COLOR_WHITE[4] * a)
	UiText(team1Score)
	UiPop()

	UiPush()
	UiTranslate(138/2+width/2+10, 0)
	UiColor(team2Color[1], team2Color[2], team2Color[3], a)
	UiRoundedRect(width, height, 8)
	UiColor(COLOR_WHITE[1], COLOR_WHITE[2], COLOR_WHITE[3], COLOR_WHITE[4] * a)
	UiText(team2Score)
	UiPop()
	UiPop()
end


--- @summary Display the current round indicator.
--- @param currentRound number The current round number
--- @param maxRound number The maximum round number
--- @param width number|nil Minimum width for the round indicator
--- @return nil
function hudDrawRounds(currentRound, maxRound, width)

	if GetBool("game.map.enabled") then return end
	if GetPlayerScreen(GetLocalPlayer()) ~= 0 then return end

	UiPush()
		UiFont(FONT_BOLD, FONT_SIZE_22)
		local txt = "Round ".. currentRound.."/"..maxRound
		local w,h = UiGetTextSize(txt)

		if width and width > w then
			w = width
		end

		local timerEndY = 92
		local gap = 10

		UiTranslate(UiCenter(), timerEndY + gap + (h + 20)/2)
		UiAlign("center middle")
		UiColor(COLOR_BLACK_TRNSP)
		UiRoundedRect(w + 20, h + 20, 8)

		UiTextOutline(COLOR_BLACK)
		UiColor(COLOR_WHITE)
		UiText(txt)
	UiPop()
end

--- @summary Draw a breakdown table of team scores per round.
--- @param header string Table header text
--- @param teamNames table Array of team name strings
--- @param teamColors table Array of team color tables
--- @param scoreTable table 2D array of scores [round][team]
--- @param drawTotal boolean Whether to draw a total column
--- @param highlightColumn number Column index to highlight (0 for none)
--- @param minWidth number|nil Minimum table width
--- @return number, number Total width and height of the breakdown
function hudDrawRoundScoreBreakdown(header, teamNames, teamColors, scoreTable, drawTotal, highlightColumn, minWidth)

	if highlightColumn <= 0 then
		highlightColumn = nil
	end

	local teamCount = #teamNames
	local roundCount = #scoreTable

	local widestTeamName = 0
	local rowHeight = 36
	local textPadding = 20
	local headerHeight = 57
	if not _isTextValid(header) then headerHeight = 0 end


	UiFont(FONT_BOLD, FONT_SIZE_30)
	for i=1,teamCount do
		widestTeamName, _ = math.max(UiGetTextSize(teamNames[i]), widestTeamName + textPadding * 2)
	end

	local scoreWidth = 36
	local padding = 4
	local border = 20
	local totalColumnWidth = 60
	local highlightColumnPadding = 6
	local xOffset = 0

	local totalWidth = border *2 + widestTeamName + scoreWidth * roundCount + padding * roundCount

	if drawTotal then
		totalWidth = totalWidth + totalColumnWidth + padding
	end

	if highlightColumn ~= nil and highlightColumn <= roundCount then
		totalWidth = totalWidth + highlightColumnPadding * 2
	end

	if minWidth and totalWidth < minWidth then
		xOffset = (minWidth - totalWidth) * 0.5
		totalWidth = minWidth
	end


	local totalHeight = (teamCount + 1) * rowHeight + teamCount * padding + 2 * border + headerHeight

	UiPush()
		UiAlign("center top")

		uiDrawPanel(totalWidth, totalHeight, 10)
		UiColor(COLOR_WHITE)

		UiTranslate(0, border)

		if headerHeight > 0 then
			UiPush()
				UiTranslate(0, -10)
				UiFont(FONT_BOLD, FONT_SIZE_30)
				UiColor(COLOR_WHITE)
				UiAlign("center top")
				UiTranslate(0, 10)
				UiText(header)
				UiColor(0.53, 0.53, 0.53)
				UiTranslate(0, 37)
				UiRect(totalWidth - border * 2, 2)
			UiPop()

			UiTranslate(0, headerHeight)
		end

		UiPush()
			UiTranslate(-totalWidth * 0.5 + border + xOffset, rowHeight * 0.5)
			UiTranslate(widestTeamName, 0)

			UiColor(COLOR_WHITE)
			UiFont(FONT_BOLD, FONT_SIZE_20)
			UiAlign("right middle")
			UiText("Rounds #")
			UiAlign("center middle")

			if highlightColumn then
				UiPush()
					UiAlign("center top")
					local thickness = 2
					UiTranslate(highlightColumn * (scoreWidth + padding) - 12, -highlightColumnPadding - rowHeight * 0.5)
					UiColor(COLOR_YELLOW)
					UiRoundedRectOutline(scoreWidth + 2*padding+2*thickness, (teamCount+1) * (rowHeight + padding) + 2*padding, 8, thickness)
				UiPop()
			end

			UiTranslate(scoreWidth * 0.5 + padding, 0)

			for j=1,#scoreTable do

				if highlightColumn == j then
					UiTranslate(highlightColumnPadding, 0)
				end

				if j > 1 then
					UiTranslate(scoreWidth + padding, 0)
				end

				UiText(j)

				if highlightColumn == j then
					UiTranslate(highlightColumnPadding, 0)
				end
			end
			if drawTotal then
				UiAlign("left middle")
				UiTranslate(totalColumnWidth * 0.5, 0)
				UiText("Total")
			end
		UiPop()

		UiTranslate(0, rowHeight + padding + rowHeight * 0.5)

		for i=1,teamCount do

			UiPush()
				UiTranslate(-totalWidth * 0.5 + border + xOffset, 0)

				UiAlign("left middle")

				UiColor(teamColors[i][1], teamColors[i][2], teamColors[i][3])
				UiRoundedRect(widestTeamName, rowHeight, 6)

				UiColor(COLOR_WHITE)
				UiAlign("center middle")
				UiTranslate(widestTeamName * 0.5, 0)
				UiText(teamNames[i])

				UiPush()
					UiTranslate(widestTeamName * 0.5 + padding, 0)

					local scoreSum = nil

					for j=1,#scoreTable do
						UiAlign("left middle")

						local score = scoreTable[j][i]

						if score then
							if scoreSum == nil then
								scoreSum = score
							else
								scoreSum = scoreSum + score
							end
						end

						local hasWinningRoundScore = false
						if score then
							hasWinningRoundScore = true
							for t=1,teamCount do
								if t ~= i and scoreTable[j][t] and score < scoreTable[j][t] then
									hasWinningRoundScore = false
								end
							end
						end

						local color = { 1, 1, 1, hasWinningRoundScore and 0.2 or 0.1 }
						local textColor = hasWinningRoundScore and COLOR_YELLOW or COLOR_WHITE

						if highlightColumn == nil then
							if hasWinningRoundScore then
								textColor = COLOR_WHITE
								color = { teamColors[i][1], teamColors[i][2], teamColors[i][3], 1.0 }
							end
						else
							if highlightColumn == j and hasWinningRoundScore then
								textColor = COLOR_WHITE
								color = { teamColors[i][1], teamColors[i][2], teamColors[i][3], 1.0 }
							end
						end

						if highlightColumn == j then
							UiTranslate(highlightColumnPadding, 0)
						end

						UiColor(color[1], color[2], color[3], color[4])
						UiRoundedRect(scoreWidth, rowHeight, 6)

						if score then
							UiPush()
								UiTranslate(scoreWidth * 0.5, 0)
								UiColor(textColor[1], textColor[2], textColor[3])
								UiAlign("center middle")
								UiFont(FONT_BOLD, FONT_SIZE_20)
								UiText(score)
							UiPop()
						end

						if highlightColumn == j then
							UiTranslate(highlightColumnPadding, 0)
						end

						UiTranslate(scoreWidth + padding, 0)
					end

					if drawTotal then
						color = { teamColors[i][1], teamColors[i][2], teamColors[i][3], 1.0 }
						UiColor(color[1], color[2], color[3], color[4])
						UiRoundedRect(totalColumnWidth, rowHeight, 6)
						if scoreSum then
							UiPush()
								UiTranslate(totalColumnWidth * 0.5, 0)
								UiColor(COLOR_WHITE)
								UiAlign("center middle")
								UiFont(FONT_BOLD, FONT_SIZE_20)
								UiText(scoreSum)
							UiPop()
						end
					end

				UiPop()
			UiPop()

			UiTranslate(0, rowHeight + padding)
		end
	UiPop()

	return totalWidth, totalHeight
end

--- @summary Draw the animated end-of-match banner and camera motion.
--- @param time number Elapsed animation time in seconds
--- @param text string Banner text to display
--- @param backgroundColor table|nil RGBA background color
--- @return boolean Whether the animation has completed
function hudDrawResultsAnimation(time, text, backgroundColor)
	backgroundColor = backgroundColor or COLOR_BLACK_TRNSP

	if time <= 0.01 then
		_resultsAnimCamPos = nil
		_resultsAnimCamRot = nil
		_resultsAnimTime = nil
		endSoundPlayed = false
	end

	if not _resultsAnimCamPos then
		_resultsAnimCamPos = GetPlayerCameraTransform().pos
		_resultsAnimCamRot = GetPlayerCameraTransform().rot
	end

	_resultsAnimTime = _resultsAnimTime and (_resultsAnimTime + GetTimeStep()) or 0.0

	if _resultsAnimTime == 0 then
		UiSound("ui/win-start.ogg")
		endSoundPlayed = false
	end

	if not endSoundPlayed and _resultsAnimTime > 1.8 then -- just before banner fades out
		UiSound("ui/win-end.ogg")
		endSoundPlayed = true
	end

    local camPos = VecScale(Vec(math.sin(_resultsAnimTime*0.025), 1.0, math.cos(_resultsAnimTime*0.025)), 50.0)
    local camRot = QuatLookAt(camPos, Vec(0, 0, 0))

	local param = smoothstep(0, 1, clamp(time*0.5, 0, 1))

	local pos = VecLerp(_resultsAnimCamPos, camPos, param)
	local rot = QuatSlerp(_resultsAnimCamRot, camRot, param)

	SetCameraTransform(Transform(pos, rot))
	SetCameraDof(0, 0)

	local LINEAR = 1
	local EASE_IN = 2
	local EASE_OUT = 3

	local bannerStates = {}
	bannerStates[1] 	= { time = 0.166, alpha = 1.0, scaleX = 1.0, scaleY = 1.0 }
	bannerStates[2] 	= { time = 2.833, alpha = 1.0, scaleX = 1.0, scaleY = 1.0 }
	bannerStates[3] 	= { time = 0.166, alpha = 0.0, scaleX = 1.0, scaleY = 0.0 }

	local textStates = {}
	textStates[1] = { time = 0.166+0.05, alpha = 0.0, scale = 2.5, ramp = EASE_IN }
	textStates[2] = { time = 0.300, alpha = 1.0, scale = 0.9, ramp = LINEAR }
	textStates[3] = { time = 0.050, alpha = 1.0, scale = 1.0, ramp = LINEAR }
	textStates[4] = { time = 2.233, alpha = 1.0, scale = 1.0, ramp = LINEAR }
	textStates[5] = { time = 0.050, alpha = 1.0, scale = 1.1, ramp = LINEAR }
	textStates[6] = { time = 0.350, alpha = -0.5, scale = 0.3, ramp = EASE_OUT }

	local maxTime = 0.0
	for i=1,#textStates do
		maxTime = maxTime + textStates[i].time
	end

	local textScale = 2.0
	local textAlpha = 0.0
	local bannerAlpha = 0.0
	local bannerScaleX = 1.0
	local bannerScaleY = 0.0

	local animTime = time
	for i=1,#textStates do
		if animTime < textStates[i].time then
			local param = animTime / textStates[i].time

			if textStates[i].ramp == EASE_IN then
				param = param * param
			elseif textStates[i].ramp == EASE_OUT then
				param = param^(0.5)
			end

			if i > 1 then
				textAlpha = textStates[i-1].alpha
				textScale = textStates[i-1].scale
			end

			textAlpha = clamp(textAlpha + param * (textStates[i].alpha - textAlpha), 0.0, 1.0)
			textScale = textScale + param * (textStates[i].scale - textScale)
			break
		else
			animTime = animTime - textStates[i].time
		end
	end

	local animTime = time
	for i=1,#bannerStates do
		if animTime < bannerStates[i].time then
			local param = animTime / bannerStates[i].time

			if i > 1 then
				bannerAlpha = bannerStates[i-1].alpha
				bannerScaleX = bannerStates[i-1].scaleX
				bannerScaleY = bannerStates[i-1].scaleY
			end

			bannerAlpha = bannerAlpha + param * (bannerStates[i].alpha - bannerAlpha)
			bannerScaleX = bannerScaleX + param * (bannerStates[i].scaleX - bannerScaleX)
			bannerScaleY = bannerScaleY + param * (bannerStates[i].scaleY - bannerScaleY)
			break
		else
			animTime = animTime - bannerStates[i].time
		end
	end

	local height = 140
	UiPush()
		UiAlign("center middle")
		UiTranslate(UiCenter(), UiMiddle())

		UiPush()
			UiScale(bannerScaleX, bannerScaleY)
			UiColor(COLOR_WHITE)
			UiBackgroundBlur(0.75 * bannerAlpha)
			UiRect(UiWidth(), height)
		UiPop()
		UiPush()
			UiScale(bannerScaleX, bannerScaleY)
			UiColor(backgroundColor[1], backgroundColor[2], backgroundColor[3], bannerAlpha * backgroundColor[4])
			UiRect(UiWidth(), height)
		UiPop()
		UiColor(COLOR_WHITE)
		UiFont("bold.ttf", 80 * 1.23)
		UiColorFilter(1, 1, 1, textAlpha)
		UiTextShadow(0, 0, 0, 0.5, 2.0, 0.75)
		UiScale(textScale)
		UiText(text)
	UiPop()

	return time >= maxTime + 1 -- extra second before results are shown
end

--- @param text string|nil Text to validate
--- @return boolean Whether the text is non-nil and non-empty
function _isTextValid(text)
	return text ~= nil and text ~= ""
end

--- @param title string|nil Board title text
--- @param columns table Array of column descriptors
--- @param groups table Array of player group descriptors
--- @param centered boolean Whether to center the board
--- @param compact boolean Whether to use compact padding
--- @param numbered boolean|nil Whether to show row numbers
--- @return number, number Board width and height
function _drawBoard(title, columns, groups, centered, compact, numbered)

	local layout = {
		boardPadding = {10,20,20,20}, -- Top Right Bottom Left
		boardGap = 10,
		boardTitleFontSize = FONT_SIZE_30,
		boardTitleHeight = 36,
		boardRoundingRadius = 8,

		groupsPadding = {0,0},
		groupsRoundingRadius = 12,
		groupsOutlineThickness = 4,

		headerRowHeight = 32,
		headerRowPadding = {10,0},
		headerRowFontSize = FONT_SIZE_22,
		headerRowRoundingRadius = 4,
		headerRowGap = 4,

		playerColumnWidth = 220,
		playerRowHeight = 32,
		playerRowRoundingRadius = 4,
		playerRowGap = 2,
		playerRowFontSize = FONT_SIZE_20,

		numberedColumnWidth = 0
	}

	if compact then
		layout.boardPadding = {10,10,10,10}
	elseif not _isTextValid(title) then
		layout.boardPadding[1] = 20
	end

	if numbered then
		layout.numberedColumnWidth = 40
	end

	local contentWidth = layout.numberedColumnWidth + layout.playerColumnWidth
	for i = 1, #columns do
		if columns[i].width ~= nil then
			contentWidth = contentWidth + columns[i].width
		end
	end
	contentWidth = contentWidth + 10

	local contentHeight = 0
	if _isTextValid(title) then
		contentHeight = contentHeight + layout.boardTitleHeight + layout.boardGap
	end
	for i = 1, #groups do
		contentHeight = contentHeight + _getGroupHeight(groups[i], layout)
		contentHeight = contentHeight + layout.boardGap

		if groups[i].outline then
			layout.groupsPadding = {8, 8} -- Make space for outline
			layout.boardRoundingRadius = 16
		end
	end
	contentHeight = contentHeight-layout.boardGap -- Remove final Gap

	contentWidth = contentWidth + 2 * layout.groupsPadding[1]
	contentHeight = contentHeight + 2 * layout.groupsPadding[2] * #groups

	local boardWidth = contentWidth + layout.boardPadding[2] + layout.boardPadding[4]
	local boardWidth2 = boardWidth * 0.5

	local boardHeight = contentHeight + layout.boardPadding[1] + layout.boardPadding[3]
	local boardHeight2 = boardHeight * 0.5

	UiPush()

	if not centered then
		UiTranslate(boardWidth2, boardHeight2)
	end

	UiTranslate(-boardWidth2, -boardHeight2)
	uiDrawPanel(boardWidth, boardHeight, layout.boardRoundingRadius)

	UiTranslate(0, layout.boardPadding[1])

	if _isTextValid(title) then
		UiPush()
		UiTranslate(boardWidth2, layout.boardTitleHeight*0.5)
		UiAlign("center middle")
		UiFont(FONT_BOLD, layout.boardTitleFontSize)
		UiColor(COLOR_WHITE)
		UiText(title)
		UiPop()

		UiTranslate(0, layout.boardTitleHeight + layout.boardGap)
	end

	UiTranslate(layout.boardPadding[2], 0)

	for i = 1, #groups do
		_drawGroup(columns, groups[i], layout)
		UiTranslate(0, layout.boardGap)
	end

	UiPop()

	return boardWidth, boardHeight
end

--- @param group table A player group with rows
--- @param layout table Layout configuration
--- @return number The computed height for the group
function _getGroupHeight(group, layout)
	return layout.headerRowHeight + layout.headerRowGap + #group.rows * layout.playerRowHeight + ((#group.rows - 1) * layout.playerRowGap)
end

--- @param columns table Array of column descriptors
--- @param group table A player group descriptor
--- @param layout table Layout configuration
--- @return nil
function _drawGroup(columns, group, layout)

	local width = layout.numberedColumnWidth + layout.playerColumnWidth

	for i = 1, #columns do
		width = width + columns[i].width
	end
	width = width + layout.groupsPadding[1] * 2 + 10

	local height = layout.headerRowHeight + layout.headerRowGap
	height = height + #group.rows * layout.playerRowHeight + (#group.rows - 1) * layout.playerRowGap
	height = height + layout.groupsPadding[2] * 2
	if group.outline then
		UiPush()
		UiColor(group.color[1], group.color[2], group.color[3])
		UiRoundedRectOutline(width, height, layout.groupsRoundingRadius, layout.groupsOutlineThickness)
		UiPop()
	end

	UiTranslate(0, layout.groupsPadding[2])

	UiPush()
	UiTranslate(layout.groupsPadding[1], 0)
	_drawGroupHeader(columns, group, layout)
	UiPop()
	UiTranslate(0, layout.headerRowHeight + layout.headerRowGap)

	UiPush()
	UiTranslate(layout.groupsPadding[1], 0)
	_drawGroupRows(columns, group, layout)
	UiPop()
	UiTranslate(0, #group.rows * layout.playerRowHeight + (#group.rows - 1) * layout.playerRowGap)

	UiTranslate(0, layout.groupsPadding[2])
end

--- @param columns table Array of column descriptors
--- @param group table A player group descriptor
--- @param layout table Layout configuration
--- @return nil
function _drawGroupHeader(columns, group, layout)
	local header = {}

	if layout.numberedColumnWidth > 0 then
		header[#header+1] = {name="#", width=layout.numberedColumnWidth, align="center"}
		header[#header+1] = {name=group.name, width=layout.playerColumnWidth, align="left"}
	else
		header[#header+1] = {name=group.name, width=layout.playerColumnWidth, align="left"}
		if #columns == 0 then
			header[1].align = "center"
			header[1].margin = 0
		end
	end

	local width = layout.numberedColumnWidth + layout.playerColumnWidth

	for i = 1, #columns do
		header[#header+1] = {name=columns[i].name, width=columns[i].width, align=columns[i].align}
		width = width + columns[i].width
	end
	width = width + 10

	UiAlign("left top")
	UiColor(group.color[1], group.color[2], group.color[3])
	UiRoundedRect(width, layout.headerRowHeight, layout.headerRowRoundingRadius)

	UiTranslate(layout.headerRowGap, 0)

	UiFont(FONT_BOLD, layout.headerRowFontSize)
	UiColor(COLOR_WHITE)
	for i=1,#header do
		local step = header[i].width

		if header[i].align ~= nil then
			UiAlign(header[i].align.." top")
			if header[i].align == "center" then
				UiTranslate(header[i].width * 0.5, 0)
				step = header[i].width * 0.5
			elseif header[i].align == "right" then
				UiTranslate(header[i].width, 0)
				step = 0
			end
		else
			UiAlign("left top")
		end

		UiPush()

		UiAlign(header[i].align.." bottom")

		local w,h,x,y = UiGetTextSize(header[i].name)
		UiTranslate(0, layout.headerRowHeight + y - 8)
		if header[i].margin then
			UiTranslate(header[i].margin, 0)
		end
		UiText(header[i].name)
		UiPop()

		UiTranslate(step, 0)
	end
end

--- @param columns table Array of column descriptors
--- @param group table A player group descriptor with rows
--- @param layout table Layout configuration
--- @return nil
function _drawGroupRows(columns, group, layout)

	local width = layout.numberedColumnWidth + layout.playerColumnWidth
	for i = 1, #columns do
		width = width + columns[i].width
	end
	width = width + 10

	UiAlign("left top")
	for i=1,#group.rows do

		UiPush()

		local row = group.rows[i]
		if IsPlayerLocal(row.player) then
			UiColor(1, 1, 1, 0.2)
		else
			UiColor(1, 1, 1, 0.1)
		end
		UiRoundedRect(width, layout.playerRowHeight, layout.playerRowRoundingRadius)

		UiColor(COLOR_WHITE)
		UiFont(FONT_BOLD, layout.playerRowFontSize)

		if layout.numberedColumnWidth > 0 then
			UiPush()
			UiAlign("center top")
			UiTranslate(layout.numberedColumnWidth/2, 0)
			if IsPlayerLocal(row.player) then
				UiColor(COLOR_YELLOW)
			elseif group.dim then
				UiColor(0.67, 0.67, 0.67)
			else
				UiColor(COLOR_WHITE)
			end

			UiPush()
			UiAlign("center bottom")
			local num = ""..i
			local w,h,x,y = UiGetTextSize(num)
			UiTranslate(0, layout.playerRowHeight + y - 8)
			UiText(num)
			UiPop()
			UiPop()
			UiTranslate(layout.numberedColumnWidth, 0)
		end

		if row.player then
			UiPush()
			uiDrawPlayerRow(row.player, layout.playerRowHeight, layout.playerColumnWidth, group.color, group.dim)
			UiPop()
		end
		UiTranslate(layout.playerColumnWidth,0)

		for c=1,#columns do
			local step = columns[c].width

			if columns[c].align ~= nil then
				UiAlign(columns[c].align.." top")
				if columns[c].align == "center" then
					UiTranslate(columns[c].width/2, 0)
					step = columns[c].width/2
				elseif columns[c].align == "right" then
					UiTranslate(columns[c].width, 0)
					step = 0
				end
			else
				UiAlign("left top")
			end
			if IsPlayerLocal(row.player) then
				UiColor(COLOR_YELLOW)
			elseif group.dim then
				UiColor(0.67, 0.67, 0.67)
			else
				UiColor(COLOR_WHITE)
			end

			UiPush()
			UiAlign(columns[c].align.." bottom")
			local w,h,x,y = UiGetTextSize(row.columns[c])
			UiTranslate(0, layout.playerRowHeight + y - 8)
			UiText(row.columns[c])
			UiPop()
			UiTranslate(step, 0)
		end
		UiPop()

		UiTranslate(0, layout.playerRowHeight + layout.playerRowGap)
	end

	UiTranslate(0, -layout.playerRowGap) -- Remove last gap
end
