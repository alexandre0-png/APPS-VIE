-- Tutorial : etat du tutoriel cote SERVEUR (persistance, evenements, reprise). La logique pure est dans Guide et
-- TutorialCourse ; ce module ne fait que la brancher sur le profil (DataService) et sur le client (action « Tutorial »).
-- Regle absolue : une etape n'est validee que par un evenement emis par le serveur (Tutorial.event) apres une action reelle ;
-- le client ne peut qu'envoyer Ack / Skip / Practice, qui passent par Guide.clientEvent / Guide.canSkip.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local GameConfig = require(WildRush:WaitForChild("GameConfig"))
local Guide = require(WildRush:WaitForChild("Guide"))
local TutorialCourse = require(WildRush:WaitForChild("TutorialCourse"))
local Habitats = require(WildRush:WaitForChild("Habitats"))
local Layout = require(WildRush:WaitForChild("ZooLayout"))
local Hub = require(WildRush:WaitForChild("Hub"))
local AnimalConfig = require(WildRush:WaitForChild("AnimalConfig"))

local DataService = require(script.Parent:WaitForChild("DataService"))

local Tutorial = {}

local notify = function() end
local listener = nil -- fn(player, kind, step, state) : "Step" (etape validee) ou "Coins" (dotation creditee)
local sessions = {} -- [player] = { Step, StepAt, Fails } : compteurs de la session (non sauvegardes)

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

local function session(player, step)
	local s = sessions[player]
	if not s or s.Step ~= step then
		s = { Step = step, StepAt = os.clock(), Fails = 0 }
		sessions[player] = s
	end
	return s
end

-- Etat courant (copie propre) ou nil si le tutoriel est desactive ou le profil pas charge.
function Tutorial.state(player)
	if not Tutorial.enabled() then
		return nil
	end
	local data = DataService.data(player)
	if not data then
		return nil
	end
	local state = Guide.normalize(data.Tutorial, false)
	if GameConfig.Pause.Zoo then
		local skipped = Guide.skipZooSteps(state)
		if skipped ~= state then
			state = skipped
			store(player, state)
		end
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

local function context(player, state)
	local s = session(player, state.Step)
	return { Fails = s.Fails, Elapsed = os.clock() - s.StepAt }
end

-- Envoie l'etat au client. extra : { Done = numero d'etape validee, Detail = table }.
function Tutorial.push(player, extra)
	local state = Tutorial.state(player)
	if not state then
		return
	end
	local payload = Guide.view(state, context(player, state))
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
	if state.Species ~= "" then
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

-- Etape 12 : le joueur doit pouvoir payer sa premiere amelioration. Dotation UNIQUE (drapeau persiste) de la difference.
local function ensureGrant(player, state)
	if state.Step ~= 12 or Guide.hasFlag(state, Guide.FLAG_COIN_GRANT) then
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
		notify(player, "Message", "CADEAU DU ZOO : TU PEUX PAYER TA PREMIÈRE AMÉLIORATION")
		if listener then
			listener(player, "Coins", nil, marked)
		end
	end
	return marked
end

local function statsOf(species)
	local animal = AnimalConfig.Animals[species]
	if not animal then
		return nil
	end
	return {
		Name = animal.DisplayName,
		Speed = math.floor(animal.Speed or 0),
		Resist = math.floor(animal.AngerTime or 0),
	}
end

local function afterChange(player, step, state, info)
	sessions[player] = nil
	state = ensureGrant(player, state)
	local extra = { Done = step.Number }
	if step.Id == "Swap" then
		extra.Detail = statsOf(info and info.Species)
	end
	saveNow(player)
	Tutorial.push(player, extra)
	local now = Guide.current(state)
	if now and now.Skip == "timed" then
		local stepNumber = state.Step
		task.delay(Guide.SKIP_SECONDS + 0.5, function()
			local s = Tutorial.state(player)
			if s and s.Step == stepNumber then
				Tutorial.push(player) -- le bouton PASSER devient disponible
			end
		end)
	end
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
	if step.Id == "Swap" and nextState.Species == "" and type(info) == "table" then
		nextState = Guide.withSpecies(nextState, info.Species)
	end
	store(player, nextState)
	afterChange(player, step, nextState, info)
	return step
end

-- Demandes du client : seules « Ack », « Skip » et « Practice » existent (le reste est ignore par Guide.clientEvent).
function Tutorial.ack(player)
	local state = Tutorial.state(player)
	if not state then
		return nil
	end
	local eventId = Guide.clientEvent(state, "Ack")
	if not eventId then
		return nil
	end
	return Tutorial.event(player, eventId, {})
end

function Tutorial.skip(player)
	local state = Tutorial.state(player)
	if not state then
		return nil
	end
	local nextState, step = Guide.skip(state, context(player, state))
	if not step then
		return nil
	end
	store(player, nextState)
	afterChange(player, step, nextState, nil)
	return step
end

-- Un echec (pardon) sur l'etape de course courante : l'aide se renforce, PASSER se debloque apres Guide.SKIP_FAILS.
function Tutorial.fail(player): number
	local state = Tutorial.state(player)
	if not state or Guide.finished(state) then
		return 0
	end
	local s = session(player, state.Step)
	s.Fails += 1
	Tutorial.push(player)
	return s.Fails
end

-- Mode de la course demandee : "Tutorial" (etapes 1 a 9), "Practice" (tutoriel termine, entrainement sans recompense) ou nil
-- (course normale). Le client ne peut pas forcer le mode : seule la demande « Practice » est lue, et seulement apres la fin.
function Tutorial.runMode(player, requested)
	local state = Tutorial.state(player)
	if not state then
		return nil
	end
	if Guide.finished(state) then
		return requested == "Practice" and "Practice" or nil
	end
	return Guide.runMode(state) == "Tutorial" and "Tutorial" or nil
end

-- Espece de la lecon (premier animal nouveau). persist : l'ecrit dans le profil (course du tutoriel).
function Tutorial.lesson(player, persist): string
	local data = DataService.data(player)
	local state = Tutorial.state(player) or Guide.new()
	if state.Species ~= "" then
		return state.Species
	end
	local species = Guide.lessonSpecies(data and data.Discovered or {})
	if persist and data and Tutorial.enabled() then
		store(player, Guide.withSpecies(state, species))
	end
	return species
end

-- JOUER pressee pendant la visite du zoo (etapes 1 a 3) : ces etapes d'explication sont passees, on arrive a la zone de rodeo.
function Tutorial.enterRodeo(player)
	local state = Tutorial.state(player)
	if state and state.Step < 4 then
		local nextState = Guide.skipZooSteps(state)
		store(player, nextState)
		saveNow(player)
		Tutorial.push(player)
	end
end

function Tutorial.countReplay(player)
	local state = Tutorial.state(player)
	if state then
		store(player, Guide.withReplay(state))
	end
end

-- Plafond de progression de la course d'entrainement pour ce joueur (nil = libre).
function Tutorial.paceLimit(player, practice)
	local state = Tutorial.state(player)
	return Guide.paceLimit(state, practice)
end

-- ZooService : l'enclos d'une espece de la lecon n'est pas pose tout seul avant l'etape « installer un animal ».
function Tutorial.allowAutoPen(player, species): boolean
	local state = Tutorial.state(player)
	if not state or Guide.finished(state) or state.Step > 11 then
		return true
	end
	return species ~= state.Species
end

-- ZooService : action du zoo traitee (request, result de ZooActions, etat du zoo pour la verification de l'enclos).
function Tutorial.zooAction(player, request, result, zooState)
	local state = Tutorial.state(player)
	if not state or Guide.finished(state) or type(request) ~= "table" then
		return
	end
	local species = state.Species ~= "" and state.Species or nil
	local placed = species ~= nil and zooState ~= nil and Layout.penOf(zooState, species) ~= nil
	for _, e in ipairs(Guide.zooEvents(request.action, result, { PenPlaced = placed, Species = species })) do
		Tutorial.event(player, e.Event, e.Info)
	end
end

function Tutorial.release(player)
	sessions[player] = nil
end

Tutorial.Course = TutorialCourse

return Tutorial
