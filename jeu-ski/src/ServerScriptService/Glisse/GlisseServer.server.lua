--!strict
-- GlisseServer : remotes cosmétiques de la glisse (validation + limitation de débit), équipement visible,
-- groupe de collision des skieurs, piste d'essai. Aucune donnée de jeu (temps, score, monnaie) n'est traitée ici.

local Players = game:GetService("Players")
local PhysicsService = game:GetService("PhysicsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GlisseModules = ReplicatedStorage:WaitForChild("Modules"):WaitForChild("Glisse")
local Config = require(GlisseModules:WaitForChild("GlisseConfig"))
local Remotes = require(GlisseModules:WaitForChild("GlisseRemotes"))
local Equipment = require(script.Parent:WaitForChild("GlisseEquipment"))
local DevTrack = require(script.Parent:WaitForChild("DevTrack"))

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

DevTrack.build(Config)
Remotes.create()
local setDiscipline = Remotes.get("SetDiscipline") :: RemoteEvent
local setState = Remotes.get("SetState") :: RemoteEvent

local lastDiscipline: { [Player]: number } = {}
local lastState: { [Player]: number } = {}

local function applyDiscipline(player: Player, discipline: string)
	local character = player.Character
	if not character then
		return
	end
	character:SetAttribute("GlisseDiscipline", discipline)
	Equipment.equip(character, discipline)
	setGroup(character, if discipline == "none" then "Default" else RIDER_GROUP)
end

setDiscipline.OnServerEvent:Connect(function(player: Player, discipline: any)
	if type(discipline) ~= "string" or not Remotes.Disciplines[discipline] then
		return
	end
	local now = os.clock()
	if now - (lastDiscipline[player] or 0) < Config.net.disciplineMinInterval then
		return
	end
	lastDiscipline[player] = now
	applyDiscipline(player, discipline)
end)

setState.OnServerEvent:Connect(function(player: Player, state: any)
	if type(state) ~= "number" or state ~= state or state % 1 ~= 0 or state < 0 or state > 2 then
		return
	end
	local now = os.clock()
	if now - (lastState[player] or 0) < Config.net.stateMinInterval then
		return
	end
	lastState[player] = now
	local character = player.Character
	if character then
		character:SetAttribute("GlisseState", state)
	end
end)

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

Players.PlayerRemoving:Connect(function(player: Player)
	lastDiscipline[player] = nil
	lastState[player] = nil
end)
