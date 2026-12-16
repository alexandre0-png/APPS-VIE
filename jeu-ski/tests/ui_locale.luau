-- Tests localisation de l'interface : toutes les clés présentes dans les 6 langues, aucune chaîne en dur dans le code UI,
-- aucune clé utilisée mais absente, aucun dépassement de longueur, marqueurs {nom} identiques dans toutes les langues.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleUI = require("../src/ReplicatedStorage/Config/LocaleUI")
local UI = require("../src/ReplicatedStorage/Config/UI")
local PisteTest = require("../src/ReplicatedStorage/Config/Tracks/PisteTest")
local Tracks = { List = { PisteTest } }
local MapLayout = require("../src/ReplicatedStorage/Config/MapLayout")
local Missions = require("../src/ReplicatedStorage/Config/Missions")
local Progression = require("../src/ReplicatedStorage/Config/Progression")
local Items = require("../src/ReplicatedStorage/Config/Items")
local EventsConfig = require("../src/ReplicatedStorage/Config/Events")
local Text = require("../src/ReplicatedStorage/Shared/UI/Text")

Locale.merge(LocaleUI)
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleWorld")) -- noms du monde (Montagne) : tracés, remontées, lieux de la carte
local text = Text.new(Locale)

local function len(s: string): number
	return utf8.len(s) or #s
end

local function entryOf(key)
	local e = Locale.Strings[key]
	H.ok(e ~= nil, "clé absente : " .. key)
	return e
end

H.test("chaque clé UI a les 6 langues, non vide, sans espace parasite, différente de la clé", function()
	local n = 0
	for key, entry in LocaleUI do
		n += 1
		for _, lang in Locale.Languages do
			local s = entry[lang]
			H.ok(type(s) == "string" and #s > 0, key .. " " .. lang .. " manquant")
			H.ok(s == string.match(s, "^%s*(.-)%s*$"), key .. " " .. lang .. " espaces en bord")
			H.ok(s ~= key, key .. " " .. lang .. " = la clé")
		end
		for lang in entry do
			local known = false
			for _, l in Locale.Languages do
				known = known or l == lang
			end
			H.ok(known, key .. " langue inconnue " .. lang)
		end
	end
	H.ok(n > 100, "trop peu de clés : " .. n)
end)

H.test("dépassement de longueur par catégorie (suffixe de clé)", function()
	for key, entry in LocaleUI do
		if string.sub(key, 1, 3) == "ui." then
			local cat = Text.category(key)
			local limit = cat and UI.LengthLimits[cat]
			H.ok(limit ~= nil, "suffixe de longueur inconnu : " .. key)
			for _, lang in Locale.Languages do
				local l = len(entry[lang])
				H.ok(l <= limit, string.format("%s %s : %d > %d (%s)", key, lang, l, limit, entry[lang]))
			end
		end
	end
end)

H.test("marqueurs {nom} identiques dans les 6 langues", function()
	for key, entry in LocaleUI do
		local ref = table.concat(Text.placeholders(entry.fr), ",")
		for _, lang in Locale.Languages do
			H.eq(table.concat(Text.placeholders(entry[lang]), ","), ref, key .. " " .. lang)
		end
	end
end)

H.test("clés requises par la config UI présentes (menu, tutoriel, paramètres, carte, HUD)", function()
	for _, s in UI.Menu.Screens do
		entryOf("ui.nav." .. s.id .. ".btn")
	end
	for _, step in UI.Tutorial.Steps do
		entryOf("ui.tuto." .. step.id .. ".title")
		entryOf("ui.tuto." .. step.id .. ".body")
	end
	H.eq(#UI.Tutorial.Steps, 12, "12 étapes du cahier des charges")
	for key, spec in UI.Settings.Spec do
		entryOf("ui.settings." .. key .. ".label")
		if key == "assist" then
			for _, o in spec.options do
				entryOf("ui.settings.assist_" .. o .. ".btn")
			end
		end
	end
	for _, name in UI.Settings.QualityNames do
		entryOf("ui.settings.quality_" .. name .. ".btn")
	end
	for _, g in UI.Settings.Groups do
		entryOf("ui.settings.group_" .. g.id .. ".title")
	end
	entryOf("ui.settings.group_language.title")
	for d in UI.Difficulty do
		entryOf("ui.diff." .. d .. ".label")
	end
	for _, t in UI.LiftTypes do
		entryOf("ui.lift." .. t .. ".label")
	end
	for _, t in UI.PoiTypes do
		entryOf("ui.poi." .. t .. ".label")
	end
	for _, d in { "ski", "snowboard" } do
		entryOf("ui.hud.discipline_" .. d .. ".label")
		entryOf("ui.discipline." .. d .. ".btn")
	end
	for _, t in Tracks.List do
		entryOf(t.nameKey)
	end
	for _, l in MapLayout.Lifts do
		entryOf(l.nameKey)
	end
	for _, p in MapLayout.Pois do
		entryOf(p.nameKey)
	end
	for _, z in MapLayout.Zones do
		entryOf(z.nameKey)
	end
	for _, c in UI.Controls do
		for _, v in c do
			if string.sub(v, 1, 1) == "@" then
				entryOf(string.sub(v, 2))
			end
		end
	end
	for lang in UI.LanguageNames do
		H.ok(table.find(Locale.Languages, lang) ~= nil, "langue native sans entrée Locale : " .. lang)
	end
	H.eq(#Locale.Languages, 6)
end)

-- Fichiers du code d'interface à contrôler.
local function uiSources()
	local files = {}
	local function walk(dir)
		for _, name in fs.readDir(dir) do
			local path = dir .. "/" .. name
			if fs.isDir(path) then
				walk(path)
			elseif string.match(name, "%.luau$") then
				table.insert(files, { path = path, source = fs.readFile(path) })
			end
		end
	end
	for _, dir in { "src/ReplicatedStorage/Shared/UI", "src/StarterPlayer/StarterPlayerScripts/UIController" } do
		if fs.isDir(dir) then
			walk(dir)
		end
	end
	return files
end

H.test("toute clé « ui.* » écrite en littéral dans le code existe dans Locale", function()
	local files = uiSources()
	H.ok(#files >= 8, "sources UI introuvables : " .. #files)
	local missing = {}
	for _, f in files do
		local code = string.gsub(f.source, "%-%-[^\n]*", "")
		for key in string.gmatch(code, '"(ui%.[%w_%.]+)"') do
			if string.sub(key, -1) ~= "." and string.sub(key, -1) ~= "_" and not Locale.Strings[key] then
				table.insert(missing, f.path .. " : " .. key)
			end
		end
	end
	H.ok(#missing == 0, table.concat(missing, "\n"))
end)

H.test("aucun texte visible en dur dans le code UI (Text = « lettres »)", function()
	local offenders = {}
	for _, f in uiSources() do
		local code = string.gsub(f.source, "%-%-[^\n]*", "")
		for line in string.gmatch(code, "[^\n]+") do
			local lit = string.match(line, 'Text%s*=%s*"([^"]*)"') or string.match(line, "Text%s*=%s*'([^']*)'")
			if lit and string.find(lit, "%a") then
				table.insert(offenders, f.path .. " : " .. line)
			end
		end
	end
	H.ok(#offenders == 0, table.concat(offenders, "\n"))
end)

H.test("missions et rangs de l'économie : toutes les clés de titre traduites (6 langues)", function()
	local n = 0
	for _, list in { Missions.Daily, Missions.Weekly, Missions.Career } do
		for _, m in list do
			entryOf(m.titleKey)
			n += 1
		end
	end
	for _, m in Missions.Sponsor do
		entryOf(m.titleKey)
		n += 1
	end
	for _, sponsor in Missions.Sponsors do
		entryOf(sponsor.nameKey)
	end
	for _, r in Progression.Ranks do
		entryOf(r.nameKey)
	end
	H.ok(n >= 20, "missions lues : " .. n)
	for _, kind in { "daily", "weekly", "career", "sponsor" } do
		entryOf("ui.missions." .. kind .. ".title")
	end
end)

H.test("boutique, équipement, saison : clés de texte du catalogue présentes (6 langues)", function()
	for _, slot in Items.SlotOrder do
		entryOf("slot." .. slot)
	end
	for _, r in Items.Rarities do
		entryOf("rarity." .. r)
	end
	for _, item in Items.List do
		if item.nameKey then
			entryOf(item.nameKey)
		end
	end
	for _, key in { "shop.bought", "season.claimed", "season.s1.name", "shop.err.insufficient_funds", "shop.err.already_owned", "season.err.locked" } do
		entryOf(key)
	end
end)

H.test("erreurs de Compétitions : chaque code d'erreur des contrôleurs a sa clé race.error.* / battle.error.* (6 langues)", function()
	local function codes(path)
		local source = fs.readFile(path)
		local block = string.match(source, "Controller%.Errors = (%b{})")
		H.ok(block ~= nil, "bloc Errors introuvable : " .. path)
		local out = {}
		for code in string.gmatch(block, '"([a-z_]+)"') do
			table.insert(out, code)
		end
		return out
	end
	local racePath = if fs.isDir("src") then "src/ServerScriptService/Competitions/RaceController.luau" else "jeu-ski/src/ServerScriptService/Competitions/RaceController.luau"
	local battlePath = if fs.isDir("src") then "src/ServerScriptService/SnowBattle/BattleController.luau" else "jeu-ski/src/ServerScriptService/SnowBattle/BattleController.luau"
	local freestylePath = if fs.isDir("src") then "src/ServerScriptService/Competitions/FreestyleController.luau" else "jeu-ski/src/ServerScriptService/Competitions/FreestyleController.luau"
	for _, code in codes(freestylePath) do
		entryOf("freestyle.error." .. code)
	end
	local nRace, nBattle = 0, 0
	for _, code in codes(racePath) do
		entryOf("race.error." .. code)
		nRace += 1
	end
	for _, code in codes(battlePath) do
		entryOf("battle.error." .. code)
		nBattle += 1
	end
	H.ok(nRace >= 8 and nBattle >= 5, "codes lus : " .. nRace .. "/" .. nBattle)
	for _, code in { "progression_unavailable", "progression_error" } do
		entryOf("race.error." .. code)
	end
	entryOf("battle.error.progression_unavailable")
	for _, mode in { "time_trial", "classic", "slalom" } do
		entryOf("ui.race.mode_" .. mode .. ".btn")
	end
	entryOf("race.error.track_locked")
	for _, key in { "done", "record", "reputation", "cooldown", "too_short", "daily_cap", "error", "poi", "poi_generic" } do
		entryOf("descent.result." .. key)
	end
	entryOf("ui.race.false_start.label")
	for _, mode in { "ffa", "teams", "fort_capture", "koth" } do
		entryOf("ui.battle.mode_" .. mode .. ".btn")
	end
	for _, k in { "win", "lose", "draw", "aborted" } do
		entryOf("ui.battle." .. k .. ".label")
	end
	for _, p in { "day", "week", "all" } do
		entryOf("ui.boards." .. p .. ".btn")
	end
end)

H.test("événements : chaque événement du calendrier a son nom traduit (6 langues)", function()
	local n = 0
	for _, e in EventsConfig.Schedule or EventsConfig.Rotation or {} do
		entryOf("event." .. e.id .. ".name")
		n += 1
	end
	H.ok(n >= 1, "événements lus : " .. n)
end)

H.test("titres de missions : <= LengthLimits.title dans les 6 langues (aucun rognage)", function()
	local checked = 0
	for key, entry in LocaleUI do
		if string.find(key, "^mission%.") and string.find(key, "%.title$") then
			for _, lang in Locale.Languages do
				local l = len(entry[lang])
				H.ok(l <= UI.LengthLimits.title, string.format("%s %s : %d > %d (%s)", key, lang, l, UI.LengthLimits.title, entry[lang]))
			end
			checked += 1
		end
	end
	H.ok(checked >= 25, "titres de missions contrôlés : " .. checked)
end)

H.test("Glisse : clés glisse.* complètes (6 langues, marqueurs identiques) pour le HUD et les aides clavier/manette/tactile", function()
	local keys = {
		"best",
		"assist_on",
		"assist_off",
		"comfort_on",
		"comfort_off",
		"restart",
		"jump",
		"crash",
		"finish",
		"new_best",
		"start",
		"switch",
		"walk",
		"trick",
		"grab",
		"freestyle",
		"rewarded",
		"mode_crash",
		"mode_air",
		"mode_skid",
		"mode_carve",
		"mode_plow",
		"help_kb",
		"help_pad",
		"help_touch",
	}
	for _, key in keys do
		entryOf("glisse." .. key)
	end
	H.eq(text:t("glisse.freestyle", "en", { score = 3500, tricks = 7, reward = "" }), "Freestyle session: 3500 pts (7 tricks)")
	H.eq(text:t("glisse.finish", "de", { time = "0:42.10" }), "Ziel: 0:42.10")
end)

H.test("Text : interpolation, repli de langue, choix de langue", function()
	H.eq(text:t("ui.tuto.progress.label", "en", { n = 3, total = 12 }), "Step 3/12")
	H.eq(text:t("ui.tuto.progress.label", "de", { n = 1, total = 12 }), "Schritt 1/12")
	H.eq(text:t("cle.inconnue", "fr"), "cle.inconnue")
	H.eq(text:resolve("W / ↑", "fr"), "W / ↑")
	H.eq(text:resolve("@ui.input.touch_brake.label", "en"), "Brake button")
	H.eq(text:pickLanguage("de", "fr-fr"), "de")
	H.eq(text:pickLanguage("", "pt-br"), "pt")
	H.eq(text:pickLanguage(nil, "ja-jp"), "fr")
	H.eq(text:pickLanguage("xx", nil), "fr")
	-- repli : langue sans traduction -> langue par défaut
	H.eq(Locale.get("ui.nav.play.btn", "zz"), "Jouer")
end)

H.finish("ui_locale")
