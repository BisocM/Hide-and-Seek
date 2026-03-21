HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.admin_menu = HS.cli.admin_menu or {}

local A = HS.cli.admin_menu

local TAB_LOADOUT = 1
local TAB_ABILITIES = 2

A._state = A._state or {
	open = false,
	activeTab = TAB_LOADOUT,
	-- Loadout tab
	loadoutScroll = 0,
	loadoutContentH = 0,
	edit = nil,
	nameCache = {},
	-- Abilities tab
	abilitiesScroll = 0,
	abilitiesContentH = 0,
	abilitiesEdit = nil,
	-- Sync
	dirty = false,
	lastChangeAt = 0,
	lastPushAt = 0,
	pushDelay = 0.25,
}

-- ============================================================
-- Utility helpers
-- ============================================================

--- @param f any The value to check
--- @return boolean True if f is a function
local function isFn(f) return type(f) == "function" end

--- @param x number The value to clamp
--- @param a number The minimum bound
--- @param b number The maximum bound
--- @return number The clamped value
local function clamp(x, a, b)
	local n = tonumber(x) or 0
	if HS.util and HS.util.math and HS.util.math.clamp then
		return HS.util.math.clamp(n, a, b)
	end
	if HS.util and HS.util.clamp then
		return HS.util.clamp(n, a, b)
	end
	if n < a then return a end
	if n > b then return b end
	return n
end

--- @param key string The localization key
--- @param params table|nil Optional substitution parameters
--- @return string The localized string
local function hsT(key, params)
	if HS and HS.t then
		return HS.t(key, params)
	end
	return tostring(key)
end

--- @param key string The registry key to check
--- @return boolean True if the key exists
local function safeHasKey(key)
	if not isFn(HasKey) then return false end
	local ok, v = pcall(HasKey, key)
	return ok and v == true
end

--- @param key string The registry key to read
--- @param default string The fallback value
--- @return string The registry value or the default
local function safeGetString(key, default)
	if not isFn(GetString) then return default end
	local ok, v = pcall(GetString, key)
	if ok and v ~= nil then
		local s = tostring(v)
		if s ~= "" then return s end
	end
	return default
end

--- @return number The current timestamp
local function now()
	return (HS.util and HS.util.now and HS.util.now()) or 0
end

-- ============================================================
-- Reusable UI Components
-- ============================================================

--- @param toolId string The tool identifier
--- @return string The human-readable tool display name
local function toolDisplayName(toolId)
	toolId = tostring(toolId or "")
	if toolId == "" then return "?" end
	if A._state.nameCache and A._state.nameCache[toolId] then
		return A._state.nameCache[toolId]
	end
	local k = "game.tool." .. toolId .. ".name"
	if safeHasKey(k) then
		local v = safeGetString(k, toolId)
		if A._state.nameCache then
			A._state.nameCache[toolId] = v
		end
		return v
	end
	if A._state.nameCache then
		A._state.nameCache[toolId] = toolId
	end
	return toolId
end

--- @summary Draw a horizontal tab bar and return the newly selected tab index.
--- @param tabs table Array of tab label strings
--- @param activeIdx number The currently active tab (1-based)
--- @param width number The total available width
--- @return number The active tab index after user interaction
local function drawTabBar(tabs, activeIdx, width)
	local gap = 8
	local tabH = 36
	local tabCount = #tabs
	local tabW = math.floor((width - gap * (tabCount - 1)) / tabCount)
	tabW = math.max(80, tabW)

	UiPush()
	for i = 1, tabCount do
		UiPush()
		UiTranslate((i - 1) * (tabW + gap), 0)

		local isActive = (i == activeIdx)

		-- Background
		UiPush()
		if isActive then
			UiColor(1, 1, 1, 0.15)
		else
			UiColor(1, 1, 1, 0.05)
		end
		UiRoundedRect(tabW, tabH, 6)
		UiPop()

		-- Bottom accent for active tab
		if isActive then
			UiPush()
			UiTranslate(0, tabH - 3)
			UiColor(COLOR_YELLOW)
			UiRoundedRect(tabW, 3, 2)
			UiPop()
		end

		-- Button
		UiPush()
		UiButtonHoverColor(unpack(COLOR_YELLOW))
		if not isActive then
			UiButtonImageBox("ui/common/box-outline-fill-6.png", 6, 6, 1, 1, 1, 0.4)
		end
		UiFont(FONT_MEDIUM, FONT_SIZE_22)
		if isActive then
			UiColor(COLOR_YELLOW)
		else
			UiColor(0.75, 0.75, 0.75, 1)
		end
		if UiTextButton(tabs[i], tabW, tabH) then
			UiSound("ui/common/click.ogg")
			activeIdx = i
		end
		UiPop()

		UiPop()
	end
	UiPop()

	return activeIdx
end

--- @summary Draw a toggle row with a label on the left and an On/Off button on the right.
--- @param label string The row label text
--- @param isOn boolean The current toggle state
--- @param width number The total row width
--- @return boolean True if the toggle was clicked
local function drawToggleRow(label, isOn, width)
	local rowH = 40
	local btnW = 140

	UiPush()
	UiAlign("left middle")
	UiTranslate(0, rowH / 2)
	UiFont(FONT_MEDIUM, FONT_SIZE_22)
	UiColor(COLOR_WHITE)
	uiDrawTextEllipsis(label, FONT_MEDIUM, FONT_SIZE_22, math.max(1, width - btnW - 16), 1)
	UiPop()

	local toggled = false
	UiPush()
	UiAlign("right top")
	UiTranslate(width, 0)
	local btnLabel = isOn and hsT("hs.common.on") or hsT("hs.common.off")
	if uiDrawSecondaryButton(btnLabel, btnW, false) then
		toggled = true
	end
	UiPop()

	return toggled
end

--- @summary Draw a section title with a divider line underneath.
--- @param title string The section title text
--- @param width number The available width
--- @return number The total height consumed
local function drawSectionTitle(title, width)
	UiFont(FONT_BOLD, FONT_SIZE_22)
	UiColor(COLOR_WHITE)
	UiText(title)
	UiTranslate(0, 24)
	UiColor(0.53, 0.53, 0.53, 1)
	UiRect(width, 1)
	UiTranslate(0, 10)
	return 35
end

--- @summary Draw a thin horizontal divider line.
--- @param width number The divider width
--- @return nil
local function drawDivider(width)
	UiColor(0.53, 0.53, 0.53, 1)
	UiRect(width, 1)
end

--- @summary Draw an inline stepper control with left/right arrows and a centered label.
--- @param options table Array of option entries with label and value
--- @param width number The stepper width in pixels
--- @param currentValue number The currently selected value
--- @param focused boolean|nil Whether the stepper is visually focused
--- @return number The selected value after user interaction
local function drawStepper(options, width, currentValue, focused)
	if #options == 0 then return currentValue end

	local h = 24
	local leftArrow = "ui/common/stepper_l_btn_white.png"
	local rightArrow = "ui/common/stepper_r_btn_white.png"
	local arrowW, _arrowH = UiGetImageSize(leftArrow)
	if arrowW <= 0 then arrowW = 24 end

	-- Find current index
	local idx = 1
	local cv = tonumber(currentValue) or 0
	for i = 1, #options do
		if tonumber(options[i].value) == cv then
			idx = i
			break
		end
	end

	UiPush()
	local isInFocus = UiIsMouseInRect(width, h)
	local inFocus = focused == true or isInFocus

	-- Left arrow
	UiPush()
	UiColor(inFocus and COLOR_YELLOW or { 0.53, 0.53, 0.53, 1 })
	if UiImageButton(leftArrow) then
		UiSound("ui/common/click.ogg")
		idx = idx - 1
		if idx < 1 then idx = #options end
	end
	UiPop()

	if isInFocus and InputPressed("menu_left") then
		UiSound("ui/common/click.ogg")
		idx = idx - 1
		if idx < 1 then idx = #options end
	end

	-- Center label
	UiPush()
	UiAlign("middle center")
	UiTranslate(width / 2, h / 2)
	UiColor(inFocus and COLOR_YELLOW or COLOR_WHITE)
	UiFont(FONT_MEDIUM, FONT_SIZE_22)
	UiText(options[idx].label or "?")
	UiPop()

	-- Right arrow
	UiTranslate(width - arrowW, 0)
	UiPush()
	UiColor(inFocus and COLOR_YELLOW or { 0.53, 0.53, 0.53, 1 })
	if UiImageButton(rightArrow) then
		UiSound("ui/common/click.ogg")
		idx = idx + 1
		if idx > #options then idx = 1 end
	end
	UiPop()

	if isInFocus and InputPressed("menu_right") then
		UiSound("ui/common/click.ogg")
		idx = idx + 1
		if idx > #options then idx = 1 end
	end

	UiPop()

	return options[idx].value
end

--- @summary Process mouse wheel scrolling and clamp the scroll position.
--- @param scrollKey string The state key for the scroll position (loadoutScroll or abilitiesScroll)
--- @param contentKey string The state key for the content height
--- @return nil
local function handleScroll(scrollKey, contentKey)
	local wheel = 0
	if isFn(InputValue) then
		local ok, v = pcall(InputValue, "mousewheel")
		if ok then wheel = tonumber(v) or 0 end
	end
	if wheel ~= 0 then
		local sensitivity = 50
		local newScroll = (A._state[scrollKey] or 0) + wheel * sensitivity
		if newScroll > 0 then newScroll = 0 end
		local maxScroll = math.max(0, A._state[contentKey] or 0)
		if newScroll < -maxScroll then newScroll = -maxScroll end
		A._state[scrollKey] = newScroll
	end
end

-- ============================================================
-- Data helpers
-- ============================================================

--- @return nil
local function markDirty()
	A._state.dirty = true
	A._state.lastChangeAt = now()
end

--- @return table Array of assignment option entries with label and value
local function assignmentOptions()
	return {
		{ label = hsT("hs.common.off"), value = HS.loadout and HS.loadout.ASSIGN_OFF or 0 },
		{ label = hsT("hs.team.seekers"), value = HS.loadout and HS.loadout.ASSIGN_SEEKERS or 1 },
		{ label = hsT("hs.team.hiders"), value = HS.loadout and HS.loadout.ASSIGN_HIDERS or 2 },
		{ label = hsT("hs.ui.loadout.both"), value = HS.loadout and HS.loadout.ASSIGN_BOTH or 3 },
	}
end

--- @param vm table|nil The match view model with settings
--- @return nil
local function ensureLoadoutState(vm)
	local base = (vm and vm.settings and vm.settings.loadout) or nil
	local lo = (HS.loadout and HS.loadout.normalize and HS.loadout.normalize(base or {})) or { enabled = false, tools = {}, assign = {} }

	if type(lo.tools) ~= "table" or #lo.tools == 0 then
		if HS.loadout and HS.loadout.readPersist then
			local persisted = HS.loadout.readPersist(HS.persist, { discoverIfMissing = true })
			if persisted and type(persisted.tools) == "table" and #persisted.tools > 0 then
				lo.enabled = persisted.enabled == true
				lo.tools = persisted.tools
				lo.assign = persisted.assign
			end
		end
	end

	if type(lo.tools) ~= "table" or #lo.tools == 0 then
		if HS.loadout and HS.loadout.discoverTools then
			lo.tools = HS.loadout.discoverTools()
		else
			lo.tools = {}
		end
	end

	lo = (HS.loadout and HS.loadout.normalize and HS.loadout.normalize(lo)) or lo
	A._state.edit = lo
	A._state.loadoutScroll = 0
	A._state.loadoutContentH = 0
	A._state.nameCache = {}
end

--- @param vm table|nil The match view model with settings
--- @return nil
local function ensureAbilitiesState(vm)
	local base = (vm and vm.settings and vm.settings.abilitiesConfig) or nil
	local AC = HS.abilities_config
	local cfg
	if AC and AC.normalize then
		cfg = AC.normalize(base)
	else
		cfg = { perAbility = {} }
	end

	-- Merge with persisted config if server has nothing.
	local hasAny = false
	if type(cfg.perAbility) == "table" then
		for _ in pairs(cfg.perAbility) do
			hasAny = true
			break
		end
	end
	if not hasAny and AC and AC.readPersist then
		cfg = AC.readPersist(HS.persist)
	end

	A._state.abilitiesEdit = cfg
	A._state.abilitiesScroll = 0
	A._state.abilitiesContentH = 0
end

--- @param vm table The match view model
--- @return nil
local function pushToServer(vm)
	if not vm or not vm.me or vm.me.isHost ~= true then return end

	-- Push loadout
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

	-- Push abilities config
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

-- ============================================================
-- Bulk actions (loadout tab)
-- ============================================================

--- @param value number The assignment value to apply to all tools
--- @return nil
local function bulkSetAll(value)
	if not A._state.edit or type(A._state.edit.tools) ~= "table" then return end
	local v = tonumber(value) or 0
	v = (HS.loadout and HS.loadout.clampAssign and HS.loadout.clampAssign(v)) or v
	A._state.edit.assign = A._state.edit.assign or {}
	for i = 1, #A._state.edit.tools do
		A._state.edit.assign[A._state.edit.tools[i]] = v
	end
	markDirty()
end

--- @return nil
local function refreshTools()
	if not (HS.loadout and HS.loadout.discoverTools) then return end
	if not A._state.edit then return end
	A._state.edit.tools = HS.loadout.discoverTools()
	A._state.edit = HS.loadout.normalize(A._state.edit)
	markDirty()
end

-- ============================================================
-- Tab: Loadout
-- ============================================================

--- @summary Draw the loadout action buttons row.
--- @param w number The available width in pixels
--- @param gap number The gap between buttons in pixels
--- @return number The total height consumed by the button block
local function drawLoadoutActions(w, gap)
	local btns = {
		{ label = hsT("hs.ui.adminMenu.refreshTools"), fn = refreshTools },
		{ label = hsT("hs.ui.adminMenu.disableAll"), fn = function() bulkSetAll(HS.loadout and HS.loadout.ASSIGN_OFF or 0) end },
		{ label = hsT("hs.ui.adminMenu.seekersOnly"), fn = function() bulkSetAll(HS.loadout and HS.loadout.ASSIGN_SEEKERS or 1) end },
		{ label = hsT("hs.ui.adminMenu.hidersOnly"), fn = function() bulkSetAll(HS.loadout and HS.loadout.ASSIGN_HIDERS or 2) end },
		{ label = hsT("hs.ui.adminMenu.both"), fn = function() bulkSetAll(HS.loadout and HS.loadout.ASSIGN_BOTH or 3) end },
	}

	local baseW = 170
	local columns = 5
	if w < (baseW * columns + gap * (columns - 1)) then columns = 3 end
	if w < (baseW * columns + gap * (columns - 1)) then columns = 2 end
	local btnW = math.floor((w - gap * (columns - 1)) / columns)
	btnW = math.max(100, btnW)

	local x, y = 0, 0
	for i = 1, #btns do
		UiPush()
		UiAlign("left top")
		UiTranslate(x, y)
		if uiDrawSecondaryButton(btns[i].label, btnW, false) then
			btns[i].fn()
		end
		UiPop()
		x = x + btnW + gap
		if x + btnW > w + 0.1 then
			x = 0
			y = y + 40 + gap
		end
	end

	return y + 40
end

--- @summary Draw the loadout tab content inside the scrollable area.
--- @param lo table The loadout edit state
--- @param innerW number The available content width
--- @param vm table The match view model
--- @return number The total content height
local function drawLoadoutContent(lo, innerW, vm)
	local yCursor = 0
	local options = assignmentOptions()

	-- Enforcement toggle
	if drawToggleRow(hsT("hs.ui.adminMenu.enforcement"), lo.enabled == true, innerW) then
		lo.enabled = not (lo.enabled == true)
		markDirty()
	end
	yCursor = yCursor + 52
	UiTranslate(0, 52)

	-- Infinite ammo toggle
	if drawToggleRow(hsT("hs.ui.adminMenu.infiniteAmmo"), lo.infiniteAmmo == true, innerW) then
		lo.infiniteAmmo = not (lo.infiniteAmmo == true)
		markDirty()
	end
	yCursor = yCursor + 52
	UiTranslate(0, 52)

	-- Action buttons
	local gap = 10
	local btnH = drawLoadoutActions(innerW, gap)
	yCursor = yCursor + btnH + 14
	UiTranslate(0, btnH + 14)

	-- Weapons list header
	drawSectionTitle(hsT("hs.ui.adminMenu.weaponsTitle"), innerW)
	yCursor = yCursor + 35

	-- Tool rows
	local rowH = 34
	local rowGap = 8
	local stepperW = math.min(242, math.max(180, math.floor(innerW * 0.38)))
	local labelW = math.max(1, innerW - stepperW - 14)

	local tools = (type(lo.tools) == "table") and lo.tools or {}
	lo.assign = lo.assign or {}
	for i = 1, #tools do
		local id = tools[i]
		local display = toolDisplayName(id)

		UiPush()
		local hovered = UiIsMouseInRect(innerW, rowH)
		if hovered then
			UiColor(1, 1, 1, 0.08)
			UiRoundedRect(innerW, rowH, 4)
		end

		-- Tool name
		UiPush()
		UiTranslate(8, 6)
		UiAlign("left top")
		UiColor(COLOR_WHITE)
		uiDrawTextEllipsis(display, FONT_MEDIUM, FONT_SIZE_22, labelW, 1)
		UiPop()

		-- Stepper
		UiPush()
		UiTranslate(innerW - stepperW, 5)
		local cur = lo.assign[id]
		if cur == nil and HS.loadout and HS.loadout.defaultAssignFor then
			cur = HS.loadout.defaultAssignFor(id)
		end
		cur = HS.loadout and HS.loadout.clampAssign and HS.loadout.clampAssign(cur) or (tonumber(cur) or 0)
		local newV = drawStepper(options, stepperW, cur, hovered)
		newV = HS.loadout and HS.loadout.clampAssign and HS.loadout.clampAssign(newV) or (tonumber(newV) or 0)
		if newV ~= cur then
			lo.assign[id] = newV
			markDirty()
		end
		UiPop()

		UiPop()

		yCursor = yCursor + rowH + rowGap
		UiTranslate(0, rowH + rowGap)
	end

	return yCursor
end

-- ============================================================
-- Tab: Abilities
-- ============================================================

--- @summary Draw the abilities tab content inside the scrollable area.
--- @param cfg table The abilities config edit state with perAbility map
--- @param innerW number The available content width
--- @param vm table The match view model
--- @return number The total content height
local function drawAbilitiesContent(cfg, innerW, vm)
	local yCursor = 0

	if not (HS.abilities and HS.abilities.list) then
		UiFont(FONT_MEDIUM, FONT_SIZE_22)
		UiColor(0.6, 0.6, 0.6, 1)
		UiText("No abilities registered.")
		return 30
	end

	local list = HS.abilities.list()
	if #list == 0 then
		UiFont(FONT_MEDIUM, FONT_SIZE_22)
		UiColor(0.6, 0.6, 0.6, 1)
		UiText("No abilities registered.")
		return 30
	end

	cfg.perAbility = cfg.perAbility or {}
	local AC = HS.abilities_config
	local teamOpts = AC and AC.teamOptions and AC.teamOptions() or {}

	local cardGap = 16

	for i = 1, #list do
		local def = list[i]
		local id = def.id or ""

		-- Ensure config entry exists
		if not cfg.perAbility[id] then
			cfg.perAbility[id] = AC and AC.defaultForAbility and AC.defaultForAbility(def) or { enabled = true, team = 2, cooldownSeconds = 8 }
		end
		local abCfg = cfg.perAbility[id]

		-- Card background
		local cardH = 120
		UiPush()
		local cardHovered = UiIsMouseInRect(innerW, cardH)
		UiColor(1, 1, 1, cardHovered and 0.08 or 0.04)
		UiRoundedRect(innerW, cardH, 8)
		UiPop()

		local cardPad = 14

		UiPush()
		UiTranslate(cardPad, cardPad)

		local contentW = innerW - cardPad * 2

		-- Row 1: Ability name + enabled toggle
		UiPush()
		UiAlign("left middle")
		UiTranslate(0, 14)
		UiFont(FONT_BOLD, FONT_SIZE_25)
		UiColor(abCfg.enabled and COLOR_WHITE or { 0.5, 0.5, 0.5, 1 })
		local displayName = tostring(def.id or ""):gsub("_", " ")
		displayName = displayName:sub(1, 1):upper() .. displayName:sub(2)
		uiDrawTextEllipsis(displayName, FONT_BOLD, FONT_SIZE_25, math.max(1, contentW - 160), 1)
		UiPop()

		UiPush()
		UiAlign("right top")
		UiTranslate(contentW, 0)
		local enabledLabel = abCfg.enabled and hsT("hs.common.on") or hsT("hs.common.off")
		if uiDrawSecondaryButton(enabledLabel, 140, false) then
			abCfg.enabled = not abCfg.enabled
			markDirty()
		end
		UiPop()

		UiTranslate(0, 44)

		-- Row 2: Team assignment stepper + Cooldown stepper
		local stepperW = math.min(220, math.floor((contentW - 20) / 2))
		local labelFontSize = FONT_SIZE_20

		-- Team label + stepper
		UiPush()
		UiFont(FONT_MEDIUM, labelFontSize)
		UiColor(0.7, 0.7, 0.7, 1)
		UiText(hsT("hs.ui.adminMenu.abilityTeam"))
		UiTranslate(0, 22)

		local curTeam = tonumber(abCfg.team) or 2
		local newTeam = drawStepper(teamOpts, stepperW, curTeam, cardHovered)
		if AC and AC.clampTeam then
			newTeam = AC.clampTeam(newTeam)
		end
		if newTeam ~= curTeam then
			abCfg.team = newTeam
			markDirty()
		end
		UiPop()

		-- Cooldown label + stepper
		UiPush()
		UiTranslate(stepperW + 20, 0)
		UiFont(FONT_MEDIUM, labelFontSize)
		UiColor(0.7, 0.7, 0.7, 1)
		UiText(hsT("hs.ui.adminMenu.abilityCooldown"))
		UiTranslate(0, 22)

		local baseCd = tonumber(def.cooldownSeconds) or 8
		local cdOpts = AC and AC.cooldownOptions and AC.cooldownOptions(baseCd) or {}
		local curCd = tonumber(abCfg.cooldownSeconds) or baseCd
		local newCd = drawStepper(cdOpts, stepperW, curCd, cardHovered)
		newCd = math.max(1, tonumber(newCd) or curCd)
		if newCd ~= curCd then
			abCfg.cooldownSeconds = newCd
			markDirty()
		end
		UiPop()

		UiPop() -- cardPad

		yCursor = yCursor + cardH + cardGap
		UiTranslate(0, cardH + cardGap)
	end

	-- Reset defaults button
	UiPush()
	UiAlign("left top")
	if uiDrawSecondaryButton(hsT("hs.ui.adminMenu.resetAbilities"), 200, false) then
		if AC and AC.defaults then
			A._state.abilitiesEdit = AC.defaults()
			markDirty()
		end
	end
	UiPop()
	yCursor = yCursor + 50

	return yCursor
end

-- ============================================================
-- Public API
-- ============================================================

--- @summary Initialize the admin menu controller (no-op).
--- @return nil
function A.init()
	-- State is lazy-initialized on first open.
end

--- @summary Toggle the admin menu open/closed.
--- @param vm table The match view model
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
	end
end

--- @summary Process admin menu input and debounced server sync each frame.
--- @param _dt number Delta time since last tick
--- @param _ctx table The tick context
--- @param vm table|nil The match view model
--- @return nil
function A.tick(_dt, _ctx, vm)
	if not vm or not vm.me or vm.me.isHost ~= true then
		if A._state.open then
			A._state.open = false
			A._state.edit = nil
			A._state.abilitiesEdit = nil
			A._state.dirty = false
		end
		return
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
		if (t - (A._state.lastChangeAt or 0)) >= (A._state.pushDelay or 0.25) then
			pushToServer(vm)
		end
	end
end

--- @summary Draw the admin menu panel with tabbed content.
--- @param _dt number Delta time since last frame
--- @param _ctx table The draw context
--- @param vm table|nil The match view model
--- @return nil
function A.draw(_dt, _ctx, vm)
	if not A._state.open then return end
	if not vm or not vm.me or vm.me.isHost ~= true then return end
	if not A._state.edit then ensureLoadoutState(vm) end
	if not A._state.abilitiesEdit then ensureAbilitiesState(vm) end

	UiMakeInteractive()
	if LastInputDevice() == UI_DEVICE_GAMEPAD then
		UiSetCursorState(UI_CURSOR_HIDE_AND_LOCK)
	end

	-- Underlay
	UiPush()
	UiColor(0, 0, 0, 0.60)
	UiRect(UiWidth(), UiHeight())
	UiPop()

	local panelW = math.min(980, UiWidth() - 120)
	local panelH = math.min(UiHeight() - 120, 860)
	local x = UiCenter() - panelW / 2
	local y = UiMiddle() - panelH / 2
	local pad = 24

	UiPush()
	UiTranslate(x, y)
	uiDrawPanel(panelW, panelH, 16)

	UiTranslate(pad, pad)
	UiAlign("left top")
	local innerW = panelW - pad * 2

	-- Header row: title + close button
	UiPush()
	UiColor(COLOR_WHITE)
	UiFont(FONT_BOLD, FONT_SIZE_30)
	UiText(hsT("hs.ui.adminMenu.title"))
	UiPop()

	UiPush()
	UiAlign("right top")
	UiTranslate(innerW, 0)
	if uiDrawSecondaryButton(hsT("hs.ui.adminMenu.close"), 120, false) then
		A.toggle(vm)
	end
	UiPop()

	UiTranslate(0, 42)

	-- Divider
	drawDivider(innerW)
	UiTranslate(0, 12)

	-- Tab bar
	local tabs = {
		hsT("hs.ui.adminMenu.tabLoadout"),
		hsT("hs.ui.adminMenu.tabAbilities"),
	}
	local newTab = drawTabBar(tabs, A._state.activeTab, innerW)
	if newTab ~= A._state.activeTab then
		A._state.activeTab = newTab
	end
	UiTranslate(0, 48)

	-- Divider below tabs
	drawDivider(innerW)
	UiTranslate(0, 12)

	-- Scrollable content area
	local headerUsed = pad + 42 + 12 + 36 + 48 + 1 + 12 + pad
	local listH = math.max(120, panelH - headerUsed)

	-- Determine scroll keys based on active tab
	local scrollKey = A._state.activeTab == TAB_LOADOUT and "loadoutScroll" or "abilitiesScroll"
	local contentKey = A._state.activeTab == TAB_LOADOUT and "loadoutContentH" or "abilitiesContentH"

	handleScroll(scrollKey, contentKey)

	UiWindow(innerW, listH, true)
	UiTranslate(0, A._state[scrollKey] or 0)

	local contentH = 0
	if A._state.activeTab == TAB_LOADOUT then
		contentH = drawLoadoutContent(A._state.edit, innerW, vm)
	elseif A._state.activeTab == TAB_ABILITIES then
		contentH = drawAbilitiesContent(A._state.abilitiesEdit, innerW, vm)
	end

	-- Update scroll clamp
	A._state[contentKey] = math.max(0, contentH - listH)
	local scroll = A._state[scrollKey] or 0
	if scroll > 0 then A._state[scrollKey] = 0 end
	if scroll < -(A._state[contentKey]) then A._state[scrollKey] = -(A._state[contentKey]) end

	UiPop()
end
