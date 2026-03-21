--- HUD world marker rendering — player and generic markers.
--- Depends on globals: _hud (from hud_runtime.lua)

--- @summary Draw world markers for a list of players.
--- @param players table Array of player IDs to draw markers for
--- @param lineOfSightRequired boolean Whether markers require line of sight
--- @param maxRange number|nil Maximum range for marker visibility
--- @param color table|nil RGBA color table for markers
--- @return nil
function hudDrawPlayerWorldMarkers(players, lineOfSightRequired, maxRange, color)
	local markers = {}
	for i=1,#players do
		local p = players[i]
		if not IsPlayerLocal(p) and GetPlayerHealth(p) > 0 and not IsPlayerDisabled(p) and IsPlayerValid(p) then
				markers[1 + #markers] = {
					pos=VecAdd(GetPlayerTransform(p).pos, Vec(0, 1.0, 0)),
					offset = Vec(0, 1.2, 0),
					color= color or COLOR_WHITE,
					label=(HS.engine and HS.engine.playerName and HS.engine.playerName(p)) or GetPlayerName(p),
					lineOfSightRequired = lineOfSightRequired,
					maxRange = maxRange or 9999.0,
					icon = "ui/hud/team-direction.png",
				drawIconInView = false,
				player = p
			}
		end
	end
	hudDrawWorldMarkers(markers)
end

--- @summary Draw dynamic in-world markers on the HUD.
--- @param markers table Array of marker descriptors with pos, color, label, etc.
--- @return nil
function hudDrawWorldMarkers(markers)

	if GetBool("game.map.enabled") then
		return
	end

	UiPush()
	UiFont("bold.ttf", FONT_SIZE_25)
	local ct = GetCameraTransform()

	for i=1,#markers do
		UiPush()
		local marker = markers[i]

		local vehicle = marker.player and GetPlayerVehicle(marker.player) or 0
		if vehicle > 0 then
			marker.offset = { marker.offset[1], marker.offset[2] - 1.0, marker.offset[3] }
		end

		local x, y, dist = UiWorldToPixel(VecAdd(marker.pos, marker.offset and marker.offset or Vec(0,0,0)))
		local padding = 42
		local inView = false

		if not marker.maxRange then
			marker.maxRange = 9999.0
		end

		marker.drawIconInView = marker.drawIconInView == nil and true or marker.drawIconInView

		local direction = 0

		if dist > 0 and x > padding and y > padding and x < (UiWidth() - padding) and y < (UiHeight() - padding) then
			inView = true
		else
			if dist < 0 then
				y = UiHeight()
				x = UiWidth() - x
			end

			if x < padding then
				direction = 3
			elseif x > UiWidth() - padding then
				direction = 1
			elseif y < padding then
				direction = 2
			elseif y > UiHeight() - padding then
				direction = 4
			end

			x = clamp(x, padding, UiWidth() - padding)
			y = clamp(y, padding, UiHeight() - padding)
		end

		local hasIcon = marker.icon and UiHasImage(marker.icon)
		local doRenderIcon = false
		local doRenderLabel = false

		local toMarker = VecSub(marker.pos, ct.pos)
		local dir = VecNormalize(toMarker)
		local distToMarker = VecLength(toMarker)

		local inRange = distToMarker <= marker.maxRange

		if inRange and inView then
			doRenderIcon = marker.drawIconInView and hasIcon
			doRenderLabel = marker.label and marker.label ~= ""

			if marker.lineOfSightRequired then
				QueryRequire("physical")

				if marker.player then
					if vehicle > 0 then
						QueryRejectVehicle(vehicle)
					end
				end
				local hit = QueryRaycast(ct.pos, dir, distToMarker)
				doRenderLabel = doRenderLabel and not hit
				doRenderIcon = doRenderIcon and not hit
			end
		elseif inRange then
			doRenderIcon = not marker.lineOfSightRequired
		end

		UiTranslate(x, y)

		if inView then
			local distanceScale = clamp(1.0 - ((distToMarker-15) / 75.0), 0.66, 1.0)
			UiTranslate(0, -clamp(distToMarker, 0, 50) * 0.3)
			UiScale(distanceScale)
		end

		if doRenderIcon or doRenderLabel then
			UiPush()

			if inView and marker.uiOffset then
				UiTranslate(marker.uiOffset[1], marker.uiOffset[2])
			end

			local c = marker.color
			UiColor(c[1], c[2], c[3])
			UiAlign("center bottom")
			if doRenderLabel then
				UiPush()
					UiTextShadow(0, 0, 0, 1, 2.0, 0.85)
					UiTextOutline(0, 0, 0, 1, 0.5)
					UiText(marker.label)
				UiPop()
			end

			if doRenderIcon then
				if hasIcon then
					local size = inView and 48 or 40
					local w, h = UiGetImageSize(marker.icon)
					local greatestDimension = math.max(w, h)
					UiPush()

						if marker.iconColor then
							UiColor(marker.iconColor[1], marker.iconColor[2], marker.iconColor[3])
						end

						if doRenderLabel then
							UiTranslate(0, -h * 0.5)
						end

						if not inView then
							UiAlign("center middle")
						end

						UiScale(size/greatestDimension, size/greatestDimension)
						UiImage(marker.icon)
					UiPop()
				else
					UiPush()
						if not inView then
							UiAlign("center middle")
						end
						UiScale(0.5) -- rounded_rect is 64x64
						UiImage("gfx/rounded_rect.png")
					UiPop()
				end

				if not inView then
					UiPush()
						UiAlign("center middle")
						local arrowSpacing = 28
						if direction == 1 then
							UiTranslate(arrowSpacing, 0)
						elseif direction == 2 then
							UiTranslate(0, -arrowSpacing)
						elseif direction == 3 then
							UiTranslate(-arrowSpacing, 0)
						elseif direction == 4 then
							UiTranslate(0, arrowSpacing)
						end
						UiRotate(direction * 90)
						UiScale(0.5)
						UiImage("ui/hud/arrow-direction.png")
					UiPop()
				end
			end

			local player = marker.player
			if player then
				if not _hud.healthBarData[player] then
					_hud.healthBarData[player] = { damage=0, decay=-1.0, alpha=0.0, health = GetPlayerHealth(player) }
				end

				local hbData = _hud.healthBarData[player]
				local healthBarRendered = false
				if inView then
					local health = hbData.health
					local alpha = hbData.alpha
					local healthBefore = clamp(health + hbData.damage, 0, 1)
					local redAlpha = clamp((hbData.damage) / 0.1, 0.0, 1.0)

					local width = 91
					local height = 12
					local radius = 6

					if hbData.alpha > 0.0 then
						UiPush()
							UiColorFilter(1,1,1,hbData.alpha)
							UiAlign("left middle")

							UiTranslate(-width*0.5, 13)

							if marker.color and (marker.color[1] ~= 1 or marker.color[2] ~= 1 or marker.color[3] ~= 1) then
								UiPush()
								local thickness = 3
								UiTranslate(-thickness, 0)
								UiColor(marker.color[1], marker.color[2], marker.color[3], hbData.alpha)
								UiRoundedRectOutline(width+2*thickness, height+2*thickness, radius+3, thickness)
								UiPop()
							end

							UiColor(0, 0, 0, 0.75)
							UiRoundedRect(width, height, radius)

							UiTranslate(2, 0)
							if health ~= healthBefore and healthBefore > 0 then
								local w = (width-4)*healthBefore
								if w < 12 then w = 12 end
								local h = height-4
								UiColor(0.65,0.11,0.11,redAlpha)
								UiRoundedRect(w, h, radius - 2)
							end

							if health > 0 then
								local w = (width-4)*health
								if w < 12 then w = 12 end
								local h = height-4
								UiColor(1,1,1,1)
								UiRoundedRect(w, h, radius - 2)
							end
						UiPop()
					end
					healthBarRendered = health > 0 and health < 1
				end

				hbData.alpha = clamp(hbData.alpha + (healthBarRendered and 5.0 or -5.0) * GetTimeStep(), 0.0, 1.0)
			end

			UiPop()
		end
		UiPop()
	end
	UiPop()

end
