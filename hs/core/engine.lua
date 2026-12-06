HS = HS or {}
HS.engine = HS.engine or {}
local E = HS.engine

--- @param f any The value to check
--- @return boolean True if f is a function
local function isFn(f) return type(f) == "function" end

--- @summary Get the current game time in seconds.
--- @return number The current time or 0 if unavailable
function E.now()
	if isFn(GetTime) then
		return tonumber(GetTime()) or 0
	end
	return 0
end

--- @summary Get the current frame time step in seconds.
--- @return number The time step or 0 if unavailable
function E.timeStep()
	if isFn(GetTimeStep) then
		return tonumber(GetTimeStep()) or 0
	end
	return 0
end

--- @summary Get the current language ID from the engine.
--- @return number The language ID or 0 if unavailable
function E.languageId()
	if isFn(UiGetLanguage) then
		return tonumber(UiGetLanguage()) or 0
	end
	if isFn(GetInt) then
		return tonumber(GetInt("options.language")) or 0
	end
	return 0
end

--- @summary Check whether a player ID refers to a valid player.
--- @param playerId number The player ID to check
--- @return boolean True if the player is valid
function E.isPlayerValid(playerId)
	return type(playerId) == "number" and playerId > 0 and isFn(IsPlayerValid) and IsPlayerValid(playerId)
end

--- @summary Check whether a player is the host.
--- @param playerId number The player ID to check
--- @return boolean True if the player is the host
function E.isPlayerHost(playerId)
	playerId = tonumber(playerId) or 0
	if playerId <= 0 or not isFn(IsPlayerHost) or not E.isPlayerValid(playerId) then
		return false
	end
	return IsPlayerHost(playerId) == true
end

--- @summary Get the local player's ID.
--- @return number The local player ID or 0 if unavailable
function E.localPlayerId()
	if isFn(GetLocalPlayer) then
		return tonumber(GetLocalPlayer()) or 0
	end
	return 0
end

--- @summary Get the display name for a player.
--- @param playerId number The player ID
--- @return string The player name or a fallback identifier
function E.playerName(playerId)
	playerId = tonumber(playerId) or 0
	if playerId <= 0 then return "?" end
	if not isFn(GetPlayerName) then return "?" end
	if E.isPlayerValid(playerId) then
		local s = tostring(GetPlayerName(playerId) or "")
		if s ~= "" and s ~= "?" and string.upper(s) ~= "UNKNOWN" then
			return s
		end
	end
	return "P" .. tostring(playerId)
end

--- @summary Get the RGBA color for a team.
--- @param teamId number The team identifier
--- @return table RGBA color as {r, g, b, a} defaulting to white
function E.teamColor(teamId)
	local themeColors = HS.ui and HS.ui.theme and HS.ui.theme.color or nil
	local seekersId = (HS.const and HS.const.TEAM_SEEKERS) or 1
	local hidersId = (HS.const and HS.const.TEAM_HIDERS) or 2
	if teamId == seekersId then
		return (themeColors and themeColors.team2) or { 0.8, 0.25, 0.2, 1 }
	end
	if teamId == hidersId then
		return (themeColors and themeColors.team1) or { 0.2, 0.55, 0.8, 1 }
	end
	return { 1, 1, 1, 1 }
end

--- @summary Check if an input action or key was pressed this frame.
--- @param action string The input action or key name
--- @return boolean True if the action was pressed
function E.inputPressed(action)
	if not isFn(InputPressed) then return false end
	return InputPressed(action) == true
end

--- @summary Check if an input action or key is currently held down.
--- @param action string The input action or key name
--- @return boolean True if the action is currently down
function E.inputDown(action)
	if not isFn(InputDown) then return false end
	return InputDown(action) == true
end

--- @summary Get the last key pressed by the player.
--- @return string The key name or empty string if unavailable
function E.lastPressedKey()
	if not isFn(InputLastPressedKey) then return "" end
	local v = InputLastPressedKey()
	if type(v) == "string" then return v end
	return ""
end

--- @summary Add a button to the pause menu and check if it was clicked.
--- @param label string The button label text
--- @param area string The menu area to place the button in
--- @param disabled boolean Whether the button is disabled
--- @return boolean True if the button was clicked
function E.pauseMenuButton(label, area, disabled)
	if not isFn(PauseMenuButton) then return false end
	return PauseMenuButton(label, area, disabled) == true
end

--- @summary Check whether an image asset exists at the given path.
--- @param path string The image asset path
--- @return boolean True if the image exists
function E.uiHasImage(path)
	if not isFn(UiHasImage) then return false end
	return UiHasImage(path) == true
end

--- @summary Get the width and height of an image asset.
--- @param path string The image asset path
--- @return number width The image width in pixels
--- @return number height The image height in pixels
function E.uiGetImageSize(path)
	if not isFn(UiGetImageSize) then return 0, 0 end
	local w, h = UiGetImageSize(path)
	return tonumber(w) or 0, tonumber(h) or 0
end

--- @summary Play a UI sound effect.
--- @param path string The sound asset path
--- @return boolean True if the sound was played successfully
function E.uiSound(path)
	if not isFn(UiSound) then return false end
	UiSound(path)
	return true
end

--- @summary Get the camera transform for a player or the local player.
--- @param playerId number|nil The player ID, or nil for the local player
--- @return table|nil The camera transform or nil on failure
function E.playerCameraTransform(playerId)
	if not isFn(GetPlayerCameraTransform) then return nil end
	if playerId == nil then
		return GetPlayerCameraTransform()
	end
	if not E.isPlayerValid(playerId) then return nil end
	return GetPlayerCameraTransform(playerId)
end

--- @summary Set the camera transform for the local player.
--- @param tr table The camera transform to apply
--- @return boolean True if the transform was set successfully
function E.setCameraTransform(tr)
	if not isFn(SetCameraTransform) or type(tr) ~= "table" then return false end
	SetCameraTransform(tr)
	return true
end

local _warnedUnknownClientCall = {}

--- @summary Invoke an allowlisted function on a remote client.
--- @param targetPlayerId number The target player ID (0 for broadcast)
--- @param fnName string The function name to call
--- @param ... any Additional arguments to pass
--- @return boolean True if the call was dispatched successfully
function E.clientCall(targetPlayerId, fnName, ...)
	if not isFn(ClientCall) then return false end

	if fnName == "client.hs_event" then
		local envelope = ...
		-- NOTE: ClientCall MUST be called directly with a compile-time string literal.
		ClientCall(targetPlayerId, "client.hs_event", envelope)
		return true
	end

	if _warnedUnknownClientCall[fnName] ~= true then
		_warnedUnknownClientCall[fnName] = true
		if HS.log and HS.log.warn then
			HS.log.warn("Blocked dynamic client call target", { fnName = tostring(fnName or "") })
		end
	end
	return false
end

local _warnedUnknownServerCall = {}

--- @param fnName string The server function name to call
--- @param ... any Additional arguments to pass
--- @return boolean True if the call was dispatched successfully
local function callServerLiteral(fnName, ...)
	if not isFn(ServerCall) then return false end

	if fnName == "server.hs_command" then
		local playerId, envelope = ...
		-- NOTE: ServerCall MUST be called directly with a string literal.
		-- Teardown requires the function name to be a compile-time literal;
		-- wrapping in pcall() breaks the engine's recognition of the target.
		ServerCall("server.hs_command", playerId, envelope)
		return true
	end

	if _warnedUnknownServerCall[fnName] ~= true then
		_warnedUnknownServerCall[fnName] = true
		if HS.log and HS.log.warn then
			HS.log.warn("Blocked dynamic server call target", { fnName = tostring(fnName or "") })
		end
	end
	return false
end

--- @summary Send a call to the server via the allowlisted dispatch.
--- @param fnName string The server function name to call
--- @param ... any Additional arguments to pass
--- @return boolean True if the call was dispatched successfully
function E.serverCall(fnName, ...)
	return callServerLiteral(fnName, ...)
end

--- @summary Check whether a registry key exists.
--- @param key string The registry key to check
--- @return boolean|nil True if key exists, false if not, nil if API unavailable
function E.hasKey(key)
	if not isFn(HasKey) then return nil end
	return HasKey(key) == true
end

--- @summary List all registry keys matching a prefix.
--- @param prefix string The key prefix to search for
--- @return table|nil Array of matching keys or nil if unavailable
function E.listKeys(prefix)
	if not isFn(ListKeys) then return nil end
	local v = ListKeys(prefix)
	if type(v) ~= "table" then return nil end
	return v
end

--- @summary Get a float value from the registry.
--- @param key string The registry key
--- @param default number|nil The fallback value
--- @return number The float value or default
function E.getFloat(key, default)
	if not isFn(GetFloat) then return tonumber(default) or 0 end
	local v = GetFloat(key)
	if v ~= nil then
		return tonumber(v) or (tonumber(default) or 0)
	end
	return tonumber(default) or 0
end

--- @summary Get an integer value from the registry.
--- @param key string The registry key
--- @param default number|nil The fallback value
--- @return number The integer value or default
function E.getInt(key, default)
	if not isFn(GetInt) then return math.floor(tonumber(default) or 0) end
	local v = GetInt(key)
	if v ~= nil then
		return math.floor(tonumber(v) or (tonumber(default) or 0))
	end
	return math.floor(tonumber(default) or 0)
end

--- @summary Get a string value from the registry.
--- @param key string The registry key
--- @param default string|nil The fallback value
--- @return string The string value or default
function E.getString(key, default)
	if not isFn(GetString) then return tostring(default or "") end
	local v = GetString(key)
	if v ~= nil then
		return tostring(v)
	end
	return tostring(default or "")
end

--- @summary Get a boolean value from the registry.
--- @param key string The registry key
--- @param default boolean|nil The fallback value
--- @return boolean The boolean value or default
function E.getBool(key, default)
	if isFn(GetBool) then
		local v = GetBool(key)
		if v ~= nil then return v == true end
	end
	return default == true
end

--- @summary Set a float value in the registry.
--- @param key string The registry key
--- @param value number The value to set
--- @return boolean True if the value was set successfully
function E.setFloat(key, value)
	if not isFn(SetFloat) then return false end
	SetFloat(key, tonumber(value) or 0)
	return true
end

--- @summary Set an integer value in the registry.
--- @param key string The registry key
--- @param value number The value to set
--- @return boolean True if the value was set successfully
function E.setInt(key, value)
	if not isFn(SetInt) then return false end
	SetInt(key, math.floor(tonumber(value) or 0))
	return true
end

--- @summary Set a string value in the registry.
--- @param key string The registry key
--- @param value string The value to set
--- @return boolean True if the value was set successfully
function E.setString(key, value)
	if not isFn(SetString) then return false end
	SetString(key, tostring(value or ""))
	return true
end

--- @summary Set a boolean value in the registry.
--- @param key string The registry key
--- @param value boolean The value to set
--- @return boolean True if the value was set successfully
function E.setBool(key, value)
	if not isFn(SetBool) then return false end
	SetBool(key, value == true)
	return true
end

--- @param t table The array to clear
--- @return nil
local function clearArray(t)
	for i = #t, 1, -1 do
		t[i] = nil
	end
end

--- @summary Get a sorted array of all player IDs, with per-frame caching.
--- @param ctx HSContext|nil The context for caching, or nil to skip cache
--- @return table Sorted array of player IDs
function E.playersSorted(ctx)
	local cache = (ctx and ctx.cache) or nil
	if not cache then
		local ids = {}
		if isFn(Players) then
			for p in Players() do
				ids[#ids + 1] = p
			end
		elseif isFn(GetAllPlayers) then
			local tmp = GetAllPlayers() or {}
			for i = 1, #tmp do
				ids[#ids + 1] = tmp[i]
			end
		end
		table.sort(ids)
		return ids
	end

	local frame = ctx.frame or 0
	if cache._playersSortedFrame == frame and cache._playersSorted then
		return cache._playersSorted
	end

	local ids = cache._playersSorted or {}
	clearArray(ids)
	if isFn(Players) then
		for p in Players() do
			ids[#ids + 1] = p
		end
	elseif isFn(GetAllPlayers) then
		local tmp = GetAllPlayers() or {}
		for i = 1, #tmp do
			ids[#ids + 1] = tmp[i]
		end
	end
	table.sort(ids)

	cache._playersSorted = ids
	cache._playersSortedFrame = frame
	return ids
end
