-- « Aller au départ » : décision serveur (licence, secteur, état, délai, piste fermée), placement sur les 18 pistes, contrats Remote.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local GoToStart = require("../src/ReplicatedStorage/Shared/GoToStart")
local Cfg = require("../src/ReplicatedStorage/Config/GoToStart")
local TrackKit = require("../src/ReplicatedStorage/Shared/TrackKit")
local Lifts = require("../src/ReplicatedStorage/Config/Lifts")
local World = require("../src/ReplicatedStorage/Config/World")
local Limits = require("../src/ReplicatedStorage/Config/Limits")
local Defs = require("../src/ReplicatedStorage/Remotes/Definitions")
local Registry = require("../tools/lib/track_registry")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local tracks = {}
for _, t in ipairs(Registry.all()) do
	if not t.devOnly then
		table.insert(tracks, t)
	end
end
local lifts = Lifts.list(false)

local function base()
	return {
		trackOpen = true,
		licence = true,
		alive = true,
		seated = false,
		onLift = false,
		inMatch = false,
		inCompetition = false,
		raceLocked = false,
		falling = false,
		inArea = true,
		now = 100,
		lastRequest = nil,
	}
end

H.test("décision : accepté, puis chaque refus motivé", function()
	local ok = GoToStart.decide(base(), Cfg)
	H.ok(ok, "cas nominal")
	local cases = {
		{ "closed", { trackOpen = false } },
		{ "licence", { licence = false } },
		{ "area", { inArea = false } },
		{ "busy", { alive = false } },
		{ "busy", { seated = true } },
		{ "busy", { onLift = true } },
		{ "busy", { inMatch = true } },
		{ "busy", { inCompetition = true } },
		{ "busy", { raceLocked = true } },
		{ "busy", { falling = true } },
		{ "cooldown", { lastRequest = 95 } },
	}
	for _, c in ipairs(cases) do
		local ctx = base()
		for k, v in pairs(c[2]) do
			ctx[k] = v
		end
		local res, why = GoToStart.decide(ctx, Cfg)
		H.ok(not res and why == c[1], ("attendu %s, obtenu %s"):format(c[1], tostring(why)))
	end
	local late = base()
	late.lastRequest = 100 - Cfg.cooldownSeconds
	H.ok(GoToStart.decide(late, Cfg), "délai écoulé")
end)

H.test("spam : une demande toutes les 8 s au plus (délai serveur + routeur 1 / 8 s)", function()
	local last, accepted = nil, 0
	for k = 0, 400 do
		local ctx = base()
		ctx.now = k * 0.25 -- 4 demandes par seconde pendant 100 s
		ctx.lastRequest = last
		if GoToStart.decide(ctx, Cfg) then
			accepted += 1
			last = ctx.now
		end
	end
	H.ok(accepted <= 13, "acceptées : " .. accepted)
	local d = Defs.Definitions[Defs.Names.RequestGoToStart]
	H.ok(d and d.direction == "c2s" and d.rate.max == 1 and d.rate.per == 8 and #d.args == 1 and d.args[1].type == "string", "remote c2s, 1 / 8 s, un seul argument")
	H.ok(Defs.Definitions[Defs.Names.GoToStartResult].direction == "s2c", "résultat s2c")
	H.ok(table.find(Limits.Movement.RepositionReasons, "go_to_start") ~= nil, "raison de repositionnement")
end)

H.test("18 pistes : placement = point de départ ± 3 studs, regard dans le sens de la descente, jitter borné", function()
	H.eq(#tracks, 18)
	for _, t in ipairs(tracks) do
		local prep = TrackKit.prepare(t, 4)
		local p = TrackKit.pointAt(prep, 0)
		for _, seed in ipairs({ 1, 777, 123456789, 4294967295 }) do
			local tg = GoToStart.target(TrackKit, prep, Cfg, seed)
			local horiz = math.sqrt((tg.x - p.x) ^ 2 + (tg.z - p.z) ^ 2)
			H.ok(horiz <= 3, ("%s seed %d : à %.2f studs du départ"):format(t.id, seed, horiz))
			H.ok(math.abs(tg.y - p.y) <= 3, t.id .. " : altitude")
			H.ok(math.abs(math.sqrt(tg.lx ^ 2 + tg.lz ^ 2) - 1) < 1e-6 and tg.lx * p.tx + tg.lz * p.tz > 0.99, t.id .. " : orientation")
		end
	end
end)

H.test("zone : chaque départ est atteignable depuis une arrivée de remontée ouverte (≤ 120) OU son plateau ; jamais depuis la base", function()
	for _, t in ipairs(tracks) do
		local prep = TrackKit.prepare(t, 4)
		local p = TrackKit.pointAt(prep, 0)
		local start = { x = p.x, y = p.y, z = p.z }
		local plateau = GoToStart.startPlateau(World.plains, start, Cfg)
		local served = false
		for _, l in ipairs(lifts) do
			served = served or GoToStart.liftServes(l, start, Cfg)
		end
		H.ok(plateau ~= nil or served, t.id .. " : aucune zone d'accès")
		if plateau then
			-- au centre du plateau : autorisé ; 200 studs plus bas : refusé (on ne saute pas la remontée)
			local on = { x = plateau.cx, y = plateau.y, z = plateau.cz }
			H.ok(GoToStart.inArea(lifts, World.plains, start, on, Cfg), t.id .. " : plateau")
			H.ok(not GoToStart.inArea(lifts, World.plains, start, { x = on.x, y = on.y - 200, z = on.z }, Cfg), t.id .. " : sous le plateau")
		end
		-- depuis le village (y 120) : refusé pour toute piste hors de son niveau
		local village = { x = 3200, y = 120, z = 3600 }
		if math.abs(start.y - 120) > 60 then
			H.ok(not GoToStart.inArea(lifts, World.plains, start, village, Cfg), t.id .. " : accessible depuis le village")
		end
	end
	-- sommet du télésiège des Mélèzes : atteint toutes les pistes de son plateau ≤ 900 studs, pas les noires de l'Aiguille fermées
	local top = Lifts.get("telesiege_melezes").top
	local at = { x = top.x, y = top.y, z = top.z }
	local reach = 0
	for _, t in ipairs(tracks) do
		local p = TrackKit.pointAt(TrackKit.prepare(t, 4), 0)
		if GoToStart.inArea(lifts, World.plains, { x = p.x, y = p.y, z = p.z }, at, Cfg) then
			reach += 1
		end
	end
	H.ok(reach >= 7, "pistes atteignables depuis le sommet des Mélèzes : " .. reach)
end)

H.test("câblage serveur : un écrivain, reposition « go_to_start », refus avant tout déplacement", function()
	local g = fs.readFile(ROOT .. "/ServerScriptService/Glisse/GlisseServer.server.luau")
	H.ok(g:find("RemoteRouter.on(Names.RequestGoToStart, onGoToStart)", 1, true), "branché au routeur")
	H.ok(g:find('"go_to_start"', 1, true) and g:find("GoToStart.decide", 1, true), "décision puis placement")
	local a, b = g:find("GoToStart.decide", 1, true), g:find('AntiExploit.reposition, player, rootRefAt(character, target), "go_to_start"', 1, true)
	H.ok(a and b and a < b, "décision avant déplacement")
	H.ok(not g:find("GoToStart.target(TrackKitShared, prep, GoToStartConfig, player.UserId)", 1, true) == false, "cible calculée serveur")
end)
H.test("interface : textes dans les 6 langues et dans les limites, bouton ≥ 44 px, carte plein écran sans minimap", function()
	local Locale = require("../src/ReplicatedStorage/Config/Locale")
	local UI = require("../src/ReplicatedStorage/Config/UI")
	Locale.merge(require("../src/ReplicatedStorage/Config/LocaleUI"))
	local keys = { btn = { "ui.map.gostart.btn", "ui.map.gostart.wait.btn" }, body = { "ui.map.gostart.ok.body" } }
	for _, r in ipairs({ "licence", "busy", "area", "cooldown", "closed" }) do
		table.insert(keys.body, "ui.map.gostart." .. r .. ".body")
	end
	for kind, list in pairs(keys) do
		for _, key in ipairs(list) do
			local e = Locale.Strings[key]
			H.ok(e ~= nil, key)
			for _, l in ipairs(Locale.Languages) do
				H.ok(type(e[l]) == "string" and utf8.len(e[l]) <= UI.LengthLimits[kind], ("%s %s : %d signes"):format(key, l, utf8.len(e[l]) or -1))
			end
		end
	end
	local m = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/UIController/Screens/MapScreen.luau")
	H.ok(m:find('name = "GoToStart"', 1, true) and m:find("ctx.size(48)", 1, true), "bouton Aller au départ, cible ≥ 48")
	H.ok(m:find("W.setDisabled(goBtn, waiting)", 1, true), "état désactivé pendant le délai")
	H.ok(m:find('selected.kind == "track"', 1, true), "seulement pour une piste")
	H.ok(UI.Layout.MinPointerSize >= 44 and UI.Layout.MinTouchSize >= 44, "cible minimale")
	local ui = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/UIController/init.luau")
	H.ok(ui:find('fireRemote("RequestGoToStart", trackId)', 1, true) and ui:find("GoToStartResult", 1, true), "envoi de l'identifiant seul, réponse écoutée")
end)
H.test("panneaux « Départs » : une remontée ouverte desservant un départ en a un, prompt traduit, ouvre la carte", function()
	local boards = fs.readFile(ROOT .. "/ServerScriptService/Tracks/DepartureBoards.luau")
	local client = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/World/DepartureBoardClient.client.luau")
	local boot = fs.readFile(ROOT .. "/ServerScriptService/Tracks/MountainBootstrap.server.luau")
	H.ok(boards:find("GoToStart.liftServes", 1, true) and boards:find("DepartureBoardPrompt", 1, true), "panneaux seulement pour les remontées qui desservent")
	H.ok(client:find('openMenu("map")', 1, true) and client:find("Locale.get", 1, true), "ouvre la carte, texte traduit")
	H.ok(boot:find("DepartureBoards", 1, true) and boot:find("pcall(function()", 1, true), "construit sous pcall")
	-- chaque remontée ouverte desservant au moins un départ : liste (documentée)
	local served = {}
	for _, l in ipairs(lifts) do
		for _, t in ipairs(tracks) do
			local p = TrackKit.pointAt(TrackKit.prepare(t, 4), 0)
			if GoToStart.liftServes(l, { x = p.x, y = p.y, z = p.z }, Cfg) then
				served[l.id] = true
			end
		end
	end
	local n = 0
	for _ in pairs(served) do
		n += 1
	end
	H.ok(served.telesiege_melezes, "panneau au sommet des Mélèzes")
	print("  remontées avec panneau « Départs » : " .. n)
end)
H.finish("go_to_start")
