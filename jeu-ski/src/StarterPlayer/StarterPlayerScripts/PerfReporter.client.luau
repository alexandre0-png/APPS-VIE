-- PerfReporter (client) : envoie un rapport de performance toutes les 30 s (FPS moyen, ping, mémoire, niveau de qualité).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")

local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client"))
local report = Remotes.get(Remotes.Names.ClientPerfReport)

local INTERVAL = 30
local player = Players.LocalPlayer

local frames, start = 0, os.clock()
RunService.RenderStepped:Connect(function()
	frames += 1
end)

-- Niveau 1..4 : réglage de qualité graphique du joueur ramené à 4 paliers.
local function qualityLevel(): number
	local ok, level = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel.Value
	end)
	if not ok or level == 0 then
		return 4 -- automatique
	end
	return math.clamp(math.ceil(level / 2.5), 1, 4)
end

while true do
	task.wait(INTERVAL)
	local now = os.clock()
	local fps = math.clamp(frames / (now - start), 0, 1000)
	frames, start = 0, now
	local ping = math.clamp(player:GetNetworkPing() * 2000, 0, 60000) -- aller-retour en ms
	local mem = math.clamp(Stats:GetTotalMemoryUsageMb(), 0, 65536)
	report:FireServer(fps, ping, mem, qualityLevel())
end
