--!nocheck
-- Tests Lune : retention peu couteuse (Retention : animal de la semaine + coffre gratuit toutes les 4 h).
-- Doc : obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-RETENTION.md
-- 1. semaine : determinisme, aucune espece non debloquee, poids bornes, plafond d'animaux par segment, bonus unique ;
-- 2. coffre : 4 h, pas de cumul, horloge qui recule, double reclamation refusee, montant borne (economy_sim), aucune offre ;
-- 3. sauvegardes : anciens profils, assainissement, fusion SaveMerge ;
-- 4. serveur reel (faux runtime) : remote ZooAction « freeChest », verrou de session, bonus de capture ;
-- 5. mise en page du bouton coffre et du bandeau sur 4 tailles (+ console), interface masquee en course.
local fs = require("@lune/fs")
local process = require("@lune/process")
local Retention = require("../src/ReplicatedStorage/WildRush/Retention")
local SpawnProgression = require("../src/ReplicatedStorage/WildRush/SpawnProgression")
local Spawner = require("../src/ReplicatedStorage/WildRush/Spawner")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Dex = require("../src/ReplicatedStorage/WildRush/Dex")
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
local Hub = require("../src/ReplicatedStorage/WildRush/Hub")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local DeviceProfile = require("../src/ReplicatedStorage/WildRush/DeviceProfile")
local MenuModel = require("../src/ReplicatedStorage/WildRush/MenuModel")
local HubGuide = require("../src/ReplicatedStorage/WildRush/HubGuide")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DAY = 86400
local WEEK = 7 * DAY
-- lundi 14 decembre 2026, 00:00 UTC
local MONDAY = 1797206400 -- = calendar.timegm((2026, 12, 14, 0, 0, 0)) en Python
local function islandOf(species)
	local sp = Dex.speciesById(species)
	return sp and Islands.ofZone(sp.Island) or nil
end

-- 1. ANIMAL DE LA SEMAINE ---------------------------------------------------------------------------------------------
do
	local w = Retention.weekIndex(MONDAY)
	check("semaine : change le lundi a 00:00 UTC", Retention.weekIndex(MONDAY - 1) == w - 1)
	check("semaine : meme semaine jusqu'au dimanche 23:59:59", Retention.weekIndex(MONDAY + WEEK - 1) == w)
	check("semaine : fin dans 7 j - 1 h", Retention.weekEndsIn(MONDAY + 3600) == WEEK - 3600)
	check("semaine : heure invalide = nil", Retention.weekIndex(0 / 0) == nil and Retention.weekIndex("x") == nil)

	-- nouveau joueur : Savane niveau 1 -> Buffle + Zebre ; le Zebre est l'animal de la semaine (le Buffle est retire)
	local NEW = { Savanna = 1 }
	local pool = Retention.weeklyPool(NEW)
	check("pool nouveau joueur = { Zebra }", #pool == 1 and pool[1] == "Zebra")
	local allZebra = true
	for k = 0, 30 do
		allZebra = allZebra and Retention.weeklySpecies(NEW, MONDAY + k * WEEK) == "Zebra"
	end
	check("nouveau joueur : toujours le Zebre (seule espece debloquee hors Buffle)", allZebra)
	check(
		"aucun progres : aucun animal",
		Retention.weeklySpecies({}, MONDAY) == nil and Retention.weeklySpecies(nil, MONDAY) == nil
	)

	-- determinisme : meme semaine, meme progres (table construite dans un autre ordre) = meme animal
	local a = { Savanna = 99, Jungle = 2, Glacier = 1 }
	local b = {}
	b.Glacier = 1
	b.Jungle = 2
	b.Savanna = 99
	local same = true
	for k = 0, 60 do
		local t = MONDAY + k * WEEK + 12345
		same = same and Retention.weeklySpecies(a, t) == Retention.weeklySpecies(b, t)
		same = same and Retention.weeklySpecies(a, t) == Retention.weeklySpecies(a, t + 3 * DAY)
	end
	check("determinisme : semaine + progres -> meme animal, toute la semaine", same)

	-- jamais une espece non debloquee : 6 profils x 120 semaines
	local profiles = {
		{ Savanna = 1 },
		{ Savanna = 2 },
		{ Savanna = 3 },
		{ Savanna = 5 },
		{ Savanna = 99, Jungle = 1 },
		{ Savanna = 99, Jungle = 99, Glacier = 3, Polar = 1 },
	}
	local ok, rotate = true, {}
	for _, levels in ipairs(profiles) do
		for k = 0, 119 do
			local sp = Retention.weeklySpecies(levels, MONDAY + k * WEEK)
			local island = sp and islandOf(sp)
			local entry = sp and SpawnProgression.Table[sp]
			ok = ok
				and sp ~= nil
				and entry ~= nil
				and not entry.Dormant
				and island ~= nil
				and levels[island] ~= nil -- ile ouverte
				and SpawnProgression.discoverable(sp, levels[island])
			if levels.Jungle == 99 and sp then
				rotate[sp] = true
			end
		end
	end
	check("jamais d'espece non debloquee, en sommeil ou d'ile fermee (720 semaines)", ok)
	local n = 0
	for _ in pairs(rotate) do
		n += 1
	end
	check("rotation : plusieurs animaux differents au fil des semaines (" .. n .. ")", n >= 8)
	-- Savane 2 : ni Girafe (niveau 3) ni Lion (niveau 4)
	local s2ok = true
	for k = 0, 50 do
		local sp = Retention.weeklySpecies({ Savanna = 2 }, MONDAY + k * WEEK)
		s2ok = s2ok and sp ~= "Giraffe" and sp ~= "Lion" and sp ~= "Cheetah"
	end
	check("Savane niveau 2 : jamais Girafe, Lion ni Guepard", s2ok)

	-- poids
	local base = { Lion = 2, Hyena = 1.2 }
	local out = Retention.applyWeekly(base, "Zebra")
	check("poids : x2,5 sur l'animal de la semaine", out.Zebra == 2.5)
	check("poids : copie, entree intacte", base.Zebra == nil and out ~= base and out.Lion == 2)
	check("poids : borne a 3 (= PerkRuntime.MAX_WEIGHT)", Retention.applyWeekly(base, "Lion").Lion == 3)
	check(
		"poids : sans animal, inchange",
		Retention.applyWeekly(base, nil) == base and Retention.applyWeekly(nil, nil) == nil
	)
	check(
		"poids : x2 a x3 annonce",
		Retention.WEEK_WEIGHT >= 2 and Retention.WEEK_WEIGHT <= 3 and Retention.MAX_WEIGHT == 3
	)
	local hostile = Retention.applyWeekly({ Zebra = 0 / 0 }, "Zebra")
	check("poids : valeur hostile ramenee a 1 x 2,5", hostile.Zebra == 2.5)
	local segSrc = fs.readFile("src/ReplicatedStorage/WildRush/Segments.lua")
	check("Segments : plafond de poids 3 inchange", segSrc:find("MaxWeight = 3,", 1, true) ~= nil)

	-- Spawner : plafond par segment, especes disponibles seulement, frequence de l'animal de la semaine
	local levels = { Savanna = 3 }
	local weekly = "Hyena"
	local wts = Retention.applyWeekly(nil, weekly)
	local cntBase, cntWeek, totBase, totWeek, maxSeg, badSpecies = 0, 0, 0, 0, 0, nil
	for seed = 1, 120 do
		for seg = 6, 14 do
			local A = Spawner.planSegment(
				"Savanna",
				seed * 31,
				seg,
				AnimalConfig.Animals,
				{},
				{ Levels = levels, MaxWeight = 3 }
			)
			local B = Spawner.planSegment(
				"Savanna",
				seed * 31,
				seg,
				AnimalConfig.Animals,
				{},
				{ Levels = levels, MaxWeight = 3, WeightMultipliers = wts }
			)
			totBase += #A
			totWeek += #B
			maxSeg = math.max(maxSeg, #B)
			for _, x in ipairs(A) do
				cntBase += x.Species == weekly and 1 or 0
			end
			for _, x in ipairs(B) do
				cntWeek += x.Species == weekly and 1 or 0
				if not SpawnProgression.available(x.Species, seg * 150 + 150, 3) then
					badSpecies = x.Species
				end
			end
		end
	end
	check("plafond d'animaux par segment respecte (" .. maxSeg .. ")", maxSeg <= Spawner.CONFIG.MaxPerSegment)
	check("aucune espece non debloquee avec le bonus (" .. tostring(badSpecies) .. ")", badSpecies == nil)
	check(
		"meme nombre d'animaux a 5 % pres (" .. totBase .. " / " .. totWeek .. ")",
		math.abs(totWeek - totBase) <= totBase * 0.05
	)
	local ratio = cntWeek / math.max(cntBase, 1)
	check(
		string.format("animal de la semaine plus frequent : x%.2f (entre x1,5 et x3,5)", ratio),
		ratio >= 1.5 and ratio <= 3.5
	)

	-- bonus de capture : une fois par semaine
	local data = { Coins = 0, WeeklyPickClaimed = 0 }
	local t = MONDAY + 2 * DAY
	check(
		"bonus : espece qui n'est pas l'animal refusee",
		select(2, Retention.claimWeekly(data, "Buffalo", NEW, t, 1)) == "not_weekly"
	)
	local r = Retention.claimWeekly(data, "Zebra", NEW, t, 1)
	check(
		"bonus : premiere capture de la semaine payee (100 en Savane)",
		r ~= nil and data.Coins == 100 and r.Gained == 100
	)
	check("bonus : suivi = numero de semaine", data.WeeklyPickClaimed == Retention.weekIndex(t))
	check(
		"bonus : deuxieme capture de la semaine refusee",
		select(2, Retention.claimWeekly(data, "Zebra", NEW, t + DAY, 1)) == "already_claimed" and data.Coins == 100
	)
	check(
		"bonus : horloge revenue a la semaine d'avant, refuse",
		select(2, Retention.claimWeekly(data, "Zebra", NEW, t - WEEK, 1)) == "already_claimed"
	)
	check(
		"bonus : semaine suivante, de nouveau payable",
		Retention.claimWeekly(data, "Zebra", NEW, t + WEEK, 1) ~= nil and data.Coins == 200
	)
	local before = { Coins = data.Coins, W = data.WeeklyPickClaimed }
	local r2 = Retention.claimWeekly(data, "Zebra", NEW, t + 2 * WEEK, 3)
	Retention.undo(data, r2)
	check("bonus : annulation exacte", data.Coins == before.Coins and data.WeeklyPickClaimed == before.W)
	local okBonus = true
	for rank = 1, 5 do
		okBonus = okBonus and Retention.weekBonus(rank) <= Retention.BEGINNER_RUN[rank]
	end
	check("bonus <= une course de debutant de l'ile (economy_sim)", okBonus)
	check("bonus : rang hostile borne", Retention.weekBonus(0 / 0) == 100 and Retention.weekBonus(99) == 240)
	check("bonus : heure invalide refusee", select(2, Retention.claimWeekly({}, "Zebra", NEW, 0 / 0, 1)) == "bad_time")

	-- vue
	local v = Retention.view({ WeeklyPickClaimed = 0, FreeChestAt = 0 }, NEW, t, 1)
	check(
		"vue : animal nomme en francais",
		v.WeekAnimal and v.WeekAnimal.Name == "Zèbre" and v.WeekAnimal.Claimed == false
	)
	check("vue : fin de semaine (lundi)", v.WeekAnimal.EndsIn == WEEK - 2 * DAY)
	local txt = Retention.bannerText("Zèbre", 999)
	check("bandeau : texte complet", txt == "Animal de la semaine : Zèbre ! Plus fréquent jusqu’à lundi")
	check("bandeau : court sur ecran etroit", utf8.len(Retention.bannerText("Zèbre", 32)) <= 32)
	check("bandeau : jamais vide", #Retention.bannerText("Zèbre", 3) > 0)
end

-- 2. COFFRE GRATUIT -------------------------------------------------------------------------------------------------------
do
	local T = MONDAY + 10 * 3600
	local data = { Coins = 0, FreeChestAt = 0 }
	check("coffre : pret tout de suite pour un nouveau joueur", Retention.chestState(0, T).Ready)
	local r = Retention.claimChest(data, T, 1)
	check(
		"coffre : 60 pieces en Savane, FreeChestAt = maintenant",
		r ~= nil and data.Coins == 60 and data.FreeChestAt == T
	)
	check(
		"coffre : double reclamation refusee",
		select(2, Retention.claimChest(data, T + 1, 1)) == "not_ready" and data.Coins == 60
	)
	check("coffre : 4 h moins 1 s refusee", select(2, Retention.claimChest(data, T + 4 * 3600 - 1, 1)) == "not_ready")
	check("coffre : minuteur 4 h", Retention.chestState(data.FreeChestAt, T).ReadyIn == 4 * 3600)
	check("coffre : 4 h pile accepte", Retention.claimChest(data, T + 4 * 3600, 1) ~= nil and data.Coins == 120)
	-- pas de cumul : 13 h d'absence = UN coffre, puis 4 h d'attente depuis la reclamation
	local T2 = T + 4 * 3600 + 13 * 3600
	check("pas de cumul : un coffre apres 13 h", Retention.claimChest(data, T2, 1) ~= nil and data.Coins == 180)
	check("pas de cumul : le suivant est refuse", select(2, Retention.claimChest(data, T2 + 60, 1)) == "not_ready")
	check("pas de cumul : on repart de la reclamation", data.FreeChestAt == T2)
	-- horloge qui recule
	check("horloge en arriere : refus clock_back", select(2, Retention.claimChest(data, T2 - 10, 1)) == "clock_back")
	check(
		"horloge en arriere : meme 1 jour plus tard en arriere",
		select(2, Retention.claimChest(data, T2 - DAY, 1)) == "clock_back"
	)
	check("horloge en arriere : etat affiche", Retention.chestState(data.FreeChestAt, T2 - 10).ClockBack)
	check("horloge invalide : refus", select(2, Retention.claimChest(data, 0 / 0, 1)) == "bad_time")
	local future = { FreeChestAt = T + 30 * DAY }
	check(
		"chargement : FreeChestAt absurde ramene a maintenant",
		Retention.clampFuture(future, T) and future.FreeChestAt == T
	)
	check("chargement : valeur normale gardee", not Retention.clampFuture({ FreeChestAt = T + 60 }, T))
	-- annulation exacte
	local d2 = { Coins = 500, FreeChestAt = 0 }
	local rr = Retention.claimChest(d2, T, 4)
	Retention.undo(d2, rr)
	check("annulation exacte du coffre", d2.Coins == 500 and d2.FreeChestAt == 0)
	check(
		"plafond de pieces respecte",
		(function()
			local d = { Coins = Retention.MAX_COINS - 10, FreeChestAt = 0 }
			Retention.claimChest(d, T, 5)
			return d.Coins == Retention.MAX_COINS
		end)()
	)
	-- montants : 1/3 a 1/2 d'une course de debutant (economy_sim), ne contourne jamais le prix des zones
	local okShare = true
	local costs = {}
	for _, z in ipairs(Hub.Zones) do
		table.insert(costs, z.Cost)
	end
	for rank = 1, 5 do
		local c = Retention.chestCoins(rank)
		local run = Retention.BEGINNER_RUN[rank]
		okShare = okShare and c >= run / 3 and c <= run / 2
		local nextCost = costs[rank + 1]
		-- coffre seul, 6 par jour chaque jour (maximum theorique) : >= 10 jours pour la zone suivante, <= 65 % en 7 jours
		okShare = okShare and nextCost / (6 * c) >= 10 and 7 * 6 * c <= 0.65 * nextCost
	end
	check("coffre : 1/3 a 1/2 d'une course de debutant, zones jamais contournees", okShare)
	check(
		"references de course = economy_sim (146 / 186 / 231 / 285 / 340)",
		table.concat(Retention.BEGINNER_RUN, "/") == "146/186/231/285/340"
	)
	check("coffre : 4 h", Retention.CHEST_PERIOD == 14400)
	-- economy_sim (section retention : lit Retention.lua, code retour 1 hors bornes)
	local okPy, res = pcall(process.exec, "python3", { "tools/economy_sim.py", "--section", "retention" })
	if okPy and res then
		check("economy_sim --section retention : OK", res.ok and res.stdout:find("retention : OK", 1, true) ~= nil)
	else
		print("[ABSENT] python3 introuvable : economy_sim non lance (bornes verifiees ci-dessus en Lune)")
	end
	-- textes
	check("minuteur : Pret", Retention.chestText(0) == "Prêt !")
	check("minuteur : 3 h 59", Retention.chestText(3 * 3600 + 58 * 60 + 30) == "3 h 59")
	check("minuteur : 12 min", Retention.chestText(11 * 60 + 5) == "12 min")
	check("minuteur : NaN = Pret", Retention.chestText(0 / 0) == "Prêt !")
	-- aucune offre Robux, aucun tirage
	local src = fs.readFile("src/ReplicatedStorage/WildRush/Retention.lua")
	local code = src:gsub("%-%-[^\n]*", "")
	check(
		"Retention : ni Marketplace, ni Robux, ni tirage",
		not code:find("Marketplace", 1, true)
			and not code:find("Robux", 1, true)
			and not code:find("R%$")
			and not code:find("math.random", 1, true)
			and not code:find("Random.new", 1, true)
	)
	local hubMenu = fs.readFile("src/StarterPlayer/StarterPlayerScripts/HubMenu.lua")
	check(
		"HubMenu : aucun appel Marketplace",
		not hubMenu:find("MarketplaceService", 1, true) and not hubMenu:find("Prompt", 1, true)
	)
	local prog = fs.readFile("src/ServerScriptService/Services/Progress.lua")
	local a, b = prog:find("function Progress.claimChest", 1, true)
	local section = prog:sub(a, (prog:find("\nend\n", b, true)))
	check(
		"serveur : coffre sous verrou de session (creditsPaused)",
		section:find("creditsPaused(player)", 1, true) ~= nil
	)
	check("serveur : cadence propre au coffre", section:find("Retention.CLAIM_INTERVAL", 1, true) ~= nil)
	check(
		"serveur : horloge serveur seule",
		section:find("clock()", 1, true) ~= nil and not section:find("request", 1, true)
	)
	check("serveur : annulation si echec", section:find("Retention.undo", 1, true) ~= nil)
	local wa = prog:find("function Progress.weeklyCapture", 1, true)
	check("serveur : bonus de la semaine sous canCredit", prog:find("DataService.canCredit(player)", wa, true) ~= nil)
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check(
		"serveur : remote ZooAction « freeChest » -> Progress.claimChest",
		server:find('request.action == "freeChest"', 1, true) ~= nil
	)
	check(
		"serveur : poids de course avec l'animal de la semaine",
		server:find("Progress.weekWeights(data, ZooService.spawnWeights", 1, true) ~= nil
	)
	local shop = fs.readFile("src/ReplicatedStorage/WildRush/ShopCatalog.lua")
	check(
		"aucun produit ajoute (pas de mention coffre gratuit dans le catalogue)",
		not shop:find("FreeChest", 1, true) and not shop:find("Retention", 1, true)
	)
end

-- 3. SAUVEGARDES ----------------------------------------------------------------------------------------------------------
do
	local old = Profile.default()
	old.FreeChestAt = nil
	old.WeeklyPickClaimed = nil
	local clean = Profile.sanitize(old)
	check("ancien profil : champs a 0", clean.FreeChestAt == 0 and clean.WeeklyPickClaimed == 0)
	local hostile = Profile.sanitize({ Version = Profile.VERSION, FreeChestAt = 0 / 0, WeeklyPickClaimed = -5 })
	check("valeurs hostiles assainies", hostile.FreeChestAt == 0 and hostile.WeeklyPickClaimed == 0)
	check("valeur hors borne plafonnee", Profile.sanitize({ FreeChestAt = math.huge }).FreeChestAt == Profile.MAX_TIME)
	check(
		"champs serveur seulement",
		Profile.SERVER_ONLY.FreeChestAt == true and Profile.SERVER_ONLY.WeeklyPickClaimed == true
	)
	local mine = Profile.default()
	mine.FreeChestAt = 1000
	mine.WeeklyPickClaimed = 10
	local stored = Profile.default()
	stored.FreeChestAt = 5000
	stored.WeeklyPickClaimed = 8
	local merged = SaveMerge.merge(Profile, mine, stored)
	check(
		"fusion : reclamation la plus recente et semaine la plus recente",
		merged.FreeChestAt == 5000 and merged.WeeklyPickClaimed == 10
	)
	local m2 = SaveMerge.merge(Profile, mine, nil)
	check("fusion sans stocke : valeurs de la session", m2.FreeChestAt == 1000 and m2.WeeklyPickClaimed == 10)
end

-- 4. SERVEUR REEL (faux runtime) ------------------------------------------------------------------------------------------
do
	local FakeServer = require("./lib/fakeserver")
	local w = FakeServer.new({})
	local DataService = w.module("Services/DataService")
	local Progress = w.module("Services/Progress")
	local p = w.join(9701, "Coffre")
	w.advance(1.5)
	local data = DataService.data(p)
	check("serveur : profil charge", data ~= nil)
	if data then
		local c0 = data.Coins
		w.fire(w.Remotes.ZooAction, p, { action = "freeChest", amount = 999999 })
		w.advance(0.1)
		check("serveur : coffre reclame, montant du serveur (60), pas celui du client", data.Coins == c0 + 60)
		local at = data.FreeChestAt
		w.advance(1.2)
		w.fire(w.Remotes.ZooAction, p, { action = "freeChest" })
		w.advance(0.1)
		check("serveur : double reclamation refusee", data.Coins == c0 + 60 and data.FreeChestAt == at)
		-- spam : deux demandes dans la meme seconde
		data.FreeChestAt = at - 4 * 3600
		w.advance(1.2)
		w.fire(w.Remotes.ZooAction, p, { action = "freeChest" })
		w.fire(w.Remotes.ZooAction, p, { action = "freeChest" })
		w.advance(0.1)
		check("serveur : 4 h plus tard, un seul coffre malgre le spam", data.Coins == c0 + 120)
		-- horloge en arriere
		data.FreeChestAt = w.now() + 1700000000 + 3600
		w.advance(1.2)
		w.fire(w.Remotes.ZooAction, p, { action = "freeChest" })
		w.advance(0.1)
		check("serveur : horloge en arriere, refus", data.Coins == c0 + 120)
		-- verrou de session non confirme : rien n'est credite ni consomme
		data.FreeChestAt = 0
		local real = DataService.canCredit
		DataService.canCredit = function()
			return false
		end
		w.advance(1.2)
		w.fire(w.Remotes.ZooAction, p, { action = "freeChest" })
		w.advance(0.1)
		check("serveur : verrou de session -> gel (coffre intact)", data.Coins == c0 + 120 and data.FreeChestAt == 0)
		-- bonus de la semaine : pas sous verrou
		local levels = Progress.exploreLevels(data)
		local sp = Retention.weeklySpecies(levels, os.time and (1700000000 + math.floor(w.now())))
		check("serveur : animal de la semaine du joueur debloque", sp ~= nil and Retention.weeklyPool(levels)[1] ~= nil)
		check(
			"serveur : bonus gele sous verrou",
			Progress.weeklyCapture(p, sp) == nil and (data.WeeklyPickClaimed or 0) == 0
		)
		DataService.canCredit = real
		local c1 = data.Coins
		check(
			"serveur : bonus de la semaine paye une fois",
			Progress.weeklyCapture(p, sp) ~= nil and data.Coins == c1 + 100
		)
		check("serveur : bonus refuse la 2e fois", Progress.weeklyCapture(p, sp) == nil and data.Coins == c1 + 100)
		-- vue : poussee au client
		local view = Progress.view(p)
		check(
			"vue serveur : coffre et animal de la semaine",
			view.FreeChest ~= nil and view.WeekAnimal ~= nil and view.WeekAnimal.Claimed == true
		)
		local weights = Progress.weekWeights(data, nil)
		check("serveur : poids de course x2,5 sur l'animal", weights and weights[sp] == 2.5)
		check("serveur : aucune erreur de thread", w.threadErrors() == 0)
	end
end

-- 5. MISE EN PAGE (4 tailles + console) -----------------------------------------------------------------------------------
do
	local SCREENS = {
		{ "360x640", { Touch = true, ViewW = 360, ViewH = 640 }, { top = 58, left = 0, right = 0, bottom = 0 } },
		{ "390x844", { Touch = true, ViewW = 390, ViewH = 844 }, { top = 58, left = 0, right = 0, bottom = 20 } },
		{ "844x390", { Touch = true, ViewW = 844, ViewH = 390 }, { top = 58, left = 44, right = 44, bottom = 20 } },
		{ "1366x768", { Keyboard = true, ViewW = 1366, ViewH = 768 }, { top = 58, left = 0, right = 0, bottom = 0 } },
		{
			"1920x1080 console",
			{ Gamepad = true, TenFoot = true, ViewW = 1920, ViewH = 1080 },
			{ top = 58, left = 0, right = 0, bottom = 0 },
		},
	}
	for _, sc in ipairs(SCREENS) do
		local name, caps, base = sc[1], sc[2], sc[3]
		local prof = DeviceProfile.classify(caps)
		local W, Hh = prof.ViewW, prof.ViewH
		local ins = DeviceProfile.safeInsets(base, W, Hh, prof)
		local H = HudLayout.hub(W, Hh, ins, { touch = false })
		local C = H.Chest
		check(name .. " : bouton coffre present", C ~= nil)
		if C then
			check(
				name .. " : coffre >= cible minimale (" .. prof.MinTarget .. ")",
				C.w >= math.max(prof.MinTarget, 44) and C.h >= math.max(prof.MinTarget, 44)
			)
			check(
				name .. " : coffre sous la barre Roblox, dans l’ecran",
				C.y >= ins.top and C.x >= 0 and C.right <= W - (ins.right or 0)
			)
			check(name .. " : texte du minuteur >= minimum (" .. prof.MinText .. ")", H.ChestTextSize >= prof.MinText)
			if not H.ChestWide then
				check(name .. " : minuteur etroit tient (« 3 h 59 »)", 6 * H.ChestTextSize * 0.55 <= C.w)
			end
		end
		local Wk = H.Weekly
		check(name .. " : bandeau de la semaine present (>= 360 px)", Wk ~= nil)
		if Wk then
			check(name .. " : bandeau sur une ligne", Wk.h < H.WeeklyTextSize * 2.2 and Wk.h >= H.WeeklyTextSize)
			check(name .. " : texte du bandeau >= minimum (" .. prof.MinText .. ")", H.WeeklyTextSize >= prof.MinText)
			check(
				name .. " : bandeau dans l’ecran",
				Wk.x >= 0 and Wk.right <= W and Wk.y >= ins.top and Wk.bottom <= Hh - (ins.bottom or 0)
			)
			local txt = Retention.bannerText("Éléphant", math.floor((Wk.w - 12) / (H.WeeklyTextSize * 0.55)))
			check(
				name .. " : texte du bandeau tient sur la ligne",
				utf8.len(txt) * H.WeeklyTextSize * 0.55 <= Wk.w - 12
			)
		end
		local rects = {
			Coins = H.Coins,
			CoinsPlus = H.CoinsPlus,
			Help = H.Help,
			SavePill = H.SavePill,
			Play = H.Play,
			MountPicker = H.MountPicker,
			BossLine = H.BossLine,
			Tracker = H.Tracker,
			Logo = H.Logo,
			Message = H.Message.h > 0 and not H.TrackerShared and H.Message or nil,
		}
		for id, r in pairs(H.Buttons) do
			rects["Btn" .. id] = r
		end
		for _, mine in ipairs({ { "Chest", C }, { "Weekly", Wk } }) do
			local clash = nil
			if mine[2] then
				for k, r in pairs(rects) do
					if r and HudLayout.overlaps(mine[2], r) then
						clash = k
					end
				end
				if mine[1] == "Weekly" and C and HudLayout.overlaps(Wk, C) then
					clash = "Chest"
				end
			end
			check(name .. " : " .. mine[1] .. " sans chevauchement (" .. tostring(clash) .. ")", clash == nil)
		end
		local need = Hh > W and 0.15 or 0.12
		check(name .. " : vue 3D toujours libre", H.FreeBottom - H.FreeTop >= Hh * need)
	end
	check(
		"ecran < 360 px : pas de bandeau (telephone jamais surcharge)",
		HudLayout.hub(320, 568, { top = 36 }, {}).Weekly == nil
	)
	-- masques en course : SetVisible(false) cache coffre et bandeau ; le HUD de course ne les connait pas
	local hubMenu = fs.readFile("src/StarterPlayer/StarterPlayerScripts/HubMenu.lua")
	check("HubMenu : coffre visible seulement au bateau", hubMenu:find("self.chest.Visible = on and", 1, true) ~= nil)
	check("HubMenu : bandeau visible seulement au bateau", hubMenu:find("self.week.Visible = on and", 1, true) ~= nil)
	check(
		"HubMenu : images existantes coffre_ferme / coffre_ouvert",
		hubMenu:find('"coffre_ferme"', 1, true) ~= nil and hubMenu:find('"coffre_ouvert"', 1, true) ~= nil
	)
	check(
		"HubMenu : coffre = TextButton (manette : navigation native PadNav)",
		hubMenu:find('Instance.new("TextButton")', 1, true) ~= nil
	)
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	check("client : n'envoie que l'intention", client:find('FireServer({ action = "freeChest" })', 1, true) ~= nil)
	-- pastille, tracker, carte d'accueil
	check("pastille : coffre pret", MenuModel.hubBadges({ FreeChest = { Ready = true } }).Chest == true)
	check(
		"pastille : coffre en attente",
		MenuModel.hubBadges({ FreeChest = { Ready = false } }).Chest == false and MenuModel.hubBadges({}).Chest == false
	)
	check("tracker : coffre pret -> bouton coffre", HubGuide.tracker({}, { Chest = true }).Target == "Chest")
	check(
		"tracker : recette du zoo avant le coffre",
		HubGuide.tracker({}, { Chest = true, Zoo = true }).Target == "Zoo"
	)
	local card = nil
	for _, c in ipairs(HubGuide.CARDS) do
		if c.Id == "Chest" then
			card = c
		end
	end
	check(
		"accueil : carte « Coffre gratuit » courte, sur le bouton",
		card ~= nil and card.Target == "Chest" and #card.Text <= HubGuide.MAX_TEXT
	)
end

print(string.format("retention : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
