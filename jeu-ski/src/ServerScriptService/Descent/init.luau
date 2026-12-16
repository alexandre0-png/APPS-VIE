-- Descent (service serveur) : récompense la descente libre (mesurée par la Glisse) et l'exploration (position serveur
-- échantillonnée toutes les 0,5 s) à partir de données SERVEUR uniquement.
-- Aucune remote : le client ne peut rien déclarer. Versements : Progression.reportActivity (anti-répétition,
-- plafonds, premières fois, passes, saison) ; événements de mission : Missions.report.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = ReplicatedStorage.Config
local DescentConfig = require(Config.Descent)
local Exploration = require(Config.Exploration)
local EconomyConfig = require(Config.Economy)

local DescentRewards = require(script.DescentRewards)
local ExplorationCore = require(script.ExplorationCore)

local Descent = {}

local deps: any = {}
local geo
local visitedCache: { [Player]: { [string]: boolean } } = {}
local acc = 0

local function rootOf(player: Player)
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

-- Descente libre : mesurée par la session Glisse (DescentService + DescentValidator, position serveur à 10 Hz).
-- Ce service consomme DescentApi.descentFinished (mesure seule) et verse : record personnel, Progression.reportActivity
-- (anti-répétition, plafonds, premières fois, passes, saison) puis événement de mission.
local function onDescent(player: Player, summary, req)
	if not req then
		return
	end
	local Tracks = require(Config.Tracks)
	local track = Tracks.get(summary.trackId)
	if not track then
		return
	end
	local improved = false
	if summary.valid == true then
		improved = deps.progression.recordBest(player, "descent:" .. summary.trackId, summary.durationSec)
	end
	local job = DescentRewards.prepare(summary, req, track, improved)
	if not job then
		return
	end
	local res = deps.progression.reportActivity(player, job.req)
	if res.ok and not res.duplicate and deps.missions then
		deps.missions.report(player, job.event, job.payload)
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
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		local visited = visitedCache[player]
		if root and visited and deps.playerData.isLoaded(player) then
			local pos = { X = root.Position.X, Y = root.Position.Y, Z = root.Position.Z }
			local poi = ExplorationCore.find(geo, Exploration.List, Exploration.DefaultRadius, pos, visited)
			if poi then
				task.spawn(onDiscover, player, poi)
			end
		end
	end
end

function Descent.init(init)
	deps = init
	assert(deps.playerData and deps.progression, "Descent : playerData et progression requis")
	geo = require(ServerScriptService.Competitions.Geometry)
	deps.playerData.Loaded:connect(function(player)
		visitedCache[player] = deps.progression.visitedSet(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		visitedCache[player] = nil
	end)
	-- Descente mesurée par la Glisse : ce service est le seul chemin de versement vers Progression.
	local apiNode = ServerScriptService:FindFirstChild("Glisse") and ServerScriptService.Glisse:FindFirstChild("DescentApi")
	if apiNode then
		local ok, api = pcall(require, apiNode)
		if ok then
			-- DescentApi = mesure seule : le versement passe uniquement par ce service.
			api.descentFinished:connect(function(player, summary, req)
				onDescent(player, summary, req)
			end)
		else
			warn("[Descent] DescentApi indisponible : " .. tostring(api))
		end
	else
		warn("[Descent] Glisse.DescentApi absent : aucune descente libre ne sera récompensée")
	end
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc >= DescentConfig.SampleInterval then
			acc = 0
			step()
		end
	end)
end

return Descent
