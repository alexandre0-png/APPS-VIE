--!strict
-- EquipmentModels : pose un modèle Blender d'équipement (ServerStorage.DecorModels.Equip_*, rangé et habillé de ses matériaux par
-- Tracks/DecorLoader) à la place d'un pavé de secours. Rendu serveur, visible de tous. Purement visuel : pièces sans collision, sans
-- requête, sans masse. Modèle absent : `build` retourne false, l'appelant garde son pavé et se refait à l'arrivée (`onArrival`).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Equipment = require(Config:WaitForChild("Equipment")) :: any

local EquipmentModels = {}

local LIBRARY = "DecorModels"

local function library(): Instance?
	return ServerStorage:FindFirstChild(LIBRARY)
end

-- Clé d'une pièce `Clé__RRGGBB`.
local function keyOf(name: string): string
	return string.match(name, "^([%w_%-]-)__") or name
end

-- Pose `modelName` là où serait le pavé : `offset` = CFrame du pavé dans le repère de `to`. Les pièces sont nommées
-- `<prefix>_<Clé>` et parentées à `folder`. Retourne false (rien n'est créé) si le modèle n'est pas disponible.
function EquipmentModels.build(modelName: string, prefix: string, folder: Instance, to: BasePart, offset: CFrame, tint: Color3): boolean
	local spec = Equipment.Models[modelName]
	local lib = library()
	local model = lib and lib:FindFirstChild(modelName)
	if not spec or not model or not model:IsA("Model") then
		return false
	end
	local pivot = model:GetPivot()
	local base = to.CFrame * offset * CFrame.new(spec.offset[1], spec.offset[2], spec.offset[3])
	local count = 0
	for _, source in model:GetDescendants() do
		if source:IsA("BasePart") and count < Equipment.MaxParts then
			count += 1
			local part = source:Clone()
			local key = keyOf(source.Name)
			part.Name = prefix .. "_" .. key
			part.Anchored = false -- la bibliothèque est ancrée
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			part.CastShadow = key == spec.shadow
			if key == Equipment.Tint then
				part.Color = tint
				part:SetAttribute(Equipment.TintAttribute, true)
			end
			part.CFrame = base * pivot:ToObjectSpace(source.CFrame)
			local w = Instance.new("WeldConstraint")
			w.Part0 = to
			w.Part1 = part
			w.Parent = part
			part.Parent = folder
		end
	end
	return count > 0
end

-- Appelle `callback` quand un modèle d'équipement arrive (appels regroupés : plusieurs arrivées rapprochées = un seul appel).
function EquipmentModels.onArrival(callback: () -> ())
	local waiting = false
	local function arrived(child: Instance)
		if waiting or Equipment.Models[child.Name] == nil then
			return
		end
		waiting = true
		task.delay(0.5, function()
			waiting = false
			callback()
		end)
	end
	local function watch(lib: Instance)
		lib.ChildAdded:Connect(arrived)
		for _, c in lib:GetChildren() do
			arrived(c)
		end
	end
	local lib = library()
	if lib then
		watch(lib)
		return
	end
	local connection: RBXScriptConnection
	connection = ServerStorage.ChildAdded:Connect(function(child)
		if child.Name == LIBRARY then
			connection:Disconnect()
			watch(child)
		end
	end)
end

return EquipmentModels
