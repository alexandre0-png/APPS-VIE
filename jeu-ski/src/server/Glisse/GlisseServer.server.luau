--!strict
-- GlisseServer : côté serveur de la glisse. Remotes cosmétiques (via RemoteRouter : validation + limitation de
-- fréquence + signalement AntiExploit), équipement visible, groupe de collision des skieurs, retour au départ
-- autorisé auprès d'AntiExploit, piste d'essai. Aucune donnée de jeu (temps, score, monnaie) n'est traitée ici.

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Config = require(ReplicatedStorage.Modules.Glisse.GlisseConfig)
local Names = require(ReplicatedStorage.Remotes.Definitions).Names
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

local RIDER_GROUP = "GlisseRider"

-- Groupe de collision : le contrôleur client gère sol et obstacles par lancers de rayons ; le corps physique du
-- skieur ne doit pas se battre contre le décor ni contre les autres skieurs.
local okGroup = pcall(function()
	PhysicsService:RegisterCollisionGroup(RIDER_GROUP)
	PhysicsService:CollisionGroupSetCollidable(RIDER_GROUP, "Default", false)
	PhysicsService:CollisionGroupSetCollidable(RIDER_GROUP, RIDER_GROUP, false)
end)
if not okGroup then
	warn("[Glisse] groupe de collision non créé : collisions physiques actives pendant la glisse")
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
	setGroup(character, if discipline == "none" then "Default" else RIDER_GROUP)
end

DevTrack.build(Config)

if RemoteRouter then
	-- Les arguments arrivent déjà validés (types, bornes, liste autorisée) et limités en fréquence.
	RemoteRouter.on(Names.GlisseSetDiscipline, function(player: Player, discipline: string)
		applyDiscipline(player, discipline)
	end)
	RemoteRouter.on(Names.GlisseSetState, function(player: Player, state: number)
		local character = player.Character
		if character then
			character:SetAttribute("GlisseState", state)
		end
	end)
	RemoteRouter.on(Names.GlisseRestart, function(player: Player)
		-- Le client possède la position de son personnage : on autorise seulement une courte fenêtre de
		-- téléportation, puis on lui répond. Le point de départ est imposé par la piste, pas par le client.
		if AntiExploit then
			AntiExploit.allowMovement(player, Config.net.restartAllowSeconds)
		end
		RemoteRouter.fire(Names.GlisseRestartOk, player)
	end)
else
	warn("[Glisse] RemoteRouter absent : discipline et état non répliqués")
end

local function onCharacter(character: Model)
	-- discipline par défaut au spawn : ski (le client peut changer immédiatement)
	character:WaitForChild("HumanoidRootPart", 10)
	character:SetAttribute("GlisseDiscipline", "ski")
	Equipment.equip(character, "ski")
	setGroup(character, RIDER_GROUP)
	character.DescendantAdded:Connect(function(d)
		if d:IsA("BasePart") and character:GetAttribute("GlisseDiscipline") ~= "none" and okGroup then
			d.CollisionGroup = RIDER_GROUP
		end
	end)
end

local function onPlayer(player: Player)
	player.CharacterAdded:Connect(onCharacter)
	if player.Character then
		task.spawn(onCharacter, player.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
for _, player in Players:GetPlayers() do
	onPlayer(player)
end
