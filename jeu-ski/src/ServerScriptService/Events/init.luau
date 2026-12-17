-- EventService (Roblox) : horloge UTC → annonces / compte à rebours / départ / fin d'événements automatiques.
-- Tous les serveurs lisent la même config et la même horloge : aucune coordination réseau. NON testé en Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = ReplicatedStorage.Config
local Competitions = require(Config.Competitions)
local EventsConfig = require(Config.Events)
local Names = require(ReplicatedStorage.Remotes.Definitions).Names

local EventSchedule = require(script.EventSchedule)

local Service = {}

local scheduler
local defs = {}
local upcomingCache = nil -- calendrier public mis en cache (pas de recalcul par appel client)
local UPCOMING_CACHE_SECONDS = 60
local running = {} -- [eventId] = { startAt, endAt }

-- Événements en cours (pour l'interface et les services de course/bataille).
function Service.active()
	return running
end

function Service.upcoming(withinSeconds: number, limit: number)
	return EventSchedule.upcoming(defs, os.time(), withinSeconds, limit)
end

function Service.init(deps)
	local router = deps.router
	local entries = EventsConfig.Schedule or EventsConfig.Rotation or {}
	for _, entry in entries do
		local def, err = EventSchedule.normalize(entry, Competitions.EventRuntime)
		if def then
			table.insert(defs, def)
		else
			warn("[Events] entrée ignorée : " .. tostring(err))
		end
	end
	router.onInvoke(Names.RequestEvents, function(_player: Player)
		-- calendrier public des 7 prochains jours (20 entrées maximum) : lecture seule, aucune donnée de joueur
		local now = os.time()
		if not upcomingCache or now - upcomingCache.at >= UPCOMING_CACHE_SECONDS then
			upcomingCache = { at = now, list = EventSchedule.upcoming(defs, now, 7 * 86400, 20) }
		end
		return upcomingCache.list
	end)
	scheduler = EventSchedule.newScheduler(defs, Competitions.EventRuntime)
	local last = 0
	local function tick(now: number)
		for _, a in scheduler:tick(now) do
			if a.type == "start" then
				running[a.id] = { startAt = a.startAt, endAt = a.endAt }
			elseif a.type == "end" then
				running[a.id] = nil
			end
			if a.type ~= "skipped" then
				router.fireAll(Names.EventAnnounce, a)
			end
		end
	end
	RunService.Heartbeat:Connect(function()
		local now = os.time()
		if now == last then
			return
		end
		last = now
		local ok, err = pcall(tick, now) -- une erreur du planificateur ne doit pas se répéter sans fin ni masquer les secondes suivantes
		if not ok then
			warn("[Events] tick : " .. tostring(err))
		end
	end)
end

return Service
