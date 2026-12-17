-- Ambience (serveur) : publie l'ambiance commune (Config/Ambiences) dans les attributs de ReplicatedStorage.
--   Ski_Ambience   = id de l'ambiance courante
--   Ski_AmbienceAt = GetServerTimeNow() du dernier changement (le client en déduit l'avancement de la transition)
-- Rotation déterministe sur l'heure serveur (AmbienceCore.scheduleAt) ; un événement peut imposer une ambiance
-- pour une durée bornée (setOverride, appel serveur uniquement). Aucune remote nouvelle : rien n'est piloté par un client.
-- Événements (AmbienceCore.eventsBetween / stormPhaseAt, dérivés de l'heure serveur) :
--   Ski_Storm      = none | warning | storm | clearing      Ski_StormAt = début de la tempête (heure serveur, 0 si aucune)
--   Ski_StormUntil = fin de la tempête (0 si aucune)        Ski_Event / Ski_EventAt = dernier événement et son heure
-- Le préavis de tempête est annoncé UNE fois par événement via la remote existante Notify (clé de Locale, toast côté Interface) :
-- l'intervalle ]dernier tick, tick courant] est parcouru une seule fois, donc aucun doublon avec plusieurs joueurs ; une reconnexion
-- ou une arrivée tardive ne reçoit rien (elle lit les attributs). Un serveur lancé en pleine alerte ne l'annonce pas après coup.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.Ambiences)
local AmbienceCore = require(ReplicatedStorage.Shared.AmbienceCore)

local Ambience = {}

local MAX_OVERRIDE_SECONDS = 3600
local override: { id: string, untilT: number }? = nil
local current: string? = nil
local started = false
local lastTick: number? = nil
local published: { [string]: any } = {}
local notifier: ((string) -> ())? = nil

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function publish(id: string)
	if id == current then
		return
	end
	current = id
	ReplicatedStorage:SetAttribute("Ski_AmbienceAt", now())
	ReplicatedStorage:SetAttribute("Ski_Ambience", id)
end

local function desired(t: number): string
	if override and t < override.untilT then
		return override.id
	end
	override = nil
	local id = AmbienceCore.scheduleAt(Config, t)
	return id
end

local function setAttr(name: string, value: any)
	if published[name] ~= value then
		published[name] = value
		ReplicatedStorage:SetAttribute(name, value)
	end
end

-- Toast aux joueurs présents : remote Notify existante (clé de Locale). Remplaçable pour les tests.
local function defaultNotify(key: string)
	local folder = ReplicatedStorage:FindFirstChild("Remotes")
	local remote = folder and folder:FindFirstChild("Notify")
	if remote and remote:IsA("RemoteEvent") then
		remote:FireAllClients(key)
	end
end

function Ambience.setNotifier(fn: ((string) -> ())?)
	notifier = fn
end

-- Un pas d'événements : phases de tempête publiées, événements nouveaux parcourus une fois.
local function stepEvents(t: number)
	local previous = lastTick
	lastTick = t
	if override and t < override.untilT then
		setAttr("Ski_Storm", "none")
		setAttr("Ski_StormAt", 0)
		setAttr("Ski_StormUntil", 0)
		return
	end
	local phase, startT, untilT = AmbienceCore.stormPhaseAt(Config, t)
	setAttr("Ski_StormAt", if phase == "none" then 0 else startT)
	setAttr("Ski_StormUntil", untilT)
	setAttr("Ski_Storm", phase)
	if previous == nil then
		return -- premier pas : on ne rejoue pas le passé (aucune annonce tardive)
	end
	for _, ev in AmbienceCore.eventsBetween(Config, previous, t) do
		setAttr("Ski_EventAt", ev.at)
		setAttr("Ski_Event", ev.id)
		if ev.id == "storm_warning" then
			local send = notifier or defaultNotify
			local ok, err = pcall(send, Config.Events.Storm.noticeKey)
			if not ok then
				warn("[Ambience] annonce de tempête impossible : " .. tostring(err))
			end
		end
	end
end

-- Impose une ambiance (événement, météo scénarisée). Renvoie false si l'id est inconnu.
function Ambience.setOverride(id: string, seconds: number): boolean
	if type(id) ~= "string" or not Config.Presets[id] or type(seconds) ~= "number" or seconds ~= seconds then
		return false
	end
	override = { id = id, untilT = now() + math.clamp(seconds, 1, MAX_OVERRIDE_SECONDS) }
	publish(id)
	return true
end

function Ambience.clearOverride()
	override = nil
	publish(desired(now()))
end

function Ambience.current(): string?
	return current
end

-- Un cycle de service (appelé chaque seconde par la boucle ; exposé pour les tests avec une horloge simulée).
function Ambience.tick(t: number)
	publish(desired(t))
	stepEvents(t)
end

function Ambience.init()
	if started then
		return
	end
	started = true
	local errors = AmbienceCore.validate(Config)
	if #errors > 0 then
		warn("[Ambience] configuration invalide : " .. table.concat(errors, " ; "))
	end
	publish(desired(now()))
	stepEvents(now())
	task.spawn(function()
		while true do
			task.wait(1)
			local ok, err = pcall(Ambience.tick, now())
			if not ok then
				warn("[Ambience] tick : " .. tostring(err))
			end
		end
	end)
end

return Ambience
