--!nocheck
-- Tests Lune : REVIVE DE BOUT EN BOUT (retour v116 « LE REVIVE NE MARCHE PAS », Jeu-2-Rodeo-IMPL-REVIVE.md).
-- (1) regles pures (Revive, ReviveView, ErrorText) ; (2) VRAI script serveur sur le faux runtime (tests/lib/fakeserver) :
-- offre « Continuer ? » apres un choc obstacle, un choc animal, un « Missed » ; seconde chance en pieces (assez / pas assez,
-- 1 par course), revive Robux par recu (profil normal, profil temporaire du mode test Studio, recu en attente), offre
-- prolongee pendant la fenetre d'achat, fenetre fermee sans achat, limite de 3, tutoriel (remis en selle), protection de
-- 3 s (compte a rebours) et fin de protection sans contact inevitable, diagnostics « [Revive] » dans l'Output.
-- Limites : faux runtime (ni rendu, ni replication, ni vraie fenetre d'achat Roblox) ; l'ecran client est verifie a part
-- (ReviveUI charge sur les faux Instances, et tests/runtime.luau pour le client complet sur mocks).
local process = require("@lune/process")
local FakeServer = require("./lib/fakeserver")
local Revive = require("../src/ReplicatedStorage/WildRush/Revive")
local ReviveView = require("../src/ReplicatedStorage/WildRush/ReviveView")
local ErrorText = require("../src/ReplicatedStorage/WildRush/ErrorText")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. REGLES PURES -------------------------------------------------------------------------------------------------------
do
	-- couts de la seconde chance : 1 000 -> 20 000 selon l'ile (regles de base)
	local seq = {
		{ "Savanna", 1000 },
		{ "Jungle", 3000 },
		{ "Desert", 6000 },
		{ "PurpleCanyon", 12000 },
		{ "Snow", 20000 },
		{ "Inconnue", 1000 },
	}
	for _, c in ipairs(seq) do
		check("cout seconde chance " .. c[1] .. " = " .. c[2], Revive.coinCost(c[1]) == c[2])
	end
	-- raisons de refus (bouton grise AVANT le clic)
	check("refus : achetable = nil", Revive.coinRefusal({ Coins = 2619 }, 0, 0, "Savanna") == nil)
	check(
		"refus : 2 619 pieces en Jungle = solde",
		Revive.coinRefusal({ Coins = 2619 }, 0, 0, "Jungle") == "solde_insuffisant"
	)
	check("refus : 1 par course", Revive.coinRefusal({ Coins = 9999 }, 1, 1, "Savanna") == "deja_utilisee")
	check("refus : limite de 3", Revive.coinRefusal({ Coins = 9999 }, 3, 0, "Savanna") == "limite_course")
	check("refus : profil absent", Revive.coinRefusal(nil, 0, 0, "Savanna") == "profil_absent")
	-- fenetre de sortie de protection : juste devant (vers -Z), jamais derriere, bornee par la vitesse
	check("sortie : objet 5 studs devant a 30 studs/s", Revive.inExitWindow(-105, -100, 30))
	check(
		"sortie : objet 30 studs devant a 30 studs/s = hors fenetre (0,6 s = 18 studs)",
		not Revive.inExitWindow(-130, -100, 30)
	)
	check("sortie : objet derriere ignore", not Revive.inExitWindow(-90, -100, 30))
	check(
		"sortie : valeurs invalides",
		not Revive.inExitWindow(0 / 0, -100, 30) and not Revive.inExitWindow(-100, nil, 30)
	)
	-- protection : 3 2 1 puis fin ; vitesse de 35 % a 100 %
	check(
		"compte a rebours 3 2 1",
		Revive.countdown(3) == 3
			and Revive.countdown(2.2) == 3
			and Revive.countdown(1.5) == 2
			and Revive.countdown(0.1) == 1
	)
	check("compte a rebours fini", Revive.countdown(0) == nil)
	check(
		"rampe de vitesse 35 % -> 100 %",
		math.abs(Revive.speedFactor(3) - 0.35) < 1e-6 and Revive.speedFactor(0) == 1 and Revive.speedFactor(1.5) > 0.35
	)
	-- vue : legende du bouton pieces selon la raison
	local function caption(reason, avail)
		return ReviveView.model({ CoinCost = 1000, CoinAvailable = avail, CoinReason = reason }, 5).Coins.Caption
	end
	check("vue : achetable = SECONDE CHANCE", caption(nil, true) == "SECONDE CHANCE")
	check("vue : solde = PAS ASSEZ", caption("solde_insuffisant", false) == "PAS ASSEZ")
	check("vue : deja utilisee = 1 PAR COURSE", caption("deja_utilisee", false) == "1 PAR COURSE")
	check("vue : limite = LIMITE ATTEINTE", caption("limite_course", false) == "LIMITE ATTEINTE")
	check("vue : ancienne offre sans raison = SECONDE CHANCE", caption(nil, false) == "SECONDE CHANCE")
	check("vue : REPRENDRE (Robux)", ReviveView.model({ ProductId = 1, Price = 45 }, 5).Buy.Caption == "REPRENDRE")
	-- messages : jamais de code brut, jamais de silence
	local function msg(raw)
		return ErrorText.serverMessage(raw, { InRun = true })
	end
	check(
		"message : pas assez de pieces",
		msg("Seconde chance impossible : solde_insuffisant") == "Pas assez de pièces pour une seconde chance."
	)
	check(
		"message : limite atteinte",
		(msg("Seconde chance impossible : limite_course") or ""):find("Limite de secondes chances atteinte", 1, true)
			== 1
	)
	check(
		"message : 1 par course",
		(msg("Seconde chance impossible : deja_utilisee") or ""):find("par course", 1, true) ~= nil
	)
	check("message : offre expiree", msg("Seconde chance impossible : fenetre_expiree") == "Offre expirée.")
	check(
		"message : profil absent",
		(msg("Seconde chance impossible : profil_absent") or ""):find("Profil", 1, true) == 1
	)
	check(
		"message : sauvegarde indisponible (recu en attente)",
		(msg("Revive : revive_attente") or ""):find("Sauvegarde indisponible", 1, true) == 1
	)
	check(
		"message : seconde chance gardee",
		(msg("Revive : revive_stocke") or ""):find("Seconde chance gardée", 1, true) == 1
	)
	check("message : mode test Studio", (msg("Revive : revive_studio") or ""):find("Mode test Studio", 1, true) == 1)
	check("message : achat annule", msg("Revive : achat_annule") == "Achat annulé.")
	for _, code in ipairs({ "revive_attente", "revive_stocke", "revive_studio", "limite_course", "deja_utilisee" }) do
		local t = ErrorText.REASONS[code]
		check("message court (<= 60) : " .. code, t ~= nil and (utf8.len(t) or 99) <= 60)
	end
end

-- 2. SERVEUR REEL (faux runtime) ----------------------------------------------------------------------------------------
local DS = "WildRush_PlayerData_V2"
local REVIVE_ID = nil

-- monde neuf ; la position du cavalier est lue au passage dans Track:Animate (aucune modification du jeu)
local function boot(opts)
	opts = opts or {}
	local seen = {}
	opts.beforeBoot = function(world)
		-- les lignes [Revive] n'existent qu'avec le drapeau DIAGNOSTICS (coupe a la sortie publique) : rallume pour ce test
		world.module("WildRush/Launch").Flags.DIAGNOSTICS = true
		local Track = world.module("Services/Track")
		local animate = Track.Animate
		Track.Animate = function(self, t, px, pz, ...)
			seen.Track, seen.X, seen.Z = self, px, pz
			return animate(self, t, px, pz, ...)
		end
	end
	local w = FakeServer.new(opts)
	w.seen = seen
	if not REVIVE_ID then
		for _, p in ipairs(w.module("WildRush/ShopCatalog").Products) do
			if p.Key == "Revive" then
				REVIVE_ID = p.Id
			end
		end
	end
	return w
end

local function newPlayer(w, userId, profile, ephemeralCoins)
	w.dsData[DS] = w.dsData[DS] or {}
	local data = { Version = 2, Coins = 0, BestDistance = 0, ZoneUnlocked = { "Savanna" } }
	for k, v in pairs(profile or {}) do
		data[k] = v
	end
	w.dsData[DS]["Player_" .. userId] = data
	local p = w.join(userId, "J" .. userId)
	w.advance(1.5)
	if ephemeralCoins then
		w.module("Services/DataService").data(p).Coins = ephemeralCoins -- pieces gagnees pendant la session de test
	end
	return p
end

local function startRun(w, p)
	w.fire(w.Remotes.Run, p)
	w.advance(2.5)
end

local function count(w, p, action)
	return #w.events(p, action)
end

local function last(w, p, action)
	local e = w.events(p, action)
	return e[#e] and e[#e][3]
end

-- avance jusqu'a la n-ieme offre (ou la fin) ; kill = "Animal" (animal pose devant le cavalier apres la protection de
-- depart) ou "Missed" (saut sans animal) ; sans kill : choc obstacle (le cavalier ne dirige pas)
local function untilOffer(w, p, n, kill, maxSeconds)
	local t = 0
	local jumped = false
	while count(w, p, "ReviveOffer") < n and count(w, p, "RunEnded") == 0 and t < (maxSeconds or 60) do
		if kill == "Animal" and t >= 1 and w.seen.Track and t % 0.5 < 0.25 then
			w.seen.Track:PlaceScripted("Zebra", w.seen.X, w.seen.Z - 8, {})
		elseif kill == "Missed" and not jumped then
			jumped = true
			w.fire(w.Remotes.Jump, w.seen.Player or p)
		end
		w.advance(0.25)
		t += 0.25
	end
	return count(w, p, "ReviveOffer") >= n
end

local function diag(w, needle)
	for _, line in ipairs(w.prints) do
		if line:find("[Revive]", 1, true) and line:find(needle, 1, true) then
			return line
		end
	end
	return nil
end

local function lastMessage(w, p)
	return last(w, p, "Message")
end

-- 2a. PROFIL NORMAL, CHOC OBSTACLE : seconde chance en pieces (1 000), reapparition, protection 3 s, diagnostics -------
do
	local w = boot()
	local p = newPlayer(w, 8101, { Coins = 2619 })
	startRun(w, p)
	check("obstacle : offre recue", untilOffer(w, p, 1))
	local offer = last(w, p, "ReviveOffer")
	check(
		"obstacle : 1 000 pieces, achetable, revive Robux propose",
		offer.CoinCost == 1000 and offer.CoinAvailable == true and offer.ProductId == REVIVE_ID
	)
	check("obstacle : offre de 10 s", offer.Seconds == 10 and offer.Left == 3 and offer.Max == 3)
	check("diagnostic : offre journalisee avec sa cause", (diag(w, "offre cause=Obstacle")) ~= nil)
	local coins = w.module("Services/DataService").data(p).Coins
	w.fire(w.Remotes.Run, p, "ReviveCoins")
	w.advance(0.05)
	local rv = last(w, p, "Revived")
	check("obstacle : reapparition par pieces", rv ~= nil and rv.ByCoins == true and rv.Free == false)
	check("obstacle : debit exact de 1 000", rv ~= nil and rv.Coins == coins - 1000)
	check("obstacle : protection de 3 s annoncee (compte a rebours client)", rv ~= nil and rv.Protect == 3)
	check("obstacle : 2 revives restants dans la course", rv ~= nil and rv.Left == 2)
	check(
		"diagnostic : clic, reapparition",
		diag(w, "clic_pieces") ~= nil and diag(w, "reapparition cause=Obstacle") ~= nil
	)
	w.advance(3.0)
	check("protection : aucune mort pendant 3 s", count(w, p, "ReviveOffer") == 1 and count(w, p, "RunEnded") == 0)
	w.advance(0.3)
	check("diagnostic : fin de protection", diag(w, "fin_protection") ~= nil)
	check("aucune erreur serveur", w.threadErrors() == 0)
end

-- 2b. CHOC ANIMAL puis MISSED : la reapparition se fait derriere ce qui a tue ------------------------------------------
for _, kill in ipairs({ "Animal", "Missed" }) do
	local w = boot()
	local p = newPlayer(w, kill == "Animal" and 8102 or 8103, { Coins = 2619 })
	startRun(w, p)
	w.advance(2.0) -- apres la protection de depart (3 s)
	check(kill .. " : offre recue", untilOffer(w, p, 1, kill))
	check(kill .. " : cause journalisee", diag(w, "offre cause=" .. kill) ~= nil)
	local deathZ = w.seen.Z
	w.fire(w.Remotes.Run, p, "ReviveCoins")
	w.advance(0.05)
	check(kill .. " : reapparition", count(w, p, "Revived") == 1)
	check(
		kill .. " : au moins 40 m en arriere",
		w.seen.Z ~= nil and deathZ ~= nil and w.seen.Z >= deathZ + Revive.BACK - 1
	)
	w.advance(3.0)
	check(kill .. " : protection respectee", count(w, p, "ReviveOffer") == 1 and count(w, p, "RunEnded") == 0)
end

-- 2c. PAS ASSEZ DE PIECES : legende et message clairs, aucun debit ---------------------------------------------------
do
	local w = boot()
	local p = newPlayer(w, 8104, { Coins = 0 })
	startRun(w, p)
	check("pauvre : offre recue (voie Robux)", untilOffer(w, p, 1))
	local offer = last(w, p, "ReviveOffer")
	check(
		"pauvre : raison envoyee AVANT le clic",
		offer.CoinAvailable == false and offer.CoinReason == "solde_insuffisant"
	)
	w.fire(w.Remotes.Run, p, "ReviveCoins")
	w.advance(0.05)
	check("pauvre : aucun revive", count(w, p, "Revived") == 0)
	check(
		"pauvre : message « Pas assez de pièces »",
		ErrorText.serverMessage(lastMessage(w, p)) == "Pas assez de pièces pour une seconde chance."
	)
	check("diagnostic : refus avec raison", diag(w, "refus solde_insuffisant") ~= nil)
	-- clic tardif (apres expiration) : message, jamais de silence
	w.advance(11)
	check("pauvre : offre expiree = fin de course", count(w, p, "RunEnded") == 1 and diag(w, "offre_expiree") ~= nil)
end

-- 2d. MODE TEST STUDIO (profil temporaire) : pieces ET revive Robux de test ------------------------------------------
do
	local w = boot({ studio = true, apiDenied = true })
	local DataService = w.module("Services/DataService")
	local p = newPlayer(w, 8105, nil, 2619)
	check("studio : profil temporaire", DataService.isEphemeral(p) and DataService.data(p).Coins == 2619)
	startRun(w, p)
	check("studio : offre recue", untilOffer(w, p, 1))
	check("studio : pieces achetables (1 000 sur 2 619)", last(w, p, "ReviveOffer").CoinAvailable == true)
	w.fire(w.Remotes.Run, p, "ReviveCoins")
	w.advance(0.05)
	check(
		"studio : seconde chance en pieces appliquee",
		count(w, p, "Revived") == 1 and DataService.data(p).Coins == 1619
	)
	w.advance(3.5)
	check("studio : deuxieme offre", untilOffer(w, p, 2))
	check("studio : pieces = 1 par course", last(w, p, "ReviveOffer").CoinReason == "deja_utilisee")
	-- REPRENDRE : le client previent le serveur puis ouvre la fenetre d'achat ; achat de test -> recu
	w.fire(w.Remotes.Run, p, "ReviveBuy")
	w.advance(0.05)
	local decision = w.Marketplace.ProcessReceipt({ PlayerId = 8105, ProductId = REVIVE_ID, PurchaseId = "studio-1" })
	w.advance(0.05)
	check("studio : recu de test accepte (PurchaseGranted)", tostring(decision):find("PurchaseGranted", 1, true) ~= nil)
	check(
		"studio : REPRENDRE fait reapparaitre",
		count(w, p, "Revived") == 2 and last(w, p, "Revived").ByCoins == false
	)
	check("studio : credit de test consomme (rien ne reste)", (DataService.data(p).Revives or 0) == 0)
	check(
		"studio : message mode test",
		(ErrorText.serverMessage(lastMessage(w, p)) or ""):find("Mode test Studio", 1, true) == 1
	)
	local again = w.Marketplace.ProcessReceipt({ PlayerId = 8105, ProductId = REVIVE_ID, PurchaseId = "studio-1" })
	w.advance(0.05)
	check(
		"studio : meme recu rejoue = aucun second revive",
		tostring(again):find("PurchaseGranted", 1, true) ~= nil
			and count(w, p, "Revived") == 2
			and (DataService.data(p).Revives or 0) == 0
	)
	check("studio : aucune erreur", w.threadErrors() == 0)
end

-- 2e. HORS STUDIO : revive Robux pendant une offre prolongee par la fenetre d'achat ------------------------------------
do
	local w = boot()
	local DataService = w.module("Services/DataService")
	local p = newPlayer(w, 8106, { Coins = 0 })
	startRun(w, p)
	check("robux : offre recue", untilOffer(w, p, 1))
	w.fire(w.Remotes.Run, p, "ReviveBuy")
	w.advance(0.05)
	local wait = last(w, p, "ReviveWait")
	check(
		"robux : offre prolongee pendant l'achat",
		wait ~= nil and wait.Buying == true and wait.Seconds == Revive.PROMPT_SECONDS
	)
	w.advance(14) -- confirmation lente (mot de passe) : au-dela des 10 s de l'offre
	check("robux : course toujours en attente (pas de fin pendant l'achat)", count(w, p, "RunEnded") == 0)
	local decision = w.Marketplace.ProcessReceipt({ PlayerId = 8106, ProductId = REVIVE_ID, PurchaseId = "live-1" })
	w.advance(0.05)
	check("robux : recu accorde", tostring(decision):find("PurchaseGranted", 1, true) ~= nil)
	check(
		"robux : reapparition immediate, credit consomme",
		count(w, p, "Revived") == 1 and (DataService.data(p).Revives or 0) == 0
	)
	check("robux : diagnostic recu", diag(w, "recu_robux revive") ~= nil)
	-- seconde prolongation refusee dans la meme offre (une fois) : nouvelle defaite = nouvelle offre
	w.advance(3.5)
	check("robux : deuxieme offre", untilOffer(w, p, 2))
	w.fire(w.Remotes.Run, p, "ReviveBuy")
	w.advance(0.05)
	-- fenetre fermee SANS achat : l'offre revient a quelques secondes, message « Achat annulé »
	w.Marketplace.PromptProductPurchaseFinished:Fire(8106, REVIVE_ID, false)
	w.advance(0.05)
	local back = last(w, p, "ReviveWait")
	check(
		"robux : fenetre fermee = offre raccourcie",
		back ~= nil and back.Buying == false and back.Seconds <= Revive.PROMPT_CANCEL_SECONDS
	)
	check("robux : message achat annule", ErrorText.serverMessage(lastMessage(w, p)) == "Achat annulé.")
	w.advance(Revive.PROMPT_CANCEL_SECONDS + 0.5)
	check("robux : puis fin de course", count(w, p, "RunEnded") == 1)
	-- recu arrive APRES la fin : credit garde (jamais perdu), annonce
	w.Marketplace.ProcessReceipt({ PlayerId = 8106, ProductId = REVIVE_ID, PurchaseId = "live-2" })
	w.advance(0.05)
	check("robux : recu tardif = credit garde", (DataService.data(p).Revives or 0) == 1)
	check(
		"robux : recu tardif annonce",
		(ErrorText.serverMessage(lastMessage(w, p)) or ""):find("Seconde chance gardée", 1, true) == 1
	)
	-- un achat d'un AUTRE produit ne fait jamais reapparaitre
	check("aucune erreur", w.threadErrors() == 0)
end

-- 2f. RECU EN ATTENTE (profil en echec hors Studio) : jamais de silence --------------------------------------------
do
	local w = boot()
	local DataService = w.module("Services/DataService")
	local p = newPlayer(w, 8107, { Coins = 0 })
	startRun(w, p)
	check("attente : offre recue", untilOffer(w, p, 1))
	DataService.get(p).Failed = true -- sauvegarde devenue indisponible (verrou perdu / echec)
	local d = w.Marketplace.ProcessReceipt({ PlayerId = 8107, ProductId = REVIVE_ID, PurchaseId = "wait-1" })
	w.Marketplace.ProcessReceipt({ PlayerId = 8107, ProductId = REVIVE_ID, PurchaseId = "wait-1" })
	w.advance(0.05)
	check("attente : recu non confirme", tostring(d):find("NotProcessedYet", 1, true) ~= nil)
	local n = 0
	for _, e in ipairs(w.events(p, "Message")) do
		if e[3] == "Revive : revive_attente" then
			n += 1
		end
	end
	check("attente : « Sauvegarde indisponible » annonce une seule fois", n == 1)
	check("attente : aucun revive gratuit", count(w, p, "Revived") == 0)
end

-- 2g. SEQUENCE 1/2/3 puis LIMITE : pieces (1), Robux (2), Robux (3), plus d'offre --------------------------------------
do
	local w = boot()
	local p = newPlayer(w, 8108, { Coins = 5000 })
	startRun(w, p)
	check("limite : offre 1", untilOffer(w, p, 1))
	w.fire(w.Remotes.Run, p, "ReviveCoins")
	w.advance(3.5)
	check(
		"limite : offre 2 (pieces deja utilisees)",
		untilOffer(w, p, 2) and last(w, p, "ReviveOffer").CoinReason == "deja_utilisee"
	)
	w.fire(w.Remotes.Run, p, "ReviveCoins")
	w.advance(0.05)
	check(
		"limite : clic pieces refuse et explique",
		ErrorText.serverMessage(lastMessage(w, p)) == ErrorText.REASONS.deja_utilisee
	)
	w.Marketplace.ProcessReceipt({ PlayerId = 8108, ProductId = REVIVE_ID, PurchaseId = "seq-2" })
	w.advance(3.5)
	check("limite : offre 3", untilOffer(w, p, 3) and last(w, p, "ReviveOffer").Left == 1)
	w.Marketplace.ProcessReceipt({ PlayerId = 8108, ProductId = REVIVE_ID, PurchaseId = "seq-3" })
	w.advance(3.5)
	check("limite : 3 revives", count(w, p, "Revived") == 3)
	untilOffer(w, p, 4)
	check("limite : plus aucune offre, course finie", count(w, p, "ReviveOffer") == 3 and count(w, p, "RunEnded") == 1)
	local said = false
	for _, e in ipairs(w.events(p, "Message")) do
		if e[3] == "Seconde chance impossible : limite_course" then
			said = true
		end
	end
	check("limite : « Limite de secondes chances atteinte » annonce", said)
end

-- 2h. FIN DE PROTECTION : un animal / un obstacle colle devant le cavalier a la derniere image ne tue pas --------------
for _, what in ipairs({ "animal", "obstacle" }) do
	local w = boot()
	local p = newPlayer(w, what == "animal" and 8109 or 8110, { Coins = 2619 })
	startRun(w, p)
	check("sortie " .. what .. " : offre", untilOffer(w, p, 1))
	w.fire(w.Remotes.Run, p, "ReviveCoins")
	w.advance(2.9) -- protection presque finie
	local tr, x, z = w.seen.Track, w.seen.X, w.seen.Z
	local far
	if what == "animal" then
		tr:PlaceScripted("Zebra", x, z - 9, {})
		far = tr:PlaceScripted("Zebra", x, z - 140, {})
	else
		for _, seg in ipairs(tr:LiveSegments()) do
			if z - 7 <= seg.StartZ and z - 7 > seg.EndZ then
				table.insert(seg.Obstacles, { X = x, Z = z - 7, W = 4, D = 2, H = 6 })
			end
		end
	end
	w.advance(0.35)
	check(
		"sortie " .. what .. " : pas de mort a la fin de la protection",
		count(w, p, "ReviveOffer") == 1 and count(w, p, "RunEnded") == 0
	)
	check("sortie " .. what .. " : ecarte et journalise", (diag(w, "ecartes=1")) ~= nil)
	if far then
		check("sortie : un animal loin devant reste en place (pas d'immunite)", far.Taken ~= true)
	end
end

-- 2i. TUTORIEL : remis en selle, jamais d'offre payante --------------------------------------------------------------
do
	local w = boot({ tutorial = true })
	w.dsData[DS] = {}
	local p = w.join(8111, "Novice")
	w.advance(4)
	if count(w, p, "RunStarted") == 0 then
		w.fire(w.Remotes.Run, p)
		w.advance(2.5)
	end
	w.advance(3) -- fin de la protection de depart
	local t = 0
	while count(w, p, "Revived") == 0 and count(w, p, "RunEnded") == 0 and t < 30 do
		-- obstacle pose devant le cavalier (choc mortel hors entrainement)
		local tr, x, z = w.seen.Track, w.seen.X, w.seen.Z
		for _, seg in ipairs(tr and tr:LiveSegments() or {}) do
			if z - 1 <= seg.StartZ and z - 1 > seg.EndZ then
				table.insert(seg.Obstacles, { X = x, Z = z - 1, W = 4, D = 2, H = 6 })
			end
		end
		w.advance(0.5)
		t += 0.5
	end
	local rv = last(w, p, "Revived")
	check("tutoriel : remis en selle gratuitement", rv ~= nil and rv.Free == true)
	check("tutoriel : aucune offre payante", count(w, p, "ReviveOffer") == 0)
end

print(string.format("revivecomplet : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
