-- Descent (service serveur) : récompense la descente libre (mesurée par la Glisse) et l'exploration (position serveur
-- échantillonnée toutes les 0,5 s) à partir de données SERVEUR uniquement.
-- Aucune remote : le client ne peut rien déclarer. Versements : Progression.reportActivity (anti-répétition,
-- plafonds, premières fois, passes, saison) ; événements de mission : Missions.report.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = ReplicatedStorage.Config
local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local DescentConfig = require(Config.Descent)
local Exploration = require(script.ExplorationPois)
local EconomyConfig = require(Config.Economy)
local Rewards = require(Config.Rewards)

local DescentRewards = require(script.DescentRewards)
local ExplorationCore = require(script.ExplorationCore)

local Descent = {}

local deps: any = {}
local geo
local explorer
local visitedCache: { [Player]: { [string]: boolean } } = {}
local acc = 0

local function rootOf(player: Player)
	local char = player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

-- Descente libre : mesurée par la session Glisse (DescentService + DescentValidator, position serveur à 10 Hz).
-- Ce service consomme DescentApi.descentFinished (mesure seule) et verse : record personnel, Progression.reportActivity
-- (anti-répétition, plafonds, premières fois, passes, saison) puis événement de mission.
-- Notification du joueur (événement serveur -> client DescentResult) : valeurs issues du serveur uniquement, au plus un
-- envoi par seconde et par joueur pour un même type (anti-spam), jamais de nombre décidé par le client.
local lastSent: { [Player]: { [string]: number } } = {}
local function notify(player: Player, payload)
	if not payload or not deps.router or player.Parent == nil then
		return
	end
	local sent = lastSent[player] or {}
	lastSent[player] = sent
	local now = os.clock()
	if sent[payload.kind] and now - sent[payload.kind] < DescentConfig.NotifyMinInterval then
		return
	end
	sent[payload.kind] = now
	deps.router.fire(Names.DescentResult, player, payload)
end

-- Missions, défi du jour, succès (Missions.report les alimente tous) : toute descente valide compte une fois.
local function countDescent(player: Player, summary, track)
	if deps.missions then
		deps.missions.report(player, "descent_finished", DescentRewards.mission(summary, track, summary.discipline))
	end
end

local function onDescent(player: Player, summary, req)
	local Tracks = require(Config.Tracks)
	local track = type(summary) == "table" and Tracks.get(summary.trackId) or nil
	if not req or not track then
		-- Non récompensable (délai entre deux descentes, durée sous le seuil...) : le joueur en est informé.
		notify(player, DescentRewards.result(summary, nil, nil, DescentConfig.TooShortNotice))
		if track and summary.countable == true then
			countDescent(player, summary, track) -- valide mais non payée (délai) : comptée quand même
		end
		return
	end
	-- Record : lu avant, enregistré SEULEMENT après un versement réussi (aucun record pour une descente non payée) ;
	-- la référence d'un 1er passage est plafonnée au temps de référence lent de la piste.
	local key = "descent:" .. summary.trackId
	local improved = summary.valid == true and summary.completed == true and deps.progression.isRecord(player, key, summary.durationSec, DescentConfig.MinImprovementSeconds)
	local job = DescentRewards.prepare(summary, req, track, improved)
	if not job then
		notify(player, DescentRewards.result(summary, nil, nil, DescentConfig.TooShortNotice))
		return
	end
	local res = deps.progression.reportActivity(player, job.req)
	notify(player, DescentRewards.result(summary, job, res))
	if res.ok and not res.duplicate then
		local slow = track.race and track.race.parTime and track.race.parTime.slow
		if summary.completed == true then -- une descente partielle n'a pas de temps comparable
			deps.progression.recordBest(player, key, summary.durationSec, slow, DescentConfig.MinImprovementSeconds)
		end
		if deps.missions then
			deps.missions.report(player, job.event, job.payload)
		end
	elseif not res.ok and res.err ~= "too_short" and summary.countable == true then
		countDescent(player, summary, track) -- versement refusé (Économie) : la descente reste valide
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
		notify(player, DescentRewards.discovery(poi, res))
		deps.progression.markVisited(player, poi.id)
		if deps.missions then
			deps.missions.report(player, "poi_discovered", { poiId = poi.id })
		end
	else
		-- Échec du versement : nouvel essai après RetrySeconds seulement (pas de rapport toutes les 0,5 s).
		task.delay(DescentConfig.RetrySeconds, function()
			visited[poi.id] = nil
		end)
	end
end

local function step()
	local now = workspace:GetServerTimeNow()
	for _, player in Players:GetPlayers() do
		local root = rootOf(player)
		local visited = visitedCache[player]
		if root and visited and deps.playerData.isLoaded(player) then
			local pos = { X = root.Position.X, Y = root.Position.Y, Z = root.Position.Z }
			local poi = explorer:sample(player.UserId, pos, now, Exploration.List, visited)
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
	-- Vitesse maximale de glisse : GlisseConfig.world.maxSpeed (comme AntiExploit), repli Limits.Movement.GlideFallbackSpeed.
	local maxSpeed = deps.glideMax
	if maxSpeed == nil then
		local ok, glisse = pcall(function()
			return require(ReplicatedStorage.Modules.Glisse.GlisseConfig)
		end)
		maxSpeed = ok and glisse.world and glisse.world.maxSpeed or require(Config.Limits).Movement.GlideFallbackSpeed
	end
	-- Carnet de découvertes : lecture seule, aucune position envoyée pour un point non découvert.
	if deps.router and deps.router.onInvoke then
		deps.router.onInvoke(Names.RequestDiscoveries, function(player)
			local visited = visitedCache[player] or deps.progression.visitedSet(player)
			return ExplorationCore.book(Exploration.List, visited, function(value)
				return Rewards.payout("exploration", value, 0)
			end)
		end)
	end
	explorer = ExplorationCore.new({
		geo = geo,
		maxSpeed = maxSpeed,
		speedTolerance = DescentConfig.SpeedTolerance,
		confirmSamples = DescentConfig.ConfirmSamples,
		defaultRadius = Exploration.DefaultRadius,
	})
	deps.playerData.Loaded:connect(function(player)
		visitedCache[player] = deps.progression.visitedSet(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		visitedCache[player] = nil
		explorer:forget(player.UserId)
		lastSent[player] = nil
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
			local ok, err = pcall(step)
			if not ok then
				warn("[Descent] échantillon : " .. tostring(err))
			end
		end
	end)
end

return Descent
