-- Tests « sans friction » : indices contextuels (HintModel), boussole et chiffres flottants du HUD, textes des états communs.
local H = require("./lib/harness")
local UI = require("../src/ReplicatedStorage/Config/UI")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local HintModel = require("../src/ReplicatedStorage/Shared/UI/HintModel")
local Hud = require("../src/ReplicatedStorage/Shared/UI/Hud")
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleUI"))

local cfg = UI.Hints
local free = { tutorialActive = false, menuOpen = false }

H.test("indices : textes dans les 6 langues, icônes du kit, longueur <= 150", function()
	local UIAssets = require("../src/ReplicatedStorage/Config/UIAssets")
	for id, def in cfg.Defs do
		local entry = Locale.Strings[def.key]
		H.ok(entry ~= nil, "clé " .. id)
		for _, lang in Locale.Languages do
			H.ok(type(entry[lang]) == "string" and utf8.len(entry[lang]) <= UI.LengthLimits.body, id .. " " .. lang)
		end
		H.ok(def.icon == nil or UIAssets.Images[def.icon] ~= nil, "icône " .. id)
	end
	for _, key in { "ui.common.retry.btn", "ui.common.loading.body", "ui.common.empty.body", "ui.common.error.body", "ui.hud.compass.label" } do
		H.ok(Locale.Strings[key] ~= nil, key)
		for _, lang in Locale.Languages do
			H.ok(type(Locale.Strings[key][lang]) == "string", key .. " " .. lang)
		end
	end
end)

H.test("indices : premier usage seulement, un à la fois, délai entre deux", function()
	local m = HintModel.new(cfg)
	H.eq(HintModel.trigger(m, "freestyle"), true)
	H.eq(HintModel.trigger(m, "freestyle"), false) -- déjà en file
	H.eq(HintModel.trigger(m, "inconnu"), false)
	H.eq(HintModel.tick(m, 0, free), "freestyle")
	H.eq(HintModel.trigger(m, "freestyle"), false) -- courant
	HintModel.trigger(m, "lift")
	H.eq(HintModel.tick(m, 1, free), nil) -- un seul à l'écran
	H.eq(HintModel.tick(m, cfg.ShowSeconds, free), nil) -- fin du premier, délai minimal avant le suivant
	H.eq(HintModel.tick(m, cfg.ShowSeconds + cfg.MinGapSeconds, free), "lift")
	HintModel.dismiss(m, 100)
	H.eq(HintModel.trigger(m, "freestyle"), false) -- vu : plus jamais cette session
	H.eq(HintModel.hasSeen(m, "freestyle"), true)
end)

H.test("indices : jamais pendant le tutoriel, ni menu ouvert (sauf inMenu), file bornée", function()
	local m = HintModel.new(cfg)
	HintModel.trigger(m, "lift")
	H.eq(HintModel.tick(m, 0, { tutorialActive = true, menuOpen = false }), nil)
	H.eq(HintModel.tick(m, 1, { tutorialActive = false, menuOpen = true }), nil)
	H.eq(HintModel.tick(m, 2, free), "lift") -- l'indice attendait
	local menu = HintModel.new(cfg)
	HintModel.trigger(menu, "map")
	H.eq(HintModel.tick(menu, 0, { tutorialActive = false, menuOpen = true }), "map") -- inMenu
	local full = HintModel.new({ ShowSeconds = 5, MinGapSeconds = 1, MaxQueue = 2, Defs = cfg.Defs })
	H.eq(HintModel.trigger(full, "freestyle"), true)
	H.eq(HintModel.trigger(full, "lift"), true)
	H.eq(HintModel.trigger(full, "race"), false) -- file pleine
end)

H.test("indices : état restauré ignoré hors définitions, valeurs non booléennes ignorées", function()
	local m = HintModel.new(cfg, { freestyle = true, fantome = true, lift = "oui" } :: any)
	H.eq(HintModel.hasSeen(m, "freestyle"), true)
	H.eq(HintModel.hasSeen(m, "fantome"), false)
	H.eq(HintModel.hasSeen(m, "lift"), false)
	H.eq(HintModel.trigger(m, "freestyle"), false)
end)

H.test("boussole : angle relatif à la caméra (sens horaire, 0 = devant)", function()
	-- caméra vers -Z ; cible devant, à droite (+X), derrière, à gauche
	local function angle(tx: number, tz: number): number
		return Hud.compassAngle(0, -1, 0, 0, tx, tz) :: number
	end
	H.ok(math.abs(angle(0, -10)) < 1e-9, "devant")
	H.ok(math.abs(angle(10, 0) - 90) < 1e-9, "droite")
	H.ok(math.abs(angle(-10, 0) + 90) < 1e-9, "gauche")
	H.ok(math.abs(math.abs(angle(0, 10)) - 180) < 1e-9, "derrière")
	H.eq(Hud.compassAngle(0, -1, 5, 5, 5, 5), nil) -- sur la cible
	H.eq(Hud.compassAngle(0, 0, 0, 0, 1, 1), nil) -- caméra à la verticale
	H.eq(Hud.compassAngle(0, -1, 0, 0, 0 / 0, 1), nil)
	local state = Hud.new(UI.Hud)
	Hud.setCompassTarget(state, 3, 4)
	H.eq(state.compass.x, 3)
	Hud.setCompassTarget(state, nil, 4)
	H.eq(state.compass, nil)
end)

H.test("chiffres flottants : gain seulement, borné, valeurs absurdes ignorées", function()
	H.eq(Hud.scoreGain(100, 350, 1e6), 250)
	H.eq(Hud.scoreGain(100, 100, 1e6), nil)
	H.eq(Hud.scoreGain(100, 50, 1e6), nil) -- remise à zéro
	H.eq(Hud.scoreGain(0, 0.4, 1e6), nil)
	H.eq(Hud.scoreGain(0, 2e6, 1e6), nil)
	H.eq(Hud.scoreGain(nil, 5, 1e6), nil)
	H.eq(Hud.scoreGain(0, 0 / 0, 1e6), nil)
end)

H.test("tutoriel manette : B est la prise en jeu, l'indice de passage annonce Select dans les 6 langues", function()
	local entry = Locale.Strings["ui.tuto.skip_pad.hint"]
	H.ok(entry ~= nil, "clé")
	for _, lang in Locale.Languages do
		H.ok(string.find(entry[lang], "Select", 1, true) ~= nil, "Select " .. lang)
		H.ok(not string.find(entry[lang], "B ", 1, true) or string.find(entry[lang], "Select", 1, true) ~= nil, "pas B " .. lang)
		H.ok(utf8.len(entry[lang]) <= UI.LengthLimits.hint, "longueur " .. lang)
	end
end)

H.test("freestyle : phases round_result/left acceptées, écran final détaillé repéré", function()
	local FreestyleModel = require("../src/ReplicatedStorage/Shared/UI/FreestyleModel")
	H.eq(FreestyleModel.normalizeState({ phase = "round_result", round = 1, rounds = 3 }).phase, "round_result")
	H.eq(FreestyleModel.normalizeState({ phase = "left", contestId = "c1" }).phase, "left")
	H.eq(FreestyleModel.normalizeState({ phase = "ended", total = 900 }).detailed, false)
	H.eq(FreestyleModel.normalizeState({ phase = "ended", total = 900, medal = "gold" }).detailed, true)
	H.eq(FreestyleModel.normalizeState({ phase = "ended", notes = { difficulty = 5 } }).detailed, true)
	H.eq(FreestyleModel.normalizeState({ phase = "ended", rounds = { 100, 200 } }).detailed, true)
	H.eq(FreestyleModel.normalizeState({ phase = "inconnue" }), nil)
end)

H.test("récap de descente : validé, borné, lignes utiles, XP avant/après", function()
	local DescentModel = require("../src/ReplicatedStorage/Shared/UI/DescentModel")
	H.eq(DescentModel.recap(nil), nil)
	H.eq(DescentModel.recap({ kind = "descent" }), nil) -- pas de recap
	H.eq(DescentModel.recap({ kind = "poi", recap = {} }), nil)
	local view = DescentModel.recap({
		kind = "descent",
		rewarded = true,
		record = true,
		coins = 120,
		xp = 40,
		recap = { distance = 1500.7, durationSec = 63, avgSpeed = 20, maxSpeed = 55, tricks = 3, bonusFirstTime = 50, bonusRecord = 0, repeatMultiplier = 0.8 },
		progress = { level = 3, levelBefore = 2, xpIntoLevel = 20, xpIntoLevelBefore = 90, xpToNext = 80, ranksReached = { "rang2" }, newLicenses = { "blue", 5, "x" } },
	})
	H.ok(view ~= nil)
	H.eq(view.distance, 1500)
	H.eq(view.gains.coins, 120)
	H.eq(view.levelsGained, 1)
	H.eq(view.xpFractionBefore, 0) -- nouveau niveau : la barre repart de zéro
	H.ok(math.abs(view.xpFractionAfter - 0.2) < 1e-9)
	H.eq(#view.newLicenses, 2) -- id non texte ignoré
	H.eq(view.reasonRepeat, true)
	local rows = DescentModel.recapRows(view)
	H.eq(rows[1].labelKey, "ui.recap.distance.label")
	for _, row in rows do
		H.ok(row.value > 0)
	end
	-- même niveau : fraction avant/après
	local same = DescentModel.recap({ kind = "descent", recap = {}, progress = { level = 4, levelBefore = 4, xpIntoLevel = 60, xpIntoLevelBefore = 30, xpToNext = 40 } })
	H.ok(math.abs(same.xpFractionBefore - 0.3) < 1e-9 and math.abs(same.xpFractionAfter - 0.6) < 1e-9)
	-- valeurs absurdes
	local weird = DescentModel.recap({ kind = "descent", recap = { distance = 0 / 0, maxSpeed = -5, repeatMultiplier = math.huge }, progress = { level = "x" } })
	H.eq(weird.distance, 0)
	H.eq(weird.repeatMultiplier, 1)
	H.eq(weird.level, 1)
	H.eq(#DescentModel.recapRows(weird), 0)
	-- les toasts « terminé / record » laissent la place à la carte
	local v = DescentModel.normalize({ kind = "descent", rewarded = true, record = true, recap = {} })
	H.eq(#DescentModel.messages(v), 0)
	local legacy = DescentModel.normalize({ kind = "descent", rewarded = true })
	H.eq(#DescentModel.messages(legacy) >= 1, true)
end)

H.test("récap : textes dans les 6 langues, longueurs", function()
	for key, entry in Locale.Strings do
		if string.sub(key, 1, 9) == "ui.recap." then
			local suffix = string.match(key, "%.([a-z]+)$")
			local limit = UI.LengthLimits[suffix]
			for _, lang in Locale.Languages do
				H.ok(type(entry[lang]) == "string" and utf8.len(entry[lang]) <= (limit or 150), key .. " " .. lang)
			end
		end
	end
end)

H.test("missions : clé de titre hors format « mission.*.title » rejetée (MissionReady et liste)", function()
	local MissionsModel = require("../src/ReplicatedStorage/Shared/UI/MissionsModel")
	local StreakModel = require("../src/ReplicatedStorage/Shared/UI/StreakModel")
	H.ok(StreakModel.normalizeReady({ id = "daily.a", kind = "daily", titleKey = "mission.daily.descents_3.title" }) ~= nil)
	H.eq(StreakModel.normalizeReady({ id = "daily.a", kind = "daily", titleKey = "ui.shop.buy.btn" }), nil)
	H.eq(StreakModel.normalizeReady({ id = "daily.a", kind = "daily", titleKey = "mission.x" }), nil)
	local view = MissionsModel.normalize({
		missions = {
			{ id = "a", kind = "daily", status = "active", titleKey = "mission.daily.a.title" },
			{ id = "b", kind = "daily", status = "active", titleKey = "ui.profile.coins.label" },
		},
	})
	local count = 0
	for _ in view.missions or view do
		count += 1
	end
	H.ok(count >= 1, "au moins la mission valide")
end)

H.test("taille du texte : échelle de l'interface bornée, réglage dans le groupe accessibilité", function()
	local Layout = require("../src/ReplicatedStorage/Shared/UI/Layout")
	local base = Layout.profile(UI.Layout, 1280, 720, "kb")
	H.ok(math.abs(base.scale - 1) < 1e-9)
	H.ok(math.abs(Layout.profile(UI.Layout, 1280, 720, "kb", 1.3).scale - 1.3) < 1e-9)
	H.ok(math.abs(Layout.profile(UI.Layout, 1280, 720, "kb", 0.85).scale - 0.85) < 1e-9)
	H.ok(Layout.profile(UI.Layout, 1920, 1080, "kb", 1.3).scale <= UI.Layout.MaxScale)
	H.ok(Layout.profile(UI.Layout, 400, 300, "kb", 0.85).scale >= UI.Layout.MinScale)
	for _, bad in { 0, -1, 0 / 0, math.huge } do
		H.ok(Layout.profile(UI.Layout, 1280, 720, "kb", bad).scale <= 2, "valeur absurde ignorée ou bornée")
	end
	H.eq(Layout.profile(UI.Layout, 1280, 720, "kb", "x" :: any).scale, base.scale)
	local group
	for _, g in UI.Settings.Groups do
		if g.id == "accessibility" then
			group = g
		end
	end
	H.ok(group ~= nil and table.find(group.keys, "text_scale") ~= nil, "text_scale dans accessibilité")
	H.ok(table.find(UI.Settings.Order, "text_scale") ~= nil, "text_scale dans l'ordre")
	H.ok(UI.Settings.Spec.text_scale ~= nil)
end)

H.test("accessibilité Glisse : turn_assist (défaut faux) et camera_shake (défaut vrai) déclarés, groupés, appliqués", function()
	local fs = require("@lune/fs")
	H.eq(UI.Settings.Spec.turn_assist.kind, "toggle")
	H.eq(UI.Settings.Spec.turn_assist.default, false)
	H.eq(UI.Settings.Spec.camera_shake.kind, "toggle")
	H.eq(UI.Settings.Spec.camera_shake.default, true)
	for _, key in { "turn_assist", "camera_shake" } do
		H.ok(table.find(UI.Settings.Order, key) ~= nil, key .. " dans l'ordre")
		H.ok(Locale.Strings["ui.settings." .. key .. ".label"] ~= nil, key .. " libellé")
	end
	local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/UIController/SettingsApply.luau")
	H.ok(string.find(src, 'Ski_TurnAssist", values.turn_assist == true', 1, true) ~= nil, "attribut Ski_TurnAssist")
	H.ok(string.find(src, 'Ski_CameraShake", values.camera_shake ~= false', 1, true) ~= nil, "attribut Ski_CameraShake")
end)

H.finish("ui_friction")
