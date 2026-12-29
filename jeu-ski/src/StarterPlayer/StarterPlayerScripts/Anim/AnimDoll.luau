--!strict
-- AnimDoll : poupée articulée de 15 pièces ancrées (proportions R15) animée par AnimKit + AnimRig.fk, pour les figurants
-- (skieurs, piétons) qui ne sont pas de vrais personnages. Locale et cosmétique : aucune collision, aucune réplication.
-- Coût : 15 BasePart + une FK par image ; le nombre de poupées est plafonné par Config/AnimConfig.Npc[qualité].maxRigged.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Kit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimKit")) :: any
local Rig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimRig")) :: any
local AnimBinding = require(script.Parent:WaitForChild("AnimBinding")) :: any

local AnimDoll = {}
AnimDoll.__index = AnimDoll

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
	return setmetatable({
		parts = parts,
		ctl = Kit.newController(graph, AnimBinding.getClip),
		pose = Kit.newPose(),
		frames = Rig.newFrames(),
		hrp = { r = { 1, 0, 0, 0, 1, 0, 0, 0, 1 }, p = { 0, 0, 0 } },
	}, AnimDoll)
end

-- hrp : CFrame de la HumanoidRootPart (soles à 3 studs sous son centre).
function AnimDoll:update(dt: number, hrp: CFrame)
	self.ctl:update(dt, self.pose)
	local x, y, z, r11, r12, r13, r21, r22, r23, r31, r32, r33 = hrp:GetComponents()
	local h = self.hrp
	h.p[1], h.p[2], h.p[3] = x, y, z
	local r = h.r
	r[1], r[2], r[3], r[4], r[5], r[6], r[7], r[8], r[9] = r11, r12, r13, r21, r22, r23, r31, r32, r33
	local frames = Rig.fk(self.pose, self.frames, h, 1)
	for j = 1, 15 do
		local f = frames[j]
		local fr, fp = f.r, f.p
		self.parts[j].CFrame = CFrame.fromMatrix(Vector3.new(fp[1], fp[2], fp[3]), Vector3.new(fr[1], fr[4], fr[7]), Vector3.new(fr[2], fr[5], fr[8]), Vector3.new(fr[3], fr[6], fr[9]))
	end
end

return AnimDoll
