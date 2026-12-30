--!strict
-- AnimDoll : poupée articulée de 15 pièces ancrées (proportions R15) animée par AnimKit + AnimRig.fk, pour les figurants
-- (skieurs, piétons) qui ne sont pas de vrais personnages. Locale et cosmétique : aucune collision, aucune réplication.
-- Coût : 15 BasePart déplacées dans le BulkMoveTo de l'appelant, une FK par image ou toutes les N images (PerfBudget.DollPoseEvery) ; le nombre de poupées est plafonné par Config/AnimConfig.Npc[qualité].maxRigged.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimKit")) :: any
local Rig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimRig")) :: any
local AnimBinding = require(script.Parent:WaitForChild("AnimBinding")) :: any

local AnimDoll = {}
AnimDoll.__index = AnimDoll

local ORIGIN = { r = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, p = { 0, 0, 0 } }
local made = 0 -- décale l'image de calcul d'une poupée à l'autre : la charge reste étalée

local SKIN = Color3.fromRGB(230, 190, 160)

-- colors : { suit = Color3, legs = Color3, skin? = Color3 }
function AnimDoll.new(model: Model, graph: any, colors: any): any
	local parts: { BasePart } = {}
	for j = 1, 15 do
		local p = Instance.new("Part")
		p.Name = Rig.PART[j]
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		local s = Rig.SIZE[j]
		p.Size = Vector3.new(s[1], s[2], s[3])
		local name = Rig.PART[j]
		p.Color = if name == "Head" or string.find(name, "Hand") then (colors.skin or SKIN) elseif string.find(name, "Leg") or string.find(name, "Foot") then colors.legs else colors.suit
		p.Material = Enum.Material.Fabric
		if name == "Head" or string.find(name, "Arm") or string.find(name, "Leg") then
			-- membres et tête arrondis (maillage intégré au moteur, aucun téléchargement) : plus de pavés à angles vifs
			local round = Instance.new("SpecialMesh")
			round.MeshType = Enum.MeshType.Head
			round.Parent = p
		end
		p.Parent = model
		parts[j] = p
	end
	made += 1
	return setmetatable({
		parts = parts,
		cframes = table.create(15, CFrame.identity) :: { CFrame }, -- position monde de chaque os à la dernière image
		rel = nil :: { CFrame }?, -- pose figée, dans le repère de la HumanoidRootPart (pose calculée 1 image sur N)
		tick = made,
		held = 0, -- temps d'animation en attente (s)
		ctl = Kit.newController(graph, AnimBinding.getClip),
		pose = Kit.newPose(),
		frames = Rig.newFrames(),
		hrp = { r = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, p = { 0, 0, 0 } },
	}, AnimDoll)
end

local function bone(f: any): CFrame
	local fr, fp = f.r, f.p
	return CFrame.fromMatrix(Vector3.new(fp[1], fp[2], fp[3]), Vector3.new(fr[1], fr[4], fr[7]), Vector3.new(fr[2], fr[5], fr[8]), Vector3.new(fr[3], fr[6], fr[9]))
end

-- hrp : CFrame de la HumanoidRootPart (soles à 3 studs sous son centre). batch : Shared/MoveBatch, vidé par l'appelant.
-- every : la pose est recalculée 1 image sur `every` ; entre deux, la poupée avance avec sa dernière pose (aucun à-coup de déplacement).
function AnimDoll:update(dt: number, hrp: CFrame, batch: any, every: number)
	self.tick += 1
	self.held += dt
	local fresh = every <= 1 or self.rel == nil or self.tick % every == 0
	if fresh then
		self.ctl:update(self.held, self.pose)
		self.held = 0
	end
	local cfs = self.cframes
	if every <= 1 then
		self.rel = nil
		local x, y, z, r11, r12, r13, r21, r22, r23, r31, r32, r33 = hrp:GetComponents()
		local h = self.hrp
		h.p[1], h.p[2], h.p[3] = x, y, z
		local r = h.r
		r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9] = r11, r12, r13, r21, r22, r23, r31, r32, r33
		local frames = Rig.fk(self.pose, self.frames, h, 1)
		for j = 1, 15 do
			cfs[j] = bone(frames[j])
		end
	else
		if fresh then
			local frames = Rig.fk(self.pose, self.frames, ORIGIN, 1)
			local rel = self.rel or table.create(15, CFrame.identity)
			for j = 1, 15 do
				rel[j] = bone(frames[j])
			end
			self.rel = rel
		end
		for j = 1, 15 do
			cfs[j] = hrp * self.rel[j]
		end
	end
	for j = 1, 15 do
		batch:push(self.parts[j], cfs[j])
	end
end

return AnimDoll
