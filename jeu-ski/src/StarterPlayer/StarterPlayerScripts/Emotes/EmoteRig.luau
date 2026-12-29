--!strict
-- EmoteRig : applique une pose d'EmoteAnim aux Motor6D d'un personnage R15 ou R6, et gère la tasse (une pièce).
-- Les poses sont exprimées dans le repère du torse (convention R15) ; pour chaque Motor6D on les convertit par
-- Transform = rc⁻¹ · pose · rc où rc = rotation de C0 (identité en R15, repère tourné de certaines épaules, hanches et
-- de la racine en R6). Motor6D.Transform n'est pas répliqué : chaque client anime localement ce qu'il voit.
-- NON TESTÉ DANS STUDIO : signes des articulations et décalage de la tasse (voir docs/CHECKLIST-TEST-STUDIO.md).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local cfg = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("Emotes"))

local AnimRig = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("AnimRig")) :: any

local Rig = {}
Rig.__index = Rig

-- Nom canonique (EmoteAnim.Joints) -> nom du Motor6D. R6 n'a ni taille, ni coudes, ni genoux : joints ignorés.
local NAMES = {
	R15 = {
		Root = "Root",
		Waist = "Waist",
		Neck = "Neck",
		LS = "LeftShoulder",
		RS = "RightShoulder",
		LE = "LeftElbow",
		RE = "RightElbow",
		LH = "LeftHip",
		RH = "RightHip",
		LK = "LeftKnee",
		RK = "RightKnee",
	},
	R6 = {
		Root = "RootJoint",
		Neck = "Neck",
		LS = "Left Shoulder",
		RS = "Right Shoulder",
		LH = "Left Hip",
		RH = "Right Hip",
	},
}

function Rig.new(character: Model): any?
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil then
		return nil
	end
	local r6 = humanoid.RigType == Enum.HumanoidRigType.R6
	local names = if r6 then NAMES.R6 else NAMES.R15
	local byName: { [string]: any } = {}
	for _, d in character:GetDescendants() do
		if AnimRig.isJoint(d) and byName[d.Name] == nil then
			byName[d.Name] = d
		end
	end
	local motors = {}
	for canon, real in names do
		local m = byName[real]
		if m then
			local rc = m.C0.Rotation
			motors[canon] = { motor = m, rc = rc, rcInv = rc:Inverse() }
		end
	end
	-- Aucune articulation connue : rien à animer. Une racine absente (avatar sans Motor6D « Root ») n'empêche pas d'animer
	-- les bras, le buste et la tête : seul le déplacement du corps (pose.root) est alors ignoré.
	if next(motors) == nil then
		return nil
	end
	return setmetatable({ character = character, r6 = r6, motors = motors, touched = {}, cup = nil }, Rig)
end

local function reset(entry: any)
	if entry.motor.Parent then
		entry.motor.Transform = CFrame.identity
	end
end

-- pose = { joints = { [nom] = { rx, ry, rz } }, root = { x, y, z } }
function Rig:apply(pose: any)
	for canon, entry in self.motors do
		local a = pose.joints[canon]
		local r = if canon == "Root" then pose.root else nil
		local moved = r ~= nil and (r[1] ~= 0 or r[2] ~= 0 or r[3] ~= 0)
		if a ~= nil or moved then
			if entry.motor.Parent then
				local cf = (if moved then CFrame.new(r[1], r[2], r[3]) else CFrame.identity) * (if a then CFrame.Angles(a[1], a[2], a[3]) else CFrame.identity)
				entry.motor.Transform = entry.rcInv * cf * entry.rc
				self.touched[canon] = true
			end
		elseif self.touched[canon] then
			reset(entry)
			self.touched[canon] = nil
		end
	end
end

-- Tasse : UNE pièce soudée à la main (R15 RightHand, R6 Right Arm), sans collision, sans masse, non interrogeable.
function Rig:attachCup(def: any): boolean
	if self.cup then
		return true
	end
	local hand = self.character:FindFirstChild(if self.r6 then "Right Arm" else "RightHand")
	if hand == nil or not hand:IsA("BasePart") then
		return false
	end
	local cup = Instance.new("Part")
	cup.Name = "SkiEmoteCup"
	cup.Shape = Enum.PartType.Cylinder
	local s = cfg.Cup.size
	cup.Size = Vector3.new(s[1], s[2], s[3])
	local c = def.color
	cup.Color = Color3.fromRGB(c[1], c[2], c[3])
	cup.Material = if def.glow then Enum.Material.Neon else Enum.Material.SmoothPlastic
	cup.CanCollide = false
	cup.CanQuery = false
	cup.CanTouch = false
	cup.Massless = true
	cup.CastShadow = false
	local o = if self.r6 then cfg.Cup.offsetR6 else cfg.Cup.offsetR15
	local weld = Instance.new("Weld")
	weld.Part0 = hand
	weld.Part1 = cup
	weld.C0 = CFrame.new(o[1], o[2], o[3])
	weld.C1 = CFrame.Angles(0, 0, math.rad(90))
	weld.Parent = cup
	cup.Parent = self.character
	self.cup = cup
	return true
end

-- Remet les articulations touchées à l'identité et détruit la tasse.
function Rig:release()
	for canon in self.touched do
		local entry = self.motors[canon]
		if entry then
			reset(entry)
		end
	end
	table.clear(self.touched)
	if self.cup then
		self.cup:Destroy()
		self.cup = nil
	end
end

return Rig
