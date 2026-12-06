HS = HS or {}
HS.i18n = HS.i18n or {}

local I = HS.i18n

I.defaultLanguage = I.defaultLanguage or "en"
I.language = I.language or nil

I.detect = I.detect or function()
	local langId = (HS.engine and HS.engine.languageId and HS.engine.languageId()) or 0
	langId = math.floor(tonumber(langId) or 0)

	if langId == 7 then return "ru" end
	return "en"
end

I.strings = I.strings or {
	en = {
		["hs.title"] = "Hide & Seek",

		["hs.common.on"] = "On",
		["hs.common.off"] = "Off",
		["hs.common.infinite"] = "Infinite",

		["hs.phase.setup"] = "Setup",
		["hs.phase.hiding"] = "Hiding",
		["hs.phase.seeking"] = "Seeking",
		["hs.phase.intermission"] = "Intermission",

		["hs.role.seeker"] = "SEEKER",
		["hs.role.hider"] = "HIDER",
		["hs.role.spectator"] = "SPECTATOR",

		["hs.team.seekers"] = "Seekers",
		["hs.team.hiders"] = "Hiders",

		["hs.status.playing"] = "Playing",
		["hs.status.spectating"] = "Spectating",

		["hs.toast.welcome"] = "Welcome. Choose a team.",
		["hs.toast.lateJoin"] = "Match in progress. You'll join next round.",
		["hs.toast.needPlayersPerTeam"] = "Need at least 2 players (1 per team).",
		["hs.toast.notEnoughPlayers"] = "Not enough players to continue.",
		["hs.toast.hideStarted"] = "Hide phase started!",
		["hs.toast.seekStarted"] = "Seek phase started!",
		["hs.toast.roundOver"] = "Round over.",
		["hs.toast.matchComplete"] = "Match complete. Returning to setup.",
		["hs.toast.hostOnly"] = "Host only action.",
		["hs.toast.teamImbalance"] = "That team would exceed max difference.",

		["hs.toast.taggingOffEliminate"] = "Tagging is off. Eliminate hiders to catch.",
		["hs.toast.noHiderInRange"] = "No hider in range.",
		["hs.toast.mimicNeedDynamicProp"] = "Aim at a dynamic prop to mimic.",
		["hs.toast.mimicInvalidTarget"] = "That target cannot be mimicked.",
		["hs.toast.mimicTooComplex"] = "That prop is too complex to mimic.",
		["hs.toast.mimicUnavailable"] = "Mimic failed. Try another prop.",
		["hs.toast.radarPing"] = "Closest hider: ~{distance}m",
		["hs.toast.radarNoTarget"] = "No hiders detected.",
		["hs.toast.footprintsFound"] = "Footprint trail detected ({count} prints)",
		["hs.toast.footprintsNone"] = "No recent footprints nearby.",
		["hs.toast.presetApplied"] = "Preset applied: {name}",
		["hs.abilities.teamBoth"] = "Both",
		["hs.ui.taunt.hint"] = "[{key}] Whistle",
		["hs.ui.footprints.scanning"] = "TRACKING FOOTPRINTS",
		["hs.ui.mimic.active"] = "Mimic mode active",
		["hs.ui.mimic.confirm"] = "Press {key} again to transform into highlighted prop",
		["hs.ui.mimic.cancel"] = "Press {key} again without a valid target to cancel",

		["hs.ui.pickRole.tagPrompt"] = "Press E to tag",
		["hs.ui.pickRole.eliminatePrompt"] = "Eliminate to catch",
		["hs.ui.action.tag"] = "Tag",

		["hs.ui.hostMenu.title"] = "Host Menu",
		["hs.ui.hostMenu.settings"] = "Game Mode Settings",
		["hs.ui.hostMenu.start"] = "Start",

		["hs.ui.adminMenu.title"] = "Admin Menu",
		["hs.ui.adminMenu.pauseButton"] = "HS Admin",
		["hs.ui.adminMenu.close"] = "Close",
		["hs.ui.adminMenu.enforcement"] = "Loadout enforcement",
		["hs.ui.adminMenu.infiniteAmmo"] = "Infinite ammo",
		["hs.ui.adminMenu.refreshTools"] = "Refresh tools",
		["hs.ui.adminMenu.disableAll"] = "Disable all",
		["hs.ui.adminMenu.seekersOnly"] = "Seekers only",
		["hs.ui.adminMenu.hidersOnly"] = "Hiders only",
		["hs.ui.adminMenu.both"] = "Both",
		["hs.ui.adminMenu.weaponsTitle"] = "Tools & Weapons",
		["hs.ui.loadout.both"] = "Both",

		["hs.ui.adminMenu.tabLoadout"] = "Loadout",
		["hs.ui.adminMenu.tabAbilities"] = "Abilities",
		["hs.ui.adminMenu.tabPresets"] = "Presets",
		["hs.ui.adminMenu.abilitiesTitle"] = "Ability Configuration",
		["hs.ui.adminMenu.abilityEnabled"] = "Enabled",
		["hs.ui.adminMenu.abilityTeam"] = "Team",
		["hs.ui.adminMenu.abilityCooldown"] = "Cooldown",
		["hs.ui.adminMenu.resetAbilities"] = "Reset defaults",
		["hs.ui.adminMenu.applyPreset"] = "Apply",
		["hs.ui.adminMenu.activePreset"] = "Active",
		["hs.ui.adminMenu.presetsNote"] = "Applies rules & ability balance. Takes effect immediately.",
		["hs.ui.adminMenu.synced"] = "Saved",
		["hs.ui.adminMenu.syncing"] = "Saving...",
		["hs.ui.adminMenu.setAll"] = "Set all",
		["hs.ui.adminMenu.enforcementHint"] = "Enforcement off — all players keep default tools.",

		["hs.preset.classic.name"] = "Classic",
		["hs.preset.classic.desc"] = "Standard Hide & Seek with balanced abilities and team swap.",
		["hs.preset.infection.name"] = "Infection",
		["hs.preset.infection.desc"] = "Caught hiders join the seekers. Faster mobility and tracking cooldowns.",
		["hs.preset.stealth.name"] = "Stealth",
		["hs.preset.stealth.desc"] = "No radar. Seekers hunt via footprints and whistles; hiders rely on invisibility and smoke.",

		["hs.ui.scoreboard.title"] = "SCOREBOARD",
		["hs.ui.scoreboard.player"] = "Player",
		["hs.ui.scoreboard.tags"] = "Tags",
		["hs.ui.scoreboard.kills"] = "Kills",
		["hs.ui.scoreboard.survivals"] = "Surv",
		["hs.ui.scoreboard.taunts"] = "Taunts",
		["hs.ui.scoreboard.alive"] = "Alive",
		["hs.ui.scoreboard.out"] = "Out",
		["hs.ui.scoreboard.spectators"] = "Spectators",
		["hs.ui.scoreboard.hint"] = "Hold TAB to toggle scoreboard",

		["hs.ui.settings.title"] = "GAME MODE SETTINGS",
		["hs.ui.settings.resetDefaults"] = "Reset to defaults",
		["hs.ui.settings.close"] = "Close",

		["hs.ui.teams.title"] = "Join a team",
		["hs.ui.teams.starting"] = "Starting...",
		["hs.ui.teams.lockingIn"] = "Locking teams in",
		["hs.ui.teams.autoAssigningIn"] = "Auto assigning teams in",
		["hs.ui.teams.join"] = "Join",
		["hs.ui.teams.leave"] = "Leave",

		["hs.settings.group.round"] = "Round",
		["hs.settings.group.rules"] = "Rules",
		["hs.settings.group.teams"] = "Teams",
		["hs.settings.group.tagging"] = "Tagging",
		["hs.settings.group.gameplay"] = "Gameplay",

		["hs.settings.hideSeconds.label"] = "Hiding time",
		["hs.settings.hideSeconds.info"] = "How long seekers are locked/blinded at round start.",
		["hs.settings.seekSeconds.label"] = "Seeking time",
		["hs.settings.seekSeconds.info"] = "Time limit for seekers to find everyone.",
		["hs.settings.intermissionSeconds.label"] = "Intermission",
		["hs.settings.intermissionSeconds.info"] = "Break between rounds.",
		["hs.settings.roundsToPlay.label"] = "Rounds",
		["hs.settings.roundsToPlay.info"] = "Number of rounds to play (0 = infinite).",

		["hs.settings.infectionMode.label"] = "Infection mode",
		["hs.settings.infectionMode.info"] = "Tagged hiders become seekers (instead of being eliminated).",
		["hs.settings.teamRotation.label"] = "Team rotation",
		["hs.settings.teamRotation.info"] = "How teams are reassigned between rounds.",
		["hs.settings.teamRotation.swap"] = "Swap",
		["hs.settings.teamRotation.shuffle"] = "Shuffle",
		["hs.settings.maxTeamDiff.label"] = "Max team difference",
		["hs.settings.maxTeamDiff.info"] = "Limit team stacking (0 = perfectly even).",
		["hs.settings.seekerGraceSeconds.label"] = "Seeker grace",
		["hs.settings.seekerGraceSeconds.info"] = "Invulnerability for seekers after seeking starts (prevents instant trap kills when hiders can kill seekers).",
		["hs.settings.tagRangeMeters.label"] = "Tag range",
		["hs.settings.tagRangeMeters.info"] = "Max distance for seeker tagging interaction.",
		["hs.settings.taggingEnabled.label"] = "Tagging",
		["hs.settings.taggingEnabled.info"] = "If disabled, seekers must eliminate hiders by damage (no E-tagging).",
		["hs.settings.tagOnlyMode.label"] = "Tag only",
		["hs.settings.tagOnlyMode.info"] = "Disables damage between seekers/hiders. Catching is via tagging only.",
		["hs.settings.allowHidersKillSeekers.label"] = "Hiders can kill seekers",
		["hs.settings.allowHidersKillSeekers.info"] = "If enabled, hiders can eliminate seekers by damage. If disabled, damage from hiders is ignored (seekers can still die to environment/suicide).",
		["hs.settings.hiderAbilitiesEnabled.label"] = "Hider abilities",
		["hs.settings.hiderAbilitiesEnabled.info"] = "Enable hider abilities (dash/super jump/mimic).",
		["hs.settings.healthRegenEnabled.label"] = "Health regeneration",
		["hs.settings.healthRegenEnabled.info"] = "Enable health regeneration for active players.",
		["hs.settings.mapDisabled.label"] = "Disable map",
		["hs.settings.mapDisabled.info"] = "Disable the in-game map for all players.",
		["hs.settings.autoTauntSeconds.label"] = "Auto-whistle",
		["hs.settings.autoTauntSeconds.info"] = "Periodically plays an audible whistle from alive hiders during Seeking (Off = manual T only).",
		["hs.settings.seekerSuperstrength.label"] = "Seeker superstrength",
		["hs.settings.seekerSuperstrength.info"] = "Seekers can lift (RMB) and throw (LMB) heavy objects and vehicles.",

		["hs.ui.blind.title"] = "Seekers: WAIT",
		["hs.ui.blind.subtitle"] = "Hiders are hiding. Time left: {time}",

		["hs.ui.spectating.title"] = "Spectating",
		["hs.ui.spectating.subtitle"] = "Wait for the next round.",
		["hs.ui.spectating.following"] = "Spectating {name}",
		["hs.ui.spectating.noTeammate"] = "No active teammate to spectate.",
		["hs.ui.spectating.cycleHint"] = "Mouse wheel: switch teammate",

		["hs.banner.victory"] = "{winner} won!",
		["hs.ui.victory.seekers"] = "Seekers win!",
		["hs.ui.victory.hiders"] = "Hiders win!",

		["hs.ui.label.round"] = "Round",
		["hs.ui.label.phase"] = "Phase",
		["hs.ui.label.team"] = "Team",
		["hs.ui.label.seekers"] = "Seekers",
		["hs.ui.label.hiders"] = "Hiders",
		["hs.ui.label.status"] = "Status",

		["hs.ui.top.winsPrefix"] = "Wins: ",
		["hs.ui.top.rounds"] = "Rounds",
	},
	ru = {
		["hs.title"] = "Прятки",

		["hs.common.on"] = "Вкл",
		["hs.common.off"] = "Выкл",
		["hs.common.infinite"] = "Бесконечно",

		["hs.phase.setup"] = "Настройка",
		["hs.phase.hiding"] = "Прятки",
		["hs.phase.seeking"] = "Поиск",
		["hs.phase.intermission"] = "Перерыв",

		["hs.role.seeker"] = "ИСКАТЕЛЬ",
		["hs.role.hider"] = "ПРЯЧУЩИЙСЯ",
		["hs.role.spectator"] = "НАБЛЮДАТЕЛЬ",

		["hs.team.seekers"] = "Искатели",
		["hs.team.hiders"] = "Прячущиеся",

		["hs.status.playing"] = "Играет",
		["hs.status.spectating"] = "Наблюдение",

		["hs.toast.welcome"] = "Добро пожаловать. Выберите команду.",
		["hs.toast.lateJoin"] = "Матч уже идёт. Вы присоединитесь в следующем раунде.",
		["hs.toast.needPlayersPerTeam"] = "Нужно минимум 2 игрока (по одному в каждой команде).",
		["hs.toast.notEnoughPlayers"] = "Недостаточно игроков для продолжения.",
		["hs.toast.hideStarted"] = "Фаза пряток началась!",
		["hs.toast.seekStarted"] = "Фаза поиска началась!",
		["hs.toast.roundOver"] = "Раунд завершён.",
		["hs.toast.matchComplete"] = "Матч завершён. Возврат в настройку.",
		["hs.toast.hostOnly"] = "Действие доступно только хосту.",
		["hs.toast.teamImbalance"] = "Эта команда превысит допустимую разницу.",

		["hs.toast.taggingOffEliminate"] = "Отмечание отключено. Устраняйте прячущихся, чтобы поймать.",
		["hs.toast.noHiderInRange"] = "Нет прячущегося в радиусе.",
		["hs.toast.mimicNeedDynamicProp"] = "Наведитесь на динамический объект, чтобы замаскироваться.",
		["hs.toast.mimicInvalidTarget"] = "Эту цель нельзя использовать для маскировки.",
		["hs.toast.mimicTooComplex"] = "Этот объект слишком сложный для маскировки.",
		["hs.toast.mimicUnavailable"] = "Маскировка не удалась. Выберите другой объект.",
		["hs.toast.radarPing"] = "Ближайший прячущийся: ~{distance}м",
		["hs.toast.radarNoTarget"] = "Прячущиеся не обнаружены.",
		["hs.toast.footprintsFound"] = "Обнаружены следы ({count})",
		["hs.toast.footprintsNone"] = "Свежих следов рядом нет.",
		["hs.toast.presetApplied"] = "Пресет применён: {name}",
		["hs.abilities.teamBoth"] = "Обе",
		["hs.ui.taunt.hint"] = "[{key}] Свист",
		["hs.ui.footprints.scanning"] = "ПОИСК СЛЕДОВ",
		["hs.ui.mimic.active"] = "Режим маскировки активен",
		["hs.ui.mimic.confirm"] = "Нажмите {key} ещё раз, чтобы превратиться в выделенный объект",
		["hs.ui.mimic.cancel"] = "Нажмите {key} ещё раз без подходящей цели, чтобы отменить",

		["hs.ui.pickRole.tagPrompt"] = "Нажмите E, чтобы поймать",
		["hs.ui.pickRole.eliminatePrompt"] = "Устраните, чтобы поймать",
		["hs.ui.action.tag"] = "Поймать",

		["hs.ui.hostMenu.title"] = "Меню хоста",
		["hs.ui.hostMenu.settings"] = "Настройки режима",
		["hs.ui.hostMenu.start"] = "Старт",

		["hs.ui.adminMenu.title"] = "Админ-меню",
		["hs.ui.adminMenu.pauseButton"] = "HS Админ",
		["hs.ui.adminMenu.close"] = "Закрыть",
		["hs.ui.adminMenu.enforcement"] = "Ограничение оружия",
		["hs.ui.adminMenu.infiniteAmmo"] = "Бесконечные патроны",
		["hs.ui.adminMenu.refreshTools"] = "Обновить инструменты",
		["hs.ui.adminMenu.disableAll"] = "Отключить все",
		["hs.ui.adminMenu.seekersOnly"] = "Только искатели",
		["hs.ui.adminMenu.hidersOnly"] = "Только прячущиеся",
		["hs.ui.adminMenu.both"] = "Обе команды",
		["hs.ui.adminMenu.weaponsTitle"] = "Инструменты и оружие",
		["hs.ui.loadout.both"] = "Обе команды",

		["hs.ui.adminMenu.tabLoadout"] = "Снаряжение",
		["hs.ui.adminMenu.tabAbilities"] = "Способности",
		["hs.ui.adminMenu.tabPresets"] = "Пресеты",
		["hs.ui.adminMenu.abilitiesTitle"] = "Настройка способностей",
		["hs.ui.adminMenu.abilityEnabled"] = "Включено",
		["hs.ui.adminMenu.abilityTeam"] = "Команда",
		["hs.ui.adminMenu.abilityCooldown"] = "Перезарядка",
		["hs.ui.adminMenu.resetAbilities"] = "Сбросить",
		["hs.ui.adminMenu.applyPreset"] = "Применить",
		["hs.ui.adminMenu.activePreset"] = "Активен",
		["hs.ui.adminMenu.presetsNote"] = "Применяет правила и баланс способностей.",
		["hs.ui.adminMenu.synced"] = "Сохранено",
		["hs.ui.adminMenu.syncing"] = "Сохранение...",
		["hs.ui.adminMenu.setAll"] = "Все",
		["hs.ui.adminMenu.enforcementHint"] = "Ограничение выкл — игроки используют обычное оружие.",

		["hs.preset.classic.name"] = "Классика",
		["hs.preset.classic.desc"] = "Стандартные прятки со сбалансированными способностями и сменой команд.",
		["hs.preset.infection.name"] = "Заражение",
		["hs.preset.infection.desc"] = "Пойманные прячущиеся становятся искателями. Ускоренная перезарядка способностей.",
		["hs.preset.stealth.name"] = "Стелс",
		["hs.preset.stealth.desc"] = "Без радара. Искатели выслеживают по следам и свисту; прячущиеся используют невидимость и дым.",

		["hs.ui.scoreboard.title"] = "ТАБЛИЦА СЧЁТА",
		["hs.ui.scoreboard.player"] = "Игрок",
		["hs.ui.scoreboard.tags"] = "Метки",
		["hs.ui.scoreboard.kills"] = "Убийства",
		["hs.ui.scoreboard.survivals"] = "Выжил",
		["hs.ui.scoreboard.taunts"] = "Свист",
		["hs.ui.scoreboard.alive"] = "Жив",
		["hs.ui.scoreboard.out"] = "Выбыл",
		["hs.ui.scoreboard.spectators"] = "Наблюдатели",
		["hs.ui.scoreboard.hint"] = "Удерживайте TAB для таблицы счёта",

		["hs.ui.settings.title"] = "НАСТРОЙКИ РЕЖИМА",
		["hs.ui.settings.resetDefaults"] = "Сбросить",
		["hs.ui.settings.close"] = "Закрыть",

		["hs.ui.teams.title"] = "Выберите команду",
		["hs.ui.teams.starting"] = "Запуск...",
		["hs.ui.teams.lockingIn"] = "Фиксация команд через",
		["hs.ui.teams.autoAssigningIn"] = "Автораспределение через",
		["hs.ui.teams.join"] = "Вступить",
		["hs.ui.teams.leave"] = "Выйти",

		["hs.settings.group.round"] = "Раунд",
		["hs.settings.group.rules"] = "Правила",
		["hs.settings.group.teams"] = "Команды",
		["hs.settings.group.tagging"] = "Метка",
		["hs.settings.group.gameplay"] = "Геймплей",

		["hs.settings.hideSeconds.label"] = "Время пряток",
		["hs.settings.hideSeconds.info"] = "Сколько времени искатели заблокированы/ослеплены в начале раунда.",
		["hs.settings.seekSeconds.label"] = "Время поиска",
		["hs.settings.seekSeconds.info"] = "Лимит времени для искателей, чтобы найти всех.",
		["hs.settings.intermissionSeconds.label"] = "Перерыв",
		["hs.settings.intermissionSeconds.info"] = "Пауза между раундами.",
		["hs.settings.roundsToPlay.label"] = "Раунды",
		["hs.settings.roundsToPlay.info"] = "Количество раундов (0 = бесконечно).",

		["hs.settings.infectionMode.label"] = "Режим заражения",
		["hs.settings.infectionMode.info"] = "Пойманные прячущиеся становятся искателями (вместо выбывания).",
		["hs.settings.teamRotation.label"] = "Ротация команд",
		["hs.settings.teamRotation.info"] = "Как команды перераспределяются между раундами.",
		["hs.settings.teamRotation.swap"] = "Обмен",
		["hs.settings.teamRotation.shuffle"] = "Случайно",
		["hs.settings.maxTeamDiff.label"] = "Макс. разница команд",
		["hs.settings.maxTeamDiff.info"] = "Ограничить перекос команд (0 = строго поровну).",
		["hs.settings.seekerGraceSeconds.label"] = "Неуязвимость искателей",
		["hs.settings.seekerGraceSeconds.info"] = "Неуязвимость искателей после начала поиска (защищает от мгновенных ловушек, когда прячущиеся могут убивать).",
		["hs.settings.tagRangeMeters.label"] = "Дистанция метки",
		["hs.settings.tagRangeMeters.info"] = "Максимальная дистанция для метки искателем.",
		["hs.settings.taggingEnabled.label"] = "Метка",
		["hs.settings.taggingEnabled.info"] = "Если выключено, искатели должны устранять прячущихся уроном (без метки на E).",
		["hs.settings.tagOnlyMode.label"] = "Только метка",
		["hs.settings.tagOnlyMode.info"] = "Отключает урон между искателями/прячущимися. Поймать можно только меткой.",
		["hs.settings.allowHidersKillSeekers.label"] = "Прячущиеся могут убивать искателей",
		["hs.settings.allowHidersKillSeekers.info"] = "Если включено, прячущиеся могут устранять искателей уроном. Если выключено, урон от прячущихся игнорируется (искатели всё ещё могут погибнуть от окружения/самоподрыва).",
		["hs.settings.hiderAbilitiesEnabled.label"] = "Способности прячущихся",
		["hs.settings.hiderAbilitiesEnabled.info"] = "Включить способности прячущихся (рывок/суперпрыжок/маскировка).",
		["hs.settings.healthRegenEnabled.label"] = "Регенерация здоровья",
		["hs.settings.healthRegenEnabled.info"] = "Включить регенерацию здоровья для активных игроков.",
		["hs.settings.mapDisabled.label"] = "Отключить карту",
		["hs.settings.mapDisabled.info"] = "Отключить игровую карту для всех игроков.",
		["hs.settings.autoTauntSeconds.label"] = "Авто-свист",
		["hs.settings.autoTauntSeconds.info"] = "Периодический свист живых прячущихся во время поиска (Выкл = только вручную на T).",
		["hs.settings.seekerSuperstrength.label"] = "Суперсила искателей",
		["hs.settings.seekerSuperstrength.info"] = "Искатели могут поднимать (ПКМ) и бросать (ЛКМ) тяжёлые объекты и машины.",

		["hs.ui.blind.title"] = "Искатели: ЖДИТЕ",
		["hs.ui.blind.subtitle"] = "Прячущиеся прячутся. Осталось: {time}",

		["hs.ui.spectating.title"] = "Наблюдение",
		["hs.ui.spectating.subtitle"] = "Ждите следующего раунда.",
		["hs.ui.spectating.following"] = "Наблюдение: {name}",
		["hs.ui.spectating.noTeammate"] = "Нет активного напарника для наблюдения.",
		["hs.ui.spectating.cycleHint"] = "Колесо мыши: сменить напарника",

		["hs.banner.victory"] = "{winner} победили!",
		["hs.ui.victory.seekers"] = "Искатели победили!",
		["hs.ui.victory.hiders"] = "Прячущиеся победили!",

		["hs.ui.label.round"] = "Раунд",
		["hs.ui.label.phase"] = "Фаза",
		["hs.ui.label.team"] = "Команда",
		["hs.ui.label.seekers"] = "Искатели",
		["hs.ui.label.hiders"] = "Прячущиеся",
		["hs.ui.label.status"] = "Статус",

		["hs.ui.top.winsPrefix"] = "Победы: ",
		["hs.ui.top.rounds"] = "Раунды",
	},
}

--- @return string The resolved language code
local function detectLanguage()
	if I.language and I.language ~= "" then
		return I.language
	end
	if type(I.detect) == "function" then
		local v = I.detect()
		if type(v) == "string" and v ~= "" then
			return v
		end
	end
	return I.defaultLanguage
end

--- @param s string The template string with {key} placeholders
--- @param params table|nil Key-value pairs to substitute into the template
--- @return string The formatted string with placeholders replaced
local function formatParams(s, params)
	if type(s) ~= "string" then
		return tostring(s)
	end
	if type(params) ~= "table" then
		return s
	end
	return (string.gsub(s, "{(.-)}", function(key)
		local v = params[key]
		if v == nil then return "{" .. key .. "}" end
		return tostring(v)
	end))
end

--- @summary Translate a key into the current language, with optional parameter substitution.
--- @param key string The i18n string key
--- @param params table|nil Optional parameters for placeholder substitution
--- @return string The translated and formatted string
function I.t(key, params)
	local lang = detectLanguage()
	local dict = I.strings[lang] or I.strings[I.defaultLanguage] or {}
	local base = dict[key] or (I.strings[I.defaultLanguage] and I.strings[I.defaultLanguage][key]) or key
	return formatParams(base, params)
end

HS.t = HS.t or function(key, params)
	return I.t(key, params)
end
