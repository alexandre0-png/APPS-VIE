-- Tests Lune des REGLES DE BASE (obsidian-studio/Jeux/Jeu-2-Rodeo-REGLES-DE-BASE.md, section A) : on meurt dans trois cas
-- et seulement ceux-la : (a) rater un animal, (b) percuter un animal sauvage sans le chevaucher, (c) percuter un obstacle.
-- La colere ne tue jamais. Dans le tutoriel, on ne perd jamais. Logique PURE (Rules) + controles textuels du serveur.
local fs = require("@lune/fs")
local process = require("@lune/process")
local cfg = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")
local RunSummary = require("../src/ReplicatedStorage/WildRush/RunSummary")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local animals = AnimalConfig.Animals
local buffalo, zebra = animals.Buffalo, animals.Zebra

-- 1. Exactement trois causes de mort (+ le boss, qui est un animal : cause b)
do
	check("cause a : rater un animal", Rules.isDeath("Missed"))
	check("cause b : percuter un animal", Rules.isDeath("Animal"))
	check("cause c : percuter un obstacle", Rules.isDeath("Obstacle"))
	check("le boss est un animal (cause b)", Rules.isDeath("Boss"))
	check("la colere ne tue jamais", not Rules.isDeath("Anger") and not Rules.isDeath("Tantrum"))
	check(
		"fin du tutoriel / erreur / sortie : pas une mort",
		not Rules.isDeath("TutorialDone") and not Rules.isDeath("Quit")
	)
	check("raison nil : pas une mort", not Rules.isDeath(nil))
	local n = 0
	for _ in pairs(Rules.DEATHS) do
		n += 1
	end
	check("table des morts : 3 causes de base + boss", n == 4)
	check("endReason : choc obstacle", Rules.endReason(true, false) == "Obstacle")
	check("endReason : choc animal", Rules.endReason(false, true) == "Animal")
	check("endReason : rien", Rules.endReason(false, false) == nil)
	check("colere pleine : secousse, jamais une fin", select(2, Rules.stepAnger(1e9, 1, buffalo)) == true)
end

-- 2. Collision avec un animal sauvage (cause b)
do
	local spec = { X = 0, Z = -50, Name = "Zebra" }
	-- retours v98 S6 : a 3 studs (corps a peine en contact, museau contre croupe) c'est un effleurement ; l'impact
	-- frontal mortel se verifie a 2 studs (corps qui s'emboitent au coeur)
	check("animal droit devant, impact frontal : choc", Rules.animalHit(0, -50 + 2, buffalo, spec, zebra, cfg))
	check(
		"animal droit devant, simple contact de bout (3 studs) : pas de choc (S6)",
		not Rules.animalHit(0, -50 + 3, buffalo, spec, zebra, cfg)
	)
	check("animal loin devant : pas de choc", not Rules.animalHit(0, -30, buffalo, spec, zebra, cfg))
	check(
		"animal dans le couloir voisin (8 studs) : pas de choc",
		not Rules.animalHit(8, -50, buffalo, spec, zebra, cfg)
	)
	check("entrees invalides : pas de choc ni d'erreur", not Rules.animalHit(0 / 0, -50, buffalo, spec, zebra, cfg))

	local base = { Taken = false, Flying = false, Charging = false, Tutorial = false, Scripted = false }
	local function with(t)
		local c = table.clone(base)
		for k, v in pairs(t) do
			c[k] = v
		end
		return c
	end
	check("animal sauvage percute au sol : il tue", Rules.animalContact(base) == "kill")
	check("animal deja capture : ne tue pas", Rules.animalContact(with({ Taken = true })) == nil)
	check("en vol : pas de choc (l'atterrissage decide)", Rules.animalContact(with({ Flying = true })) == nil)
	check(
		"charge reussie de la monture : l'animal est pousse",
		Rules.animalContact(with({ Charging = true })) == "push"
	)
	check("tutoriel : on ne perd jamais", Rules.animalContact(with({ Tutorial = true })) == nil)
	check("animal scripte (lecon) : jamais mortel", Rules.animalContact(with({ Scripted = true })) == nil)
	check("juste apres un atterrissage : pas de choc", Rules.animalContact(with({ Landing = true })) == nil)
end

-- 3. Ecran de fin : une raison lisible pour chaque cause
do
	check(
		"titre : animal",
		RunSummary.title("Animal") == RunSummary.Reasons.Animal and RunSummary.Reasons.Animal ~= nil
	)
	check("titre : obstacle", RunSummary.title("Obstacle") ~= "FIN DE COURSE")
	check("titre : rate", RunSummary.title("Missed") ~= "FIN DE COURSE")
end

-- 4. Serveur (lecture du source) : la boucle de course applique ces regles
do
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check("serveur : collisions avec les animaux sauvages", server:find("Rules.animalContact", 1, true) ~= nil)
	check(
		"serveur : une seule definition de la mort (Rules.isDeath)",
		server:find("Rules.isDeath(reason)", 1, true) ~= nil
	)
	check(
		"serveur : plus de liste de raisons recopiee",
		server:find('reason == "Obstacle" or reason == "Boss" or reason == "Missed"', 1, true) == nil
	)
	check("serveur : tutoriel remis en selle apres un rate", server:find("remountAfterMiss(run", 1, true) ~= nil)
	check(
		"serveur : tutoriel indulgent (zone d'accroche et plongeon agrandis)",
		server:find("RangeMult = Flight.RANGE_MULT_MAX", 1, true) ~= nil
	)
	check(
		"serveur : choc dans le tutoriel = reprise gratuite",
		server:find("tutorialRetry(run, reason)", 1, true) ~= nil
	)
	-- fusion lot B : la colere projette parfois le cavalier ; une retombee sans animal apres une projection ne fait pas perdre
	check(
		"serveur : projection par la colere marquee",
		server:find("run.Flight.Thrown = throwMult ~= nil", 1, true) ~= nil
	)
	check(
		"serveur : retombee apres projection = remis en selle (la colere ne tue jamais)",
		server:find("run.Tutorial or run.Protect or (run.Flight and run.Flight.Thrown)", 1, true) ~= nil
	)
	-- audit d'integration, revu v98 S13 : un ecart IMPOSE par la colere (pique d'oiseau, ruade) ne fait JAMAIS percuter un
	-- obstacle ou un animal (il est refuse s'il cree un contact : AngerProfiles.safeShift) ; il ne donne plus aucune
	-- protection (avant : oiseau en colere = 2,5 s d'invulnerabilite, exploitable). Seule la projection (vol Thrown)
	-- efface ce qu'elle touche.
	local AngerProfiles = require("../src/ReplicatedStorage/WildRush/AngerProfiles")
	local wobble = AngerProfiles.start("Vulture", animals.Vulture)
	check("colere oiseau : oscillation en cours = deplacement impose", AngerProfiles.drifting(wobble))
	check(
		"colere buffle (ruade) : ecarts lateraux imposes (v98)",
		AngerProfiles.drifting(AngerProfiles.start("Buffalo"))
	)
	check("aucune colere : pas de deplacement impose", not AngerProfiles.drifting(nil))
	local ended = AngerProfiles.step(wobble, 99)
	check("oscillation terminee : plus de deplacement impose", not AngerProfiles.drifting(ended))
	-- safeShift : un obstacle a x >= 3 ; l'ecart qui y menerait est refuse, l'ecart libre est applique
	local function wall(x)
		return x >= 3
	end
	check("safeShift : ecart libre applique", AngerProfiles.safeShift(0, 1, wall) == 1)
	check(
		"safeShift : ecart vers un obstacle refuse (la colere ne tue jamais)",
		AngerProfiles.safeShift(2.5, 1, wall) == 2.5
	)
	check(
		"safeShift : contact du fait du joueur : la colere ne l'en sort pas (aucune immunite)",
		AngerProfiles.safeShift(3.5, -1, wall) == 3.5
	)
	check("safeShift : entrees invalides = position inchangee", AngerProfiles.safeShift(1, 0 / 0, wall) == 1)
	-- simulation : ruades et piques de TOUTES les especes, cavalier immobile a 0,2 stud d'un mur : jamais de contact cree
	local touched = 0
	for id in pairs(AngerProfiles.Table) do
		local fx, x = AngerProfiles.start(id, animals[id]), 2.8
		while fx do
			x = AngerProfiles.safeShift(x, AngerProfiles.wobbleVel(fx) * (1 / 60), wall)
			if wall(x) then
				touched += 1
			end
			fx = AngerProfiles.step(fx, 1 / 60)
		end
	end
	check("colere de chaque espece : aucun contact cree par un ecart impose", touched == 0)
	check(
		"serveur : obstacle touche pendant une projection = efface, jamais mortel",
		server:find("elseif run.Flight and run.Flight.Thrown then", 1, true) ~= nil
	)
	check(
		"serveur : la colere ne protege plus (aucune immunite d'oscillation)",
		server:find("AngerProfiles.drifting(run.AngerFx)", 1, true) == nil
			and server:find("Protected = run.Protect ~= nil,", 1, true) ~= nil
	)
	check(
		"serveur : ecarts imposes par la colere filtres par safeShift",
		server:find("AngerProfiles.safeShift(run.X", 1, true) ~= nil
	)
	check(
		"ecran de fin : cause (a) nommee « animal rate »",
		RunSummary.title("Missed"):find("ANIMAL RAT", 1, true) ~= nil
	)
end

-- 5. R9 : plus aucun marqueur rouge « ! » / « ? » pres des obstacles (DangerFX et DangerMarker supprimes)
do
	check("R9 : module DangerMarker supprime", not fs.isFile("src/ReplicatedStorage/WildRush/DangerMarker.lua"))
	check("R9 : module DangerFX supprime", not fs.isFile("src/StarterPlayer/StarterPlayerScripts/DangerFX.lua"))
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	check("R9 : client sans cablage DangerFX", client:find("DangerFX", 1, true) == nil)
	-- fluidite (A) : les oiseaux perches (AmbientFauna) sont supprimes ; plus aucun decor ne lit les obstacles cote client
	check(
		"R9 : faune d'ambiance supprimee (plus d'oiseau perche)",
		not fs.isFile("src/StarterPlayer/StarterPlayerScripts/AmbientFauna.lua")
	)
end

print(string.format("reglesmort : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
