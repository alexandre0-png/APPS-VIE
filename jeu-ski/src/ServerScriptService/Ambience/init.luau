-- Ambience (serveur) : publie l'ambiance commune (Config/Ambiences) dans les attributs de ReplicatedStorage.
--   Ski_Ambience   = id de l'ambiance courante
--   Ski_AmbienceAt = GetServerTimeNow() du dernier changement (le client en déduit l'avancement de la transition)
-- Rotation déterministe sur l'heure serveur (AmbienceCore.scheduleAt) ; un événement peut imposer une ambiance
-- pour une durée bornée (setOverride, appel serveur uniquement). Aucune remote : rien n'est piloté par un client.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Config.Ambiences)
local AmbienceCore = require(ReplicatedStorage.Shared.AmbienceCore)

local Ambience = {}

local MAX_OVERRIDE_SECONDS = 3600
local override: { id: string, untilT: number }? = nil
local current: string? = nil
local started = false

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
	task.spawn(function()
		while true do
			task.wait(5)
			publish(desired(now()))
		end
	end)
end

return Ambience
