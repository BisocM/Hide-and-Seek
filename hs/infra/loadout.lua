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
		-- Track per-player per-tool enabled state to avoid redundant API calls
		playerToolState = {},
	}
	return state._loadoutCache
end

--- @param cache table The loadout enforcement cache
--- @return nil
local function deactivate(cache)
	logInfo("loadout enforcement disabled")
	cache.active = false
	cache.toolsKey = ""
	cache.loggedActivation = false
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

--- @param playerId number The player ID
--- @param toolId string The tool identifier
--- @return string A composite cache key for player-tool state
local function playerCacheKey(playerId, toolId)
	return tostring(playerId) .. ":" .. tostring(toolId)
end

--- @summary Reset loadout enforcement for the given state.
--- @param state table The game state containing loadout cache
--- @return nil
function L.reset(state)
	if type(state) ~= "table" then return end
	local cache = ensureCache(state)
	if cache.active then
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
						local cacheKey = playerCacheKey(pid, toolId)
						local prev = cache.playerToolState[cacheKey]

						if shouldAllow then
							-- ALLOW path: cached — only call API on state change
							if prev ~= true then
								safeSetToolEnabled(toolId, true, pid)
								cache.playerToolState[cacheKey] = true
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
							-- DENY path: cached, but also write the global
							-- registry key to counter any mod that uses SetBool
							-- to force-enable their tools at init time.
							if prev ~= false then
								safeSetToolEnabled(toolId, false, pid)
								if type(SetBool) == "function" then
									SetBool("game.tool." .. toolId .. ".enabled", false)
								end
								cache.playerToolState[cacheKey] = false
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
