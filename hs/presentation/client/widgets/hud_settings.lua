--- HUD settings panel — host game setup UI, stepper controls, tooltips.
--- Depends on globals: _hud, hsT (from hud_runtime.lua)

HS = HS or {}
HS.cli = HS.cli or {}

--- @summary Check whether the pre-game host settings drawer is currently open.
--- @return boolean True if the settings drawer is visible
function HS.cli.isSettingsOpen()
	return type(_hud) == "table" and type(_hud.settings) == "table" and _hud.settings.visible == true
end

--- @param item table Settings schema item with key, options, and default value
--- @return number Resolved 1-based option index
local function resolveSettingIndex(item)
	local options = item and item.options or {}
	if #options == 0 then return 1 end

	local key = item.key
	local hasKey = type(HasKey) == "function" and HasKey(key) or false
	local savedVal = hasKey and GetString(key) or ""
	local storedIdx = GetInt(key .. ".index")

	if storedIdx >= 1 and storedIdx <= #options then
		if not hasKey or savedVal == "" or tostring(options[storedIdx].value) == savedVal then
			return storedIdx
		end
	end

	if hasKey and savedVal ~= "" then
		for i = 1, #options do
			if tostring(options[i].value) == savedVal then
				return i
			end
		end
	end

	if HS.settings and HS.settings.defaultIndex then
		return HS.settings.defaultIndex(item)
	end
	return 1
end

--- @param key string The settings storage key
--- @param title string Display title for the setting
--- @param info string|nil Tooltip info text
--- @param options table Array of option entries with label and value
--- @param width number Total width of the stepper row
--- @param cyclic boolean Whether to wrap around at the ends
--- @return nil
function _drawSettingsItemStepper(key, title, info, options, width, cyclic)

	local navId = UiNavGroupBegin()
	UiNavGroupSize(width, 32)

	UiColorFilter(1.0, 1.0, 1.0, 1)

	local isFocused = UiReceivesInput() and (UiIsMouseInRect(width, 32.0) or UiIsComponentInFocus(navId))

	if isFocused then
		UiPush()
		if info ~= nil and info ~= "" then
			UiPush()
			UiTranslate(width + 50, -16)
			_drawToolTip(title, info)
			UiPop()
		end

		UiColor(1,1,1,0.2)
		UiRoundedRect(width, 32, 4)
		UiPop()
	end

	UiPush()
	UiColor(COLOR_WHITE)
	uiDrawTextEllipsis(title, "regular.ttf", 23*1.23, math.max(1, width - 242 - 16), 1)
	UiPop()

	UiPush()
	UiTranslate(width - 242, 0)

	if isFocused then
		UiColor(COLOR_YELLOW)
	else
		UiColor(COLOR_WHITE)
	end
	_drawStepper(key, options, 242, cyclic, isFocused)
	UiPop()

	UiNavGroupEnd()
end

--- @param key string The settings storage key
--- @param options table Array of option entries with label and value
--- @param width number Total width of the stepper control
--- @param cyclic boolean Whether to wrap around at the ends
--- @param focused boolean Whether the parent row is focused
--- @return nil
function _drawStepper(key, options, width, cyclic, focused)

	local currentIdx = GetInt(key..".index")
	if currentIdx < 1 then
		currentIdx = 1
		SetInt(key..".index", currentIdx)
	elseif currentIdx > #options then
		currentIdx = #options
		SetInt(key..".index", currentIdx)
	end
	local optVal = tostring(options[currentIdx].value)
	if GetString(key) ~= optVal then
		SetString(key, optVal)
	end

	local isCyclic = cyclic

	UiPush()
	local navId = UiNavComponent(width, 24.0)
	local leftArrow = "ui/common/stepper_l_btn_white.png"
	local rightArrow = "ui/common/stepper_r_btn_white.png"
	local arrowWidth, arrowHeight = UiGetImageSize(leftArrow)
	local isInFocus = UiIsMouseInRect(width, 24.0) or UiIsComponentInFocus(navId)

	UiIgnoreNavigation()

	local canMoveLeft = not (currentIdx <= 1 and not isCyclic)

	UiPush()

	if focused or isInFocus then
		UiColor(COLOR_YELLOW)
	else
		UiColor(0.53, 0.53, 0.53, 1)
	end
	if canMoveLeft then
		if UiImageButton(leftArrow) then
			UiSound("ui/common/click.ogg")
			currentIdx = currentIdx - 1
			if currentIdx < 1 then
				currentIdx = #options
			end

			SetInt(key..".index", currentIdx)
			SetString(key, tostring(options[currentIdx].value))
		end
	end

	UiPop()

	if canMoveLeft and isInFocus and InputPressed("menu_left") and not (not isCyclic and currentIdx <= 1) then
		UiSound("ui/common/click.ogg")
		UiNavSkipUpdate()
		currentIdx = currentIdx - 1
		if currentIdx < 1 then
			currentIdx = #options
		end

		SetInt(key..".index", currentIdx)
		SetString(key, tostring(options[currentIdx].value))
	end


	UiPush()
	UiAlign("middle center")
	UiTranslate(width/2, 0)

	if focused or isInFocus then
		UiColor(COLOR_YELLOW)
	else
		UiColor(COLOR_WHITE)
	end

	UiFont("regular.ttf", 23*1.23)
	UiText(options[currentIdx].label)
	UiPop()

	UiTranslate(width - arrowWidth, 0.0)

	local canMoveRight = not(currentIdx >= #options and not isCyclic)

	UiPush()

	if focused or isInFocus then
		UiColor(COLOR_YELLOW)
	else
		UiColor(0.53, 0.53, 0.53, 1)
	end

	if canMoveRight then
		if UiImageButton(rightArrow) then
			UiSound("ui/common/click.ogg")
			currentIdx = currentIdx + 1
			if currentIdx > #options then
				currentIdx = 1
			end

			SetInt(key..".index", currentIdx)
			SetString(key, tostring(options[currentIdx].value))
		end
	end

	UiPop()
	if canMoveRight and isInFocus and InputPressed("menu_right") and not (not isCyclic and currentIdx >= #options) then
		UiSound("ui/common/click.ogg")
		UiNavSkipUpdate()
		currentIdx = currentIdx + 1
		if currentIdx > #options then
			currentIdx = 1
		end
		SetInt(key..".index", currentIdx)
		SetString(key, tostring(options[currentIdx].value))
	end

	UiPop()
end

--- @param title string Tooltip header text
--- @param info string Tooltip body text
--- @return nil
function _drawToolTip(title, info)

	local width = 264
	local height = 0

	UiAlign("left top")

	UiFont("regular.ttf", 22*1.23)
	local titleW, titleH = UiGetTextSize(title)
	height = height + titleH + 10

	UiWordWrap(244)
	UiFont("regular.ttf", 20*1.23)
	local infoW, infoH = UiGetTextSize(info)
	height = height + infoH + 10

	UiColor(COLOR_BLACK_TRNSP)
	UiRoundedRect(width, height + 20, 8)

	UiTranslate(10, 10)
	UiColor(COLOR_WHITE)
	UiFont("regular.ttf", 22*1.23)
	UiText(title)
	UiTranslate(0, titleH + 10)
	UiFont("regular.ttf", 20*1.23)
	UiText(info)
end

--- @param settings table Array of settings groups with items
--- @return nil
function _drawSettings(settings)

	local margin = 30

	local width = 640
	local height = UiHeight() - 60

	UiPush()
	UiTranslate(margin, margin)

	UiPush()

	UiPush()
	uiDrawPanel(width, height, 16)
	UiTranslate(width/2,40)
	UiAlign("center middle")
	UiFont("bold.ttf", 36 * 1.23)
	UiColor(COLOR_WHITE)
	UiText(hsT("hs.ui.settings.title"))
	UiTranslate(0, 36)
	UiColor(0.53,0.53,0.53,1)
	UiRect(width-2*margin, 2)
	UiTranslate(0, 10)
	UiPop()

	UiTranslate(0, 88)
	for i = 1, #settings do
		if settings[i].title ~= nil and settings[i].title ~= "" then
			UiPush()
			UiTranslate(width/2,6)
			UiAlign("center middle")
			UiFont("bold.ttf", 22 * 1.23)
			UiColor(COLOR_WHITE)
			UiText(settings[i].title)
			UiTranslate(0, 20)
			UiColor(0.53,0.53,0.53,1)
			UiRect(width-2*margin, 2)
			UiPop()

			UiTranslate(0, 40)
		end

		for j = 1, #settings[i].items do
			UiPush()
			UiTranslate(margin, 0)
			UiAlign("left middle")
			local item = settings[i].items[j]
			_drawSettingsItemStepper(item.key, item.label, item.info, item.options, width - 2*margin, true)
			UiPop()
			UiTranslate(0, 32 + 4)
		end
	end

	UiPop()


	UiPush()

	UiTranslate(width/2, height - 20 - margin)
	UiAlign("center middle")

	UiPush()
	UiTranslate(-105 - 10,0)

	if uiDrawSecondaryButton(hsT("hs.ui.settings.resetDefaults"), 210) then
		local defaultIndex = (HS.settings and HS.settings.defaultIndex) or function() return 1 end
		for i = 1, #settings do
			local group = settings[i]
			for j = 1, #group.items do
				local item = group.items[j]
				local idx = defaultIndex(item)
				SetInt(item.key..".index", idx)
				SetString(item.key, tostring(item.options[idx].value))
			end
		end
	end
	UiPop()

	UiPush()
	UiTranslate(105 + 10,0)
	if uiDrawSecondaryButton(hsT("hs.ui.settings.close"), 210) then
		SetValueInTable(_hud.settings, "animation", 0, "easeout", 0.4)
		_hud.settings.visible = false
	end
	UiPop()

	UiPop()

	UiPop()
end

--- @summary Check if the game has been set up by the host.
--- @return boolean
function hudGameIsSetup()
	return type(_hud) == "table" and _hud.gameIsSetup == true
end

--- @summary Draw the host-only game setup UI and initialize settings.
--- @param settings table|nil Array of settings groups to display
--- @return boolean Whether the play button was pressed
function hudDrawGameSetup(settings)
	local playPressed = false
	SetBool("game.disablemap", true)

	if not IsPlayerHost(GetLocalPlayer()) then
		UiPush()
		UiTranslate(UiCenter(), UiMiddle() + 300)
		uiDrawTextPanel("loc@UI_TEXT_WAITING_FOR_HOST", 1)
		UiPop()
	else
        if LastInputDevice() == UI_DEVICE_GAMEPAD then
            UiSetCursorState(UI_CURSOR_HIDE_AND_LOCK)
		end
		UiMakeInteractive()

		local hasSettings = settings ~= nil

		if hasSettings and not _hud.settings.initiated then
			for i = 1, #settings do
				local group = settings[i]
				for j = 1, #group.items do
					local item = group.items[j]
					local options = item.options or {}
					if #options > 0 then
						local index = resolveSettingIndex(item)
						local val = tostring(options[index].value)
						if GetInt(item.key .. ".index") ~= index then
							SetInt(item.key .. ".index", index)
						end
						if GetString(item.key) ~= val then
							SetString(item.key, val)
						end
					end
				end
			end
			_hud.settings.initiated = true
		end

		local width = 330
		local height = 166
		if not hasSettings then
			height = height - 50
		end

		UiPush()
		UiTranslate(UiCenter(), UiMiddle() + 300)
		UiAlign("center top")
		uiDrawPanel(width, height, 16)
			UiTranslate(0, 14)
			UiColor(COLOR_WHITE)
			UiFont(FONT_BOLD, FONT_SIZE_30)
			UiText(hsT("hs.ui.hostMenu.title"))
			UiTranslate(0, 26 + 10)

			if hasSettings then
				if uiDrawSecondaryButton(hsT("hs.ui.hostMenu.settings"), 290) then
					_hud.settings.visible = not _hud.settings.visible

					if _hud.settings.visible then
						SetValueInTable(_hud.settings, "animation", 1, "easeout", 0.4)
				else
					SetValueInTable(_hud.settings, "animation", 0, "easeout", 0.4)
				end
			end

			UiTranslate(0, 40 + 10)
		end

				if uiDrawPrimaryButton(hsT("hs.ui.hostMenu.start"), 290) then
					playPressed = true
				end


		UiPop()

		UiPush()
		if hasSettings and _hud.settings.animation > 0 then
			UiTranslate(-750*(1.0-_hud.settings.animation), 0)
			_drawSettings(settings)
		end

		UiPop()
	end

	return playPressed
end
