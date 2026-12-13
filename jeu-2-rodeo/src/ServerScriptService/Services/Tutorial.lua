-- Tutorial : etat du tutoriel MINIMAL cote SERVEUR (persistance, evenements, reprise). La logique pure est dans Guide et
-- TutorialCourse ; ce module ne fait que la brancher sur le profil (DataService) et sur le client (action « Tutorial »).
-- Regle absolue : une etape n'est validee que par un evenement emis par le serveur (Tutorial.event) apres une action reelle ;
-- le client ne peut qu'envoyer Skip (PASSER), qui passe par Guide.canSkip.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Guide = require(WildRush:WaitForChild("Guide"))
local TutorialCourse = require(WildRush:WaitForChild("TutorialCourse"))
local Habitats = require(WildRush:WaitForChild("Habitats"))
local Hub = require(WildRush:WaitForChild("Hub"))

local DataService = require(script.Parent:WaitForChild("DataService"))

local Tutorial = {}

local notify = function() end
local listener = nil -- fn(player, kind, step, state) : "Step" (etape validee) ou "Coins" (bonus de depart credite)

function Tutorial.init(sender)
	notify = sender
end

function Tutorial.setListener(fn)
	listener = fn
end

function Tutorial.enabled(): boolean
	return GameConfig.Tutorial ~= nil and GameConfig.Tutorial.Enabled ~= false and GameConfig.TestUnlockAll ~= true
end

local function store(player, state)
	local data = DataService.data(player)
	if not data then
		return
	end
	data.Tutorial = {
		Step = state.Step,
		Flags = table.clone(state.Flags),
		Replays = state.Replays,
		Species = state.Species,
	}
	DataService.markDirty(player)
end

local function saveNow(player)
	task.spawn(DataService.save, player) -- reprise apres deconnexion : chaque etape validee est ecrite tout de suite
end

-- Etat courant (copie propre) ou nil si le tutoriel est desactive ou le profil pas charge.
-- MIGRATION : un ancien tutoriel (13 etapes) en cours est normalise en « termine » et l'etat migre est ecrit.
function Tutorial.state(player)
	if not Tutorial.enabled() then
		return nil
	end
	local data = DataService.data(player)
	if not data then
		return nil
	end
	local state = Guide.normalize(data.Tutorial, false)
	local raw = data.Tutorial
	if type(raw) == "table" and raw.Step ~= state.Step then
		store(player, state)
	end
	return state
end

function Tutorial.step(player): number
	local state = Tutorial.state(player)
	return state and state.Step or Guide.FINISHED
end

-- Vrai tant que le tutoriel n'est pas termine.
function Tutorial.active(player): boolean
	local state = Tutorial.state(player)
	return state ~= nil and not Guide.finished(state)
end

-- Envoie l'etat au client. extra : { Done = numero d'etape validee }.
function Tutorial.push(player, extra)
	local state = Tutorial.state(player)
	if not state then
		return
	end
	local payload = Guide.view(state)
	if extra then
		for k, v in pairs(extra) do
			payload[k] = v
		end
	end
	notify(player, "Tutorial", payload)
end

local function cheapestUpgrade(state)
	local best = nil
	local list = table.clone(Hub.StarterSpecies)
	if Guide.validLesson(state.Species) and not table.find(list, state.Species) then
		table.insert(list, state.Species)
	end
	for _, id in ipairs(list) do
		local cost = Habitats.isKnown(id) and Habitats.upgradeCost(id, 2) or nil
		if cost and (best == nil or cost < best) then
			best = cost
		end
	end
	return best
end

-- Bonus de depart EXISTANT (aucune nouvelle recompense) : a la fin du tutoriel, le joueur peut payer sa premiere amelioration
-- (difference creditee). UNE SEULE FOIS (drapeau persiste, ecrit avant le credit) ; jamais pour un tutoriel passe.
local function ensureGrant(player, state)
	if Guide.hasFlag(state, Guide.FLAG_COIN_GRANT) then
		return state
	end
	local data = DataService.data(player)
	local cost = cheapestUpgrade(state)
	if not data or not cost then
		return state
	end
	local marked = Guide.withFlag(state, Guide.FLAG_COIN_GRANT)
	store(player, marked) -- drapeau d'abord : jamais deux dotations
	if data.Coins < cost then
		data.Coins = cost
		DataService.markDirty(player)
		notify(player, "Message", "BONUS DE DÉPART : TU PEUX PAYER TA PREMIÈRE AMÉLIORATION")
		if listener then
			listener(player, "Coins", nil, marked)
		end
	end
	return marked
end

local function afterChange(player, step, state, completed)
	if completed then
		state = ensureGrant(player, state)
	end
	saveNow(player)
	Tutorial.push(player, { Done = step.Number })
	if listener then
		listener(player, "Step", step, state)
	end
end

-- Evenement REEL du serveur. Retourne l'etape validee (definition) ou nil si l'evenement est ignore.
function Tutorial.event(player, eventId, info)
	local state = Tutorial.state(player)
	if not state then
		return nil
	end
	local nextState, step = Guide.advance(state, eventId, info)
	if not step then
		return nil
	end
	store(player, nextState)
	afterChange(player, step, nextState, step.Last == true)
	return step
end

-- PASSER (seule demande du client) : toujours permis tant que le tutoriel n'est pas termine ; aucun bonus.
function Tutorial.skip(player)
	local state = Tutorial.state(player)
	if not state then
		return nil
	end
	local nextState, step = Guide.skip(state)
	if not step then
		return nil
	end
	store(player, nextState)
	afterChange(player, step, nextState, false)
	return step
end

-- Mode de la course demandee : « Tutorial » tant que le tutoriel n'est pas termine, sinon nil (course normale).
-- Le client ne peut pas forcer le mode : il est decide ici par l'etat serveur.
function Tutorial.runMode(player)
	local state = Tutorial.state(player)
	if state and not Guide.finished(state) then
		return "Tutorial"
	end
	return nil
end

-- Espece de la lecon (animal facile a lasser). persist : l'ecrit dans le profil (course du tutoriel).
function Tutorial.lesson(player, persist): string
	local data = DataService.data(player)
	local state = Tutorial.state(player) or Guide.new()
	if Guide.validLesson(state.Species) then
		return state.Species
	end
	-- R3 (v95) : le tutoriel ne debloque aucune autre espece : lecon = Buffle (deja possede), meme si un ancien
	-- tutoriel en cours avait memorise une autre espece
	local species = Guide.lessonSpecies(data and data.Discovered or {})
	if persist and data and Tutorial.enabled() then
		store(player, Guide.withSpecies(state, species))
	end
	return species
end

-- DRAPEAUX D'INTERFACE (retour v95 R4) : tutoriel d'accueil des menus et explication de la premiere variante, vus UNE
-- seule fois par profil. Ranges dans profil.Tutorial.Flags (champ existant, sauvegarde existante, aucun nouveau
-- DataStore). Le client ne peut poser QUE ces noms ; ils ne donnent rien (aucune recompense, aucune etape validee).
Tutorial.UI_FLAGS = { MenuIntro = true, VariantIntro = true }

local function rawState(player)
	local data = DataService.data(player)
	if not data then
		return nil
	end
	return Tutorial.state(player) or Guide.normalize(data.Tutorial, true)
end

-- { MenuIntro = bool, VariantIntro = bool } (nil si le profil n'est pas charge).
function Tutorial.uiFlags(player)
	local state = rawState(player)
	if not state then
		return nil
	end
	local out = {}
	for name in pairs(Tutorial.UI_FLAGS) do
		out[name] = Guide.hasFlag(state, name)
	end
	return out
end

-- Pose un drapeau d'interface autorise. Retourne vrai s'il est (desormais) pose.
function Tutorial.markUiFlag(player, name)
	if type(name) ~= "string" or not Tutorial.UI_FLAGS[name] then
		return false
	end
	local state = rawState(player)
	if not state then
		return false
	end
	if not Guide.hasFlag(state, name) then
		local marked = Guide.withFlag(state, name)
		if not Guide.hasFlag(marked, name) then
			return false -- liste de drapeaux pleine (MAX_FLAGS)
		end
		store(player, marked)
		saveNow(player)
	end
	return true
end

Tutorial.Course = TutorialCourse

return Tutorial
