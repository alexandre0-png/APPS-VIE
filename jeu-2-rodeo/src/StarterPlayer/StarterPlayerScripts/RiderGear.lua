-- RiderGear (client) : accessoires du cavalier, LOCAUX et cosmetiques (jamais repliques, aucun changement de l'humanoide
-- ni de l'avatar sauvegarde) :
--  * chapeau de cow-boy et poncho sombre en pieces voxel simples, soudes (Weld) a la tete et au torse du personnage ;
--  * anneau de lasso jaune qui flotte en permanence au-dessus de la tete, incline, avec un leger balancement ; il grossit
--    et s'allume quand une cible est lassable (RiderGearMath, pur) ;
--  * bras droit leve pendant le lasso (Motor6D de l'epaule R15, applique apres RideFX).
-- Budgets : ~5 pieces de gabarit + RiderGearMath.Segments (12) segments d'anneau, crees UNE fois ; 12 CFrame par image
-- seulement quand le cavalier est en selle. Sans joints R15 (R6) : chapeau et poncho seulement, pas de bras leve.
-- NON VERIFIE hors Studio : l'apparence, l'axe reel de l'epaule R15 (RiderGearMath.ArmRaise) et l'ordre face a l'Animator.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RiderGearMath = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("RiderGearMath"))

local RiderGear = {}
RiderGear.__index = RiderGear

local YELLOW = Color3.fromRGB(255, 214, 40)
local BRIGHT = Color3.fromRGB(255, 244, 130)

local function gearPart(name, size, color, material)
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Massless = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	return part
end

local function weld(part, base, offset)
	part.CFrame = base.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = base
	w.Part1 = part
	w.Parent = part
end

-- deps : { isRiding = () -> boolean, isLassoing = () -> boolean, isLassable = () -> boolean }
function RiderGear.new(player, deps)
	local self = setmetatable({}, RiderGear)
	self.Player = player
	self.Deps = deps
	self.Glow = 0
	self.Clock = 0
	self.Character = nil
	self.Gear = nil
	self.Ring = nil
	self.RingFolder = nil
	return self
end

local function buildGear(character)
	local head = character:FindFirstChild("Head")
	local torso = character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso")
	if not head or not torso then
		return nil
	end
	local folder = Instance.new("Folder")
	folder.Name = "WRRiderGear"
	local hy = head.Size.Y / 2
	local brim = gearPart("HatBrim", Vector3.new(3, 0.2, 3), Color3.fromRGB(122, 86, 52))
	local crown = gearPart("HatCrown", Vector3.new(1.7, 0.95, 1.7), Color3.fromRGB(96, 64, 40))
	local band = gearPart("HatBand", Vector3.new(1.78, 0.2, 1.78), Color3.fromRGB(170, 52, 44))
	weld(brim, head, CFrame.new(0, hy + 0.1, 0))
	weld(crown, head, CFrame.new(0, hy + 0.7, 0))
	weld(band, head, CFrame.new(0, hy + 0.35, 0))
	local ty = torso.Size.Y / 2
	local cape = gearPart("PonchoCape", Vector3.new(2.4, 1.5, 1.4), Color3.fromRGB(46, 42, 58), Enum.Material.Fabric)
	local hem = gearPart("PonchoHem", Vector3.new(2.55, 0.45, 1.55), Color3.fromRGB(70, 60, 86), Enum.Material.Fabric)
	local stripe =
		gearPart("PonchoStripe", Vector3.new(2.6, 0.14, 1.6), Color3.fromRGB(200, 70, 50), Enum.Material.Fabric)
	weld(cape, torso, CFrame.new(0, ty - 0.55, 0))
	weld(hem, torso, CFrame.new(0, -ty + 0.1, 0))
	weld(stripe, torso, CFrame.new(0, -ty + 0.38, 0))
	for _, p in ipairs({ brim, crown, band, cape, hem, stripe }) do
		p.Parent = folder
	end
	return folder
end

local function buildRing()
	local folder = Instance.new("Folder")
	folder.Name = "WildRushGear"
	local parts = {}
	for i = 1, RiderGearMath.Segments do
		local part = gearPart("Lasso" .. i, Vector3.new(0.16, 0.16, 1), YELLOW, Enum.Material.Neon)
		part.Anchored = true
		part.Massless = false
		part.Parent = folder
		parts[i] = part
	end
	folder.Parent = workspace
	return folder, parts
end

local function rightShoulder(character)
	local upper = character:FindFirstChild("UpperTorso")
	return upper and upper:FindFirstChild("RightShoulder")
end

function RiderGear:Step(dt)
	local character = self.Player.Character
	local riding = self.Deps.isRiding() and character ~= nil
	if character ~= self.Character then
		if self.Gear then
			self.Gear:Destroy()
			self.Gear = nil
		end
		self.Character = character
	end
	if not riding then
		if self.Gear and self.Gear.Parent then
			self.Gear.Parent = nil
		end
		if self.RingFolder and self.RingFolder.Parent then
			self.RingFolder.Parent = nil
		end
		return
	end
	if not self.Gear then
		local ok, gear = pcall(buildGear, character)
		self.Gear = ok and gear or nil
		if not self.Gear then
			self.Gear = Instance.new("Folder") -- personnage incomplet : on reessaiera au prochain changement de personnage
		end
	end
	if self.Gear.Parent ~= character then
		self.Gear.Parent = character
	end
	local head = character:FindFirstChild("Head")
	if not head then
		return
	end
	-- anneau de lasso
	if not self.RingFolder then
		self.RingFolder, self.Ring = buildRing()
	end
	if self.RingFolder.Parent ~= workspace then
		self.RingFolder.Parent = workspace
	end
	self.Clock += dt
	self.Glow = RiderGearMath.glow(self.Glow, self.Deps.isLassable() == true, dt)
	local radius = RiderGearMath.radius(self.Glow)
	local center = head.Position + Vector3.new(0.9, 3.3 + self.Glow * 0.3, 0.2)
	local thick = 0.16 + self.Glow * 0.12
	local color = YELLOW:Lerp(BRIGHT, self.Glow)
	for i, part in ipairs(self.Ring) do
		local seg = RiderGearMath.segment(i, radius, self.Clock)
		local a = -seg.yaw
		local tx = -math.sin(a)
		local tz0 = math.cos(a)
		local ty = -tz0 * math.sin(seg.tilt)
		local tz = tz0 * math.cos(seg.tilt)
		local pos = center + Vector3.new(seg.x, seg.y, seg.z)
		part.Size = Vector3.new(thick, thick, seg.length)
		part.CFrame = CFrame.lookAt(pos, pos + Vector3.new(tx, ty, tz))
		part.Color = color
	end
	-- bras leve pendant le lasso
	local angle = RiderGearMath.armAngle(self.Deps.isLassoing() == true)
	if angle then
		local motor = rightShoulder(character)
		if motor then
			motor.Transform = CFrame.Angles(angle, 0, 0)
		end
	end
end

function RiderGear:Destroy()
	if self.Gear then
		self.Gear:Destroy()
	end
	if self.RingFolder then
		self.RingFolder:Destroy()
	end
end

return RiderGear
