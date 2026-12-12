-- AnimalRig : transforme un modele FBX approuve (pieces rigides « Nom__RRGGBB ») en modele articule.
-- Methode (audit V2 §2.2) : pieces regroupees par membre (AnimGroups), une piece principale par groupe, soudures (WeldConstraint)
-- dans le groupe, Motor6D « J_<Groupe> » entre groupes. Le corps (Root) reste ancre : Model:PivotTo le deplace avec tout le reste.
-- Les rotations sont ecrites cote client (AnimalAnimator) dans Motor6D.Transform : aucun cout de replication.
-- NON TESTE hors Studio (Motor6D avec Part0 ancre, pivots heuristiques). En cas d'echec, l'appelant garde le modele rigide.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WildRush = ReplicatedStorage:WaitForChild("WildRush")
local AnimGroups = require(WildRush:WaitForChild("AnimGroups"))
local AnimPivots = require(WildRush:WaitForChild("AnimPivots"))
local AnimProfiles = require(WildRush:WaitForChild("AnimProfiles"))

local AnimalRig = {}
AnimalRig.TAG = "WRAnimal"

local function volume(p: BasePart): number
	local s = p.Size
	return s.X * s.Y * s.Z
end

-- Boite englobante d'un groupe dans le repere local du modele (X gauche, Y haut, Z arriere).
local function localBox(parts: { BasePart }, pivot: CFrame): { number }
	local minV, maxV = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, p in ipairs(parts) do
		local h = p.Size / 2
		for _, sx in ipairs({ -1, 1 }) do
			for _, sy in ipairs({ -1, 1 }) do
				for _, sz in ipairs({ -1, 1 }) do
					local c =
						pivot:PointToObjectSpace(p.CFrame:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz)))
					minV = Vector3.new(math.min(minV.X, c.X), math.min(minV.Y, c.Y), math.min(minV.Z, c.Z))
					maxV = Vector3.new(math.max(maxV.X, c.X), math.max(maxV.Y, c.Y), math.max(maxV.Z, c.Z))
				end
			end
		end
	end
	return { minV.X, minV.Y, minV.Z, maxV.X, maxV.Y, maxV.Z }
end

-- Construit le rig. Retourne le nombre d'articulations creees (0 : modele inchange, rigide).
function AnimalRig.build(model: Model, species: string): number
	if not AnimProfiles.hasProfile(species) then
		return 0
	end
	local pivot = model:GetPivot()
	local groups: { [string]: { BasePart } } = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local lp = pivot:PointToObjectSpace(d.Position)
			local g = AnimGroups.classify(d.Name, lp.X, lp.Z, species)
			groups[g] = groups[g] or {}
			table.insert(groups[g], d)
		end
	end
	local body = groups.Body
	if not body or #body == 0 then
		return 0
	end
	local main: { [string]: BasePart } = {}
	local present: { [string]: boolean } = {}
	for g, list in pairs(groups) do
		local best = list[1]
		for _, p in ipairs(list) do
			if volume(p) > volume(best) then
				best = p
			end
		end
		main[g] = best
		present[g] = true
	end
	-- Pieces : toutes non ancrees, sans collision, soudees a la piece principale de leur groupe ; seule la racine est ancree.
	for g, list in pairs(groups) do
		for _, p in ipairs(list) do
			p.Anchored = false
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = p:GetAttribute("WRTarget") == true -- seule la piece de ciblage (AssetGauge) reste requetable
			p.Massless = true
			if p ~= main[g] then
				local w = Instance.new("WeldConstraint")
				w.Name = "W_" .. g
				w.Part0 = main[g]
				w.Part1 = p
				w.Parent = p
			end
		end
	end
	local root = main.Body
	root.Anchored = true
	local joints = 0
	for g, list in pairs(groups) do
		if g ~= "Body" then
			local parentGroup = AnimGroups.parentOf(g, present)
			local part0 = main[parentGroup]
			local box = localBox(list, pivot)
			local px, py, pz = AnimPivots.pivot(g, box)
			local pivotWorld = pivot * CFrame.new(px, py, pz)
			local m = Instance.new("Motor6D")
			m.Name = "J_" .. g
			m.Part0 = part0
			m.Part1 = main[g]
			m.C0 = part0.CFrame:ToObjectSpace(pivotWorld)
			m.C1 = main[g].CFrame:ToObjectSpace(pivotWorld)
			m.Parent = main[g]
			joints += 1
		end
	end
	model:SetAttribute("AnimSpecies", species)
	model:SetAttribute("AnimState", "idle")
	model:SetAttribute("AnimSpeed", 0)
	model:SetAttribute("AnimSeed", math.random(0, 999))
	CollectionService:AddTag(model, AnimalRig.TAG)
	return joints
end

-- Ecrit l'etat seulement s'il change (limite la replication).
function AnimalRig.setState(model: Instance, state: string, speed01: number?)
	if model:GetAttribute("AnimState") ~= state then
		model:SetAttribute("AnimState", state)
	end
	local sp = math.floor((speed01 or 0) * 10 + 0.5) / 10
	if model:GetAttribute("AnimSpeed") ~= sp then
		model:SetAttribute("AnimSpeed", sp)
	end
end

return AnimalRig
