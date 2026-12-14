--!strict
-- GlisseServer : côté serveur de la glisse. Remotes cosmétiques (via RemoteRouter : validation + limitation de
-- fréquence + signalement AntiExploit), équipement visible, groupes de collision, retour au départ dont le serveur
-- impose la destination, piste d'essai. Règles en logique pure : GlissePolicy (tests/glisse_securite.luau).
-- Aucune donnée de jeu (temps, score, monnaie) n'est traitée ici.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Modules.Glisse.GlisseConfig)
local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local Policy = require(script.Parent.GlissePolicy)
local Equipment = require(script.Parent.GlisseEquipment)
local DevTrack = require(script.Parent.DevTrack)

-- Services du socle Technique (isolés : la glisse fonctionne même si l'un d'eux manque)
local function optional(name: string): any
	local inst = ServerScriptService:FindFirstChild(name)
	if not inst then
		warn("[Glisse] service " .. name .. " absent")
		return nil
	end
	local ok, mod = pcall(require, inst)
	if not ok then
		warn("[Glisse] require " .. name .. " : " .. tostring(mod))
		return nil
	end
	return mod
end
local RemoteRouter = optional("RemoteRouter")
local AntiExploit = optional("AntiExploit")

-- Groupes de collision (matrice dans GlissePolicy.collisions)
local okGroup = pcall(function()
	PhysicsService:RegisterCollisionGroup(Policy.RIDER_GROUP)
	for _, pair in Policy.collisions do
		PhysicsService:CollisionGroupSetCollidable(pair[1], pair[2], pair[3])
	end
end)
if not okGroup then
	warn("[Glisse] groupe de collision non créé : les skieurs se heurteront entre eux")
end

local function setGroup(character: Model, group: string)
	if not okGroup then
		return
	end
	for _, d in character:GetDescendants() do
		if d:IsA("BasePart") then
			d.CollisionGroup = group
		end
	end
end

local function applyDiscipline(player: Player, discipline: string)
	local character = player.Character
	if not character then
		return
	end
	character:SetAttribute("GlisseDiscipline", discipline)
	Equipment.equip(character, discipline)
	setGroup(character, Policy.groupFor(discipline))
end

-- Départ imposé par le serveur (CFrame aux pieds, regard dans le sens de la descente) ------------------------------
local function startCFrame(): CFrame?
	-- 1. Piste Montagne : plateforme taguée TrackSpawn, regard vers la porte de départ de la même piste
	for _, pad in CollectionService:GetTagged("TrackSpawn") do
		if pad:IsA("BasePart") and pad:IsDescendantOf(Workspace) then
			local pos = pad.Position + Vector3.new(0, pad.Size.Y / 2 + 0.1, 0)
			for _, g in CollectionService:GetTagged("TrackGate") do
				if g:IsA("BasePart") and g:GetAttribute("Kind") == "start" and g:GetAttribute("TrackId") == pad:GetAttribute("TrackId") then
					local to = Vector3.new(g.Position.X, pos.Y, g.Position.Z)
					if (to - pos).Magnitude > 1 then
						return CFrame.lookAt(pos, to)
					end
				end
			end
			return CFrame.new(pos)
		end
	end
	-- 2. Piste d'essai Glisse
	local tracks = Workspace:FindFirstChild("Tracks")
	local start = tracks and tracks:FindFirstChild("GlisseStart", true)
	if start and start:IsA("BasePart") then
		return start.CFrame
	end
	return nil
end

-- Retour au départ ---------------------------------------------------------------------------------------------------
local restartStates: { [Player]: any } = {}

local function restartStateOf(player: Player): any
	local st = restartStates[player]
	if not st then
		st = Policy.newRestartState()
		restartStates[player] = st
	end
	return st
end

local function watchArrival(player: Player, st: any, target: CFrame)
	task.spawn(function()
		while true do
			task.wait(Config.net.restartPollInterval)
			if player.Parent == nil then
				return
			end
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			local dist = if root then (root.Position - target.Position).Magnitude else math.huge
			local verdict = Policy.checkArrival(st, os.clock(), dist, Config.net)
			if verdict == nil or verdict == "arrived" then
				return
			elseif verdict == "missed" then
				-- La fenêtre a servi à aller ailleurs (ou le client n'a pas obéi) : recalage au départ et signalement.
				if AntiExploit then
					AntiExploit.flag(player, "movement", string.format("restart_missed d=%.0f", dist))
				end
				if RemoteRouter then
					RemoteRouter.fire(Names.PositionCorrected, player, target, "teleport")
				end
				return
			end
		end
	end)
end

local function onRestart(player: Player)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local target = startCFrame()
	local st = restartStateOf(player)
	local ok = Policy.requestRestart(st, os.clock(), {
		alive = humanoid ~= nil and humanoid.Health > 0,
		discipline = character and character:GetAttribute("GlisseDiscipline"),
		hasStart = target ~= nil,
	}, Config.net)
	if not ok or not target then
		return
	end
	-- Charger la zone de départ chez le client AVANT d'ouvrir la fenêtre (StreamingEnabled)
	pcall(function()
		player:RequestStreamAroundAsync(target.Position, 5)
	end)
	if player.Parent == nil then
		Policy.cancelRestart(st)
		return
	end
	if AntiExploit then
		AntiExploit.allowMovement(player, Config.net.restartAllowSeconds)
	end
	if RemoteRouter then
		RemoteRouter.fire(Names.GlisseRestartOk, player, target)
	end
	watchArrival(player, st, target)
end

DevTrack.build(Config)

if RemoteRouter then
	-- Les arguments arrivent déjà validés (types, bornes, liste autorisée) et limités en fréquence.
	RemoteRouter.on(Names.GlisseSetDiscipline, applyDiscipline)
	RemoteRouter.on(Names.GlisseSetState, function(player: Player, state: number)
		local character = player.Character
		if character then
			character:SetAttribute("GlisseState", state)
		end
	end)
	RemoteRouter.on(Names.GlisseRestart, onRestart)
else
	warn("[Glisse] RemoteRouter absent : discipline et état non répliqués, retour au départ local uniquement")
end

local function onCharacter(player: Player, character: Model)
	if restartStates[player] then
		Policy.cancelRestart(restartStates[player])
	end
	-- Au spawn : à pied (groupe Default). Le client demande ensuite ski/snowboard ; ainsi un joueur à pied ne se
	-- retrouve jamais dans le groupe des skieurs sans contrôleur de glisse actif.
	character:WaitForChild("HumanoidRootPart", 10)
	local discipline = Policy.spawnDiscipline()
	character:SetAttribute("GlisseDiscipline", discipline)
	Equipment.equip(character, discipline)
	setGroup(character, Policy.groupFor(discipline))
	local conn = character.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") and okGroup then
			d.CollisionGroup = Policy.groupFor(character:GetAttribute("GlisseDiscipline"))
		end
	end)
	character.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			conn:Disconnect()
		end
	end)
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(function(character)
		onCharacter(player, character)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end
Players.PlayerRemoving:Connect(function(player: Player)
	restartStates[player] = nil
end)
