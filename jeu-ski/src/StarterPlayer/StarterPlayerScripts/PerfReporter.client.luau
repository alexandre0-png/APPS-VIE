-- PerfReporter (client) : rapport de performance toutes les 30 s (PerfBudget.Report) : fps moyen et p10, ping, mémoire, qualité et limite de décor
-- RÉELLEMENT appliquées par le jeu (Ski_Quality, Ski_DecorCap), appareil tactile ou non. Aucune donnée personnelle, aucun identifiant d'appareil :
-- le serveur ne garde que des statistiques par groupe (Analytics). Rien n'est envoyé pendant le chargement (Ski_PerfReady, Perf/AutoQuality) ; une
-- période où la fenêtre était inactive ou pendant la mesure guidée est jetée.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Remotes = require(ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("Client"))
local PerfKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PerfKit"))
local PerfBudget = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PerfBudget"))
local report = Remotes.get(Remotes.Names.ClientPerfReport)

local cfg = PerfBudget.Report
local player = Players.LocalPlayer
local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

local samples: { number } = {}
local frames, acc, elapsed = 0, 0, 0
local spoiled = false -- période à jeter

local function reset()
	table.clear(samples)
	frames, acc, elapsed, spoiled = 0, 0, 0, false
end

UserInputService.WindowFocusReleased:Connect(function()
	spoiled = true
end)

local function send()
	local fps, p10 = PerfKit.reportFps(samples)
	if not fps or not p10 then
		return
	end
	report:FireServer(
		math.clamp(fps, 0, 1000),
		math.clamp(p10, 0, 1000),
		math.clamp(player:GetNetworkPing() * 2000, 0, 60000), -- aller-retour en ms
		math.clamp(Stats:GetTotalMemoryUsageMb(), 0, 65536),
		PerfKit.clampQuality(player:GetAttribute("Ski_Quality")),
		PerfKit.clampQuality(player:GetAttribute("Ski_DecorCap")),
		touch
	)
end

RunService.Heartbeat:Connect(function(dt)
	if player:GetAttribute("Ski_PerfReady") ~= true then
		return
	end
	spoiled = spoiled or Workspace:GetAttribute("PerfTrial") ~= nil
	frames += 1
	acc += dt
	elapsed += dt
	if acc >= cfg.sampleSec then
		table.insert(samples, frames / acc)
		frames, acc = 0, 0
	end
	if elapsed >= cfg.intervalSec then
		if not spoiled then
			send()
		end
		reset()
	end
end)
