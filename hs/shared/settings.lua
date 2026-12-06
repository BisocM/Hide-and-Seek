
HS = HS or {}
HS.settings = HS.settings or {}

local S = HS.settings

S.savePrefix = S.savePrefix or "savegame.mod.settings.hs."

--- @summary Return the default game mode settings table.
--- @return table The default settings with all fields populated
function S.defaults()
	return {
		hideSeconds = 20,
		seekSeconds = 300,
		intermissionSeconds = 10,
		roundsToPlay = 5,
		infectionMode = true,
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
	}
end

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

--- @param ns table The namespaced persistence helper
--- @param key string The setting key
--- @param default number The fallback value
--- @return number The stored or default numeric value
local function readNumber(ns, key, default)
	if ns and ns.getString then
		local s = ns.getString(key, nil)
		local n = tonumber(s)
		if n ~= nil then return n end
	end
	if ns and ns.getFloat then
		return tonumber(ns.getFloat(key, default)) or (tonumber(default) or 0)
	end
	return tonumber(default) or 0
end

--- @param v any The value to coerce
--- @return boolean True if v is truthy (true, 1, "1", or "true")
local function toBool(v)
	return v == true or v == 1 or v == "1" or v == "true"
end

--- @param ns table The namespaced persistence helper
--- @param key string The setting key
--- @param default boolean The fallback value
--- @return boolean The stored or default boolean value
local function readBool01(ns, key, default)
	if ns and ns.getString then
		local s = ns.getString(key, nil)
		if s ~= nil and s ~= "" then
			s = tostring(s)
			if s == "1" or s == "true" or s == "TRUE" or s == "True" then return true end
			if s == "0" or s == "false" or s == "FALSE" or s == "False" then return false end
		end
	end
	if ns and ns.getBool then
		return ns.getBool(key, default == true)
	end
	if ns and ns.getInt then
		return ns.getInt(key, default == true and 1 or 0) == 1
	end
	return default == true
end

--- @param inLo table|nil Loadout sub-config from the incoming settings
--- @param baseLo table|nil Loadout sub-config from the base settings
--- @return table|nil The merged loadout, or nil when neither side carries one
local function mergeLoadout(inLo, baseLo)
	inLo = (type(inLo) == "table") and inLo or nil
	baseLo = (type(baseLo) == "table") and baseLo or nil
	if not inLo and not baseLo then return nil end
	if HS.loadout and HS.loadout.normalize then
		return HS.loadout.normalize(inLo or {}, baseLo)
	end
	return inLo or baseLo
end

--- @param inCfg table|nil Abilities sub-config from the incoming settings
--- @param baseCfg table|nil Abilities sub-config from the base settings
--- @return table|nil The merged abilities config, or nil when neither side carries one
local function mergeAbilitiesConfig(inCfg, baseCfg)
	inCfg = (type(inCfg) == "table") and inCfg or nil
	baseCfg = (type(baseCfg) == "table") and baseCfg or nil
	local picked = inCfg or baseCfg
	if not picked then return nil end
	local AC = HS.abilities_config
	if AC and AC.normalize then
		local normalized = AC.normalize(picked)
		-- AC.normalize rebuilds from the ability registry and returns an empty
		-- map when that registry is not populated yet. Never let that erase a
		-- config the host already set.
		if type(normalized) == "table" and next(normalized.perAbility or {}) ~= nil then
			return normalized
		end
	end
	return picked
end

--- @summary Normalize and validate a settings table, clamping values to valid ranges.
--- @param input table|nil Raw settings input
--- @param base table|nil Base settings to merge against
--- @return table Normalized settings with all fields clamped and validated
function S.normalize(input, base)
	base = base or S.defaults()
	input = input or {}

	--- Use input value when present, otherwise fall back to base.
	--- Plain `x ~= nil and toBool(x) or base` is broken in Lua because
	--- `and` binds tighter than `or`: when toBool returns false the `or`
	--- branch fires, silently discarding the "off" value.
	local function boolField(key)
		if input[key] ~= nil then return toBool(input[key]) end
		return base[key] == true
	end

	local out = {
		hideSeconds = clamp(input.hideSeconds ~= nil and input.hideSeconds or base.hideSeconds, 20, 180),
		seekSeconds = clamp(input.seekSeconds ~= nil and input.seekSeconds or base.seekSeconds, 5 * 60, 1800),
		intermissionSeconds = clamp(input.intermissionSeconds ~= nil and input.intermissionSeconds or base.intermissionSeconds, 10, 60),
		roundsToPlay = clamp(input.roundsToPlay ~= nil and input.roundsToPlay or base.roundsToPlay, 0, 100),
		infectionMode = boolField("infectionMode"),
		teamRotation = (function()
			local r = input.teamRotation
			if r == nil then
				if toBool(input.swapTeamsEachRound) then return "swap"
				elseif input.swapTeamsEachRound == false or input.swapTeamsEachRound == 0 then return "none"
				else return base.teamRotation or "swap" end
			end
			if r == 2 or r == "shuffle" then return "shuffle" end
			if r == 0 or r == "none" then return "none" end
			return "swap"
		end)(),
		maxTeamDiff = clamp(input.maxTeamDiff ~= nil and input.maxTeamDiff or base.maxTeamDiff, 0, 10),
		seekerGraceSeconds = clamp(input.seekerGraceSeconds ~= nil and input.seekerGraceSeconds or base.seekerGraceSeconds, 5, 20),
		tagRangeMeters = clamp(input.tagRangeMeters ~= nil and input.tagRangeMeters or base.tagRangeMeters, 1.0, 20.0),
		taggingEnabled = boolField("taggingEnabled"),
		tagOnlyMode = boolField("tagOnlyMode"),
		allowHidersKillSeekers = boolField("allowHidersKillSeekers"),
		hiderAbilitiesEnabled = boolField("hiderAbilitiesEnabled"),
		healthRegenEnabled = boolField("healthRegenEnabled"),
		mapDisabled = boolField("mapDisabled"),
		autoTauntSeconds = clamp(input.autoTauntSeconds ~= nil and input.autoTauntSeconds or base.autoTauntSeconds, 0, 120),
		seekerSuperstrength = boolField("seekerSuperstrength"),
	}

	if out.tagOnlyMode then
		out.taggingEnabled = true
		out.allowHidersKillSeekers = false
	end

	-- `loadout` and `abilitiesConfig` are structured sub-configs owned by their
	-- own modules, not part of the scalar schema above. They must still be
	-- carried through: normalize() runs on every setup tick and again inside the
	-- START_MATCH reducer, so returning a table without these keys silently
	-- wipes the host's weapon/ability configuration off `state.settings` before
	-- enforcement ever gets to read it.
	out.loadout = mergeLoadout(input.loadout, base.loadout)
	out.abilitiesConfig = mergeAbilitiesConfig(input.abilitiesConfig, base.abilitiesConfig)

	return out
end

--- @summary Build the settings UI schema with localized labels and option lists.
--- @return table Array of setting groups, each with a title and items array
function S.schema()
	local lang = "en"
	if HS and HS.i18n and type(HS.i18n.detect) == "function" then
		local v = HS.i18n.detect()
		if type(v) == "string" and v ~= "" then
			lang = v
		end
	end

	if S._schema and S._schemaLang == lang then
		return S._schema
	end

	local p = S.savePrefix
	local t = HS and HS.t or function(key) return tostring(key) end
	local d = S.defaults()
	S._schema = {
		{
			title = t("hs.settings.group.round"),
			items = {
				{ key = p .. "hideSeconds", label = t("hs.settings.hideSeconds.label"), info = t("hs.settings.hideSeconds.info"), default = d.hideSeconds, options = { { label = "00:20", value = 20 }, { label = "00:30", value = 30 }, { label = "00:45", value = 45 }, { label = "01:00", value = 60 }, { label = "01:15", value = 75 }, { label = "01:30", value = 90 } } },
				{ key = p .. "seekSeconds", label = t("hs.settings.seekSeconds.label"), info = t("hs.settings.seekSeconds.info"), default = d.seekSeconds, options = { { label = "05:00", value = 300 }, { label = "07:00", value = 420 }, { label = "10:00", value = 600 }, { label = "12:00", value = 720 }, { label = "15:00", value = 900 }, { label = "20:00", value = 1200 } } },
				{ key = p .. "intermissionSeconds", label = t("hs.settings.intermissionSeconds.label"), info = t("hs.settings.intermissionSeconds.info"), default = d.intermissionSeconds, options = { { label = "00:10", value = 10 }, { label = "00:15", value = 15 }, { label = "00:20", value = 20 }, { label = "00:30", value = 30 } } },
				{ key = p .. "roundsToPlay", label = t("hs.settings.roundsToPlay.label"), info = t("hs.settings.roundsToPlay.info"), default = d.roundsToPlay, options = { { label = t("hs.common.infinite"), value = 0 }, { label = "3", value = 3 }, { label = "5", value = 5 }, { label = "7", value = 7 }, { label = "10", value = 10 } } },
			},
		},
		{
			title = t("hs.settings.group.teams"),
			items = {
				{ key = p .. "infectionMode", label = t("hs.settings.infectionMode.label"), info = t("hs.settings.infectionMode.info"), default = d.infectionMode and 1 or 0, options = { { label = t("hs.common.on"), value = 1 }, { label = t("hs.common.off"), value = 0 } } },
				{ key = p .. "teamRotation", label = t("hs.settings.teamRotation.label"), info = t("hs.settings.teamRotation.info"), default = (d.teamRotation == "shuffle" and 2 or (d.teamRotation == "none" and 0 or 1)), options = { { label = t("hs.settings.teamRotation.swap"), value = 1 }, { label = t("hs.settings.teamRotation.shuffle"), value = 2 }, { label = t("hs.common.off"), value = 0 } } },
				{ key = p .. "maxTeamDiff", label = t("hs.settings.maxTeamDiff.label"), info = t("hs.settings.maxTeamDiff.info"), default = d.maxTeamDiff, options = { { label = "0", value = 0 }, { label = "1", value = 1 }, { label = "2", value = 2 }, { label = "3", value = 3 } } },
			},
		},
		{
			title = t("hs.settings.group.tagging"),
			items = {
				{ key = p .. "taggingEnabled", label = t("hs.settings.taggingEnabled.label"), info = t("hs.settings.taggingEnabled.info"), default = d.taggingEnabled and 1 or 0, options = { { label = t("hs.common.on"), value = 1 }, { label = t("hs.common.off"), value = 0 } } },
				{ key = p .. "tagOnlyMode", label = t("hs.settings.tagOnlyMode.label"), info = t("hs.settings.tagOnlyMode.info"), default = d.tagOnlyMode and 1 or 0, options = { { label = t("hs.common.off"), value = 0 }, { label = t("hs.common.on"), value = 1 } } },
				{ key = p .. "tagRangeMeters", label = t("hs.settings.tagRangeMeters.label"), info = t("hs.settings.tagRangeMeters.info"), default = d.tagRangeMeters, options = { { label = "3m", value = 3.0 }, { label = "4m", value = 4.0 }, { label = "5m", value = 5.0 }, { label = "6m", value = 6.0 } } },
			},
		},
		{
			title = t("hs.settings.group.gameplay"),
			items = {
				{ key = p .. "seekerGraceSeconds", label = t("hs.settings.seekerGraceSeconds.label"), info = t("hs.settings.seekerGraceSeconds.info"), default = d.seekerGraceSeconds, options = { { label = "5s", value = 5 }, { label = "7s", value = 7 }, { label = "10s", value = 10 } } },
				{ key = p .. "allowHidersKillSeekers", label = t("hs.settings.allowHidersKillSeekers.label"), info = t("hs.settings.allowHidersKillSeekers.info"), default = d.allowHidersKillSeekers and 1 or 0, options = { { label = t("hs.common.off"), value = 0 }, { label = t("hs.common.on"), value = 1 } } },
				{ key = p .. "hiderAbilitiesEnabled", label = t("hs.settings.hiderAbilitiesEnabled.label"), info = t("hs.settings.hiderAbilitiesEnabled.info"), default = d.hiderAbilitiesEnabled and 1 or 0, options = { { label = t("hs.common.on"), value = 1 }, { label = t("hs.common.off"), value = 0 } } },
				{ key = p .. "healthRegenEnabled", label = t("hs.settings.healthRegenEnabled.label"), info = t("hs.settings.healthRegenEnabled.info"), default = d.healthRegenEnabled and 1 or 0, options = { { label = t("hs.common.on"), value = 1 }, { label = t("hs.common.off"), value = 0 } } },
				{ key = p .. "mapDisabled", label = t("hs.settings.mapDisabled.label"), info = t("hs.settings.mapDisabled.info"), default = d.mapDisabled and 1 or 0, options = { { label = t("hs.common.on"), value = 1 }, { label = t("hs.common.off"), value = 0 } } },
				{ key = p .. "autoTauntSeconds", label = t("hs.settings.autoTauntSeconds.label"), info = t("hs.settings.autoTauntSeconds.info"), default = d.autoTauntSeconds, options = { { label = t("hs.common.off"), value = 0 }, { label = "30s", value = 30 }, { label = "45s", value = 45 }, { label = "60s", value = 60 } } },
				{ key = p .. "seekerSuperstrength", label = t("hs.settings.seekerSuperstrength.label"), info = t("hs.settings.seekerSuperstrength.info"), default = d.seekerSuperstrength and 1 or 0, options = { { label = t("hs.common.on"), value = 1 }, { label = t("hs.common.off"), value = 0 } } },
			},
		},
	}
	S._schemaLang = lang
	return S._schema
end

--- @summary Find the 1-based option index whose value matches the item's default.
--- @param item table A schema item with options and default fields
--- @return number The matching index, or 1 as fallback
function S.defaultIndex(item)
	local options = item and item.options
	local def = item and item.default
	if type(options) ~= "table" or def == nil then
		return 1
	end
	for i = 1, #options do
		if options[i].value == def then
			return i
		end
	end
	return 1
end

--- @summary Write default settings values into persistent storage for any missing keys.
--- @param persist table|nil The persistence provider, defaults to HS.persist
--- @return nil
function S.ensureSavegameDefaults(persist)
	local P = persist or HS.persist
	if not P or not P.ns then return end

	local d = S.defaults()
	local ns = P.ns(S.savePrefix)

	ns.ensureFloat("hideSeconds", d.hideSeconds)
	ns.ensureFloat("seekSeconds", d.seekSeconds)
	ns.ensureFloat("intermissionSeconds", d.intermissionSeconds)
	ns.ensureFloat("roundsToPlay", d.roundsToPlay)
	ns.ensureInt("infectionMode", d.infectionMode and 1 or 0)
	ns.ensureInt("teamRotation", d.teamRotation == "shuffle" and 2 or (d.teamRotation == "none" and 0 or 1))
	ns.ensureFloat("maxTeamDiff", d.maxTeamDiff)
	local grace = ns.ensureFloat("seekerGraceSeconds", d.seekerGraceSeconds)
	if (tonumber(grace) or 0) < 5 then
		ns.setFloat("seekerGraceSeconds", 5)
	end
	ns.ensureFloat("tagRangeMeters", d.tagRangeMeters)
	ns.ensureInt("taggingEnabled", d.taggingEnabled and 1 or 0)
	ns.ensureInt("tagOnlyMode", d.tagOnlyMode and 1 or 0)
	ns.ensureInt("allowHidersKillSeekers", d.allowHidersKillSeekers and 1 or 0)
	ns.ensureInt("hiderAbilitiesEnabled", d.hiderAbilitiesEnabled and 1 or 0)
	ns.ensureInt("healthRegenEnabled", d.healthRegenEnabled and 1 or 0)
	ns.ensureInt("mapDisabled", d.mapDisabled and 1 or 0)
	ns.ensureFloat("autoTauntSeconds", d.autoTauntSeconds)
	ns.ensureInt("seekerSuperstrength", d.seekerSuperstrength and 1 or 0)
end

--- @param schema table The settings schema returned by S.schema()
--- @param fullKey string The full persistence key for the setting
--- @param rawVal number|string The serialized option value to match
--- @return number The matching 1-based option index, or 1 if not found
local function findOptionIndex(schema, fullKey, rawVal)
	local rawNum = tonumber(rawVal)
	local rawStr = tostring(rawVal)
	for i = 1, #schema do
		local items = schema[i] and schema[i].items or {}
		for j = 1, #items do
			local item = items[j]
			if item and item.key == fullKey and type(item.options) == "table" then
				for k = 1, #item.options do
					local optVal = item.options[k].value
					if tostring(optVal) == rawStr then
						return k
					end
					local optNum = tonumber(optVal)
					if rawNum ~= nil and optNum ~= nil and math.abs(optNum - rawNum) < 0.001 then
						return k
					end
				end
				return S.defaultIndex(item)
			end
		end
	end
	return 1
end

--- @summary Write normalized match settings and matching stepper indices to persistent storage.
--- @param persist table|nil The persistence provider, defaults to HS.persist
--- @param settings table The normalized settings table to persist
--- @return boolean True if written successfully
function S.writeSavegameSettings(persist, settings)
	local P = persist or HS.persist
	if not P or not P.ns or type(settings) ~= "table" then return false end

	local norm = S.normalize(settings, S.defaults())
	local ns = P.ns(S.savePrefix)
	local schema = S.schema()

	local rotNum = 1
	if norm.teamRotation == "shuffle" then
		rotNum = 2
	elseif norm.teamRotation == "none" then
		rotNum = 0
	end

	local values = {
		hideSeconds = norm.hideSeconds,
		seekSeconds = norm.seekSeconds,
		intermissionSeconds = norm.intermissionSeconds,
		roundsToPlay = norm.roundsToPlay,
		infectionMode = norm.infectionMode and 1 or 0,
		teamRotation = rotNum,
		maxTeamDiff = norm.maxTeamDiff,
		seekerGraceSeconds = norm.seekerGraceSeconds,
		tagRangeMeters = norm.tagRangeMeters,
		taggingEnabled = norm.taggingEnabled and 1 or 0,
		tagOnlyMode = norm.tagOnlyMode and 1 or 0,
		allowHidersKillSeekers = norm.allowHidersKillSeekers and 1 or 0,
		hiderAbilitiesEnabled = norm.hiderAbilitiesEnabled and 1 or 0,
		healthRegenEnabled = norm.healthRegenEnabled and 1 or 0,
		mapDisabled = norm.mapDisabled and 1 or 0,
		autoTauntSeconds = norm.autoTauntSeconds,
		seekerSuperstrength = norm.seekerSuperstrength and 1 or 0,
	}

	for field, rawVal in pairs(values) do
		local fullKey = S.savePrefix .. field
		local idx = findOptionIndex(schema, fullKey, rawVal)
		ns.setString(field, tostring(rawVal))
		ns.setInt(field .. ".index", idx)
	end

	if type(norm.abilitiesConfig) == "table" and HS.abilities_config and HS.abilities_config.writePersist then
		HS.abilities_config.writePersist(P, norm.abilitiesConfig)
	end
	if type(norm.loadout) == "table" and HS.loadout and HS.loadout.writePersist then
		HS.loadout.writePersist(P, norm.loadout)
	end

	return true
end

--- @summary Read all settings from persistent storage into a payload for match start.
--- @param persist table|nil The persistence provider, defaults to HS.persist
--- @return table The settings payload including loadout if enabled
function S.readHostStartPayload(persist)
	local P = persist or HS.persist
	if not P or not P.ns then return S.normalize({}, S.defaults()) end

	local d = S.defaults()
	local ns = P.ns(S.savePrefix)

	local payload = {
		hideSeconds = readNumber(ns, "hideSeconds", d.hideSeconds),
		seekSeconds = readNumber(ns, "seekSeconds", d.seekSeconds),
		intermissionSeconds = readNumber(ns, "intermissionSeconds", d.intermissionSeconds),
		roundsToPlay = readNumber(ns, "roundsToPlay", d.roundsToPlay),
		infectionMode = readBool01(ns, "infectionMode", d.infectionMode),
		teamRotation = readNumber(ns, "teamRotation", 1),
		maxTeamDiff = readNumber(ns, "maxTeamDiff", d.maxTeamDiff),
		seekerGraceSeconds = readNumber(ns, "seekerGraceSeconds", d.seekerGraceSeconds),
		tagRangeMeters = readNumber(ns, "tagRangeMeters", d.tagRangeMeters),
		taggingEnabled = readBool01(ns, "taggingEnabled", d.taggingEnabled),
		tagOnlyMode = readBool01(ns, "tagOnlyMode", d.tagOnlyMode),
		allowHidersKillSeekers = readBool01(ns, "allowHidersKillSeekers", d.allowHidersKillSeekers),
		hiderAbilitiesEnabled = readBool01(ns, "hiderAbilitiesEnabled", d.hiderAbilitiesEnabled),
		healthRegenEnabled = readBool01(ns, "healthRegenEnabled", d.healthRegenEnabled),
		mapDisabled = readBool01(ns, "mapDisabled", d.mapDisabled),
		autoTauntSeconds = readNumber(ns, "autoTauntSeconds", d.autoTauntSeconds),
		seekerSuperstrength = readBool01(ns, "seekerSuperstrength", d.seekerSuperstrength),
	}

	if HS.loadout and HS.loadout.readPersist then
		-- Loadout config is managed separately from the fixed settings schema.
		-- Preserve infiniteAmmo and saved tool assignments even when restrictions
		-- are toggled off so settings normalization never wipes them.
		local lo = HS.loadout.readPersist(P, { discoverIfMissing = false })
		if type(lo) == "table" and (lo.enabled == true or lo.infiniteAmmo == true or (type(lo.tools) == "table" and #lo.tools > 0)) then
			payload.loadout = lo
		else
			payload.loadout = { enabled = false, infiniteAmmo = false }
		end
	end

	if HS.abilities_config and HS.abilities_config.readPersist then
		local abCfg = HS.abilities_config.readPersist(P)
		if type(abCfg) == "table" then
			payload.abilitiesConfig = abCfg
		end
	end

	return payload
end
