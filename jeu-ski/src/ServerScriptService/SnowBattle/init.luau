-- SnowBattleService (Roblox) : colle entre BattleController (testé sous Lune) et le moteur. NON testé en Studio.
-- Le client n'envoie que (direction, charge) ; origine, vitesse, dégâts, touches, scores et récompenses sont serveur.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = ReplicatedStorage.Config
local Competitions = require(Config.Competitions)
local EconomyConfig = require(Config.Economy)
local Limits = require(Config.Limits)
local Names = require(ReplicatedStorage.Remotes.Definitions).Names

local BattleController = require(script.BattleController)
local BattleCore = require(script.BattleCore)
local ProjectilePool = require(script.ProjectilePool)
local Ballistics = require(script.Ballistics)
local ZoneControl = require(script.ZoneControl)
local Matchmaker = require(script.Matchmaker)
local BattleRewards = require(script.BattleRewards)
local Geometry = require(ServerScriptService.Competitions.Geometry)
local RewardBridge = require(ServerScriptService.Competitions.RewardBridge)

local Service = {}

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

function Service.init(deps)
	local router = deps.router
	local antiExploit = deps.antiExploit
	local progression = deps.progression or optionalService("Progression", "reportPlan")
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.CollisionGroup = "Default"

	controller = BattleController.new({
		now = function()
			return workspace:GetServerTimeNow()
		end,
		cfg = Competitions.Battle,
		mmCfg = Competitions.Matchmaking,
		bridgeCfg = Competitions.Bridge,
		minRunSeconds = EconomyConfig.AntiFarm.minRunSeconds,
		modules = {
			BattleCore = BattleCore,
			ProjectilePool = ProjectilePool,
			Ballistics = Ballistics,
			ZoneControl = ZoneControl,
			Matchmaker = Matchmaker,
			Geometry = Geometry,
			BattleRewards = BattleRewards,
			RewardBridge = RewardBridge,
		},
		positionOf = function(key)
			local player = playersByKey[key]
			local root = player and rootOf(player)
			return root and root.Position or nil
		end,
		levelOf = function(key)
			local player = playersByKey[key]
			local summary = player and progression and progression.summary and progression.summary(player)
			return summary and summary.level or 1
		end,
		-- discipline : jamais lue d'un attribut déclaré par le client ; Config.Competitions.Bridge.DefaultDiscipline s'applique.
		discipline = function()
			return nil
		end,
		setInMatch = function(key, value)
			local player = playersByKey[key]
			local character = player and player.Character
			if character then
				character:SetAttribute(Limits.InMatchAttribute, value)
			end
		end,
		send = function(key, remote, payload)
			local player = playersByKey[key]
			if player then
				router.fire(remote, player, payload)
			end
		end,
		playerOf = function(key)
			return playersByKey[key]
		end,
		raycast = function(a, b)
			local from, to = Vector3.new(a.X, a.Y, a.Z), Vector3.new(b.X, b.Y, b.Z)
			local result = workspace:Raycast(from, to - from, rayParams)
			return result and result.Position or nil
		end,
		respawn = function(key, pos)
			local player = playersByKey[key]
			local character = player and player.Character
			if character then
				if antiExploit then
					antiExploit.allowMovement(player, 3)
				end
				character:PivotTo(CFrame.new(pos.X, pos.Y + 3, pos.Z))
			end
		end,
		progression = progression or {
			reportPlan = function()
				return { ok = false, err = "progression_unavailable" }
			end,
		},
	})

	local function register(player: Player)
		playersByKey[keyOf(player)] = player
		-- un personnage réapparu en match (mort puis réapparition) doit retrouver l'attribut InMatch
		player.CharacterAdded:Connect(function(character)
			character:SetAttribute(Limits.InMatchAttribute, controller:isInMatch(keyOf(player)))
		end)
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

	router.on(Names.BattleJoin, function(player: Player, mode: string)
		local ok, err = controller:join(keyOf(player), mode)
		if not ok then
			router.fire(Names.Notify, player, "battle.error." .. tostring(err))
		end
	end)
	router.on(Names.BattleLeave, function(player: Player)
		controller:requestLeave(keyOf(player))
	end)
	router.on(Names.ThrowSnowball, function(player: Player, dir: Vector3, charge: number)
		controller:throw(keyOf(player), dir, charge)
	end)

	-- Parts d'arène taguées NoGlide : AntiExploit y applique la limite de vitesse « à pied ».
	local function tagArena(arenaId: string)
		local folder = workspace:FindFirstChild("BattleArenas")
		local arena = folder and folder:FindFirstChild(arenaId)
		if not arena then
			return
		end
		local function tag(inst: Instance)
			if inst:IsA("BasePart") then
				CollectionService:AddTag(inst, Limits.NoGlideTag)
			end
		end
		tag(arena)
		for _, d in arena:GetDescendants() do
			tag(d)
		end
		arena.DescendantAdded:Connect(tag)
	end
	for _, a in Competitions.Battle.Arenas do
		tagArena(a.id)
	end

	RunService.Heartbeat:Connect(function()
		local ok, err = pcall(controller.tick, controller, workspace:GetServerTimeNow())
		if not ok then
			warn("[SnowBattle] tick : " .. tostring(err))
		end
	end)
end

function Service.stats()
	return controller and controller.stats or {}
end

return Service
