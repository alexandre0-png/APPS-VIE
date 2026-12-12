-- LocalScript : StarterPlayer/StarterPlayerScripts/PetGaze   (lot 26, G_SUIVI_DEMANDES P3-5 : les pets regardent le joueur proche)
-- Hôte Roblox de ReplicatedStorage/PetGaze (pur, testé) : UNE seule boucle à Config.PET_GAZE.hz (<= 10 Hz) qui choisit les pets qui regardent le joueur
-- local (pets de la base, balise Bob ; suiveurs À L'ARRÊT, balise Follower) dans un rayon de ~25 studs, les plus proches d'abord, au plus 12 (6 sur
-- mobile ou qualité basse), et pose sur eux l'attribut LOCAL « GazeAt » (position du joueur). Le lacet lissé est appliqué par les boucles qui déplacent
-- déjà ces modèles (respiration et suivi, Client.client.lua) dans leur propre PivotTo : ce script ne touche à aucune CFrame. Attribut retiré quand le
-- joueur s'éloigne, à la mort, si le pet disparaît ou en cas d'erreur : le pet revient alors EXACTEMENT à son orientation d'origine.
-- Config.PET_GAZE.enabled = false : arrêt AVANT toute boucle (aucun attribut, rendu identique à avant le lot 26). CLIENT seulement, rien n'est répliqué.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local PetGaze = require(Shared:WaitForChild("PetGaze"))

local function lowQuality()
	if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		return true
	end
	local ok, level = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	end)
	return ok and type(level) == "number" and level >= 1 and level <= 3
end

local cfg = PetGaze.cfg(Config, false)
if not cfg.enabled then
	return
end

local player = Players.LocalPlayer
local host = {}

function host.viewer()
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or (hum and hum.Health <= 0) then
		return nil
	end
	local p = root.Position
	return { x = p.X, y = p.Y + 1.5, z = p.Z } -- hauteur des yeux du joueur (le lacet n'utilise que x et z)
end

local function movingOwner(m)
	local owner = Players:GetPlayerByUserId(m:GetAttribute("OwnerId") or 0)
	local hum = owner and owner.Character and owner.Character:FindFirstChildOfClass("Humanoid")
	local md = hum and hum.MoveDirection
	return hum == nil or (md ~= nil and md.Magnitude > 0.1)
end

function host.candidates()
	local out = {}
	for _, m in ipairs(CollectionService:GetTagged("Bob")) do
		if m:IsA("Model") and m.Parent and m.PrimaryPart then
			local p = m:GetPivot().Position
			out[#out + 1] = { key = m, x = p.X, z = p.Z }
		end
	end
	if cfg.followers then
		for _, m in ipairs(CollectionService:GetTagged("Follower")) do
			if m:IsA("Model") and m.Parent and m.PrimaryPart then
				local p = m:GetPivot().Position
				out[#out + 1] = { key = m, x = p.X, z = p.Z, follower = true, moving = movingOwner(m) }
			end
		end
	end
	return out
end

function host.set(m, viewer)
	if typeof(m) ~= "Instance" or not m.Parent then
		return
	end
	if viewer then
		m:SetAttribute("GazeAt", Vector3.new(viewer.x, viewer.y, viewer.z))
	else
		m:SetAttribute("GazeAt", nil)
	end
end

local director = PetGaze.newDirector(Config, host, lowQuality())
task.spawn(function()
	while true do
		local ok = pcall(director.tick)
		if not ok then
			pcall(director.stop) -- erreur : toutes les cibles retirées, chaque pet revient à son orientation d'origine, puis arrêt
			return
		end
		task.wait(director.cfg.dt)
	end
end)
