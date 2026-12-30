-- Tests des modèles d'interface (état des menus, HUD, tutoriel, paramètres, carte, mise en page).
local fs = require("@lune/fs")
local H = require("./lib/harness")
local UI = require("../src/ReplicatedStorage/Config/UI")
local Tracks = { List = require("../tools/lib/track_registry").all() } -- pistes réelles (registre Lune de Montagne)
local MapLayout = require("../src/ReplicatedStorage/Config/MapLayout")
local Menu = require("../src/ReplicatedStorage/Shared/UI/Menu")
local Hud = require("../src/ReplicatedStorage/Shared/UI/Hud")
local Tutorial = require("../src/ReplicatedStorage/Shared/UI/Tutorial")
local Settings = require("../src/ReplicatedStorage/Shared/UI/Settings")
local MapModel = require("../src/ReplicatedStorage/Shared/UI/MapModel")
local Layout = require("../src/ReplicatedStorage/Shared/UI/Layout")
local MissionsModel = require("../src/ReplicatedStorage/Shared/UI/MissionsModel")
local ShopModel = require("../src/ReplicatedStorage/Shared/UI/ShopModel")
local SeasonModel = require("../src/ReplicatedStorage/Shared/UI/SeasonModel")
local ItemPricing = require("../src/ReplicatedStorage/Shared/ItemPricing")
local Prices = require("../src/ReplicatedStorage/Config/Prices")
local Items = require("../src/ReplicatedStorage/Config/Items")
local LocaleUI = require("../src/ReplicatedStorage/Config/LocaleUI")
local RaceModel = require("../src/ReplicatedStorage/Shared/UI/RaceModel")
local BoardModel = require("../src/ReplicatedStorage/Shared/UI/BoardModel")
local BattleModel = require("../src/ReplicatedStorage/Shared/UI/BattleModel")
local EventsModel = require("../src/ReplicatedStorage/Shared/UI/EventsModel")
local FreestyleModel = require("../src/ReplicatedStorage/Shared/UI/FreestyleModel")
local RewardModel = require("../src/ReplicatedStorage/Shared/UI/RewardModel")
local SoundModel = require("../src/ReplicatedStorage/Shared/UI/SoundModel")
local SoundsConfig = require("../src/ReplicatedStorage/Config/Sounds")
local DescentModel = require("../src/ReplicatedStorage/Shared/UI/DescentModel")
local Platform = require("../src/ReplicatedStorage/Shared/UI/Platform")

----------------------------------------------------------------------------------------------------
-- Menu
H.test("menu : 10 écrans du cahier des charges, ids uniques", function()
	local want = { "play", "map", "equipment", "shop", "missions", "events", "season", "leaderboards", "profile", "settings" }
	H.eq(#UI.Menu.Screens, #want)
	for i, id in want do
		H.eq(UI.Menu.Screens[i].id, id)
	end
end)

H.test("menu : écrans sans service = « soon », jamais d'action ; intégrés = available", function()
	local m = Menu.new(UI.Menu.Screens, {})
	for _, id in { "play", "equipment", "shop", "missions", "events", "season", "leaderboards" } do
		H.eq(m:status(id), "soon", id)
		H.ok(not m:canAct(id), id .. " ne doit pas être actionnable")
	end
	for _, id in { "map", "profile", "settings" } do
		H.eq(m:status(id), "available", id)
		H.ok(m:canAct(id))
	end
	m:registerService("shop")
	H.eq(m:status("shop"), "available")
	m:unregisterService("shop")
	H.eq(m:status("shop"), "soon")
	H.eq(m:status("inconnu"), nil)
end)

H.test("menu : ouverture, sélection d'un écran « bientôt », retour, fermeture", function()
	local changes = 0
	local m = Menu.new(UI.Menu.Screens, {})
	m.onChange = function()
		changes += 1
	end
	H.ok(not m:select("map"), "select refusé menu fermé")
	m:open()
	H.ok(m.isOpen)
	H.eq(m.current, "play")
	H.ok(m:select("shop"))
	H.eq(m.current, "shop")
	H.ok(not m:select("nimporte"), "id inconnu refusé")
	H.eq(m.current, "shop")
	H.ok(m:select("settings"))
	H.ok(m:back(), "retour vers l'écran précédent, menu ouvert")
	H.eq(m.current, "shop")
	H.ok(m:back())
	H.eq(m.current, "play")
	H.ok(not m:back(), "dernier retour ferme le menu")
	H.ok(not m.isOpen)
	H.ok(changes >= 5)
	-- rouvre sur un écran précis (ex. carte depuis le tutoriel)
	m:open("map")
	H.eq(m.current, "map")
	H.eq(m.focusIndex, 2)
	m:close()
	m:close() -- idempotent
end)

H.test("menu : focus manette cyclique et navigation L1/R1", function()
	local m = Menu.new(UI.Menu.Screens, {})
	m:open()
	H.eq(m:moveFocus(-1), "settings", "retour au dernier")
	H.eq(m:moveFocus(1), "play", "retour au premier")
	H.eq(m:moveFocus(1), "map")
	H.eq(m:step(1), "map")
	H.eq(m.current, "map")
	H.eq(m:step(-1), "play")
	H.eq(m:step(-1), "settings")
	m:close()
	H.eq(m:step(1), nil, "inactif menu fermé")
end)

----------------------------------------------------------------------------------------------------
-- HUD
H.test("hud : modes et widgets visibles (épuré)", function()
	local s = Hud.new(UI.Hud)
	local v = Hud.visible(s)
	H.ok(v.speed and v.timer and v.discipline)
	H.ok(not v.rank and not v.score and not v.combo and not v.checkpoint)
	H.ok(Hud.setMode(s, "race"))
	v = Hud.visible(s)
	H.ok(v.rank and v.checkpoint and not v.score)
	H.ok(Hud.setMode(s, "freestyle"))
	v = Hud.visible(s)
	H.ok(v.score and v.combo and not v.rank)
	H.ok(not Hud.setMode(s, "inconnu"))
	H.eq(s.mode, "freestyle")
end)

H.test("hud : vitesse convertie (studs/s -> km/h), bornée, NaN neutralisé", function()
	local s = Hud.new(UI.Hud)
	Hud.setSpeed(s, 50) -- 50 * 0.28 * 3.6 = 50.4
	H.eq(Hud.speedValue(s), 50)
	Hud.setSpeed(s, 0 / 0)
	H.eq(Hud.speedValue(s), 0)
	Hud.setSpeed(s, math.huge)
	H.eq(Hud.speedValue(s), 0)
	Hud.setSpeed(s, -10)
	H.eq(Hud.speedValue(s), 0)
	Hud.setSpeed(s, 1e9)
	H.eq(Hud.speedValue(s), UI.Hud.MaxSpeedShown)
end)

H.test("hud : chrono m:ss.cc, démarrage/arrêt, plafond, valeurs invalides", function()
	H.eq(Hud.formatTime(UI.Hud, 0), "0:00.00")
	H.eq(Hud.formatTime(UI.Hud, 75.256), "1:15.26")
	H.eq(Hud.formatTime(UI.Hud, 59.999), "1:00.00")
	H.eq(Hud.formatTime(UI.Hud, -5), "0:00.00")
	H.eq(Hud.formatTime(UI.Hud, 0 / 0), "0:00.00")
	H.eq(Hud.formatTime(UI.Hud, 1e9), "99:59.99")
	local s = Hud.new(UI.Hud)
	Hud.startTimer(s, 100)
	H.eq(Hud.elapsed(s, 112.5), 12.5)
	Hud.stopTimer(s, 130)
	H.eq(Hud.elapsed(s, 999), 30, "figé à l'arrêt")
	Hud.resetTimer(s)
	H.eq(Hud.elapsed(s, 999), 0)
end)

H.test("hud : score, combo, rang, point de contrôle (validation)", function()
	local s = Hud.new(UI.Hud)
	Hud.setScore(s, 1234.9, 2.5)
	H.eq(s.score, 1234)
	H.eq(Hud.formatCombo(s.combo), "x2.5")
	H.eq(Hud.formatCombo(3), "x3")
	Hud.setScore(s, 0 / 0, -4)
	H.eq(s.score, 0)
	H.eq(s.combo, 0)
	Hud.setRank(s, 2, 8)
	H.eq(Hud.formatRank(s.rank), "2/8")
	Hud.setRank(s, 9, 8)
	H.eq(s.rank, nil, "position > total refusée")
	Hud.setRank(s, 0, 8)
	H.eq(s.rank, nil)
	Hud.setCheckpoint(s, 3, 10, 123)
	H.eq(Hud.formatCheckpoint(s.checkpoint), "3/10")
	H.eq(Hud.checkpointMeters(UI.Hud, s.checkpoint), 35) -- 123 * 0.28 = 34.4 -> 35
	Hud.setCheckpoint(s, 3, 10, nil)
	H.eq(Hud.checkpointMeters(UI.Hud, s.checkpoint), nil)
	Hud.setCheckpoint(s, 11, 10, 1)
	H.eq(s.checkpoint, nil)
	H.ok(Hud.setDiscipline(s, "snowboard"))
	H.ok(not Hud.setDiscipline(s, "luge"))
	H.eq(s.discipline, "snowboard")
end)

----------------------------------------------------------------------------------------------------
-- Tutoriel
H.test("tutoriel : 12 étapes, identifiants uniques, actions connues", function()
	local seen = {}
	for _, step in UI.Tutorial.Steps do
		H.ok(not seen[step.id], "doublon " .. step.id)
		seen[step.id] = true
		if step.action then
			H.ok((step.fallbackAfter or 0) > 0, step.id .. " sans délai de secours (joueur bloqué)")
		end
		if step.hint then
			H.ok(UI.Controls[step.hint] ~= nil, "commande inconnue " .. step.hint)
		end
	end
	H.eq(#UI.Tutorial.Steps, 12)
end)

H.test("tutoriel : proposition, démarrage, validation par action, fin", function()
	local services = { play = true, equipment = true, competitions = true, snowbattle = true, missions = true }
	local t = Tutorial.new(UI.Tutorial, services, nil)
	H.eq(t.status, "offer")
	H.ok(t:isVisible())
	t:start()
	H.eq(t.status, "active")
	H.eq(t.index, 1)
	H.ok(t:canContinue(), "étape sans action : Suivant disponible")
	H.ok(not t:notify("accelerate"), "mauvaise action ignorée")
	t:advance() -- discipline
	H.eq(t:step().id, "discipline")
	H.ok(not t:canContinue(), "étape à action : Suivant masqué au début")
	H.ok(t:notify("choose_discipline"))
	H.eq(t:step().id, "go_lift")
	H.ok(t:notify("near_lift"))
	H.eq(t:step().id, "ride_lift")
	H.ok(t:notify("board_lift"))
	H.eq(t:step().id, "accelerate")
	t:tick(5)
	H.ok(not t:canContinue())
	t:tick(15)
	H.ok(t:canContinue(), "secours après le délai : jamais bloqué")
	H.ok(t:notify("accelerate"))
	for _ = 1, 20 do
		t:advance()
	end
	H.eq(t.status, "done")
	H.ok(not t:isVisible())
	H.ok(not t:notify("jump"))
end)

H.test("tutoriel : étape dont le service manque = informative, action impossible, Suivant immédiat", function()
	local t = Tutorial.new(UI.Tutorial, {}, nil)
	t:start()
	for _ = 1, 9 do
		t:advance()
	end
	H.eq(t:step().id, "compete")
	local v = t:view()
	H.ok(v.info and v.canContinue and not v.waitingAction)
	-- règle générale : une étape à action dont le service manque ne se valide pas par l'action
	local cfg = { Steps = { { id = "a", action = "go", needs = "play", fallbackAfter = 15 }, { id = "b" } } }
	local t1 = Tutorial.new(cfg, {}, nil)
	t1:start()
	H.ok(t1:view().info and t1:view().canContinue)
	H.ok(not t1:notify("go"), "action impossible sans service")
	-- avec le service : étape normale
	local t2 = Tutorial.new(cfg, { play = true }, nil)
	t2:start()
	H.ok(not t2:view().info and t2:view().waitingAction)
	H.ok(t2:notify("go"))
end)

H.test("tutoriel : passer (skip) à tout moment, état sauvegardé et restauré", function()
	local t = Tutorial.new(UI.Tutorial, {}, nil)
	t:skip()
	H.eq(t.status, "skipped")
	H.ok(not t:isVisible())
	H.eq(t:serialize().status, "skipped")
	H.eq(Tutorial.new(UI.Tutorial, {}, t:serialize()).status, "idle", "ne se relance pas après skip")
	t:restart()
	H.eq(t.status, "active")
	H.eq(t.index, 1)
	t:advance()
	t:advance()
	local saved = t:serialize()
	H.eq(saved.status, "active")
	local t3 = Tutorial.new(UI.Tutorial, {}, saved)
	H.eq(t3.status, "active")
	H.eq(t3.index, 3, "reprise à l'étape sauvegardée")
	H.eq(Tutorial.new(UI.Tutorial, {}, { status = "active", index = 999 }).index, 12, "index borné")
	H.eq(Tutorial.new(UI.Tutorial, {}, { status = "done" }).status, "idle")
	H.eq(Tutorial.new(UI.Tutorial, {}, "corrompu").status, "offer")
	H.eq(Tutorial.new(UI.Tutorial, {}, nil):serialize().status, "new")
end)

----------------------------------------------------------------------------------------------------
-- Paramètres
H.test("paramètres : défauts conformes (volumes séparés, 4 niveaux de qualité, sensibilité, assistance, accessibilité)", function()
	local d = Settings.defaults(UI.Settings)
	for _, k in { "volume_music", "volume_sfx", "volume_ambience", "volume_voice", "volume_announcer" } do
		H.ok(d[k] >= 0 and d[k] <= 1, k)
	end
	H.eq(#UI.Settings.Spec.graphics_quality.options, 4)
	H.eq(#UI.Settings.QualityNames, 4)
	H.ok(d.camera_sensitivity >= 0.25 and d.camera_sensitivity <= 2)
	H.eq(d.reduce_effects, false)
	H.eq(d.reduce_camera_motion, false)
	H.eq(Settings.defaults(UI.Settings, "touch").graphics_quality, 2)
	for _, key in UI.Settings.Order do
		H.ok(UI.Settings.Spec[key] ~= nil, key)
	end
	local grouped = 0
	for _, g in UI.Settings.Groups do
		grouped += #g.keys
	end
	H.eq(grouped, #UI.Settings.Order, "chaque réglage est dans un groupe")
	for q = 1, 4 do
		H.ok(UI.Quality[q] ~= nil)
	end
end)

H.test("paramètres : validation (bornes, pas, types, NaN, valeurs hors liste)", function()
	local c = UI.Settings
	H.eq(Settings.sanitizeValue(c, "volume_music", 2), 1)
	H.eq(Settings.sanitizeValue(c, "volume_music", -1), 0)
	H.eq(Settings.sanitizeValue(c, "volume_music", 0 / 0), 0.6, "NaN -> défaut")
	H.eq(Settings.sanitizeValue(c, "volume_music", "fort"), 0.6)
	H.eq(Settings.sanitizeValue(c, "volume_music", 0.52), 0.5, "arrondi au pas")
	H.eq(Settings.sanitizeValue(c, "camera_sensitivity", 99), 2)
	H.eq(Settings.sanitizeValue(c, "assist", "strong"), "strong")
	H.eq(Settings.sanitizeValue(c, "assist", "triche"), "light")
	H.eq(Settings.sanitizeValue(c, "graphics_quality", 4), 4)
	H.eq(Settings.sanitizeValue(c, "graphics_quality", 5), 3)
	H.eq(Settings.sanitizeValue(c, "graphics_quality", "2"), 3)
	H.eq(Settings.sanitizeValue(c, "reduce_effects", "oui"), false)
	H.eq(Settings.sanitizeValue(c, "reduce_effects", true), true)
	H.eq(Settings.sanitizeValue(c, "inconnu", 1), nil)
	local clean = Settings.sanitize(c, { volume_sfx = 5, assist = {}, evil = 1, graphics_quality = 1 })
	H.eq(clean.volume_sfx, 1)
	H.eq(clean.assist, "light")
	H.eq(clean.evil, nil)
	H.eq(clean.graphics_quality, 1)
	H.eq(Settings.sanitize(c, "n'importe quoi").volume_music, 0.6)
end)

H.test("paramètres : set/nudge/cycle sans modifier l'original, encodage serveur aller-retour", function()
	local c = UI.Settings
	local cur = Settings.defaults(c)
	local nxt, accepted = Settings.set(c, cur, "volume_music", 0.9)
	H.eq(accepted, 0.9)
	H.eq(cur.volume_music, 0.6)
	H.eq(nxt.volume_music, 0.9)
	local n2 = Settings.nudge(c, nxt, "volume_music", 1)
	H.eq(n2.volume_music, 0.95)
	H.eq(Settings.nudge(c, { volume_music = 1 }, "volume_music", 1).volume_music, 1)
	local c1 = Settings.cycle(c, cur, "assist", 1)
	H.eq(c1.assist, "strong")
	H.eq(Settings.cycle(c, c1, "assist", 1).assist, "off")
	H.eq(Settings.cycle(c, cur, "assist", -2).assist, "strong")
	for _, key in UI.Settings.Order do
		local spec = c.Spec[key]
		local v = spec.default
		local enc = Settings.encode(c, key, v)
		H.ok(type(enc) == "number", key)
		local dec = Settings.decode(c, key, enc)
		H.eq(dec, v, key .. " aller-retour")
	end
	H.eq(Settings.decode(c, "reduce_effects", 7), nil)
	H.eq(Settings.decode(c, "assist", 9), nil)
	H.eq(Settings.decode(c, "assist", 1.5), nil)
	H.eq(Settings.decode(c, "volume_music", 0 / 0), nil)
	H.eq(Settings.decode(c, "volume_music", 3), 1)
end)

H.test("paramètres : « réduire les effets » et qualité pilotent particules et post-traitement", function()
	local base = Settings.defaults(UI.Settings)
	base.graphics_quality = 4
	H.eq(Settings.particleScale(UI, base), 1)
	H.ok(Settings.postEffectsEnabled(UI, base))
	base.reduce_effects = true
	H.ok(Settings.particleScale(UI, base) < 0.5)
	H.ok(not Settings.postEffectsEnabled(UI, base))
	base.graphics_quality = 1
	base.reduce_effects = false
	H.ok(not Settings.postEffectsEnabled(UI, base))
	H.ok(Settings.particleScale(UI, base) < Settings.particleScale(UI, Settings.defaults(UI.Settings)))
end)

----------------------------------------------------------------------------------------------------
-- Carte
H.test("carte : la config réelle est cohérente (pistes, tracés, types)", function()
	local errs = MapModel.validate(Tracks, MapLayout, UI)
	H.ok(#errs == 0, table.concat(errs, "; "))
end)

H.test("carte : validation détecte les erreurs de données", function()
	local badLayout = {
		TrackPaths = {
			fantome = { { 0.1, 0.1 }, { 0.2, 0.2 } },
			piste_test = { { 0.1, 0.1 } },
			x = { { 2, 0 }, { 0, 0 } },
		},
		Lifts = { { id = "l", type = "rocket", from = { 0, 0 }, to = { 1, 1 } } },
		Pois = { { id = "p", type = "village", pos = { 5, 5 } } },
		Zones = { { id = "z", rect = { x = 0.8, y = 0, w = 0.5, h = 0.1 } } },
	}
	local errs = MapModel.validate(Tracks, badLayout, UI)
	H.ok(#errs >= 6, #errs .. " erreurs")
end)

local fixtureTracks = {
	List = {
		{ id = "a", nameKey = "track.a", difficulty = "green" },
		{ id = "b", nameKey = "track.b", difficulty = "red" },
		{ id = "c", nameKey = "track.c", difficulty = "black" }, -- sans tracé
	},
}
local fixtureLayout = {
	TrackPaths = { a = { { 0.1, 0.1 }, { 0.1, 0.5 } }, b = { { 0.5, 0.1 }, { 0.9, 0.1 } } },
	Lifts = { { id = "l1", type = "gondola", nameKey = "x", from = { 0.1, 0.5 }, to = { 0.1, 0.1 } } },
	Pois = {
		{ id = "p1", type = "village", nameKey = "x", pos = { 0.12, 0.9 } },
		{ id = "p2", type = "viewpoint", nameKey = "x", pos = { 0.55, 0.55 } },
	},
	Zones = {
		{ id = "z1", nameKey = "x", rect = { x = 0.4, y = 0.4, w = 0.3, h = 0.3 } },
		{ id = "z2", nameKey = "x", rect = { x = 0, y = 0, w = 0.2, h = 0.2 } },
	},
}

H.test("carte : build, filtre de difficultés, zones découvertes, brouillard des lieux", function()
	local m = MapModel.build(fixtureTracks, fixtureLayout, UI, {})
	H.eq(#m.runs, 3)
	H.ok(not m.runs[3].drawable, "piste sans tracé listée mais non dessinée")
	H.eq(m.zoneCount, 2)
	H.eq(m.discoveredCount, 0)
	H.eq(#MapModel.filterRuns(m, nil), 3)
	H.eq(#MapModel.filterRuns(m, { red = true }), 1)
	H.eq(#MapModel.filterRuns(m, { red = true, green = true }), 2)
	H.eq(#MapModel.filterRuns(m, {}), 3)
	H.eq(#MapModel.visiblePois(m), 1, "p2 masqué dans la zone inconnue z1")
	local disc = {}
	H.ok(MapModel.markDiscovered(disc, "z1"))
	H.ok(not MapModel.markDiscovered(disc, "z1"))
	local m2 = MapModel.build(fixtureTracks, fixtureLayout, UI, disc)
	H.eq(m2.discoveredCount, 1)
	H.eq(#MapModel.visiblePois(m2), 2)
end)

H.test("carte : sélection par pointeur (hit test)", function()
	local disc = { z1 = true }
	local m = MapModel.build(fixtureTracks, fixtureLayout, UI, disc)
	H.eq(MapModel.hitTest(m, 0.7, 0.1, 1, 1, 0.03).id, "b")
	H.eq(MapModel.hitTest(m, 0.55, 0.56, 1, 1, 0.03).id, "p2")
	H.eq(MapModel.hitTest(m, 0.3, 0.8, 1, 1, 0.02), nil)
	local hidden = MapModel.build(fixtureTracks, fixtureLayout, UI, {})
	H.eq(MapModel.hitTest(hidden, 0.55, 0.56, 1, 1, 0.03), nil, "lieu masqué non sélectionnable")
end)

----------------------------------------------------------------------------------------------------
-- Mise en page / plateformes
local VIEWPORTS = {
	{ "téléphone", 640, 360, "touch" },
	{ "téléphone large", 932, 430, "touch" },
	{ "tablette", 1024, 768, "touch" },
	{ "PC", 1920, 1080, "kb" },
	{ "console", 1920, 1080, "pad" },
	{ "4K", 3840, 2160, "kb" },
}

H.test("mise en page : cibles tactiles >= minimum sur tous les appareils, polices lisibles", function()
	for _, v in VIEWPORTS do
		local p = Layout.profile(UI.Layout, v[2], v[3], v[4])
		local h = Layout.navButtonHeight(UI.Layout, p)
		local floor = if v[4] == "touch" then UI.Layout.MinTouchSize else UI.Layout.MinPointerSize
		H.ok(h >= floor, v[1] .. " bouton " .. h)
		H.ok(Layout.size(p, 10) >= floor, v[1] .. " petit élément relevé au plancher")
		H.ok(Layout.font(UI.Layout, p, 18) >= UI.Layout.MinFont, v[1] .. " police")
		H.ok(p.navWidth < v[2] * 0.5, v[1] .. " liste de navigation trop large")
	end
end)

H.test("mise en page : compact sur téléphone, large sur PC, échelle bornée", function()
	H.ok(Layout.profile(UI.Layout, 640, 360, "touch").compact)
	H.ok(not Layout.profile(UI.Layout, 1920, 1080, "kb").compact)
	for _, v in VIEWPORTS do
		local p = Layout.profile(UI.Layout, v[2], v[3], v[4])
		H.ok(p.scale >= UI.Layout.MinScale and p.scale <= UI.Layout.MaxScale)
	end
	local pad = Layout.profile(UI.Layout, 1920, 1080, "pad")
	local kb = Layout.profile(UI.Layout, 1920, 1080, "kb")
	H.ok(Layout.size(pad, 64) > Layout.size(kb, 64), "cibles manette plus grandes")
end)

H.test("plateforme : console = manette, dernière entrée prioritaire", function()
	H.eq(Platform.pick({ console = true, touch = true }), "pad")
	H.eq(Platform.pick({ touch = true, keyboard = false }), "touch")
	H.eq(Platform.pick({ touch = true, keyboard = true }), "kb")
	H.eq(Platform.pick({ gamepad = true, keyboard = false }), "pad")
	H.eq(Platform.pick({ touch = true, keyboard = true, lastInput = "pad" }), "pad")
	H.eq(Platform.pick({}), "kb")
end)

H.test("thème : contraste texte/fond >= 4.5 (texte) et >= 3 (éléments)", function()
	local function lin(c)
		c /= 255
		return if c <= 0.03928 then c / 12.92 else ((c + 0.055) / 1.055) ^ 2.4
	end
	local function lum(rgb)
		return 0.2126 * lin(rgb[1]) + 0.7152 * lin(rgb[2]) + 0.0722 * lin(rgb[3])
	end
	local function ratio(a, b)
		local la, lb = lum(a), lum(b)
		if la < lb then
			la, lb = lb, la
		end
		return (la + 0.05) / (lb + 0.05)
	end
	local T = UI.Theme
	for _, pair in
		{
			{ "Text/Background", T.Text, T.Background, 4.5 },
			{ "Text/Panel", T.Text, T.Panel, 4.5 },
			{ "Text/PanelAlt", T.Text, T.PanelAlt, 4.5 },
			{ "TextDim/Panel", T.TextDim, T.Panel, 4.5 },
			{ "AccentText/Accent", T.AccentText, T.Accent, 4.5 },
			{ "DisabledText/Disabled", T.DisabledText, T.Disabled, 4.5 },
			{ "Focus/Panel", T.Focus, T.Panel, 3 },
			{ "Accent/Panel", T.Accent, T.Panel, 3 },
		}
	do
		H.ok(ratio(pair[2], pair[3]) >= pair[4], string.format("%s : %.2f", pair[1], ratio(pair[2], pair[3])))
	end
end)

H.test("modèles purs : aucun accès Roblox (game, Instance, script) dans src/ReplicatedStorage/Shared/UI", function()
	local dir = fs.isDir("src/ReplicatedStorage/Shared/UI") and "src/ReplicatedStorage/Shared/UI" or "jeu-ski/src/ReplicatedStorage/Shared/UI"
	for _, name in fs.readDir(dir) do
		local code = string.gsub(fs.readFile(dir .. "/" .. name), "%-%-[^\n]*", "")
		H.ok(not string.find(code, "game:") and not string.find(code, "Instance%.new"), name)
		H.ok(not string.find(code, "[^%w_]script[^%w_]"), name .. " : script")
		H.ok(not string.find(code, "require%("), name .. " : require entre modèles interdit (injection)")
	end
end)

H.test("missions : validation de la vue serveur, tri, récompenses affichées, compte à rebours", function()
	local view = {
		resets = { daily = 10800, weekly = "x" },
		missions = {
			{
				id = "daily.b",
				kind = "daily",
				status = "active",
				titleKey = "mission.daily.t.title",
				step = 1,
				steps = 1,
				progress = 5,
				target = 3,
				reward = { coins = 10.7, xp = -4, unlock = "skin" },
			},
			{ id = "daily.a", kind = "daily", status = "ready", titleKey = "mission.daily.t.title", step = 2, steps = 3, progress = 0 / 0, target = 0, reward = {} },
			{ id = "x", kind = "pirate", status = "active", titleKey = "mission.daily.t.title" },
			{ id = "career.c", kind = "career", status = "gagné", titleKey = "mission.daily.t.title" },
			"corrompu",
		},
	}
	local m = MissionsModel.normalize(view)
	H.eq(m.count, 2, "entrées invalides rejetées")
	H.eq(m.groups.daily[1].id, "daily.a", "prête en premier")
	H.eq(m.groups.daily[2].progress, 3, "progression bornée à la cible")
	H.eq(m.groups.daily[2].fraction, 1)
	H.eq(m.groups.daily[1].progress, 0, "NaN neutralisé")
	H.eq(m.groups.daily[1].target, 1, "cible nulle remplacée")
	H.eq(m.resets.weekly, nil)
	local parts = MissionsModel.rewardParts(m.groups.daily[2].reward)
	H.eq(#parts, 2)
	H.eq(parts[1].key, "coins")
	H.eq(parts[1].amount, 10)
	H.eq(parts[2].key, "unlock")
	H.eq(MissionsModel.countdown(10800, 0), "3h 00m")
	H.eq(MissionsModel.countdown(3700, 3600), "0h 01m")
	H.eq(MissionsModel.countdown(100, 500), "0h 00m")
	H.eq(MissionsModel.countdown(nil, 0), nil)
	H.eq(MissionsModel.normalize("rien").count, 0)
end)

H.test("boutique : catalogue réel, prix issus de Config, tri, objets possédés, aucune statistique de puissance", function()
	local priceOf = function(item)
		return ItemPricing.priceOf(Prices, item)
	end
	local entries = ShopModel.entries(Items, priceOf, { ski_allmountain = true })
	H.ok(#entries > 20, "catalogue en pièces : " .. #entries)
	local owned = 0
	for i, e in entries do
		H.ok(type(e.price) == "number" and e.price > 0 and e.price == math.floor(e.price), e.id)
		H.eq(e.item.source, "shop")
		if e.owned then
			owned += 1
			H.eq(e.id, "ski_allmountain")
		end
		if i > 1 and entries[i - 1].slot == e.slot then
			H.ok(entries[i - 1].price <= e.price, "tri par prix dans " .. e.slot)
		end
	end
	H.eq(owned, 1)
	local slots = ShopModel.slotsWithEntries(Items, entries)
	H.ok(#slots >= 5)
	for _, e in ShopModel.filterBySlot(entries, "skis") do
		H.eq(e.slot, "skis")
	end
	H.eq(#ShopModel.filterBySlot(entries, nil), #entries)
	local t = function(key)
		return key
	end
	H.eq(ShopModel.displayName({ slot = "skis", name = "Arc" }, t), "slot.skis Arc")
	H.eq(ShopModel.displayName({ slot = "emote", name = "", nameKey = "emote.wave" }, t), "emote.wave")
end)

H.test("équipement : compatibilité par discipline, clés multiples (emotes), clé d'équipement, erreurs serveur", function()
	local inv = { ski_starter = true, board_starter = true, helmet_starter = true, emote_wave = true, emote_cheer = true }
	local eq = { skis = "ski_starter", emote1 = "emote_wave" }
	local ski = ShopModel.equipment(Items, inv, eq, "ski")
	local board = ShopModel.equipment(Items, inv, eq, "snowboard")
	local function has(rows, slot)
		for _, r in rows do
			if r.slot == slot then
				return r
			end
		end
		return nil
	end
	H.ok(has(ski, "skis") and not has(ski, "snowboard"), "skis seulement en ski")
	H.ok(has(board, "snowboard") and not has(board, "skis"), "snowboard seulement en snowboard")
	H.ok(has(ski, "helmet") and has(board, "helmet"), "casque pour les deux")
	local emotes = has(ski, "emote")
	H.eq(ShopModel.isEquipped(emotes, "emote_wave"), "emote1")
	H.eq(ShopModel.isEquipped(emotes, "emote_cheer"), nil)
	H.eq(ShopModel.equipKey(emotes, "emote_cheer"), "emote2", "première clé libre")
	H.eq(ShopModel.equipKey(emotes, "emote_wave"), "emote1", "déjà équipé : même clé")
	H.eq(ShopModel.equipKey(has(ski, "skis"), "ski_starter"), "skis")
	local known = function(key)
		return key == "shop.err.insufficient_funds" or key == "season.err.locked"
	end
	H.eq(ShopModel.errorKey("insufficient_funds", known), "shop.err.insufficient_funds")
	H.eq(ShopModel.errorKey("shop.err.insufficient_funds", known), "shop.err.insufficient_funds")
	H.eq(ShopModel.errorKey("season.err.locked", known), "season.err.locked")
	H.eq(ShopModel.errorKey("inconnu", known), "ui.common.error.body")
	H.eq(ShopModel.errorKey(nil, known), "ui.common.error.body")
	H.eq(ShopModel.errorKey({}, known), "ui.common.error.body")
end)

H.test("saison : validation de l'aperçu serveur, progression, récupération uniquement si atteint et possédé", function()
	local preview = {
		nameKey = "season.s1.name",
		tiers = 30,
		pointsPerTier = 100,
		points = 250,
		tier = 2,
		premium = false,
		endsAt = 0,
		rows = {
			{ tier = 3, free = { coins = 150 }, premium = { item = "x" }, reached = false },
			{ tier = 1, free = { coins = 100 }, premium = { coins = 99 }, reached = true, freeClaimed = true },
			{ tier = 2, free = { coins = 0 }, premium = { coins = 50 }, reached = true },
			{ tier = 99, free = { coins = 1 }, reached = true },
			"corrompu",
		},
	}
	local s = SeasonModel.normalize(preview)
	H.eq(#s.rows, 3, "palier hors plage et entrées corrompues rejetés")
	H.eq(s.rows[1].tier, 1, "tri par palier")
	H.eq(s.pointsToNext, 50)
	H.eq(s.fraction, 0.5)
	H.ok(not s.hasEnd, "pas de compte à rebours sans date de fin")
	H.ok(not SeasonModel.canClaim(s, s.rows[1], "free"), "déjà récupéré")
	H.ok(not SeasonModel.canClaim(s, s.rows[3], "free"), "palier non atteint")
	H.ok(not SeasonModel.canClaim(s, s.rows[1], "premium"), "premium non possédé")
	H.eq(s.rows[2].free, nil, "récompense nulle ignorée")
	preview.premium = true
	local p = SeasonModel.normalize(preview)
	H.ok(SeasonModel.canClaim(p, p.rows[2], "premium"), "premium possédé et atteint")
	H.ok(not SeasonModel.canClaim(p, p.rows[3], "premium"), "non atteint")
	H.eq(SeasonModel.normalize("x"), nil)
	H.eq(SeasonModel.normalize({ nameKey = "k" }), nil)
	preview.points = 0 / 0
	H.eq(SeasonModel.normalize(preview).points, 0)
end)

H.test("course : modes proposés, état et résultat validés, décompte, aucun montant", function()
	H.eq(table.concat(RaceModel.modesFor({}), ","), "time_trial,classic")
	H.eq(table.concat(RaceModel.modesFor({ gates = { { s = 10 } } }), ","), "time_trial,classic,slalom")
	local st = RaceModel.normalizeState({ phase = "countdown", raceId = "r1", goAt = 105.2, runners = 4.9, evil = 1 })
	H.eq(st.phase, "countdown")
	H.eq(st.runners, 4)
	H.eq(st.evil, nil)
	H.eq(RaceModel.normalizeState({ phase = "triche", raceId = "r1" }), nil)
	H.eq(RaceModel.normalizeState({ phase = "lobby" }), nil)
	H.eq(RaceModel.normalizeState("x"), nil)
	H.eq(RaceModel.secondsUntil(105.2, 100), 6)
	H.eq(RaceModel.secondsUntil(99, 100), 0)
	H.eq(RaceModel.secondsUntil(nil, 100), nil)
	H.eq(RaceModel.secondsUntil(0 / 0, 100), nil)
	local r = RaceModel.normalizeResult({ raceId = "r1", status = "finished", rank = 2, runners = 5, time = 61.5, penalty = 2, personalBest = true, reward = true, coins = 9999 })
	H.eq(r.rank, 2)
	H.eq(r.time, 61.5)
	H.ok(r.reward and r.personalBest and not r.dayBest)
	H.eq(r.coins, nil, "aucun montant relayé")
	local dq = RaceModel.normalizeResult({ raceId = "r1", status = "dq", time = 5 })
	H.eq(dq.time, nil, "pas de temps pour un disqualifié")
	H.eq(RaceModel.normalizeResult({ raceId = "r1", status = "bizarre" }).status, "dnf")
	H.eq(RaceModel.normalizeResult({}), nil)
end)

H.test("course : un seul suivi d'épreuve (départ, abandon, messages d'une course quittée), motifs traduits", function()
	local lobby = { phase = "lobby", raceId = "r1", trackId = "t", mode = "classic", startsAt = 10 }
	local cur, ok = RaceModel.track(nil, lobby)
	H.ok(ok and cur.raceId == "r1")
	local same, accepted = RaceModel.track(cur, { phase = "event", raceId = "r1", event = { type = "checkpoint" } })
	H.ok(accepted and same == cur, "un événement ne change pas l'état")
	for _, phase in { "countdown", "running", "event", "cancelled", "left" } do
		local kept, taken = RaceModel.track(cur, { phase = phase, raceId = "r0", goAt = 1, event = { type = "finish" } })
		H.ok(kept == cur and not taken, phase .. " d'une autre course ignoré")
	end
	H.eq((RaceModel.track(cur, { phase = "left", raceId = "r1" })), nil)
	H.eq((RaceModel.track(cur, { phase = "cancelled", raceId = "r1" })), nil)
	H.eq((RaceModel.track(cur, { phase = "lobby", raceId = "r2" })).raceId, "r2", "nouvelle inscription : toujours acceptée")
	H.eq(select(2, RaceModel.track(nil, { phase = "event", raceId = "r1", event = { type = "finish" } })), false, "sans course : ignoré")
	H.eq((RaceModel.track(nil, { phase = "running", raceId = "r3", goAt = 5 })).raceId, "r3", "interface chargée en cours de course")
	H.ok(RaceModel.concludes(cur, { raceId = "r1" }) and not RaceModel.concludes(cur, { raceId = "r0" }) and not RaceModel.concludes(nil, { raceId = "r1" }))
	-- chaque motif que le serveur peut envoyer a un texte dans la table d'interface
	for _, reason in { "too_many_missed_gates", "implausible_movement", "impossible_time", "impossible_split", "invalid_sample", "too_many_gaps", "timeout", "first_finish_window" } do
		H.ok(LocaleUI[RaceModel.whyKey(reason)], reason)
	end
	for _, code in { "not_finished", "cooldown", "too_short", "unavailable", "dq", "incomplete", "no_score" } do
		local key = RaceModel.rewardLine({ reward = false, rewardReason = code, cooldownSec = 65 })
		H.ok(LocaleUI[key], code)
	end
	local _, params = RaceModel.rewardLine({ rewardReason = "cooldown", cooldownSec = 65 })
	H.eq(params.time, "1:05")
	H.eq(RaceModel.whyKey("left"), nil)
	H.eq(RaceModel.rewardLine({}), nil, "serveur muet : rien d'inventé")
end)

H.test("classements : lignes validées, triées, bornées à 20, cache de 30 s", function()
	local raw = {}
	for i = 1, 30 do
		table.insert(raw, { rank = 31 - i, key = tostring(1000 + i), value = i })
	end
	table.insert(raw, { rank = 0, key = "1", value = 1 })
	table.insert(raw, { rank = 1, key = "abc", value = 0 / 0 })
	table.insert(raw, { rank = 2, key = "7", value = -5 })
	table.insert(raw, "corrompu")
	local rows = BoardModel.normalize(raw)
	H.eq(#rows, 20)
	H.eq(rows[1].rank, 1)
	H.eq(rows[1].userId, 1030)
	for i = 2, #rows do
		H.ok(rows[i - 1].rank <= rows[i].rank)
	end
	H.eq(#BoardModel.normalize("x"), 0)
	H.eq(#BoardModel.normalize(nil), 0)
	H.eq(BoardModel.cacheKey("race", "t", "classic", "day"), "race|t|classic|day")
	H.ok(BoardModel.isFresh({ at = 100 }, 120, 30))
	H.ok(not BoardModel.isFresh({ at = 100 }, 131, 30))
	H.ok(not BoardModel.isFresh(nil, 0, 30))
	H.eq(#BoardModel.Periods, 3)
end)

H.test("bataille : état validé, issue (victoire, défaite, nul, interrompu), aucun montant", function()
	local q = BattleModel.normalize({ phase = "queued", mode = "ffa" })
	H.eq(q.phase, "queued")
	H.eq(BattleModel.normalize({ phase = "inconnue" }), nil)
	H.eq(BattleModel.normalize("x"), nil)
	local e = BattleModel.normalize({ phase = "ended", win = true, rank = 1.9, score = -3, eliminations = 4, deaths = 0 / 0, reward = true, coins = 500 })
	H.eq(e.rank, 1)
	H.eq(e.score, 0)
	H.eq(e.deaths, nil)
	H.eq(e.coins, nil)
	H.eq(BattleModel.outcome(e), "win")
	H.eq(BattleModel.outcome({ aborted = true, win = true }), "aborted")
	H.eq(BattleModel.outcome({ draw = true }), "draw")
	H.eq(BattleModel.outcome({}), "lose")
end)

H.test("événements : occurrences validées, en cours d'abord, terminées ignorées, décomptes, annonces", function()
	local now = 1000
	local list = {
		{ id = "b", startAt = 1600, endAt = 1900, activity = { type = "battle" } },
		{ id = "a", startAt = 1300, endAt = 1600, activity = { type = "race" } },
		{ id = "live", startAt = 900, endAt = 1100 },
		{ id = "past", startAt = 100, endAt = 200 },
		{ id = "bad", startAt = 5, endAt = 3 },
		{ id = 5, startAt = 1, endAt = 2 },
		"x",
	}
	local rows = EventsModel.normalize(list, now)
	H.eq(#rows, 3)
	H.eq(rows[1].id, "live")
	H.ok(rows[1].running)
	H.eq(rows[2].id, "a")
	H.eq(rows[2].kind, "race")
	H.eq(rows[3].id, "b")
	H.eq(#EventsModel.normalize("x", now), 0)
	H.eq(EventsModel.countdown(4600, 1000), "1h 00m")
	H.eq(EventsModel.countdown(1250, 1000), "4m 10s")
	H.eq(EventsModel.countdown(10, 1000), "0m 00s")
	local a = EventsModel.normalizeAnnounce({ type = "announce", id = "flash_race", minutes = 5.9 })
	H.eq(a.minutes, 5)
	H.eq(EventsModel.normalizeAnnounce({ type = "hack", id = "x" }), nil)
	H.eq(EventsModel.normalizeAnnounce({ type = "start" }), nil)
end)

H.test("freestyle : états du concours et résumé de session validés, aucun montant", function()
	local l = FreestyleModel.normalizeState({ phase = "lobby", contestId = "c1", startsAt = 120 })
	H.eq(l.startsAt, 120)
	local r = FreestyleModel.normalizeState({ phase = "running", round = 2.7, rounds = 3, runEndsAt = 99 })
	H.eq(r.round, 2)
	H.eq(r.rounds, 3)
	local e = FreestyleModel.normalizeState({ phase = "ended", rank = 1, status = "finished", total = 4200, players = 5, reward = true, coins = 999 })
	H.eq(e.total, 4200)
	H.eq(e.coins, nil)
	H.eq(FreestyleModel.normalizeState({ phase = "ended", status = "hack" }).status, nil)
	local live = FreestyleModel.normalizeState({ phase = "live", contestId = "c1", round = 2, score = 1500.9, combo = 3.5, tricksLanded = 4, total = 5200, runEndsAt = 300 })
	H.eq(live.phase, "live")
	H.eq(live.score, 1500)
	H.eq(live.combo, 3.5)
	H.eq(live.tricksLanded, 4)
	H.eq(live.total, 5200)
	local sparse = FreestyleModel.normalizeState({ phase = "live" })
	H.eq(sparse.score, nil, "champs absents tolérés")
	H.eq(FreestyleModel.normalizeState({ phase = "live", score = 0 / 0, combo = -2 }).combo, 0)
	H.eq(FreestyleModel.normalizeState({ phase = "nimporte" }), nil)
	H.eq(FreestyleModel.normalizeState("x"), nil)
	local s = FreestyleModel.normalizeResult({ score = 3500.8, tricks = 7, combos = 2, bestCombo = 1200, rewarded = true })
	H.eq(s.score, 3500)
	H.ok(s.rewarded)
	H.eq(FreestyleModel.normalizeResult({ score = 0 / 0 }), nil)
	H.eq(FreestyleModel.normalizeResult(nil), nil)
	H.eq(FreestyleModel.normalizeResult({ score = -5 }).score, 0)
end)

H.test("schéma SetTutorialState : l'index maximal couvre toutes les étapes du tutoriel (pas de dérive)", function()
	local Definitions = require("../src/ReplicatedStorage/Remotes/Definitions")
	local def = Definitions.Definitions[Definitions.Names.SetTutorialState]
	H.ok(def ~= nil, "remote SetTutorialState déclarée")
	H.ok(#UI.Tutorial.Steps <= def.args[2].max, "étapes " .. #UI.Tutorial.Steps .. " > max " .. tostring(def.args[2].max))
end)

H.test("gains : seuls les gains positifs du serveur sont affichés (dépenses, remboursements, valeurs invalides ignorés)", function()
	local g = RewardModel.gains({ coins = 120.7, xp = 60, tokens = 0, evil = 99 }, "race")
	H.eq(g.coins, 120)
	H.eq(g.xp, 60)
	H.eq(g.tokens, nil)
	H.eq(g.evil, nil)
	H.eq(next(RewardModel.gains({ coins = -500 }, "shop_item")), nil)
	H.eq(next(RewardModel.gains({ coins = 500 }, "refund")), nil)
	H.eq(next(RewardModel.gains({ coins = 0 / 0, xp = math.huge }, "x")), nil)
	H.eq(RewardModel.gains({ coins = 1e300 }, "x").coins, 1e9, "valeur démesurée plafonnée")
	H.eq(RewardModel.progression({ level = 1e300, levelsGained = { 1 } }).level, 1e9)
	H.eq(next(RewardModel.gains("x", "x")), nil)
	local p = RewardModel.progression({ level = 8.9, levelsGained = { 8 }, ranksReached = { "amateur" } })
	H.eq(p.level, 8)
	H.eq(p.rankId, "amateur")
	H.eq(RewardModel.progression({ level = 8, levelsGained = {}, ranksReached = {} }).level, nil)
	H.eq(RewardModel.progression({ ranksReached = { { id = "expert" } } }).rankId, "expert")
	H.eq(RewardModel.progression(nil).level, nil)
end)

H.test("sons d'interface : ids uniquement via Config/Sounds, id 0 / absent ignoré, survols coupés par « réduire les effets »", function()
	for name in SoundModel.Names do
		local entry = SoundsConfig[name]
		H.ok(entry ~= nil, "son absent de Config/Sounds : " .. name)
		local info = SoundModel.resolve(SoundsConfig, name, false)
		H.ok(info ~= nil and string.sub(info.assetId, 1, 13) == "rbxassetid://", name)
		H.ok(info.volume >= 0 and info.volume <= 1)
	end
	local fake = { ui_click = { id = 0, vol = 0.5 }, ui_hover = { id = 123, vol = 9 }, toast = { id = 0 / 0 }, piece = { id = 12.5 } }
	H.eq(SoundModel.resolve(fake, "ui_click", false), nil, "id 0 ignoré")
	H.eq(SoundModel.resolve(fake, "toast", false), nil, "NaN ignoré")
	H.eq(SoundModel.resolve(fake, "piece", false), nil, "id non entier ignoré")
	H.eq(SoundModel.resolve(fake, "ui_hover", false).volume, 1, "volume borné")
	H.eq(SoundModel.resolve(fake, "ui_hover", true), nil, "survol coupé si effets réduits")
	H.eq(SoundModel.resolve(fake, "inconnu", false), nil)
	H.eq(SoundModel.resolve(nil, "ui_click", false), nil)
end)

H.test("fin de descente : charge utile validée, messages par raison, gains non dupliqués", function()
	H.eq(DescentModel.normalize("x"), nil)
	H.eq(DescentModel.normalize({ kind = "autre" }), nil)
	local paid = DescentModel.normalize({ kind = "descent", rewarded = true, coins = 80, xp = 40, reputation = 5.7, record = true })
	local m = DescentModel.messages(paid)
	H.eq(m[1].key, "descent.result.record")
	H.eq(m[2].key, "descent.result.reputation")
	H.eq(m[2].params.n, 5)
	H.eq(#m, 2, "pièces et XP ne sont pas repris (WalletChanged)")
	local plain = DescentModel.messages(DescentModel.normalize({ kind = "descent", rewarded = true }))
	H.eq(plain[1].key, "descent.result.done")
	H.eq(#plain, 1)
	local cd = DescentModel.messages(DescentModel.normalize({ kind = "descent", rewarded = false, reason = "cooldown", cooldownSec = 42.9 }))
	H.eq(cd[1].key, "descent.result.cooldown")
	H.eq(cd[1].params.s, 42)
	H.eq(cd[1].sound, nil, "délai entre deux primes : état neutre, pas une erreur")
	for _, r in DescentModel.Reasons do
		H.eq(DescentModel.messages(DescentModel.normalize({ kind = "descent", rewarded = false, reason = r }))[1].key, "descent.result." .. r)
	end
	H.eq(#DescentModel.messages(DescentModel.normalize({ kind = "descent", rewarded = false, reason = "invalid" })), 0)
	H.eq(#DescentModel.messages(DescentModel.normalize({ kind = "descent", rewarded = false, reason = "pirate" })), 0)
	local poi = DescentModel.messages(DescentModel.normalize({ kind = "poi", rewarded = true, discoveries = { { id = "a", nameKey = "x.y" }, { nameKey = 5 }, "z" } }))
	H.eq(#poi, 1)
	H.eq(poi[1].nameKey, "x.y")
	H.eq(DescentModel.messages(DescentModel.normalize({ kind = "poi", rewarded = true }))[1].key, "descent.result.poi_generic")
	H.eq(DescentModel.normalize({ kind = "descent", reputation = 1e300 }).reputation, 1e9)
end)

H.finish("ui_models")
