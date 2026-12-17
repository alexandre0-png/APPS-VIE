--!strict
-- DepartureBoardClient : traduit les ProximityPrompt des panneaux « Départs » et ouvre la carte plein écran à l'activation
-- (où se trouve « Aller au départ »). Local ; aucune décision de jeu ici. NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Locale = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Locale")) :: any
local player = Players.LocalPlayer
local TAG = "DepartureBoardPrompt"

local function lang(): string
	local l = player:GetAttribute("Ski_Language")
	return if type(l) == "string" then l else Locale.Default
end

local controller: any = nil
local function ui(): any
	if controller == nil then
		local module = script.Parent.Parent:FindFirstChild("UIController")
		if module and module:IsA("ModuleScript") then
			local ok, mod = pcall(require, module)
			controller = if ok then mod else false
		else
			controller = false
		end
	end
	return controller
end

local function setup(prompt: Instance)
	if not prompt:IsA("ProximityPrompt") then
		return
	end
	local function localize()
		local key = prompt:GetAttribute("LabelKey")
		if type(key) == "string" then
			prompt.ActionText = Locale.get(key, lang())
		end
		prompt.ObjectText = Locale.get("sign.departs", lang())
	end
	localize()
	prompt.Triggered:Connect(function(who: Player)
		if who ~= player then
			return
		end
		local c = ui()
		if c and type(c.openMenu) == "function" then
			c.openMenu("map")
		end
	end)
	player:GetAttributeChangedSignal("Ski_Language"):Connect(localize)
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(setup)
for _, p in ipairs(CollectionService:GetTagged(TAG)) do
	setup(p)
end
