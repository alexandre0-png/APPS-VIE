--!strict
-- PoleGrip (client) : oriente les bâtons de tous les skieurs proches d'après leur corps (Shared/PoleGrip), après l'animation et juste avant
-- l'image. N'écrit que le C0 d'une soudure sans masse, localement : aucun effet sur la physique, rien n'est envoyé au serveur.
-- Sans ce script, la tenue fixe posée par le serveur (EquipmentModels.buildPole) reste.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PoleGrip = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PoleGrip")) :: any

local LOOK = "BoutiqueLook"
local WELD = PoleGrip.WeldName
local NEAR = 80 -- studs : portée en qualité 1 et 2 (téléphone) ; plus loin, la tenue fixe du serveur suffit

type Entry = { folder: Instance, welds: { { weld: Weld, side: number } } }
local entries: { [Player]: Entry } = {}

-- Soudures d'un personnage, relues seulement quand son dossier d'équipement change (il est recréé en entier à chaque rendu).
local function weldsOf(player: Player, character: Model): Entry?
	local folder = character:FindFirstChild(LOOK)
	local known = entries[player]
	if not folder then
		entries[player] = nil
		return nil
	end
	if known and known.folder == folder and #known.welds == 2 and known.welds[1].weld.Parent and known.welds[2].weld.Parent then
		return known
	end
	local welds = {}
	for _, p in folder:GetChildren() do
		local w = p:FindFirstChild(WELD)
		if w and w:IsA("Weld") then
			table.insert(welds, { weld = w, side = if string.sub(p.Name, 1, 6) == "BatonG" then -1 else 1 })
		end
	end
	if #welds == 0 then
		entries[player] = nil
		return nil
	end
	local entry = { folder = folder, welds = welds }
	entries[player] = entry
	return entry
end

local function update(character: Model, entry: Entry)
	local root = character:FindFirstChild("HumanoidRootPart")
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local r6 = character:FindFirstChild("Torso")
	local torso = character:FindFirstChild("UpperTorso") or r6
	if not (root and root:IsA("BasePart") and torso and torso:IsA("BasePart") and humanoid) then
		return
	end
	local rootCf = root.CFrame
	local up = rootCf:VectorToObjectSpace(torso.CFrame.UpVector)
	local fold = PoleGrip.fold(up.Y, up.Z)
	local snowY = -(root.Size.Y / 2 + (if r6 then 2 else humanoid.HipHeight))
	for _, e in entry.welds do
		local hand = e.weld.Part0
		if hand then
			local at = e.weld.C0.Position
			local world = hand.CFrame * at
			local at0 = rootCf:PointToObjectSpace(world)
			local x, y, z = PoleGrip.direction(e.side, at0.X, at0.Y, snowY, fold, if r6 then "R6" else "R15")
			local dir = rootCf:VectorToWorldSpace(Vector3.new(x, y, z))
			-- haut du bâton = -dir ; l'avant de la poignée reste vers l'avant du corps
			local right = rootCf.RightVector
			local frame = CFrame.fromMatrix(world, (right - dir * right:Dot(dir)).Unit, -dir)
			e.weld.C0 = CFrame.new(at) * hand.CFrame:ToObjectSpace(frame).Rotation
		end
	end
end

RunService.PreRender:Connect(function()
	local camera = Workspace.CurrentCamera
	local q = Players.LocalPlayer:GetAttribute("Ski_Quality")
	local reach = if type(q) == "number" and q <= 2 then NEAR else PoleGrip.MaxDistance
	local eye = if camera then camera.CFrame.Position else Vector3.zero
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local entry = character and weldsOf(player, character)
		if character and entry then
			local root = character:FindFirstChild("HumanoidRootPart")
			if root and root:IsA("BasePart") and (root.Position - eye).Magnitude <= reach then
				update(character, entry)
			end
		end
	end
end)

Players.PlayerRemoving:Connect(function(player: Player)
	entries[player] = nil
end)
