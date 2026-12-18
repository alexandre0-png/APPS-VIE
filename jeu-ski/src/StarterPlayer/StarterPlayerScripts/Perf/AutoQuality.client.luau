--!strict
-- Perf/AutoQuality : adapte la qualité EFFECTIVE (attribut local Ski_Quality) au matériel, sans toucher au réglage enregistré du joueur.
-- Mesure les fps (échantillons de 0,5 s) ; si le p10 reste sous 24 pendant 10 s, la limite automatique (Ski_AutoCap) baisse d'un cran ;
-- elle remonte d'un cran seulement après 60 s stables (p10 >= 40), avec un blocage doublé à chaque nouvelle baisse (pas d'oscillation).
-- Logique pure et testée sous Lune : Shared/PerfKit (tests/perf_client.luau). Le réglage du joueur (Ski_QualityBase) reste le maximum.
-- Un message discret (attribut Ski_AutoQualityNotice, lu par UIController) prévient du changement. NON TESTÉ DANS STUDIO.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local PerfBudget = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("PerfBudget")) :: any
local PerfKit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PerfKit")) :: any
local Probe = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PerfProbe")) :: any

local player = Players.LocalPlayer

-- Le réglage de base est publié par SettingsApply au démarrage de l'interface.
local base = player:GetAttribute("Ski_QualityBase")
while type(base) ~= "number" do
	player:GetAttributeChangedSignal("Ski_QualityBase"):Wait()
	base = player:GetAttribute("Ski_QualityBase")
end

local state = PerfKit.newAuto(PerfBudget.Auto, base :: number)
player:SetAttribute("Ski_AutoCap", state.cap)

player:GetAttributeChangedSignal("Ski_QualityBase"):Connect(function()
	local b = player:GetAttribute("Ski_QualityBase")
	if type(b) == "number" then
		local before = state.cap
		local cap = PerfKit.autoSetBase(state, b)
		if cap ~= before then
			player:SetAttribute("Ski_AutoCap", cap)
		end
	end
end)

local noticeCount = 0
RunService.Heartbeat:Connect(function(dt)
	local t0 = Probe.start()
	-- fenêtre inactive ou menu plein écran de chargement : les images ne comptent pas
	local paused = not UserInputService.WindowFocused
	local event, cap = PerfKit.autoFrame(state, dt, paused)
	if event then
		player:SetAttribute("Ski_AutoCap", cap)
		noticeCount += 1
		player:SetAttribute("Ski_AutoQualityNotice", (if event == "down" then "down:" else "up:") .. noticeCount)
		print(string.format("[AutoQuality] %s -> limite %d (réglage du joueur %d)", event, cap, state.base))
	end
	Probe.stop("autoquality", t0)
end)
