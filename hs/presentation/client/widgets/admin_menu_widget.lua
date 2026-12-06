HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.admin_menu = HS.cli.admin_menu or {}

local A = HS.cli.admin_menu

local TAB_LOADOUT = 1
local TAB_ABILITIES = 2
local TAB_PRESETS = 3

A._state = A._state or {
	open = false,
	activeTab = TAB_LOADOUT,
	loadoutScroll = 0,
	loadoutContentH = 0,
	edit = nil,
	nameCache = {},
	abilitiesScroll = 0,
	abilitiesContentH = 0,
	abilitiesEdit = nil,
	presetsScroll = 0,
	presetsContentH = 0,
	dirty = false,
	lastChangeAt = 0,
	lastPushAt = 0,
	pushDelay = 0.12,
}

--- @param f any Value to test
--- @return boolean True if f is a function
local function isFn(f) return type(f) == "function" end

--- @param key string Localization key
--- @param params table|nil Optional interpolation params
--- @return string Localized text
local function hsT(key, params)
	if HS and HS.t then
		return HS.t(key, params)
	end
	return tostring(key)
end

--- @return number Current monotonic timestamp
local function now()
	return (HS.util and HS.util.now and HS.util.now()) or 0
end

--- @param toolId string Tool identifier
--- @return string Display name resolved from game registry or fallback ID
local function toolDisplayName(toolId)
	toolId = tostring(toolId or "")
	if toolId == "" then return "?" end
	if A._state.nameCache and A._state.nameCache[toolId] then
		return A._state.nameCache[toolId]
	end
	local k = "game.tool." .. toolId .. ".name"
	if isFn(HasKey) and HasKey(k) == true and isFn(GetString) then
		local v = tostring(GetString(k) or "")
		if v ~= "" then
			if A._state.nameCache then A._state.nameCache[toolId] = v end
			return v
		end
	end
	local pretty = toolId:gsub("_", " ")
	pretty = pretty:sub(1, 1):upper() .. pretty:sub(2)
	if A._state.nameCache then A._state.nameCache[toolId] = pretty end
	return pretty
end

--- @param abilityId string Ability identifier
--- @return string Human-friendly title-cased display name
local function abilityDisplayName(abilityId)
	local s = tostring(abilityId or ""):gsub("_", " ")
	return (s:gsub("(%a)([%w']*)", function(first, rest)
		return string.upper(first) .. rest
	end))
end

--- @return nil
local function markDirty()
	A._state.dirty = true
	A._state.lastChangeAt = now()
end

--- @param scrollKey string Scroll state key
--- @param contentKey string Max scroll content key
--- @return nil
local function handleScroll(scrollKey, contentKey)
	local wheel = isFn(InputValue) and (tonumber(InputValue("mousewheel")) or 0) or 0
	if wheel ~= 0 then
		local nextScroll = (A._state[scrollKey] or 0) + wheel * 56
		if nextScroll > 0 then nextScroll = 0 end
		local maxScroll = math.max(0, A._state[contentKey] or 0)
		if nextScroll < -maxScroll then nextScroll = -maxScroll end
		A._state[scrollKey] = nextScroll
	end
end

--- @param vm table|nil Current match view model
--- @return nil
local function ensureLoadoutState(vm)
	local base = (vm and vm.settings and vm.settings.loadout) or nil
	local lo = (HS.loadout and HS.loadout.normalize and HS.loadout.normalize(base or {}))
		or { enabled = false, tools = {}, assign = {} }

	if type(lo.tools) ~= "table" or #lo.tools == 0 then
		if HS.loadout and HS.loadout.readPersist then
			local persisted = HS.loadout.readPersist(HS.persist, { discoverIfMissing = true })
			if persisted and type(persisted.tools) == "table" and #persisted.tools > 0 then
				lo.enabled = persisted.enabled == true
				lo.infiniteAmmo = persisted.infiniteAmmo == true
				lo.tools = persisted.tools
				lo.assign = persisted.assign
			end
		end
	end
	if (type(lo.tools) ~= "table" or #lo.tools == 0) and HS.loadout and HS.loadout.discoverTools then
		lo.tools = HS.loadout.discoverTools()
	end
	lo = (HS.loadout and HS.loadout.normalize and HS.loadout.normalize(lo)) or lo
	A._state.edit = lo
	A._state.loadoutScroll = 0
	A._state.loadoutContentH = 0
	A._state.nameCache = {}
end

--- @param vm table|nil Current match view model
--- @return nil
local function ensureAbilitiesState(vm)
	local base = (vm and vm.settings and vm.settings.abilitiesConfig) or nil
	local AC = HS.abilities_config
	local hasBase = type(base) == "table" and type(base.perAbility) == "table" and next(base.perAbility) ~= nil
	local cfg
	if hasBase then
		cfg = (AC and AC.normalize and AC.normalize(base)) or base
	elseif AC and AC.readPersist then
		cfg = AC.readPersist(HS.persist)
	elseif AC and AC.defaults then
		cfg = AC.defaults()
	else
		cfg = { perAbility = {} }
	end
	A._state.abilitiesEdit = cfg
	A._state.abilitiesScroll = 0
	A._state.abilitiesContentH = 0
end

--- @param vm table Match view model
--- @return nil
local function pushToServer(vm)
	if not vm or not vm.me or vm.me.isHost ~= true then return end

	if A._state.edit and HS.loadout and HS.loadout.normalize then
		local lo = HS.loadout.normalize(A._state.edit)
		A._state.edit = lo
		if HS.app and HS.app.commands and HS.app.commands.updateLoadout then
			HS.app.commands.updateLoadout(lo, vm.me.id)
		end
		if HS.loadout and HS.loadout.writePersist then
			HS.loadout.writePersist(HS.persist, lo)
		end
	end

	local AC = HS.abilities_config
	if A._state.abilitiesEdit and AC and AC.normalize then
		local cfg = AC.normalize(A._state.abilitiesEdit)
		A._state.abilitiesEdit = cfg
		if HS.app and HS.app.commands and HS.app.commands.updateAbilitiesConfig then
			HS.app.commands.updateAbilitiesConfig(cfg, vm.me.id)
		end
		if AC.writePersist then
			AC.writePersist(HS.persist, cfg)
		end
	end

	A._state.dirty = false
	A._state.lastPushAt = now()
end

--- @return table 4-way color-coded segmented options (Off / Seekers / Hiders / Both)
local function teamSegmentOptions()
	local U = HS.cli.admin_ui
	local sr, sg, sb = U.teamAccent(1)
	local hr, hg, hb = U.teamAccent(2)
	local br, bg, bb = U.teamAccent(3)
	return {
		{ label = hsT("hs.common.off"), value = 0, accent = { 0.55, 0.58, 0.64 } },
		{ label = hsT("hs.team.seekers"), value = 1, accent = { sr, sg, sb } },
		{ label = hsT("hs.team.hiders"), value = 2, accent = { hr, hg, hb } },
		{ label = hsT("hs.abilities.teamBoth"), value = 3, accent = { br, bg, bb } },
	}
end

--- @param value number Assignment value to apply to every discovered tool
--- @return nil
local function bulkSetAll(value)
	if not A._state.edit or type(A._state.edit.tools) ~= "table" then return end
	local v = (HS.loadout and HS.loadout.clampAssign and HS.loadout.clampAssign(value)) or (tonumber(value) or 0)
	A._state.edit.assign = A._state.edit.assign or {}
	for i = 1, #A._state.edit.tools do
		A._state.edit.assign[A._state.edit.tools[i]] = v
	end
	markDirty()
end

--- @return nil
local function refreshTools()
	if not (HS.loadout and HS.loadout.discoverTools) or not A._state.edit then return end
	A._state.edit.tools = HS.loadout.discoverTools()
	A._state.edit = HS.loadout.normalize(A._state.edit)
	markDirty()
end

--- @param lo table Loadout edit state
--- @param innerW number Available viewport width
--- @return number Total rendered height
local function drawLoadoutTab(lo, innerW)
	local U = HS.cli.admin_ui
	local y = 0
	local segOpts = teamSegmentOptions()

	-- Row 1: Two side-by-side switch pills (Enforcement + Infinite Ammo)
	local swGap = 12
	local swW = math.floor((innerW - swGap) * 0.5)
	local swH = 44
	if U.switchPill(hsT("hs.ui.adminMenu.enforcement"), lo.enabled == true, swW, swH) then
		lo.enabled = not (lo.enabled == true)
		markDirty()
	end
	UiPush()
	UiTranslate(swW + swGap, 0)
	if U.switchPill(hsT("hs.ui.adminMenu.infiniteAmmo"), lo.infiniteAmmo == true, swW, swH) then
		lo.infiniteAmmo = not (lo.infiniteAmmo == true)
		markDirty()
	end
	UiPop()
	y = y + swH + 12
	UiTranslate(0, swH + 12)

	-- Row 2: Compact bulk toolbar (Refresh left, Set-all colored pills right)
	local barH = 34
	local refreshW = 148
	if U.pillButton(hsT("hs.ui.adminMenu.refreshTools"), refreshW, barH, { fontSize = FONT_SIZE_18 }) then
		refreshTools()
	end

	local bulkGap = 6
	local bulkW = math.min(112, math.max(72, math.floor((innerW - refreshW - 96 - bulkGap * 3) / 4)))
	local bulkTotalW = bulkW * 4 + bulkGap * 3
	local bulkStartX = innerW - bulkTotalW

	UiPush()
	UiAlign("right middle")
	UiTranslate(bulkStartX - 10, barH * 0.5)
	UiFont("regular.ttf", FONT_SIZE_18)
	UiColor(0.68, 0.72, 0.78, 0.85)
	UiText(hsT("hs.ui.adminMenu.setAll"))
	UiPop()

	for i = 1, 4 do
		local opt = segOpts[i]
		UiPush()
		UiTranslate(bulkStartX + (i - 1) * (bulkW + bulkGap), 0)
		if U.pillButton(opt.label, bulkW, barH, { accent = opt.accent, fontSize = FONT_SIZE_18 }) then
			bulkSetAll(opt.value)
		end
		UiPop()
	end
	y = y + barH + 12
	UiTranslate(0, barH + 12)

	-- Subtle hint if loadout enforcement is off
	if lo.enabled ~= true then
		local hintH = 30
		UiPush()
		UiColor(1.0, 0.82, 0.32, 0.10)
		UiRoundedRect(innerW, hintH, 8)
		UiColor(1.0, 0.82, 0.32, 0.28)
		UiRoundedRectOutline(innerW, hintH, 8, 1)
		UiAlign("left middle")
		UiTranslate(12, hintH * 0.5)
		UiFont("regular.ttf", FONT_SIZE_18)
		UiColor(1.0, 0.90, 0.55, 0.92)
		UiText(hsT("hs.ui.adminMenu.enforcementHint"))
		UiPop()
		y = y + hintH + 10
		UiTranslate(0, hintH + 10)
	end

	U.divider(innerW, 0.10)
	y = y + 10
	UiTranslate(0, 10)

	-- Tool rows with 1-click 4-way color-coded segmented pills
	local rowH = 42
	local rowGap = 6
	local segW = math.min(410, math.max(280, math.floor(innerW * 0.48)))
	local nameW = math.max(100, innerW - segW - 36)
	local tools = (type(lo.tools) == "table") and lo.tools or {}
	lo.assign = lo.assign or {}
	local dimmed = lo.enabled ~= true

	for i = 1, #tools do
		local id = tools[i]
		local cur = lo.assign[id]
		if cur == nil and HS.loadout and HS.loadout.defaultAssignFor then
			cur = HS.loadout.defaultAssignFor(id)
		end
		cur = (HS.loadout and HS.loadout.clampAssign and HS.loadout.clampAssign(cur)) or (tonumber(cur) or 0)
		local ar, ag, ab = U.teamAccent(cur)

		UiPush()
		local hovered = UiIsMouseInRect(innerW, rowH)
		UiColor(1, 1, 1, hovered and 0.08 or (i % 2 == 0 and 0.035 or 0.018))
		UiRoundedRect(innerW, rowH, 8)

		-- Left team accent indicator dot
		UiPush()
		UiTranslate(12, (rowH - 8) * 0.5)
		UiColor(ar, ag, ab, dimmed and 0.38 or (cur == 0 and 0.40 or 0.95))
		UiRoundedRect(8, 8, 4)
		UiPop()

		-- Tool name
		UiPush()
		UiAlign("left middle")
		UiTranslate(28, rowH * 0.5)
		UiColor(1, 1, 1, dimmed and 0.55 or (cur == 0 and 0.58 or 0.96))
		if type(uiDrawTextEllipsis) == "function" then
			uiDrawTextEllipsis(toolDisplayName(id), FONT_MEDIUM, FONT_SIZE_20, nameW, 1)
		else
			UiFont(FONT_MEDIUM, FONT_SIZE_20)
			UiText(toolDisplayName(id))
		end
		UiPop()

		-- 1-click segmented team selector
		UiPush()
		UiTranslate(innerW - segW - 6, 4)
		local newV, changed = U.segmentedPills(segOpts, cur, segW, rowH - 8, { fontSize = FONT_SIZE_14, dimmed = dimmed })
		if changed then
			lo.assign[id] = (HS.loadout and HS.loadout.clampAssign and HS.loadout.clampAssign(newV)) or newV
			markDirty()
		end
		UiPop()

		UiPop()
		y = y + rowH + rowGap
		UiTranslate(0, rowH + rowGap)
	end

	return y + 4
end

--- @param cfg table Abilities edit state
--- @param innerW number Available viewport width
--- @return number Total rendered height
local function drawAbilitiesTab(cfg, innerW)
	local U = HS.cli.admin_ui
	local AC = HS.abilities_config
	local list = (HS.abilities and HS.abilities.list and HS.abilities.list()) or {}
	local y = 0

	-- Header bar with column hints + Reset defaults button
	local headerH = 34
	UiPush()
	UiAlign("left middle")
	UiTranslate(2, headerH * 0.5)
	UiFont(FONT_BOLD, FONT_SIZE_20)
	UiColor(1, 1, 1, 0.88)
	UiText(hsT("hs.ui.adminMenu.abilitiesTitle"))
	UiPop()

	local resetW = 156
	UiPush()
	UiTranslate(innerW - resetW, 0)
	if U.pillButton(hsT("hs.ui.adminMenu.resetAbilities"), resetW, headerH, { fontSize = FONT_SIZE_18 }) then
		if AC and AC.defaults then
			A._state.abilitiesEdit = AC.defaults()
			markDirty()
		end
	end
	UiPop()
	y = y + headerH + 10
	UiTranslate(0, headerH + 10)

	if #list == 0 then
		return y + 20
	end

	cfg.perAbility = cfg.perAbility or {}
	local teamOpts = teamSegmentOptions()
	local rowH = 62
	local rowGap = 8
	local iconSize = 44

	-- Responsive column widths for single-row cards
	local cdW = math.min(255, math.max(195, math.floor(innerW * 0.28)))
	local teamW = math.min(340, math.max(255, math.floor(innerW * 0.38)))
	local gapCol = 10
	local nameX = 12 + iconSize + 12
	local nameW = math.max(90, innerW - nameX - teamW - cdW - gapCol * 2 - 12)

	for i = 1, #list do
		local def = list[i]
		local id = tostring(def.id or "")
		if not cfg.perAbility[id] then
			cfg.perAbility[id] = (AC and AC.defaultForAbility and AC.defaultForAbility(def))
				or { enabled = true, team = 2, cooldownSeconds = 8 }
		end
		local abCfg = cfg.perAbility[id]
		local enabled = abCfg.enabled == true
		local teamCode = tonumber(abCfg.team) or 2
		local activeSel = enabled and teamCode or 0
		local ar, ag, ab = U.teamAccent(activeSel)

		UiPush()
		local hovered = UiIsMouseInRect(innerW, rowH)
		UiColor(1, 1, 1, hovered and 0.085 or 0.042)
		UiRoundedRect(innerW, rowH, 10)
		UiColor(ar, ag, ab, enabled and (hovered and 0.45 or 0.22) or 0.12)
		UiRoundedRectOutline(innerW, rowH, 10, 1)

		-- Ability icon chip
		UiPush()
		UiTranslate(10, (rowH - iconSize) * 0.5)
		U.abilityIconChip(def.icon, iconSize, teamCode, enabled)
		UiPop()

		-- Ability name
		UiPush()
		UiAlign("left middle")
		UiTranslate(nameX, rowH * 0.5)
		UiColor(1, 1, 1, enabled and 0.96 or 0.45)
		if type(uiDrawTextEllipsis) == "function" then
			uiDrawTextEllipsis(abilityDisplayName(id), FONT_BOLD, FONT_SIZE_20, nameW, 1)
		else
			UiFont(FONT_BOLD, FONT_SIZE_20)
			UiText(abilityDisplayName(id))
		end
		UiPop()

		-- 1-click merged Off / Seekers / Hiders / Both segmented bar
		local teamX = innerW - cdW - gapCol - teamW - 10
		UiPush()
		UiTranslate(teamX, (rowH - 34) * 0.5)
		local newSel, teamChanged = U.segmentedPills(teamOpts, activeSel, teamW, 34, { fontSize = FONT_SIZE_14 })
		if teamChanged then
			local nv = tonumber(newSel) or 0
			if nv == 0 then
				abCfg.enabled = false
			else
				abCfg.enabled = true
				abCfg.team = (AC and AC.clampTeam and AC.clampTeam(nv)) or nv
			end
			markDirty()
		end
		UiPop()

		-- 1-click cooldown multiplier pill bar
		local baseCd = tonumber(def.cooldownSeconds) or 8
		local rawCdOpts = (AC and AC.cooldownOptions and AC.cooldownOptions(baseCd)) or {}
		local cdOpts = {}
		for k = 1, #rawCdOpts do
			cdOpts[k] = {
				label = rawCdOpts[k].label,
				value = rawCdOpts[k].value,
				accent = enabled and { ar, ag, ab } or { 0.5, 0.5, 0.5 },
			}
		end
		local curCd = tonumber(abCfg.cooldownSeconds) or baseCd
		UiPush()
		UiTranslate(innerW - cdW - 10, (rowH - 34) * 0.5)
		local newCd, cdChanged = U.segmentedPills(cdOpts, curCd, cdW, 34, { fontSize = FONT_SIZE_14, dimmed = not enabled })
		if cdChanged then
			abCfg.cooldownSeconds = math.max(1, tonumber(newCd) or curCd)
			markDirty()
		end
		UiPop()

		UiPop()
		y = y + rowH + rowGap
		UiTranslate(0, rowH + rowGap)
	end

	return y + 4
end

--- @summary Initialize and reset the admin menu state.
--- @return nil
function A.init()
	A._state.open = false
	A._state.dirty = false
	A._state.edit = nil
	A._state.abilitiesEdit = nil
	if A._state._pauseDisabled and isFn(SetBool) then
		SetBool("game.disablepause", false)
		A._state._pauseDisabled = false
	end
end

--- @summary Check whether the admin menu panel is currently open.
--- @return boolean True if open
function A.isOpen()
	return A._state ~= nil and A._state.open == true
end

--- @summary Toggle the host-only admin menu open or closed.
--- @param vm table|nil Current match view model
--- @return nil
function A.toggle(vm)
	if not vm or not vm.me or vm.me.isHost ~= true then return end
	A._state.open = not A._state.open
	if A._state.open then
		ensureLoadoutState(vm)
		ensureAbilitiesState(vm)
	else
		if A._state.dirty then
			pushToServer(vm)
		end
		if A._state._pauseDisabled and isFn(SetBool) then
			SetBool("game.disablepause", false)
			A._state._pauseDisabled = false
		end
	end
end

--- @summary Process admin menu hotkeys, pause button, and fast debounced server sync.
--- @param _dt number Frame delta time
--- @param _ctx table|nil Tick context
--- @param vm table|nil Current match view model
--- @return nil
function A.tick(_dt, _ctx, vm)
	if not vm or not vm.me or vm.me.isHost ~= true then
		if A._state.open then
			A._state.open = false
			A._state.edit = nil
			A._state.abilitiesEdit = nil
			A._state.dirty = false
		end
		if A._state._pauseDisabled and isFn(SetBool) then
			SetBool("game.disablepause", false)
			A._state._pauseDisabled = false
		end
		return
	end

	if A._state.open then
		if isFn(SetBool) then
			SetBool("game.disablepause", true)
			A._state._pauseDisabled = true
		end
		if isFn(InputPressed) then
			if InputPressed("pause") then
				A.toggle(vm)
				return
			elseif InputPressed("1") then
				A._state.activeTab = TAB_LOADOUT
			elseif InputPressed("2") then
				A._state.activeTab = TAB_ABILITIES
			elseif InputPressed("3") then
				A._state.activeTab = TAB_PRESETS
			end
		end
	elseif A._state._pauseDisabled and isFn(SetBool) then
		SetBool("game.disablepause", false)
		A._state._pauseDisabled = false
	end

	if HS.input and HS.input.keyPressed and HS.input.keyPressed("adminMenu") then
		A.toggle(vm)
	end

	if isFn(PauseMenuButton) then
		if PauseMenuButton(hsT("hs.ui.adminMenu.pauseButton"), "bottom_bar", false) then
			A.toggle(vm)
		end
	end

	if A._state.open and A._state.dirty then
		local t = now()
		if (t - (A._state.lastChangeAt or 0)) >= (A._state.pushDelay or 0.12) then
			pushToServer(vm)
		end
	end
end

--- @summary Render the frosted glass host admin menu panel.
--- @param _dt number Frame delta time
--- @param _ctx table|nil Draw context
--- @param vm table|nil Current match view model
--- @return nil
function A.draw(_dt, _ctx, vm)
	if not A._state.open then return end
	if not vm or not vm.me or vm.me.isHost ~= true then return end
	if not A._state.edit then ensureLoadoutState(vm) end
	if not A._state.abilitiesEdit then ensureAbilitiesState(vm) end

	local U = HS.cli.admin_ui
	if not U then return end

	UiMakeInteractive()
	if isFn(LastInputDevice) and LastInputDevice() == UI_DEVICE_GAMEPAD then
		UiSetCursorState(UI_CURSOR_HIDE_AND_LOCK)
	end

	-- Subtle dark backdrop scrim matching the scoreboard
	UiPush()
	UiColor(0, 0, 0, 0.34)
	UiRect(UiWidth(), UiHeight())
	UiPop()

	local panelW = math.min(980, math.max(680, UiWidth() - 96))
	local panelH = math.min(800, math.max(520, UiHeight() - 108))
	local x = math.floor(UiCenter() - panelW * 0.5)
	local y = math.floor(UiMiddle() - panelH * 0.5)
	local pad = 22

	UiPush()
	UiAlign("left top")
	UiTranslate(x, y)
	U.glassPanel(panelW, panelH, 18, 1.0)

	UiTranslate(pad, pad)
	local innerW = panelW - pad * 2

	-- Header row: Title + live sync badge left, hotkey hint + Close pill right
	local headerH = 38
	UiPush()
	UiAlign("left middle")
	UiTranslate(0, headerH * 0.5)
	UiFont(FONT_BOLD, FONT_SIZE_30)
	UiTextShadow(0, 0, 0, 0.70, 2.0, 0.75)
	UiColor(COLOR_WHITE)
	local titleText = hsT("hs.ui.adminMenu.title")
	UiText(titleText)
	local titleW = UiGetTextSize(titleText)

	-- Synced / Saving badge
	local syncing = A._state.dirty == true
	local statusLabel = syncing and hsT("hs.ui.adminMenu.syncing") or hsT("hs.ui.adminMenu.synced")
	UiTranslate(titleW + 14, 1)
	UiFont("regular.ttf", FONT_SIZE_14)
	local sw = math.max(66, UiGetTextSize(statusLabel) + 20)
	UiPush()
	UiAlign("left middle")
	if syncing then
		UiColor(0.95, 0.75, 0.25, 0.20)
	else
		UiColor(0.28, 0.82, 0.48, 0.18)
	end
	UiRoundedRect(sw, 24, 12)
	UiPush()
	UiAlign("center middle")
	UiTranslate(sw * 0.5, 0)
	if syncing then
		UiColor(1.0, 0.88, 0.45, 0.95)
	else
		UiColor(0.55, 0.96, 0.68, 0.95)
	end
	UiText(statusLabel)
	UiPop()
	UiPop()
	UiPop()

	local closeW = 104
	UiPush()
	UiAlign("right middle")
	UiTranslate(innerW - closeW - 12, headerH * 0.5)
	UiFont("regular.ttf", FONT_SIZE_14)
	UiColor(1, 1, 1, 0.40)
	UiText("F6 / ESC")
	UiPop()

	UiPush()
	UiTranslate(innerW - closeW, 2)
	if U.pillButton(hsT("hs.ui.adminMenu.close"), closeW, 34, { fontSize = FONT_SIZE_18 }) then
		A.toggle(vm)
	end
	UiPop()

	UiTranslate(0, headerH + 12)

	-- Segmented tab bar
	local tabs = {
		hsT("hs.ui.adminMenu.tabLoadout"),
		hsT("hs.ui.adminMenu.tabAbilities"),
		hsT("hs.ui.adminMenu.tabPresets"),
	}
	A._state.activeTab = U.tabBar(tabs, A._state.activeTab, innerW)
	UiTranslate(0, 52)

	-- Scrollable viewport
	local viewportH = math.max(160, panelH - pad * 2 - (headerH + 12 + 52))
	local scrollKey = "loadoutScroll"
	local contentKey = "loadoutContentH"
	if A._state.activeTab == TAB_ABILITIES then
		scrollKey = "abilitiesScroll"
		contentKey = "abilitiesContentH"
	elseif A._state.activeTab == TAB_PRESETS then
		scrollKey = "presetsScroll"
		contentKey = "presetsContentH"
	end

	handleScroll(scrollKey, contentKey)

	local maxScrollPrev = math.max(0, A._state[contentKey] or 0)
	local hasScrollbar = maxScrollPrev > 2
	local contentW = hasScrollbar and (innerW - 12) or innerW

	UiPush()
	UiWindow(contentW, viewportH, true)
	UiTranslate(0, A._state[scrollKey] or 0)

	local contentH = 0
	if A._state.activeTab == TAB_LOADOUT then
		contentH = drawLoadoutTab(A._state.edit, contentW)
	elseif A._state.activeTab == TAB_ABILITIES then
		contentH = drawAbilitiesTab(A._state.abilitiesEdit, contentW)
	elseif A._state.activeTab == TAB_PRESETS and HS.cli and HS.cli.admin_presets and HS.cli.admin_presets.draw then
		contentH = HS.cli.admin_presets.draw(contentW, vm, function(nextSettings)
			if type(nextSettings) == "table" and type(nextSettings.abilitiesConfig) == "table" then
				local AC = HS.abilities_config
				A._state.abilitiesEdit = (AC and AC.normalize and AC.normalize(nextSettings.abilitiesConfig)) or nextSettings.abilitiesConfig
			end
			A._state.dirty = false
		end)
	end
	UiPop()

	local maxScroll = math.max(0, contentH - viewportH)
	A._state[contentKey] = maxScroll
	local curScroll = A._state[scrollKey] or 0
	if curScroll > 0 then A._state[scrollKey] = 0 end
	if curScroll < -maxScroll then A._state[scrollKey] = -maxScroll end

	if maxScroll > 2 then
		UiPush()
		UiTranslate(innerW - 5, 0)
		U.scrollbar(viewportH, maxScroll, A._state[scrollKey] or 0)
		UiPop()
	end

	UiPop()
end
