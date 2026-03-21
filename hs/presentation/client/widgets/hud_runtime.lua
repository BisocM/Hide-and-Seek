--- Multiplayer HUD utilities — core init, tick, timers, banners, fade, damage.

#include "script/common.lua"
#include "script/include/player.lua"

--- @summary Translate an i18n key with optional parameters.
--- @param key string The i18n key to translate
--- @param params table|nil Optional interpolation parameters
--- @return string The translated string or the key itself
function hsT(key, params)
	if HS and HS.t then
		return HS.t(key, params)
	end
	return tostring(key)
end


_titleAlpha = nil

shared._hud = {}

_hud = {
	damageIndicators = {},
	settings = {initiated = false, visible = false, animation = 0.0},
	healthBarData = {},
	endSoundStarted = false,
	bannerQueue = {},
	fade = { active = false, t = 0.0, fadeIn = 0.0, hold = 0.0, fadeOut = 0.0, alpha = 1.0}
}


--- @summary Initialize the HUD subsystem.
--- @param useDamageIndicators boolean Whether to enable directional damage indicators
--- @return nil
function hudInit(useDamageIndicators)
	shared._hud.useDamageIndicators = useDamageIndicators
	shared._hud.gameIsSetup = false
end

--- @summary Process HUD-related events and health bar updates.
--- @param dt number Delta time in seconds
--- @return nil
function hudTick(dt)
	local c = GetEventCount("playerhurt")
	for i=1,c do
		local victim, before, after, attacker, _point, _impulse = GetEvent("playerhurt", i)
		if attacker ~= 0 and math.ceil((before-after)*100) > 0 then
			if shared._hud.useDamageIndicators and victim == GetLocalPlayer() then
				client._receiveDamage(attacker)
			end
		end
	end

	for p in Players() do
		if not _hud.healthBarData[p] then
			_hud.healthBarData[p] = { damage=0, decay=-1.0, alpha=0.0, health = GetPlayerHealth(p) }
		end

		local hbData = _hud.healthBarData[p]

		local currentHealth = GetPlayerHealth(p)
		if currentHealth < hbData.health then
			local damage = hbData.health - currentHealth
			hbData.damage = hbData.damage + damage
			hbData.decay = 2.0
		else
			hbData.decay = hbData.decay - dt
		end

		if currentHealth <= 0.0 then
			hbData.alpha = 0.0
		end

		if hbData.decay <= 0.0 then
			hbData.decay = 0.0
			hbData.damage = clamp(hbData.damage - dt, 0.0, 1.0)
		end

		hbData.health = currentHealth
	end

end


--- @summary Draw a countdown timer on the screen.
--- @param time number Time remaining in seconds
--- @param alpha number|nil Opacity override
--- @return nil
function hudDrawTimer(time, alpha)

	if time > 10 then
		_hud.endSoundStarted = false
	elseif not _hud.endSoundStarted and time <= 10 then
		_hud.endSoundStarted = true
		UiSound("timer/10-s-timer.ogg")
	end

	local a = 1.0
	if alpha then
		a = alpha
	end

	if time < 0 then
		time = 0
	end

	local t = math.ceil(time)
	local m = math.floor(t/60)
	local s = math.ceil(t-m*60)

	UiPush()
	UiAlign("center top")
	UiTranslate(UiCenter(), 40)

	local width = 138
	local height = 52

	UiColor(COLOR_BLACK_TRNSP[1], COLOR_BLACK_TRNSP[2], COLOR_BLACK_TRNSP[3], COLOR_BLACK_TRNSP[4] * a)
	UiRoundedRect(width, height, 8)

	if time <= 10.0 then
		UiColor(0.83, 0.34, 0.34, a)
	else
		UiColor(COLOR_WHITE[1], COLOR_WHITE[2], COLOR_WHITE[3], COLOR_WHITE[4] * a)
	end
	UiFont(FONT_BOLD, FONT_SIZE_36)

	UiPush()
	UiAlign("center middle")
	UiTranslate(0, height/2)

	UiText(":")

	UiAlign("left middle")

	UiPush()
	local w, h, x, y = UiGetTextSize("00")
	UiTranslate(-(w + 10), 0)
	if m < 10 then
		UiText("0"..m)
	else
		UiText(m)
	end
	UiPop()

	UiPush()
	UiTranslate(10, 0)
	if s < 10 then
		UiText("0"..s)
	else
		UiText(s)
	end
	UiPop()

	UiPop()

	UiPop()
end

--- @summary Queue an animated banner to be shown on screen.
--- @param text string Banner text
--- @param color table RGBA background color
--- @param textColor table|nil RGBA text color
--- @return nil
function hudShowBanner(text, color, textColor)
	_hud.bannerQueue[#_hud.bannerQueue + 1] = { text = text, color = color, textColor = textColor, time = 0.0 }
end

--- @summary Draw an animated title banner.
--- @param dt number Delta time in seconds
--- @param title string The title text to display
--- @param show boolean|nil Whether to show or hide the title
--- @return nil
function hudDrawTitle(dt, title, show)

	if not _titleState then
		_titleState = { time = 0, show = false }
		_titleAlpha = 0.0
	end

	_titleState.time = _titleState.time + dt

	if show == nil then
		if _titleState.time > 5 then
			show = false
		else
			show = true
		end
	end

	if show ~= _titleState.show then
		_titleState.show = show
		if show then
			SetValue("_titleAlpha", 1, "cosine", 0.25)
		else
			SetValue("_titleAlpha", 0, "cosine", 0.25)
		end
	end

	if _titleAlpha > 0 and not GetBool("game.map.enabled") then
		UiPush()
		UiTranslate(0, 140*_titleAlpha-140)
		uiDrawPanel(UiWidth(), 140)
		UiColor(COLOR_WHITE)
		UiFont("bold.ttf", FONT_SIZE_80)
		UiAlign("center middle")
		local w, h = UiGetTextSize(title)
		UiTranslate(UiCenter(), 70)
		UiText(title)
		UiPop()
	end
end

--- @summary Draw a centered information message panel.
--- @param message string The message to display
--- @param alpha number|nil Opacity of the panel
--- @return nil
function hudDrawInformationMessage(message, alpha)
	UiPush()
	UiTranslate(UiCenter(), 190)
	uiDrawTextPanel(message, alpha)
	UiPop()
end

--- @summary Draw a large numeric countdown in the center of the screen.
--- @param time number Time remaining in seconds
--- @return nil
function hudDrawCountDown(time)
	if time <= 0.0 then return end

	local alpha = clamp(time/0.25, 0.0, 1.0)

	UiPush()
	UiFont(FONT_BOLD, 100)
	UiColor(1,1,1, alpha)
	UiTextShadow(0,0,0,0.5 * alpha,2.0)
	UiTranslate(UiCenter(), 310)
	UiAlign("center middle")
	UiScale(2,2)
	UiText(tostring(math.ceil(time)))
	UiPop()
end

--- @summary Draw a respawn countdown for the local player.
--- @param time number|nil Time remaining until respawn
--- @return nil
function hudDrawRespawnTimer(time)

	local alive = time == nil or time <= 0.0
	if alive then
		return
	end

	if not _hud.fade.active and time <= 1.0 then
		_hud.fade.active = true
		_hud.fade.t = 0.0
		_hud.fade.fadeIn = 0.5
		_hud.fade.hold = 1.0
		_hud.fade.fadeOut = 0.5
	end

	hudDrawInformationMessage("Respawn in...", math.min(time - 0.5,0.25)/0.25)
	hudDrawCountDown(time)
end

--- @summary Draw directional damage indicators for the local player.
--- @param dt number Delta time in seconds
--- @return nil
function hudDrawDamageIndicators(dt)
	local pt = GetPlayerTransform()
	local forward = VecNormalize(QuatRotateVec(pt.rot, Vec(0, 0, -1)))
	local right = VecNormalize(QuatRotateVec(pt.rot, Vec(1, 0, 0)))

	for i = #_hud.damageIndicators, 1, -1 do
		local indicator = _hud.damageIndicators[i]
		indicator.alpha = indicator.alpha - dt
		if indicator.alpha <= 0.0 then
			table.remove(_hud.damageIndicators, i)
		else
			local damagePos = indicator.position

			local dir = VecNormalize(VecSub(damagePos, pt.pos))

			local x = (0.5 + 0.5 * VecDot(dir, right)) * UiWidth()
			local y = (0.5 - 0.5 * VecDot(dir, forward)) * UiHeight()

			local padding = 75

			x = clamp(x, padding, UiWidth() - padding)
			y = clamp(y, padding, UiHeight() - padding)

			UiPush()
			UiTranslate(x, y)

			local angle = math.acos(VecDot(dir, forward)) * 180.0 / 3.1415
			if VecDot(dir, right) > 0 then angle = -angle end
			UiRotate(angle)
			UiColorFilter(0.6, 0.0, 0.0, 0.5 * indicator.alpha)
			UiAlign("center middle")
			UiImage("gfx/damage-indicator.png")
			UiPop()
		end
	end

end

--- @summary Draw the current player list.
--- @return nil
function hudDrawPlayerList()

	UiPush()

	local _, maxPlayers = NetSessionGetPlayersCountRange()
	local players = GetAllPlayers()

	local headerHeight = 36
	local headerRoundingRadius = 4

	local rowHeight = 32
	local rowGap = 2

	local contentOutlineThickness = 4

	local contentGap = 4
	local contentWidth = 276
	local contentHeight = headerHeight + contentGap + maxPlayers * rowHeight + (maxPlayers - 1) * rowGap

	local boardPadding = 20
	local boardWidth = contentWidth + contentOutlineThickness * 4 + boardPadding * 2
	local boardHeight = contentHeight + contentOutlineThickness * 4 + boardPadding * 2

	local boardWidth2 = boardWidth/2
	local boardHeight2 = boardHeight/2

	UiTranslate(UiCenter()-boardWidth2, UiMiddle()-boardHeight2)

	uiDrawPanel(boardWidth, boardHeight, 16)

	UiTranslate(boardPadding, boardPadding)

	UiColor(0.52, 0.52, 0.52)
	UiRoundedRectOutline(boardWidth-boardPadding*2, boardHeight-boardPadding*2, 12, 4)
	UiTranslate(contentOutlineThickness*2, contentOutlineThickness*2)

	UiRoundedRect(contentWidth, headerHeight, headerRoundingRadius)

	UiPush()
	UiTranslate(contentWidth/2, headerHeight/2)
	UiAlign("center middle")
	UiColor(COLOR_WHITE)
	UiFont(FONT_BOLD, FONT_SIZE_30)
	UiText("Players")
	UiPop()

	UiTranslate(0, headerHeight + contentGap)

	UiAlign("left top")
	for i = 1, maxPlayers do

		local player = nil
		if i <= #players then
			player = players[i]
		end

		if player ~= nil and IsPlayerLocal(player) then
			UiColor(1,1,1,0.2)
		else
			UiColor(1,1,1,0.1)
		end

		UiRoundedRect(contentWidth, rowHeight, 4)

		if player then
			uiDrawPlayerRow(player, rowHeight, contentWidth)
		end

		UiTranslate(0, rowHeight+rowGap)
	end

	UiPop()
end

--- @summary Draw a game mode help text box.
--- @param header string|nil Header text
--- @param text string Body text
--- @param headerColor table|nil RGBA color for the header
--- @return nil
function hudDrawGameModeHelpText(header, text, headerColor)
	local hasHeader = header ~= nil and header ~= ""

	UiPush()
		local padding = 20
		local width = 300
		local textOffset = 0
		local textMaxWidth = width - 2 * padding

		UiWordWrap(textMaxWidth)

		if hasHeader then
			UiFont("bold.ttf", 26 * 1.23)
			local w, h = UiGetTextSize(header)
			textOffset = h
		end

		UiFont("regular.ttf", 25 * 1.23)
		local w, h = UiGetTextSize(text)
		local height = h + padding * 2 + textOffset + (hasHeader and padding or 0)

		UiTranslate(UiWidth() - (width + 40), UiMiddle() - height * 0.5)
		uiDrawPanel(width, height, 8)

		UiTranslate(padding, padding)
		UiAlign("top left")

		if hasHeader then
			UiFont("bold.ttf", 26 * 1.23)
			local w, h = UiGetTextSize(header)
			textOffset = h + 20

			if headerColor then
				UiColor(headerColor[1], headerColor[2], headerColor[3])
			else
				UiColor(COLOR_YELLOW)
			end

			UiText(header)
			UiTranslate(0, textOffset)
		end

		UiFont("regular.ttf", 25 * 1.23)
		UiColor(COLOR_WHITE)
		UiText(text)
	UiPop()
end

--- @summary Draw a full-screen fade effect based on queued events.
--- @param dt number Delta time in seconds
--- @return nil
function hudDrawFade(dt)

	local count = GetEventCount("hudFade")
	for i=1,count do
		local fadeIn, hold, fadeOut = GetEvent("hudFade", i)
		_hud.fade.active = true
		_hud.fade.t = 0.0
		_hud.fade.fadeIn = fadeIn or 0.5
		_hud.fade.hold = hold or 2.0
		_hud.fade.fadeOut = fadeOut or 0.5
	end

	if _hud.fade.active then

		_hud.fade.t = _hud.fade.t + dt

		_hud.fade.alpha = 0

		if _hud.fade.t < _hud.fade.fadeIn then
			local k = _hud.fade.t / _hud.fade.fadeIn
			_hud.fade.alpha = smoothstep(0.0, 1.0, k)

		elseif _hud.fade.t < _hud.fade.fadeIn + _hud.fade.hold then
			_hud.fade.alpha = 1
			SetBool("hud.disable", true)

		elseif _hud.fade.t < _hud.fade.fadeIn + _hud.fade.hold + _hud.fade.fadeOut then
			local k = (_hud.fade.t - _hud.fade.fadeIn - _hud.fade.hold) / _hud.fade.fadeOut
			_hud.fade.alpha = 1 - smoothstep(0.0, 1.0, k)


		else
			_hud.fade.active = false
		end
	end

	if not _hud.fade.active then
		return
	end

	UiPush()
		UiAlign("center middle")
		UiTranslate(UiCenter(), UiMiddle())
		UiColor(0, 0, 0, _hud.fade.alpha)
		UiRect(UiWidth(), UiHeight())
	UiPop()
end


--- @summary Register a damage indicator from an attacker.
--- @param attacker number The attacker player ID
--- @return nil
function client._receiveDamage(attacker)

	if GetBool("hud.disabled") then return end

	local indicator = {}
	indicator.position = GetPlayerTransform(attacker).pos
	indicator.alpha = 1.0

	for i=1,#_hud.damageIndicators do
		if VecLength(VecSub(indicator.position, _hud.damageIndicators[i].position)) < 3.0 then
			_hud.damageIndicators[i].alpha = 1.0
			_hud.damageIndicators[i].position = indicator.position
			return
		end
	end

	_hud.damageIndicators[1 + #_hud.damageIndicators] = indicator
end

--- @summary Draw animated banners from the queue.
--- @param dt number Delta time in seconds
--- @return nil
function hudDrawBanner(dt)
	local banner = _hud.bannerQueue[1]
	if banner == nil then
		return
	end

	if banner.time < 0 then
		return
	end

	if banner.time == 0.0 then
		UiSound("small-banner.ogg")
		banner.time = 0.001
	end

	banner.time = banner.time + dt

	local LINEAR = 1
	local EASE_IN = 2
	local EASE_OUT = 3

	local bannerStates = {}
	bannerStates[1] 	= { time = 0.166, alpha = 1.0, scaleX = 1.0, scaleY = 1.0 }
	bannerStates[2] 	= { time = 2.733, alpha = 1.0, scaleX = 1.0, scaleY = 1.0 }
	bannerStates[3] 	= { time = 0.166, alpha = 0.0, scaleX = 2.5, scaleY = 0.0 }

	local textStates = {}
	textStates[1] = { time = 0.01, alpha = 0.0, scale = 0.01, ramp = EASE_IN }
	textStates[2] = { time = 0.300, alpha = 1.0, scale = 1.05, ramp = LINEAR }
	textStates[3] = { time = 0.150, alpha = 1.0, scale = 1.0, ramp = LINEAR }
	textStates[4] = { time = 2.133, alpha = 1.0, scale = 1.0, ramp = LINEAR }
	textStates[5] = { time = 0.150, alpha = 1.0, scale = 1.05, ramp = LINEAR }
	textStates[6] = { time = 0.350, alpha = -0.5, scale = 0.3, ramp = EASE_OUT }

	local maxBannerTime = 0.0
	local maxTextTime = 0.0
	for i=1,#bannerStates do
		maxBannerTime = maxBannerTime + bannerStates[i].time
	end
	for i=1,#textStates do
		maxTextTime = maxTextTime + textStates[i].time
	end

	local maxTime = math.max(maxBannerTime, maxTextTime)

	local textScale = 2.0
	local textAlpha = 0.0
	local bannerAlpha = 0.0
	local bannerScaleX = 2.5
	local bannerScaleY = 0.0

	local animTime = banner.time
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

	local animTime = banner.time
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

	UiFont("bold.ttf", FONT_SIZE_25)
	local text = banner.text
	local w, h = UiGetTextSize(text)

	local bannerWidth = w + 20
	local bannerHeight = h + 20

	UiPush()
		UiAlign("center middle")
		UiTranslate(UiCenter(), 250)

		UiPush()
			UiScale(bannerScaleX, bannerScaleY)
			UiColor(banner.color[1], banner.color[2], banner.color[3], bannerAlpha^2)
			UiRoundedRect(bannerWidth, bannerHeight, 8)
		UiPop()
		if type(banner.textColor) == "table" then
			UiColor(banner.textColor[1] or 1, banner.textColor[2] or 1, banner.textColor[3] or 1, banner.textColor[4] or 1)
		else
			UiColor(COLOR_WHITE)
		end
		UiColorFilter(1, 1, 1, textAlpha)
		UiTextShadow(0, 0, 0, 0.25, 1.0, 0.75)
		UiScale(textScale)
		UiText(text)
	UiPop()

	if banner.time > maxTime then
		table.remove(_hud.bannerQueue, 1)
	end
end
