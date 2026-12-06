HS = HS or {}
HS.abilities_config = HS.abilities_config or {}

local AC = HS.abilities_config

AC.TEAM_OFF = 0
AC.TEAM_SEEKERS = 1
AC.TEAM_HIDERS = 2
AC.TEAM_BOTH = 3

AC._cooldownMultipliers = AC._cooldownMultipliers or { 0.5, 0.75, 1.0, 1.5, 2.0 }

--- @summary Get the persistence key prefix for abilities config data.
--- @return string The abilities config save prefix string
function AC.savePrefix()
	local p = (HS.settings and HS.settings.savePrefix) or "savegame.mod.settings.hs."
	return p .. "abilitiesCfg."
end

--- @summary Clamp a team assignment value to the valid range [0..3].
--- @param v number The raw team value
--- @return number The clamped team value
function AC.clampTeam(v)
	v = math.floor(tonumber(v) or 0)
	if v < 0 then return 0 end
	if v > 3 then return 3 end
	return v
end

--- @summary Check whether a configured team assignment allows a given player team.
--- @param configTeam number The ability's configured team assignment
--- @param playerTeam number The player's team ID
--- @return boolean True if the player's team is allowed
function AC.teamAllowed(configTeam, playerTeam)
	configTeam = AC.clampTeam(configTeam)
	playerTeam = tonumber(playerTeam) or 0
	if configTeam == AC.TEAM_BOTH then return true end
	if configTeam == AC.TEAM_SEEKERS then return playerTeam == (HS.const and HS.const.TEAM_SEEKERS or 1) end
	if configTeam == AC.TEAM_HIDERS then return playerTeam == (HS.const and HS.const.TEAM_HIDERS or 2) end
	return false
end

--- @summary Check whether a player on a given team is allowed to use an ability under current settings.
--- @param settings table|nil The match settings table
--- @param def table|nil The ability definition table
--- @param playerTeam number The player's team ID
--- @return boolean True if the ability is enabled and allowed for that team
function AC.isAllowedForPlayer(settings, def, playerTeam)
	if type(def) ~= "table" then return false end
	playerTeam = tonumber(playerTeam) or 0
	local seekers = (HS.const and HS.const.TEAM_SEEKERS) or 1
	local hiders = (HS.const and HS.const.TEAM_HIDERS) or 2
	if playerTeam ~= seekers and playerTeam ~= hiders then
		return false
	end

	-- The global "Hider abilities" toggle disables all abilities for hiders when off.
	if playerTeam == hiders and type(settings) == "table" and settings.hiderAbilitiesEnabled == false then
		return false
	end

	local id = tostring(def.id or "")
	local abCfgMap = type(settings) == "table"
		and type(settings.abilitiesConfig) == "table"
		and type(settings.abilitiesConfig.perAbility) == "table"
		and settings.abilitiesConfig.perAbility or nil
	local abCfg = (id ~= "" and abCfgMap and type(abCfgMap[id]) == "table") and abCfgMap[id] or nil

	if abCfg then
		if abCfg.enabled == false then
			return false
		end
		if abCfg.team ~= nil then
			return AC.teamAllowed(abCfg.team, playerTeam)
		end
	end

	return (tonumber(def.team) or hiders) == playerTeam
end

--- @summary Resolve the effective cooldown in seconds for an ability under current settings.
--- @param settings table|nil The match settings table
--- @param def table|nil The ability definition table
--- @return number Cooldown duration in seconds (minimum 0)
function AC.cooldownFor(settings, def)
	if type(def) ~= "table" then return 0 end
	local id = tostring(def.id or "")
	local abCfgMap = type(settings) == "table"
		and type(settings.abilitiesConfig) == "table"
		and type(settings.abilitiesConfig.perAbility) == "table"
		and settings.abilitiesConfig.perAbility or nil
	local abCfg = (id ~= "" and abCfgMap and type(abCfgMap[id]) == "table") and abCfgMap[id] or nil
	local cd = tonumber(abCfg and abCfg.cooldownSeconds) or tonumber(def.cooldownSeconds) or 0
	return math.max(0, cd)
end

--- @summary Build cooldown stepper options for an ability given its base cooldown.
--- @param baseCooldown number The ability's default cooldown in seconds
--- @return table Array of option entries with label and value fields
function AC.cooldownOptions(baseCooldown)
	baseCooldown = math.max(1, tonumber(baseCooldown) or 8)
	local out = {}
	for i = 1, #AC._cooldownMultipliers do
		local val = math.floor(baseCooldown * AC._cooldownMultipliers[i] + 0.5)
		val = math.max(1, val)
		out[#out + 1] = { label = tostring(val) .. "s", value = val }
	end
	return out
end

--- @summary Build team assignment stepper options using localized labels.
--- @return table Array of option entries with label and value fields
function AC.teamOptions()
	local t = HS.t or function(k) return tostring(k) end
	return {
		{ label = t("hs.team.seekers"), value = AC.TEAM_SEEKERS },
		{ label = t("hs.team.hiders"), value = AC.TEAM_HIDERS },
		{ label = t("hs.abilities.teamBoth"), value = AC.TEAM_BOTH },
	}
end

--- @summary Get the default config entry for a single ability from its definition.
--- @param def table The ability definition containing team and cooldownSeconds fields
--- @return table Default config with enabled, team, and cooldownSeconds fields
function AC.defaultForAbility(def)
	if type(def) ~= "table" then
		return { enabled = true, team = AC.TEAM_HIDERS, cooldownSeconds = 8 }
	end
	local team = AC.TEAM_HIDERS
	if tonumber(def.team) == (HS.const and HS.const.TEAM_SEEKERS or 1) then
		team = AC.TEAM_SEEKERS
	end
	return {
		enabled = true,
		team = team,
		cooldownSeconds = math.max(1, tonumber(def.cooldownSeconds) or 8),
	}
end

--- @summary Build the default abilities config from all registered ability definitions.
--- @return table The default abilities config with perAbility map
function AC.defaults()
	local out = { perAbility = {} }
	if HS.abilities and HS.abilities.list then
		local list = HS.abilities.list()
		for i = 1, #list do
			out.perAbility[list[i].id] = AC.defaultForAbility(list[i])
		end
	end
	return out
end

--- @summary Normalize an abilities config table by merging with defaults.
--- @param input table|nil The raw config input
--- @return table Normalized config with perAbility map
function AC.normalize(input)
	input = type(input) == "table" and input or {}
	local out = { perAbility = {} }
	local inputPer = type(input.perAbility) == "table" and input.perAbility or {}

	if not (HS.abilities and HS.abilities.list) then
		return out
	end

	local list = HS.abilities.list()
	for i = 1, #list do
		local def = list[i]
		local id = def.id
		local defCfg = AC.defaultForAbility(def)
		local inp = type(inputPer[id]) == "table" and inputPer[id] or {}

		local enabled = defCfg.enabled
		if inp.enabled ~= nil then enabled = (inp.enabled == true) end

		local team = defCfg.team
		if inp.team ~= nil then team = AC.clampTeam(inp.team) end

		local cd = defCfg.cooldownSeconds
		if inp.cooldownSeconds ~= nil then
			cd = math.max(1, tonumber(inp.cooldownSeconds) or cd)
		end

		out.perAbility[id] = {
			enabled = enabled,
			team = team,
			cooldownSeconds = cd,
		}
	end

	return out
end

--- @summary Read abilities config from persistent storage.
--- @param persist table|nil The persistence provider, defaults to HS.persist
--- @return table Normalized abilities config
function AC.readPersist(persist)
	local P = persist or HS.persist
	if not P or not P.ns then
		return AC.normalize({})
	end

	local ns = P.ns(AC.savePrefix())
	local input = { perAbility = {} }

	if HS.abilities and HS.abilities.list then
		local list = HS.abilities.list()
		for i = 1, #list do
			local id = list[i].id
			local enabledRaw = ns.getInt(id .. ".enabled", -1)
			local teamRaw = ns.getInt(id .. ".team", -1)
			local cdRaw = ns.getFloat(id .. ".cooldown", -1)

			if enabledRaw ~= -1 or teamRaw ~= -1 or cdRaw ~= -1 then
				input.perAbility[id] = {
					enabled = enabledRaw == -1 and nil or (enabledRaw == 1),
					team = teamRaw == -1 and nil or teamRaw,
					cooldownSeconds = cdRaw == -1 and nil or cdRaw,
				}
			end
		end
	end

	return AC.normalize(input)
end

--- @summary Write abilities config to persistent storage.
--- @param persist table|nil The persistence provider, defaults to HS.persist
--- @param config table The abilities config to save
--- @return boolean True if successfully written
function AC.writePersist(persist, config)
	local P = persist or HS.persist
	if not P or not P.ns then return false end

	local normalized = AC.normalize(config)
	local ns = P.ns(AC.savePrefix())

	if HS.abilities and HS.abilities.list then
		local list = HS.abilities.list()
		for i = 1, #list do
			local id = list[i].id
			local cfg = normalized.perAbility[id]
			if cfg then
				ns.setInt(id .. ".enabled", cfg.enabled and 1 or 0)
				ns.setInt(id .. ".team", cfg.team)
				ns.setFloat(id .. ".cooldown", cfg.cooldownSeconds)
			end
		end
	end

	return true
end
