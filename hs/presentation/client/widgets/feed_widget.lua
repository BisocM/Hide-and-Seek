HS = HS or {}
HS.cli = HS.cli or {}
HS.cli.feed = HS.cli.feed or {}

local MAX_ITEMS = 6
local ITEM_TIME = 4.2
local FADE_OUT = 0.65
local FADE_IN = 0.14

--- @param v number The value to clamp
--- @param a number The minimum bound
--- @param b number The maximum bound
--- @return number The clamped value
local function clamp(v, a, b)
	local n = tonumber(v) or 0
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

--- @param teamId number The team identifier
--- @return table The team color RGBA table
local function teamColor(teamId)
	return HS.engine.teamColor(teamId)
end

--- @param playerId number The player ID
--- @return string The player's display name
local function safePlayerName(playerId)
	return HS.engine.playerName(playerId)
end

--- @param name string|nil The name to validate
--- @return boolean True if the name is non-empty and usable
local function isUsableName(name)
	name = tostring(name or "")
	if name == "" or name == "?" then return false end
	return true
end

--- @param method string The elimination method
--- @return string The icon path for the feed entry
local function iconForMethod(method)
	local icons = HS.ui and HS.ui.icons or nil
	local m = tostring(method or "tag")
	if m == "kill" or m == "self" then
		return (icons and icons.kill) or "ui/hud/crosshair-gun.png"
	end
	return (icons and icons.tag) or "ui/hud/crosshair-hand.png"
end

--- @param playerId number The player ID to look up team for
--- @return number The team ID from shared snapshot, or 0 if unknown
local function resolvePlayerTeam(playerId)
	local pid = tonumber(playerId) or 0
	if pid <= 0 then return 0 end
	local sh = HS.select and HS.select.shared and HS.select.shared() or nil
	local teamOf = sh and sh.players and sh.players.teamOf or nil
	return (type(teamOf) == "table" and tonumber(teamOf[pid])) or 0
end

--- @param teamId number The team ID
--- @return table RGBA color for the team, or neutral white if unassigned
local function feedTeamColor(teamId)
	if teamId == HS.const.TEAM_SEEKERS or teamId == HS.const.TEAM_HIDERS then
		return teamColor(teamId)
	end
	return { 0.85, 0.85, 0.85, 1 }
end

--- @summary Initialize the kill feed widget.
--- @return nil
function HS.cli.feed.init()
	HS.cli.feed._items = HS.cli.feed._items or {}
end

--- @summary Push a new elimination entry to the kill feed.
--- @param attackerId number The attacker player ID
--- @param victimId number The victim player ID
--- @param method string The elimination method
--- @param attackerName string The attacker display name
--- @param victimName string The victim display name
--- @return nil
function HS.cli.feed.push(attackerId, victimId, method, attackerName, victimName)
	local a = tonumber(attackerId) or 0
	local v = tonumber(victimId) or 0
	local m = tostring(method or "tag")
	local isSelf = (a <= 0 or a == v or m == "self")
	local aName = isSelf and "" or tostring(attackerName or "")
	local vName = tostring(victimName or "")
	if not isSelf and not isUsableName(aName) then
		aName = safePlayerName(a)
	end
	if not isUsableName(vName) then
		vName = safePlayerName(v)
	end

	local aTeam = isSelf and 0 or resolvePlayerTeam(a)
	local vTeam = resolvePlayerTeam(v)
	if not isSelf then
		if aTeam == 0 then
			aTeam = (vTeam == HS.const.TEAM_SEEKERS) and HS.const.TEAM_HIDERS or HS.const.TEAM_SEEKERS
		end
		if vTeam == 0 or (m == "tag" and vTeam == HS.const.TEAM_SEEKERS) then
			vTeam = (aTeam == HS.const.TEAM_HIDERS) and HS.const.TEAM_SEEKERS or HS.const.TEAM_HIDERS
		end
	end

	local item = {
		attackerId = a,
		victimId = v,
		attackerName = aName,
		victimName = vName,
		attackerTeam = aTeam,
		victimTeam = vTeam,
		isSelf = isSelf,
		method = m,
		t = 0.0,
		dur = ITEM_TIME,
	}

	HS.cli.feed._items = HS.cli.feed._items or {}
	table.insert(HS.cli.feed._items, 1, item)
	while #HS.cli.feed._items > MAX_ITEMS do
		table.remove(HS.cli.feed._items, #HS.cli.feed._items)
	end
end

--- @summary Update feed item timers and remove expired entries.
--- @param dt number Delta time since last tick
--- @return nil
function HS.cli.feed.tick(dt)
	if not HS.cli.feed._items or #HS.cli.feed._items == 0 then return end
	for i = #HS.cli.feed._items, 1, -1 do
		local it = HS.cli.feed._items[i]
		it.t = (it.t or 0) + dt
		if it.t >= (it.dur or ITEM_TIME) then
			table.remove(HS.cli.feed._items, i)
		end
	end
end

--- @summary Draw the kill feed UI on screen.
--- @return nil
function HS.cli.feed.draw()
	local items = HS.cli.feed._items
	if not items or #items == 0 then return end

	local margin = 24
	local top = 150

	local maxW = math.max(220, UiWidth() - margin * 2)
	local rowW = math.min(430, maxW)
	local rowH = 40
	local gapY = 10
	local padX = 14
	local iconSize = 18
	local gapX = 10

	UiPush()
	UiAlign("right top")
	UiTranslate(UiWidth() - margin, top)

	for i = 1, #items do
		local it = items[i]
		local t = it.t or 0
		local dur = it.dur or ITEM_TIME

		local alpha = (HS.ui.primitives and HS.ui.primitives.fadeAlpha and HS.ui.primitives.fadeAlpha(t, dur, FADE_IN, FADE_OUT)) or 1.0

		local slide = 0.0
		if t < FADE_IN then
			local p = clamp(t / FADE_IN, 0, 1)
			slide = (1.0 - p) * 22
		end

		UiPush()
		UiTranslate(slide, 0)

		if HS.ui.primitives and HS.ui.primitives.glassPill then
			HS.ui.primitives.glassPill(rowW, rowH, 14, alpha)
		else
			uiDrawPanel(rowW, rowH, 14)
		end

		local avail = rowW - padX * 2 - iconSize - gapX * 2
		local nameW = math.max(60, math.floor(avail / 2))

		local isSelf = it.isSelf == true
		local attackerName = isSelf and "" or (it.attackerName or "?")
		local victimName = it.victimName or "?"
		if not isSelf then
			local resolvedAttacker = safePlayerName(it.attackerId)
			if isUsableName(resolvedAttacker) then
				attackerName = resolvedAttacker
				it.attackerName = resolvedAttacker
			end
		end
		local resolvedVictim = safePlayerName(it.victimId)
		if isUsableName(resolvedVictim) then
			victimName = resolvedVictim
			it.victimName = resolvedVictim
		end
		local _f1, attackerText = uiTextConstrained(attackerName, FONT_BOLD, FONT_SIZE_20, nameW, 1)
		local _f2, victimText = uiTextConstrained(victimName, FONT_BOLD, FONT_SIZE_20, nameW, 1)

		local attackerC = feedTeamColor(tonumber(it.attackerTeam) or 0)
		local victimC = feedTeamColor(tonumber(it.victimTeam) or 0)

		local leftX = -rowW + padX
		local attackerX = leftX + nameW
		local iconX = attackerX + gapX + iconSize / 2
		local victimX = attackerX + gapX + iconSize + gapX

		UiTextShadow(0, 0, 0, 0.65 * alpha, 2.0, 0.75)

		if not isSelf then
			UiPush()
			UiAlign("right middle")
			UiTranslate(attackerX, rowH / 2)
			UiFont(FONT_BOLD, FONT_SIZE_20)
			UiColor(attackerC[1], attackerC[2], attackerC[3], 1.0 * alpha)
			UiText(attackerText)
			UiPop()
		end

		local icon = iconForMethod(it.method)
		UiPush()
		UiAlign("center middle")
		UiTranslate(iconX, rowH / 2)
		if HS.ui.primitives and HS.ui.primitives.iconBadge then
			HS.ui.primitives.iconBadge(icon, iconSize, alpha)
		end
		UiPop()

		UiPush()
		UiAlign("left middle")
		UiTranslate(victimX, rowH / 2)
		UiFont(FONT_BOLD, FONT_SIZE_20)
		UiColor(victimC[1], victimC[2], victimC[3], 1.0 * alpha)
		UiText(victimText)
		UiPop()

		UiPop()

		UiTranslate(0, rowH + gapY)
	end

	UiPop()
end
