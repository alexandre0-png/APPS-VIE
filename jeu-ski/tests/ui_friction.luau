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

H.finish("ui_friction")
