-- Guide : tutoriel MINIMAL de premiere connexion (3 bulles courtes, une a la fois). Machine a etats PURE, testable sous Lune.
-- Le joueur est place directement au depart de la plaine d'entrainement, sur le buffle : pas de hub, pas d'explication de
-- zoo, de boutique ou de missions (ils se decouvrent via le hub). Trois etapes, toutes en course :
--   1 Steer : « esquiver » (A / D, glisser) ; 2 Lasso : sauter puis plonger sur un seul animal facile ; 3 Course : arrivee (~200 m) puis « Bravo ! ».
-- Principe inchange : une etape n'est validee que par un EVENEMENT REEL emis par le serveur (decalage lateral, corde lancee,
-- ligne d'arrivee). Le client ne peut jamais valider une etape : sa seule demande est « Skip » (PASSER, toujours permis).
-- Etat persiste (profil.Tutorial) : { Step = 1..3 en cours, 14 = termine, Flags = { noms }, Replays = n, Species = "Hyena" }.
-- Champs conserves tels quels pour compatibilite. MIGRATION : le drapeau « Mini » marque un profil du tutoriel minimal ;
-- tout etat sans ce drapeau (ancien tutoriel en 13 etapes) ou a une etape >= 4 est considere TERMINE (jamais bloque).
local TutorialCourse
if script and script.Parent then
	TutorialCourse = require(script.Parent:WaitForChild("TutorialCourse"))
else
	TutorialCourse = require("./TutorialCourse")
end

local Guide = {}

Guide.COUNT = 3
Guide.FINISHED = 14 -- valeur de Step quand le tutoriel est termine (egale a Profile.TUTORIAL_DONE)
Guide.MAX_FLAGS = 8
Guide.MINI_FLAG = "Mini" -- profil cree pour le tutoriel minimal (voir MIGRATION ci-dessus)
Guide.BRAVO = "Bravo !" -- message de fin (affiche par le client au retour au hub)
Guide.MAX_WORDS = 8 -- une bulle ne depasse jamais ce nombre de mots
-- Animal a lasser du tutoriel (retour v95, R3) : TOUJOURS le Buffle, monture de depart deja possedee. Le tutoriel apprend le
-- geste de capture sans jamais debloquer une autre espece (l'Autruche etait offerte sans capture reelle en course : un
-- profil neuf pouvait la choisir comme monture). Les autres especes s'obtiennent par la progression de l'ile.
Guide.LESSON_SPECIES = { "Buffalo" }
Guide.LESSON_FALLBACK = "Buffalo"

-- Aide des commandes (premieres courses hors tutoriel) : texte EXACT par plateforme, DEUX lignes de 60 caracteres au
-- plus. Dit la regle reelle d'une course normale : sauter, puis RETOMBER SUR UN ANIMAL, sinon c'est perdu (audit G7) ; et
-- les deux autres causes de mort (refonte A) : percuter un rocher ou un animal. La colere ne tue jamais : jamais citee.
-- Lu par Controls.HELP. kind = "Pc" | "Touch" | "Pad".
Guide.HELP = {
	Pc = "Espace : sauter. Retombe sur un animal, sinon tu perds.\nA / D : évite rochers et animaux · Espace en l’air : plonger",
	Touch = "Glisse en haut : sauter. Retombe sur un animal, sinon perdu.\nGlisse : évite rochers, animaux · Touche en l’air : plonger",
	Pad = "A : sauter. Retombe sur un animal, sinon tu perds.\nStick : évite rochers et animaux · X en l’air : plonger",
}
Guide.HELP_MAX_LINE = 60
-- Rappel unique (3 s) a la premiere vraie course de la session (hors tutoriel, ou un saut libre fait perdre).
Guide.RULE_REMINDER = "Retombe sur un animal !"
Guide.RULE_REMINDER_SECONDS = 3

-- Texte du rappel a montrer au depart d'une course, ou nil. memo (table du client) retient qu'il a deja ete montre.
function Guide.ruleReminder(memo, tutorialRun: boolean?): string?
	if tutorialRun or type(memo) ~= "table" or memo.RuleReminded then
		return nil
	end
	memo.RuleReminded = true
	return Guide.RULE_REMINDER
end

local FLAG_COIN_GRANT = "CoinGrant"
Guide.FLAG_COIN_GRANT = FLAG_COIN_GRANT -- dotation de depart existante : une seule fois, jamais deux

local function pcText(pc, touch, pad)
	return { Pc = pc, Touch = touch, Pad = pad or pc }
end

-- Id : identifiant stable ; Event : evenement serveur qui valide ; Text : bulle (nil = rien a l'ecran) ;
-- Last : derniere etape (valider = tutoriel termine).
Guide.STEPS = {
	{
		Number = 1,
		Id = "Steer",
		Event = "Steered",
		Text = pcText(
			"Touches A / D pour esquiver",
			"Glisse à gauche / droite pour esquiver",
			"Stick gauche / droite pour esquiver"
		),
		Accept = function(_, info)
			return type(info.Offset) == "number" and info.Offset >= TutorialCourse.STEER_MIN
		end,
	},
	{
		Number = 2,
		Id = "Lasso",
		Event = "RopeThrown",
		Text = pcText(
			-- textes EXACTS des commandes reelles (Controls) : saut au geste explicite, plongeon en l'air (vocabulaire
			-- unique « plonger » pour l'action de vol, audit G7)
			"Espace : saute. En l’air, Espace : plonge",
			"Saute (glisse en haut), puis touche : plonge",
			"A : saute. En l’air, X : plonge"
		),
	},
	{
		Number = 3,
		Id = "Course",
		Event = "CourseFinished",
		Text = nil, -- la fin de course est silencieuse jusqu'au « Bravo ! »
		Last = true,
		Accept = function(_, info)
			return type(info.Length) == "number" and info.Length >= TutorialCourse.LENGTH
		end,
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

-- Etat propre (copie) a partir d'une valeur quelconque (profil, reseau...).
-- Pas d'etat valide : tutoriel termine si `legacy` (ancien profil avec progression), sinon etape 1 (drapeau « Mini »).
-- MIGRATION : etape 1..3 SANS le drapeau « Mini » = ancien tutoriel en cours ; etape >= 4 = ancien tutoriel avance : dans
-- les deux cas le tutoriel est TERMINE (jamais bloque, aucune recompense reprise ni reversee).
function Guide.normalize(raw, legacy: boolean?)
	local flags = cleanFlags(type(raw) == "table" and raw.Flags or nil)
	local step
	if type(raw) == "table" and type(raw.Step) == "number" and raw.Step == raw.Step then
		step = math.max(1, math.min(Guide.FINISHED, math.floor(raw.Step)))
		if step < Guide.FINISHED and (step > Guide.COUNT or not table.find(flags, Guide.MINI_FLAG)) then
			step = Guide.FINISHED
		end
	else
		step = legacy and Guide.FINISHED or 1
		if step < Guide.FINISHED and not table.find(flags, Guide.MINI_FLAG) and #flags < Guide.MAX_FLAGS then
			table.insert(flags, Guide.MINI_FLAG)
		end
	end
	local replays = type(raw) == "table"
			and type(raw.Replays) == "number"
			and raw.Replays == raw.Replays
			and raw.Replays
		or 0
	local species = type(raw) == "table" and type(raw.Species) == "string" and #raw.Species <= 32 and raw.Species or ""
	return {
		Step = step,
		Flags = flags,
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

local function nextStep(state, step)
	local out = copy(state)
	out.Step = step.Last and Guide.FINISHED or state.Step + 1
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
	return nextStep(state, step), step
end

-- PASSER : permis a tout moment tant que le tutoriel n'est pas termine ; termine directement le tutoriel (sans dotation).
function Guide.canSkip(state): boolean
	return not Guide.finished(state)
end

function Guide.skip(state)
	if not Guide.canSkip(state) then
		return state, nil
	end
	local step = Guide.current(state)
	local out = copy(state)
	out.Step = Guide.FINISHED
	return out, step
end

-- REGLES DE COURSE ------------------------------------------------------------------------------------------------

-- Tant que le tutoriel n'est pas termine, JOUER lance la course d'entrainement ; ensuite, une course normale.
function Guide.runMode(state): string
	if state ~= nil and not Guide.finished(state) then
		return "Tutorial"
	end
	return "Normal"
end

-- Plafond de progression de la course d'entrainement (voir TutorialCourse.cap). captured : un animal a deja ete capture.
function Guide.paceLimit(state, captured: boolean?): number?
	return TutorialCourse.cap(state and state.Step or Guide.FINISHED, captured)
end

-- Premiere espece de la liste que le joueur n'a pas encore decouverte.
-- Espece de la lecon : le Buffle, quelles que soient les especes deja decouvertes (parametre garde pour compatibilite).
function Guide.lessonSpecies(_discovered): string
	return Guide.LESSON_SPECIES[1] or Guide.LESSON_FALLBACK
end

-- Espece de lecon memorisee dans un tutoriel en cours : seule une espece de LESSON_SPECIES est acceptee (une ancienne
-- sauvegarde qui avait retenu « Ostrich » repasse au Buffle).
function Guide.validLesson(species: any): boolean
	return type(species) == "string" and table.find(Guide.LESSON_SPECIES, species) ~= nil
end

-- AFFICHAGE -------------------------------------------------------------------------------------------------------

-- Texte d'une etape pour un support : "Pc", "Touch" ou "Pad" (nil si l'etape n'affiche rien).
function Guide.text(step, device: string?): string?
	if step == nil or step.Text == nil then
		return nil
	end
	local t = step.Text
	if type(t) == "table" then
		return t[device or "Pc"] or t.Pc
	end
	return t
end

function Guide.wordCount(text: string): number
	local n = 0
	for _ in string.gmatch(text, "%S+") do
		n += 1
	end
	return n
end

-- Boite de la bulle (pixels) : une consigne courte, jamais coupee, jamais plus large que l'ecran (portrait compris).
-- Retourne { w, h, textSize, lines }.
function Guide.bubbleBox(viewW: number, viewH: number, textLen: number)
	local vw = (type(viewW) == "number" and viewW == viewW and viewW >= 100) and viewW or 800
	local vh = (type(viewH) == "number" and viewH == viewH and viewH >= 100) and viewH or 600
	local margin = math.clamp(math.floor(math.min(vw, vh) * 0.04), 8, 24)
	local w = math.max(math.min(vw - 2 * margin, 460), 160)
	local len = math.max(math.floor(textLen or 0), 1)
	local textSize = math.clamp(math.floor(vh * 0.04), 18, 26)
	local maxH = math.floor(vh * 0.22)
	while true do
		local perLine = math.max(math.floor((w - 24) / (textSize * 0.58)), 4)
		local lines = math.ceil(len / perLine)
		local h = lines * math.floor(textSize * 1.25) + 20
		if h <= maxH or textSize <= 14 then
			return { w = w, h = math.max(h, 44), textSize = textSize, lines = lines }
		end
		textSize -= 1
	end
end

-- Vue envoyee au client : numero d'etape et indicateurs (le texte est resolu cote client).
function Guide.view(state)
	return {
		Step = state.Step,
		Count = Guide.COUNT,
		Finished = Guide.finished(state),
		CanSkip = Guide.canSkip(state),
		Species = state.Species,
	}
end

return Guide
