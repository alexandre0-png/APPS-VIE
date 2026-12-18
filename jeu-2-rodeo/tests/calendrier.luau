-- Tests Lune : « Calendrier de retour » (ReturnCalendar + ZooActions returnClaim + sauvegarde + mise en page du panneau).
-- Doc : obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-CALENDRIER.md
local fs = require("@lune/fs")
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local ZooSave = require("../src/ReplicatedStorage/WildRush/ZooSave")
local Calendar = require("../src/ReplicatedStorage/WildRush/ZooCalendar")
local RC = require("../src/ReplicatedStorage/WildRush/ReturnCalendar")
local Actions = require("../src/ReplicatedStorage/WildRush/ZooActions")
local Economy = require("../src/ReplicatedStorage/WildRush/Economy")
local Hub = require("../src/ReplicatedStorage/WildRush/Hub")
local HudLayout = require("../src/ReplicatedStorage/WildRush/HudLayout")
local MenuModel = require("../src/ReplicatedStorage/WildRush/MenuModel")
local HubGuide = require("../src/ReplicatedStorage/WildRush/HubGuide")
local Launch = require("../src/ReplicatedStorage/WildRush/Launch")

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
local T0 = DAY * 20000 + 15 * 3600 -- 15:00 UTC
local function fresh()
	return ZooState.new(T0)
end
local function copy(t)
	return ZooState.deepCopy(t)
end
local function same(a, b)
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for k, v in pairs(a) do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

-- 1. RECLAMATION DU JOUR -------------------------------------------------------------------------------------------
do
	local s = fresh()
	local r = RC.claim(s, 1, T0 + 60, { mult = 1 })
	check(
		"jour 1 : pieces du jour + decor offert + serie 1",
		r.ok and r.gained == 40 and r.item == "fence_wood" and s.inventory.fence_wood == 1 and r.streak == 1
	)
	check("jour 1 : drapeaux poses", s.calendar.rewarded["1"] == true and s.calendar.claimed["1"] == true)
	local again = RC.claim(s, 1, T0 + 120, { mult = 1 })
	check(
		"pas de double reclamation",
		not again.ok and again.reason == "already_claimed" and s.inventory.fence_wood == 1
	)
	check("jour futur refuse", RC.claim(s, 2, T0 + 180).reason == "not_yet")
	check(
		"jour invalide refuse (0, 31, 1.5, NaN, texte)",
		RC.claim(s, 0, T0 + 200).reason == "bad_day"
			and RC.claim(s, 31, T0 + 200).reason == "bad_day"
			and RC.claim(s, 1.5, T0 + 200).reason == "bad_day"
			and RC.claim(s, 0 / 0, T0 + 200).reason == "bad_day"
			and RC.claim(s, "2" :: any, T0 + 200).reason == "bad_day"
	)
	check("heure invalide refusee", RC.claim(s, 1, 0 / 0).reason == "bad_time")
	check("multiplicateur d'ile : 40 x 2,5 = 100", RC.claim(fresh(), 1, T0, { mult = 2.5 }).gained == 100)
	check(
		"multiplicateur hostile borne a 10, NaN = 1",
		RC.claim(fresh(), 1, T0, { mult = 1e9 }).gained == 400
			and RC.claim(fresh(), 1, T0, { mult = 0 / 0 }).gained == 40
	)
	-- jour sans decor offert (jour 2 : palmier vendu en pieces) : seulement les pieces, aucun achat
	local s2 = fresh()
	local r2 = RC.claim(s2, 2, T0 + DAY + 5, { mult = 1 })
	check("jour non offert : pieces seules, aucun decor", r2.ok and r2.item == nil and s2.inventory.tree_palm == nil)
end

-- 2. RATTRAPAGE ----------------------------------------------------------------------------------------------------
do
	local s = fresh()
	local now = T0 + 4 * DAY + 10 -- jour 5
	check("jour 5 : 5 jours a reclamer", RC.readyCount(s, now) == 5)
	local total, streaks = 0, {}
	for day = 1, 5 do
		local r = RC.claim(s, day, now + day, { mult = 1 })
		total += r.ok and r.gained or 0
		table.insert(streaks, r.streak)
	end
	check("rattrapage : les 5 jours passes reclames", RC.readyCount(s, now + 10) == 0 and total == 5 * 40)
	check("rattrapage : la serie compte UNE fois (aujourd'hui)", streaks[1] == 1 and streaks[5] == 1)
	check("rattrapage : decor du jour 4 (offert) recupere", s.inventory.tree_acacia == 1)
	-- fin de cycle : les jours non pris sont perdus pour ce cycle seulement (regle ZooCalendar), objets gardes
	local inv = copy(s.inventory)
	check("renouvellement : jours repartent", RC.readyCount(s, T0 + 30 * DAY + 5) == 1 and s.calendar.cycle == 2)
	check("renouvellement : inventaire JAMAIS retire", same(inv, s.inventory))
end

-- 3. SERIE DE CONNEXION ----------------------------------------------------------------------------------------------
do
	local s = fresh()
	local bonuses, coins = {}, 0
	for d = 1, 8 do
		local r = RC.claim(s, d, T0 + (d - 1) * DAY + 100, { mult = 1 })
		bonuses[d] = r.streakBonus
		coins += r.gained
	end
	check("serie : bonus +30 au 3e jour", bonuses[3] == 30 and bonuses[2] == 0 and bonuses[4] == 0)
	check("serie : bonus +100 au 7e jour", bonuses[7] == 100 and bonuses[8] == 0)
	check("serie : 8 jours consecutifs", s.calendar.streak == 8 and s.calendar.best == 8)
	-- jour 7 : 120 (fin de semaine) + 100 (serie) = 220 <= plafond par reclamation
	check("serie : jour 7 = 120 + 100", RC.claim(fresh(), 7, T0 + 6 * DAY).dayBase == 120)
	local inv, before = copy(s.inventory), coins
	-- un jour manque (jour 9) : la serie repart a 1 au jour 10, rien n'est retire
	check("jour manque : serie affichee a 0", RC.liveStreak(s, T0 + 9 * DAY + 100) == 0)
	local r10 = RC.claim(s, 10, T0 + 9 * DAY + 100, { mult = 1 })
	check("jour manque : la serie repart a 1", r10.ok and r10.streak == 1 and r10.streakBonus == 0)
	check("jour manque : meilleure serie gardee", s.calendar.best == 8)
	check("jour manque : aucun objet retire", (function()
		for k, n in pairs(inv) do
			if (s.inventory[k] or 0) < n then
				return false
			end
		end
		return true
	end)() and before > 0)
	check("jour manque : le jour 9 reste rattrapable", RC.claim(s, 9, T0 + 9 * DAY + 200).ok)
	check("serie : bonus dans la vue (prochain a 3 jours)", RC.view(s, T0 + 9 * DAY + 300, 1).NextBonus.At == 3)
	-- serie a travers le renouvellement : jour 30 puis jour 1 du cycle suivant = consecutifs
	local c = fresh()
	c.calendar.streak, c.calendar.lastDay, c.calendar.lastAt = 29, 29, T0 + 28 * DAY + 50
	local r30 = RC.claim(c, 30, T0 + 29 * DAY + 50, { mult = 1 })
	local r31 = RC.claim(c, 1, T0 + 30 * DAY + 50, { mult = 1 })
	check(
		"serie : continue d'un cycle a l'autre (30 -> 31)",
		r30.streak == 30 and r31.ok and r31.streak == 31 and c.calendar.cycle == 2
	)
	check("serie : 31 % 7 == 3 -> bonus +30", r31.streakBonus == 30)
end

-- 4. RENOUVELLEMENT 30 JOURS ------------------------------------------------------------------------------------------
do
	local s = fresh()
	RC.claim(s, 1, T0 + 10, { mult = 1 })
	local r30 = RC.claim(s, 30, T0 + 29 * DAY + 10, { mult = 1 })
	check(
		"jour 30 : 200 pieces + Arche du grand rodeo",
		r30.ok and r30.dayBase == 200 and s.inventory.deco_cycle_day30 == 1 and r30.bonusDecor == "deco_cycle_day30"
	)
	local now = T0 + 30 * DAY + 10
	local r = RC.claim(s, 1, now, { mult = 1 })
	check("cycle 2 : jour 1 a nouveau reclamable", r.ok and s.calendar.cycle == 2 and s.inventory.fence_wood == 2)
	check(
		"cycle 2 : l'Arche n'est jamais re-livree",
		RC.claim(s, 30, T0 + 59 * DAY + 10).ok and s.inventory.deco_cycle_day30 == 1
	)
	local v = RC.view(s, now, 1)
	check(
		"vue : cycle 2, jour 1 aujourd'hui",
		v.Cycle == 2 and v.Today == 1 and v.Days[1].Today and v.Days[1].Status == "claimed"
	)
	check("vue : jours futurs verrouilles", v.Days[2].Status == "locked" and v.Days[30].Status == "locked")
	local long = fresh()
	long.inventory.lamp = 3
	check(
		"longue absence (100 j) : jour 1 du cycle 4, inventaire intact",
		RC.view(long, T0 + 100 * DAY, 1).Cycle == 4 and long.inventory.lamp == 3
	)
end

-- 5. HORLOGE QUI RECULE ----------------------------------------------------------------------------------------------
do
	local s = fresh()
	local now = T0 + 3 * DAY + 100
	RC.claim(s, 4, now, { mult = 1 })
	local snap = copy(s)
	local back = RC.claim(s, 1, now - 3600, { mult = 1 })
	check("horloge en arriere : reclamation refusee", not back.ok and back.reason == "clock_back")
	check("horloge en arriere : rien ne change", same(snap, s))
	local function ctx(t)
		return { coins = 0, now = t, rng = ZooState.rng(1), rewardMult = 1 }
	end
	check(
		"horloge en arriere : anciennes actions du calendrier refusees aussi",
		Actions.handle(s, { action = "calendarReward", day = 1 }, ctx(now - 60)).reason == "clock_back"
			and Actions.handle(s, { action = "calendarClaim", day = 1 }, ctx(now - 60)).reason == "clock_back"
			and Actions.handle(s, { action = "returnClaim", day = 1 }, ctx(now - 60)).reason == "clock_back"
	)
	check("vue : horloge en arriere signalee", RC.view(s, now - 60, 1).ClockBack == true)
	check("horloge revenue : reclamation permise", RC.claim(s, 1, now + 5, { mult = 1 }).ok)
	-- lastAt d'une sauvegarde tres en avance (autre serveur) : borne a now + 1 jour au chargement
	local raw = ZooSave.serialize(fresh())
	raw.calendar.lastAt = T0 + 1e7
	local loaded = ZooSave.deserialize(raw, T0)
	check("chargement : lastAt en avance borne a +1 jour", loaded.calendar.lastAt == T0 + DAY)
end

-- 6. ANNULATION (ecriture du zoo echouee) -----------------------------------------------------------------------------
do
	local s = fresh()
	RC.claim(s, 1, T0 + 10, { mult = 1 })
	local before = copy(s)
	local r = RC.claim(s, 4, T0 + 3 * DAY + 10, { mult = 1 })
	check("annulation : reclamation faite", r.ok and s.inventory.tree_acacia == 1)
	RC.undo(s, r.receipt)
	check("annulation : etat EXACTEMENT restaure (jour, decor, serie)", same(before, s))
	local t = fresh()
	t.calendar.lastAt = 0
	local b30 = copy(t)
	local r30 = RC.claim(t, 30, T0 + 29 * DAY + 10, { mult = 1 })
	RC.undo(t, r30.receipt)
	check("annulation jour 30 : Arche retiree avec le drapeau (re-livrable)", same(b30, t))
	check("annulation : recu invalide ignore", RC.undo(t, nil) == false)
end

-- 7. AUCUNE OFFRE ROBUX --------------------------------------------------------------------------------------------------
do
	check("drapeau de vente Robux du calendrier : faux", ZooData.CalendarRobuxSale == false)
	local robuxDays = 0
	for _, e in ipairs(ZooData.Calendar) do
		if e.Robux then
			robuxDays += 1
			check(
				"jour " .. e.Day .. " (Robux) : Sale = false, aucune cle, non offert",
				e.Sale == false and e.ProductKey == nil and e.Free == false
			)
		end
	end
	check("le catalogue contient bien des jours Robux (masques)", robuxDays >= 1)
	local s = fresh()
	local view = Actions.view(s, { now = T0 + 20 * DAY, rewardMult = 1 })
	local leak = nil
	local function scan(t, path)
		for k, v in pairs(t) do
			if k == "ProductKey" or (k == "Robux" and v == true) or k == "Price" then
				leak = path .. "." .. tostring(k)
			elseif type(v) == "table" then
				scan(v, path .. "." .. tostring(k))
			end
		end
	end
	scan(view.Return, "Return")
	check("vue du calendrier de retour : ni prix, ni Robux, ni cle de produit (" .. tostring(leak) .. ")", leak == nil)
	leak = nil
	for _, e in ipairs(view.Calendar.Entries) do
		if e.Robux == true or e.ProductKey ~= nil then
			leak = "Calendar." .. e.Day
		end
	end
	check("vue du zoo : aucune offre Robux exposee (" .. tostring(leak) .. ")", leak == nil)
	local r6 = RC.claim(s, 6, T0 + 20 * DAY, { mult = 1 })
	check(
		"jour 6 (decor Robux) : pieces seules, jamais le Sol dore",
		r6.ok and r6.item == nil and s.inventory.floor_gold == nil
	)
	check(
		"achat en pieces d'une offre Robux toujours refuse",
		Calendar.buy(s, 6, 1e9, T0 + 20 * DAY).reason == "robux_only"
	)
	local ui = fs.readFile("src/StarterPlayer/StarterPlayerScripts/CalendarUI.lua")
	check(
		"panneau : aucune invite d'achat (MarketplaceService, Prompt*, R$)",
		ui:find("MarketplaceService", 1, true) == nil
			and ui:find("Prompt", 1, true) == nil
			and ui:find("R$", 1, true) == nil
	)
	check(
		"panneau : aucun tirage aleatoire",
		ui:find("math.random", 1, true) == nil and ui:find("Random.new", 1, true) == nil
	)
	local rc = fs.readFile("src/ReplicatedStorage/WildRush/ReturnCalendar.lua")
	check(
		"logique : deterministe (aucun math.random / rng)",
		rc:find("math.random", 1, true) == nil and rc:find("rng", 1, true) == nil
	)
end

-- 8. PLAFOND ECONOMIQUE -----------------------------------------------------------------------------------------------
do
	local maxBase = RC.cycleMaxBase()
	check(
		"cycle complet (series comprises) <= " .. RC.MAX_CYCLE_BASE .. " pieces de base (" .. maxBase .. ")",
		maxBase <= RC.MAX_CYCLE_BASE
	)
	-- simulation : 120 jours reclames chaque jour, plus gros gain sur 30 jours consecutifs et par reclamation
	local s = fresh()
	local gains, maxClaim = {}, 0
	for d = 0, 119 do
		local now = T0 + d * DAY + 30
		local v = RC.view(s, now, 1)
		local dayGain = 0
		for _, day in ipairs(v.Days) do
			if day.Status == "ready" then
				local r = RC.claim(s, day.Day, now + day.Day, { mult = 1 })
				dayGain += r.gained
				maxClaim = math.max(maxClaim, r.base)
			end
		end
		gains[d + 1] = dayGain
	end
	local worst = 0
	for i = 1, #gains - 29 do
		local w = 0
		for j = i, i + 29 do
			w += gains[j]
		end
		worst = math.max(worst, w)
	end
	check("simulation 120 j : pire fenetre de 30 jours <= borne calculee (" .. worst .. ")", worst <= maxBase)
	check(
		"une reclamation <= " .. RC.MAX_CLAIM_BASE .. " pieces de base (" .. maxClaim .. ")",
		maxClaim <= RC.MAX_CLAIM_BASE
	)
	-- jamais assez pour contourner le prix des zones : un cycle au multiplicateur de l'ile <= 60 % de la zone suivante
	local islandZone = { "Savanna", "Jungle", "Glacier", "Polar", "Olympus" }
	for rank = 1, #Hub.Zones - 1 do
		local nextZone = Hub.Zones[rank + 1]
		local mult = Economy.zoneMult(islandZone[math.min(rank, #islandZone)])
		local cycle = maxBase * mult
		check(
			string.format("rang %d : cycle %d <= 60 %% du prix de %s (%d)", rank, cycle, nextZone.Id, nextZone.Cost),
			cycle <= RC.ZONE_SHARE * nextZone.Cost
		)
	end
	-- un jour normal ne vaut pas plus qu'une course Savane de debutant (~146 pieces, tools/economy_sim.py)
	check("jour normal (40) < une course de debutant (146)", ZooData.CalendarRewardBase < 146)
	check(
		"plafond par reclamation < garde-fou d'une course (Economy.MaxCoinsPerRunBase)",
		RC.MAX_CLAIM_BASE < Economy.CONFIG.MaxCoinsPerRunBase
	)
end

-- 9. ACTION SERVEUR returnClaim (montants du serveur uniquement) -------------------------------------------------------
do
	local s = fresh()
	local res = Actions.handle(
		s,
		{ action = "returnClaim", day = 1, gained = 1e9, coins = 1e9, mult = 99 },
		{ coins = 10, now = T0 + 5, rng = ZooState.rng(2), rewardMult = 1.4 }
	)
	check(
		"returnClaim : montant serveur (40 x 1,4 = 56), client ignore",
		res.ok and res.gained == 56 and res.coins == 66
	)
	check("returnClaim : recu d'annulation fourni au serveur", type(res.receipt) == "table" and res.receipt.day == 1)
	local again = Actions.handle(
		s,
		{ action = "returnClaim", day = 1 },
		{ coins = 66, now = T0 + 9, rng = ZooState.rng(2) }
	)
	check("returnClaim deux fois : refuse, solde inchange", not again.ok and again.coins == 66)
	check(
		"returnClaim : solde plafonne",
		Actions.handle(
			fresh(),
			{ action = "returnClaim", day = 1 },
			{ coins = ZooState.MAX_COINS, now = T0, rng = ZooState.rng(2) }
		).coins == ZooState.MAX_COINS
	)
	local svc = fs.readFile("src/ServerScriptService/Services/ZooService.lua")
	check(
		"serveur : returnClaim soumis au verrou de session (canCredit)",
		svc:find("returnClaim = true", 1, true) ~= nil and svc:find("DataService.canCredit(player)", 1, true) ~= nil
	)
	check(
		"serveur : ecriture avant credit, annulation exacte si echec",
		svc:find("ReturnCalendar.undo(rec.State, result.receipt)", 1, true) ~= nil
	)
	check(
		"serveur : cadence propre au calendrier",
		svc:find("ReturnCalendar.CLAIM_INTERVAL", 1, true) ~= nil and RC.CLAIM_INTERVAL >= 0.5
	)
	check("serveur : pastille calculee par le serveur", svc:find("function ZooService.calendarBadge", 1, true) ~= nil)
end

-- 10. SAUVEGARDES ----------------------------------------------------------------------------------------------------------
do
	-- ancienne sauvegarde (champ calendar sans serie)
	local old = {
		version = ZooState.VERSION,
		calendar = { start = T0, cycle = 1, claimed = { ["1"] = true }, rewarded = { ["1"] = true } },
	}
	local s = ZooSave.deserialize(old, T0 + DAY + 5)
	check(
		"ancienne sauvegarde : chargee, serie a 0",
		s.calendar.streak == 0 and s.calendar.lastDay == 0 and s.calendar.lastAt == 0
	)
	check(
		"ancienne sauvegarde : jour 1 deja pris, jour 2 reclamable",
		RC.claim(s, 1, T0 + DAY + 5).reason == "already_claimed" and RC.claim(s, 2, T0 + DAY + 6).ok
	)
	local back = ZooSave.deserialize(ZooSave.serialize(s), T0 + DAY + 10)
	check(
		"aller-retour : serie et horloge conservees",
		back.calendar.streak == 1 and back.calendar.lastAt == T0 + DAY + 6 and back.calendar.lastDay == 2
	)
	check("aller-retour : pas de double reclamation", RC.claim(back, 2, T0 + DAY + 20).reason == "already_claimed")
	-- valeurs hostiles
	local bad = ZooSave.deserialize({
		version = ZooState.VERSION,
		calendar = { start = T0, cycle = 1, streak = -5, lastDay = "x", lastAt = 0 / 0, best = 1e99 },
	}, T0)
	check(
		"valeurs hostiles assainies",
		bad.calendar.streak == 0 and bad.calendar.lastDay == 0 and bad.calendar.lastAt == 0 and bad.calendar.best <= 1e6
	)
	-- fusion : la reclamation la plus recente l'emporte
	local a, b = fresh(), fresh()
	RC.claim(a, 1, T0 + 10)
	RC.claim(b, 1, T0 + 10)
	RC.claim(b, 2, T0 + DAY + 10)
	local merged = ZooSave.deserialize((ZooSave.merge(a, ZooSave.serialize(b), T0 + DAY + 20)), T0 + DAY + 20)
	check(
		"fusion : serie de la reclamation la plus recente, jours reunis",
		merged.calendar.streak == 2
			and merged.calendar.lastAt == T0 + DAY + 10
			and merged.calendar.rewarded["2"] == true
	)
end

-- 11. VUE, PASTILLE, TUTORIEL, DRAPEAUX ----------------------------------------------------------------------------------
do
	local s = fresh()
	local v = RC.view(s, T0 + 2 * DAY + 3600, 1)
	check("vue : aujourd'hui = jour 3, mis en evidence", v.Today == 3 and v.Days[3].Today and not v.Days[2].Today)
	check("vue : 3 jours a reclamer", v.Ready == 3 and v.Days[1].Status == "ready" and v.Days[4].Status == "locked")
	check(
		"vue : prochain jour dans 23 h (horloge serveur)",
		v.NextDayIn == DAY - 3600 and v.ServerTime == T0 + 2 * DAY + 3600
	)
	check(
		"vue : heure serveur UTC",
		RC.utcText(v.ServerTime) == "16:00 UTC" and RC.durationText(v.NextDayIn) == "23 h 00 min"
	)
	check(
		"vue : decor offert nomme, jour 30 exclusif",
		v.Days[1].Decor == "Clôture en bois" and v.Days[30].Exclusive == "Arche du grand rodéo"
	)
	check("vue : jour par defaut = aujourd'hui", RC.defaultDay(v) == 3)
	check(
		"bouton : texte avec pieces et decor",
		(RC.buttonText(v, 1)):find("+40 pièces + Clôture en bois", 1, true) ~= nil
	)
	check(
		"pastille : rouge si un jour est a reclamer",
		MenuModel.hubBadges({ Calendar = { Ready = 1 } }).Calendar == true
	)
	check(
		"pastille : eteinte sinon",
		MenuModel.hubBadges({ Calendar = { Ready = 0 } }).Calendar == false
			and MenuModel.hubBadges({}).Calendar == false
	)
	check(
		"tracker : cadeau du jour pointe la tuile Calendrier",
		HubGuide.tracker({}, { Calendar = true }).Target == "Calendar"
	)
	local card = nil
	for _, c in ipairs(HubGuide.CARDS) do
		if c.Id == "Calendar" then
			card = c
		end
	end
	check(
		"tutoriel des menus : carte « Calendrier » sur la tuile",
		card ~= nil and card.Target == "Calendar" and #card.Text <= HubGuide.MAX_TEXT
	)
	local tile = false
	for _, def in ipairs(HudLayout.HubButtons) do
		tile = tile or (def.Id == "Calendar" and def.Label == "Calendrier")
	end
	check("tuile « Calendrier » dans la colonne du bateau", tile)
	check("zoo avance toujours masque (ZOO_TABS_ADVANCED = false)", Launch.on("ZOO_TABS_ADVANCED") == false)
end

-- 12. MISE EN PAGE DU PANNEAU (4 tailles) --------------------------------------------------------------------------------
for _, sz in ipairs({
	{ 360, 640, "telephone portrait" },
	{ 844, 390, "telephone paysage" },
	{ 1024, 768, "tablette" },
	{ 1920, 1080, "PC" },
}) do
	local w, h, name = sz[1], sz[2], sz[3]
	for _, top in ipairs({ 36, 58 }) do
		local tag = string.format("%s %dx%d barre %d", name, w, h, top)
		local P = HudLayout.panel(w, h, { top = top }, { frac = 0.62, maxW = 760, maxH = 720 })
		local L = RC.layout(P.Body.w, P.Body.h, P.ButtonH, P.BodySize)
		check(
			tag .. " : panneau sous la barre Roblox et dans l’ecran",
			P.y >= top and P.x >= 0 and P.right <= w and P.bottom <= h
		)
		check(tag .. " : croix >= 48 px", P.Close.w >= 48 and P.Close.h >= 48)
		check(
			tag .. " : infos, grille, bouton empiles sans chevauchement",
			L.Info.bottom <= L.Grid.y and L.Grid.bottom <= L.Button.y and not HudLayout.overlaps(L.Info, L.Grid)
		)
		check(tag .. " : tout dans le corps du panneau", L.Button.bottom <= P.Body.h and L.Grid.right <= P.Body.w)
		check(tag .. " : cases >= 44 px, bouton >= 48 px", L.Cell >= 44 and L.CellH >= 44 and L.Button.h >= 48)
		local last = RC.cellRect(L, 30)
		local widest = 0
		for d = 1, 30 do
			widest = math.max(widest, RC.cellRect(L, d).right)
		end
		check(
			tag .. " : 30 cases dans la largeur, canevas defilant suffisant",
			widest <= L.Grid.w and last.bottom <= L.CanvasH
		)
		check(tag .. " : grille visible (>= 1 rangee)", L.Grid.h >= L.CellH)
		check(tag .. " : textes >= 16 px", L.TextSize >= 16 and P.TitleSize >= 24)
	end
end

print(string.format("calendrier : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
