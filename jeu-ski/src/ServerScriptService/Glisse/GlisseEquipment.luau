--!strict
-- GlisseEquipment : équipement provisoire (skis, planche) soudé au personnage côté serveur pour être visible de
-- tous. Formes simples en attendant les modèles de la boutique / personnalisation (session Boutique).

local GlisseEquipment = {}

local FOLDER = "GlisseEquipment"
local SKI_COLOR = Color3.fromRGB(200, 40, 45)
local BOARD_COLOR = Color3.fromRGB(30, 90, 170)

local function makePart(name: string, size: Vector3, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

local function weld(part: BasePart, to: BasePart, offset: CFrame)
	part.CFrame = to.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = to
	w.Part1 = part
	w.Parent = part
end

function GlisseEquipment.clear(character: Model)
	local f = character:FindFirstChild(FOLDER)
	if f then
		f:Destroy()
	end
end

-- Hauteur des pieds sous la HumanoidRootPart.
function GlisseEquipment.rootOffset(character: Model): number
	local hum = character:FindFirstChildOfClass("Humanoid")
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if hum and root then
		if hum.RigType == Enum.HumanoidRigType.R15 then
			return hum.HipHeight + root.Size.Y / 2
		end
		return root.Size.Y / 2 + 2 -- R6 : jambes de 2 studs
	end
	return 3
end

function GlisseEquipment.equip(character: Model, discipline: string)
	GlisseEquipment.clear(character)
	if discipline ~= "ski" and discipline ~= "snowboard" then
		return
	end
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER
	local feetY = -GlisseEquipment.rootOffset(character)
	-- Teinte posée par la Boutique selon l'objet équipé (rareté, visuelle) ; sans elle, couleurs provisoires.
	local tint = character:GetAttribute("BoutiqueVehicleTint")
	local skiColor = if typeof(tint) == "Color3" then tint else SKI_COLOR
	local boardColor = if typeof(tint) == "Color3" then tint else BOARD_COLOR
	if discipline == "ski" then
		for _, side in { -1, 1 } do
			local footName = if side < 0 then "LeftFoot" else "RightFoot"
			local foot = character:FindFirstChild(footName) :: BasePart?
			local ski = makePart(if side < 0 then "SkiG" else "SkiD", Vector3.new(0.5, 0.12, 6.2), skiColor)
			if foot then
				weld(ski, foot, CFrame.new(0, -foot.Size.Y / 2 - 0.06, -0.4))
			else
				weld(ski, root, CFrame.new(side * 0.5, feetY + 0.06, -0.4))
			end
			ski.Parent = folder
		end
	else
		-- planche le long de l'axe X du corps (le corps est de profil, pied gauche devant en regular)
		local board = makePart("Planche", Vector3.new(6.4, 0.18, 1.9), boardColor)
		weld(board, root, CFrame.new(0, feetY + 0.09, 0))
		board.Parent = folder
	end
	folder.Parent = character
end

return GlisseEquipment
