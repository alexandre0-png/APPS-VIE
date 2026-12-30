-- Première session : panneaux du village (flèches, niveaux, clés), chemin à pied vers « Le Petit Pas », repère du débutant, reprise et
-- avance du tutoriel, niveaux requis de l'écran Jouer, compteur d'attente, objectif du retour quotidien. Logique pure et contrôles de source.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local UI = require("../src/ReplicatedStorage/Config/UI")
local Village = require("../src/ReplicatedStorage/Config/Village")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local P = require("../src/ReplicatedStorage/Config/Progression")
local Competitions = require("../src/ReplicatedStorage/Config/Competitions")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")
local WorldField = require("../src/ReplicatedStorage/Shared/WorldField")
local SignText = require("../src/ReplicatedStorage/Shared/SignText")
local AccessModel = require("../src/ReplicatedStorage/Shared/UI/AccessModel")
local GuideModel = require("../src/ReplicatedStorage/Shared/UI/GuideModel")
local Hud = require("../src/ReplicatedStorage/Shared/UI/Hud")
local Tutorial = require("../src/ReplicatedStorage/Shared/UI/Tutorial")
local BattleModel = require("../src/ReplicatedStorage/Shared/UI/BattleModel")
local FreestyleModel = require("../src/ReplicatedStorage/Shared/UI/FreestyleModel")
local HudLayout = require("../src/ReplicatedStorage/Modules/Glisse/GlisseHudLayout")
local GlisseConfig = require("../src/ReplicatedStorage/Modules/Glisse/GlisseConfig")
local Access = require("../src/ServerScriptService/Progression/Access")
local SettingsCore = require("../src/ServerScriptService/PlayerSettings/SettingsCore")
local Registry = require("../tools/lib/track_registry")
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleUI"))
Locale.merge(require("../src/ReplicatedStorage/Config/LocaleWorld"))

local entries = require("../tools/lib/world_entries").build()
local C = Village.center
local tracks, byId = {}, {}
for _, t in ipairs(Registry.all()) do
	byId[t.id] = t
	if not t.devOnly then
		table.insert(tracks, t)
	end
end
local function trackOf(id: string)
	return byId[id]
end
local function src(path: string): string
	return fs.readFile("src/" .. path)
end
local function sixLanguages(key: string)
	local entry = Locale.Strings[key]
	H.ok(entry ~= nil, "clé " .. key)
	for _, lang in Locale.Languages do
		H.ok(type(entry[lang]) == "string" and entry[lang] ~= "", key .. " " .. lang)
	end
end

H.test("flèche d'un panneau : devant, droite, gauche, quel que soit le sens de lecture", function()
	H.eq(VillageKit.arrow({ 0, 0 }, 0, -10, { 0, -50 }), "↑")
	H.eq(VillageKit.arrow({ 0, 0 }, 0, -10, { 40, -10 }), "→") -- on regarde le nord : l'est est à droite
	H.eq(VillageKit.arrow({ 0, 0 }, 0, -10, { -40, -10 }), "←")
	H.eq(VillageKit.arrow({ 0, 0 }, 0, 10, { -40, 10 }), "→") -- on regarde le sud : l'ouest est à droite
end)

H.test("panneaux du village : clés en 6 langues, au sol, hors bâtiment, trois panneaux débutants et la bonne flèche de la télécabine", function()
	local arrows = {}
	for _, s in Village.signs do
		sixLanguages(s.key)
		if s.subKey then
			sixLanguages(s.subKey)
		end
		arrows[s.id] = VillageKit.arrow(s.from, s.dx, s.dz, s.to)
		local ground = WorldField.heightAt(entries, C.x + s.dx, C.z + s.dz) :: number
		H.ok(math.abs((s.y or C.y + 1) - ground) <= 1.5, ("%s : sol à %.1f"):format(s.id, ground))
		for _, b in VillageKit.layout(Village) do
			local x0, x1, z0, z1 = VillageKit.footprint(b)
			H.ok(not (s.dx > x0 - 3 and s.dx < x1 + 3 and s.dz > z0 - 3 and s.dz < z1 + 3), s.id .. " dans " .. b.id)
		end
	end
	H.eq(arrows.sign_gondola, "↑", "la télécabine est derrière le panneau, pas à droite")
	H.eq(arrows.sign_beginner_plaza, "←")
	H.eq(arrows.sign_beginner_south, "→")
	H.eq(arrows.sign_beginner_west, "↑")
	H.eq(arrows.sign_beginner_fork, "→")
	-- niveau écrit sur le panneau = niveau réellement exigé par le serveur
	local gondola = Lifts.get("telecabine_village")
	local level = AccessModel.liftMinLevel(P, gondola, nil)
	H.eq(level, Access.liftMinLevel({ Progression = P }, gondola, trackOf(gondola.gateTrack or "")))
	H.eq(SignText.resolve(Locale, "sign.level", "fr", "", nil, level), "Niveau " .. tostring(level))
	H.eq(SignText.resolve(Locale, "sign.level", "de", "", nil, 9), "Stufe 9")
end)

H.test("panneaux : clé posée sur les textes et tag lu par le traducteur (sous-titres et Salon VIP compris)", function()
	local vb = src("ServerScriptService/Village/VillageBuilder.luau")
	H.ok(vb:find("def.key, prefix, def.subKey, level", 1, true), "clés du texte et du sous-titre")
	H.ok(vb:find('AddTag(m, "LocalizedSign")', 1, true) and vb:find('AddTag(sign, "LocalizedSign")', 1, true), "tags")
	H.ok(vb:find('"sign.vipReserved",%s*nil,%s*"map.poi.vip.name"'), "panneau VIP")
	local vip = src("ServerScriptService/Village/VipLounge.server.luau")
	H.ok(vip:find('"LocalizedPrompt"', 1, true) and vip:find('"ObjectKey", "map.poi.vip.name"', 1, true), "invite VIP")
	H.ok(src("StarterPlayer/StarterPlayerScripts/World/SignLocalizer.client.luau"):find('"LocalizedPrompt"', 1, true), "traducteur des invites")
end)

H.test("chemin du débutant : du point d'apparition au pied du tapis, hors bâtiment, pas de mur (≤ 40° sur 4 studs)", function()
	local pts = Village.beginnerRoute.points
	local lift = Lifts.get(Village.beginnerRoute.liftId)
	H.eq(lift.license, nil, "tapis sans niveau requis")
	H.ok(math.abs(pts[1][1] - (C.x + Village.spawn.dx)) < 1 and math.abs(pts[1][2] - (C.z + Village.spawn.dz)) < 1, "part de l'apparition")
	local last = pts[#pts]
	H.ok(math.sqrt((last[1] - lift.bottom.x) ^ 2 + (last[2] - lift.bottom.z) ^ 2) <= 10, "arrive au tapis")
	local worst, where = 0, ""
	for i = 2, #pts do
		local a, b = pts[i - 1], pts[i]
		local length = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
		local prev = nil
		for s = 0, length, 4 do
			local x, z = a[1] + (b[1] - a[1]) * s / length, a[2] + (b[2] - a[2]) * s / length
			local h = WorldField.heightAt(entries, x, z) :: number
			if prev and math.abs(h - prev) / 4 > worst then
				worst, where = math.abs(h - prev) / 4, ("%.0f,%.0f"):format(x, z)
			end
			prev = h
			for _, bl in VillageKit.layout(Village) do
				local x0, x1, z0, z1 = VillageKit.footprint(bl)
				local dx, dz = x - C.x, z - C.z
				H.ok(not (dx > x0 - 2 and dx < x1 + 2 and dz > z0 - 2 and dz < z1 + 2), "traverse " .. bl.id)
			end
		end
	end
	print(("  chemin : %.0f studs, pente max %.0f° en %s"):format(GuideModel.new(pts).total, math.deg(math.atan(worst)), where))
	-- la bordure de la Veillée est ouverte par le sentier (World.paths, `open`) : plus de talus de 39° (détail : tests/acces_pied.luau)
	H.ok(worst <= math.tan(math.rad(15)), "pente " .. worst)
end)

H.test("haut du tapis : la piste du Petit Pas est joignable à pied (plus de mur de 9 studs : au plus le talus latéral de 3 studs)", function()
	local World = require("../src/ReplicatedStorage/Config/World")
	local access = nil
	for _, path in World.paths do
		if path.id == "sentier_petitpas_haut" then
			access = path
		end
	end
	H.ok(access ~= nil and access.ground == true and access.open == true, "accès haut")
	local top, start = Lifts.get("tapis_petitpas").top, trackOf("verte_petitpas").trace[2]
	local pts = { top }
	for _, p in access.points do
		table.insert(pts, p)
	end
	table.insert(pts, start)
	for i = 2, #pts do
		local a, b = pts[i - 1], pts[i]
		local length = math.sqrt((b.x - a.x) ^ 2 + (b.z - a.z) ^ 2)
		local prev = nil
		for s = 0, length, 4 do
			local x, z = a.x + (b.x - a.x) * s / length, a.z + (b.z - a.z) * s / length
			local h = WorldField.heightAt(entries, x, z) :: number
			H.ok(prev == nil or (h - prev) / 4 <= math.tan(math.rad(20)), ("montée en %.0f,%.0f"):format(x, z)) -- hors sentier : bordure de 3 studs
			prev = h
		end
	end
	-- piétons jusqu'au bord du damé : les boîtes sans glisse des sentiers couvrent chaque segment
	for _, box in VillageKit.pathBoxes(access) do
		H.ok(box.length > box.span and box.width >= access.halfWidth * 2)
	end
end)

H.test("repère : vise un point plus loin sur le chemin, distance décroissante, jamais derrière le joueur", function()
	local route = GuideModel.new(Village.beginnerRoute.points)
	local x, z, d = GuideModel.target(route, 3200, 3650)
	H.ok(math.abs(d - route.total) < 1, "distance totale au départ")
	local before = d
	local px, pz = 3200, 3650
	for _ = 1, 400 do -- marche vers la cible par pas de 4 studs
		x, z, d = GuideModel.target(route, px, pz)
		if d < 6 then
			break
		end
		H.ok(d <= before + 1, "la distance ne remonte pas")
		before = d
		local len = math.max(1e-6, math.sqrt((x - px) ^ 2 + (z - pz) ^ 2))
		px += (x - px) / len * math.min(4, len)
		pz += (z - pz) / len * math.min(4, len)
	end
	H.ok(d < 6, "le tapis est atteint en suivant la flèche : " .. d)
	-- loin du chemin : on y revient d'abord
	local _, _, far = GuideModel.target(route, 3400, 3500)
	H.ok(far > route.total, "écart au chemin compté")
end)

H.test("repère : visible au tutoriel ou sans descente finie ; masqué à l'embarquement, en remontée, occupé, profil inconnu", function()
	local function wanted(c)
		local base = { descents = 0, guideStep = false, boarded = false, liftIdle = true, busy = false }
		for k, v in c do
			(base :: any)[k] = v
		end
		return GuideModel.wanted(base)
	end
	H.eq(wanted({}), true)
	H.eq(wanted({ descents = 1 }), false)
	H.eq(GuideModel.wanted({ descents = nil, guideStep = false, boarded = false, liftIdle = true, busy = false }), false)
	H.eq(wanted({ descents = 12, guideStep = true }), true)
	for _, c in { { boarded = true }, { liftIdle = false }, { busy = true } } do
		H.eq(wanted(c), false)
	end
end)

H.test("boussole : point de contrôle en course, repère en jeu libre seulement", function()
	local s = Hud.new(UI.Hud)
	Hud.setGuide(s, 10, 20, 100)
	local target, isGuide = Hud.compassTarget(s)
	H.ok(isGuide and target.x == 10)
	H.eq(Hud.checkpointMeters(UI.Hud, target), 30) -- 100 studs = 28 m, arrondi à 5 m
	Hud.setMode(s, "race")
	H.eq((Hud.compassTarget(s)), nil)
	Hud.setCheckpoint(s, 1, 3, 10)
	Hud.setCompassTarget(s, 1, 2)
	target, isGuide = Hud.compassTarget(s)
	H.ok(not isGuide and target.x == 1)
	Hud.setGuide(s, 0 / 0, 1, 1)
	H.eq(s.guide, nil)
end)

H.test("descentes : profil (compteur, succès, records), résultats finis ou non", function()
	H.eq(GuideModel.descents(nil), 0)
	H.eq(GuideModel.descents({ firstDescents = 2 }), 2)
	H.eq(GuideModel.descents({ firstDescents = 5, ach = { progress = { descents_50 = 12 } } }), 12)
	H.eq(GuideModel.descents({ ach = { done = { descents_50 = true } } }), 50)
	H.eq(GuideModel.descents({ bests = { ["descent:verte_petitpas"] = 12, ["race:x"] = 3 } }), 1)
	H.eq(GuideModel.descents({ firstDescents = 0 / 0, ach = "x", bests = 3 }), 0)
	H.eq(GuideModel.finished({ kind = "descent", rewarded = true }, 265), true)
	H.eq(GuideModel.finished({ kind = "descent", counted = true }, 265), true)
	H.eq(GuideModel.finished({ kind = "descent", reason = "too_short", recap = { distance = 30 } }, 265), false, "glissade de 30 studs")
	H.eq(GuideModel.finished({ kind = "descent", reason = "too_short", recap = { distance = 260 } }, 265), true)
	H.eq(GuideModel.finished({ kind = "poi", rewarded = true }, 265), false)
	H.eq(GuideModel.finished({ kind = "descent", reason = "cooldown" }, nil), false)
end)

local services = { equipment = true, competitions = true, missions = true }
local function started(saved)
	local t = Tutorial.new(UI.Tutorial, services, saved)
	if not saved then
		t:start()
	end
	return t
end

H.test("tutoriel : ordre village, discipline, Petit Pas, tapis, accélérer, tourner, freiner, finir, puis le reste", function()
	local ids = {}
	for i, s in UI.Tutorial.Steps do
		ids[i] = s.id
		H.ok(s.action == nil or (s.fallbackAfter or 0) > 0, s.id .. " bloquant")
	end
	H.eq(table.concat(ids, " ", 1, 8), "village discipline go_lift ride_lift accelerate turn brake finish_run")
	for key, entry in Locale.Strings do
		if string.sub(key, 1, 8) == "ui.tuto." then
			for lang, text in entry do
				for _, word in { "piste d'essai", "test slope", "pista de prueba", "Testpiste", "pista de teste", "pista di prova" } do
					H.ok(not string.find(text, word, 1, true), key .. " " .. lang)
				end
			end
		end
	end
end)

H.test("tutoriel : le joueur en avance n'est jamais bloqué (tapis pris tout de suite, piste finie sans freiner)", function()
	local t = started()
	H.ok(t:notify("board_lift"))
	H.eq(t:step().id, "accelerate", "les étapes du village sont franchies")
	H.ok(not t:notify("board_lift"))
	H.ok(t:notify("finish_run"))
	for _ = 1, 80 do -- leçons pas encore affichées : 2,5 s chacune, puis elles passent seules (tests/premiers_pas.luau)
		t:tick(0.1)
	end
	H.eq(t:step().id, "jump", "une descente finie valide accélérer, tourner, freiner et finir")
	local direct = started()
	direct:advance()
	H.ok(direct:notify("start_run"), "départ sans tapis (Aller au départ)")
	H.eq(direct:step().id, "accelerate")
end)

H.test("tutoriel sauvegardé à une ancienne étape : reprise jouable, aucun refus du serveur, « done » atteint (prime intacte)", function()
	local max = #UI.Tutorial.Steps
	H.eq(max, 12, "même nombre d'étapes : les index sauvegardés restent valides")
	for index = 1, max do
		local server = { status = "active", index = index }
		local t = Tutorial.new(UI.Tutorial, services, server)
		H.eq(t.status, "active")
		if index >= 4 and index <= 8 then
			H.eq(t:step().id, "go_lift", "reprise au village, étape " .. index)
		else
			H.eq(t.index, index)
		end
		local refused = 0
		t.onChange = function(me)
			local s = me:serialize()
			local nextState = SettingsCore.advanceTutorial(server, s.status, s.index, max)
			if nextState then
				server = nextState
			else
				refused += 1
			end
		end
		for _ = 1, 30 do
			t:advance()
		end
		H.eq(refused, 0, "étape " .. index)
		H.eq(server.status, "done", "étape " .. index)
	end
	for _, bad in { 0 / 0, math.huge, -5, 999 } do
		local t = Tutorial.new(UI.Tutorial, services, { status = "active", index = bad })
		H.ok(t.index >= 1 and t.index <= max and t:step() ~= nil, "index absurde " .. tostring(bad))
	end
end)

H.test("tutoriel passé en cours : le serveur l'accepte même après une reprise en arrière", function()
	local t = Tutorial.new(UI.Tutorial, services, { status = "active", index = 6 })
	t:skip()
	local s = t:serialize()
	H.eq(s.status, "skipped")
	H.ok(SettingsCore.advanceTutorial({ status = "active", index = 6 }, s.status, s.index, 12) ~= nil)
end)

H.test("manette : B n'est pas liée au tutoriel, A par la sélection, Select passe ; accélérer exige les skis", function()
	local view = src("StarterPlayer/StarterPlayerScripts/UIController/TutorialView.luau")
	H.ok(not view:find("ButtonB", 1, true), "B ne passe jamais le tutoriel (passer est définitif)")
	H.ok(view:find("GuiService.SelectedObject = primary", 1, true) and view:find("ButtonSelect", 1, true))
	local ctrl = src("StarterPlayer/StarterPlayerScripts/UIController/init.luau")
	H.ok(ctrl:find('GetAttribute("Ski_Riding") == true and measuredSpeed()', 1, true), "la marche ne compte pas")
	for _, key in { "ui.tuto.select_pad.hint", "ui.tuto.next_pad.hint" } do
		sixLanguages(key)
	end
	H.eq(Locale.Strings["ui.input.touch_brake.label"].fr, "Joystick vers le bas")
end)

H.test("aide des touches : au-dessus de la carte de vitesse officielle, sans chevauchement", function()
	for _, size in { { 1280, 720 }, { 1920, 1080 }, { 1024, 600 } } do
		local w, h = size[1], size[2]
		for _, bottom in { 54, 90, 144 } do
			local L = HudLayout.compute(GlisseConfig, w, h, 124, { touch = false, help = true, bottomInset = bottom })
			H.ok(L.help.y + L.help.h <= h - bottom, "aide sur la vitesse")
			H.ok(HudLayout.inside(L.help, w, h) and not HudLayout.overlaps(L.help, L.info) and not HudLayout.overlaps(L.help, L.score) and not HudLayout.overlaps(L.help, L.toast), "chevauchement")
		end
	end
	H.ok(UI.HelpDescents == 3)
end)

H.test("niveaux affichés = niveaux du serveur, pour chaque piste et chaque remontée", function()
	for _, t in Registry.all() do
		local req = Access.requirements({ Progression = P }, t)
		H.eq(AccessModel.trackMinLevel(P, t), req and req.minLevel, t.id)
	end
	for _, l in Lifts.list(true) do
		local gate = if l.gateTrack then trackOf(l.gateTrack) else nil
		H.eq(AccessModel.liftMinLevel(P, l, gate), Access.liftMinLevel({ Progression = P }, l, gate), l.id)
	end
	H.eq(AccessModel.trackMinLevel(P, nil), nil)
	H.eq(AccessModel.trackMinLevel(P, { difficulty = "violet" }), nil)
end)

H.test("écran Jouer : pistes accessibles d'abord, niveau croissant, aucune piste perdue", function()
	for _, level in { 1, 5, 12, 60 } do
		local list = AccessModel.sortTracks(P, tracks, level)
		H.eq(#list, #tracks)
		local seenLocked, last = false, 0
		for _, e in list do
			H.ok(e.minLevel >= last, "tri par niveau")
			last = e.minLevel
			H.ok(not (seenLocked and not e.locked), "piste ouverte après une piste verrouillée")
			seenLocked = seenLocked or e.locked
			H.eq(e.locked, not Access.check({ Progression = P }, level, e.track), e.track.id .. " niveau " .. level)
		end
	end
	H.eq(AccessModel.sortTracks(P, tracks, 1)[1].locked, false)
	for mode, rules in Competitions.Battle.ModeRules do
		H.ok(rules.minPlayers >= 2, mode)
	end
end)

H.test("attente : compteur { count, min } lu s'il existe, ignoré sinon ; sortie de file acceptée", function()
	for _, normalize in { BattleModel.normalize, FreestyleModel.normalizeState } do
		local phase = if normalize == BattleModel.normalize then "queued" else "lobby"
		local v = normalize({ phase = phase, waiting = { count = 1, min = 3 } })
		H.ok(v.waiting.count == 1 and v.waiting.min == 3)
		for _, bad in { false, "x", {}, { count = 1 }, { count = 0 / 0, min = 3 }, { count = 1, min = 0 } } do
			H.eq(normalize({ phase = phase, waiting = bad }).waiting, nil)
		end
		H.eq(normalize({ phase = phase }).waiting, nil)
		H.eq(normalize({ phase = "left", reason = "not_enough_players" }).phase, "left")
	end
end)

H.test("menu Jouer : fermé seulement à l'acceptation du serveur ; refus avec le niveau", function()
	local ctrl = src("StarterPlayer/StarterPlayerScripts/UIController/init.luau")
	for _, kind in { "race", "battle", "freestyle" } do
		H.ok(ctrl:find('joinAccepted("' .. kind .. '")', 1, true), kind)
	end
	local render = ctrl:match("renderers%.play = function.-\n\tend\n")
	H.ok(render and not render:find("menu:close()", 1, true), "aucune fermeture à l'envoi")
	H.ok(ctrl:find('"LiftDeniedMinLevel"', 1, true) and ctrl:find('"race.error.track_locked"', 1, true))
	sixLanguages("ui.level_required.label")
end)

H.test("prochain déblocage : remontée d'abord, XP manquante exacte, rien au dernier niveau", function()
	local all = Lifts.list(false)
	local goal = AccessModel.nextUnlock(P, all, tracks, trackOf, 0)
	H.ok(goal ~= nil and goal.liftType ~= nil, "une remontée au premier déblocage")
	H.eq(goal.xp, P.totalXpForLevel(goal.level))
	H.eq(goal.level, AccessModel.liftMinLevel(P, Lifts.get("telecabine_village"), nil))
	sixLanguages(goal.nameKey)
	local near = AccessModel.nextUnlock(P, all, tracks, trackOf, P.totalXpForLevel(goal.level) - 1)
	H.eq(near.xp, 1)
	local after = AccessModel.nextUnlock(P, all, tracks, trackOf, P.totalXpForLevel(goal.level))
	H.ok(after.level > goal.level)
	H.eq(AccessModel.nextUnlock(P, all, tracks, trackOf, P.totalXpForLevel(P.Levels.max)), nil)
end)

H.finish("onboarding")
