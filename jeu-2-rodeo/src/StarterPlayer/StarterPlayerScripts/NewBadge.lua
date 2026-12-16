-- NewBadge (client) : « NOUVEAU » en rouge au-dessus des animaux sauvages d'une espece pas encore capturee (retours v98
-- S9). Local et cosmetique : la collection vient du profil deja recu (Progress.Discovered), aucun echange reseau.
-- Budget : une BillboardGui (1 TextLabel) par animal sauvage de la piste du joueur, creee seulement si l'espece est
-- nouvelle, detruite quand l'animal quitte la piste ou que l'espece est capturee ; coupee au-dela de 140 studs (LOD).
-- Regles pures : NewBadgeRules (testees). Demarre au premier setOwned (aucune locale de plus dans le script client).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Rules = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("NewBadgeRules"))
local VariantSeen = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("VariantSeen"))
local Theme = require(ReplicatedStorage:WaitForChild("WildRush"):WaitForChild("Theme"))

local NewBadge = {}
local BADGE = "WRNewBadge"
local owned, ready = {}, false
local variants = Rules.variantSet(nil) -- variantes possedees (enclos cliquables D2a : « NOUVELLE VARIANTE »)
local tracked = {} -- [model] = BillboardGui ou false
local folder, addedConn = nil, nil
local started = false

local function track(inst: Instance)
	if inst:IsA("Model") and inst:GetAttribute("AnimalName") and tracked[inst] == nil then
		tracked[inst] = false
	end
end

local function drop(model)
	local bb = tracked[model]
	if bb then
		bb:Destroy()
	end
	tracked[model] = nil
end

local function makeBadge(model: Model, text: string)
	local adornee = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart", true)
	if not adornee then
		return nil
	end
	local ok, cf, size = pcall(model.GetBoundingBox, model)
	local above = ok and (cf.Position.Y + size.Y / 2 - adornee.Position.Y) or 4
	local bb = Instance.new("BillboardGui")
	bb.Name = BADGE
	bb.Adornee = adornee
	bb.Size = UDim2.fromOffset(text == Rules.VARIANT_TEXT and 190 or 120, 32)
	local y = math.max(above, 1) + Rules.Above
	if model:FindFirstChild("VariantLabel") then
		y = math.max(y, 11.5) -- forme de repli : etiquette de variante a +9 studs, NOUVEAU juste au-dessus
	end
	bb.StudsOffsetWorldSpace = Vector3.new(0, y, 0)
	bb.AlwaysOnTop = true
	bb.LightInfluence = 0
	bb.MaxDistance = Rules.MaxDistance
	local label = Instance.new("TextLabel")
	label.Name = "Text"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = (function()
		local ok, font = pcall(function()
			return Enum.Font[Theme.fontName("Label3D")]
		end)
		return ok and font or Enum.Font.GothamBlack
	end)()
	local c = Rules.COLOR
	label.TextColor3 = Color3.fromRGB(c[1], c[2], c[3])
	label.TextStrokeColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.1
	label.Parent = bb
	bb.Parent = model
	return bb
end

-- L'animal est-il encore sur la piste du joueur (descendant du dossier) ? Sinon son etiquette est detruite.
local function inside(model: Instance, root: Instance): boolean
	local p = model.Parent
	while p do
		if p == root then
			return true
		end
		p = p.Parent
	end
	return false
end

local function riderPosition(): Vector3?
	local character = Players.LocalPlayer and Players.LocalPlayer.Character
	local root = character and (character:FindFirstChild("HumanoidRootPart") or character.PrimaryPart)
	return root and root.Position or nil
end

local function myFolder()
	local world = workspace:FindFirstChild("WildRushWorld")
	local tracks = world and world:FindFirstChild("Tracks")
	return tracks and tracks:FindFirstChild(tostring(Players.LocalPlayer and Players.LocalPlayer.UserId or 0))
end

local function rebind(newFolder)
	if addedConn then
		addedConn:Disconnect()
		addedConn = nil
	end
	for model in pairs(tracked) do
		drop(model)
	end
	folder = newFolder
	if folder then
		addedConn = folder.DescendantAdded:Connect(track)
		for _, d in ipairs(folder:GetDescendants()) do
			track(d)
		end
	end
end

function NewBadge.scan()
	local f = myFolder()
	if f ~= folder then
		rebind(f)
	end
	if not folder then
		return
	end
	local rider = riderPosition()
	for model, bb in pairs(tracked) do
		if not inside(model, folder) then
			drop(model)
		else
			local parent = model.Parent
			local want = Rules.textFor(
				model:GetAttribute("AnimalName"),
				model:GetAttribute("VariantId"),
				owned,
				variants,
				ready,
				{
					Mount = model:GetAttribute("WRMount") == true,
					Runaway = model.Name == "Runaway",
					Boss = parent ~= nil and parent.Name == "Boss",
				}
			)
			local label = bb and bb:FindFirstChild("Text")
			if bb and want and label and label.Text ~= want then
				bb:Destroy() -- NOUVEAU -> NOUVELLE VARIANTE (espece capturee pendant la course) : une seule etiquette
				tracked[model] = false
				bb = nil
			end
			if want and not bb then
				bb = makeBadge(model, want)
				tracked[model] = bb or false
			elseif not want and bb then
				bb:Destroy()
				tracked[model] = false
				bb = nil
			end
			if bb then
				local d = rider and (model:GetPivot().Position - rider).Magnitude or 0
				bb.Enabled = Rules.visibleAt(d)
			end
		end
	end
end

local function start()
	if started then
		return
	end
	started = true
	local nextT = 0
	RunService.Heartbeat:Connect(function()
		local t = os.clock()
		if t >= nextT then
			nextT = t + Rules.SCAN_EVERY
			local ok, err = pcall(NewBadge.scan)
			if not ok and not NewBadge.warned then
				NewBadge.warned = true -- cosmetique : une erreur ne bloque jamais le client (un seul avertissement)
				warn("NewBadge : " .. tostring(err))
			end
		end
	end)
end

-- Collection recue du serveur (liste des especes capturees ; variantes possedees : Progress.Variants). La premiere vue
-- fixe aussi la reference des variantes « vues » (VariantSeen : etiquettes NOUVEAU des enclos, de l'habitat, de l'album).
function NewBadge.setOwned(list, variantList)
	owned = Rules.ownedSet(list)
	if variantList ~= nil then
		variants = Rules.variantSet(variantList)
		VariantSeen.observe(VariantSeen.shared, variantList)
	end
	ready = true
	start()
end

-- Especes deja capturees (nil tant que la collection n'est pas recue) : le cercle de capture s'en sert en repli
-- (Capture.showRing, retours v103).
function NewBadge.owned()
	return ready and owned or nil
end

-- Capture d'une espece en course : l'etiquette disparait tout de suite (sans attendre la mise a jour du profil).
function NewBadge.markOwned(species, variantId)
	if type(species) == "string" then
		owned[species] = true
	end
	Rules.addVariant(variants, variantId)
end

return NewBadge
