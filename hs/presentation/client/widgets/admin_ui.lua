HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.admin_ui = HS.cli.admin_ui or {}

local U = HS.cli.admin_ui

U._iconCache = U._iconCache or {}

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

--- @summary Play the subtle UI click sound.
--- @return nil
function U.clickSound()
	if HS.engine and HS.engine.uiSound then
		HS.engine.uiSound("ui/common/click.ogg")
	elseif type(UiSound) == "function" then
		UiSound("ui/common/click.ogg")
	end
end

--- @summary Return RGB accent color for a team/assignment value (0=off, 1=seekers, 2=hiders, 3=both).
--- @param value number Assignment or team code (0..3)
--- @return number r Red channel
--- @return number g Green channel
--- @return number b Blue channel
function U.teamAccent(value)
	local v = tonumber(value) or 0
	if v == 1 then
		local c = (HS.engine and HS.engine.teamColor and HS.engine.teamColor(HS.const.TEAM_SEEKERS)) or { 0.85, 0.28, 0.22 }
		return tonumber(c[1]) or 0.85, tonumber(c[2]) or 0.28, tonumber(c[3]) or 0.22
	elseif v == 2 then
		local c = (HS.engine and HS.engine.teamColor and HS.engine.teamColor(HS.const.TEAM_HIDERS)) or { 0.24, 0.58, 0.88 }
		return tonumber(c[1]) or 0.24, tonumber(c[2]) or 0.58, tonumber(c[3]) or 0.88
	elseif v == 3 then
		return 0.94, 0.78, 0.32
	end
	return 0.52, 0.56, 0.62
end

--- @summary Draw a subtle hairline divider matching the mod's glass panels.
--- @param width number Divider width in pixels
--- @param alpha number|nil Opacity (defaults to 0.12)
--- @return nil
function U.divider(width, alpha)
	UiPush()
	UiColor(1, 1, 1, tonumber(alpha) or 0.12)
	UiRect(width, 1)
	UiPop()
end

--- @summary Draw a dark obsidian frosted glass container surface matching the scoreboard.
--- @param w number Width in pixels
--- @param h number Height in pixels
--- @param radius number Corner rounding radius
--- @param alpha number|nil Opacity multiplier
--- @return nil
function U.glassPanel(w, h, radius, alpha)
	local a = clamp(tonumber(alpha) or 1.0, 0, 1)
	UiPush()
	UiColor(0.04, 0.05, 0.08, 0.88 * a)
	if type(UiBackgroundBlur) == "function" then
		UiBackgroundBlur(0.65)
	end
	UiRoundedRect(w, h, radius)
	UiColor(1, 1, 1, 0.12 * a)
	UiRoundedRectOutline(w, h, radius, 2)
	UiPop()
end

--- @param w number Hitbox width
--- @param h number Hitbox height
--- @return boolean True if clicked
local function blankButton(w, h)
	if type(UiBlankButton) == "function" then
		return UiBlankButton(w, h) == true
	end
	if type(UiTextButton) == "function" then
		return UiTextButton("", w, h) == true
	end
	return false
end

--- @summary Draw a compact clickable pill button with optional accent tint.
--- @param label string Button text
--- @param w number Width in pixels
--- @param h number Height in pixels
--- @param opts table|nil Optional { accent = {r,g,b}, active = bool, fontSize = num, muted = bool }
--- @return boolean True if clicked
function U.pillButton(label, w, h, opts)
	opts = type(opts) == "table" and opts or {}
	local active = opts.active == true
	local muted = opts.muted == true
	local accent = type(opts.accent) == "table" and opts.accent or nil
	local ar = accent and (tonumber(accent[1]) or 1) or 1.0
	local ag = accent and (tonumber(accent[2]) or 1) or 1.0
	local ab = accent and (tonumber(accent[3]) or 1) or 1.0
	local fontSize = tonumber(opts.fontSize) or FONT_SIZE_18
	local radius = math.min(8, math.floor(h * 0.35))

	local clicked = false
	UiPush()
	UiAlign("left top")
	local hovered = UiIsMouseInRect(w, h)

	if active then
		UiColor(ar, ag, ab, hovered and 0.34 or 0.25)
		UiRoundedRect(w, h, radius)
		UiColor(ar, ag, ab, hovered and 0.90 or 0.72)
		UiRoundedRectOutline(w, h, radius, 2)
	elseif accent then
		UiColor(ar, ag, ab, hovered and 0.22 or 0.10)
		UiRoundedRect(w, h, radius)
		UiColor(ar, ag, ab, hovered and 0.65 or 0.32)
		UiRoundedRectOutline(w, h, radius, 1)
	else
		UiColor(1, 1, 1, hovered and 0.14 or 0.06)
		UiRoundedRect(w, h, radius)
		UiColor(1, 1, 1, hovered and 0.28 or 0.12)
		UiRoundedRectOutline(w, h, radius, 1)
	end

	-- Invisible full-bounds button click catcher
	UiPush()
	if blankButton(w, h) then
		U.clickSound()
		clicked = true
	end
	UiPop()

	-- Centered crisp label
	UiPush()
	UiAlign("center middle")
	UiTranslate(w * 0.5, h * 0.5)
	UiFont(active and FONT_BOLD or FONT_MEDIUM, fontSize)
	if active then
		UiTextShadow(0, 0, 0, 0.70, 1.5, 0.75)
		UiColor(1, 1, 1, 1.0)
	elseif hovered then
		UiColor(1, 1, 1, 0.96)
	elseif muted then
		UiColor(0.62, 0.65, 0.70, 0.75)
	else
		UiColor(0.84, 0.87, 0.91, 0.92)
	end
	if type(uiDrawTextEllipsis) == "function" then
		uiDrawTextEllipsis(tostring(label or ""), active and FONT_BOLD or FONT_MEDIUM, fontSize, math.max(10, w - 10), 1)
	else
		UiText(tostring(label or ""))
	end
	UiPop()

	UiPop()
	return clicked
end

--- @summary Draw a 1-click segmented pill bar where every option is directly selectable.
--- @param options table Array of { label = string, value = any, accent = {r,g,b}|nil }
--- @param currentValue any Currently selected option value
--- @param totalW number Total bar width in pixels
--- @param h number Bar height in pixels
--- @param opts table|nil Optional { fontSize = num, dimmed = bool }
--- @return any The selected value after click (unchanged if not clicked)
--- @return boolean True if the user changed the selection
function U.segmentedPills(options, currentValue, totalW, h, opts)
	local count = type(options) == "table" and #options or 0
	if count == 0 then return currentValue, false end

	opts = type(opts) == "table" and opts or {}
	local dimmed = opts.dimmed == true
	local fontSize = tonumber(opts.fontSize) or FONT_SIZE_18
	local pad = 3
	local gap = 3
	local innerW = math.max(count * 20, totalW - pad * 2)
	local segW = (innerW - gap * (count - 1)) / count
	local segH = math.max(16, h - pad * 2)

	local selected = currentValue
	local changed = false

	UiPush()
	UiAlign("left top")
	-- Outer frosted trough
	UiColor(0, 0, 0, dimmed and 0.22 or 0.36)
	UiRoundedRect(totalW, h, 8)
	UiColor(1, 1, 1, dimmed and 0.06 or 0.11)
	UiRoundedRectOutline(totalW, h, 8, 1)

	UiTranslate(pad, pad)
	for i = 1, count do
		local opt = options[i]
		local isSel = (opt.value == currentValue)
			or (tonumber(opt.value) ~= nil and tonumber(currentValue) ~= nil and math.abs(tonumber(opt.value) - tonumber(currentValue)) < 0.001)
		local ox = (i - 1) * (segW + gap)

		UiPush()
		UiTranslate(ox, 0)
		local hovered = UiIsMouseInRect(segW, segH)
		local acc = type(opt.accent) == "table" and opt.accent or nil
		local ar = acc and (tonumber(acc[1]) or 1.0) or 0.95
		local ag = acc and (tonumber(acc[2]) or 1.0) or 0.85
		local ab = acc and (tonumber(acc[3]) or 0.4) or 0.35

		if isSel then
			local mult = dimmed and 0.45 or 1.0
			UiColor(ar, ag, ab, (hovered and 0.38 or 0.28) * mult)
			UiRoundedRect(segW, segH, 6)
			UiColor(ar, ag, ab, 0.82 * mult)
			UiRoundedRectOutline(segW, segH, 6, 1.5)
		elseif hovered then
			UiColor(1, 1, 1, 0.10)
			UiRoundedRect(segW, segH, 6)
		end

		UiPush()
		if blankButton(segW, segH) then
			U.clickSound()
			if not isSel then
				selected = opt.value
				changed = true
			end
		end
		UiPop()

		UiPush()
		UiAlign("center middle")
		UiTranslate(segW * 0.5, segH * 0.5)
		UiFont(isSel and FONT_BOLD or "regular.ttf", fontSize)
		if isSel then
			UiTextShadow(0, 0, 0, 0.75, 1.5, 0.75)
			UiColor(1, 1, 1, dimmed and 0.55 or 1.0)
		elseif hovered then
			UiColor(1, 1, 1, 0.92)
		else
			UiColor(0.70, 0.74, 0.80, dimmed and 0.40 or 0.78)
		end
		if type(uiDrawTextEllipsis) == "function" then
			uiDrawTextEllipsis(tostring(opt.label or ""), isSel and FONT_BOLD or "regular.ttf", fontSize, math.max(8, segW - 6), 1)
		else
			UiText(tostring(opt.label or ""))
		end
		UiPop()

		UiPop()
	end
	UiPop()

	return selected, changed
end

--- @summary Draw a compact clickable toggle switch pill with label and glowing indicator dot.
--- @param label string Toggle title
--- @param isOn boolean Current toggle state
--- @param w number Pill width in pixels
--- @param h number Pill height in pixels
--- @return boolean True if clicked
function U.switchPill(label, isOn, w, h)
	local clicked = false
	UiPush()
	UiAlign("left top")
	local hovered = UiIsMouseInRect(w, h)

	if isOn then
		UiColor(0.24, 0.72, 0.44, hovered and 0.24 or 0.16)
		UiRoundedRect(w, h, 10)
		UiColor(0.32, 0.85, 0.52, hovered and 0.75 or 0.52)
		UiRoundedRectOutline(w, h, 10, 1.5)
	else
		UiColor(1, 1, 1, hovered and 0.10 or 0.045)
		UiRoundedRect(w, h, 10)
		UiColor(1, 1, 1, hovered and 0.24 or 0.11)
		UiRoundedRectOutline(w, h, 10, 1)
	end

	UiPush()
	if blankButton(w, h) then
		U.clickSound()
		clicked = true
	end
	UiPop()

	-- Label left
	UiPush()
	UiAlign("left middle")
	UiTranslate(14, h * 0.5)
	UiFont(FONT_MEDIUM, FONT_SIZE_20)
	UiColor(1, 1, 1, isOn and 0.98 or 0.78)
	if type(uiDrawTextEllipsis) == "function" then
		uiDrawTextEllipsis(label, FONT_MEDIUM, FONT_SIZE_20, math.max(40, w - 78), 1)
	else
		UiText(label)
	end
	UiPop()

	-- Toggle track + thumb right
	local trackW, trackH = 44, 22
	UiPush()
	UiAlign("left middle")
	UiTranslate(w - trackW - 12, h * 0.5)
	if isOn then
		UiColor(0.26, 0.82, 0.48, 0.90)
	else
		UiColor(0.32, 0.35, 0.40, 0.85)
	end
	UiRoundedRect(trackW, trackH, trackH * 0.5)

	local knob = trackH - 6
	UiTranslate(isOn and (trackW - knob - 3) or 3, 0)
	UiColor(1, 1, 1, 0.98)
	UiRoundedRect(knob, knob, knob * 0.5)
	UiPop()

	UiPop()
	return clicked
end

--- @summary Draw the top segmented pill navigation bar for the admin menu.
--- @param tabs table Array of tab label strings
--- @param activeIdx number Active 1-based tab index
--- @param totalW number Total bar width in pixels
--- @return number Updated 1-based active tab index
function U.tabBar(tabs, activeIdx, totalW)
	local count = type(tabs) == "table" and #tabs or 0
	if count == 0 then return activeIdx end

	local barH = 42
	local pad = 4
	local gap = 6
	local tabW = (totalW - pad * 2 - gap * (count - 1)) / count
	local tabH = barH - pad * 2

	UiPush()
	UiAlign("left top")
	UiColor(0, 0, 0, 0.34)
	UiRoundedRect(totalW, barH, 10)
	UiColor(1, 1, 1, 0.10)
	UiRoundedRectOutline(totalW, barH, 10, 1)

	UiTranslate(pad, pad)
	for i = 1, count do
		local isActive = (i == activeIdx)
		UiPush()
		UiTranslate((i - 1) * (tabW + gap), 0)
		local hovered = UiIsMouseInRect(tabW, tabH)

		if isActive then
			UiColor(1, 1, 1, 0.15)
			UiRoundedRect(tabW, tabH, 7)
			UiColor(1, 1, 1, 0.22)
			UiRoundedRectOutline(tabW, tabH, 7, 1)
			-- Crisp bottom accent line
			UiPush()
			UiTranslate(tabW * 0.25, tabH - 3)
			UiColor(COLOR_YELLOW[1], COLOR_YELLOW[2], COLOR_YELLOW[3], 0.95)
			UiRoundedRect(tabW * 0.5, 3, 2)
			UiPop()
		elseif hovered then
			UiColor(1, 1, 1, 0.07)
			UiRoundedRect(tabW, tabH, 7)
		end

		UiPush()
		if blankButton(tabW, tabH) then
			U.clickSound()
			activeIdx = i
		end
		UiPop()

		UiPush()
		UiAlign("center middle")
		UiTranslate(tabW * 0.5, tabH * 0.5)
		UiFont(isActive and FONT_BOLD or FONT_MEDIUM, FONT_SIZE_20)
		if isActive then
			UiTextShadow(0, 0, 0, 0.70, 1.5, 0.75)
			UiColor(1, 1, 1, 1.0)
		elseif hovered then
			UiColor(1, 1, 1, 0.92)
		else
			UiColor(0.68, 0.72, 0.78, 0.85)
		end
		UiText(tostring(tabs[i] or ""))
		UiPop()

		UiPop()
	end
	UiPop()

	return activeIdx
end

--- @summary Draw an ability icon chip matching the in-game sidebar aesthetic.
--- @param iconPath string|nil Image path (e.g. "MOD/ui/icons/dash.png")
--- @param size number Square chip size in pixels
--- @param teamCode number Team/assignment code (0=off, 1=seekers, 2=hiders, 3=both)
--- @param enabled boolean Whether the ability is currently enabled
--- @return nil
function U.abilityIconChip(iconPath, size, teamCode, enabled)
	local r, g, b = U.teamAccent(enabled and teamCode or 0)
	local radius = 8

	UiPush()
	UiAlign("left top")
	UiColor(0, 0, 0, enabled and 0.42 or 0.30)
	UiRoundedRect(size, size, radius)

	if enabled then
		UiColor(r, g, b, 0.20)
		UiRoundedRect(size, size, radius)
		UiColor(r, g, b, 0.65)
		UiRoundedRectOutline(size, size, radius, 2)
	else
		UiColor(0.85, 0.22, 0.22, 0.10)
		UiRoundedRect(size, size, radius)
		UiColor(0.65, 0.25, 0.25, 0.38)
		UiRoundedRectOutline(size, size, radius, 1.5)
	end

	local path = tostring(iconPath or "")
	if path ~= "" then
		local hasImg = U._iconCache[path]
		if hasImg == nil then
			hasImg = (type(UiHasImage) ~= "function") or (HS.engine and HS.engine.uiHasImage and HS.engine.uiHasImage(path)) == true
			U._iconCache[path] = hasImg
		end
		if hasImg then
			local dim = math.max(1, tonumber((HS.ui and HS.ui.primitives and HS.ui.primitives.iconDim and HS.ui.primitives.iconDim(path)) or 256) or 256)
			UiPush()
			UiAlign("center middle")
			UiTranslate(size * 0.5, size * 0.5)
			UiColor(1, 1, 1, enabled and 0.95 or 0.30)
			UiScale((size * 0.62) / dim)
			UiImage(path)
			UiPop()
		end
	end

	UiPop()
end

--- @summary Draw a subtle vertical scrollbar thumb when content exceeds the visible viewport.
--- @param viewH number Visible scroll window height
--- @param maxScroll number Maximum positive scroll distance (contentH - viewH)
--- @param scrollOffset number Current scroll offset (<= 0)
--- @return nil
function U.scrollbar(viewH, maxScroll, scrollOffset)
	if maxScroll <= 2 or viewH <= 20 then return end
	local totalH = viewH + maxScroll
	local thumbH = math.max(28, math.floor(viewH * (viewH / totalH)))
	local frac = clamp(-(tonumber(scrollOffset) or 0) / maxScroll, 0, 1)
	local thumbY = math.floor(frac * (viewH - thumbH))

	UiPush()
	UiAlign("left top")
	UiColor(1, 1, 1, 0.06)
	UiRoundedRect(5, viewH, 3)
	UiTranslate(0, thumbY)
	UiColor(1, 1, 1, 0.30)
	UiRoundedRect(5, thumbH, 3)
	UiPop()
end
