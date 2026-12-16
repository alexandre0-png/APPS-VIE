-- Descent (service serveur) : récompense la descente libre et l'exploration à partir de données SERVEUR uniquement
-- (position du personnage échantillonnée toutes les 0,5 s, horloge serveur, attributs posés par le serveur).
-- Aucune remote : le client ne peut rien déclarer. Versements : Progression.reportActivity (anti-répétition,
-- plafonds, premières fois, passes, saison) ; événements de mission : Missions.report.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = ReplicatedStorage.Config
local DescentConfig = require(Config.Descent)
local Exploration = require(Config.Exploration)
local Limits = require(Config.Limits)
local EconomyConfig = require(Config.Economy)
local ProgressionConfig = require(Config.Progression)

local DescentCore = require(script.DescentCore)
local ExplorationCore = require(script.ExplorationCore)

local Descent = {}

local deps: any = {}
local core
local geo
local tracksById: { [string]: any } = {}
local visitedCache: { [Player]: { [string]: boolean } } = {}
local acc = 0

local function rootOf(player: Player)
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

-- Le joueur glisse-t-il vraiment (attribut posé par le serveur Glisse), hors remontée, match et zone NoGlide ?
local function allowed(player: Player): (boolean, string?)
	local char = player.Character
	if not char then
		return false, nil
	end
	local discipline = char:GetAttribute(Limits.Movement.GlideAttribute)
	if discipline == nil or discipline == "none" then
		return false, nil
	end
	if char:GetAttribute("OnLift") or char:GetAttribute(Limits.InMatchAttribute) then
		return false, nil
	end
	if CollectionService:HasTag(char, Limits.NoGlideTag) then
		return false, nil
	end
	return true, tostring(discipline)
end

local function onDescent(player: Player, ev, discipline: string?)
	local track = tracksById[ev.trackId]
	if not track then
		return
	end
	local best = deps.progression.recordBest(player, "descent:" .. ev.trackId, ev.durationSec)
	local res = deps.progression.reportActivity(player, {
		activity = "descent",
		difficulty = ProgressionConfig.TrackDifficulty[track.difficulty] or 0,
		factor = if best then 1 else 0,
		result = if best then "pb" else "finish",
		content = "descent:" .. ev.trackId,
		durationSec = ev.durationSec,
		discipline = discipline,
		txId = string.sub(string.format("descent:%s:%d:%d", ev.trackId, player.UserId, math.floor(os.time())), 1, 64),
	})
	if res.ok and deps.missions then
		deps.missions.report(player, "descent_finished", {
			difficulty = track.difficulty,
			discipline = discipline,
			trackId = ev.trackId,
			night = track.night == true,
			distance = ev.distance,
		})
	end
end

local function onDiscover(player: Player, poi)
	local visited = visitedCache[player]
	if not visited then
		return
	end
	visited[poi.id] = true -- marqué avant le rapport : aucune double découverte pendant un appel qui cède
	local res = deps.progression.reportActivity(player, {
		activity = "exploration",
		difficulty = poi.value or 0.5,
		factor = 0,
		result = "finish",
		content = "poi:" .. poi.id,
		durationSec = EconomyConfig.AntiFarm.minRunSeconds,
		txId = string.sub(string.format("poi:%s:%d", poi.id, player.UserId), 1, 64),
	})
	if res.ok then
		deps.progression.markVisited(player, poi.id)
		if deps.missions then
			deps.missions.report(player, "poi_discovered", { poiId = poi.id })
		end
	else
		visited[poi.id] = nil -- réessai à la prochaine visite
	end
end

local function step()
	local now = workspace:GetServerTimeNow()
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		if root and deps.playerData.isLoaded(player) then
			local pos = { X = root.Position.X, Y = root.Position.Y, Z = root.Position.Z }
			local ok, discipline = allowed(player)
			local ev = core:sample(player.UserId, pos, now, ok)
			if ev then
				task.spawn(onDescent, player, ev, discipline)
			end
			local visited = visitedCache[player]
			if visited then
				local poi = ExplorationCore.find(geo, Exploration.List, Exploration.DefaultRadius, pos, visited)
				if poi then
					task.spawn(onDiscover, player, poi)
				end
			end
		end
	end
end

function Descent.init(init)
	deps = init
	assert(deps.playerData and deps.progression, "Descent : playerData et progression requis")
	geo = require(ServerScriptService.Competitions.Geometry)
	local Tracks = require(Config.Tracks)
	local list = {}
	for _, def in Tracks.list(RunService:IsStudio()) do
		if def.race and def.difficulty then
			table.insert(list, def)
			tracksById[def.id] = def
		end
	end
	local glideMax = deps.glideMax or Limits.Movement.GlideFallbackSpeed
	core = DescentCore.new({ geo = geo, tracks = list, cfg = DescentConfig, maxSpeed = glideMax })
	deps.playerData.Loaded:connect(function(player)
		visitedCache[player] = deps.progression.visitedSet(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		visitedCache[player] = nil
		core:forget(player.UserId)
	end)
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= DescentConfig.SampleInterval then
			acc = 0
			step()
		end
	end)
end

return Descent
