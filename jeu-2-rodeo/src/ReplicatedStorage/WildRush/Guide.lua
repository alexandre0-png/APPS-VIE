-- Guide : tutoriel de premiere connexion en 13 etapes (cahier V2 §3). Machine a etats PURE, testable sous Lune.
-- Principe : une etape n'est validee que par un EVENEMENT REEL emis par le serveur (arrivee au bateau, zoo consulte,
-- course demarree, saut franchi, corde lancee, capture, ligne d'arrivee, enclos pose, habitat ameliore...). Le client ne
-- peut jamais valider une etape : ses seules demandes sont « Ack » (bouton SUITE / COMPRIS), « Skip » (PASSER, sous
-- conditions serveur) et « Practice » (revoir l'entrainement) ; voir Guide.clientEvent.
-- Etat persiste (profil.Tutorial) : { Step = 1..14 (14 = termine), Flags = { noms }, Replays = n, Species = "Hyena" }.
-- Il ne recule jamais. L'affichage est fait par le client (TutorialUI) a partir de Guide.text / Guide.view.
local TutorialCourse
if script and script.Parent then
	TutorialCourse = require(script.Parent:WaitForChild("TutorialCourse"))
else
	TutorialCourse = require("./TutorialCourse")
end

local Guide = {}

Guide.COUNT = 13
Guide.FINISHED = 14 -- valeur de Step quand le tutoriel est termine (egale a Profile.TUTORIAL_DONE)
Guide.MAX_FLAGS = 8
Guide.SKIP_FAILS = 3 -- echecs sur une etape de course avant de pouvoir la passer
Guide.SKIP_SECONDS = 20 -- delai avant de pouvoir passer une etape du zoo
Guide.AUTO_START_DELAY = 3.5 -- apres l'etape « economie » : la course d'entrainement demarre toute seule
-- Especes de la savane proposees comme premier animal capture (la premiere non decouverte est choisie).
Guide.LESSON_SPECIES = { "Ostrich", "Hyena", "Vulture", "Leopard", "Cheetah", "Lion" }
Guide.LESSON_FALLBACK = "Hyena"

local FLAG_COIN_GRANT = "CoinGrant"
Guide.FLAG_COIN_GRANT = FLAG_COIN_GRANT

local function pcText(pc, touch, pad)
	return { Pc = pc, Touch = touch, Pad = pad or pc }
end

-- Id : identifiant stable ; Event : evenement serveur qui valide ; Hint : element d'interface a mettre en valeur ;
-- Ack : action client acceptee (le serveur verifie l'etape) ; Skip : "free" | "timed" | "fails" | nil ;
-- Place : "Hub" (bateau, zoo) ou "Run" (course d'entrainement).
Guide.STEPS = {
	{
		Number = 1,
		Id = "Arrive",
		Event = "HubEntered",
		Place = "Hub",
		Title = "Arrivée au zoo",
		Text = "Bienvenue dans ton zoo ! Commence par découvrir ton premier animal.",
		Done = "Bienvenue dans ton zoo ! Commence par découvrir ton premier animal.",
		Skip = "free",
	},
	{
		Number = 2,
		Id = "ZooTour",
		Event = "ZooViewed",
		Place = "Hub",
		Title = "Découvrir le zoo",
		Text = "Touche ZOO : chaque espèce a son habitat. Posséder un animal ne l'améliore pas.",
		Done = "Un habitat par espèce : l'améliorer rapporte plus.",
		Hint = "Zoo",
		Skip = "free",
	},
	{
		Number = 3,
		Id = "Economy",
		Event = "ZooCollected",
		Place = "Hub",
		Title = "Les pièces",
		Text = "Les visiteurs paient en pièces. Touche ENCAISSER pour les récolter.",
		Done = "Les pièces viennent des visiteurs, des caisses d'argent des courses et des missions. Elles servent à améliorer le zoo.",
		Skip = "free",
	},
	{
		Number = 4,
		Id = "Rodeo",
		Event = "RunStarted",
		Place = "Hub",
		Title = "Zone de rodéo",
		Text = "Direction la zone de rodéo : touche JOUER.",
		Done = "Zone de rodéo : chevauche, capture des espèces et ramène-les au zoo.",
		Hint = "Play",
		Skip = "fails",
	},
	{
		Number = 5,
		Id = "Steer",
		Event = "Steered",
		Place = "Run",
		Title = "Se déplacer",
		Text = pcText(
			"Ta monture avance seule. Appuie sur A / D (ou ← →) pour te décaler.",
			"Ta monture avance seule. Glisse le doigt à gauche ou à droite pour te décaler.",
			"Ta monture avance seule. Pousse le stick à gauche ou à droite."
		),
		Done = "Bien dirigé ! Traverse les caisses d'argent : elles font tomber des pièces sans t'arrêter.",
		Accept = function(_, info)
			return type(info.Offset) == "number" and info.Offset >= TutorialCourse.STEER_MIN
		end,
		Skip = "fails",
	},
	{
		Number = 6,
		Id = "Jump",
		Event = "ObstacleJumped",
		Place = "Run",
		Title = "Sauter",
		Text = pcText(
			"Une barrière ! Appuie sur ESPACE pour sauter par-dessus.",
			"Une barrière ! Glisse le doigt vers le haut pour sauter par-dessus.",
			"Une barrière ! Appuie sur A (ou R2) pour sauter par-dessus."
		),
		Done = "Beau saut ! Un obstacle touché fait tomber le cavalier.",
		Skip = "fails",
	},
	{
		Number = 7,
		Id = "Lasso",
		Event = "RopeThrown",
		Place = "Run",
		Title = "Lasso",
		Text = pcText(
			"Un animal sauvage ! Appuie sur E (ou maintiens le clic gauche 0,4 s sans bouger la souris) : tu bondis. Garde appuyé quand il est dans le cercle jaune.",
			"Un animal sauvage ! Appuie longuement (0,5 s) sans bouger le doigt : tu bondis. Garde-le posé quand l'animal est dans le cercle jaune.",
			"Un animal sauvage ! Maintiens X : tu bondis. Garde appuyé quand il est dans le cercle jaune."
		),
		Done = "Lasso lancé !",
		Skip = "fails",
	},
	{
		Number = 8,
		Id = "Swap",
		Event = "MountChanged",
		Place = "Run",
		Title = "Changer de monture",
		Text = "Tu atterris sur ta nouvelle monture. Chaque animal a sa vitesse et sa résistance.",
		Done = "Nouvelle monture ! Chaque animal change ta façon de jouer.",
		Accept = function(state, info)
			return type(info.Species) == "string"
				and info.Species ~= info.Previous
				and (state.Species == nil or state.Species == "" or state.Species == info.Species)
		end,
		Skip = "fails",
	},
	{
		Number = 9,
		Id = "Course",
		Event = "CourseFinished",
		Place = "Run",
		Title = "Première course",
		Text = pcText(
			"Continue jusqu'à l'arrivée (300 m) : saute, esquive, traverse les caisses d'argent.",
			"Continue jusqu'à l'arrivée (300 m) : saute, esquive, traverse les caisses d'argent.",
			"Continue jusqu'à l'arrivée (300 m) : saute, esquive, traverse les caisses d'argent."
		),
		Done = "Course terminée !",
		Accept = function(_, info)
			return type(info.Length) == "number" and info.Length >= TutorialCourse.LENGTH
		end,
		Skip = "fails",
	},
	{
		Number = 10,
		Id = "Recap",
		Event = "RecapAck",
		Place = "Hub",
		Title = "Récapitulatif",
		Text = "Voici ton résultat. Les animaux capturés rejoignent ton zoo. Touche SUITE.",
		Done = "Tes animaux capturés rejoignent ton zoo.",
		Ack = "RecapAck",
		Skip = "free",
	},
	{
		Number = 11,
		Id = "Install",
		Event = "PenPlaced",
		Place = "Hub",
		Title = "Installer un animal",
		Text = "Ouvre ZOO > CONSTRUIRE et touche POSER AUTO : ton nouvel animal s'installe dans son habitat.",
		Done = "Ton animal a son habitat : les visiteurs peuvent le voir.",
		Hint = "Zoo",
		Accept = function(state, info)
			return info.Species == nil or state.Species == nil or state.Species == "" or info.Species == state.Species
		end,
		Skip = "timed",
	},
	{
		Number = 12,
		Id = "Upgrade",
		Event = "HabitatUpgraded",
		Place = "Hub",
		Title = "Première amélioration",
		Text = "Investis tes pièces : ZOO > HABITATS, puis AMÉLIORER. Plus de capacité, plus de revenus.",
		Done = "Habitat amélioré : plus de revenus et de capacités.",
		Hint = "Zoo",
		Skip = "timed",
	},
	{
		Number = 13,
		Id = "Finish",
		Event = "FinishAck",
		Place = "Hub",
		Title = "À toi de jouer",
		Text = "Développe ton zoo, découvre de nouvelles espèces et deviens le meilleur rodéo de la réserve !",
		Done = "Bonne chance !",
		Ack = "FinishAck",
		Skip = "free",
	},
}

local STEP_BY_NUMBER = {}
for _, step in ipairs(Guide.STEPS) do
	STEP_BY_NUMBER[step.Number] = step
end

-- ETAT ------------------------------------------------------------------------------------------------------------

local function cleanFlags(value)
	local out, seen = {}, {}
	if type(value) == "table" then
		for _, name in ipairs(value) do
			if type(name) == "string" and #name > 0 and #name <= 32 and not seen[name] and #out < Guide.MAX_FLAGS then
				seen[name] = true
				table.insert(out, name)
			end
		end
	end
	return out
end

-- Etat propre (copie) a partir d'une valeur quelconque (profil, reseau...). Pas d'etat valide : tutoriel termine si
-- `legacy` (ancien profil avec progression), sinon etape 1.
function Guide.normalize(raw, legacy: boolean?)
	local step
	if type(raw) == "table" and type(raw.Step) == "number" and raw.Step == raw.Step then
		step = math.max(1, math.min(Guide.FINISHED, math.floor(raw.Step)))
	else
		step = legacy and Guide.FINISHED or 1
	end
	local replays = type(raw) == "table"
			and type(raw.Replays) == "number"
			and raw.Replays == raw.Replays
			and raw.Replays
		or 0
	local species = type(raw) == "table" and type(raw.Species) == "string" and #raw.Species <= 32 and raw.Species or ""
	return {
		Step = step,
		Flags = cleanFlags(type(raw) == "table" and raw.Flags or nil),
		Replays = math.max(0, math.min(1000, math.floor(replays))),
		Species = species,
	}
end

function Guide.new()
	return Guide.normalize(nil, false)
end

local function copy(state)
	local out = { Step = state.Step, Replays = state.Replays, Species = state.Species, Flags = {} }
	for i, f in ipairs(state.Flags or {}) do
		out.Flags[i] = f
	end
	return out
end

function Guide.finished(state): boolean
	return state == nil or state.Step >= Guide.FINISHED
end

-- Definition de l'etape courante (nil si termine).
function Guide.current(state)
	if state == nil then
		return nil
	end
	return STEP_BY_NUMBER[state.Step]
end

function Guide.hasFlag(state, name: string): boolean
	return table.find(state.Flags or {}, name) ~= nil
end

function Guide.withFlag(state, name: string)
	local out = copy(state)
	if not table.find(out.Flags, name) and #out.Flags < Guide.MAX_FLAGS then
		table.insert(out.Flags, name)
	end
	return out
end

function Guide.withSpecies(state, species: string)
	local out = copy(state)
	out.Species = type(species) == "string" and #species <= 32 and species or ""
	return out
end

function Guide.withReplay(state)
	local out = copy(state)
	out.Replays = math.min(1000, out.Replays + 1)
	return out
end

-- Avance si l'evenement est celui ATTENDU par l'etape courante et s'il passe le controle de l'etape.
-- Retourne (nouvel etat, etape validee) ; (etat inchange, nil) sinon. Aucune entree n'est modifiee.
function Guide.advance(state, eventId, info)
	local step = Guide.current(state)
	if step == nil or type(eventId) ~= "string" or step.Event ~= eventId then
		return state, nil
	end
	local data = type(info) == "table" and info or {}
	if step.Accept and not step.Accept(state, data) then
		return state, nil
	end
	local out = copy(state)
	out.Step = state.Step + 1
	return out, step
end

-- Passer l'etape courante (filet anti-blocage), sans evenement. ctx = { Fails, Elapsed }. Voir Guide.canSkip.
function Guide.skip(state, ctx)
	local step = Guide.current(state)
	if step == nil or not Guide.canSkip(state, ctx) then
		return state, nil
	end
	local out = copy(state)
	out.Step = state.Step + 1
	return out, step
end

function Guide.canSkip(state, ctx): boolean
	local step = Guide.current(state)
	if step == nil or step.Skip == nil then
		return false
	end
	ctx = ctx or {}
	if step.Skip == "free" then
		return true
	elseif step.Skip == "timed" then
		return (ctx.Elapsed or 0) >= Guide.SKIP_SECONDS
	elseif step.Skip == "fails" then
		return (ctx.Fails or 0) >= Guide.SKIP_FAILS
	end
	return false
end

-- Seules demandes du client : « Ack » (valide uniquement les etapes a bouton SUITE) ; tout le reste est ignore.
-- Retourne l'identifiant d'evenement a faire valider par le serveur, ou nil.
function Guide.clientEvent(state, action)
	local step = Guide.current(state)
	if step ~= nil and action == "Ack" and step.Ack ~= nil then
		return step.Ack
	end
	return nil
end

-- REGLES DE COURSE ------------------------------------------------------------------------------------------------

-- Etapes 1 a 9 : JOUER lance la course d'entrainement ; ensuite, une course normale.
function Guide.runMode(state): string
	if state ~= nil and state.Step < 10 then
		return "Tutorial"
	end
	return "Normal"
end

-- Plafond de progression de la course d'entrainement (voir TutorialCourse.cap).
function Guide.paceLimit(state, practice: boolean?): number?
	return TutorialCourse.cap(state and state.Step or Guide.FINISHED, practice)
end

-- Premiere espece de la liste que le joueur n'a pas encore decouverte.
function Guide.lessonSpecies(discovered): string
	local known = {}
	for _, name in ipairs(discovered or {}) do
		known[name] = true
	end
	for _, name in ipairs(Guide.LESSON_SPECIES) do
		if not known[name] then
			return name
		end
	end
	return Guide.LESSON_FALLBACK
end

-- ZOO : actions du joueur converties en evenements de tutoriel (le serveur a deja valide l'action ; result.ok).
-- ctx = { PenPlaced = l'enclos de l'espece de la lecon est pose, Species = cette espece }.
-- Retourne une liste { Event, Info } dans l'ordre.
function Guide.zooEvents(action, result, ctx)
	local out = {}
	ctx = ctx or {}
	if action == "view" then
		table.insert(out, { Event = "ZooViewed", Info = {} })
		if ctx.PenPlaced then
			table.insert(out, { Event = "PenPlaced", Info = { Species = ctx.Species } })
		end
		return out
	end
	if type(result) ~= "table" or result.ok ~= true then
		return out
	end
	if action == "collect" then
		table.insert(out, { Event = "ZooCollected", Info = { Gained = result.gained or 0 } })
	elseif action == "place" or action == "autoPlace" then
		if ctx.PenPlaced then
			table.insert(out, { Event = "PenPlaced", Info = { Species = ctx.Species } })
		end
	elseif action == "upgrade" then
		table.insert(out, { Event = "HabitatUpgraded", Info = {} })
	end
	return out
end

-- Zoo en pause (GameConfig.Pause.Zoo) : les etapes du zoo sont impossibles, on les saute.
function Guide.skipZooSteps(state)
	local out = state
	local function skipTo(n)
		if out.Step < n then
			out = copy(out)
			out.Step = n
		end
	end
	if out.Step <= 3 then
		skipTo(4)
	end
	if out.Step == 11 or out.Step == 12 then
		skipTo(13)
	end
	return out
end

-- AFFICHAGE -------------------------------------------------------------------------------------------------------

-- Texte d'une etape pour un support : "Pc", "Touch" ou "Pad".
function Guide.text(step, device: string?): string
	if step == nil then
		return ""
	end
	local t = step.Text
	if type(t) == "table" then
		return t[device or "Pc"] or t.Pc
	end
	return t
end

-- Aide consultable : une entree par etape (titre + rappel), sans relancer le tutoriel.
function Guide.helpEntries(device: string?)
	local out = {}
	for _, step in ipairs(Guide.STEPS) do
		table.insert(
			out,
			{ Number = step.Number, Title = step.Title, Text = Guide.text(step, device), Place = step.Place }
		)
	end
	return out
end

-- Vue envoyee au client : numero d'etape, indicateurs et accroche d'interface (le texte est resolu cote client).
-- ctx = { Fails, Elapsed, Detail }.
function Guide.view(state, ctx)
	ctx = ctx or {}
	local step = Guide.current(state)
	return {
		Step = state.Step,
		Count = Guide.COUNT,
		Finished = Guide.finished(state),
		Place = step and step.Place or nil,
		Hint = step and step.Hint or nil,
		Ack = step and step.Ack ~= nil or false,
		CanSkip = Guide.canSkip(state, ctx),
		Fails = ctx.Fails or 0,
		Species = state.Species,
	}
end

return Guide
