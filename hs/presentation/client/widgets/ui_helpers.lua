--- UI Helper & Utility Functions

HS = HS or {}
HS.ui = HS.ui or {}
#include "../../../shared/theme.lua"
if HS.ui and HS.ui.theme and HS.ui.theme.applyGlobals then
	HS.ui.theme.applyGlobals()
end


--- @summary Measure how much of a text string fits within given constraints.
--- @param text string The text to measure
--- @param font string The font identifier
--- @param fontSize number The font size in pixels
--- @param maxWidth number Maximum width in pixels
--- @param maxLines number|nil Maximum number of lines allowed
--- @return boolean fits True if the full text fits within constraints
--- @return string displayedText The text to display, truncated with ellipsis if needed
function uiTextConstrained(text, font, fontSize, maxWidth, maxLines)
	UiPush()
	UiFont(font, fontSize)
	if maxLines and maxLines > 1 then
		UiWordWrap(maxWidth)
	end

	--- @param str string The text string to measure
	--- @return boolean True if the string fits within width and line constraints
	local function Fits(str)
		local sizeX, sizeY, posX, posY = UiGetTextSize(str)
		if maxLines and maxLines > 1 then
			local estimatedLineCount = math.max(1, math.floor(sizeY / fontSize + 0.5 ))
			return estimatedLineCount <= maxLines
		else
			return sizeX <= maxWidth
		end
	end

	local fits = Fits(text)
	local displayedText = text

	if not fits then
		local symbolCount = UiGetSymbolsCount(text)
		local lo = 1
		local hi = symbolCount
		local lastFits = lo
		while lo <= hi do
			local mid = math.floor((lo + hi) / 2)
			local testText = UiTextSymbolsSub(text, 1, mid).."…"
			if Fits(testText) then
				lo = mid + 1
				lastFits = mid
			else
				hi = mid - 1
			end
		end
		displayedText = UiTextSymbolsSub(text, 1, lastFits).."…"
	end
	UiPop()
	return fits, displayedText
end

--- @summary Draw constrained text with error highlighting for overflow debugging.
--- @param text string The text to draw
--- @param font string The font identifier
--- @param fontSize number The font size in pixels
--- @param maxWidth number Maximum width in pixels
--- @param maxLines number|nil Maximum number of lines allowed
--- @return nil
function uiDrawTextConstrained(text, font, fontSize, maxWidth, maxLines)

	local fits, displayedText = uiTextConstrained(text, font, fontSize, maxWidth, maxLines)
	
	UiPush()
	UiFont(font, fontSize)
	if maxLines and maxLines > 1 then
		UiWordWrap(maxWidth)
	end
	if fits then
		UiText(displayedText)
	else
		UiColor(1,0,0,1)
		UiText(displayedText)
	end
	UiPop()
end

--- @summary Draw constrained text that always uses ellipsis when truncated.
--- @param text string The text to draw
--- @param font string The font identifier
--- @param fontSize number The font size in pixels
--- @param maxWidth number Maximum width in pixels
--- @param maxLines number|nil Maximum number of lines allowed
--- @return nil
function uiDrawTextEllipsis(text, font, fontSize, maxWidth, maxLines)

	local fits, displayedText = uiTextConstrained(text, font, fontSize, maxWidth, maxLines)
	
	UiPush()
	UiFont(font, fontSize)
	if maxLines and maxLines > 1 then
		UiWordWrap(maxWidth)
	end
	UiText(displayedText)
	UiPop()
end

--- @summary Retrieve the preview image path for a player's character.
--- @param playerId number The player ID to get the image for
--- @return string The image path for the player's character preview
function uiGetPlayerImage(playerId)
    local characterId = GetPlayerCharacter(playerId)
    local imagePath = GetString("characters."..characterId..".preview")
    if imagePath == "" or not UiHasImage(imagePath) then
        imagePath = "level/menu/script/avatarui/resources/preview_default.png"
    end
    return imagePath
end

--- @summary Draw a player's preview image with optional rounded outline.
--- @param playerId number The player ID whose image to draw
--- @param width number Image width in pixels
--- @param height number Image height in pixels
--- @param roundingRadius number Corner rounding radius
--- @param outlineColor table|nil RGBA color table for the outline
--- @param outlineThickness number|nil Outline stroke thickness
--- @return nil
function uiDrawPlayerImage(playerId, width, height, roundingRadius, outlineColor, outlineThickness)

	local imagePath = uiGetPlayerImage(playerId)
			
	UiPush()
	UiColor(COLOR_WHITE)
	UiFillImage(imagePath)
	UiRoundedRect(width, height, roundingRadius)
	UiPop()
			
	if outlineColor and outlineThickness then
		UiPush()
		UiColor(unpack(outlineColor))
		UiRoundedRectOutline(width, height, roundingRadius, outlineThickness)
		UiPop()
	end
end

--- @summary Draw a full player row including avatar and player name.
--- @param playerId number The player ID to display
--- @param height number|nil Row height in pixels
--- @param maxWidth number Maximum width for the row
--- @param color table|nil RGB color override for the outline
--- @param dim boolean|nil Whether to dim the player name
--- @return nil
function uiDrawPlayerRow(playerId, height, maxWidth, color, dim)

	local r = 0.52
	local g = 0.52
	local b = 0.52

	if color then
		r = color[1]
		g = color[2]
		b = color[3]
	else
		local isUsed, pr, pg, pb = GetPlayerColor(playerId)
		if isUsed then
			r = pr
			g = pg
			b = pb
		end
	end

	local size = 32.0
	local scale = 1.0
	if height then
		scale = height/size
		size = height
	end

	local roundingRadius = 4 * scale
	local outlineThickness = 2 * scale

	UiPush()
	UiAlign("left top")

	uiDrawPlayerImage(playerId, size, size, roundingRadius, {r,g,b}, outlineThickness)

	UiPush()
	UiTranslate(size + 10 * scale, 0)
	
	if IsPlayerLocal(playerId) then
		UiColor(COLOR_YELLOW)
	elseif dim then
		UiColor(0.67, 0.67, 0.67)
	else
		UiColor(COLOR_WHITE)
	end

	UiPush()
	UiAlign("left bottom")
	local playerName = (HS.engine and HS.engine.playerName and HS.engine.playerName(playerId)) or GetPlayerName(playerId)
	local fits, displayedText = uiTextConstrained(playerName, FONT_BOLD, FONT_SIZE_20 * scale, maxWidth - (size + 10 * scale))
	local w,h,x,y = UiGetTextSize(displayedText)
	UiTranslate(0, size + y - (8 * scale))
	UiFont(FONT_BOLD, FONT_SIZE_20*scale)
	UiText(displayedText)
	UiPop()
	UiPop()

	UiPop()
end

--- @summary Draw a styled primary action button.
--- @param title string Button label text
--- @param width number Button width in pixels
--- @param disabled boolean|nil Whether the button is disabled
--- @return boolean True if the button was pressed
function uiDrawPrimaryButton(title, width, disabled)
	return uiDrawButton(title, width, {0.5608, 0.8745, 0.6588, 0.4}, COLOR_YELLOW, true, disabled)
end


--- @summary Draw a styled secondary action button.
--- @param title string Button label text
--- @param width number Button width in pixels
--- @param disabled boolean|nil Whether the button is disabled
--- @return boolean True if the button was pressed
function uiDrawSecondaryButton(title, width, disabled)
	return uiDrawButton(title, width, {0,0,0,0.2}, COLOR_YELLOW, true, disabled)
end

--- @summary Draw a generic button with configurable background, hover colors and outline.
--- @param title string Button label text
--- @param width number Button width in pixels
--- @param color table|nil RGBA background color
--- @param hoverColor table RGBA hover highlight color
--- @param outline boolean|nil Whether to draw an outline border
--- @param disabled boolean|nil Whether the button is disabled
--- @return boolean True if the button was pressed
function uiDrawButton(title, width, color, hoverColor, outline, disabled)
	local pressed = false

	local alphaScale = 1
	if disabled then
		alphaScale = 0.2
	end

	UiPush()
		if color then
			UiColor(color[1], color[2], color[3], color[4] * alphaScale)
			UiRoundedRect(width, 40, 6)
		end

		UiButtonHoverColor(unpack(hoverColor))

		if outline then
			UiButtonImageBox("ui/common/box-outline-fill-6.png", 6, 6, 1, 1, 1, 1 * alphaScale)
		end
		
		UiFont(FONT_MEDIUM, FONT_SIZE_22)
		UiColor(1,1,1,1 * alphaScale)

		if disabled then
			UiDisableInput()
		end
		if UiTextButton(title, width, 40) then
			pressed = true
		end

	UiPop()

	return pressed
end

--- @summary Draw a translucent panel with optional rounded corners.
--- @param width number Panel width in pixels
--- @param height number Panel height in pixels
--- @param radius number|nil Corner rounding radius
--- @return nil
function uiDrawPanel(width, height, radius)

	local hasRadius = radius and radius > 0

	UiPush()
		UiColor(COLOR_WHITE)
		UiBackgroundBlur(0.75)
		
		if hasRadius then
			UiRoundedRect(width, height, radius)
		else
			UiRect(width, height)
		end
	UiPop()
	
	UiPush()
		UiColor(COLOR_BLACK_TRNSP)
		
		if hasRadius then
			UiRoundedRect(width, height, radius)
		else
			UiRect(width, height)
		end
	UiPop()
end

--- @summary Draw a text panel with background and padding.
--- @param message string The message text to display
--- @param alpha number|nil Opacity of the panel
--- @return nil
function uiDrawTextPanel(message, alpha)


	local a = 1.0
	if alpha then
		a = alpha
	end

	UiPush()
	UiAlign("left top")

	UiFont(FONT_BOLD, FONT_SIZE_30)
	local w,h,x,y = UiGetTextSize(message)

	local panelWidth = w + 20
	local panelHeight = 42

	UiTranslate(-panelWidth/2,0)

	UiPush()
	UiColor(0,0,0,0.75 * a)
	UiRoundedRect(panelWidth, panelHeight, 8)
	UiPop()

	UiPush()
	
	UiTranslate(10, panelHeight - 10)
	UiColor(1,1,1,a)
	
	UiPush()
	UiAlign("left bottom")
	UiTranslate(0, y)
	UiText(message)
	UiPop()
	UiPop()

	UiPop()	
end


--- @summary Draw a panel containing text and an image icon.
--- @param message string The message text to display
--- @param imageItem table Image descriptor with path and color fields
--- @param alpha number|nil Opacity of the panel
--- @return nil
function uiDrawTextAndImagePanel(message, imageItem, alpha)
	UiPush()

		UiAlign("left top")

		local a = 1
		if alpha then
			a = alpha
		end

		local gap = 10
		local margin = 10

		UiFont(FONT_BOLD, FONT_SIZE_30)
		local w,h,x,y = UiGetTextSize(message)

		local imgSize = 24

		local panelHeight = 42
		local panelWidth = w + gap + imgSize + 2*margin

		UiTranslate(-panelWidth/2,0)

		UiPush()
		UiColor(0,0,0,0.75 * a)
		UiRoundedRect(panelWidth, panelHeight, 8)
		UiPop()

		UiPush()
		UiTranslate(10, panelHeight - 10)
		
		UiPush()
		UiColor(1,1,1,a)
		UiAlign("left bottom")
		UiTranslate(0, y)
		UiText(message)
		UiPop()

		UiPush()
		UiAlign("left bottom")
		UiTranslate(w + gap, 0)
		UiFillImage(imageItem.path)
		UiColor(imageItem.color[1], imageItem.color[2], imageItem.color[3], a)
		UiRoundedRect(imgSize, imgSize, 2)
		UiPop()

		UiPop()

	UiPop()	
end
