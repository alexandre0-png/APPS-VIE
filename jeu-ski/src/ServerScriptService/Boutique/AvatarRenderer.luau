-- AvatarRenderer : rend visible l'équipement ÉQUIPÉ sur le personnage (côté serveur, visible de tous) : modèles Blender
-- (Glisse/EquipmentModels), pavés de même emprise tant qu'ils ne sont pas chargés ; seule la coque prend la couleur de l'objet.
-- Description calculée par Shared/AvatarLook (pure, testée) ; ce module ne fait que construire/retirer des instances.
--   * teintes de membres (veste, pantalon, gants, chaussures) : couleur d'origine mémorisée puis restaurée ;
--   * petites pièces (casque, masque, sac, bâtons, accessoire) : Parts soudées, dans le dossier « BoutiqueLook » ;
--   * skis / planche : formes de Glisse (GlisseEquipment), teinte transmise par l'attribut BoutiqueVehicleTint ;
--   * fixations (plaques sous les pieds), chaussures en R6 (blocs, pas de pied à teinter) : petites pièces comme les autres ;
--   * traînée : attributs BoutiqueTrailColor / BoutiqueTrailRate sur le personnage, émetteur local construit par TrailFx (client) ;
--   * budget : AvatarLook.MaxParts pièces par personnage ; tout est détruit au respawn (le dossier suit le personnage).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Config.Items)
local ColorsConfig = require(ReplicatedStorage.Config.Colors)
local AvatarLook = require(ReplicatedStorage.Shared.AvatarLook)
local Equipment = require(ReplicatedStorage.Config.Equipment)
local GlisseEquipment = require(script.Parent.Parent.Glisse.GlisseEquipment)
local EquipmentModels = require(script.Parent.Parent.Glisse.EquipmentModels)

local AvatarRenderer = {}

local FOLDER = AvatarLook.FolderName
local ORIG = "BoutiqueOrigColor"
local SIG = "BoutiqueLookSig" -- signature du dernier rendu complet (posée seulement si toutes les pièces ont pu être ancrées)

local ATTACH = {
	Head = { "Head" },
	Torso = { "UpperTorso", "Torso" },
	LeftHand = { "LeftHand", "Left Arm" },
	RightHand = { "RightHand", "Right Arm" },
	LeftFoot = { "LeftFoot", "Left Leg" },
	RightFoot = { "RightFoot", "Right Leg" },
}
local R6_ATTACH = { ["Left Leg"] = true, ["Right Leg"] = true } -- ancrages R6 : décalage `offsetR6` des pièces
local TRAIL_COLOR = "BoutiqueTrailColor" -- Color3 : traînée équipée (l'émetteur est créé côté client, TrailFx)
local TRAIL_RATE = "BoutiqueTrailRate" -- number : débit de base (particules/s) avant l'échelle de réglages du joueur

local getState -- function(player) -> equipped, colors (injecté par init)
local pending = {} -- [player] = true : rendu déjà planifié (regroupe les changements rapprochés)

local function rgb(t): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function findPart(character: Model, names: { string }): BasePart?
	for _, n in names do
		local p = character:FindFirstChild(n)
		if p and p:IsA("BasePart") then
			return p
		end
	end
	return nil
end

-- Restaure les couleurs d'origine et retire les pièces ajoutées.
local function clear(character: Model)
	local folder = character:FindFirstChild(FOLDER)
	if folder then
		folder:Destroy()
	end
	character:SetAttribute(TRAIL_COLOR, nil)
	character:SetAttribute(TRAIL_RATE, nil)
	for _, d in character:GetChildren() do
		if d:IsA("BasePart") then
			local orig = d:GetAttribute(ORIG)
			if typeof(orig) == "Color3" then
				d.Color = orig
				d:SetAttribute(ORIG, nil)
			end
		end
	end
end

local function tintPart(part: BasePart, color: Color3)
	if part:GetAttribute(ORIG) == nil then
		part:SetAttribute(ORIG, part.Color)
	end
	part.Color = color
end

local function recolorVehicle(character: Model, color: Color3?)
	local hadTint = typeof(character:GetAttribute("BoutiqueVehicleTint")) == "Color3"
	character:SetAttribute("BoutiqueVehicleTint", color)
	local folder = character:FindFirstChild("GlisseEquipment")
	if not folder then
		return
	end
	if color then
		for _, p in folder:GetChildren() do
			if p:IsA("BasePart") and p:GetAttribute(Equipment.TintAttribute) then
				p.Color = color -- topsheet seulement : carres et fixations gardent leur matière
			end
		end
	elseif hadTint then
		-- objet retiré : les skis/planche reprennent les couleurs provisoires de Glisse (reconstruits sans teinte)
		local discipline = character:GetAttribute("GlisseDiscipline")
		if typeof(discipline) == "string" then
			GlisseEquipment.equip(character, discipline)
		end
	end
end

function AvatarRenderer.render(player: Player)
	local character = player.Character
	if not character or not character.Parent or not getState then
		return
	end
	local equipped, colors = getState(player)
	if equipped == nil then
		return
	end
	-- Rien n'a changé depuis le dernier rendu complet (équipement, couleurs, discipline) : ne rien détruire ni recréer.
	local signature = AvatarLook.signature(equipped, colors, character:GetAttribute("GlisseDiscipline"))
	if character:GetAttribute(SIG) == signature then
		return
	end
	character:SetAttribute(SIG, nil)
	clear(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rig = if humanoid and humanoid.RigType == Enum.HumanoidRigType.R6 then "R6" else "R15"
	local look = AvatarLook.compute(Items, ColorsConfig, equipped, colors or {}, character:GetAttribute("GlisseDiscipline"), rig)
	if look.trail then
		character:SetAttribute(TRAIL_COLOR, rgb(look.trail.rgb))
		character:SetAttribute(TRAIL_RATE, look.trail.rate)
	end
	for group, color in look.tints do
		if group == "vehicle" then
			continue
		end
		for _, name in AvatarLook.Groups[group] or {} do
			local p = character:FindFirstChild(name)
			if p and p:IsA("BasePart") then
				tintPart(p, rgb(color))
			end
		end
	end
	recolorVehicle(character, if look.tints.vehicle then rgb(look.tints.vehicle) else nil)
	if #look.parts == 0 then
		character:SetAttribute(SIG, signature)
		return
	end
	local missing = false
	local folder = Instance.new("Folder")
	folder.Name = FOLDER
	for _, spec in look.parts do
		local to = findPart(character, ATTACH[spec.attach] or { spec.attach })
		if to then
			local off = if R6_ATTACH[to.Name] and spec.offsetR6 then spec.offsetR6 else spec.offset
			local offset = CFrame.new(off[1], off[2], off[3])
			if EquipmentModels.build(spec.model, spec.name, folder, to, offset, rgb(spec.rgb), spec.held) then
				continue
			end
			folder:SetAttribute(Equipment.FallbackAttribute, true) -- refait à l'arrivée du modèle
			local part = Instance.new("Part")
			part.Name = spec.name
			part.Shape = if spec.shape == "Ball" then Enum.PartType.Ball else Enum.PartType.Block
			part.Size = Vector3.new(spec.size[1], spec.size[2], spec.size[3])
			part.Color = rgb(spec.rgb)
			part.Material = Enum.Material.SmoothPlastic
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			part.CastShadow = false
			if spec.held then
				EquipmentModels.grip(part, to, -off[2]) -- main au même point du pavé qu'avant
			else
				part.CFrame = to.CFrame * offset
				local w = Instance.new("WeldConstraint")
				w.Part0 = to
				w.Part1 = part
				w.Parent = part
			end
			part.Parent = folder
		else
			missing = true -- ancrage absent (apparence pas encore chargée) : pas de signature, un prochain rendu réessaiera
		end
	end
	folder.Parent = character
	if not missing then
		character:SetAttribute(SIG, signature)
	end
end

-- Planifie un rendu (regroupé : plusieurs changements en une image = un seul rendu).
function AvatarRenderer.refresh(player: Player)
	if pending[player] then
		return
	end
	pending[player] = true
	task.defer(function()
		pending[player] = nil
		if player.Parent then
			local ok, err = pcall(AvatarRenderer.render, player)
			if not ok then
				warn("[AvatarRenderer] " .. tostring(err))
			end
		end
	end)
end

-- deps : playerData (Changed, Loaded), state(player) -> equipped, colors
function AvatarRenderer.init(deps)
	getState = deps.state
	local PlayerData = deps.playerData
	local function watch(player: Player)
		local function onCharacter(character: Model)
			-- Apparence de l'avatar chargée avant de teinter (sinon elle écraserait les couleurs).
			task.delay(1, function()
				if player.Character == character then
					AvatarRenderer.refresh(player)
				end
			end)
			character:GetAttributeChangedSignal("GlisseDiscipline"):Connect(function()
				AvatarRenderer.refresh(player)
			end)
		end
		-- Apparence chargée : les couleurs d'origine peuvent avoir changé, rendu complet à refaire.
		local appearanceLoaded = player.CharacterAppearanceLoaded
		if appearanceLoaded then -- (absent des faux joueurs des tests ; toujours présent dans Roblox)
			appearanceLoaded:Connect(function(character)
				character:SetAttribute(SIG, nil)
				AvatarRenderer.refresh(player)
			end)
		end
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			onCharacter(player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, p in Players:GetPlayers() do
		watch(p)
	end
	PlayerData.Loaded:connect(function(player)
		AvatarRenderer.refresh(player)
	end)
	PlayerData.Changed:connect(function(player, section)
		if section == "equipped" or section == "progression" then
			AvatarRenderer.refresh(player)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		pending[player] = nil
	end)
	-- Modèle arrivé après le rendu : les tenues encore en pavés sont refaites.
	EquipmentModels.onArrival(function()
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local folder = character and character:FindFirstChild(FOLDER)
			if character and folder and folder:GetAttribute(Equipment.FallbackAttribute) then
				character:SetAttribute(SIG, nil)
				AvatarRenderer.refresh(player)
			end
		end
	end)
end

return AvatarRenderer
