-- Tests du tutoriel en 13 etapes (logique pure) : chaque etape ne se valide que par l'evenement serveur attendu,
-- evenements forges ignores, reprise, migration des anciens profils, profil vide, fusion monotone.
local process = require("@lune/process")
local Guide = require("../src/ReplicatedStorage/WildRush/Guide")
local TutorialCourse = require("../src/ReplicatedStorage/WildRush/TutorialCourse")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- Evenement valide pour chaque etape (avec les infos que le serveur fournit)
local VALID = {
	[1] = { "HubEntered", {} },
	[2] = { "ZooViewed", {} },
	[3] = { "ZooCollected", { Gained = 0 } },
	[4] = { "RunStarted", {} },
	[5] = { "Steered", { Offset = 12 } },
	[6] = { "ObstacleJumped", { Kind = "Fence" } },
	[7] = { "RopeThrown", { Species = "Hyena" } },
	[8] = { "MountChanged", { Species = "Hyena", Previous = "Buffalo" } },
	[9] = { "CourseFinished", { Length = 301 } },
	[10] = { "RecapAck", {} },
	[11] = { "PenPlaced", { Species = "Hyena" } },
	[12] = { "HabitatUpgraded", {} },
	[13] = { "FinishAck", {} },
}

-- STRUCTURE ----------------------------------------------------------------------------------------------------

check("13 etapes", #Guide.STEPS == 13 and Guide.COUNT == 13)
check("Profile.TUTORIAL_DONE = Guide.FINISHED", Profile.TUTORIAL_DONE == Guide.FINISHED and Guide.FINISHED == 14)
do
	local ids, events, ordered = {}, {}, true
	for i, step in ipairs(Guide.STEPS) do
		ids[step.Id] = true
		events[step.Event] = true
		ordered = ordered and step.Number == i and step.Event == VALID[i][1]
	end
	local nIds, nEvents = 0, 0
	for _ in pairs(ids) do
		nIds += 1
	end
	for _ in pairs(events) do
		nEvents += 1
	end
	check(
		"etapes numerotees dans l'ordre du cahier, identifiants et evenements uniques",
		ordered and nIds == 13 and nEvents == 13
	)
end
-- D11 : le tutoriel mentionne les caisses d'argent (plus de pieces au sol)
do
	local mentionsCrates = true
	for _, device in ipairs({ "Pc", "Touch", "Pad" }) do
		mentionsCrates = mentionsCrates and Guide.text(Guide.STEPS[9], device):find("caisses d'argent", 1, true) ~= nil
	end
	check("etape 9 (course) : cite les caisses d'argent sur tous les appareils", mentionsCrates)
	check(
		"etape 5 (se deplacer) : la fin cite les caisses d'argent non bloquantes",
		Guide.STEPS[5].Done:find("caisses d'argent", 1, true) ~= nil
			and Guide.STEPS[5].Done:find("sans t'arrêter", 1, true) ~= nil
	)
	check(
		"etape 3 (economie) : les pieces viennent aussi des caisses des courses",
		Guide.STEPS[3].Done:find("caisses d'argent", 1, true) ~= nil
	)
	local noGroundCoins = true
	for _, device in ipairs({ "Pc", "Touch", "Pad" }) do
		noGroundCoins = noGroundCoins and Guide.text(Guide.STEPS[9], device):find("ramasse des pièces", 1, true) == nil
	end
	check("etape 9 : plus de « ramasse des pieces » (pieces au sol supprimees)", noGroundCoins)
end
do
	local textOk = true
	for _, step in ipairs(Guide.STEPS) do
		for _, device in ipairs({ "Pc", "Touch", "Pad" }) do
			local t = Guide.text(step, device)
			textOk = textOk and type(t) == "string" and #t > 5 and #t < 200
		end
	end
	check("chaque etape a un texte court pour PC, tactile et manette", textOk)
	check(
		"etape 6 : texte PC = ESPACE, texte tactile = glisser vers le haut",
		Guide.text(Guide.STEPS[6], "Pc"):find("ESPACE") ~= nil
			and Guide.text(Guide.STEPS[6], "Touch"):find("haut") ~= nil
	)
	check(
		"etape 5 : PC = A / D, tactile = glisser",
		Guide.text(Guide.STEPS[5], "Pc"):find("A / D") ~= nil
			and Guide.text(Guide.STEPS[5], "Touch"):find("Glisse") ~= nil
	)
	check(
		"etape 7 : PC = E ou clic, tactile = doigt pose",
		Guide.text(Guide.STEPS[7], "Pc"):find("E") ~= nil and Guide.text(Guide.STEPS[7], "Touch"):find("doigt") ~= nil
	)
	check(
		"support inconnu : texte PC par defaut",
		Guide.text(Guide.STEPS[5], "Autre") == Guide.text(Guide.STEPS[5], "Pc")
	)
	check("aide : un rappel par etape", #Guide.helpEntries("Touch") == 13)
end

-- ENCHAINEMENT -------------------------------------------------------------------------------------------------

do
	local state = Guide.new()
	check("profil vide : etape 1, aucun drapeau", state.Step == 1 and #state.Flags == 0 and not Guide.finished(state))
	local fine = true
	for n = 1, 13 do
		local before = state
		local nextState, step = Guide.advance(state, VALID[n][1], VALID[n][2])
		fine = fine and step ~= nil and step.Number == n and nextState.Step == n + 1 and before.Step == n
		state = nextState
	end
	check(
		"l'enchainement des 13 evenements reels termine le tutoriel",
		fine and Guide.finished(state) and state.Step == 14
	)
	local again, step = Guide.advance(state, "HubEntered", {})
	check("tutoriel termine : tout evenement est ignore (ne se repete pas)", step == nil and again.Step == 14)
end

-- CHAQUE ETAPE NE SE VALIDE QUE PAR L'EVENEMENT ATTENDU ---------------------------------------------------------------

do
	local allOk = true
	for n = 1, 13 do
		local state = { Step = n, Flags = {}, Replays = 0, Species = "Hyena" }
		for m = 1, 13 do
			if m ~= n then
				local nextState, step = Guide.advance(state, VALID[m][1], VALID[m][2])
				if step ~= nil or nextState.Step ~= n then
					allOk = false
					print("  etape " .. n .. " validee par l'evenement de l'etape " .. m)
				end
			end
		end
	end
	check("une etape n'est jamais validee par l'evenement d'une autre etape (13 x 12 combinaisons)", allOk)
end

do
	-- evenements forges : anciens evenements client, valeurs de types incorrects
	local forged =
		{ "Lasso", "Ride", "Tamed", "Photo", "", "hubentered", "HubEntered ", 42, true, false, {}, "Ack", "Skip" }
	local clean = true
	for n = 1, 13 do
		local state = { Step = n, Flags = {}, Replays = 0, Species = "" }
		for _, f in ipairs(forged) do
			local nextState, step = Guide.advance(state, f, { Offset = 99, Length = 999, Species = "Hyena" })
			clean = clean and step == nil and nextState.Step == n
		end
		local nextState, step = Guide.advance(state, nil, nil)
		clean = clean and step == nil and nextState.Step == n
	end
	check("evenements forges, anciens identifiants et valeurs incorrectes : ignores a toutes les etapes", clean)
end

do
	-- controles propres a chaque etape (les informations viennent du serveur mais restent verifiees)
	local function advances(step, event, info, species)
		local _, s = Guide.advance({ Step = step, Flags = {}, Replays = 0, Species = species or "" }, event, info)
		return s ~= nil
	end
	check(
		"etape 5 : decalage trop faible refuse, suffisant accepte",
		not advances(5, "Steered", { Offset = 3 }) and advances(5, "Steered", { Offset = 8 })
	)
	check(
		"etape 5 : decalage absent ou texte refuse",
		not advances(5, "Steered", {}) and not advances(5, "Steered", { Offset = "12" })
	)
	check(
		"etape 8 : meme monture refusee, nouvelle espece acceptee",
		not advances(8, "MountChanged", { Species = "Buffalo", Previous = "Buffalo" })
			and advances(8, "MountChanged", { Species = "Hyena", Previous = "Buffalo" })
	)
	check(
		"etape 8 : une autre espece que celle de la lecon est refusee",
		not advances(8, "MountChanged", { Species = "Zebra", Previous = "Buffalo" }, "Hyena")
	)
	check(
		"etape 9 : arrivee trop courte refusee",
		not advances(9, "CourseFinished", { Length = 250 })
			and advances(9, "CourseFinished", { Length = TutorialCourse.LENGTH })
	)
	check(
		"etape 11 : enclos d'une autre espece refuse",
		not advances(11, "PenPlaced", { Species = "Zebra" }, "Hyena")
			and advances(11, "PenPlaced", { Species = "Hyena" }, "Hyena")
	)
	check("etape 9 : aucune info = refusee", not advances(9, "CourseFinished", nil))
end

do
	local state = { Step = 5, Flags = { "A" }, Replays = 2, Species = "Hyena" }
	local nextState = Guide.advance(state, "Steered", { Offset = 20 })
	check(
		"l'etat d'origine n'est jamais modifie",
		state.Step == 5
			and nextState ~= state
			and nextState.Flags ~= state.Flags
			and nextState.Species == "Hyena"
			and nextState.Replays == 2
	)
end

-- ACTIONS DU CLIENT (Ack / Skip) ---------------------------------------------------------------------------------------

do
	local ackSteps = {}
	for n = 1, 14 do
		local state = { Step = n, Flags = {}, Replays = 0, Species = "" }
		if Guide.clientEvent(state, "Ack") ~= nil then
			table.insert(ackSteps, n)
		end
	end
	check(
		"Ack accepte seulement aux etapes 10 (recapitulatif) et 13 (fin)",
		#ackSteps == 2 and ackSteps[1] == 10 and ackSteps[2] == 13
	)
	local clean = true
	for n = 1, 13 do
		local state = { Step = n, Flags = {}, Replays = 0, Species = "" }
		for _, action in ipairs({ "HubEntered", "RopeThrown", "Skip", "Practice", "ack", "", "FinishAck", "RecapAck" }) do
			clean = clean and Guide.clientEvent(state, action) == nil
		end
	end
	check("le client ne peut faire valider aucun evenement de gameplay (seul Ack existe)", clean)
	check(
		"Ack a l'etape 10 donne l'evenement du recapitulatif",
		Guide.clientEvent({ Step = 10, Flags = {}, Replays = 0, Species = "" }, "Ack") == "RecapAck"
	)
end

do
	local function canSkip(step, fails, elapsed)
		return Guide.canSkip(
			{ Step = step, Flags = {}, Replays = 0, Species = "" },
			{ Fails = fails, Elapsed = elapsed }
		)
	end
	check("PASSER : etapes d'explication (1 a 3) libres", canSkip(1, 0, 0) and canSkip(2, 0, 0) and canSkip(3, 0, 0))
	check(
		"PASSER : etapes de course refusees sans echecs",
		not canSkip(5, 0, 999) and not canSkip(6, 2, 999) and not canSkip(9, 0, 0)
	)
	check("PASSER : etapes de course apres 3 echecs", canSkip(5, 3, 0) and canSkip(7, 4, 0) and canSkip(9, 3, 0))
	check(
		"PASSER : etapes du zoo (11, 12) apres le delai",
		not canSkip(11, 0, 5) and canSkip(11, 0, 21) and canSkip(12, 0, Guide.SKIP_SECONDS)
	)
	check("PASSER : tutoriel termine, rien a passer", not canSkip(14, 9, 999))
	local state = { Step = 5, Flags = {}, Replays = 0, Species = "" }
	local refused, none = Guide.skip(state, { Fails = 0, Elapsed = 0 })
	local passedState, step = Guide.skip(state, { Fails = 3, Elapsed = 0 })
	check(
		"skip refuse : etat inchange ; skip accepte : etape suivante",
		none == nil and refused.Step == 5 and step ~= nil and passedState.Step == 6
	)
end

-- REGLES DE COURSE ---------------------------------------------------------------------------------------------------

do
	local function at(n)
		return { Step = n, Flags = {}, Replays = 0, Species = "" }
	end
	check(
		"mode de course : entrainement jusqu'a l'etape 9, normal ensuite",
		Guide.runMode(at(1)) == "Tutorial"
			and Guide.runMode(at(9)) == "Tutorial"
			and Guide.runMode(at(10)) == "Normal"
			and Guide.runMode(at(14)) == "Normal"
	)
	check(
		"plafond d'allure : 70 m (decalage), 140 m (saut), 280 m (lasso), libre ensuite",
		Guide.paceLimit(at(5)) == 70
			and Guide.paceLimit(at(6)) == 140
			and Guide.paceLimit(at(7)) == 280
			and Guide.paceLimit(at(8)) == 280
			and Guide.paceLimit(at(9)) == nil
	)
	check(
		"entrainement libre : aucun plafond",
		Guide.paceLimit(at(14), true) == nil and Guide.paceLimit(at(5), true) == nil
	)
	check("l'arrivee reste hors de portee avant la capture", Guide.paceLimit(at(7)) < TutorialCourse.LENGTH)
	check(
		"espece de la lecon : la premiere non decouverte, sinon repli",
		Guide.lessonSpecies({ "Buffalo" }) == "Ostrich"
			and Guide.lessonSpecies({ "Buffalo", "Ostrich" }) == "Hyena"
			and Guide.lessonSpecies(Guide.LESSON_SPECIES) == Guide.LESSON_FALLBACK
	)
end

-- ZOO ----------------------------------------------------------------------------------------------------------------

do
	local view = Guide.zooEvents("view", nil, { PenPlaced = false, Species = "Hyena" })
	check("zoo : consulter = ZooViewed seul si l'enclos n'est pas pose", #view == 1 and view[1].Event == "ZooViewed")
	local viewPlaced = Guide.zooEvents("view", nil, { PenPlaced = true, Species = "Hyena" })
	check(
		"zoo : consulter avec l'enclos deja pose = ZooViewed puis PenPlaced (reprise)",
		#viewPlaced == 2 and viewPlaced[2].Event == "PenPlaced"
	)
	check(
		"zoo : encaisser (ok) = ZooCollected",
		Guide.zooEvents("collect", { ok = true, gained = 12 }, {})[1].Event == "ZooCollected"
	)
	check(
		"zoo : action refusee = aucun evenement",
		#Guide.zooEvents("collect", { ok = false }, {}) == 0
			and #Guide.zooEvents("upgrade", { ok = false, reason = "not_enough_coins" }, {}) == 0
			and #Guide.zooEvents("upgrade", nil, {}) == 0
	)
	check(
		"zoo : poser sans enclos reellement pose = aucun evenement",
		#Guide.zooEvents("autoPlace", { ok = true, placed = 0 }, { PenPlaced = false }) == 0
	)
	check(
		"zoo : poser l'enclos = PenPlaced",
		Guide.zooEvents("autoPlace", { ok = true }, { PenPlaced = true, Species = "Hyena" })[1].Event == "PenPlaced"
			and Guide.zooEvents("place", { ok = true }, { PenPlaced = true })[1].Event == "PenPlaced"
	)
	check(
		"zoo : ameliorer = HabitatUpgraded",
		Guide.zooEvents("upgrade", { ok = true }, {})[1].Event == "HabitatUpgraded"
	)
	check(
		"zoo : decorer ou deplacer ne valide rien",
		#Guide.zooEvents("decorate", { ok = true }, {}) == 0 and #Guide.zooEvents("setTicket", { ok = true }, {}) == 0
	)
	-- chaine zoo complete
	local state = { Step = 2, Flags = {}, Replays = 0, Species = "Hyena" }
	for _, e in ipairs(Guide.zooEvents("view", nil, {})) do
		state = Guide.advance(state, e.Event, e.Info)
	end
	check("zoo : consulter le zoo valide l'etape 2", state.Step == 3)
	local paused = Guide.skipZooSteps({ Step = 2, Flags = {}, Replays = 0, Species = "" })
	check("zoo en pause : les etapes 1 a 3 sautent a la zone de rodeo", paused.Step == 4)
	check(
		"zoo en pause : les etapes 11 et 12 sautent a la fin",
		Guide.skipZooSteps({ Step = 11, Flags = {}, Replays = 0, Species = "" }).Step == 13
			and Guide.skipZooSteps({ Step = 7, Flags = {}, Replays = 0, Species = "" }).Step == 7
	)
end

-- ETAT, REPRISE ET MIGRATION ------------------------------------------------------------------------------------------

do
	check(
		"etat invalide : etape 1",
		Guide.normalize(nil).Step == 1
			and Guide.normalize("x").Step == 1
			and Guide.normalize({ Step = "7" }).Step == 1
			and Guide.normalize({ Step = 0 / 0 }).Step == 1
	)
	check("etat invalide d'un ancien profil : termine", Guide.normalize(nil, true).Step == 14)
	check(
		"etape bornee a 1..14",
		Guide.normalize({ Step = 99 }).Step == 14
			and Guide.normalize({ Step = -4 }).Step == 1
			and Guide.normalize({ Step = 6.9 }).Step == 6
	)
	local n = Guide.normalize({ Step = 7, Flags = { "CoinGrant", "CoinGrant", 5, "" }, Species = "Hyena", Replays = 3 })
	check(
		"drapeaux nettoyes, espece et rejeux conserves (reprise)",
		n.Step == 7 and #n.Flags == 1 and n.Species == "Hyena" and n.Replays == 3
	)
	local flagged = Guide.withFlag(n, Guide.FLAG_COIN_GRANT)
	check("drapeau unique (dotation une seule fois)", Guide.hasFlag(n, "CoinGrant") and #flagged.Flags == 1)
	check(
		"la reprise repart de la meme etape apres normalisation",
		Guide.normalize(Guide.normalize({ Step = 11, Species = "Ostrich" })).Step == 11
	)
	local view = Guide.view({ Step = 10, Flags = {}, Replays = 0, Species = "" }, { Fails = 0, Elapsed = 0 })
	check(
		"vue client : etape, bouton Ack, lieu",
		view.Step == 10 and view.Ack == true and view.Place == "Hub" and view.Finished == false and view.Count == 13
	)
	check(
		"vue client : etape de course sans bouton",
		Guide.view({ Step = 6, Flags = {}, Replays = 0, Species = "" }, {}).Ack == false
			and Guide.view({ Step = 6, Flags = {}, Replays = 0, Species = "" }, {}).Place == "Run"
	)
end

do
	-- profil vide
	local fresh = Profile.default()
	check(
		"profil vide : tutoriel a l'etape 1",
		fresh.Tutorial ~= nil and fresh.Tutorial.Step == 1 and #fresh.Tutorial.Flags == 0
	)
	check(
		"profil vide assaini : etape 1",
		Profile.sanitize({}).Tutorial.Step == 1 and Profile.sanitize({ Coins = 5 }).Tutorial.Step == 1
	)
	local migrated = Profile.migrate(nil)
	check("profil absent (nouveau joueur) : etape 1", migrated.Tutorial.Step == 1)
	-- anciens profils sans champ Tutorial
	check(
		"ancien profil : exploration deja faite = tutoriel termine",
		Profile.sanitize({ Version = 2, Explorations = 1 }).Tutorial.Step == 14
	)
	check("ancien profil : capture = termine", Profile.sanitize({ Version = 2, Captures = 3 }).Tutorial.Step == 14)
	check(
		"ancien profil : pieces gagnees = termine",
		Profile.sanitize({ Version = 2, CoinsEarned = 40 }).Tutorial.Step == 14
	)
	check(
		"ancien profil : record de distance = termine",
		Profile.sanitize({ Version = 2, BestDistance = 120 }).Tutorial.Step == 14
	)
	check(
		"ancien profil : ancien guide commence = termine",
		Profile.sanitize({ Version = 2, GuideDone = { "Lasso" } }).Tutorial.Step == 14
	)
	check(
		"prototype v1 avec progression : termine",
		Profile.migrate({ Coins = 10, Discovered = { "Buffalo", "Zebra" }, BestDistance = 200 }).Tutorial.Step == 14
	)
	check(
		"ancien profil sans aucune progression : etape 1",
		Profile.sanitize({ Version = 2, Coins = 10, Discovered = { "Buffalo" } }).Tutorial.Step == 1
	)
	-- champ present : conserve, borne, nettoye
	local resumed = Profile.sanitize({
		Version = 2,
		Explorations = 4,
		Tutorial = { Step = 7, Flags = { "CoinGrant" }, Species = "Hyena", Replays = 2 },
	})
	check(
		"champ present : la reprise est conservee meme avec de la progression",
		resumed.Tutorial.Step == 7
			and resumed.Tutorial.Species == "Hyena"
			and resumed.Tutorial.Replays == 2
			and resumed.Tutorial.Flags[1] == "CoinGrant"
	)
	check(
		"champ present : etape hors bornes ramenee dans 1..14",
		Profile.sanitize({ Tutorial = { Step = 500 } }).Tutorial.Step == 14
			and Profile.sanitize({ Tutorial = { Step = 0 } }).Tutorial.Step == 1
	)
	check(
		"champ present mais illisible : regle des anciens profils",
		Profile.sanitize({ Captures = 2, Tutorial = { Step = "x" } }).Tutorial.Step == 14
			and Profile.sanitize({ Tutorial = "oups" }).Tutorial.Step == 1
	)
	local junk = Profile.sanitize({
		Tutorial = {
			Step = 3,
			Flags = { 1, 2, "ok", string.rep("z", 60) },
			Species = string.rep("y", 80),
			Replays = -5,
		},
	})
	check(
		"champ present : drapeaux, espece et rejeux nettoyes",
		#junk.Tutorial.Flags == 1 and junk.Tutorial.Species == "" and junk.Tutorial.Replays == 0
	)
	check(
		"idempotent : assainir deux fois ne change pas l'etape",
		Profile.sanitize(Profile.sanitize({ Tutorial = { Step = 9 } })).Tutorial.Step == 9
	)
	check("champ reserve au serveur", Profile.SERVER_ONLY.Tutorial == true)
	-- ancien guide conserve pour compatibilite
	check(
		"GuideDone conserve (compatibilite)",
		Profile.sanitize({ GuideDone = { "Lasso", "Lasso", 42 } }).GuideDone[1] == "Lasso"
			and #Profile.sanitize({ GuideDone = { "Lasso", "Lasso", 42 } }).GuideDone == 1
	)
	-- fusion monotone
	local function merged(mine, stored)
		return SaveMerge.merge(Profile, mine, stored)
	end
	local a = merged(
		{ Tutorial = { Step = 3 } },
		{ Tutorial = { Step = 9, Flags = { "CoinGrant" }, Species = "Hyena" } }
	)
	check(
		"fusion : l'etape ne recule jamais (stocke plus avance)",
		a ~= nil and a.Tutorial.Step == 9 and a.Tutorial.Flags[1] == "CoinGrant" and a.Tutorial.Species == "Hyena"
	)
	local b = merged(
		{ Tutorial = { Step = 12, Flags = { "CoinGrant" }, Species = "Ostrich" } },
		{ Tutorial = { Step = 4 } }
	)
	check(
		"fusion : l'etape de la session avancee l'emporte",
		b ~= nil and b.Tutorial.Step == 12 and b.Tutorial.Species == "Ostrich"
	)
	local c = merged(
		{ Tutorial = { Step = 5, Flags = { "A" }, Replays = 1 } },
		{ Tutorial = { Step = 5, Flags = { "B" }, Replays = 4 } }
	)
	check(
		"fusion : drapeaux en union, rejeux au maximum",
		c ~= nil and #c.Tutorial.Flags == 2 and c.Tutorial.Replays == 4
	)
	local d = merged({ Tutorial = { Step = 2 } }, nil)
	check("fusion sans stocke : etat de la session", d ~= nil and d.Tutorial.Step == 2)
	local e = merged({ Tutorial = { Step = 2 } }, { Coins = 5, Explorations = 3 })
	check(
		"fusion : stocke ancien avec progression = tutoriel termine, jamais recule",
		e ~= nil and e.Tutorial.Step == 14
	)
end

print(("guide : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
