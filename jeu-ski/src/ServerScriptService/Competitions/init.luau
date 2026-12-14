-- RaceService (Roblox) : colle entre RaceController (logique testée sous Lune) et le moteur. NON testé en Studio.
-- Position = HumanoidRootPart serveur ; horloge = Workspace:GetServerTimeNow() ; jamais de valeur du client hors
-- (trackId, mode) validés par RemoteRouter puis par le contrôleur.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = ReplicatedStorage.Config
local Competitions = require(Config.Competitions)
local EconomyConfig = require(Config.Economy)
local Limits = require(Config.Limits)
local Tracks = require(Config.Tracks)
local TrackKit = require(ReplicatedStorage.Shared.TrackKit)
local Names = require(ReplicatedStorage.Remotes.Definitions).Names

local RaceController = require(script.RaceController)
local Geometry = require(script.Geometry)
local TrackValidator = require(script.TrackValidator)
local TrackRaceAdapter = require(script.TrackRaceAdapter)
local RaceCore = require(script.RaceCore)
local RaceRewards = require(script.RaceRewards)
local RewardBridge = require(script.RewardBridge)
local Records = require(script.Records)
local Plausibility = require(ServerScriptService.AntiExploit.Plausibility)

local RaceService = {}

local controller
local playersByKey = {}

local function keyOf(player: Player): string
	return tostring(player.UserId)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil
	end
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function glideMax(): number?
	local node: Instance? = ReplicatedStorage
	for _, name in Limits.Movement.GlideConfigPath do
		node = node and node:FindFirstChild(name)
	end
	if node and node:IsA("ModuleScript") then
		local ok, cfg = pcall(require, node)
		if ok and type(cfg) == "table" and cfg.world and type(cfg.world.maxSpeed) == "number" then
			return cfg.world.maxSpeed
		end
	end
	return nil
end

-- Reporte l'activité à Progression si elle expose reportActivity (contrat Économie) ; sinon aucune récompense versée.
local function optionalService(name: string, method: string)
	local inst = ServerScriptService:FindFirstChild(name)
	if inst and inst:IsA("ModuleScript") then
		local ok, mod = pcall(require, inst)
		if ok and type(mod) == "table" and type((mod :: any)[method]) == "function" then
			return mod
		end
	end
	return nil
end

function RaceService.init(deps)
	local playerData = deps.playerData
	local router = deps.router
	local progression = deps.progression or optionalService("Progression", "reportActivity")
	local missions = deps.missions or optionalService("Missions", "report")
	if not progression then
		warn("[Competitions] Progression.reportActivity indisponible : les courses ne verseront aucune récompense")
	end
	local trackCache = {}
	local includeDev = RunService:IsStudio()

	controller = RaceController.new({
		now = function()
			return workspace:GetServerTimeNow()
		end,
		cfg = Competitions.Race,
		bridgeCfg = Competitions.Bridge,
		limits = Limits.Movement,
		minRunSeconds = EconomyConfig.AntiFarm.minRunSeconds,
		modules = {
			RaceCore = RaceCore,
			TrackValidator = TrackValidator,
			RaceRewards = RaceRewards,
			RewardBridge = RewardBridge,
			Records = Records,
			Geometry = Geometry,
			Plausibility = Plausibility,
		},
		getTrack = function(trackId)
			local def = Tracks.get(trackId)
			if not def or (def.devOnly and not includeDev) then
				return nil
			end
			if trackCache[trackId] == nil then
				trackCache[trackId] = TrackRaceAdapter.prepare(def, TrackKit, Competitions.Race) or false
			end
			return trackCache[trackId] or nil
		end,
		positionOf = function(key)
			local player = playersByKey[key]
			local root = player and rootOf(player)
			return root and root.Position or nil
		end,
		discipline = function(key)
			local player = playersByKey[key]
			local character = player and player.Character
			local d = character and character:GetAttribute(Limits.Movement.GlideAttribute)
			return if type(d) == "string" and d ~= "none" then d else nil
		end,
		glideMax = glideMax,
		send = function(key, remote, payload)
			local player = playersByKey[key]
			if player then
				router.fire(remote, player, payload)
			end
		end,
		recordsGet = function(key)
			local player = playersByKey[key]
			local stats = player and playerData.get(player, "stats")
			return stats and stats.records
		end,
		recordsUpdate = function(key, fn)
			local player = playersByKey[key]
			if not player then
				return false
			end
			local ok = playerData.update(player, "stats", function(stats)
				stats.records = stats.records or {}
				fn(stats.records)
			end)
			return ok == true
		end,
		playerOf = function(key)
			return playersByKey[key]
		end,
		progression = progression or {
			reportActivity = function()
				return { ok = false, err = "progression_unavailable" }
			end,
		},
		missions = missions or {
			report = function() end,
		},
	})

	local function register(player: Player)
		playersByKey[keyOf(player)] = player
	end
	for _, p in Players:GetPlayers() do
		register(p)
	end
	Players.PlayerAdded:Connect(register)
	Players.PlayerRemoving:Connect(function(player)
		local key = keyOf(player)
		controller:leave(key)
		playersByKey[key] = nil
	end)

	router.on(Names.RaceJoin, function(player: Player, trackId: string, mode: string)
		local ok, err = controller:join(keyOf(player), trackId, mode)
		if not ok then
			router.fire(Names.Notify, player, "race.error." .. tostring(err))
		end
	end)
	router.on(Names.RaceLeave, function(player: Player)
		controller:requestLeave(keyOf(player))
	end)

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 0.1 then
			accumulator = 0
			local ok, err = pcall(controller.tick, controller, workspace:GetServerTimeNow())
			if not ok then
				warn("[Competitions] tick : " .. tostring(err))
			end
		end
	end)
end

-- Appel du service Glisse / chute : repositionnement légitime d'un coureur (ne compte pas comme téléportation).
function RaceService.reposition(player: Player, pos: Vector3)
	if controller then
		controller:reposition(keyOf(player), pos, workspace:GetServerTimeNow())
	end
end

function RaceService.stats()
	return controller and controller.stats or {}
end

return RaceService
