-- Script : ServerScriptService/DebugTaille (lot taille 2, retour Studio « animaux trop gros »). DIAGNOSTIC STUDIO UNIQUEMENT : hors Studio
-- (RunService:IsStudio() faux), il s'arrête aussitôt. Pour les Config.SIZE_DIAG.maxLines (6) premiers pets suiveurs chargés (dossier
-- Workspace > Followers), écrit UNE ligne dans la Sortie : « [Taille] <espèce> h=<hauteur> l=<largeur> ctx=<contexte> », d'après les attributs posés
-- par Builder (WorldHeight / WorldSpan : boîte alignée sur le monde, en studs ; SizeCtx : contexte d'échelle de Config.petCeiling). Puis il se
-- déconnecte : aucun spam, aucune boucle. Rien n'est modifié dans le jeu.
local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	return
end
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local DebugLog = require(Shared:WaitForChild("DebugLog")) -- journal de Studio (jamais de print direct)
local D = Config.SIZE_DIAG
if type(D) ~= "table" or D.enabled == false then
	return
end

local printed = 0
local seen = setmetatable({}, { __mode = "k" })
local conn = nil

local function report(m)
	if printed >= D.maxLines or seen[m] or not m:IsA("Model") then
		return
	end
	local h = m:GetAttribute("WorldHeight")
	if type(h) ~= "number" then
		return
	end
	seen[m] = true
	printed = printed + 1
	DebugLog.print(Config.sizeDiagLine(m:GetAttribute("PetName") or m:GetAttribute("Species") or m.Name, h, m:GetAttribute("WorldSpan"), m:GetAttribute("SizeCtx")))
	if printed >= D.maxLines and conn then
		conn:Disconnect()
		conn = nil
	end
end

local folder = workspace:WaitForChild("Followers", 120)
if not folder then
	return
end
conn = folder.ChildAdded:Connect(function(m)
	pcall(report, m)
end)
for _, m in ipairs(folder:GetChildren()) do
	pcall(report, m)
end
