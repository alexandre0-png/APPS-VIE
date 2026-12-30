--!strict
-- GearDress : habille un figurant LOCAL (poupée AnimDoll, pièces ancrées) avec les modèles d'équipement des joueurs (casque, masque, skis).
-- Les pièces ajoutées suivent leur support par décalage constant : aucune soudure, aucune physique. Modèle absent : rien n'est ajouté.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Equipment = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Equipment")) :: any

local GearDress = {}

GearDress.HEAD = 3 -- rang de la tête dans AnimRig.PART
-- mêmes placements que le casque et le masque des joueurs (Shared/AvatarLook)
local HELMET, GOGGLES = CFrame.new(0, 0.55, 0), CFrame.new(0, 0.05, -0.62)
local GOGGLES_TINT = Color3.fromRGB(30, 30, 34)

export type Piece = { part: BasePart, offset: CFrame }

-- Pièces du modèle `name` clonées dans `parent` ; `at` : CFrame du pavé équivalent dans le repère du support.
function GearDress.pieces(name: string, parent: Instance, at: CFrame, tint: Color3): { Piece }
	local out: { Piece } = {}
	local lib = ReplicatedStorage:FindFirstChild("DecorModels")
	local model = lib and lib:FindFirstChild(name)
	local spec = Equipment.Models[name]
	if not spec or not model or not model:IsA("Model") then
		return out
	end
	local pivot = model:GetPivot()
	local base = at * CFrame.new(spec.offset[1], spec.offset[2], spec.offset[3])
	for _, source in ipairs(model:GetDescendants()) do
		if source:IsA("BasePart") and #out < Equipment.MaxParts then
			local part = source:Clone()
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			if string.match(source.Name, "^([%w_%-]-)__") == Equipment.Tint then
				part.Color = tint
			end
			part.Parent = parent
			table.insert(out, { part = part, offset = base * pivot:ToObjectSpace(source.CFrame) })
		end
	end
	return out
end

-- Casque et masque, à faire suivre à la tête.
function GearDress.headgear(parent: Instance, tint: Color3): { Piece }
	local out = GearDress.pieces("Equip_Casque", parent, HELMET, tint)
	for _, piece in ipairs(GearDress.pieces("Equip_Masque", parent, GOGGLES, GOGGLES_TINT)) do
		table.insert(out, piece)
	end
	return out
end

-- `batch` : Shared/MoveBatch, vidé par l'appelant en fin d'image.
function GearDress.follow(pieces: { Piece }, support: CFrame, batch: any)
	for _, p in ipairs(pieces) do
		batch:push(p.part, support * p.offset)
	end
end

return GearDress
