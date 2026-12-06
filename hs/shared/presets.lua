HS = HS or {}
HS.presets = HS.presets or {}

local P = HS.presets

local TEAM_SEEKERS = (HS.const and HS.const.TEAM_SEEKERS) or 1
local TEAM_HIDERS = (HS.const and HS.const.TEAM_HIDERS) or 2

P._list = {
	{
		id = "classic",
		nameKey = "hs.preset.classic.name",
		descKey = "hs.preset.classic.desc",
		settings = {
			hideSeconds = 30,
			seekSeconds = 300,
			intermissionSeconds = 10,
			roundsToPlay = 5,
			infectionMode = false,
			teamRotation = "swap",
			maxTeamDiff = 1,
			seekerGraceSeconds = 5,
			tagRangeMeters = 4.0,
			taggingEnabled = true,
			tagOnlyMode = false,
			allowHidersKillSeekers = false,
			hiderAbilitiesEnabled = true,
			healthRegenEnabled = true,
			mapDisabled = true,
			autoTauntSeconds = 0,
			seekerSuperstrength = true,
		},
		abilities = {
			dash = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 8 },
			superjump = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 12 },
			mimic_prop = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 18 },
			invisibility = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 16 },
			smoke_bomb = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 18 },
			radar = { enabled = true, team = TEAM_SEEKERS, cooldownSeconds = 30 },
			footprint_trail = { enabled = true, team = TEAM_SEEKERS, cooldownSeconds = 22 },
		},
	},
	{
		id = "infection",
		nameKey = "hs.preset.infection.name",
		descKey = "hs.preset.infection.desc",
		settings = {
			hideSeconds = 20,
			seekSeconds = 300,
			intermissionSeconds = 10,
			roundsToPlay = 5,
			infectionMode = true,
			teamRotation = "shuffle",
			maxTeamDiff = 2,
			seekerGraceSeconds = 5,
			tagRangeMeters = 4.0,
			taggingEnabled = true,
			tagOnlyMode = false,
			allowHidersKillSeekers = false,
			hiderAbilitiesEnabled = true,
			healthRegenEnabled = true,
			mapDisabled = true,
			autoTauntSeconds = 0,
			seekerSuperstrength = true,
		},
		abilities = {
			dash = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 6 },
			superjump = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 12 },
			mimic_prop = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 18 },
			invisibility = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 16 },
			smoke_bomb = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 14 },
			radar = { enabled = true, team = TEAM_SEEKERS, cooldownSeconds = 24 },
			footprint_trail = { enabled = true, team = TEAM_SEEKERS, cooldownSeconds = 16 },
		},
	},
	{
		id = "stealth",
		nameKey = "hs.preset.stealth.name",
		descKey = "hs.preset.stealth.desc",
		settings = {
			hideSeconds = 30,
			seekSeconds = 420,
			intermissionSeconds = 10,
			roundsToPlay = 5,
			infectionMode = false,
			teamRotation = "swap",
			maxTeamDiff = 1,
			seekerGraceSeconds = 5,
			tagRangeMeters = 3.0,
			taggingEnabled = true,
			tagOnlyMode = true,
			allowHidersKillSeekers = false,
			hiderAbilitiesEnabled = true,
			healthRegenEnabled = true,
			mapDisabled = true,
			autoTauntSeconds = 60,
			seekerSuperstrength = false,
		},
		abilities = {
			dash = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 8 },
			superjump = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 12 },
			mimic_prop = { enabled = false, team = TEAM_HIDERS, cooldownSeconds = 18 },
			invisibility = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 12 },
			smoke_bomb = { enabled = true, team = TEAM_HIDERS, cooldownSeconds = 14 },
			radar = { enabled = false, team = TEAM_SEEKERS, cooldownSeconds = 30 },
			footprint_trail = { enabled = true, team = TEAM_SEEKERS, cooldownSeconds = 16 },
		},
	},
}

P._byId = {}
for i = 1, #P._list do
	P._byId[P._list[i].id] = P._list[i]
end

--- @summary Return the ordered list of all round presets.
--- @return table Array of preset definition tables
function P.list()
	return P._list
end

--- @summary Look up a preset definition by its identifier.
--- @param presetId string|nil The preset identifier
--- @return table|nil The preset definition, or nil if unknown
function P.get(presetId)
	return P._byId[tostring(presetId or "")]
end

--- @summary Build a normalized settings table from a preset, preserving existing loadout if present.
--- @param presetId string The preset identifier
--- @param currentSettings table|nil Existing settings to inherit loadout from
--- @return table|nil Normalized settings table, or nil if the preset does not exist
--- @return table|nil The resolved preset definition, or nil if unknown
function P.buildSettings(presetId, currentSettings)
	local preset = P.get(presetId)
	if not preset then return nil, nil end

	local raw = {}
	for k, v in pairs(preset.settings or {}) do
		raw[k] = v
	end

	if type(preset.abilities) == "table" then
		local perAbility = {}
		for abId, abCfg in pairs(preset.abilities) do
			perAbility[abId] = {
				enabled = abCfg.enabled == true,
				team = tonumber(abCfg.team) or TEAM_HIDERS,
				cooldownSeconds = tonumber(abCfg.cooldownSeconds) or 10,
			}
		end
		if HS.abilities_config and HS.abilities_config.normalize then
			raw.abilitiesConfig = HS.abilities_config.normalize({ perAbility = perAbility })
		else
			raw.abilitiesConfig = { perAbility = perAbility }
		end
	end

	if type(currentSettings) == "table" and type(currentSettings.loadout) == "table" then
		raw.loadout = currentSettings.loadout
	end

	if HS.settings and HS.settings.normalize then
		return HS.settings.normalize(raw, HS.settings.defaults()), preset
	end
	return raw, preset
end
