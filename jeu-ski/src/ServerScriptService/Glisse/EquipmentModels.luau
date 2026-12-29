--!strict
-- EquipmentModels : pose un modèle Blender d'équipement (ServerStorage.DecorModels.Equip_*, rangé et habillé de ses matériaux par
-- Tracks/DecorLoader) à la place d'un pavé de secours. Rendu serveur, visible de tous. Purement visuel : pièces sans collision, sans
-- requête, sans masse. Modèle absent : `build` retourne false, l'appelant garde son pavé et se refait à l'arrivée (`onArrival`).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = ReplicatedStorage:WaitForChild("Config")
local Equipment = require(Config:WaitForChild("Equipment")) :: any
local PoleGrip = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PoleGrip")) :: any

local EquipmentModels = {}

local LIBRARY = "DecorModels"

local function library(): Instance?
	return ServerStorage:FindFirstChild(LIBRARY)
end

-- Clé d'une pièce `Clé__RRGGBB`.
local function keyOf(name: string): string
	return string.match(name, "^([%w_%-]-)__") or name
end

-- Bâton tenu : soudure main -> `part` dont le client règle l'orientation (StarterPlayerScripts/Boutique/PoleGrip). `gripY` : hauteur de la
-- prise dans le repère de `part` (axe Y = haut du bâton). Tenue de départ correcte sans script client.
function EquipmentModels.grip(part: BasePart, hand: BasePart, gripY: number)
	local spec = if string.find(hand.Name, " Arm", 1, true) then PoleGrip.R6 else PoleGrip.R15
	local up = -Vector3.new(spec.axis[1], spec.axis[2], spec.axis[3]).Unit
	local w = Instance.new("Weld")
	w.Name = PoleGrip.WeldName
	w.C0 = CFrame.fromMatrix(Vector3.new(spec.at[1], spec.at[2], spec.at[3]), Vector3.xAxis, up)
	w.C1 = CFrame.new(0, gripY, 0)
	w:SetAttribute(PoleGrip.RestAttribute, w.C0)
	part.CFrame = hand.CFrame * w.C0 * w.C1:Inverse()
	w.Part0 = hand
	w.Part1 = part
	w.Parent = part
end

-- Pose `modelName` là où serait le pavé : `offset` = CFrame du pavé dans le repère de `to`. Les pièces sont nommées
-- `<prefix>_<Clé>` et parentées à `folder`. Retourne false (rien n'est créé) si le modèle n'est pas disponible.
function EquipmentModels.build(modelName: string, prefix: string, folder: Instance, to: BasePart, offset: CFrame, tint: Color3, held: boolean?): boolean
	local spec = Equipment.Models[modelName]
	local lib = library()
	local model = lib and lib:FindFirstChild(modelName)
	if not spec or not model or not model:IsA("Model") then
		return false
	end
	local pivot = model:GetPivot()
	local base = to.CFrame * offset * CFrame.new(spec.offset[1], spec.offset[2], spec.offset[3])
	local count = 0
	local parts, main: BasePart? = {}, nil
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
			table.insert(parts, part)
			if key == Equipment.Tint then
				main = part
			end
		end
	end
	-- bâton tenu (`held`) : la coque est soudée à la main, les autres pièces à la coque ; sinon tout est soudé à `to`
	local anchor: BasePart = to
	if held and main then
		local tip = main.CFrame:PointToObjectSpace(base.Position).Y -- origine du modèle = pointe
		local rel = {}
		for _, p in parts do
			rel[p] = main.CFrame:ToObjectSpace(p.CFrame)
		end
		EquipmentModels.grip(main, to, tip + PoleGrip.Length)
		for _, p in parts do
			p.CFrame = main.CFrame * rel[p]
		end
		anchor = main
	end
	for _, p in parts do
		if p ~= anchor then
			local w = Instance.new("WeldConstraint")
			w.Part0 = anchor
			w.Part1 = p
			w.Parent = p
		end
		p.Parent = folder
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
