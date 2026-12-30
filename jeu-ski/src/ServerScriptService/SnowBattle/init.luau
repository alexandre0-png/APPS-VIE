-- SnowBattleService (Roblox) : colle entre BattleController (testé sous Lune) et le moteur. NON testé en Studio.
-- Le client n'envoie que (direction, charge) ; origine, vitesse, dégâts, touches, scores et récompenses sont serveur.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = ReplicatedStorage.Config
local Competitions = require(Config.Competitions)
local ArenasConfig = require(Config.Arenas)
local EconomyConfig = require(Config.Economy)
local Limits = require(Config.Limits)
local Names = require(ReplicatedStorage.Remotes.Definitions).Names

local BattleController = require(script.BattleController)
local Teleport = require(ServerScriptService.Competitions.Teleport)
local BattleCore = require(script.BattleCore)
local ProjectilePool = require(script.ProjectilePool)
local Ballistics = require(script.Ballistics)
local ZoneControl = require(script.ZoneControl)
local Matchmaker = require(script.Matchmaker)
local Recovery = require(script.Recovery)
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
	-- arènes livrées par Montagne (Config/Arenas) injectées dans la config de bataille
	local battleCfg = table.clone(Competitions.Battle)
	battleCfg.Arenas = ArenasConfig
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.CollisionGroup = "Default"
	-- Personnages exclus du raycast « décor » : une boule qui atteint une jambe est une touche (volume calculé par BattleCore), jamais
	-- un éclat sur un mur. Un coéquipier ou un spectateur n'arrête pas non plus les tirs. Liste refaite à chaque changement : pas de fuite.
	local function refreshRayFilter(leaving: Model?)
		local characters = {}
		for _, p in Players:GetPlayers() do
			if p.Character and p.Character ~= leaving then
				table.insert(characters, p.Character)
			end
		end
		rayParams.FilterDescendantsInstances = characters
	end

	controller = BattleController.new({
		boards = deps.boards,
		activity = deps.activity,
		now = function()
			return workspace:GetServerTimeNow()
		end,
		cfg = battleCfg,
		mmCfg = Competitions.Matchmaking,
		bridgeCfg = Competitions.Bridge,
		minRunSeconds = EconomyConfig.AntiFarm.minRunSeconds,
		modules = {
			BattleCore = BattleCore,
			ProjectilePool = ProjectilePool,
			Ballistics = Ballistics,
			ZoneControl = ZoneControl,
			Matchmaker = Matchmaker,
			Recovery = Recovery,
			Geometry = Geometry,
			BattleRewards = BattleRewards,
			RewardBridge = RewardBridge,
		},
		positionOf = function(key)
			local player = playersByKey[key]
			if player and Teleport.isPending(player) then
				return nil -- arène en cours de chargement : l'ancienne position ne compte pas
			end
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
		others = function()
			local keys = {}
			for _, p in Players:GetPlayers() do
				table.insert(keys, keyOf(p))
			end
			return keys
		end,
		playerOf = function(key)
			return playersByKey[key]
		end,
		raycast = function(a, b)
			local from, to = Vector3.new(a.X, a.Y, a.Z), Vector3.new(b.X, b.Y, b.Z)
			local result = workspace:Raycast(from, to - from, rayParams)
			return result and result.Position or nil
		end,
		respawn = function(key, pos, opts)
			local player = playersByKey[key]
			if player then
				return Teleport.to(antiExploit, player, pos, nil, "battle_spawn", opts)
			end
			return false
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
			refreshRayFilter()
		end)
		player.CharacterRemoving:Connect(refreshRayFilter)
	end
	for _, p in Players:GetPlayers() do
		register(p)
	end
	refreshRayFilter()
	Players.PlayerAdded:Connect(register)
	Players.PlayerRemoving:Connect(function(player)
		local key = keyOf(player)
		controller:leave(key)
		controller:forget(key)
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

	-- Zone NoGlide : boîte INVISIBLE et non solide calculée depuis la CONFIG de l'arène (points d'apparition, zones) + marge,
	-- donc indépendante du décor (pas d'attente de l'arène, pas de débordement sur une piste) ; taguée comme VillageKit.
	local function tagArena(arena)
		local lo, hi
		local function extend(p)
			lo = if lo then Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z)) else Vector3.new(p.X, p.Y, p.Z)
			hi = if hi then Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z)) else Vector3.new(p.X, p.Y, p.Z)
		end
		for _, p in arena.spawns or {} do
			extend(p)
		end
		for _, list in arena.teamSpawns or {} do
			for _, p in list do
				extend(p)
			end
		end
		for _, z in arena.zones or {} do
			local r = z.radius or battleCfg.Zones.DefaultRadius
			extend({ X = z.pos.X - r, Y = z.pos.Y, Z = z.pos.Z - r })
			extend({ X = z.pos.X + r, Y = z.pos.Y, Z = z.pos.Z + r })
		end
		if not lo or not hi then
			return
		end
		local margin = battleCfg.NoGlideMargin
		local folder = workspace:FindFirstChild("BattleArenas") or workspace
		local box = Instance.new("Part")
		box.Name = "NoGlideBox_" .. arena.id
		box.Anchored = true
		box.CanCollide = false
		box.CanQuery = false
		box.CanTouch = false
		box.Transparency = 1
		local height = (hi.Y - lo.Y) + battleCfg.NoGlideHeadroom + 10
		box.Size = Vector3.new(hi.X - lo.X + 2 * margin, height, hi.Z - lo.Z + 2 * margin)
		box.CFrame = CFrame.new((lo.X + hi.X) / 2, lo.Y - 10 + height / 2, (lo.Z + hi.Z) / 2)
		box.Parent = folder
		CollectionService:AddTag(box, Limits.NoGlideTag)
	end
	for _, a in battleCfg.Arenas do
		tagArena(a)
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
