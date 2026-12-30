--!strict
-- RemoteGearClient : en qualité de décor 1 ou 2, masque LOCALEMENT les petites pièces d'équipement des AUTRES joueurs au-delà de 90 studs (masque,
-- sac, bâtons, tour de cou, fixations : AvatarLook.isSmallGear). Le corps, le casque et les skis restent toujours affichés : un adversaire se voit
-- d'aussi loin qu'avant. Le joueur local n'est jamais touché. Purement visuel. NON TESTÉ DANS STUDIO.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AvatarLook = require(Shared:WaitForChild("AvatarLook")) :: any
local PerfKit = require(Shared:WaitForChild("PerfKit")) :: any
local Probe = require(Shared:WaitForChild("PerfProbe")) :: any
local PerfBudget = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PerfBudget")) :: any

local cfg = PerfBudget.RemoteGear
local localPlayer = Players.LocalPlayer
local hiddenOf: { [Player]: boolean } = {}
Players.PlayerRemoving:Connect(function(p)
	hiddenOf[p] = nil
end)

local function pass(camPos: Vector3, quality: number)
	for _, p in ipairs(Players:GetPlayers()) do
		local character = p.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local folder = character and character:FindFirstChild(AvatarLook.FolderName)
		if p == localPlayer or not (folder and root and root:IsA("BasePart")) then
			continue
		end
		local was = hiddenOf[p] == true
		local hidden = PerfKit.hideFar(cfg, quality, was, (root.Position - camPos).Magnitude)
		hiddenOf[p] = hidden
		if not hidden and not was then
			continue
		end
		-- relu à chaque passage tant que c'est masqué : une tenue refaite arrive avec des pièces neuves
		local want = if hidden then 1 else 0
		for _, part in ipairs(folder:GetChildren()) do
			if part:IsA("BasePart") and part.LocalTransparencyModifier ~= want and AvatarLook.isSmallGear(part.Name) then
				part.LocalTransparencyModifier = want
			end
		end
	end
end

while true do
	local cam = Workspace.CurrentCamera
	if cam then
		local t0 = Probe.start()
		pass(cam.CFrame.Position, PerfKit.decorQuality(localPlayer:GetAttribute("Ski_Quality"), localPlayer:GetAttribute("Ski_DecorCap"), 3))
		Probe.stop("gear", t0)
	end
	task.wait(cfg.intervalSec)
end
