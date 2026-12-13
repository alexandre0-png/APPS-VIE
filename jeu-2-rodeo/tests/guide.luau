-- Tests du tutoriel MINIMAL (logique pure) : 3 bulles courtes, chaque etape ne se valide que par l'evenement serveur
-- attendu, evenements forges ignores, les anciennes etapes (zoo, habitats, missions, boutique) ABSENTES, migration des
-- anciens tutoriels (termines ou en cours = termines), profil vide, fusion monotone, aucun double versement.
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

local MINI = Guide.MINI_FLAG
local function st(step, extra)
	local s = { Step = step, Flags = { MINI }, Replays = 0, Species = "" }
	for k, v in pairs(extra or {}) do
		s[k] = v
	end
	return s
end

-- Evenement valide pour chaque etape (avec les infos que le serveur fournit)
local VALID = {
	[1] = { "Steered", { Offset = 12 } },
	[2] = { "RopeThrown", { Species = "Hyena" } },
	[3] = { "CourseFinished", { Length = TutorialCourse.LENGTH + 1 } },
}

-- STRUCTURE ----------------------------------------------------------------------------------------------------

check("3 etapes seulement", #Guide.STEPS == 3 and Guide.COUNT == 3)
check("Profile.TUTORIAL_DONE = Guide.FINISHED", Profile.TUTORIAL_DONE == Guide.FINISHED and Guide.FINISHED == 14)
check("drapeau « Mini » commun a Profile et Guide", Profile.TUTORIAL_MINI == Guide.MINI_FLAG)
do
	local ids, events, ordered = {}, {}, true
	for i, step in ipairs(Guide.STEPS) do
		ordered = ordered and step.Number == i
		ids[step.Id], events[step.Event] = true, true
	end
	check("etapes numerotees dans l'ordre, evenements attendus", ordered and ids.Steer and ids.Lasso and ids.Course)
	-- ABSENCE des anciennes etapes : aucun evenement de hub, de zoo, de boutique, de missions, d'amelioration
	local removed = {
		"HubEntered",
		"ZooViewed",
		"ZooCollected",
		"RunStarted",
		"ObstacleJumped",
		"MountChanged",
		"RecapAck",
		"PenPlaced",
		"HabitatUpgraded",
		"FinishAck",
	}
	local none = true
	for _, e in ipairs(removed) do
		none = none and not events[e]
		local s, step = Guide.advance(st(1), e, { Offset = 99, Length = 999, Species = "Hyena" })
		none = none and step == nil and s.Step == 1
	end
	check("les anciennes etapes (zoo, hub, saut, monture, recap, enclos, habitat) n'existent plus", none)
	check(
		"plus d'API des anciennes etapes (zoo, aide, accuse de reception, essai libre)",
		Guide.zooEvents == nil
			and Guide.skipZooSteps == nil
			and Guide.helpEntries == nil
			and Guide.clientEvent == nil
			and Guide.withReplay == nil
	)
end

-- TEXTES : courts, un seul element, jamais d'ancien sujet ---------------------------------------------------------------

do
	local short, onlyNew, noOld = true, true, true
	local OLD = { "zoo", "habitat", "mission", "boutique", "caisse", "enclos", "améliore", "pièces" }
	for _, device in ipairs({ "Pc", "Touch", "Pad" }) do
		for _, step in ipairs(Guide.STEPS) do
			local t = Guide.text(step, device)
			if t ~= nil then
				short = short and Guide.wordCount(t) <= Guide.MAX_WORDS and #t <= 48
				for _, w in ipairs(OLD) do
					noOld = noOld and t:lower():find(w, 1, true) == nil
				end
			end
		end
	end
	check("chaque bulle : 8 mots au plus", short and Guide.MAX_WORDS == 8)
	check("aucun texte ne parle de zoo, habitat, missions, boutique, ameliorations", noOld and onlyNew)
	check(
		"bulle 1 : esquiver (A / D au clavier, glisser au doigt)",
		Guide.text(Guide.STEPS[1], "Pc"):find("A / D", 1, true) ~= nil
			and Guide.text(Guide.STEPS[1], "Touch") == "Glisse à gauche / droite pour esquiver"
	)
	check(
		"bulle 2 : sauter puis plonger en l'air (geste vers le haut, Espace, A + X) ; vocabulaire « plonger »",
		Guide.text(Guide.STEPS[2], "Touch") == "Saute (glisse en haut), puis touche : plonge"
			and Guide.text(Guide.STEPS[2], "Pc") == "Espace : saute. En l'air, Espace : plonge"
			and Guide.text(Guide.STEPS[2], "Pad") == "A : saute. En l'air, X : plonge"
	)
	check("etape 3 : silencieuse jusqu'a l'arrivee", Guide.text(Guide.STEPS[3], "Pc") == nil)
	check("fin : « Bravo ! »", Guide.BRAVO == "Bravo !")
	check("support inconnu : texte du clavier", Guide.text(Guide.STEPS[1], "Autre") == Guide.text(Guide.STEPS[1], "Pc"))
	local shown = 0
	for _, step in ipairs(Guide.STEPS) do
		shown += Guide.text(step, "Pc") ~= nil and 1 or 0
	end
	check("deux bulles de consigne + « Bravo ! » = trois messages au plus", shown == 2)
end

-- BULLE : jamais coupee, y compris en portrait ----------------------------------------------------------------------------

do
	local fits, readable, tall = true, true, true
	for _, size in ipairs({ { 320, 568 }, { 360, 640 }, { 390, 844 }, { 844, 390 }, { 1280, 720 }, { 1920, 1080 } }) do
		for _, device in ipairs({ "Pc", "Touch", "Pad" }) do
			for _, step in ipairs(Guide.STEPS) do
				local t = Guide.text(step, device)
				if t then
					local box = Guide.bubbleBox(size[1], size[2], #t)
					fits = fits and box.w <= size[1] - 16 and box.w >= 160
					readable = readable and box.textSize >= 14
					-- hauteur suffisante pour toutes les lignes, et bulle compacte (jamais plus du quart de l'ecran)
					tall = tall and box.h >= box.lines * box.textSize and box.h <= size[2] * 0.25
				end
			end
		end
	end
	check("bulle : largeur dans l'ecran (portrait compris)", fits)
	check("bulle : texte lisible (>= 14 px)", readable)
	check("bulle : toutes les lignes tiennent et la bulle reste compacte", tall)
	local bad = Guide.bubbleBox(0 / 0, nil, 0)
	check("bulle : dimensions invalides = repli prudent", bad.w > 0 and bad.h > 0 and bad.textSize >= 14)
end

-- ETAPES : seul l'evenement attendu valide ---------------------------------------------------------------------------------

do
	local state = Guide.new()
	check(
		"profil vide : etape 1, drapeau « Mini », rien de fini",
		state.Step == 1 and Guide.hasFlag(state, MINI) and not Guide.finished(state)
	)
	local fine = true
	for n = 1, 3 do
		local nextState, step = Guide.advance(state, VALID[n][1], VALID[n][2])
		fine = fine and step ~= nil and step.Number == n
		state = nextState
	end
	check(
		"les 3 evenements valides menent au tutoriel termine (14)",
		fine and Guide.finished(state) and state.Step == 14
	)
	check(
		"termine : plus aucune etape",
		Guide.current(state) == nil and select(2, Guide.advance(state, "Steered", {})) == nil
	)

	local wrongOrder = true
	for n = 1, 3 do
		for m = 1, 3 do
			if m ~= n then
				local _, step = Guide.advance(st(n), VALID[m][1], VALID[m][2])
				wrongOrder = wrongOrder and step == nil
			end
		end
	end
	check("un evenement qui n'est pas celui de l'etape courante est ignore", wrongOrder)

	local forged = true
	for _, f in ipairs({ "", "Skip", "Ack", "RecapAck", "FinishAck", "TutorialDone" }) do
		forged = forged and select(2, Guide.advance(st(2), f, { Offset = 99, Length = 999 })) == nil
	end
	local _, nilEvent = Guide.advance(st(1), nil, nil)
	check("evenements forges ou vides ignores", forged and nilEvent == nil)

	local function advances(step, event, info)
		local _, s = Guide.advance(st(step), event, info)
		return s ~= nil
	end
	check(
		"esquiver : seul un vrai decalage valide",
		advances(1, "Steered", { Offset = TutorialCourse.STEER_MIN })
			and not advances(1, "Steered", { Offset = 1 })
			and not advances(1, "Steered", {})
			and not advances(1, "Steered", { Offset = "99" })
			and not advances(1, "Steered", nil)
	)
	check(
		"arrivee : seule la longueur de la course valide",
		advances(3, "CourseFinished", { Length = TutorialCourse.LENGTH })
			and not advances(3, "CourseFinished", { Length = TutorialCourse.LENGTH - 1 })
			and not advances(3, "CourseFinished", {})
	)
	local before = st(1)
	Guide.advance(before, "Steered", { Offset = 20 })
	check("advance ne modifie pas l'etat d'entree", before.Step == 1)
end

-- PASSER : toujours visible/permis, jamais de bonus ----------------------------------------------------------------------------

do
	local ok = true
	for n = 1, 3 do
		ok = ok and Guide.canSkip(st(n)) == true
	end
	check("PASSER permis a chaque etape, sans delai ni echec requis", ok)
	local skipped, step = Guide.skip(st(1))
	check("PASSER termine directement le tutoriel", step ~= nil and skipped.Step == 14 and Guide.finished(skipped))
	local after, none = Guide.skip(st(14))
	check("tutoriel termine : PASSER n'existe plus", not Guide.canSkip(st(14)) and none == nil and after.Step == 14)
	check("PASSER n'ajoute aucun drapeau de dotation", not Guide.hasFlag(skipped, Guide.FLAG_COIN_GRANT))
	check(
		"le client ne valide rien : plus de demande « Ack » ni d'etape a bouton",
		Guide.clientEvent == nil and Guide.STEPS[1].Ack == nil and Guide.STEPS[3].Ack == nil
	)
end

-- COURSE ----------------------------------------------------------------------------------------------------------------------

do
	check(
		"course d'entrainement tant que le tutoriel dure, normale ensuite",
		Guide.runMode(st(1)) == "Tutorial"
			and Guide.runMode(st(3)) == "Tutorial"
			and Guide.runMode(st(14)) == "Normal"
			and Guide.runMode(nil) == "Normal"
	)
	check(
		"plafonds d'allure : esquiver, lasso, puis libre une fois l'animal capture",
		Guide.paceLimit(st(1)) == TutorialCourse.CAP_STEER
			and Guide.paceLimit(st(2)) == TutorialCourse.CAP_LASSO
			and Guide.paceLimit(st(3), false) == TutorialCourse.CAP_LASSO
			and Guide.paceLimit(st(3), true) == nil
			and Guide.paceLimit(st(14)) == nil
	)
	check(
		"l'arrivee reste hors de portee avant la capture",
		Guide.paceLimit(st(2)) < TutorialCourse.LENGTH and Guide.paceLimit(st(1)) < Guide.paceLimit(st(2))
	)
	check(
		-- regle changee (retour v95, R3) : la lecon est toujours le Buffle (aucune espece offerte par le tutoriel)
		"premier animal : toujours le Buffle deja possede (le tutoriel ne debloque aucune espece)",
		Guide.lessonSpecies({ "Buffalo" }) == "Buffalo"
			and Guide.lessonSpecies({ "Buffalo", "Ostrich" }) == "Buffalo"
			and Guide.lessonSpecies({}) == "Buffalo"
			and Guide.validLesson("Buffalo")
			and not Guide.validLesson("Ostrich")
			and not Guide.validLesson("")
	)
	local view = Guide.view(st(2))
	check(
		"vue client : etape, PASSER, pas de bouton d'accuse ni de lieu",
		view.Step == 2
			and view.Count == 3
			and view.Finished == false
			and view.CanSkip == true
			and view.Ack == nil
			and view.Place == nil
			and view.Hint == nil
	)
	check(
		"vue client : termine = plus de PASSER",
		Guide.view(st(14)).Finished == true and Guide.view(st(14)).CanSkip == false
	)
end

-- ETAT, REPRISE ET MIGRATION ------------------------------------------------------------------------------------------------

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
		"etape bornee (1 a 3 en cours, 14 termine)",
		Guide.normalize({ Step = 99, Flags = { MINI } }).Step == 14
			and Guide.normalize({ Step = -4, Flags = { MINI } }).Step == 1
			and Guide.normalize({ Step = 2.9, Flags = { MINI } }).Step == 2
	)
	-- MIGRATION de l'ancien tutoriel (13 etapes, sans drapeau « Mini »)
	local allDone = true
	for old = 1, 13 do
		local n = Guide.normalize({ Step = old, Flags = {}, Species = "Hyena", Replays = 2 })
		allDone = allDone and n.Step == 14 and Guide.finished(n)
	end
	check("migration : ancien tutoriel a n'importe quelle etape (1 a 13) = termine, jamais bloque", allDone)
	check("migration : ancien tutoriel termine (14) reste termine", Guide.normalize({ Step = 14 }).Step == 14)
	check(
		"migration : etape >= 4 meme avec le drapeau « Mini » = termine",
		Guide.normalize({ Step = 5, Flags = { MINI } }).Step == 14
			and Guide.normalize({ Step = 13, Flags = { MINI } }).Step == 14
	)
	local m = Guide.normalize({ Step = 11, Flags = { "CoinGrant" }, Species = "Ostrich", Replays = 3 })
	check(
		"migration : champs de sauvegarde conserves (drapeaux, espece, rejeux)",
		m.Step == 14 and m.Species == "Ostrich" and m.Replays == 3 and Guide.hasFlag(m, "CoinGrant")
	)
	local n =
		Guide.normalize({ Step = 2, Flags = { MINI, "CoinGrant", "CoinGrant", 5, "" }, Species = "Hyena", Replays = 3 })
	check(
		"reprise du tutoriel minimal : etape, drapeaux nettoyes, espece conservee",
		n.Step == 2 and #n.Flags == 2 and n.Species == "Hyena" and n.Replays == 3
	)
	local flagged = Guide.withFlag(n, Guide.FLAG_COIN_GRANT)
	check("drapeau unique (bonus de depart une seule fois)", Guide.hasFlag(n, "CoinGrant") and #flagged.Flags == 2)
	check(
		"la normalisation est idempotente",
		Guide.normalize(Guide.normalize({ Step = 3, Flags = { MINI } })).Step == 3
			and Guide.normalize(Guide.normalize({ Step = 9 })).Step == 14
	)
end

do
	-- profil vide
	local fresh = Profile.default()
	check(
		"profil vide : tutoriel minimal a l'etape 1 (drapeau « Mini »)",
		fresh.Tutorial ~= nil and fresh.Tutorial.Step == 1 and fresh.Tutorial.Flags[1] == MINI
	)
	check(
		"profil vide assaini : etape 1 avec « Mini »",
		Profile.sanitize({}).Tutorial.Step == 1
			and Profile.sanitize({}).Tutorial.Flags[1] == MINI
			and Profile.sanitize({ Coins = 5 }).Tutorial.Step == 1
	)
	local migrated = Profile.migrate(nil)
	check("profil absent (nouveau joueur) : etape 1", migrated.Tutorial.Step == 1)
	check(
		"nouveau profil : la normalisation du Guide le laisse a l'etape 1 (pas termine)",
		Guide.normalize(migrated.Tutorial, false).Step == 1
	)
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
		"ancien profil sans aucune progression : tutoriel minimal",
		Profile.sanitize({ Version = 2, Coins = 10, Discovered = { "Buffalo" } }).Tutorial.Step == 1
	)
	-- MIGRATION a l'assainissement : ancien tutoriel en cours = termine, champs conserves
	local resumed = Profile.sanitize({
		Version = 2,
		Explorations = 4,
		Tutorial = { Step = 7, Flags = { "CoinGrant" }, Species = "Hyena", Replays = 2 },
	})
	check(
		"ancien tutoriel en cours (etape 7) : termine, champs de sauvegarde conserves",
		resumed.Tutorial.Step == 14
			and resumed.Tutorial.Species == "Hyena"
			and resumed.Tutorial.Replays == 2
			and resumed.Tutorial.Flags[1] == "CoinGrant"
	)
	for old = 1, 13 do
		check(
			"ancien tutoriel a l'etape " .. old .. " : termine apres assainissement",
			Profile.sanitize({ Tutorial = { Step = old, Flags = {} } }).Tutorial.Step == 14
		)
	end
	check(
		"ancien tutoriel sans progression, etape 1 : termine (jamais renvoye dans le nouveau)",
		Profile.sanitize({ Tutorial = { Step = 1, Flags = {} } }).Tutorial.Step == 14
	)
	check(
		"tutoriel minimal en cours : conserve par l'assainissement",
		Profile.sanitize({ Tutorial = { Step = 2, Flags = { MINI } } }).Tutorial.Step == 2
	)
	check(
		"champ present : etape hors bornes",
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
		Profile.sanitize(Profile.sanitize({ Tutorial = { Step = 9 } })).Tutorial.Step == 14
			and Profile.sanitize(Profile.sanitize({ Tutorial = { Step = 2, Flags = { MINI } } })).Tutorial.Step == 2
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
		{ Tutorial = { Step = 1, Flags = { MINI } } },
		{ Tutorial = { Step = 14, Flags = { MINI, "CoinGrant" }, Species = "Hyena" } }
	)
	check(
		"fusion : l'etape ne recule jamais (stocke termine), bonus deja verse conserve",
		a ~= nil and a.Tutorial.Step == 14 and Guide.hasFlag(a.Tutorial, "CoinGrant") and a.Tutorial.Species == "Hyena"
	)
	local b = merged(
		{ Tutorial = { Step = 14, Flags = { MINI, "CoinGrant" }, Species = "Ostrich" } },
		{ Tutorial = { Step = 2, Flags = { MINI } } }
	)
	check(
		"fusion : la session terminee l'emporte",
		b ~= nil and b.Tutorial.Step == 14 and b.Tutorial.Species == "Ostrich"
	)
	local c = merged(
		{ Tutorial = { Step = 2, Flags = { "A" }, Replays = 1 } },
		{ Tutorial = { Step = 2, Flags = { "B" }, Replays = 4 } }
	)
	check(
		"fusion : drapeaux en union, rejeux au maximum",
		c ~= nil and #c.Tutorial.Flags == 2 and c.Tutorial.Replays == 4
	)
	local d = merged({ Tutorial = { Step = 2, Flags = { MINI } } }, nil)
	check("fusion sans stocke : etat de la session", d ~= nil and d.Tutorial.Step == 2)
	local e = merged({ Tutorial = { Step = 2, Flags = { MINI } } }, { Coins = 5, Explorations = 3 })
	check(
		"fusion : stocke ancien avec progression = tutoriel termine, jamais recule",
		e ~= nil and e.Tutorial.Step == 14
	)
	-- fusion d'une session minimale avec un ancien tutoriel en cours stocke : la normalisation le termine
	local f = merged({ Tutorial = { Step = 2, Flags = { MINI } } }, { Tutorial = { Step = 6, Flags = {} } })
	check(
		"fusion avec un ancien tutoriel en cours : jamais bloque (termine apres normalisation)",
		f ~= nil and Guide.normalize(f.Tutorial, false).Step == 14
	)
end

-- AIDE DES COMMANDES (audit G7) : regle reelle par plateforme, deux lignes de 60 caracteres au plus ----------------------
do
	for _, kind in ipairs({ "Pc", "Touch", "Pad" }) do
		local text = Guide.HELP[kind]
		check("aide " .. kind .. " : presente", type(text) == "string")
		local lines = {}
		for line in (text .. "\n"):gmatch("([^\n]*)\n") do
			table.insert(lines, line)
		end
		check("aide " .. kind .. " : exactement deux lignes", #lines == 2)
		for i, line in ipairs(lines) do
			check(
				"aide " .. kind .. " : ligne " .. i .. " <= 60 caracteres (" .. utf8.len(line) .. ")",
				utf8.len(line) <= Guide.HELP_MAX_LINE
			)
		end
		check("aide " .. kind .. " : dit sauter", text:find("sauter", 1, true) ~= nil)
		check(
			"aide " .. kind .. " : dit la regle « Retombe sur un animal »",
			text:find("Retombe sur un animal", 1, true) ~= nil
		)
		check(
			"aide " .. kind .. " : dit que rater fait perdre",
			text:find("sinon", 1, true) ~= nil and text:find("perd", 1, true) ~= nil
		)
		check("aide " .. kind .. " : dit plonger en l'air", text:find("en l'air : plonger", 1, true) ~= nil)
		check("aide " .. kind .. " : jamais « lasso » pour l'action", text:lower():find("lasso", 1, true) == nil)
		-- refonte A (regles de base, A) : les deux autres causes de mort sont dites (rochers et animaux a eviter)
		check(
			"aide " .. kind .. " : dit d'eviter les rochers et les animaux",
			text:find("évite", 1, true) ~= nil and text:find("animaux", 1, true) ~= nil
		)
		check(
			"aide " .. kind .. " : jamais « colère » (elle ne tue pas)",
			text:lower():find("colère", 1, true) == nil
		)
	end
	check(
		"aide : touches reelles (Espace / glisser en haut / A ; X en l'air a la manette)",
		Guide.HELP.Pc:find("^Espace : sauter") ~= nil
			and Guide.HELP.Pc:find("Espace en l'air : plonger", 1, true) ~= nil
			and Guide.HELP.Touch:find("^Glisse en haut : sauter") ~= nil
			and Guide.HELP.Touch:find("Touche en l'air : plonger", 1, true) ~= nil
			and Guide.HELP.Pad:find("^A : sauter") ~= nil
			and Guide.HELP.Pad:find("X en l'air : plonger", 1, true) ~= nil
	)
	for i = 1, Guide.COUNT do
		for _, kind in ipairs({ "Pc", "Touch", "Pad" }) do
			local t = Guide.text(Guide.STEPS[i], kind)
			check(
				"bulle " .. i .. " " .. kind .. " : jamais « lasso »",
				t == nil or t:lower():find("lasso", 1, true) == nil
			)
		end
	end
	-- rappel unique de la regle : premiere vraie course seulement
	local memo = {}
	check("rappel : jamais pendant le tutoriel", Guide.ruleReminder(memo, true) == nil and memo.RuleReminded == nil)
	check(
		"rappel : premiere vraie course = « Retombe sur un animal ! »",
		Guide.ruleReminder(memo, false) == "Retombe sur un animal !"
	)
	check("rappel : une seule fois", Guide.ruleReminder(memo, false) == nil)
	check("rappel : 3 s", Guide.RULE_REMINDER_SECONDS == 3)
	check("rappel : memo absent = rien (jamais d'erreur)", Guide.ruleReminder(nil, false) == nil)
end

print(("guide : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
