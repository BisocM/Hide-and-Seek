HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.admin_presets = HS.cli.admin_presets or {}

local P = HS.cli.admin_presets

local PRESET_ACCENTS = {
	classic = { 0.72, 0.80, 0.92 },
	infection = { 0.88, 0.30, 0.24 },
	stealth = { 0.28, 0.78, 0.94 },
}

--- @param key string Localization key
--- @param params table|nil Optional interpolation params
--- @return string Translated string
local function hsT(key, params)
	if HS and HS.t then
		return HS.t(key, params)
	end
	return tostring(key)
end

--- @param preset table Preset definition
--- @param settings table|nil Current match settings
--- @return boolean True if current settings match this preset's defining rules
local function isPresetActive(preset, settings)
	if type(preset) ~= "table" or type(settings) ~= "table" then return false end
	local ps = preset.settings
	if type(ps) ~= "table" then return false end
	if tonumber(settings.hideSeconds) ~= tonumber(ps.hideSeconds) then return false end
	if tonumber(settings.seekSeconds) ~= tonumber(ps.seekSeconds) then return false end
	if (settings.infectionMode == true) ~= (ps.infectionMode == true) then return false end
	if (settings.tagOnlyMode == true) ~= (ps.tagOnlyMode == true) then return false end
	if tonumber(settings.autoTauntSeconds or 0) ~= tonumber(ps.autoTauntSeconds or 0) then return false end
	if math.abs((tonumber(settings.tagRangeMeters) or 4) - (tonumber(ps.tagRangeMeters) or 4)) > 0.05 then
		return false
	end

	local curPer = type(settings.abilitiesConfig) == "table" and type(settings.abilitiesConfig.perAbility) == "table"
		and settings.abilitiesConfig.perAbility or nil
	if curPer and type(preset.abilities) == "table" then
		for abId, abDef in pairs(preset.abilities) do
			local cur = curPer[abId]
			if type(cur) == "table" and (cur.enabled == true) ~= (abDef.enabled == true) then
				return false
			end
		end
	end
	return true
end

--- @param preset table The preset definition table
--- @return table Array of short rule chip labels
local function buildRuleChips(preset)
	local s = type(preset.settings) == "table" and preset.settings or {}
	local chips = {}
	chips[#chips + 1] = hsT("hs.settings.hideSeconds.label") .. " " .. tostring(tonumber(s.hideSeconds) or 20) .. "s"
	if s.infectionMode == true then
		chips[#chips + 1] = hsT("hs.settings.infectionMode.label")
	end
	if s.tagOnlyMode == true then
		chips[#chips + 1] = hsT("hs.settings.tagOnlyMode.label")
	end
	local autoW = tonumber(s.autoTauntSeconds) or 0
	if autoW > 0 then
		chips[#chips + 1] = hsT("hs.settings.autoTauntSeconds.label") .. " " .. tostring(autoW) .. "s"
	end
	if type(preset.abilities) == "table" and preset.abilities.radar and preset.abilities.radar.enabled == false then
		chips[#chips + 1] = "No Radar"
	end
	return chips
end

--- @param preset table Preset definition
--- @param cardW number Card width in pixels
--- @param cardH number Card height in pixels
--- @param vm table|nil Current match view model
--- @param onApplied function|nil Callback invoked with newly built settings
--- @return nil
local function drawPresetCard(preset, cardW, cardH, vm, onApplied)
	local U = HS.cli.admin_ui
	local active = isPresetActive(preset, vm and vm.settings)
	local acc = PRESET_ACCENTS[preset.id] or { 0.85, 0.85, 0.90 }
	local ar, ag, ab = acc[1], acc[2], acc[3]
	local pad = 16

	UiPush()
	UiAlign("left top")
	local hovered = UiIsMouseInRect(cardW, cardH)

	-- Card frosted surface
	if active then
		UiColor(ar, ag, ab, hovered and 0.17 or 0.12)
		UiRoundedRect(cardW, cardH, 12)
		UiColor(ar, ag, ab, 0.72)
		UiRoundedRectOutline(cardW, cardH, 12, 2)
	else
		UiColor(1, 1, 1, hovered and 0.085 or 0.045)
		UiRoundedRect(cardW, cardH, 12)
		UiColor(1, 1, 1, hovered and 0.22 or 0.10)
		UiRoundedRectOutline(cardW, cardH, 12, 1)
	end

	-- Left accent bar
	UiColor(ar, ag, ab, active and 0.95 or (hovered and 0.75 or 0.45))
	UiRoundedRect(4, cardH, 2)

	UiTranslate(pad + 4, pad)
	local contentW = cardW - pad * 2 - 4

	-- Header row: preset name + active pill or apply button
	UiPush()
	UiAlign("left top")
	UiFont(FONT_BOLD, FONT_SIZE_25)
	UiTextShadow(0, 0, 0, 0.65, 1.5, 0.75)
	UiColor(COLOR_WHITE)
	UiText(hsT(preset.nameKey))
	UiPop()

	local btnW = 112
	local btnH = 34
	UiPush()
	UiTranslate(contentW - btnW, -2)
	if active then
		-- Active status badge (still clickable to re-sync defaults)
		if U and U.pillButton and U.pillButton(hsT("hs.ui.adminMenu.activePreset"), btnW, btnH, { accent = { 0.28, 0.84, 0.50 }, active = true, fontSize = FONT_SIZE_18 }) then
			local nextSettings = HS.presets.buildSettings and HS.presets.buildSettings(preset.id, vm and vm.settings) or nil
			if type(nextSettings) == "table" then
				if HS.settings and HS.settings.writeSavegameSettings then
					HS.settings.writeSavegameSettings(HS.persist, nextSettings)
				end
				if type(_hud) == "table" and type(_hud.settings) == "table" then
					_hud.settings.initiated = false
				end
				if type(onApplied) == "function" then
					onApplied(nextSettings)
				end
			end
			local pid = vm and vm.me and vm.me.id or 0
			if HS.app and HS.app.commands and HS.app.commands.applyPreset and pid > 0 then
				HS.app.commands.applyPreset(preset.id, pid)
			end
		end
	elseif U and U.pillButton and U.pillButton(hsT("hs.ui.adminMenu.applyPreset"), btnW, btnH, { accent = acc, active = false, fontSize = FONT_SIZE_18 }) then
		local nextSettings = HS.presets.buildSettings and HS.presets.buildSettings(preset.id, vm and vm.settings) or nil
		if type(nextSettings) == "table" then
			if HS.settings and HS.settings.writeSavegameSettings then
				HS.settings.writeSavegameSettings(HS.persist, nextSettings)
			end
			if type(_hud) == "table" and type(_hud.settings) == "table" then
				_hud.settings.initiated = false
			end
			if type(onApplied) == "function" then
				onApplied(nextSettings)
			end
		end
		local pid = vm and vm.me and vm.me.id or 0
		if HS.app and HS.app.commands and HS.app.commands.applyPreset and pid > 0 then
			HS.app.commands.applyPreset(preset.id, pid)
		end
	end
	UiPop()

	-- Description
	UiPush()
	UiAlign("left top")
	UiTranslate(0, 38)
	UiFont("regular.ttf", FONT_SIZE_18)
	UiColor(0.82, 0.85, 0.90, 0.90)
	UiWordWrap(contentW)
	UiText(hsT(preset.descKey))
	UiPop()

	-- Rule chips along bottom edge
	local chips = buildRuleChips(preset)
	UiPush()
	UiTranslate(0, cardH - pad * 2 - 26)
	local cx = 0
	for c = 1, #chips do
		local chipText = chips[c]
		UiFont("regular.ttf", FONT_SIZE_14)
		local tw = UiGetTextSize(chipText)
		local chipW = math.min(contentW - cx, math.max(52, tw + 18))
		if cx + chipW <= contentW + 1 and chipW >= 40 then
			UiPush()
			UiTranslate(cx, 0)
			UiColor(ar, ag, ab, 0.16)
			UiRoundedRect(chipW, 24, 6)
			UiColor(ar, ag, ab, 0.38)
			UiRoundedRectOutline(chipW, 24, 6, 1)
			UiPush()
			UiAlign("center middle")
			UiTranslate(chipW * 0.5, 12)
			UiColor(1, 1, 1, 0.92)
			UiFont("regular.ttf", FONT_SIZE_14)
			UiText(chipText)
			UiPop()
			UiPop()
			cx = cx + chipW + 6
		end
	end
	UiPop()

	UiPop()
end

--- @summary Draw the Presets tab as a crisp 2x2 grid of frosted glass cards.
--- @param innerW number Available content width in pixels
--- @param vm table|nil Current match view model
--- @param onApplied function|nil Optional callback invoked with the newly built settings table
--- @return number Total content height rendered
function P.draw(innerW, vm, onApplied)
	local yCursor = 0

	UiPush()
	UiAlign("left top")
	UiFont("regular.ttf", FONT_SIZE_18)
	UiColor(0.74, 0.78, 0.84, 0.88)
	UiText(hsT("hs.ui.adminMenu.presetsNote"))
	UiPop()
	UiTranslate(0, 32)
	yCursor = yCursor + 32

	local list = (HS.presets and HS.presets.list and HS.presets.list()) or {}
	local gap = 14
	local cols = (#list % 2 == 0 and innerW >= 620) and 2 or 1
	local cardW = math.floor((innerW - gap * (cols - 1)) / cols)
	local cardH = (cols == 1) and 126 or 166

	local rowY = 0
	for i = 1, #list do
		local col = (i - 1) % cols
		local row = math.floor((i - 1) / cols)
		local cx = col * (cardW + gap)
		local cy = row * (cardH + gap)
		rowY = cy + cardH

		UiPush()
		UiTranslate(cx, cy)
		drawPresetCard(list[i], cardW, cardH, vm, onApplied)
		UiPop()
	end

	return yCursor + rowY + 8
end
