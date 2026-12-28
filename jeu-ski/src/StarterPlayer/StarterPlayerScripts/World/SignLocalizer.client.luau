--!strict
-- SignLocalizer : traduit les panneaux du monde (modèles taggés LocalizedSign, labels portant l'attribut LabelKey) dans la langue du joueur.
-- Purement cosmétique, local ; le serveur écrit le français par défaut. NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Locale = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Locale")) :: any
local SignText = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SignText")) :: any

local player = Players.LocalPlayer
local TAG = "LocalizedSign"
local known: { [Instance]: boolean } = {}

local function lang(): string
	local l = player:GetAttribute("Ski_Language")
	return if type(l) == "string" then l else Locale.Default
end

local function apply(model: Instance)
	local current = lang()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("TextLabel") then
			local key = d:GetAttribute("LabelKey")
			if key ~= nil then
				d.Text = SignText.resolve(Locale, key, current, d.Text, d:GetAttribute("LabelPrefix"), d:GetAttribute("LabelNumber"))
			end
		end
	end
end

local function track(model: Instance)
	known[model] = true
	apply(model)
	model.Destroying:Once(function()
		known[model] = nil
	end)
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(track)
for _, m in ipairs(CollectionService:GetTagged(TAG)) do
	track(m)
end
-- Invites de proximité (tag LocalizedPrompt) : LabelKey = action, ObjectKey = objet.
local PROMPT_TAG = "LocalizedPrompt"
local function applyPrompt(prompt: Instance)
	if prompt:IsA("ProximityPrompt") then
		prompt.ActionText = SignText.resolve(Locale, prompt:GetAttribute("LabelKey"), lang(), prompt.ActionText, nil)
		prompt.ObjectText = SignText.resolve(Locale, prompt:GetAttribute("ObjectKey"), lang(), prompt.ObjectText, nil)
	end
end
CollectionService:GetInstanceAddedSignal(PROMPT_TAG):Connect(applyPrompt)
for _, p in ipairs(CollectionService:GetTagged(PROMPT_TAG)) do
	applyPrompt(p)
end
player:GetAttributeChangedSignal("Ski_Language"):Connect(function()
	for model in pairs(known) do
		apply(model)
	end
	for _, p in ipairs(CollectionService:GetTagged(PROMPT_TAG)) do
		applyPrompt(p)
	end
end)
