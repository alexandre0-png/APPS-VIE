-- AssetLoader : charge les modeles approuves par identifiant (InsertService), avec cache et repli silencieux.
-- Retourne nil si le chargement echoue : l'appelant garde alors sa forme provisoire.
local InsertService = game:GetService("InsertService")

local AssetLoader = {}
local cache = {} -- [id] = modele (gabarit, jamais parente) ou false si echec
local pending = {} -- [id] = true pendant un chargement en cours (evite les LoadAsset paralleles du meme id)

function AssetLoader.template(id: number)
	if cache[id] ~= nil then
		return cache[id] or nil
	end
	if pending[id] then
		while pending[id] do
			task.wait()
		end
		return cache[id] or nil
	end
	pending[id] = true
	local ok, result = pcall(function()
		local container = InsertService:LoadAsset(id)
		local model = container:FindFirstChildWhichIsA("Model") or container:FindFirstChildWhichIsA("BasePart")
		if model then
			-- Les modeles importes ne sont PAS ancres par defaut : sans cela le bateau, le canon et les animaux tombent dans
			-- le vide (et le joueur avec eux). Tout ce jeu les deplace par PivotTo : on les ancre une fois pour toutes.
			if model:IsA("BasePart") then
				model.Anchored = true
			end
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") then
					d.Anchored = true
				end
			end
		end
		return model
	end)
	if ok and result then
		cache[id] = result
	else
		cache[id] = false
	end
	pending[id] = nil
	return cache[id] or nil
end

-- Copie prete a poser (ou nil).
function AssetLoader.clone(id: number)
	local template = AssetLoader.template(id)
	if not template then
		return nil
	end
	local ok, copy = pcall(function()
		return template:Clone()
	end)
	return ok and copy or nil
end

return AssetLoader
