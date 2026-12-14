--!nocheck
-- Audit d'integration v100 (fusion des 7 lots de retours v98 : animaux, menus, missions, camera 40 deg, modeles V6,
-- bateau/enclos V6, zoo par variantes). Verifie les INTERACTIONS entre lots (chaque lot a deja ses propres tests) :
--   1. camera 40 deg / FOV 38 x faune d'ambiance : apparition et retrait hors du sol visible (CameraRig.rig) ;
--   2. colere x retombee de projection : jamais remis en selle sur un contact (AngerProfiles.safeLanding + serveur) ;
--   3. RenderDiag x camera reculee : pieces « proches » comptees autour du cavalier (plus de faux GREY:NO_TRACK) ;
--   4. missions x apparition tardive des especes : chaque cible « especes en une course » tient dans les especes
--      presentes a la distance demandee par la quotidienne de distance du meme palier ;
--   5. sauvegarde v98 (missions de generation 1 en cours) : chargeable, progression et reclamations conservees ;
--   6. menus : tous les panneaux (HudLayout.panel des 5 ecrans, ReviveView) dans l'ecran sur 4 tailles + barre Roblox ;
--   7. Remotes : chaque remote client -> serveur a un gestionnaire, chaque action envoyee par le serveur a un
--      gestionnaire client ; requires morts retires ; regles de base (Robux inchanges, DIAGNOSTICS).
local fs = require("@lune/fs")
local process = require("@lune/process")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")
local FaunaPlan = require("../src/ReplicatedStorage/WildRush/FaunaPlan")
local AngerProfiles = require("../src/ReplicatedStorage/WildRush/AngerProfiles")
local MissionCycle = require("../src/ReplicatedStorage/WildRush/MissionCycle")
local MissionBoard = require("../src/ReplicatedStorage/WildRush/MissionBoard")
local SpawnProgression = require("../src/ReplicatedStorage/WildRush/SpawnProgression")
local IslandProgress = require("../src/ReplicatedStorage/WildRush/IslandProgress")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local ReviveView = require("../src/ReplicatedStorage/WildRush/ReviveView")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function src(path)
	return fs.readFile("src/" .. path)
end

-- 1. FAUNE D'AMBIANCE HORS CHAMP ------------------------------------------------------------------------------------
do
	local maxAhead, maxBehind = 0, 0
	for _, s in ipairs({ { 360, 640 }, { 390, 844 }, { 360, 800 }, { 1080, 2400 }, { 844, 390 }, { 1920, 1080 } }) do
		local r = CameraRig.rig(s[1], s[2])
		maxAhead = math.max(maxAhead, r.SeeAhead)
		maxBehind = math.max(maxBehind, r.SeeBehind)
	end
	print(string.format("  sol visible maxi : %.0f devant, %.0f derriere", maxAhead, maxBehind))
	check("troupeaux d'ambiance : apparition au-dela du sol visible devant", FaunaPlan.SpawnAhead > maxAhead + 10)
	check("troupeaux d'ambiance : retrait au-dela du sol visible derriere", FaunaPlan.DespawnBehind > maxBehind + 10)
	check(
		"oiseaux poses : fenetre d'apparition hors champ",
		FaunaPlan.BirdNear > maxAhead + 10 and FaunaPlan.BirdFar > FaunaPlan.BirdNear
	)
	check(
		"oiseaux : fenetre plus large qu'un balayage a vitesse max (0,5 s x 130 studs/s)",
		FaunaPlan.BirdFar - FaunaPlan.BirdNear >= 0.5 * 130
	)
	check("birdWindow : termitiere dans la fenetre", FaunaPlan.birdWindow(-300, 0))
	check("birdWindow : termitiere visible (60 devant) refusee", not FaunaPlan.birdWindow(-60, 0))
	check("troupeau trop loin devant : retire (place liberee)", FaunaPlan.expired(-1000, 0))
	check("troupeau juste apparu : garde", not FaunaPlan.expired(-FaunaPlan.SpawnAhead - 30, 0))
	local plan = FaunaPlan.herd(7, 0, 0)
	check("troupeau : apparait hors champ", plan ~= nil and -plan.Z > maxAhead)
	local fauna = src("StarterPlayer/StarterPlayerScripts/AmbientFauna.lua")
	check(
		"AmbientFauna : oiseaux places par FaunaPlan.birdWindow (plus de 20-90 studs en dur)",
		fauna:find("FaunaPlan.birdWindow", 1, true) ~= nil and fauna:find("rz - 90", 1, true) == nil
	)
end

-- 2. COLERE : RETOMBEE APRES PROJECTION -----------------------------------------------------------------------------
do
	local blocked = { [0] = true, [-1] = true, [1] = true }
	local function hits(x)
		return blocked[math.floor(x + 0.5)] == true
	end
	check("safeLanding : position libre gardee", AngerProfiles.safeLanding(5, hits, 23, 1, 12) == 5)
	local x = AngerProfiles.safeLanding(0, hits, 23, 1, 12)
	check("safeLanding : couloir libre le plus proche", x == -2 or x == 2)
	check("safeLanding : jamais hors de la plaine", AngerProfiles.safeLanding(23, function(v)
		return v >= 20
	end, 23, 1, 12) == 19)
	check("safeLanding : rien de libre -> nil (l'appelant ecarte le contact)", AngerProfiles.safeLanding(0, function()
		return true
	end, 23, 1, 12) == nil)
	check("safeLanding : entree invalide", AngerProfiles.safeLanding(0 / 0, hits, 23) == nil)
	local server = src("ServerScriptService/WildRushServer.server.lua")
	local block = server:match("local thrown = run.Flight ~= nil and run.Flight.Thrown(.-)\n\t\telse\n") or ""
	check("serveur : retombee de projection -> safeLanding", block:find("AngerProfiles.safeLanding", 1, true) ~= nil)
	check(
		"serveur : sinon les contacts sont ecartes (obstacle cache, animal retire)",
		block:find("HideObstacle", 1, true) ~= nil and block:find("TakeAnimal", 1, true) ~= nil
	)
end

-- 3. RENDERDIAG x CAMERA RECULEE ------------------------------------------------------------------------------------
do
	local diag = src("StarterPlayer/StarterPlayerScripts/RenderDiag.lua")
	check(
		"RenderDiag : pieces proches comptees autour du cavalier (camera a ~250 studs)",
		diag:find("local center = root and root.Position or cf.Position", 1, true) ~= nil
			and diag:find("(d.Position - center).Magnitude", 1, true) ~= nil
	)
	local r = CameraRig.rig(390, 844)
	check("RenderDiag.Near < distance camera-cavalier en portrait (d'ou le comptage au cavalier)", r.Distance > 120)
end

-- 4. MISSIONS x APPARITION DES ESPECES ------------------------------------------------------------------------------
do
	local function def(id)
		for _, d in ipairs(MissionCycle.DailyDefs) do
			if d.id == id then
				return d
			end
		end
		for _, d in ipairs(MissionCycle.WeeklyDefs) do
			if d.id == id then
				return d
			end
		end
	end
	local okRun, okWeek, okCap = true, true, true
	for rank, island in ipairs(Islands.Order) do
		for level = 1, 5 do
			local t = MissionCycle.tierOf(rank, level)
			local dist = MissionCycle.scaled(def("d_run_distance"), t)
			local atDist, all = 0, 0
			for name in pairs(SpawnProgression.Table) do
				if IslandProgress.islandOfSpecies(name) == island then
					if SpawnProgression.available(name, dist, level) then
						atDist += 1
					end
					if SpawnProgression.discoverable(name, level) then
						all += 1
					end
				end
			end
			local dRun = def("d_run_species")
			if (dRun.minTier or 1) <= t and MissionCycle.scaled(dRun, t) > atDist then
				okRun = false
				print(string.format("  %s niv %d : %d especes a %d m", island, level, atDist, dist))
			end
			if MissionCycle.scaled(def("w_species"), t) > all then
				okWeek = false
			end
			-- « Capturer N animaux » : compte aussi les captures d'especes deja possedees (captureconnue.luau) : il suffit
			-- qu'une espece soit presente ; au palier 1 (Buffle seul au depart, Zebre a 250 m) la cible reste modeste
			if t == 1 and MissionCycle.scaled(def("d_capture"), t) > 3 then
				okCap = false
			end
		end
	end
	check("especes en une course : cible <= especes presentes a la distance de la quotidienne du palier", okRun)
	check("especes de la semaine : cible <= especes de l'ile ouvertes au niveau", okWeek)
	check("captures du jour au palier 1 : atteignables avec Buffle et Zebre", okCap)
	local server = src("ServerScriptService/WildRushServer.server.lua")
	local commit = server:match("local function commitCapture%(run, taming%)(.-)\nend\n") or ""
	check(
		"serveur : Progress.onCapture appele pour TOUTE capture (connue ou non)",
		commit:find("Progress.onCapture(player, name, animal, variant, knownVariant)", 1, true) ~= nil
			and commit:find("if not knownVariant then\n\t\t\tProgress.onCapture", 1, true) == nil
	)
end

-- 5. SAUVEGARDE v98 : missions de generation 1 en cours -------------------------------------------------------------
do
	local now = 1765700000 -- 2025-12-14 (horloge fixe)
	local day = MissionCycle.dayKey(now)
	local legacy = MissionCycle.legacyDailyIds(day)
	local saved = MissionCycle.toSaved(MissionCycle.newState(now, 1))
	saved.dGen, saved.dTier, saved.wGen, saved.wTier = nil, nil, nil, nil -- forme ecrite par la v98 (avant la refonte S4)
	saved.dProgress = { [legacy[1]] = 2 }
	saved.dClaimed = {}
	local v98 = Profile.default()
	v98.Coins = 1234
	v98.Discovered = { "Buffalo", "Zebra" }
	v98.Variants = { "Buffalo_Base", "Zebra_Base" }
	v98.Missions = { version = 1, progress = {}, claimed = {}, cycle = saved }
	local ok, p = pcall(Profile.sanitize, v98)
	check("v98 : sanitize sans erreur", ok and type(p) == "table")
	if ok then
		check("v98 : pieces et collection conservees", p.Coins == 1234 and #p.Variants == 2)
		local okB, board = pcall(MissionBoard.fromSaved, p.Missions, now + 60, 1)
		check("v98 : missions chargees", okB and board ~= nil)
		if okB then
			check("v98 : jour en cours garde sa generation 1", board.cycle.d.gen == 1)
			check(
				"v98 : progression de la quotidienne en cours conservee",
				(board.cycle.d.progress[legacy[1]] or 0) == 2
			)
			local again = MissionBoard.toSaved(board)
			check("v98 : resauvegarde a plat, generation ecrite", again.cycle.dGen == 1)
		end
	end
end

-- 6. MENUS : TOUS LES PANNEAUX DANS L'ECRAN -------------------------------------------------------------------------
do
	local opts = {
		EndScreen = { frac = 0.62, maxW = 760, maxH = 640 },
		Shop = { frac = 0.96, maxW = 980, maxH = 640, minH = 300 },
		AlbumPortrait = { frac = 1, maxW = 980, maxH = 900 },
		AlbumLandscape = { frac = 0.72, maxW = 980, maxH = 900 },
		Missions = { frac = 0.7, maxW = 780, maxH = 700 },
		HubPanel = { frac = 0.62, maxW = 760, maxH = 680 },
	}
	local bad = {}
	for _, s in ipairs({ { 360, 640 }, { 390, 844 }, { 844, 390 }, { 1920, 1080 } }) do
		local w, h = s[1], s[2]
		for _, inset in ipairs({ { top = 58 }, { top = 36, left = 44, right = 44, bottom = 20 } }) do
			for name, o in pairs(opts) do
				local P = HudLayout.panel(w, h, inset, o)
				if
					P.x < (inset.left or 0)
					or P.y < (inset.top or 0)
					or P.x + P.w > w - (inset.right or 0)
					or P.y + P.h > h - (inset.bottom or 0)
					or P.Close.x + P.Close.w > P.w
					or P.Body.y + P.Body.h > P.h
				then
					table.insert(bad, string.format("%s %dx%d", name, w, h))
				end
			end
		end
		-- « Continuer ? » (ReviveUI : ancre au centre, a 60 % de la hauteur)
		local v = ReviveView.layout(w, h)
		local top, bottom = 0.6 * h - v.Panel.h / 2, 0.6 * h + v.Panel.h / 2
		if v.Panel.w > w or top < 58 or bottom > h then
			table.insert(bad, string.format("Revive %dx%d", w, h))
		end
	end
	check("panneaux dans la zone sure sur 4 ecrans (" .. table.concat(bad, ", ") .. ")", #bad == 0)
end

-- 7. REMOTES, REQUIRES MORTS, REGLES --------------------------------------------------------------------------------
do
	local server = src("ServerScriptService/WildRushServer.server.lua")
	local client = src("StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	-- remotes client -> serveur : un gestionnaire OnServerEvent chacun
	local serverOnly = { Update = true, CrateResult = true }
	local missing = {}
	for var, name in server:gmatch('local (%w+Remote) = createRemote%("(%w+)"%)') do
		if not serverOnly[name] and not server:find(var .. ".OnServerEvent:Connect", 1, true) then
			table.insert(missing, name)
		end
	end
	check("chaque remote client -> serveur a un gestionnaire (" .. table.concat(missing, ",") .. ")", #missing == 0)
	-- actions serveur -> client : un gestionnaire client chacune
	local sent = {}
	local services = { server }
	for _, f in ipairs({ "Progress", "ZooService", "Tutorial" }) do
		table.insert(services, src("ServerScriptService/Services/" .. f .. ".lua"))
	end
	for _, text in ipairs(services) do
		for name in text:gmatch('FireClient%([%w%.]+, "(%w+)"') do
			sent[name] = true
		end
		for name in text:gmatch('notify%([%w%.]+, "(%w+)"') do
			sent[name] = true
		end
		for name in text:gmatch('send%([%w%.]+, "(%w+)"') do
			sent[name] = true
		end
	end
	sent.Tantrum = sent.Tantrum or server:find('"Tantrum",', 1, true) ~= nil
	local clientAll = client
	for _, f in ipairs(fs.readDir("src/StarterPlayer/StarterPlayerScripts")) do
		clientAll ..= fs.readFile("src/StarterPlayer/StarterPlayerScripts/" .. f)
	end
	local orphan = {}
	local traceOnly = { Brake = true } -- trace serveur du freinage d'atterrissage, lue par tests/sautattente
	for name in pairs(sent) do
		if not traceOnly[name] and not clientAll:find('action == "' .. name .. '"', 1, true) then
			table.insert(orphan, name)
		end
	end
	table.sort(orphan)
	check("chaque action envoyee au client a un gestionnaire (" .. table.concat(orphan, ",") .. ")", #orphan == 0)
	for _, name in ipairs({ "Tantrum", "Captured", "TameCancel", "Progress" }) do
		check(
			name .. " : envoye par le serveur ET gere par le client",
			sent[name] == true and client:find('action == "' .. name .. '"', 1, true) ~= nil
		)
	end
	-- requires morts (selene unused_variable)
	check(
		"ShopModel : plus de require mort (Purchases)",
		src("ReplicatedStorage/WildRush/ShopModel.lua"):find("Purchases", 1, true) == nil
	)
	check(
		"ZooActions : plus de require mort (ZooData)",
		src("ReplicatedStorage/WildRush/ZooActions.lua"):find("ZooData", 1, true) == nil
	)
	-- regles
	check("DIAGNOSTICS = true", src("ReplicatedStorage/WildRush/Launch.lua"):find("DIAGNOSTICS = true", 1, true) ~= nil)
	local okGit, ref =
		pcall(process.exec, "git", { "show", "9e93032:jeu-2-rodeo/src/ReplicatedStorage/WildRush/ShopCatalog.lua" })
	if okGit and ref.ok then
		check(
			"ShopCatalog identique a 9e93032 (aucun produit ni prix Robux modifie)",
			ref.stdout == src("ReplicatedStorage/WildRush/ShopCatalog.lua")
		)
	else
		print("  (git indisponible : comparaison ShopCatalog / 9e93032 non faite)")
	end
end

print(string.format("auditv100 : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
