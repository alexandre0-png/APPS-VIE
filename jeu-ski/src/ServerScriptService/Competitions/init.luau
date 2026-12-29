-- RaceService (Roblox) : colle entre RaceController (logique testée sous Lune) et le moteur. NON testé en Studio.
-- Position = HumanoidRootPart serveur ; horloge = Workspace:GetServerTimeNow() ; jamais de valeur du client hors
-- (trackId, mode) validés par RemoteRouter puis par le contrôleur.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = ReplicatedStorage.Config
local Competitions = require(Config.Competitions)
local FreestyleZones = require(Config.FreestyleZones)
local EconomyConfig = require(Config.Economy)
local Limits = require(Config.Limits)
local Tracks = require(Config.Tracks)
local TrackKit = require(ReplicatedStorage.Shared.TrackKit)
local Names = require(ReplicatedStorage.Remotes.Definitions).Names

local RaceController = require(script.RaceController)
local FreestyleController = require(script.FreestyleController)
local FreestyleContestCore = require(script.FreestyleContestCore)
local GlobalBoards = require(script.GlobalBoards)
local OrderedStoreAdapter = require(script.OrderedStoreAdapter)
local Teleport = require(script.Teleport)
local Activity = require(script.Activity)
local Geometry = require(script.Geometry)
local TrackValidator = require(script.TrackValidator)
local TrackRaceAdapter = require(script.TrackRaceAdapter)
local RaceCore = require(script.RaceCore)
local RaceRewards = require(script.RaceRewards)
local RewardBridge = require(script.RewardBridge)
local Records = require(script.Records)
local Jury = require(script.Jury)
local Plausibility = require(ServerScriptService.AntiExploit.Plausibility)

local RaceService = {}

-- Registre d'activité partagé avec SnowBattle (exclusion mutuelle course / bataille / freestyle).
local activity = Activity.new()
local controller
local freestyle
local boards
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

-- Clé de contenu des sessions libres de Glisse (une seule échelle d'anti-répétition freestyle).
local function freestyleContentKey(): string
	local node: Instance? = ReplicatedStorage
	for _, name in { "Modules", "Glisse", "GlisseConfig" } do
		node = node and node:FindFirstChild(name)
	end
	if node and node:IsA("ModuleScript") then
		local ok, cfg = pcall(require, node)
		if ok and type(cfg) == "table" and cfg.freestyle and type(cfg.freestyle.contentKey) == "string" then
			return cfg.freestyle.contentKey
		end
	end
	return "snowpark"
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

-- Reporte l'activité à Progression si elle expose reportPlan (contrat Économie) ; sinon aucune récompense versée.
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
	local progression = deps.progression or optionalService("Progression", "reportPlan")
	if not progression then
		warn("[Competitions] Progression.reportPlan indisponible : les courses ne verseront aucune récompense")
	end
	local trackCache = {}
	local includeDev = RunService:IsStudio()

	-- async : les écritures de classement ne bloquent jamais la fin d'une course, d'une bataille ou d'un concours (file bornée)
	boards = GlobalBoards.new({ adapter = OrderedStoreAdapter.new(), wait = task.wait, async = true, spawn = task.spawn })
	game:BindToClose(function()
		local ok, err = pcall(boards.flush, boards, 15) -- temps encore en file : écrits avant la fermeture (15 s max)
		if not ok then
			warn("[Competitions] vidage des classements : " .. tostring(err))
		end
	end)
	local raceDeps = {
		boards = boards,
		activity = activity,
		now = function()
			return workspace:GetServerTimeNow()
		end,
		cfg = Competitions.Race,
		bridgeCfg = Competitions.Bridge,
		limits = Limits.Movement,
		minRunSeconds = EconomyConfig.AntiFarm.minRunSeconds,
		minRunFor = EconomyConfig.minRunSecondsFor, -- nil tant que Économie n'est pas intégrée : seuil global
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
			if player and Teleport.isPending(player) then
				return nil -- ligne de départ en cours de chargement : l'ancienne position n'est pas un faux départ
			end
			local root = player and rootOf(player)
			return root and root.Position or nil
		end,
		-- discipline : jamais lue d'un attribut déclaré par le client ; Config.Competitions.Bridge.DefaultDiscipline s'applique.
		discipline = function()
			return nil
		end,
		glideMax = glideMax,
		canEnter = function(key, trackId)
			local player = playersByKey[key]
			if not player or not progression or type(progression.canEnterTrack) ~= "function" then
				return true -- contrat non disponible : pas de restriction supplémentaire
			end
			local ok, res = pcall(progression.canEnterTrack, player, trackId)
			-- contrat Progression : { ok, reason, minLevel } (un booléen est aussi accepté)
			if not ok then
				return false
			end
			if type(res) == "table" then
				return res.ok == true
			end
			return res == true
		end,
		-- Verrou de départ : attribut RaceLocked (lu par GlisseClient : physique suspendue) pendant le compte à rebours
		setLocked = function(key, value)
			local player = playersByKey[key]
			local character = player and player.Character
			if character then
				character:SetAttribute("RaceLocked", value)
			end
		end,
		-- Attribut InRace (lu par la Glisse : aspiration en course) : écrivain UNIQUE = ce service ; retiré à l'arrivée, à
		-- l'abandon, à la disqualification et à la fin de la course (la mort du personnage le supprime avec lui).
		setInRace = function(key, value)
			local player = playersByKey[key]
			local character = player and player.Character
			if character then
				character:SetAttribute("InRace", if value then true else nil)
			end
		end,
		teleport = function(key, pos, lookAt, opts)
			local player = playersByKey[key]
			if player then
				return Teleport.to(deps.antiExploit, player, pos, lookAt, "race_start", opts)
			end
			return false
		end,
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
			reportPlan = function()
				return { ok = false, err = "progression_unavailable" }
			end,
		},
	}
	controller = RaceController.new(raceDeps)

	-- Concours de freestyle : le score vient de Glisse (FreestyleApi) ; inactif si l'API est absente.
	local freestyleApi = deps.freestyleApi
	if freestyleApi == nil then
		local glisse = ServerScriptService:FindFirstChild("Glisse")
		local apiModule = glisse and glisse:FindFirstChild("FreestyleApi")
		if apiModule and apiModule:IsA("ModuleScript") then
			local ok, mod = pcall(require, apiModule)
			freestyleApi = if ok then mod else nil
		end
	end
	local freestyleCfg = table.clone(Competitions.Freestyle)
	freestyleCfg.Zones = FreestyleZones
	if freestyleApi then
		freestyle = FreestyleController.new({
			activity = activity,
			now = function()
				return workspace:GetServerTimeNow()
			end,
			-- zones de concours livrées par Montagne (Config/FreestyleZones, fichier généré)
			cfg = freestyleCfg,
			bridgeCfg = Competitions.Bridge,
			minRunSeconds = EconomyConfig.AntiFarm.minRunSeconds,
			modules = { ContestCore = FreestyleContestCore, Jury = Jury, Records = Records },
			recordsUpdate = raceDeps.recordsUpdate, -- record personnel de score par parc
			api = freestyleApi,
			boards = boards,
			send = function(key, remote, payload)
				local player = playersByKey[key]
				if player then
					router.fire(remote, player, payload)
				end
			end,
			playerOf = function(key)
				return playersByKey[key]
			end,
			canEnter = raceDeps.canEnter, -- même contrôle de licence que les courses
			contentKey = freestyleContentKey(),
			-- joueur occupé ailleurs (bataille en cours, remontée) : inscription refusée
			isBusy = function(key)
				local player = playersByKey[key]
				local character = player and player.Character
				return character ~= nil and (character:GetAttribute(Limits.InMatchAttribute) == true or character:GetAttribute("OnLift") == true)
			end,
			-- au début d'une manche : seule une bataille empêche le placement ; un joueur remonté par le télésiège entre deux
			-- descentes est descendu par AntiExploit.reposition (LiftService libère son siège)
			isBlocked = function(key)
				local player = playersByKey[key]
				local character = player and player.Character
				return character ~= nil and character:GetAttribute(Limits.InMatchAttribute) == true
			end,
			teleport = function(key, pos, lookAt, opts)
				local player = playersByKey[key]
				if player then
					return Teleport.to(deps.antiExploit, player, pos, lookAt, "contest_place", opts)
				end
				return false
			end,
			progression = progression or {
				reportPlan = function()
					return { ok = false, err = "progression_unavailable" }
				end,
			},
		})
		-- Figures validées par Glisse : alimentent les notes du jury de la manche en cours (le client ne fournit rien)
		if freestyleApi.trickLanded then
			freestyleApi.trickLanded:connect(function(player: Player, trick)
				freestyle:onTrick(keyOf(player), trick)
			end)
		end
		router.on(Names.FreestyleJoin, function(player: Player)
			local ok, err = freestyle:join(keyOf(player))
			if not ok then
				router.fire(Names.Notify, player, "freestyle.error." .. tostring(err))
			end
		end)
		router.on(Names.FreestyleLeave, function(player: Player)
			freestyle:requestLeave(keyOf(player))
		end)
	else
		warn("[Competitions] FreestyleApi indisponible : concours de freestyle désactivés")
	end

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
		controller:forget(key)
		if freestyle then
			freestyle:leave(key)
			freestyle:forget(key)
		end
		playersByKey[key] = nil
	end)

	-- Repositionnements AntiExploit : "server" (téléportation légitime, y compris départ et retour au départ Glisse) ou
	-- correction d'une anomalie ("speed" | "upward" | "teleport", comptée comme infraction dans la course).
	local antiExploit = deps.antiExploit
	if antiExploit and antiExploit.Repositioned then
		antiExploit.Repositioned:connect(function(player: Player, cframe: CFrame, reason: string)
			-- « server » n'est PAS accepté ici : une téléportation légitime passe par la ligne de départ du contrôleur ou par
			-- RaceService.reposition (retour au départ Glisse) ; sinon un autre service déplacerait gratuitement la référence.
			if controller and reason ~= "server" then
				controller:reposition(keyOf(player), cframe.Position, workspace:GetServerTimeNow(), reason)
			end
		end)
	end

	router.on(Names.RaceJoin, function(player: Player, trackId: string, mode: string)
		local ok, err = controller:join(keyOf(player), trackId, mode)
		if not ok then
			router.fire(Names.Notify, player, "race.error." .. tostring(err))
		end
	end)
	-- Classements globaux (lecture seule, mise en cache côté GlobalBoards pour économiser le budget DataStore).
	router.onInvoke(Names.RequestRaceBoard, function(_player: Player, trackId: string, mode: string, period: string)
		-- piste inconnue ou de développement : aucune requête DataStore (un id arbitraire ne doit pas consommer le budget de lecture)
		local def = Tracks.get(trackId)
		if not def or (def.devOnly and not includeDev) then
			return {}
		end
		return boards:topRace(trackId, mode, period, os.time(), 20) or {}
	end)
	router.onInvoke(Names.RequestBattleBoard, function(_player: Player, mode: string, period: string)
		if Competitions.Battle.ModeRules[mode] == nil then
			return {}
		end
		return boards:topBattle(mode, period, os.time(), 20) or {}
	end)
	router.on(Names.RaceLeave, function(player: Player)
		controller:requestLeave(keyOf(player))
	end)

	local accumulator = 0
	RunService.Heartbeat:Connect(function(dt)
		accumulator += dt
		if accumulator >= 0.1 then
			accumulator = 0
			local now = workspace:GetServerTimeNow()
			local ok, err = pcall(controller.tick, controller, now)
			if not ok then
				warn("[Competitions] tick : " .. tostring(err))
			end
			if freestyle then
				local ok2, err2 = pcall(freestyle.tick, freestyle, now)
				if not ok2 then
					warn("[Competitions] freestyle : " .. tostring(err2))
				end
			end
		end
	end)
end

-- Appel du service Glisse / chute : repositionnement légitime d'un coureur (ne compte pas comme téléportation).
function RaceService.reposition(player: Player, pos: Vector3)
	if controller then
		controller:reposition(keyOf(player), pos, workspace:GetServerTimeNow(), "server")
	end
end

-- Registre d'activité (exclusion mutuelle) pour les autres services de compétition.
function RaceService.activity()
	return activity
end

function RaceService.stats()
	return controller and controller.stats or {}
end

-- Classements globaux partagés avec SnowBattle (victoires de bataille).
function RaceService.boards()
	return boards
end

return RaceService
