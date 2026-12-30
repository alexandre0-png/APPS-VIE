--!strict
-- DecorSwap : remplace les repères procéduraux (attribut ModelName) par les modèles Blender LORSQU'ILS EXISTENT dans
-- ServerStorage.DecorModels (à remplir en important les FBX de jeu-ski/assets/fbx_v2/ dans Studio, noms = Config/DecorModels).
-- Repli procédural conservé : modèle absent, taille hors catalogue (DecorFit) ou erreur → le repère reste, rien ne casse.
-- Aucun identifiant d'asset n'est référencé (rien n'est téléversé). NON TESTÉ DANS STUDIO.
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local DecorFit = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("DecorFit")) :: any
local DecorModels = require(ReplicatedStorage:WaitForChild("Config"):WaitForChild("DecorModels")) :: any

local DecorSwap = {}

-- Gares couvertes (préfixe de 15 caractères de Gondola_Station*).
local INTERIOR: { [string]: boolean } = { ["Gondola_Station"] = true }

local sizes: { [string]: { number } } = {}
for _, m in ipairs(DecorModels.Models) do
	sizes[m.name] = m.size
end

-- Gabarit utilisable (clonable, taille conforme) ou nil.
local function template(name: string): Model?
	local lib = ServerStorage:FindFirstChild("DecorModels")
	local t = lib and lib:FindFirstChild(name)
	local expected = sizes[name]
	if not t or not expected then
		return nil
	end
	local size
	if t:IsA("Model") then
		size = t:GetExtentsSize()
	elseif t:IsA("BasePart") then
		size = t.Size
	else
		return nil
	end
	local ok = DecorFit.fit({ size.X, size.Y, size.Z }, expected)
	if not ok then
		warn(("[DecorSwap] %s : taille %.1f×%.1f×%.1f hors catalogue, repli procédural"):format(name, size.X, size.Y, size.Z))
		return nil
	end
	return t :: any
end

-- Habille un pavé par des segments répétés (DecorFit.wallTiles). Tous les gabarits sont exigés : jamais un mur à moitié habillé.
-- Le pavé garde taille, collision et raycasts et reste opaque (caméra) ; les segments ne sont ni solides ni visibles des raycasts.
local function swapWall(slab: BasePart, variants: { string }): boolean
	local templates: { Model } = {}
	for _, name in ipairs(variants) do
		local t = template(name)
		if not t or not t:IsA("Model") then
			return false
		end
		table.insert(templates, t)
	end
	local group = Instance.new("Model")
	group.Name = slab.Name .. "_Neige"
	group:SetAttribute("SwappedFrom", slab.Name)
	local ok = pcall(function()
		local s = slab.Size
		for _, tile in ipairs(DecorFit.wallTiles(s.X, s.Y, s.Z)) do
			local t = templates[tile.variant]
			local k = Vector3.new(tile.scale[1], tile.scale[2], tile.scale[3])
			local axis = if tile.yaw == 0 then Vector3.xAxis else Vector3.zAxis
			local base = slab.CFrame * CFrame.new(axis * tile.along - Vector3.new(0, s.Y / 2 + DecorFit.WALL_DROP * k.Y, 0)) * CFrame.Angles(0, math.rad(tile.yaw), 0)
			local pivot = t:GetPivot()
			local parts: { BasePart } = {}
			for _, d in ipairs(t:GetDescendants()) do
				if d:IsA("BasePart") then
					local rel = pivot:ToObjectSpace(d.CFrame)
					-- facteur propre à chaque axe de la pièce (pièces d'équerre avec leur modèle)
					local function along(v: Vector3): number
						return math.abs(v.X) * k.X + math.abs(v.Y) * k.Y + math.abs(v.Z) * k.Z
					end
					local p = d:Clone()
					p.Size = Vector3.new(d.Size.X * along(rel.XVector), d.Size.Y * along(rel.YVector), d.Size.Z * along(rel.ZVector))
					p.CFrame = base * (rel.Rotation + rel.Position * k)
					p.Anchored = true
					p.CanCollide = false
					p.CanQuery = false
					p.CanTouch = false
					table.insert(parts, p)
				end
			end
			table.sort(parts, function(a, b)
				return a.Size.X * a.Size.Y * a.Size.Z > b.Size.X * b.Size.Y * b.Size.Z
			end)
			for i, p in ipairs(parts) do
				p.CastShadow = i == 1 -- l'enveloppe suffit, le fond des joints est dedans
				if p:IsA("MeshPart") then
					p.DoubleSided = false
				end
				p.Parent = group
			end
		end
		group.Parent = slab.Parent
	end)
	if not ok then
		group:Destroy()
		return false
	end
	slab:SetAttribute("Swapped", true)
	-- Le pavé reste OPAQUE dans son habillage, qui l'enveloppe : la caméra de Roblox traverse une pièce transparente, elle passerait derrière le mur.
	slab.CastShadow = false
	return true
end

-- Remplace `placeholder` (Part, ou Model avec PrimaryPart) : le modèle est posé au sol, centre de base sous le repère, même orientation.
-- Retourne true si le remplacement a eu lieu.
local function hasPrefix(model: Instance, prefix: string): boolean
	for _, d in ipairs(model:GetDescendants()) do
		if string.sub(d.Name, 1, #prefix) == prefix then
			return true
		end
	end
	return false
end

-- Pièce masquée par un modèle : elle ne compte plus dans les éclairages de nuit. Les éléments allumés sont plafonnés par qualité (4 lumières et
-- 24 surfaces en qualité 1) : 147 fenêtres invisibles prenaient la place des vraies, et chaque lampadaire avait deux lumières. `lit` : le modèle
-- a sa propre pièce « Lueur » ; sinon la lumière du repère reste, elle est la seule.
local function retireLight(p: BasePart, lit: boolean)
	CollectionService:RemoveTag(p, "NightWindow")
	CollectionService:RemoveTag(p, "NightSign")
	if lit and CollectionService:HasTag(p, "NightLamp") then
		CollectionService:RemoveTag(p, "NightLamp")
		local light = p:FindFirstChildWhichIsA("Light")
		if light then
			light:Destroy()
		end
	end
end

-- Pièce de façade du repère (porte, fenêtre, enseigne : attribut PlaceholderBuilding) devenue inutile : invisible, sans collision, sans enfant
-- (la cheminée garde sa fumée, une lampe sa lumière) et sans tag. Corps et toit, solides, restent.
local function spent(p: BasePart, keep: Instance?): boolean
	return p ~= keep and p:GetAttribute("PlaceholderBuilding") == true and p.Transparency >= 1 and not p.CanCollide and #p:GetChildren() == 0 and #CollectionService:GetTags(p) == 0
end

function DecorSwap.swap(placeholder: Instance, modelName: string): boolean
	local lit = false -- le modèle a sa propre lumière
	local variants = DecorFit.WALLS[modelName]
	if variants then
		return placeholder:IsA("BasePart") and swapWall(placeholder, variants)
	end
	local t = template(modelName)
	if not t then
		return false
	end
	local cf: CFrame, sizeY: number
	if placeholder:IsA("Model") and placeholder.PrimaryPart then
		cf, sizeY = placeholder.PrimaryPart.CFrame, placeholder.PrimaryPart.Size.Y
	elseif placeholder:IsA("BasePart") then
		cf, sizeY = placeholder.CFrame, placeholder.Size.Y
	else
		return false
	end
	local ok = pcall(function()
		local clone = t:Clone()
		clone.Name = modelName
		local place = DecorFit.placement(modelName)
		-- centre de la base du repère, décalé latéralement et tourné selon le calage du modèle (gares : axe X le long de la ligne)
		local base = cf * CFrame.new(place.shift, -sizeY / 2 - (place.drop or 0), 0) * CFrame.Angles(0, math.rad(place.yaw), 0)
		if clone:IsA("Model") then
			clone:PivotTo(base)
		else
			(clone :: any).CFrame = base * CFrame.new(0, (clone :: any).Size.Y / 2, 0)
		end
		clone:SetAttribute("SwappedFrom", placeholder.Name)
		-- Piquets : la bande orange (Bande__E8701F) prend la couleur demandée par le repère (SwapBand : Color3).
		local band = placeholder:GetAttribute("SwapBand")
		if typeof(band) == "Color3" then
			for _, d in ipairs(clone:GetDescendants()) do
				if d:IsA("BasePart") and string.sub(d.Name, 1, 5) == "Bande" and string.sub(d.Name, -6) == "E8701F" then
					d.Color = band
				end
			end
		end
		if INTERIOR[string.sub(modelName, 1, 15)] or string.sub(modelName, 1, 13) == "Carpet_Canopy" then
			CollectionService:AddTag(clone, "Interior") -- gares couvertes et tapis couvert : la neige est coupée à l'intérieur (Ambiances)
		end
		-- Coût de rendu : ombre portée réservée aux pièces qui se voient au sol (murs, toits, mâts : DecorFit.castsShadow), pas de double
		-- face sur les maillages.
		-- Collisions et fidélité de rendu restent inchangées (le gameplay ne dépend pas de ce réglage).
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				local sz = d.Size
				if not DecorFit.castsShadow(d.Name, sz.X, sz.Y, sz.Z) then
					d.CastShadow = false
				end
				if d:IsA("MeshPart") and d.DoubleSided then
					d.DoubleSided = false
				end
				-- détails que le client peut masquer au loin en qualité basse (World/DetailClient) ; jamais une pièce solide ou interactive
				if DecorFit.isDetail(modelName, d.Name, sz.X, sz.Y, sz.Z) and not d.CanCollide and d:FindFirstChildWhichIsA("ProximityPrompt", true) == nil then
					CollectionService:AddTag(d, DecorFit.DETAIL_TAG)
				end
			end
		end
		-- Pièces lumineuses nommées par Blender : `Fenetres` (fenêtres) et `Lueur` (lampadaires) rejoignent le cycle jour/nuit (Ambiances).
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				if string.sub(d.Name, 1, 8) == "Fenetres" then
					CollectionService:AddTag(d, "NightWindow")
				elseif string.sub(d.Name, 1, 5) == "Lueur" then
					CollectionService:AddTag(d, "NightLamp")
					if not d:FindFirstChildWhichIsA("Light") then
						local light = Instance.new("PointLight") -- le cycle jour/nuit (NightLights) active les lumières des pièces NightLamp
						light.Range = 38
						light.Brightness = 1.6
						light.Color = Color3.fromRGB(255, 214, 150)
						light.Enabled = false
						light.Parent = d
					end
				end
			end
		end
		clone.Parent = placeholder.Parent
		lit = hasPrefix(clone, "Lueur")
	end)
	if not ok then
		return false
	end
	placeholder:SetAttribute("Swapped", true)
	-- Repère « SwapDestroy » (panneaux, piquets, filets : aucune logique ne dépend d'eux) : il est supprimé pour ne pas doubler le nombre de
	-- pièces ; ses frères listés dans `SwapHides` sont supprimés aussi et la plaque de texte `SwapPlate` est épaissie (texte devant la planche).
	if placeholder:GetAttribute("SwapDestroy") == true then
		local parent = placeholder.Parent
		local hides = placeholder:GetAttribute("SwapHides")
		if parent and type(hides) == "string" then
			for name in string.gmatch(hides, "[^,]+") do
				local sibling = parent:FindFirstChild(name)
				if sibling then
					sibling:Destroy()
				end
			end
		end
		local plateName = placeholder:GetAttribute("SwapPlate")
		local plateThickness = placeholder:GetAttribute("SwapPlateThickness")
		if parent and type(plateName) == "string" and type(plateThickness) == "number" then
			local plate = parent:FindFirstChild(plateName)
			if plate and plate:IsA("BasePart") then
				plate.Size = Vector3.new(plate.Size.X, plate.Size.Y, plateThickness)
			end
		end
		placeholder:Destroy()
		return true
	end
	-- `SwapFade` : pièces voisines que le modèle remplace à l'œil mais dont la collision et les tags servent encore (toit plat du salon VIP).
	local fades = placeholder:GetAttribute("SwapFade")
	if placeholder.Parent and type(fades) == "string" then
		for name in string.gmatch(fades, "[^,]+") do
			local sibling = placeholder.Parent:FindFirstChild(name)
			if sibling and sibling:IsA("BasePart") then
				sibling.Transparency = 1
				retireLight(sibling, lit)
			end
		end
	end
	-- Autres repères : ils disparaissent visuellement mais restent en place (collisions, logique) ; seules leurs pièces de façade, qui ne servent plus
	-- à rien, sont détruites. Le modèle est déjà posé : le repli n'est plus nécessaire.
	local hidden = placeholder:GetDescendants()
	table.insert(hidden, placeholder) -- le repère lui-même et ses pièces enfants (abri de gare, détails)
	local body = if placeholder:IsA("Model") then placeholder.PrimaryPart else nil
	for _, p in ipairs(hidden) do
		if p:IsA("BasePart") then
			p.Transparency = 1
			retireLight(p, lit)
			if p ~= placeholder and spent(p, body) then
				p:Destroy()
			end
		end
	end
	return true
end

-- Remplace tous les repères tagués DecorPlaceholder situés sous `root` (parcours des seuls repères taggés, pas de tout le Workspace).
-- Retourne le nombre de remplacements.
function DecorSwap.swapAll(root: Instance): number
	local n = 0
	for _, inst in ipairs(CollectionService:GetTagged("DecorPlaceholder")) do
		if (inst == root or root:IsAncestorOf(inst)) and not inst:GetAttribute("Swapped") then
			local name = inst:GetAttribute("ModelName")
			-- pylônes et sapins plantés : modèle posé côté client (LOD selon la distance), le repère reste seul sur le serveur
			if type(name) == "string" and not DecorFit.clientSwapped(name) and DecorSwap.swap(inst, name) then
				n += 1
			end
		end
	end
	return n
end

return DecorSwap
