HS = HS or {}
HS.infra = HS.infra or {}
HS.infra.loadout = HS.infra.loadout or {}

local L = HS.infra.loadout

local TEAM_NAMES = { [0] = "spectator", [1] = "seekers", [2] = "hiders" }
local ASSIGN_LABELS = { [0] = "off", [1] = "seekers", [2] = "hiders", [3] = "both" }

--- @param id number The team ID
--- @return string The human-readable team name
local function teamLabel(id)
	return TEAM_NAMES[tonumber(id) or 0] or ("team" .. tostring(id))
end

--- @param msg string The debug message
--- @param data table|nil Optional structured data
--- @return nil
local function log(msg, data)
	if HS.log and HS.log.debug then
		HS.log.debug(msg, data)
	end
end

--- @param msg string The info message
--- @param data table|nil Optional structured data
--- @return nil
local function logInfo(msg, data)
	if HS.log and HS.log.info then
		HS.log.info(msg, data)
	end
end

--- @return table|nil The player tools API or nil
local function toolApi()
	return HS.infra and HS.infra.playerTools or nil
end

--- @param toolId string The tool identifier
--- @param enabled boolean Whether to enable or disable the tool
--- @param playerId number The target player ID
--- @return boolean True if the operation succeeded
local function safeSetToolEnabled(toolId, enabled, playerId)
	local api = toolApi()
	if api and api.setEnabled then
		return api.setEnabled(toolId, enabled, playerId) == true
	end
	return false
end

--- @param playerId number The player ID to query
--- @return string The equipped tool ID or empty string
local function safeGetPlayerTool(playerId)
	local api = toolApi()
	if api and api.getEquipped then
		return tostring(api.getEquipped(playerId) or "")
	end
	return ""
end

--- @param playerId number The player ID
--- @param toolId string The tool to equip
--- @return boolean True if the operation succeeded
local function safeSetPlayerTool(playerId, toolId)
	local api = toolApi()
	if api and api.setEquipped then
		return api.setEquipped(playerId, toolId) == true
	end
	return false
end

--- @param toolId string The tool identifier
--- @param ammo number The ammo count to set
--- @param playerId number The target player ID
--- @return boolean True if the operation succeeded
local function safeSetAmmo(toolId, ammo, playerId)
	local api = toolApi()
	if api and api.setAmmo then
		return api.setAmmo(toolId, ammo, playerId) == true
	end
	return false
end

--- @param loadout table|nil The loadout configuration
--- @param toolId string The tool identifier
--- @return number The assignment value for the tool
local function assignFor(loadout, toolId)
	if not loadout then return 0 end
	local a = loadout.assign
	local v = (type(a) == "table") and a[tostring(toolId or "")] or nil
	if v == nil and HS.loadout and HS.loadout.defaultAssignFor then
		v = HS.loadout.defaultAssignFor(toolId)
	end
	if HS.loadout and HS.loadout.clampAssign then
		return HS.loadout.clampAssign(v)
	end
	return math.floor(tonumber(v) or 0)
end

--- @param loadout table|nil The loadout configuration
--- @param toolId string The tool identifier
--- @param teamId number The team ID
--- @param spectating boolean Whether the player is spectating
--- @return boolean True if the tool is allowed
local function allowedFor(loadout, toolId, teamId, spectating)
	if spectating then return false end
	if not (HS.loadout and HS.loadout.allowed) then return false end
	return HS.loadout.allowed(assignFor(loadout, toolId), teamId) == true
end

--- @param loadout table|nil The loadout configuration
--- @param teamId number The team ID
--- @param spectating boolean Whether the player is spectating
--- @return string The first allowed tool ID or empty string
local function firstAllowedTool(loadout, teamId, spectating)
	if spectating then return "" end
	local tools = (loadout and type(loadout.tools) == "table") and loadout.tools or {}
	for i = 1, #tools do
		local id = tostring(tools[i] or "")
		if id ~= "" and allowedFor(loadout, id, teamId, spectating) then
			return id
		end
	end
	return ""
end

--- @param state table The game state to attach cache to
--- @return table The loadout enforcement cache
local function ensureCache(state)
	state._loadoutCache = state._loadoutCache or {
		active = false,
		toolsKey = "",
		loggedActivation = false,
		loggedInfiniteAmmo = false,
		-- Track per-player per-tool enabled state to avoid redundant API calls:
		-- playerToolState[playerId][toolId] = boolean
		playerToolState = {},
		-- Tools we knocked out at the global `game.tool.<id>.enabled` key,
		-- so they can be handed back when the assignment or enforcement changes.
		globalOff = {},
	}
	local cache = state._loadoutCache
	cache.playerToolState = cache.playerToolState or {}
	cache.globalOff = cache.globalOff or {}
	return cache
end

--- @param cache table The loadout enforcement cache
--- @param playerId number The player ID
--- @return table The per-tool state map for that player
local function playerToolMap(cache, playerId)
	local map = cache.playerToolState[playerId]
	if not map then
		map = {}
		cache.playerToolState[playerId] = map
	end
	return map
end

--- @summary Re-enable every global tool key this module turned off.
--- @param cache table The loadout enforcement cache
--- @return nil
local function restoreGlobalTools(cache)
	if type(cache.globalOff) ~= "table" then
		cache.globalOff = {}
		return
	end
	if type(SetBool) == "function" then
		for toolId in pairs(cache.globalOff) do
			SetBool("game.tool." .. tostring(toolId) .. ".enabled", true, true)
		end
	end
	cache.globalOff = {}
end

--- @summary Hand back every per-player tool this module disabled.
--- @param cache table The loadout enforcement cache
--- @return nil
local function restorePlayerTools(cache)
	local players = HS.infra and HS.infra.players
	for pid, map in pairs(cache.playerToolState or {}) do
		local valid = (not (players and players.isValid)) or players.isValid(pid) == true
		if valid and type(map) == "table" then
			for toolId, wasEnabled in pairs(map) do
				if wasEnabled == false then
					safeSetToolEnabled(toolId, true, pid)
				end
			end
		end
	end
end

--- @param cache table The loadout enforcement cache
--- @return nil
local function deactivate(cache)
	logInfo("loadout enforcement disabled")
	-- Enforcement is going away, so anything we took must be given back;
	-- otherwise players stay weaponless until the level reloads.
	restorePlayerTools(cache)
	restoreGlobalTools(cache)
	cache.active = false
	cache.toolsKey = ""
	cache.loggedActivation = false
	cache.loggedInfiniteAmmo = false
	cache.playerToolState = {}
end

--- @param loadout table The loadout configuration
--- @return string A string key representing the current tool assignments
local function buildToolsKey(loadout)
	if type(loadout.tools) ~= "table" or #loadout.tools == 0 then
		return ""
	end
	local parts = {}
	for i = 1, #loadout.tools do
		local id = tostring(loadout.tools[i] or "")
		local a = assignFor(loadout, id)
		parts[#parts + 1] = id .. ":" .. tostring(a)
	end
	return table.concat(parts, ",")
end

--- @summary Reset loadout enforcement for the given state.
--- @param state table The game state containing loadout cache
--- @return nil
function L.reset(state)
	if type(state) ~= "table" then return end
	local cache = ensureCache(state)
	if cache.active or next(cache.globalOff) ~= nil or next(cache.playerToolState) ~= nil then
		deactivate(cache)
	end
end

--- @summary Enforce loadout restrictions and infinite ammo each frame.
--- @param state table The current game state with settings and players
--- @return nil
function L.tick(state)
	if type(state) ~= "table" or type(state.settings) ~= "table" then return end

	local loadout = state.settings.loadout
	local enabled = (type(loadout) == "table") and (loadout.enabled == true)
	local infiniteAmmo = (type(loadout) == "table") and (loadout.infiniteAmmo == true)
	local cache = ensureCache(state)

	if not enabled and not infiniteAmmo then
		if cache.active then
			deactivate(cache)
		end
		return
	end

	if type(loadout.tools) ~= "table" or #loadout.tools == 0 then
		if HS.loadout and HS.loadout.discoverTools then
			loadout.tools = HS.loadout.discoverTools()
		else
			loadout.tools = {}
		end
		if HS.loadout and HS.loadout.normalize then
			state.settings.loadout = HS.loadout.normalize(loadout, state.settings.loadout)
			loadout = state.settings.loadout
		end
		log("loadout tools discovered", { count = type(loadout.tools) == "table" and #loadout.tools or 0 })
	end

	local toolsKey = buildToolsKey(loadout)

	if cache.active and cache.toolsKey ~= toolsKey then
		logInfo("loadout configuration changed, resetting enforcement cache")
		cache.playerToolState = {}
		-- A tool may have moved from "off for everyone" to allowed; give its
		-- global key back before the passes below re-derive what to take.
		restoreGlobalTools(cache)
	end

	if not cache.active or not cache.loggedActivation then
		local assignSummary = {}
		for _, tid in ipairs(loadout.tools or {}) do
			local a = assignFor(loadout, tid)
			assignSummary[tid] = ASSIGN_LABELS[a] or tostring(a)
		end
		logInfo("loadout enforcement active", {
			enabled = enabled,
			infiniteAmmo = infiniteAmmo,
			tools = type(loadout.tools) == "table" and #loadout.tools or 0,
			assignments = assignSummary,
		})
	end

	cache.active = true
	cache.loggedActivation = true
	cache.toolsKey = toolsKey

	local tools = loadout.tools or {}

	-- Restrictions off but infinite ammo still on: we skipped deactivate() above,
	-- so release anything a previous enforcement pass took before continuing.
	if not enabled and (next(cache.globalOff) ~= nil or next(cache.playerToolState) ~= nil) then
		restorePlayerTools(cache)
		restoreGlobalTools(cache)
		cache.playerToolState = {}
	end

	-- === GLOBAL KILL PASS (tools nobody may use) ===
	-- `game.tool.<id>.enabled` is a GLOBAL key, so it may only be written for
	-- tools that are off for every team. Writing it while enforcing a per-team
	-- restriction disables the tool for the team that is allowed to hold it,
	-- which is exactly how per-player enforcement stops working. Per-team
	-- restrictions are handled solely by SetToolEnabled below.
	if enabled and type(SetBool) == "function" then
		local offAll = (HS.loadout and HS.loadout.ASSIGN_OFF) or 0
		for j = 1, #tools do
			local toolId = tostring(tools[j] or "")
			if toolId ~= "" and assignFor(loadout, toolId) == offAll then
				-- Rewritten every tick on purpose: other mods (and Teardown's own
				-- sandbox script) force-enable their tools from init/tick.
				SetBool("game.tool." .. toolId .. ".enabled", false, true)
				cache.globalOff[toolId] = true
			end
		end
	end

	local ids = (HS.infra.players and HS.infra.players.listSorted and HS.infra.players.listSorted()) or {}
	local mimicId = ((HS.abilities and HS.abilities.ids and HS.abilities.ids.mimicProp) or "mimic_prop")
	local now = (HS.infra and HS.infra.clock and HS.infra.clock.now and HS.infra.clock.now()) or 0

	for i = 1, #ids do
		local pid = tonumber(ids[i]) or 0
		if pid > 0 and HS.infra.players and HS.infra.players.isValid and HS.infra.players.isValid(pid) then
			local p = state.players and state.players[pid] or nil
			local team = p and tonumber(p.team) or 0
			local spectating = (not p) or p.out == true or team == 0

			-- Mimic-prop armed players should have no tools
			if not spectating and p and type(p.abilities) == "table" then
				local ab = p.abilities[mimicId]
				local untilAt = tonumber(ab and ab.armedUntil) or 0
				if untilAt > now then
					spectating = true
				end
			end

			-- === WEAPON RESTRICTION ENFORCEMENT (per-player SetToolEnabled) ===
			if enabled then
				for j = 1, #tools do
					local toolId = tostring(tools[j] or "")
					if toolId ~= "" then
						local shouldAllow = allowedFor(loadout, toolId, team, spectating)
						local toolState = playerToolMap(cache, pid)
						local prev = toolState[toolId]

						if shouldAllow then
							-- ALLOW path: cached — only call API on state change
							if prev ~= true then
								safeSetToolEnabled(toolId, true, pid)
								toolState[toolId] = true
								if prev ~= nil then
									logInfo("loadout tool toggled", {
										pid = pid, team = teamLabel(team),
										tool = toolId, allowed = true,
										assign = ASSIGN_LABELS[assignFor(loadout, toolId)] or "?",
									})
								else
									log("loadout tool initial set", {
										pid = pid, team = teamLabel(team),
										tool = toolId, allowed = true,
									})
								end
							end
						else
							-- DENY path: per-player only. The global registry key
							-- is handled by the global kill pass above, which
							-- knows whether the tool is off for every team.
							if prev ~= false then
								safeSetToolEnabled(toolId, false, pid)
								toolState[toolId] = false
								if prev ~= nil then
									logInfo("loadout tool toggled", {
										pid = pid, team = teamLabel(team),
										tool = toolId, allowed = false,
										assign = ASSIGN_LABELS[assignFor(loadout, toolId)] or "?",
									})
								else
									log("loadout tool initial set", {
										pid = pid, team = teamLabel(team),
										tool = toolId, allowed = false,
									})
								end
							end
						end
					end
				end

				-- Force-switch every frame if holding a disallowed tool
				local cur = safeGetPlayerTool(pid)
				if cur ~= "" and cur ~= "none" and not allowedFor(loadout, cur, team, spectating) then
					local fallback = firstAllowedTool(loadout, team, spectating)
					if fallback == "" then fallback = "none" end
					safeSetPlayerTool(pid, fallback)
				end
			end

			-- === INFINITE AMMO PASS (per-player SetToolAmmo) ===
			if infiniteAmmo then
				for j = 1, #tools do
					local toolId = tostring(tools[j] or "")
					if toolId ~= "" then
						safeSetAmmo(toolId, 999, pid)
					end
				end
			end
		end
	end

	-- Log infinite ammo state changes
	if infiniteAmmo and not cache.loggedInfiniteAmmo then
		logInfo("infinite ammo active for all players")
		cache.loggedInfiniteAmmo = true
	elseif not infiniteAmmo and cache.loggedInfiniteAmmo then
		logInfo("infinite ammo disabled")
		cache.loggedInfiniteAmmo = false
	end
end
