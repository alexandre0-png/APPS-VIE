-- SoundBank (client) : lecture de sons par CLÉ de Config/Sounds (ids dans Config/Sounds uniquement). Un son absent, d'id 0 ou
-- non approuvé par la modération est ignoré sans erreur. Instances Sound réutilisées (une par clé), dans le SoundGroup « Effects »
-- (curseur « Effets » des Paramètres).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local SoundBank = {}
SoundBank.__index = SoundBank

local function loadCatalog(): { [string]: any }
	local module = ReplicatedStorage:FindFirstChild("Config") and ReplicatedStorage.Config:FindFirstChild("Sounds")
	if module and module:IsA("ModuleScript") then
		local ok, catalog = pcall(require, module)
		if ok and type(catalog) == "table" then
			return catalog
		end
	end
	return {}
end

local function effectsGroup(): SoundGroup?
	local g = SoundService:FindFirstChild("Effects")
	return if g and g:IsA("SoundGroup") then g else nil
end

function SoundBank.new(parent: Instance?)
	return setmetatable({ catalog = loadCatalog(), instances = {}, parent = parent or SoundService }, SoundBank)
end

-- Joue la clé de Config/Sounds. Retour : true si un son a été lancé.
function SoundBank:play(key: string?): boolean
	if not key then
		return false
	end
	local entry = self.catalog[key]
	if type(entry) ~= "table" or type(entry.id) ~= "number" or entry.id == 0 then
		return false
	end
	local s = self.instances[key]
	if not s then
		s = Instance.new("Sound")
		s.Name = "Competitions_" .. key
		s.SoundId = "rbxassetid://" .. tostring(entry.id)
		s.Volume = entry.vol or 0.6
		s.Looped = false
		s.Parent = self.parent
		self.instances[key] = s
	end
	if s.SoundGroup == nil then
		s.SoundGroup = effectsGroup() -- rattachement paresseux : le groupe est créé par SettingsApply, parfois après le premier son
	end
	pcall(function()
		s:Play()
	end)
	return true
end

return SoundBank
