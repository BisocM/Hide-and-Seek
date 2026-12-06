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


_hud = {
	gameIsSetup = false,
	settings = { initiated = false, visible = false, animation = 0.0 },
	healthBarData = {},
	bannerQueue = {},
}


--- @summary Initialize the HUD subsystem.
--- @param _useDamageIndicators boolean|nil Unused legacy flag kept for call compatibility
--- @return nil
function hudInit(_useDamageIndicators)
	_hud.gameIsSetup = false
	_hud.healthBarData = {}
	_hud.bannerQueue = {}
end

--- @summary Process HUD-related health bar updates for players.
--- @param dt number Delta time in seconds
--- @return nil
function hudTick(dt)
	for p in Players() do
		if type(IsPlayerValid) ~= "function" or IsPlayerValid(p) then
			if not _hud.healthBarData[p] then
				_hud.healthBarData[p] = { damage = 0, decay = -1.0, alpha = 0.0, health = GetPlayerHealth(p) }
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
end

--- @summary Queue an animated banner to be shown on screen.
--- @param text string Banner text
--- @param color table RGBA background color
--- @param textColor table|nil RGBA text color
--- @return nil
function hudShowBanner(text, color, textColor)
	_hud.bannerQueue[#_hud.bannerQueue + 1] = { text = text, color = color, textColor = textColor, time = 0.0 }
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
