-- ShopPreviewService : remplit ReplicatedStorage.WildRushShopPreview avec des modeles d'apercu legers pour la boutique 3D.
-- ShopUI (client) lit ce dossier (nom = espece) ; AssetLoader/ModelFactory sont serveur, d'ou ce service.
-- Un modele absent ou en echec est simplement omis : le client retombe sur sa forme de repli. Jamais bloquant : tout est pcall,
-- chargement sequentiel dans un fil a part, au plus ShopPreview.MAX_MODELS modeles.
local ShopPreviewService = {}

local SCRIPT_CLASSES = { "Script", "LocalScript", "ModuleScript" }

-- Allege un modele : ancre, sans collision, sans scripts ni effets. Le clone est deja un gabarit approuve.
local function lighten(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		for _, class in ipairs(SCRIPT_CLASSES) do
			if d:IsA(class) then
				d:Destroy()
				break
			end
		end
	end
end

-- Modele d'apercu d'une espece : clone du modele approuve, sinon forme procedurale ; nil si rien n'est disponible.
local function buildOne(name, deps)
	local id = deps.Assets and deps.Assets.Animals and deps.Assets.Animals[name]
	local model
	if id then
		local ok, clone = pcall(deps.AssetLoader.clone, id)
		model = ok and clone or nil
	end
	if not model and deps.ModelFactory and deps.Animals and deps.Animals[name] then
		local ok, built = pcall(deps.ModelFactory.buildAnimal, name, deps.Animals[name])
		model = ok and built or nil
	end
	if not model then
		return nil
	end
	local ok = pcall(lighten, model)
	if not ok then
		pcall(model.Destroy, model)
		return nil
	end
	model.Name = name
	return model
end

-- deps : { Parent, Folder (nom), Names, Assets, AssetLoader, ModelFactory, Animals, Spawn }.
-- Cree le dossier tout de suite (vide) et le remplit en tache de fond. Retourne le dossier.
function ShopPreviewService.populate(deps)
	local folder = Instance.new("Folder")
	folder.Name = deps.Folder
	folder.Parent = deps.Parent
	local names = deps.Names or {}
	local spawn = deps.Spawn or task.spawn
	spawn(function()
		for index, name in ipairs(names) do
			if index > (deps.Max or #names) then
				break
			end
			local ok, model = pcall(buildOne, name, deps)
			if ok and model then
				pcall(function()
					model.Parent = folder
				end)
			end
		end
	end)
	return folder
end

return ShopPreviewService
