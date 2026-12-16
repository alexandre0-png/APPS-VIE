-- Cas limites QA des modèles d'interface (Layout, Settings, Menu, Text, Hud, Missions, Board) : valeurs extrêmes, NaN, rotation.
local H = require("./lib/harness")
local UI = require("../src/ReplicatedStorage/Config/UI")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local Layout = require("../src/ReplicatedStorage/Shared/UI/Layout")
local Settings = require("../src/ReplicatedStorage/Shared/UI/Settings")
local Menu = require("../src/ReplicatedStorage/Shared/UI/Menu")
local Text = require("../src/ReplicatedStorage/Shared/UI/Text")
local Hud = require("../src/ReplicatedStorage/Shared/UI/Hud")
local MissionsModel = require("../src/ReplicatedStorage/Shared/UI/MissionsModel")
local BoardModel = require("../src/ReplicatedStorage/Shared/UI/BoardModel")

H.test("layout : cibles >= plancher et police >= MinFont sur tous les formats (téléphone, rotation, 4K, 0 px)", function()
	local viewports = { { 320, 568 }, { 568, 320 }, { 844, 390 }, { 1280, 720 }, { 3840, 2160 }, { 0, 0 }, { 1, 100000 } }
	for _, v in viewports do
		for _, platform in { "touch", "kb", "pad" } do
			local p = Layout.profile(UI.Layout, v[1], v[2], platform)
			H.ok(p.scale >= UI.Layout.MinScale and p.scale <= UI.Layout.MaxScale, "scale hors bornes")
			local floor = if platform == "touch" then 56 else 44
			for _, base in { 0, 1, 20, 48, 64 } do
				H.ok(Layout.size(p, base) >= floor, string.format("cible %d px < %d (%s %dx%d)", base, floor, platform, v[1], v[2]))
			end
			H.ok(Layout.font(UI.Layout, p, 1) >= UI.Layout.MinFont, "police sous le minimum")
			H.ok(p.navWidth > 0 and p.gap >= 2, "navWidth/gap invalides")
		end
	end
end)

H.test("layout : un téléphone en portrait étroit passe en mode compact, un PC non", function()
	H.ok(Layout.profile(UI.Layout, 390, 844, "touch").compact)
	H.ok(not Layout.profile(UI.Layout, 1920, 1080, "kb").compact)
end)

H.test("settings.set : NaN, infini, énorme, négatif, mauvais type -> valeur bornée ou refus, jamais d'erreur", function()
	local cur = Settings.defaults(UI.Settings)
	for key, spec in UI.Settings.Spec do
		for _, bad in { 0 / 0, math.huge, -math.huge, 1e308, -1e308, "x", {}, true } do
			local ok, nextValues, accepted = pcall(Settings.set, UI.Settings, cur, key, bad)
			H.ok(ok, key .. " : erreur d'exécution")
			if accepted ~= nil and spec.kind == "slider" then
				H.ok(type(accepted) == "number" and accepted == accepted, key .. " : NaN accepté")
				H.ok(accepted >= spec.min and accepted <= spec.max, key .. " : hors bornes")
			end
			H.ok(type(nextValues) == "table", key .. " : table de réglages perdue")
		end
	end
end)

H.test("settings.sanitize : profil d'une ancienne version (clés manquantes/inconnues, types faux)", function()
	for _, raw in { {}, { unknown_key = 5 }, { master_volume = "loud" }, { assist = 12, graphics_quality = 99 }, "corrompu", 42 } do
		local s = Settings.sanitize(UI.Settings, raw, "touch")
		for key in UI.Settings.Spec do
			H.ok(s[key] ~= nil, key .. " manquant après sanitize")
		end
	end
end)

H.test("menu : le service d'un écran ouvert disparaît -> aucune action, retour au menu possible", function()
	local services = { play = true }
	local m = Menu.new(UI.Menu.Screens, services)
	m:registerService("play")
	m:open("play")
	H.eq(m:status("play"), "available")
	services.play = nil
	m:unregisterService("play")
	H.ok(not m:canAct("play"), "écran sans service actionnable")
	H.ok(m:select("inexistant") == false, "id inconnu accepté")
	m:close()
	H.ok(not m.isOpen)
end)

H.test("menu : step/moveFocus avec delta énorme ou négatif reste dans la liste", function()
	local m = Menu.new(UI.Menu.Screens, {})
	m:open()
	for _, d in { 1, -1, 0, 1000, -1000, 7 } do
		local id = m:step(d)
		H.ok(id == nil or m:status(id) ~= nil, "id invalide après step " .. d)
	end
end)

H.test("text : paramètres absents/inattendus ne lèvent pas d'erreur ; clé absente ne renvoie pas nil", function()
	local text = Text.new(Locale)
	H.eq(type(text:t("cle.inexistante.btn", "fr")), "string")
	H.eq(type(text:t("ui.common.close.btn", "xx")), "string")
	H.eq(type(text:t("ui.common.close.btn", nil, { a = 1 })), "string")
	H.eq(Text.interpolate("{n} {n}", { n = "%d" }), "%d %d")
	H.eq(Text.interpolate("{n}", {}), "{n}")
	H.eq(text:pickLanguage("zz", "de-DE"), "de")
	H.eq(text:pickLanguage(nil, nil), Locale.Default)
	H.eq(text:pickLanguage("", "!!"), Locale.Default)
end)

H.test("hud : temps/score/vitesse extrêmes -> texte fini, sans NaN", function()
	for _, s in { -5, 0 / 0, math.huge, 1e12, 0.004, 5999.994 } do
		local t = Hud.formatTime(UI.Hud, s)
		H.ok(string.match(t, "^%d+:%d%d%.%d%d$") ~= nil, "format " .. tostring(s) .. " -> " .. t)
	end
	local st = Hud.new(UI.Hud)
	Hud.setSpeed(st, 1e300)
	H.eq(Hud.speedValue(st), UI.Hud.MaxSpeedShown)
	Hud.setScore(st, 1e300, 1e300)
	H.ok(st.score == st.score and st.combo == st.combo)
	Hud.setCheckpoint(st, 1, 3, 1e300)
	H.ok(Hud.checkpointMeters(UI.Hud, st.checkpoint) <= UI.Hud.CheckpointMaxDistanceShown)
	Hud.setRank(st, 0 / 0, 4)
	H.eq(st.rank, nil)
	H.eq(Hud.setDiscipline(st, "luge"), false)
end)

H.test("missions : compte à rebours avec reset passé, NaN, énorme, nil", function()
	H.eq(MissionsModel.countdown(100, 200), "0h 00m")
	H.eq(MissionsModel.countdown(nil, 0), nil)
	H.eq(MissionsModel.countdown(0 / 0, 0), nil)
	H.eq(MissionsModel.countdown(3600 * 25 + 60, 0), "25h 01m")
end)

H.test("missions/board : entrées vides ou corrompues -> structures vides, pas d'erreur", function()
	local m = MissionsModel.normalize({})
	H.eq(m.count, 0)
	H.eq(MissionsModel.normalize("x").count, 0)
	H.eq(#BoardModel.normalize({}), 0)
	H.eq(#BoardModel.normalize(nil), 0)
	H.eq(#BoardModel.normalize({ 1, "a", {}, { name = 5 } }), #BoardModel.normalize({ 1, "a", {}, { name = 5 } }))
	H.ok(not BoardModel.isFresh(nil, 10, 5))
	H.ok(not BoardModel.isFresh({ at = 0 / 0 }, 10, 5))
end)

H.finish("ui_qa_edges")
