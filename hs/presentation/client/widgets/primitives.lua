HS = HS or {}
HS.ui = HS.ui or {}
HS.ui.primitives = HS.ui.primitives or {}
HS.ui.icons = HS.ui.icons or {
	tag = "ui/hud/crosshair-hand.png",
	kill = "ui/hud/crosshair-gun.png",
}

local P = HS.ui.primitives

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

--- @summary Clear all elements from an array in place.
--- @param t table The array to clear
--- @return nil
function P.clearArray(t)
	for i = #t, 1, -1 do
		t[i] = nil
	end
end

--- @summary Compute alpha for fade-in/out animation at a given time.
--- @param t number Current elapsed time
--- @param dur number Total duration
--- @param fadeIn number Fade-in duration
--- @param fadeOut number Fade-out duration
--- @return number Alpha value between 0 and 1
function P.fadeAlpha(t, dur, fadeIn, fadeOut)
	t = tonumber(t) or 0
	dur = tonumber(dur) or 0
	fadeIn = tonumber(fadeIn) or 0
	fadeOut = tonumber(fadeOut) or 0

	if fadeIn > 0 and t < fadeIn then
		return clamp(t / fadeIn, 0, 1)
	end
	if fadeOut > 0 and (dur - t) < fadeOut then
		return clamp((dur - t) / fadeOut, 0, 1)
	end
	return 1.0
end

--- @summary Draw a frosted glass pill-shaped panel.
--- @param width number Panel width in pixels
--- @param height number Panel height in pixels
--- @param radius number Corner rounding radius
--- @param alpha number|nil Overall opacity multiplier
--- @return nil
function P.glassPill(width, height, radius, alpha)
	local a = clamp(tonumber(alpha) or 1, 0, 1)
	local theme = HS.ui and HS.ui.theme or nil
	local blur = (theme and theme.alpha and theme.alpha.glassBlur) or 0.45
	local fill = (theme and theme.alpha and theme.alpha.glassFill) or 0.20
	local shade = (theme and theme.alpha and theme.alpha.glassShade) or 0.55
	local outline = (theme and theme.alpha and theme.alpha.glassOutline) or 0.08

	UiPush()
	UiColor(1, 1, 1, fill * a)
	UiBackgroundBlur(blur)
	UiRoundedRect(width, height, radius)
	UiPop()

	UiPush()
	UiColor(0, 0, 0, shade * a)
	UiRoundedRect(width, height, radius)
	UiPop()

	UiPush()
	UiColor(1, 1, 1, outline * a)
	UiRoundedRectOutline(width, height, radius, 2)
	UiPop()
end

--- @summary Get the maximum dimension of an icon image, caching the result.
--- @param path string The icon image file path
--- @return number The largest dimension of the icon in pixels
function P.iconDim(path)
	P._iconDims = P._iconDims or {}
	local d = P._iconDims[path]
	if d then return d end
	local w, h = HS.engine.uiGetImageSize(path)
	d = math.max(0, math.max(w or 0, h or 0))
	if d <= 1 then
		d = 256
	end
	P._iconDims[path] = d
	return d
end

--- @summary Draw an icon with a circular background badge.
--- @param path string The icon image file path
--- @param size number|nil The icon size in pixels
--- @param alpha number|nil Opacity multiplier
--- @return boolean True if the icon was drawn successfully
function P.iconBadge(path, size, alpha)
	size = tonumber(size) or 18
	alpha = clamp(alpha or 1, 0, 1)
	if type(UiHasImage) == "function" and not HS.engine.uiHasImage(path) then
		return false
	end

	local dim = P.iconDim(path)

	UiPush()
	UiAlign("center middle")

	UiPush()
	UiColor(0, 0, 0, 0.32 * alpha)
	UiRoundedRect(size + 10, size + 10, (size + 10) / 2)
	UiPop()

	UiColor(1, 1, 1, 0.85 * alpha)
	UiScale(size / dim)
	UiImage(path)

	UiPop()
	return true
end
