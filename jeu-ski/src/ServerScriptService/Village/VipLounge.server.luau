--!strict
-- VipLounge (serveur) : accès réservé au salon Station VIP du village. Confort et cosmétique uniquement (aucune puissance).
-- Autorité SERVEUR : tous les 0,5 s, un joueur trouvé dans le volume du salon sans la passe est reconduit devant la porte
-- (AntiExploit.reposition, raison « spawn »), qu'il soit entré à pied ou téléporté par un client modifié. Le client n'envoie rien.
-- Échec fermé : si Boutique est absent ou lève une erreur, personne n'entre. Le chemin n'est jamais bloqué physiquement.
-- NON TESTÉ DANS STUDIO.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Kit = require(Shared:WaitForChild("VipLoungeKit")) :: any
local VillageKit = require(Shared:WaitForChild("VillageKit")) :: any
local Village = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Village")) :: any

-- Attente bornée de la construction du village.
do
	local waited = 0
	while not Workspace:GetAttribute("TerrainReady") and waited < 180 do
		task.wait(1)
		waited += 1
	end
end

local geometry = Kit.geometry(Village, VillageKit.layout(Village))
if not geometry then
	return
end

local function optionalModule(parent: Instance, name: string): any?
	local inst = parent:FindFirstChild(name)
	if not inst or not inst:IsA("ModuleScript") then
		return nil
	end
	local ok, res = pcall(require, inst)
	return if ok then res else nil
end

local boutique = optionalModule(ServerScriptService, "Boutique")
local antiExploit = optionalModule(ServerScriptService, "AntiExploit")
local adapter = Kit.adapterFrom(boutique)

-- Notify : déclarée dans Remotes/Definitions et créée par le RemoteRouter (ce script ne crée aucune remote).
local RemoteRouter = optionalModule(ServerScriptService, "RemoteRouter")
local function notify(player: Player, key: string)
	if RemoteRouter and RemoteRouter.fire then
		local ok, err = pcall(RemoteRouter.fire, "Notify", player, key) -- clé de Locale : toast localisé
		if not ok then
			warn("[VipLounge] Notify : " .. tostring(err))
		end
	end
end

local state = Kit.newState()

local function eject(player: Player)
	local cf =
		CFrame.lookAt(Vector3.new(geometry.exit.x, geometry.exit.y, geometry.exit.z), Vector3.new(geometry.exit.x + geometry.door.fx * 10, geometry.exit.y, geometry.exit.z + geometry.door.fz * 10))
	local moved = antiExploit and antiExploit.reposition and antiExploit.reposition(player, cf, "spawn")
	if not moved then
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			root.AssemblyLinearVelocity = Vector3.zero
			char:PivotTo(cf)
		end
	end
end

-- Un tour de contrôle, isolé par joueur : une erreur (Boutique, AntiExploit, personnage en cours de destruction) ne tue jamais la boucle.
local function checkPlayer(player: Player, now: number)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local p = root.Position
		if Kit.inside(geometry, p.X, p.Y, p.Z, 1) then
			local action = Kit.step(state, player.UserId, now, true, Kit.hasAccess(adapter, player))
			if action.eject then
				eject(player)
				if action.notify then
					notify(player, "vip.denied")
				end
				if action.flag then
					warn(("[VipLounge] %s : entrées forcées répétées (reconduit %d fois en %d s)"):format(player.Name, Kit.STRIKE_FLAG, Kit.STRIKE_WINDOW))
				end
			end
		end
	end
end

task.spawn(function()
	while true do
		task.wait(0.5)
		local now = os.clock()
		for _, player in ipairs(Players:GetPlayers()) do
			local ok, err = pcall(checkPlayer, player, now)
			if not ok then
				warn("[VipLounge] contrôle : " .. tostring(err))
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(player)
	Kit.forget(state, player.UserId)
end)

-- Invite d'achat à la porte : un non-possesseur peut ouvrir l'achat de la passe (Boutique valide l'achat), un possesseur est accueilli.
local function attachPrompt()
	local village = Workspace:FindFirstChild("Village")
	local buildings = village and village:FindFirstChild("Buildings")
	local lodge = buildings and buildings:FindFirstChild("lodge")
	local pad = lodge and lodge:FindFirstChild("DoorPad")
	if not pad or not pad:IsA("BasePart") then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Station VIP"
	prompt.ObjectText = "Salon VIP"
	prompt.HoldDuration = 0.3
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("LabelKey", "vip.prompt") -- traduits côté client (World/SignLocalizer)
	prompt:SetAttribute("ObjectKey", "map.poi.vip.name")
	game:GetService("CollectionService"):AddTag(prompt, "LocalizedPrompt")
	prompt.Triggered:Connect(function(player)
		if Kit.hasAccess(adapter, player) then
			notify(player, "vip.welcome")
		else
			pcall(adapter.prompt, player)
		end
	end)
	prompt.Parent = pad
end
attachPrompt()
