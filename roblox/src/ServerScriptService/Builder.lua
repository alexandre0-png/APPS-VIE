-- ModuleScript : ServerScriptService/Builder
-- Construit TOUT le visuel avec des Parts, matériaux et particules de base Roblox (aucun asset externe).
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local Config = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Config"))
local DebugLog = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("DebugLog")) -- journal de démarrage : Studio ou Config.DEBUG_LOG (warn toujours)
local Scenery = require(script.Parent:WaitForChild("Scenery"))
local Castle = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Castle"))
local GuardMod = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Guard")) -- pose de marche
local AssetsMod = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Assets")) -- fonctions pures (fitHeight)
local PlacementMod = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Placement")) -- pose planifiée du décor
local MapGeoMod = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("MapGeo")) -- géométrie de la carte 700 x 500 (REFONTE lot 2)
local GraphicsMod = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Graphics")) -- lot graphismes : lumière, styles d'arbres, sol (planificateur pur)
local TrapsMod = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Traps")) -- plan des pièges des territoires (REFONTE lot 4)
local DecorMod = require(script.Parent:WaitForChild("Decor")) -- lot 8B-décor : modèles Blender des lots 15 à 17 (repli procédural)
local HouseLayoutMod = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("HouseLayout")) -- lot modèles texturés : maisons r2 entrables
local SecurityMod = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Security")) -- mission Monde : modules de sécurité de la base (règles pures)
-- Avertissement court « [Module] message » sans spam (Shared/LogLine, fenêtre partagée par tout le serveur) ; non bloquant (FindFirstChild) ;
-- repli : warn brut au même format si le module est introuvable (tests hors Roblox).
local logLine = nil
local function logWarn(tag, msg)
	if not logLine then
		local ok, m = pcall(function()
			return require(game:GetService("ReplicatedStorage"):FindFirstChild("Shared"):FindFirstChild("LogLine"))
		end)
		logLine = (ok and type(m) == "table" and type(m.warn) == "function") and m or nil
	end
	if logLine then
		logLine.warn(tag, msg)
	else
		warn("[" .. tostring(tag) .. "] " .. tostring(msg))
	end
end
PlacementMod.MapGeo = MapGeoMod
PlacementMod.yield = function()
	task.wait()
end
GraphicsMod.yield = PlacementMod.yield -- le calcul du sol cède la main comme celui du décor (jamais de gel du serveur)

local Builder = {}
Builder.blenderPaths = {} -- noms des chemins dont les dalles procédurales ont été remplacées par des tuiles Blender (dressPaths)

local FONT = Enum.Font.GothamBold
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.CanCollide = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

local function ball(props, parent)
	props.Shape = Enum.PartType.Ball
	props.CanCollide = false
	return part(props, parent)
end

-- Couleur { r, g, b } (0 à 255) des données de Config.LIGHTING / Config.GRAPHICS -> Color3.
local function c3(c)
	return Color3.fromRGB(c[1], c[2], c[3])
end

-- opts (facultatif) : alwaysOnTop = true traverse les murs ; maxDist = distance d'affichage (70 par défaut) ;
-- iconUrl = image PNG affichée à gauche du texte (ImageLabel « Icon », à remplir plus tard si l'URL n'est pas encore publiée).
local function sign(adornee, text, color, offsetY, width, opts)
	local g = Instance.new("BillboardGui")
	g.Name = "Label"
	g.Adornee = adornee
	g.Size = UDim2.fromOffset(width or 200, 56)
	g.StudsOffsetWorldSpace = Vector3.new(0, offsetY, 0)
	g.MaxDistance = opts and opts.maxDist or 70
	g.AlwaysOnTop = opts and opts.alwaysOnTop or false
	local t = Instance.new("TextLabel")
	t.Name = "Text"
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	if opts and opts.icon then
		t.Position = UDim2.fromOffset(52, 0)
		t.Size = UDim2.new(1, -52, 1, 0)
		local img = Instance.new("ImageLabel")
		img.Name = "Icon"
		img.BackgroundTransparency = 1
		img.Position = UDim2.fromOffset(0, 4)
		img.Size = UDim2.fromOffset(48, 48)
		img.ScaleType = Enum.ScaleType.Fit
		img.Image = opts.iconUrl or ""
		img.Parent = g
	end
	t.Font = FONT
	t.TextSize = 18
	t.TextColor3 = color or Color3.new(1, 1, 1)
	t.TextStrokeTransparency = 0.2
	t.TextStrokeColor3 = Color3.new(0, 0, 0)
	t.Text = text
	t.Parent = g
	g.Parent = adornee
	pcall(function()
		CollectionService:AddTag(g, "FocusLabel") -- « un seul panneau à la fois » : le client lit ces étiquettes (LabelFocus)
	end)
	return t
end
Builder.sign = sign

---------------------------------------------------------------- Œuf
-- Chargeur de modèles d'œufs (module Assets, branché par Main). Nil = apparence par défaut partout.
local eggAssets = nil
local builtPlots = {} -- bases des joueurs (Builder.build) pour le dallage
local builtCastle = nil -- monde du château (Scenery.castle) pour l'habillage Blender différé
local builtGuards = {} -- { model, rival } des gardiens construits (habillage Blender différé)
function Builder.setAssets(a)
	eggAssets = a
end

-- Habille l'œuf `p` avec une copie du modèle Roblox de sa rareté : la Part reste la racine (tags, prompts, soudure au joueur, animations),
-- elle devient invisible et le modèle y est soudé par des Weld enfants des parts du modèle (pas de Weld direct sur l'œuf : l'animation de
-- course cherche le Weld du joueur). Retourne true si le modèle est en place ; en cas d'erreur, tout est défait (apparence par défaut).
-- LOT TAILLE 2 : `opts` facultatif = { height = hauteur de coque, maxSize = { w, h } } (œuf porté : Builder.carryEgg) ; la borne est alors mesurée sur la
-- boîte ALIGNÉE SUR LE MONDE (Assets.alignPivot + worldBox : jamais la profondeur prise pour la hauteur).
local function dressEgg(p, tier, opts)
	local clone = eggAssets and eggAssets.cloneEgg(tier)
	if not clone then
		return false
	end
	local ok = pcall(function()
		if not clone:IsA("Model") then
			error("pas un Model")
		end
		-- lot 9 : échelle d'après la pièce `Coque` (couronne, auréole et ailes dépassent), repli sur le modèle entier
		local fitted, why = AssetsMod.fitByPart(clone, Config.Assets.eggShellPart or "Coque", (opts and opts.height) or Config.eggHeight(tier))
		if not fitted then
			error(why)
		end
		-- plafond relatif à l'emplacement et au joueur : un modèle très large ou trop haut est ramené à la borne (jamais d'œuf géant)
		local ext
		if opts then
			AssetsMod.alignPivot(clone)
			local bx, by, bz = AssetsMod.worldBox(clone)
			if type(by) ~= "number" then
				error("mesure")
			end
			ext = { X = bx, Y = by, Z = bz }
		else
			ext = clone:GetExtentsSize()
		end
		local f = Config.fitScale({ X = ext.X, Y = ext.Y, Z = ext.Z }, (opts and opts.maxSize) or Config.eggMaxSize())
		if f < 1 then
			clone:ScaleTo(clone:GetScale() * f)
		end
		local cf = clone:GetBoundingBox()
		clone:PivotTo(CFrame.new() * cf:ToObjectSpace(clone:GetPivot()))
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = false
				d.CanCollide = false
				d.CanTouch = false
				d.CanQuery = false
				d.Massless = true
				local w = Instance.new("Weld")
				w.Part0 = p
				w.Part1 = d
				w.C0 = d.CFrame
				w.Parent = d
			end
		end
		-- lot 9 : coques de verre (Ultra Rare, Divin) forcées par le code (pièce `Coque` non nommée « Verre » dans le modèle) ; lot modèles texturés : JAMAIS sur
		-- une coque texturée (`Coquille__FFFFFF__oeuf_rN` : le verre effacerait la texture de la rareté, voir Assets.eggGlassAllowed)
		local look = Config.eggLook(tier)
		if look and look.glass then
			for _, d in ipairs(clone:GetDescendants()) do
				if d:IsA("BasePart") and AssetsMod.baseName(d.Name) == (Config.Assets.eggShellPart or "Coque") and AssetsMod.eggGlassAllowed(d.Name) then
					d.Material = Enum.Material.Glass
					d.Transparency = look.glass
				end
			end
		end
		clone.Name = "Skin"
		clone.Parent = p
	end)
	if not ok then
		pcall(function()
			clone:Destroy()
		end)
		return false
	end
	p.Transparency = 1
	return true
end

-- Halo décoratif soudé à l'œuf (sphère translucide ou anneau). Le client le fait tourner / scintiller (tag EggHalo, attributs Spin / Flicker).
local function addHalo(p, h)
	local halo = Instance.new("Part")
	halo.Name = "Halo"
	halo.Material = Enum.Material.Neon
	halo.Color = h.color
	halo.Transparency = h.transparency
	halo.CanCollide = false
	halo.CanTouch = false
	halo.CanQuery = false
	halo.Massless = true
	halo.Anchored = false
	halo.CastShadow = false
	local rot = CFrame.new()
	if h.shape == "ring" then
		halo.Shape = Enum.PartType.Cylinder
		halo.Size = Vector3.new(0.14, 3.2 * h.scale, 3.2 * h.scale)
		rot = CFrame.Angles(0, 0, math.rad(90))
	else
		halo.Shape = Enum.PartType.Ball
		halo.Size = Vector3.new(3.2 * h.scale, 3.2 * h.scale, 3.2 * h.scale)
	end
	local w = Instance.new("Weld")
	w.Name = "HaloWeld"
	w.Part0 = p
	w.Part1 = halo
	w.C0 = rot
	w.Parent = halo
	halo:SetAttribute("Spin", h.spin or 0)
	halo:SetAttribute("Flicker", h.flicker == true)
	halo:SetAttribute("BaseT", h.transparency)
	CollectionService:AddTag(halo, "EggHalo")
	halo.Parent = p
end

-- Lot 9 (A.5) : détails procéduraux d'un œuf (pièces soudées, <= Config.EggFx.maxParts). L'emblème est une RUNE-ŒUF (losange creux à pointe
-- arrondie : 4 barres + 1 bille), jamais le logo Roblox. Retourne le nombre de Parts créées.
local function weldTo(p, part, cf)
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = false
	local w = Instance.new("Weld")
	w.Part0 = p
	w.Part1 = part
	w.C0 = cf
	w.Parent = part
	part.Parent = p
	return part
end
local function detailPart(name, size, color, material, shape)
	local d = Instance.new("Part")
	d.Name = name
	d.Size = size
	d.Color = color
	d.Material = material or Enum.Material.SmoothPlastic
	if shape then
		d.Shape = shape
	end
	d.TopSurface = Enum.SurfaceType.Smooth
	d.BottomSurface = Enum.SurfaceType.Smooth
	return d
end
function Builder.eggDetails(p, look)
	local n = 0
	local R, H = p.Size.X / 2, p.Size.Y / 2
	local function add(name, size, color, cf, material, shape)
		if n >= Config.EggFx.maxParts then
			return nil
		end
		n += 1
		return weldTo(p, detailPart(name, size, color, material, shape), cf)
	end
	-- emblème : rune-œuf sur la face avant (-Z)
	if look.emblem then
		local z = -R * 0.98
		for k, a in ipairs({ 35, -35, 145, -145 }) do
			local ang = math.rad(a)
			add("Embleme", Vector3.new(0.12, 0.5, 0.08), look.emblem, CFrame.new(math.sin(ang) * 0.18, 0.15 + math.cos(ang) * 0.22 * (k <= 2 and 1 or 0.7), z) * CFrame.Angles(0, 0, -ang), Enum.Material.Neon)
		end
		add("Embleme", Vector3.new(0.16, 0.16, 0.16), look.emblem, CFrame.new(0, 0.15, z), Enum.Material.Neon, Enum.PartType.Ball)
	end
	local d = look.details or {}
	local function around(count, radius, y, fn)
		for i = 1, count do
			local a = (i - 1) / count * math.pi * 2
			fn(i, CFrame.new(math.cos(a) * radius, y, math.sin(a) * radius) * CFrame.Angles(0, -a, 0))
		end
	end
	if d.spots then
		around(d.spots.n, R * 0.92, 0.5, function(_, cf)
			add("Motif", Vector3.new(0.5, 0.5, 0.5), d.spots.color, cf, nil, Enum.PartType.Ball)
		end)
	end
	if d.pixels then
		around(d.pixels.n, R * 0.95, -0.3, function(i, cf)
			add("Motif", Vector3.new(0.3, 0.3, 0.3), d.pixels.color, cf * CFrame.new(0, (i % 2) * 0.4, 0))
		end)
	end
	if d.stripes or d.cracks or d.shards then
		local sp = d.stripes or d.cracks or d.shards
		local mat = d.cracks and Enum.Material.Neon or nil
		around(sp.n, R * 0.97, 0.2, function(i, cf)
			add(d.cracks and "Fissure" or "Motif", Vector3.new(0.12, 1.2, 0.08), sp.color, cf * CFrame.Angles(0, 0, math.rad(25 * (i % 2 == 0 and 1 or -1))), mat)
		end)
	end
	if d.ring then
		add("Anneau", Vector3.new(0.12, R * 2.6, R * 2.6), d.ring.color, CFrame.Angles(0, 0, math.rad(90 + d.ring.tilt)), Enum.Material.Neon, Enum.PartType.Cylinder)
	end
	if d.ring2 then
		add("Anneau", Vector3.new(0.12, R * 2.6, R * 2.6), d.ring2.color, CFrame.Angles(0, math.rad(90), math.rad(90 + d.ring2.tilt)), Enum.Material.Neon, Enum.PartType.Cylinder)
	end
	if d.groundRing then
		add("Anneau", Vector3.new(0.1, R * 3, R * 3), d.groundRing.color, CFrame.new(0, -H + 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)), Enum.Material.Neon, Enum.PartType.Cylinder)
	end
	if d.crystals then
		around(d.crystals.n, R * 1.15, -H + 0.4, function(i, cf)
			add("Cristaux", Vector3.new(0.3, 0.7 + (i % 2) * 0.3, 0.3), d.crystals.color, cf * CFrame.Angles(math.rad(15), 0, math.rad(15)), Enum.Material.Glass)
		end)
	end
	if d.crown then
		around(5, R * 0.45, H + 0.15, function(_, cf)
			add("Couronne", Vector3.new(0.18, 0.45, 0.18), d.crown.color, cf, Enum.Material.Metal)
		end)
	end
	if d.chain then
		for i = 1, d.chain.n do
			local t = (i - 0.5) / d.chain.n
			add("Chaine", Vector3.new(0.28, 0.12, 0.2), d.chain.color, CFrame.new((t - 0.5) * R * 2.1, (0.5 - t) * H * 1.6, -R * 0.9) * CFrame.Angles(0, 0, math.rad(40 + 90 * (i % 2))), Enum.Material.Metal)
		end
	end
	if d.stars then
		around(d.stars.n, R * 1.3, H * 0.6, function(_, cf)
			add("Etoiles", Vector3.new(0.3, 0.3, 0.3), d.stars.color, cf * CFrame.Angles(math.rad(45), 0, math.rad(45)), Enum.Material.Neon)
		end)
	end
	if d.wings then
		for _, sx in ipairs({ -1, 1 }) do
			add("Ailes", Vector3.new(1.4, 1, 0.1), d.wings.color, CFrame.new(sx * (R + 0.6), 0.3, 0.3) * CFrame.Angles(0, 0, math.rad(25 * sx)))
		end
	end
	if d.halo then
		add("Aureole", Vector3.new(0.1, R * 1.4, R * 1.4), d.halo.color, CFrame.new(0, H + 0.45, 0) * CFrame.Angles(0, 0, math.rad(90)), Enum.Material.Neon, Enum.PartType.Cylinder)
	end
	return n
end

-- Cubes en orbite (A.5) : soudés à un pivot invisible tagué EggHalo que le client fait tourner (Spin = tours/s x 2 pi).
local function addOrbit(p, o, budget)
	if budget <= 0 then
		return 0
	end
	local pivot = Instance.new("Part")
	pivot.Name = "Halo"
	pivot.Size = Vector3.new(0.2, 0.2, 0.2)
	pivot.Transparency = 1
	weldTo(p, pivot, CFrame.new())
	local hw = pivot:FindFirstChildOfClass("Weld")
	if hw then
		hw.Name = "HaloWeld"
	end
	pivot:SetAttribute("Spin", o.rps * math.pi * 2)
	pivot:SetAttribute("Flicker", false)
	pivot:SetAttribute("BaseT", 1)
	CollectionService:AddTag(pivot, "EggHalo")
	local count = math.min(o.n, budget - 1)
	local R = p.Size.X / 2 + 0.7
	for i = 1, count do
		local a = (i - 1) / count * math.pi * 2
		local c = detailPart("Orbite", Vector3.new(0.3, 0.3, 0.3), o.color, Enum.Material.Neon)
		weldTo(pivot, c, CFrame.new(math.cos(a) * R, 0.3 * math.sin(a * 2), math.sin(a) * R))
	end
	return count + 1
end

local function addParticles(p, pa)
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARK
	e.Color = ColorSequence.new(pa.color)
	e.Rate = pa.rate
	e.Lifetime = NumberRange.new(pa.life * 0.7, pa.life)
	e.Speed = NumberRange.new(pa.speed * 0.5, pa.speed)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, pa.size), NumberSequenceKeypoint.new(1, 0) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	e.LightEmission = 0.8
	e.Parent = p
end

function Builder.egg(tier, anchored)
	local look = Config.EggFx.Enabled and Config.eggLook(tier) or nil
	local c = look and look.light or Config.TIERS[tier].color
	local p = Instance.new("Part")
	p.Name = "Egg"
	p.Size = Vector3.new(2.4, 3.2, 2.4)
	if look then
		p.Color = look.color
		p.Material = Enum.Material[look.material]
	else
		p.Color = Color3.fromRGB(255, 244, 222):Lerp(c, 0.35)
		p.Material = Enum.Material.SmoothPlastic
	end
	p.Anchored = anchored ~= false
	p.CanCollide = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p:SetAttribute("Tier", tier) -- lot graphismes 4 : halo de rareté posé côté client (EggAura.client.lua, aucune lumière de plus)
	CollectionService:AddTag(p, "EggAura")
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
	local l = Instance.new("PointLight")
	l.Color = c
	l.Range = 7
	l.Brightness = look and look.brightness or 1.2
	l.Parent = p
	if dressEgg(p, tier) then
		m:Destroy() -- la sphère n'est plus visible : inutile de la garder
		l.Brightness = 1.2
	elseif look then
		local used = Builder.eggDetails(p, look)
		if look.halo and used < Config.EggFx.maxParts then
			addHalo(p, look.halo)
			used += 1
		end
		if look.orbit then
			used += addOrbit(p, look.orbit, Config.EggFx.maxParts - used)
		end
		if look.particles then
			addParticles(p, look.particles)
		end
		p:SetAttribute("EggParts", used)
		if look.glass then
			p.Transparency = look.glass
		end
	end
	if look and look.orbit and p:FindFirstChild("Skin") then
		addOrbit(p, look.orbit, Config.EggFx.maxParts) -- les effets restent dans le code, même avec le modèle Blender
	end
	if look and look.particles and p:FindFirstChild("Skin") then
		addParticles(p, look.particles)
	end
	return p
end

-- LOT TAILLE 2 (retour Studio : l'œuf porté, ~1,3 x le torse avec une grande bulle, masquait la vue) : œuf PORTÉ au-dessus de la tête. Coque de
-- Config.CARRY.egg.height (1,1 stud), modèle entier <= maxW x maxH ; AUCUNE PointLight, aucun détail procédural, halo, orbite ni particule (le client
-- pose un halo discret à partir de Rare : EggAura.carriedHalo). Attributs Tier et Carried ; tag EggAura. Non ancrée (soudée au joueur par l'appelant).
function Builder.carryEgg(tier)
	local E = Config.CARRY.egg
	local look = Config.EggFx.Enabled and Config.eggLook(tier) or nil
	local c = Config.TIERS[tier].color
	local p = Instance.new("Part")
	p.Name = "Egg"
	p.Size = Vector3.new(E.height * 0.75, E.height, E.height * 0.75)
	if look then
		p.Color = look.color
		p.Material = Enum.Material[look.material]
	else
		p.Color = Color3.fromRGB(255, 244, 222):Lerp(c, 0.35)
		p.Material = Enum.Material.SmoothPlastic
	end
	p.Anchored = false
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.Massless = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p:SetAttribute("Tier", tier)
	p:SetAttribute("Carried", true)
	CollectionService:AddTag(p, "EggAura")
	local m = Instance.new("SpecialMesh")
	m.MeshType = Enum.MeshType.Sphere
	m.Parent = p
	if dressEgg(p, tier, { height = E.height, maxSize = { w = E.maxW, h = E.maxH } }) then
		m:Destroy()
	elseif look and look.glass then
		p.Transparency = look.glass
	end
	return p
end

---------------------------------------------------------------- Pet (modèle 3D en Parts)
-- Retourne (modèle, hauteur de levage). Le modèle regarde vers -Z.
-- Habille un pet avec le modèle Blender de Config.Assets.pets si disponible (même contrat que le pet procédural : Model, PrimaryPart, hauteur de
-- levage). Retourne (modèle, levage, hauteur d'étiquette) ou nil : l'appelant garde alors le pet procédural. Ne lève jamais d'erreur.
local function customPet(petIdx, size)
	local clone = eggAssets and eggAssets.clonePet and eggAssets.clonePet(petIdx)
	if not clone then
		return nil
	end
	local ok, lift, labelY = pcall(function()
		if not clone:IsA("Model") then
			error("pas un Model")
		end
		local height = Config.petWorldHeight(Config.PETS[petIdx].tier, size.scale, petIdx) -- lot B : plafond de hauteur de l'espèce ; RETOURS STUDIO 4 : hauteur du monde (x 0,75)
		-- LOT TAILLE (cause racine) : pivot remis sur les axes du monde et orientation corrigée AVANT toute mesure ; hauteur mesurée sur la boîte
		-- ALIGNÉE SUR LE MONDE (Assets.worldBox), jamais dans le repère d'une pièce tournée par l'import (profondeur prise pour la hauteur)
		if not AssetsMod.alignPivot(clone) then
			error("pivot")
		end
		local pitch, yaw, roll = AssetsMod.petOrientation(Config.petOrient, petIdx)
		if pitch ~= 0 or yaw ~= 0 or roll ~= 0 then
			local c0 = clone:GetPivot()
			clone:PivotTo(c0 * CFrame.Angles(pitch, yaw, roll):Inverse()) -- redresse le modèle : museau vers -Z
			AssetsMod.alignPivot(clone)
		end
		local fitted, why = AssetsMod.fitHeight(clone, height, AssetsMod.worldBox) -- mesure, mise à l'échelle sur la hauteur cible, vérification ±10 % (sinon pet procédural)
		if not fitted then
			error(why)
		end
		-- garde-fou (audit modèles) : un modèle plat ou couché a la bonne hauteur mais une emprise géante ; emprise <= min(3 h, 2 x plafond) ; hauteur <= plafond ABSOLU
		local okG, whyG = AssetsMod.clampModel(clone, AssetsMod.petLimits(height, Config.petWorldCap(petIdx)), AssetsMod.worldBox)
		if not okG then
			error(whyG)
		end
		local parts = {}
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				parts[#parts + 1] = d
			end
		end
		if #parts == 0 then
			error("aucune part")
		end
		-- VAGUE 1 : orientation et pivot NORMALISÉS (avant : repère de la première pièce venue, pet couché ou « qui regarde le sol » si cette
		-- pièce portait la rotation de l'import, posé à height / 2 en supposant un pivot au centre). Repère du pivot = axes du monde (modèle
		-- livré face -Z, debout), corrigé par Config.petOrient[espèce] pour les exceptions ; pivot au BAS de la boîte englobante : l'appelant
		-- pose donc le pet au contact du socle (levage 0).
		-- (lot taille : pivot aligné et orientation corrigée plus haut, avant la mesure)
		local box, ext = clone:GetBoundingBox()
		local bottom = CFrame.new(box.Position.X, box.Position.Y - ext.Y / 2, box.Position.Z)
		local info = {}
		for i, d in ipairs(parts) do
			info[i] = { name = d.Name, volume = d.Size.X * d.Size.Y * d.Size.Z }
		end
		local prim = parts[AssetsMod.primaryIndex(info)] -- plus grosse pièce hors yeux / nez : porte l'étiquette et le pivot
		clone.PrimaryPart = prim
		prim.PivotOffset = prim.CFrame:ToObjectSpace(bottom)
		clone:SetAttribute("PivotBase", true)
		clone:SetAttribute("Height", ext.Y)
		clone.Name = "Pet"
		return 0, (box.Position.Y + ext.Y / 2 - prim.Position.Y) + 1.2
	end)
	if not ok then
		pcall(function()
			clone:Destroy()
		end)
		return nil
	end
	return clone, lift, labelY
end

-- Idée 2 : forme 2 (f = 2) = même modèle, agrandi de Config.EVOLUTION.visualScale, avec un anneau lumineux (tag EggHalo : tourné par le client).
-- Aucune nouvelle ressource ; 1 Part de plus. Retourne (lift, labelY) mis à l'échelle. Sans effet pour la forme 1.
local function evolveLook(model, f, lift, labelY, petIdx, size)
	local evo = Config.EVOLUTION
	if f ~= 2 or not evo or not model.PrimaryPart then
		return lift, labelY
	end
	local k = (petIdx and size) and Config.petEvolvedScale(petIdx, size.scale) or (evo.visualScale or 1) -- lot B : jamais au-dessus du plafond de l'espèce
	pcall(function()
		model:ScaleTo(model:GetScale() * k)
	end)
	if petIdx then -- forme agrandie (Blender ET procédural, lot taille) : emprise et hauteur revérifiées sous le plafond de l'espèce, boîte alignée sur le monde
		local cap = Config.petWorldCap(petIdx)
		local okG, f = AssetsMod.clampModel(model, AssetsMod.petLimits(cap, cap), AssetsMod.worldBox)
		if okG and type(f) == "number" then
			k = k * f
		end
	end
	local ext = model:GetExtentsSize()
	addHalo(model.PrimaryPart, { color = evo.haloColor, transparency = evo.haloTransparency or 0.45, shape = "ring", scale = math.max(ext.X, ext.Z) / 3.2 * 1.15, spin = evo.haloSpin or 0 })
	model:SetAttribute("Form", 2)
	return lift * k, labelY * k
end

-- Particules de mutation (pet procédural ET modèle Blender) : étincelles de la couleur de la mutation, arc-en-ciel en dégradé.
local function mutationParticles(parent, mut, R)
	if not (mut.color or mut.rainbow) or not parent then
		return
	end
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARK
	e.Rate = 8
	e.Lifetime = NumberRange.new(1, 2)
	e.Speed = NumberRange.new(1, 3)
	e.SpreadAngle = Vector2.new(180, 180)
	e.LightEmission = 1
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5 * R), NumberSequenceKeypoint.new(1, 0) })
	if mut.rainbow then
		e.Color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 60, 60)),
			ColorSequenceKeypoint.new(0.33, Color3.fromRGB(255, 240, 60)),
			ColorSequenceKeypoint.new(0.66, Color3.fromRGB(60, 255, 120)),
			ColorSequenceKeypoint.new(1, Color3.fromRGB(80, 120, 255)),
		})
	else
		e.Color = ColorSequence.new(mut.color)
	end
	e.Parent = parent
end

-- VAGUE 1 : la mutation (Doré, Néon, Arc-en-ciel...) s'applique AUSSI aux modèles Blender (avant : retour avant la teinte, « le mouton doré n'est
-- pas doré »). Teinte des pièces du corps choisies par Assets.mutationTargets (ni yeux, nez, bec, dents, sabots, ni accents sombres), reflet
-- léger, particules sur la pièce principale. Aucune Part ajoutée. Retourne le nombre de pièces teintées.
function Builder.mutateModel(model, mut)
	if not (mut and (mut.color or mut.rainbow)) then
		return 0
	end
	local n = 0
	pcall(function()
		local parts, info = {}, {}
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				parts[#parts + 1] = d
				info[#info + 1] = { name = d.Name, color = d.Color }
			end
		end
		local col = mut.color or Color3.fromRGB(255, 120, 220)
		for _, i in ipairs(AssetsMod.mutationTargets(info)) do
			parts[i].Color = col
			parts[i].Reflectance = 0.15
			n = n + 1
		end
		mutationParticles(model.PrimaryPart, mut, 1)
		model:SetAttribute("Mutated", n)
	end)
	return n
end

-- LOT TAILLE : hauteur RÉELLE à l'écran (boîte alignée sur le monde), posée en attribut « WorldHeight » (diagnostic Studio : Explorer > attributs).
-- LOT TAILLE 2 : aussi « WorldSpan » (plus grande arête horizontale, largeur / profondeur) pour les pets plats.
local function stampHeight(model)
	pcall(function()
		local x, y, z = AssetsMod.worldBox(model)
		if type(y) == "number" then
			model:SetAttribute("WorldHeight", math.floor(y * 100 + 0.5) / 100)
		end
		if type(x) == "number" and type(z) == "number" then
			model:SetAttribute("WorldSpan", math.floor(math.max(x, z) * 100 + 0.5) / 100)
		end
		if model:GetAttribute("SizeCtx") == nil then
			model:SetAttribute("SizeCtx", "base") -- contexte d'échelle (Config.petCeiling) ; Builder.follower le remplace par « follower »
		end
	end)
end

function Builder.pet(petIdx, sizeIdx, mutIdx, form)
	local def = Config.PETS[petIdx]
	local size = Config.SIZES[sizeIdx]
	local mut = Config.MUTS[mutIdx]
	local custom, customLift, customLabel = customPet(petIdx, size)
	if custom then
		custom:SetAttribute("PetName", def.name) -- lot taille 2 : nom lisible pour le diagnostic Studio (DebugTaille)
		custom:SetAttribute("Tier", def.tier)
		-- lot 20 : espèce pour la famille d'animation (PetAnimWorld : déplacement Run / Fly / Swim, gigues d'Idle) ; nom du modèle v2, sinon nom français
		local B = Config.BESTIARY
		custom:SetAttribute("Species", (type(B) == "table" and type(B.MODEL_V2) == "table" and B.MODEL_V2[petIdx]) or def.name)
		Builder.mutateModel(custom, mut)
		customLift, customLabel = evolveLook(custom, form, customLift, customLabel, petIdx, size) -- idée 2 : forme 2
		stampHeight(custom)
		return custom, customLift, customLabel
	end
	-- lot B : échelle du pet procédural = rapport des hauteurs cibles (taille / Normal) de Config.petTargetHeight : mêmes proportions et même plafond
	-- par espèce que les modèles Blender (avant : min(scale, 1,6), Géant et Colossal presque identiques)
	local R = 0.9 * Config.PET_CEILING.worldK * (Config.petTargetHeight(def.tier, size.scale, petIdx) / Config.petTargetHeight(def.tier, 1, petIdx)) * math.min(math.max(def.scale or 1, 0.7), 1.3) -- pet procédural : même échelle réduite que les modèles Blender ; lot 11 : taille propre de l'espèce (def.scale, 1 par défaut)
	local model = Instance.new("Model")
	model.Name = "Pet"

	local bodyColor = def.color
	local bodyMat = Enum.Material.SmoothPlastic
	if mut.color then
		bodyColor = mut.color
		bodyMat = Enum.Material.Neon
	elseif mut.rainbow then
		bodyColor = Color3.fromRGB(255, 120, 220)
		bodyMat = Enum.Material.Neon
	end

	-- mobs étape 4 : blocs lisses à couleur plate, une pièce par membre, AUCUNE sphère (yeux, paupières, reflets, joues compris : petits blocs plats)
	local body = part({ Name = "Body", CanCollide = false, Size = Vector3.new(2 * R, 1.8 * R, 1.9 * R), CFrame = CFrame.new(0, 0, 0), Color = bodyColor, Material = bodyMat }, model)
	model.PrimaryPart = body
	local dark = Color3.fromRGB(25, 25, 30)

	local function addBlock(name, off, sz, col, rotZ, mat)
		return part({ Name = name, CanCollide = false, Size = sz, CFrame = CFrame.new(off) * CFrame.Angles(0, 0, rotZ or 0), Color = col, Material = mat or Enum.Material.SmoothPlastic }, model)
	end
	local function addCube(name, off, sz, col, mat) -- ancien « addBall » : même place, même taille, en bloc
		return addBlock(name, off, Vector3.new(sz, sz, sz), col, 0, mat)
	end

	-- yeux (face avant du corps en z = -0,95 R)
	addBlock("EyeL", Vector3.new(-0.42 * R, 0.25 * R, -0.99 * R), Vector3.new(0.3 * R, 0.36 * R, 0.08 * R), dark)
	addBlock("EyeR", Vector3.new(0.42 * R, 0.25 * R, -0.99 * R), Vector3.new(0.3 * R, 0.36 * R, 0.08 * R), dark)

	-- paupières (invisibles, le client les affiche à chaque clignement) et bouche (animée côté client)
	for _, side in ipairs({ { "LidL", -0.42 }, { "LidR", 0.42 } }) do
		local lid = addBlock(side[1], Vector3.new(side[2] * R, 0.25 * R, -1.0 * R), Vector3.new(0.36 * R, 0.42 * R, 0.08 * R), bodyColor)
		lid.Transparency = 1
	end
	addBlock("Mouth", Vector3.new(0, -0.18 * R, -0.97 * R), Vector3.new(0.34 * R, 0.06 * R, 0.06 * R), dark)

	-- reflets dans les yeux, joues et pieds
	addBlock("ShineL", Vector3.new(-0.46 * R, 0.34 * R, -1.04 * R), Vector3.new(0.1 * R, 0.1 * R, 0.03 * R), Color3.new(1, 1, 1))
	addBlock("ShineR", Vector3.new(0.38 * R, 0.34 * R, -1.04 * R), Vector3.new(0.1 * R, 0.1 * R, 0.03 * R), Color3.new(1, 1, 1))
	if not Config.tierAtLeast(def.tier, "announce") then -- joues roses jusqu'à Épique
		addBlock("CheekL", Vector3.new(-0.72 * R, -0.05 * R, -0.97 * R), Vector3.new(0.24 * R, 0.14 * R, 0.06 * R), Color3.fromRGB(255, 150, 170))
		addBlock("CheekR", Vector3.new(0.72 * R, -0.05 * R, -0.97 * R), Vector3.new(0.24 * R, 0.14 * R, 0.06 * R), Color3.fromRGB(255, 150, 170))
	end
	if def.extra ~= "tentacles" then
		local footCol = bodyColor:Lerp(Color3.new(0, 0, 0), 0.25)
		addBlock("FootL", Vector3.new(-0.45 * R, -1.0 * R, -0.15 * R), Vector3.new(0.55 * R, 0.3 * R, 0.6 * R), footCol)
		addBlock("FootR", Vector3.new(0.45 * R, -1.0 * R, -0.15 * R), Vector3.new(0.55 * R, 0.3 * R, 0.6 * R), footCol)
	end

	-- oreilles
	local ears = def.ears
	if ears == "round" then
		addBlock("EarL", Vector3.new(-0.62 * R, 1.1 * R, -0.05 * R), Vector3.new(0.55 * R, 0.55 * R, 0.3 * R), bodyColor)
		addBlock("EarR", Vector3.new(0.62 * R, 1.1 * R, -0.05 * R), Vector3.new(0.55 * R, 0.55 * R, 0.3 * R), bodyColor)
	elseif ears == "long" then
		addBlock("EarL", Vector3.new(-0.4 * R, 1.5 * R, 0), Vector3.new(0.36 * R, 1.3 * R, 0.3 * R), bodyColor, 0.15)
		addBlock("EarR", Vector3.new(0.4 * R, 1.5 * R, 0), Vector3.new(0.36 * R, 1.3 * R, 0.3 * R), bodyColor, -0.15)
	elseif ears == "point" then
		addBlock("EarL", Vector3.new(-0.6 * R, 1.05 * R, 0), Vector3.new(0.4 * R, 0.8 * R, 0.3 * R), bodyColor, 0.5)
		addBlock("EarR", Vector3.new(0.6 * R, 1.05 * R, 0), Vector3.new(0.4 * R, 0.8 * R, 0.3 * R), bodyColor, -0.5)
	elseif ears == "floppy" then
		addBlock("EarL", Vector3.new(-1.0 * R, 0.35 * R, 0), Vector3.new(0.35 * R, 0.9 * R, 0.5 * R), Color3.fromRGB(110, 70, 40), 0.2)
		addBlock("EarR", Vector3.new(1.0 * R, 0.35 * R, 0), Vector3.new(0.35 * R, 0.9 * R, 0.5 * R), Color3.fromRGB(110, 70, 40), -0.2)
	end

	-- extras : `extra` puis `extra2` (lot 11 : second extra optionnel, accent = couleur secondaire de l'espèce, glow = accent lumineux)
	local lift = R
	local accent = def.accent or bodyColor:Lerp(Color3.new(0, 0, 0), 0.35)
	local accentMat = def.glow and Enum.Material.Neon or Enum.Material.SmoothPlastic
	local function applyExtra(extra)
		if extra == "beak" then
			addBlock("Beak", Vector3.new(0, -0.05 * R, -1.1 * R), Vector3.new(0.5 * R, 0.3 * R, 0.5 * R), Color3.fromRGB(255, 150, 30))
		elseif extra == "tail" then
			addBlock("Tail", Vector3.new(0, -0.1 * R, 1.15 * R), Vector3.new(0.45 * R, 0.45 * R, 0.55 * R), bodyColor)
		elseif extra == "mane" then -- crinière : plaque derrière la tête, plus large que le corps
			addBlock("Mane", Vector3.new(0, 0.1 * R, 0.55 * R), Vector3.new(2.5 * R, 2.3 * R, 0.6 * R), def.accent or Color3.fromRGB(150, 90, 30))
			body.Size = Vector3.new(1.9 * R, 1.7 * R, 1.9 * R) -- profondeur inchangée : le visage reste collé au corps
		elseif extra == "horn" then
			addBlock("Horn", Vector3.new(0, 1.2 * R, -0.45 * R), Vector3.new(0.25 * R, 0.9 * R, 0.25 * R), def.accent or Color3.fromRGB(255, 215, 90), 0, def.accent and accentMat or Enum.Material.Neon)
		elseif extra == "wings" then
			local wingCol = def.accent or bodyColor:Lerp(Color3.new(0, 0, 0), 0.25)
			addBlock("WingL", Vector3.new(-1.1 * R, 0.35 * R, 0.3 * R), Vector3.new(0.15 * R, 1.1 * R, 1.3 * R), wingCol, 0.6)
			addBlock("WingR", Vector3.new(1.1 * R, 0.35 * R, 0.3 * R), Vector3.new(0.15 * R, 1.1 * R, 1.3 * R), wingCol, -0.6)
			if not def.accent then
				addBlock("Horn", Vector3.new(0, 1.05 * R, -0.5 * R), Vector3.new(0.22 * R, 0.6 * R, 0.22 * R), Color3.fromRGB(255, 240, 200))
			end
		elseif extra == "tentacles" then
			for i, o in ipairs({ { -0.5, -0.5 }, { 0.5, -0.5 }, { -0.5, 0.5 }, { 0.5, 0.5 } }) do
				addBlock("Tent" .. i, Vector3.new(o[1] * R, -1.25 * R, o[2] * R), Vector3.new(0.3 * R, 1.1 * R, 0.3 * R), bodyColor)
			end
			lift = 1.8 * R
		elseif extra == "antenna" then
			addBlock("Ant", Vector3.new(0, 1.3 * R, 0), Vector3.new(0.12 * R, 0.8 * R, 0.12 * R), bodyColor)
			addCube("AntTip", Vector3.new(0, 1.8 * R, 0), 0.3 * R, Color3.fromRGB(255, 80, 200), Enum.Material.Neon)
		elseif extra == "shell" then -- carapace (tortue, escargot, coccinelle) : bloc sur le dos
			addBlock("Shell", Vector3.new(0, 0.55 * R, 0.45 * R), Vector3.new(1.6 * R, 0.9 * R, 1.4 * R), accent)
		elseif extra == "wings2" then -- deux paires d'ailes (phénix, oiseau-tonnerre, séraphin)
			local wingCol = def.accent or bodyColor:Lerp(Color3.new(0, 0, 0), 0.25)
			addBlock("WingL", Vector3.new(-1.1 * R, 0.5 * R, 0.3 * R), Vector3.new(0.15 * R, 1.1 * R, 1.3 * R), wingCol, 0.6, accentMat)
			addBlock("WingR", Vector3.new(1.1 * R, 0.5 * R, 0.3 * R), Vector3.new(0.15 * R, 1.1 * R, 1.3 * R), wingCol, -0.6, accentMat)
			addBlock("WingL2", Vector3.new(-1.0 * R, -0.2 * R, 0.5 * R), Vector3.new(0.12 * R, 0.8 * R, 1.0 * R), wingCol, 0.9, accentMat)
			addBlock("WingR2", Vector3.new(1.0 * R, -0.2 * R, 0.5 * R), Vector3.new(0.12 * R, 0.8 * R, 1.0 * R), wingCol, -0.9, accentMat)
		elseif extra == "heads3" then -- trois têtes (hydre, chimère) : deux têtes latérales avec leurs yeux
			for i, sx in ipairs({ -1, 1 }) do
				addCube("Head" .. (i + 1), Vector3.new(sx * 0.95 * R, 0.55 * R, -0.2 * R), 0.8 * R, bodyColor)
				addBlock("HeadEye" .. (i + 1), Vector3.new(sx * 0.95 * R, 0.7 * R, -0.63 * R), Vector3.new(0.2 * R, 0.2 * R, 0.06 * R), dark)
			end
		elseif extra == "segments" then -- corps en segments (anguille, serpent, léviathan, dragon céleste, queues multiples)
			for i, sz in ipairs({ 0.8, 0.6, 0.45 }) do
				addCube("Seg" .. i, Vector3.new(0, (-0.15 - 0.05 * i) * R, (0.55 + 0.55 * i) * R), sz * R, i == 2 and accent or bodyColor, i == 2 and accentMat or nil)
			end
		elseif extra == "crystals" then -- cristaux, piquants ou éclairs sur le dos
			for i, o in ipairs({ { -0.4, 1.0, 0.35, 0.25 }, { 0.4, 1.0, 0.35, -0.25 }, { 0, 1.1, 0.75, 0 } }) do
				addBlock("Crystal" .. i, Vector3.new(o[1] * R, o[2] * R, o[3] * R), Vector3.new(0.25 * R, 0.7 * R, 0.25 * R), accent, o[4], accentMat)
			end
		elseif extra == "chains" then -- chaînes pendantes (démon enchaîné)
			addBlock("ChainL", Vector3.new(-1.05 * R, -0.3 * R, 0), Vector3.new(0.14 * R, 1.0 * R, 0.14 * R), accent, 0.2, Enum.Material.Metal)
			addBlock("ChainR", Vector3.new(1.05 * R, -0.3 * R, 0), Vector3.new(0.14 * R, 1.0 * R, 0.14 * R), accent, -0.2, Enum.Material.Metal)
		elseif extra == "halo" then -- auréole / cercle lumineux au-dessus de la tête (volontairement détachée : aura)
			addBlock("PetHalo", Vector3.new(0, (ears == "long" and 2.0 or 1.55) * R, 0), Vector3.new(1.3 * R, 0.1 * R, 1.3 * R), accent, 0, Enum.Material.Neon)
		end
	end
	applyExtra(def.extra)
	if def.extra2 then
		applyExtra(def.extra2)
	end

	-- étincelles dorées discrètes : le pet « produit » des pièces
	local coin = Instance.new("ParticleEmitter")
	coin.Texture = SPARK
	coin.Color = ColorSequence.new(Color3.fromRGB(255, 220, 90))
	coin.Rate = 0.7
	coin.Lifetime = NumberRange.new(1.2, 1.8)
	coin.Speed = NumberRange.new(1, 2)
	coin.Acceleration = Vector3.new(0, 3, 0)
	coin.SpreadAngle = Vector2.new(60, 60)
	coin.LightEmission = 1
	coin.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.5), NumberSequenceKeypoint.new(1, 0) })
	coin.Parent = body

	-- mutation : particules
	mutationParticles(body, mut, R)

	-- étiquette
	model:SetAttribute("Height", lift)
	CollectionService:AddTag(model, "PetFace") -- visage animé côté client (clignement, regard, bouche)
	model:SetAttribute("Tier", def.tier) -- états des pets (capacité des raretés élevées)
	model:SetAttribute("PetName", def.name) -- lot taille 2 : diagnostic Studio (DebugTaille)
	-- LOT TAILLE : le pet procédural (corps + oreilles longues, antennes, auréole, tentacules : 2 à 3,8 R de haut) est MESURÉ et ramené sous le plafond
	-- absolu de sa rareté (Config.petHeightCap) : avant, aucune mesure (Colossal à grandes oreilles et échelle d'espèce 1,3 : jusqu'à ~7,5 studs).
	local labelY = 2.3 * R + 1.5
	local procCap = Config.petWorldCap(petIdx)
	local okC, fC = AssetsMod.clampModel(model, AssetsMod.petLimits(math.min(procCap, Config.petWorldHeight(def.tier, size.scale, petIdx)), procCap), AssetsMod.worldBox)
	if okC and type(fC) == "number" and fC < 1 then
		lift, labelY = lift * fC, labelY * fC
	end
	local evoLift, evoLabel = evolveLook(model, form, lift, labelY, petIdx, size) -- idée 2 : forme 2 (agrandie, anneau lumineux)
	model:SetAttribute("Height", evoLift)
	stampHeight(model)
	return model, evoLift, evoLabel
end

---------------------------------------------------------------- Gardien
-- Remplace l'apparence procédurale d'un gardien par un modèle Blender : le Body devient invisible (il porte l'étiquette et sert de repère),
-- les autres Parts procédurales sont détruites, le modèle est mis à l'échelle (hauteur en studs), posé au sol sous le Body et ancré.
-- Retourne true si remplacé ; sinon le gardien procédural est conservé. Ne lève jamais d'erreur.
local function fitGuard(model, clone, height)
	local ok = pcall(function()
		local body = model.PrimaryPart
		local fitted, why = AssetsMod.fitHeight(clone, height)
		if not fitted then
			error(why)
		end
		local okG, whyG = AssetsMod.clampModel(clone, { maxHeight = height * 1.1, maxSpan = height * 3 }) -- garde-fou : emprise d'un gardien <= 3 x sa hauteur
		if not okG then
			error(whyG)
		end
		local bbox, size2 = clone:GetBoundingBox()
		clone:PivotTo(body.CFrame * CFrame.new(0, -2.4 + size2.Y / 2, 0) * bbox:ToObjectSpace(clone:GetPivot()))
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
			end
		end
		for _, c in ipairs(model:GetChildren()) do
			if c:IsA("BasePart") and c ~= body then
				c:Destroy()
			end
		end
		body.Transparency = 1
		local label = body:FindFirstChild("Label")
		if label then
			label.StudsOffsetWorldSpace = Vector3.new(0, height + 1.2, 0)
		end
		clone.Name = "Blender"
		clone.Parent = model
	end)
	if not ok then
		pcall(function()
			clone:Destroy()
		end)
	end
	return ok
end

-- Pièce d'un modèle Blender par son nom de base : « Pics » et « Pics__C0C0C0 » (suffixe de couleur) désignent la même pièce.
local function findNamed(model, base)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and (d.Name == base or d.Name:match("^(.-)__%x%x%x%x%x%x$") == base or AssetsMod.baseName(d.Name) == base) then -- lot 19 : aussi `Nom__RRGGBB__cle`
			return d
		end
	end
	return nil
end

-- Pose un clone de modèle Blender centré en (x, z), posé sur le sol y0, mis à l'échelle pour que sa plus grande arête horizontale vaille `span`
-- (ou, sans span, pour que sa hauteur vaille `height`), ancré, sans collision. Retourne la table { model, center } ou nil (clone détruit).
local function setModel(clone, x, y0, z, span, height, parent, rotY)
	local ok = pcall(function()
		local _, size = clone:GetBoundingBox()
		if size.Y < 0.05 then
			error("hauteur nulle")
		end
		local longest = math.max(size.X, size.Z)
		if span and longest > 0.05 then
			clone:ScaleTo(clone:GetScale() * span / longest) -- RELATIVE : jamais d'échelle absolue
		elseif height then
			local fitted, why = AssetsMod.fitHeight(clone, height)
			if not fitted then
				error(why)
			end
		end
		local okG, whyG = AssetsMod.clampModel(clone, AssetsMod.placeLimits(height, span)) -- garde-fou : emprise et plafond absolu vérifiés après coup
		if not okG then
			error(whyG)
		end
		local bbox, size2 = clone:GetBoundingBox()
		clone:PivotTo(CFrame.new(x, y0 + size2.Y / 2, z) * CFrame.Angles(0, rotY or 0, 0) * bbox:ToObjectSpace(clone:GetPivot()))
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
		clone.Parent = parent
	end)
	if not ok then
		pcall(function()
			clone:Destroy()
		end)
		return false
	end
	return true
end

-- Habille les pièges du château (pics, lames, boulets) avec les modèles Blender (groupe `traps`). Les Parts procédurales restent les « pilotes » de la
-- logique (positions, couleurs) ; le modèle suit : Pics se lève/descend, Lame tourne autour de l'axe vertical du modèle, Boulet suit la sphère.
-- Un piège dont le modèle n'a pas la pièce animée attendue garde son apparence procédurale. Retourne le nombre de pièges habillés.
function Builder.dressTraps(assets)
	local n = 0
	pcall(function()
		local waited = 0
		while not builtCastle and waited < 30 do
			task.wait(0.25)
			waited = waited + 0.25
		end
		if not builtCastle then
			return
		end
		local parent = builtCastle.rooms[1] and builtCastle.rooms[1].door and builtCastle.rooms[1].door.Parent
		if not parent then
			return
		end
		for _, rec in ipairs(builtCastle.rooms) do
			for _, v in ipairs(rec.spikes) do
				local clone = assets.cloneModel("traps", "spikes")
				if clone then
					clone.Name = "TrapSpikes"
				end
				if clone and findNamed(clone, "Pics") and setModel(clone, v.wx, 0, v.wz, 6.4, nil, parent) then
					local pics = findNamed(clone, "Pics")
					v.vis = { part = pics, base = pics.CFrame, last = "" }
					v.tip.Transparency = 1
					n = n + 1
				elseif clone then
					clone:Destroy()
				end
			end
			for _, v in ipairs(rec.blades) do
				local clone = assets.cloneModel("traps", "blade")
				if clone then
					clone.Name = "TrapBlade"
				end
				if clone and findNamed(clone, "Lame") and setModel(clone, v.wx, 0, v.wz, v.arm.Size.X, nil, parent) then
					local lame = findNamed(clone, "Lame")
					v.vis = { part = lame, base = lame.CFrame, center = Vector3.new(v.wx, 0, v.wz) }
					v.arm.Transparency = 1
					n = n + 1
				elseif clone then
					clone:Destroy()
				end
			end
			for _, v in ipairs(rec.balls) do
				local clone = assets.cloneModel("traps", "ball")
				if clone then
					clone.Name = "TrapBall"
				end
				local d = v.part.Size.X
				if clone and setModel(clone, v.part.Position.X, -10, v.wz, d, nil, parent) then
					v.vis = { model = clone, d = d }
					v.part.Transparency = 1
					n = n + 1
				elseif clone then
					clone:Destroy()
				end
			end
		end
	end)
	return n
end

-- Habille le château (murs, tours, herses, coffre, torches, drapeaux, bâtiment en fond) avec les modèles Blender (groupes `castle` et `props`), dans un
-- budget de Parts (Config.Assets.castleBudgetParts, pire cas = plafond de Parts de chaque modèle). Les Parts procédurales gardent la collision et la logique
-- (murs, portes, coffre) et deviennent invisibles seulement si leur modèle a été posé. Herse (porte) et Couvercle (coffre) sont animées par le code.
-- Retourne le nombre de modèles posés.
function Builder.dressCastle(assets)
	local n, spent = 0, 0
	pcall(function()
		local waited = 0
		while not builtCastle and waited < 30 do
			task.wait(0.25)
			waited = waited + 0.25
		end
		local w = builtCastle
		local parent = w and w.rooms[1] and w.rooms[1].door and w.rooms[1].door.Parent
		if not parent then
			return
		end
		local function put(group, key, x, y0, z, span, height, rotY, name)
			local cost = Config.Assets.modelsMaxParts[group .. "." .. key] or 60
			if spent + cost > Config.Assets.castleBudgetParts then
				return nil
			end
			local clone = assets.cloneModel(group, key)
			if not clone then
				return nil
			end
			clone.Name = name
			if setModel(clone, x, y0, z, span, height, parent, rotY) then
				spent = spent + cost
				n = n + 1
				return clone
			end
			return nil
		end
		local W, L = Castle.ROOM_WIDTH, Castle.ROOM_LENGTH
		-- murs : deux segments de L/2 par côté et par salle (les murs procéduraux restent les colliders)
		for r = 1, Castle.ROOMS do
			local placed = 0
			for _, sx in ipairs({ -1, 1 }) do
				for k = 0, 1 do
					local x, z = Castle.toWorld(r, sx * (W / 2 + 1), L / 4 + k * L / 2)
					if put("castle", "wall", x, 0, z, L / 2, nil, math.pi / 2, "CastleWallModel") then
						placed = placed + 1
					end
				end
			end
			if placed == 4 then
				local _, roomZ = Castle.toWorld(r, 0, L / 2)
				for _, c in ipairs(parent:GetChildren()) do
					if c.Name == "CastleWall" and c:IsA("BasePart") and math.abs(c.Position.Z - roomZ) < 1 then
						c.Transparency = 1
					end
				end
			end
		end
		-- tours de chaque côté de l'entrée
		local ex, ez = Castle.toWorld(1, 0, -6)
		for _, sx in ipairs({ -13, 13 }) do
			put("castle", "tower", ex + sx, 0, ez, nil, Config.Assets.targetHeights.tower, 0, "CastleTowerModel")
		end
		-- herses : la pièce Herse monte quand la porte s'ouvre (le pilote procédural garde la collision)
		for _, rec in ipairs(w.rooms) do
			local door = put("castle", "door", rec.doorX, 0, rec.doorZ, W, nil, 0, "CastleDoorModel")
			local herse = door and findNamed(door, "Herse")
			if herse then
				rec.vis = { part = herse, base = herse.CFrame, last = "" }
				rec.door.Transparency = 1
			elseif door then
				door:Destroy()
				n = n - 1
			end
		end
		-- coffre : le Couvercle s'ouvre quand le trésor est pris (Builder.openChest)
		if w.chest then
			local chest = put("props", "chest", w.chest.Position.X, 0, w.chest.Position.Z, nil, Config.Assets.targetHeights.chest, 0, "CastleChestModel")
			local lid = chest and findNamed(chest, "Couvercle")
			if lid then
				w.chestVis = { part = lid, base = lid.CFrame }
				w.chest.Transparency = 1
				local old = parent:FindFirstChild("CastleChestLid")
				if old then
					old.Transparency = 1
				end
			elseif chest then
				chest:Destroy()
				n = n - 1
			end
		end
		-- torches (la lumière du pilote reste) et drapeaux sur le portail
		for _, c in ipairs(parent:GetChildren()) do
			if c.Name == "CastleTorch" and c:IsA("BasePart") and put("props", "torch", c.Position.X, 4.4, c.Position.Z, nil, 3, 0, "CastleTorchModel") then
				c.Transparency = 1
			end
		end
		for _, sx in ipairs({ -8, 8 }) do
			put("props", "flag", ex + sx, 18.5, ez, nil, 7, 0, "CastleFlagModel")
		end
		-- bâtiment du château en fond, derrière la dernière salle
		local bx, bz = Castle.toWorld(Castle.ROOMS, 0, L + 45)
		put("props", "castle", bx, 0, bz, nil, 46, math.pi, "CastleBackdrop")
	end)
	return n
end

-- VAGUE 1 : contrôle serveur de sécurité après la pose : toute étiquette (BillboardGui), tout drapeau ou panneau de l'arène,
-- des territoires et du décor dont la hauteur MONDIALE est sous le sol local + 1 est relevé au-dessus du sol (MapGeo.raiseAbove, pur et testé).
-- Étiquette : adornee.Position.Y + StudsOffsetWorldSpace.Y ; pièce : haut de la pièce. Retourne le nombre de corrections (journalisées).
Builder.SAFETY_NAMES = { ArenaSign = true, ArenaBoard = true, Sign = true, Flag = true, DifficultySign = true, DifficultyBoard = true, KeepFlag = true, DecorFlag = true }
function Builder.groundSafety(root)
	local fixed = 0
	pcall(function()
		local G = MapGeoMod.new(Config)
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("BillboardGui") then
				local a = d.Adornee or d.Parent
				if a and a:IsA("BasePart") then
					local off = d.StudsOffsetWorldSpace
					local y = a.Position.Y + off.Y
					local ny, dy = MapGeoMod.raiseAbove(y, G.groundY(a.Position.X, a.Position.Z), 1)
					if dy > 0 then
						d.StudsOffsetWorldSpace = Vector3.new(off.X, ny - a.Position.Y, off.Z)
						fixed = fixed + 1
					end
				end
			elseif d:IsA("BasePart") and Builder.SAFETY_NAMES[d.Name] then
				local top = d.Position.Y + d.Size.Y / 2
				local gy = G.groundY(d.Position.X, d.Position.Z)
				local _, dy = MapGeoMod.raiseAbove(top, gy, 1)
				if dy > 0 then
					d.CFrame = d.CFrame + Vector3.new(0, dy, 0)
					fixed = fixed + 1
				end
			end
		end
	end)
	if fixed > 0 then
		DebugLog.print("[Builder] contrôle du sol : " .. fixed .. " étiquette(s) / panneau(x) relevé(s) au-dessus du sol")
	end
	return fixed
end

-- Habille l'arène : place pavée sous le monument (ground.plaza), bancs et lampadaires autour, moulin (pales animées) et enclos dans le domaine 1.
-- Budget `arenaBudgetParts` (pire cas) ; chaque modèle est facultatif (repli : rien n'est posé, la carte reste procédurale). Retourne le nombre posé.
local millVis = nil
function Builder.dressArena(assets)
	local n, spent = 0, 0
	pcall(function()
		local world = workspace:FindFirstChild("World")
		local waited = 0
		while not world and waited < 30 do
			task.wait(0.25)
			waited = waited + 0.25
			world = workspace:FindFirstChild("World")
		end
		if not world then
			return
		end
		local folder = Instance.new("Folder")
		folder.Name = "BlenderArena"
		folder.Parent = world
		local function put(group, key, x, y0, z, span, height, rotY, name)
			local cost = Config.Assets.modelsMaxParts[group .. "." .. key] or 60
			if spent + cost > Config.Assets.arenaBudgetParts then
				return nil
			end
			local clone = assets.cloneModel(group, key)
			if not clone then
				return nil
			end
			clone.Name = name
			if setModel(clone, x, y0, z, span, height, folder, rotY) then
				spent = spent + cost
				n = n + 1
				return clone
			end
			return nil
		end
		-- REFONTE V3 : plus de dallage Blender sous le Grand Œuf (un seul langage de sol) ni de bancs et lampadaires sur la place (elle reste dégagée)
		local cx, cz = Config.rivalCenter(1)
		local mill = put("props", "mill", cx - 24, Config.rivalHeight(1), cz + 22, nil, Config.Assets.targetHeights.mill, math.pi / 6, "ArenaMill")
		if mill then
			local p1, p2 = findNamed(mill, "Pales"), findNamed(mill, "Pales2")
			if p1 and mill:GetAttribute("ModelV2") == true then -- lot 19 : nouveau moulin, TOUTES les pièces « Pales » tournent ensemble autour du moyeu
				millVis = Builder.millHub(mill, p1)
			elseif p1 then
				millVis = { p1 = p1, b1 = p1.CFrame, p2 = p2, b2 = p2 and p2.CFrame }
			end
		end
		put("props", "pen", cx + 30, Config.rivalHeight(1), cz + 4, 16, nil, 0, "ArenaPen")
		Builder.groundSafety(world)
	end)
	return n
end

-- Fait tourner les pales du moulin (appelé 10 fois par seconde ; tournent en sens contraires autour de leur axe avant).
function Builder.animProps(t)
	local m = millVis
	if m and m.hub then -- lot 19 : rotation de toutes les pales autour de l'axe du moyeu (Builder.millHub)
		local rot = m.hub * CFrame.Angles(0, 0, t * 0.5) * m.hubInv
		for i, p in ipairs(m.blades) do
			if p.Parent then
				p.CFrame = rot * m.rest[i]
			end
		end
		return
	end
	if m and m.p1.Parent then
		m.p1.CFrame = m.b1 * CFrame.Angles(0, 0, t * 0.5)
		if m.p2 then
			m.p2.CFrame = m.b2 * CFrame.Angles(0, 0, -t * 0.35)
		end
	end
end

-- Lot 19 : vantail du NOUVEAU portillon (props.fence_gate v2) : la pièce `Porte` reçoit la balise « FenceGate » et sa charnière (attribut HingeCF : point
-- x = gateHingeX unités du modèle, à l'échelle, axe vertical du modèle) ; le CLIENT l'ouvre à l'approche du joueur (Animations.client), le serveur ne bouge rien.
function Builder.tagGate(clone)
	if not (clone and clone:GetAttribute("ModelV2") == true) then
		return false
	end
	local door = findNamed(clone, "Porte")
	if not door then
		return false
	end
	local s = 1
	pcall(function()
		s = clone:GetScale()
	end)
	local hinge = clone:GetPivot() * CFrame.new((Config.LOT19 and Config.LOT19.gateHingeX or -1.8) * s, 0, 0)
	door:SetAttribute("HingeCF", hinge)
	door:SetAttribute("RestCF", hinge:ToObjectSpace(door.CFrame))
	CollectionService:AddTag(door, "FenceGate")
	return true
end

-- Lot 19 : repère du moyeu du NOUVEAU moulin (props.mill v2). Pivot du modèle = origine Blender (pied de la tour) ; moyeu à millHubY unités du modèle
-- au-dessus (mis à l'échelle par GetScale), dans le plan des pales (profondeur de la première pièce « Pales ») ; axe = Z local du modèle (façade -Z).
-- Retourne { hub, hubInv, blades, rest } ou nil (pales non trouvées : le moulin reste immobile). Pur Roblox, testé avec le runtime factice.
function Builder.millHub(mill, p1)
	local ok, res = pcall(function()
		local blades, rest = {}, {}
		for _, d in ipairs(mill:GetDescendants()) do
			if d:IsA("BasePart") and AssetsMod.baseName(d.Name) == "Pales" then
				blades[#blades + 1] = d
				rest[#rest + 1] = d.CFrame
			end
		end
		if #blades == 0 then
			return nil
		end
		local pivot = mill:GetPivot()
		local s = 1
		pcall(function()
			s = mill:GetScale()
		end)
		local localZ = pivot:PointToObjectSpace(p1.Position).Z
		local hub = pivot * CFrame.new(0, (Config.LOT19 and Config.LOT19.millHubY or 11) * s, localZ)
		return { hub = hub, hubInv = hub:Inverse(), blades = blades, rest = rest }
	end)
	return ok and res or nil
end

-- Lot 19 : publie une copie légère (Builder.lightPetCopy) de chaque modèle chargé d'un groupe (mobs de combat, effets d'éclosion) dans
-- ReplicatedStorage[folderName] (nom = clé) pour les clients ; plafond de Parts `maxParts`. Retourne (publiés, refusés). Ne lève jamais d'erreur.
function Builder.exportGroup(assets, group, folderName, maxParts)
	local n, refused = 0, 0
	pcall(function()
		local RS = game:GetService("ReplicatedStorage")
		local folder = RS:FindFirstChild(folderName) or Instance.new("Folder")
		folder.Name = folderName
		local list = Config.Assets.models[group] or {}
		local keys = {}
		for k in pairs(list) do
			keys[#keys + 1] = k
		end
		table.sort(keys)
		for _, key in ipairs(keys) do
			local okC, clone = pcall(function()
				return assets.cloneModel and assets.cloneModel(group, key)
			end)
			if not okC then
				clone = nil
				refused = refused + 1
			end
			if clone then
				local ok = clone:IsA("Model") and Builder.lightPetCopy(clone, maxParts)
				if ok then
					local old = folder:FindFirstChild(key)
					if old then
						old:Destroy()
					end
					clone.Name = key
					clone.Parent = folder
					n = n + 1
				else
					refused = refused + 1
					pcall(function()
						clone:Destroy()
					end)
				end
			end
		end
		folder.Parent = RS
	end)
	return n, refused
end

-- Dallage du sol (ground.path : chemins du Grand Nid vers les domaines ; ground.grass : pelouses autour de chaque base). Le coût d'une tuile est
-- MESURÉ (nombre réel de Parts du modèle chargé, Assets.status) et le placement s'arrête dès que `groundBudgetParts` serait dépassé ou que
-- `groundMaxTiles` est atteint. Retourne (tuiles posées, Parts utilisées). Sans modèle : rien (sol procédural conservé).
function Builder.dressGround(assets)
	local tiles, used = 0, 0
	if not (Config.PATH_STYLE and Config.PATH_STYLE.blenderTiles) then -- REFONTE V3 : plus de tuiles Blender de chemin ni de pelouse par-dessus les routes
		return 0, 0
	end
	pcall(function()
		local world = workspace:FindFirstChild("World")
		local waited = 0
		while (not world or #builtPlots == 0) and waited < 30 do
			task.wait(0.25)
			waited = waited + 0.25
			world = workspace:FindFirstChild("World")
		end
		if not world then
			return
		end
		local folder = Instance.new("Folder")
		folder.Name = "BlenderGround"
		folder.Parent = world
		local function cost(key)
			local st = assets.status and assets.status["m:ground." .. key]
			return st and st.ok and st.parts or nil
		end
		local function tile(key, x, z, span)
			local c = cost(key)
			if not c or used + c > Config.Assets.groundBudgetParts or tiles >= Config.Assets.groundMaxTiles then
				return false
			end
			local clone = assets.cloneModel("ground", key)
			if not clone then
				return false
			end
			clone.Name = "GroundTile"
			if setModel(clone, x, key == "path" and 0.12 or 0.06, z, span, nil, folder, 0) then -- les chemins sont posés 0,06 au-dessus des pelouses (jamais coplanaires)
				used = used + c
				tiles = tiles + 1
				return true
			end
			return false
		end
		-- routes pavées (Config.Map2.paths) hors de la place : une tuile tous les 12 studs, jamais dans l'eau
		local G = MapGeoMod.new(Config)
		local PL = Config.Map2.plaza
		for _, sg in ipairs(G.pathSegs) do
			if sg.half == Config.Map2.pathHalf and (sg.y or 0) == 0 then
				local dx, dz = sg[3] - sg[1], sg[4] - sg[2]
				local len = math.sqrt(dx * dx + dz * dz)
				local k = 0
				while k * 12 < len do
					local x, z = sg[1] + dx * k * 12 / len, sg[2] + dz * k * 12 / len
					if math.sqrt((x - PL.x) ^ 2 + (z - PL.z) ^ 2) > PL.r + 6 and G.waterEdgeDist(x, z, true) > 6 then
						tile("path", x, z, 12)
					end
					k = k + 1
				end
			end
		end
		-- pelouses : 3 x 3 tuiles de 20 studs devant chaque base
		for _, pl in ipairs(builtPlots) do
			local p = pl.spawn.Position
			for gx = -1, 1 do
				for gz = -1, 1 do
					tile("grass", p.X + gx * 20, p.Z + gz * 20, 20)
				end
			end
		end
	end)
	return tiles, used
end

-- Pose les textures tuilables (Config.Assets.textures) sur les grandes surfaces de la carte : herbe, eaux, sol et murs du château, planches, sable,
-- pavés. Une Texture par face listée, au plus `textureMaxCount` au total (priorité = `textureOrder`). Sans URL chargée pour une clé, la matière actuelle
-- reste. Retourne le nombre de Textures posées. Ne lève jamais d'erreur.
function Builder.dressTextures(assets)
	local count = 0
	pcall(function()
		local world = workspace:FindFirstChild("World")
		local waited = 0
		while not world and waited < 30 do
			task.wait(0.25)
			waited = waited + 0.25
			world = workspace:FindFirstChild("World")
		end
		if not world then
			return
		end
		local parts = {}
		for _, d in ipairs(world:GetDescendants()) do
			if d:IsA("BasePart") then
				parts[#parts + 1] = d
			end
		end
		local cfg = Config.Assets
		for _, key in ipairs(cfg.textureOrder) do
			local url = assets.textureUrls and assets.textureUrls[key]
			local def = cfg.textures[key]
			if url and def then
				for _, p in ipairs(parts) do
					for _, t in ipairs(def.targets) do
						if (t.name and p.Name == t.name) or (t.prefix and p.Name:sub(1, #t.prefix) == t.prefix) then
							local isCyl = p:IsA("Part") and p.Shape == Enum.PartType.Cylinder
							for _, face in ipairs(t.faces) do
								if count >= cfg.textureMaxCount then
									return
								end
								local tx = Instance.new("Texture")
								tx.Name = "Tile_" .. key
								tx.Texture = url
								tx.Face = Enum.NormalId[AssetsMod.textureFace(isCyl, face)] -- VAGUE 1 : face plate des cylindres (lacs, fontaine, coudes)
								tx.StudsPerTileU = def.tile
								tx.StudsPerTileV = def.tile
								tx.Transparency = def.transparency or 0
								tx.Parent = p
								count = count + 1
							end
						end
					end
				end
			end
		end
	end)
	return count
end

-- Publie les modèles d'effets (groupe `vfx`, déjà chargés par Assets) dans ReplicatedStorage.VfxTemplates : les clients les clonent pour VfxKit.play
-- (un client ne peut pas charger d'assets lui-même). Parts ancrées, sans collision, matière Neon d'origine conservée. Retourne le nombre publié.
function Builder.exportVfx(assets)
	local n = 0
	pcall(function()
		local RS = game:GetService("ReplicatedStorage")
		local folder = RS:FindFirstChild("VfxTemplates") or Instance.new("Folder")
		folder.Name = "VfxTemplates"
		for _, key in ipairs(AssetsMod.vfxKeys) do
			local clone = assets.cloneModel("vfx", key)
			if clone then
				clone.Name = key
				for _, d in ipairs(clone:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored = true
						d.CanCollide = false
						d.CanQuery = false
						d.CanTouch = false
					end
				end
				clone.Parent = folder
				n = n + 1
			end
		end
		folder.Parent = RS
	end)
	return n
end

-- Éclosion 3D : publie les œufs coupés (Config.Assets.models.hatch, oeuf_rN_eclosion) dans ReplicatedStorage.HatchModels (noms r1..r10) : le client
-- (Hatch3D) les clone dans sa scène, un client ne pouvant pas charger d'assets lui-même. Ancrés, sans collision, requête, contact ni ombre. Retourne le nombre publié.
function Builder.exportHatch(assets)
	local n = 0
	pcall(function()
		local RS = game:GetService("ReplicatedStorage")
		local folder = RS:FindFirstChild("HatchModels") or Instance.new("Folder")
		folder.Name = "HatchModels"
		for r = 1, 10 do
			local key = "r" .. r
			local clone = assets.cloneModel("hatch", key)
			if clone and clone:IsA("Model") then
				for _, d in ipairs(clone:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = true, false, false, false, false
					end
				end
				local old = folder:FindFirstChild(key)
				if old then
					old:Destroy()
				end
				clone.Name = key
				clone.Parent = folder
				n = n + 1
			elseif clone then
				clone:Destroy()
			end
		end
		folder.Parent = RS
	end)
	return n
end

-- Mobs, étape 1 : publie une copie LÉGÈRE du modèle Blender de chaque pet chargé (même choix que Builder.pet : assets.clonePet, Config.Assets.pets
-- prioritaire sur petsNew) dans ReplicatedStorage.PetModels (nom = indice d'espèce) : le combat (client, BattleScene) la clone dans son ViewportFrame,
-- un client ne pouvant pas charger d'assets lui-même. Copie : seulement Parts / maillages, ancrée, sans collision ni requête, sans ombre, pivot au
-- centre de la boîte englobante (orientation de la première pièce, comme au monde), au plus Config.Assets.combatMaxParts (40) Parts (sinon non publié :
-- repli procédural du combat). Attributs : Parts, Tier. Retourne (publiés, refusés). Ne lève jamais d'erreur ; un id ajouté à Config.Assets.pets est
-- pris en compte sans autre changement (chargé par Assets.loadPets, publié ici).
function Builder.lightPetCopy(clone, maxParts)
	local ok, res = pcall(function()
		local drop, parts, first = {}, 0, nil
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				parts = parts + 1
				first = first or d
				d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch, d.CastShadow = true, false, false, false, false
			elseif not (d:IsA("DataModelMesh") or d:IsA("Model")) then
				drop[#drop + 1] = d
			end
		end
		if parts == 0 or parts > maxParts then
			error("parts " .. parts)
		end
		for _, d in ipairs(drop) do
			pcall(function()
				d:Destroy()
			end)
		end
		local rot = first.CFrame - first.CFrame.Position
		local box = clone:GetBoundingBox()
		clone.PrimaryPart = nil
		clone.WorldPivot = CFrame.new(box.Position) * rot
		clone:SetAttribute("Parts", parts)
		return parts
	end)
	return ok, res
end

function Builder.exportPets(assets)
	local n, refused = 0, 0
	pcall(function()
		local RS = game:GetService("ReplicatedStorage")
		local folder = RS:FindFirstChild("PetModels") or Instance.new("Folder")
		folder.Name = "PetModels"
		local cap = Config.Assets.combatMaxParts or 40
		for idx = 1, #Config.PETS do
			local clone = assets.clonePet and assets.clonePet(idx)
			if clone then
				local ok = clone:IsA("Model") and Builder.lightPetCopy(clone, cap)
				if ok then
					local old = folder:FindFirstChild(tostring(idx))
					if old then
						old:Destroy()
					end
					clone.Name = tostring(idx)
					clone:SetAttribute("Tier", Config.PETS[idx].tier)
					clone.Parent = folder
					n = n + 1
				else
					refused = refused + 1
					pcall(function()
						clone:Destroy()
					end)
				end
			end
		end
		folder.Parent = RS
	end)
	return n, refused
end

-- Maison évolutive (REFONTE lot 5, D) : le niveau N remplace l'enclos par une maison (repère local de la base : façade -Z tournée vers la place, arrière +Z).
-- Niveau 1 : enclos de bois (modèle base.level1 ou rails procéduraux) ; niveaux 2 à 7 : modèles Blender house.l2..l7 (largeur = emprise du niveau - 4, bâtiment
-- à l'ARRIÈRE de la plateforme, façade vers la place) ou, à défaut, une maison procédurale simple ; niveau 8 : base.level8. La plateforme grandit avec le niveau
-- (dalle « BasePlate » sous les emplacements : côtés et arrière, l'avant et le spawn restent en place). Tout est dans le modèle « BaseUpgrade » (au plus
-- Config.Assets.houseBudgetPerBase Parts) : les emplacements (pads) ne sont JAMAIS touchés par un changement de niveau.
-- opts.animate : l'ancienne maison reste (« BaseUpgradeOld ») et la nouvelle attend sous le sol (attribut FinalPivot) jusqu'à Builder.finishUpgrade (animation client).
-- Retourne le nombre de Parts posées.
local function levelDef(level)
	local lv = Config.BASE_LEVELS[level]
	return {
		size = lv and lv.size or 52,
		name = lv and lv.name or "",
	}
end

-- Maison procédurale de repli (niveaux 2 à 8) : murs, toit, porte, fenêtres, cheminée, perron ; ~14 à 30 Parts selon le niveau. Posée à l'arrière.
-- VAGUE 1 : pièces SOLIDES de la maison procédurale (et de l'enclos du niveau 1) ; le reste (porte, fenêtres, lampes, lueur) est décoratif.
Builder.HOUSE_SOLID = { HouseSocle = true, HouseWall = true, HouseRoof = true, HouseRoofLow = true, HouseChimney = true, HouseGarage = true, HouseStep = true, HouseTerrace = true, Rail = true, Post = true }

local function proceduralHouse(level, box, backZ)
	local size = levelDef(level).size
	local golden = level >= 8
	local w = math.min(size - 8, 22 + level * 3.5) -- largeur de la façade
	local depth = 11 + level -- profondeur du bâtiment
	local h = 4.2 + level * 0.9 -- hauteur des murs
	local zc = backZ - 1 - depth / 2
	local wall = golden and Color3.fromRGB(240, 220, 150) or (level >= 6 and Color3.fromRGB(226, 228, 232) or (level >= 4 and Color3.fromRGB(214, 190, 150) or Color3.fromRGB(176, 128, 84)))
	local roof = golden and Color3.fromRGB(255, 205, 70) or Color3.fromRGB(176, 70, 60)
	local wood = Color3.fromRGB(110, 76, 46)
	box("HouseSocle", 0, 1.3, zc, w + 3, 0.6, depth + 3, Color3.fromRGB(150, 150, 158), Enum.Material.Cobblestone)
	box("HouseWall", 0, 1.6 + h / 2, zc, w, h, depth, wall, level >= 6 and Enum.Material.Concrete or Enum.Material.WoodPlanks)
	if level >= 6 then
		box("HouseRoof", 0, 1.6 + h + 0.4, zc, w + 1.6, 0.8, depth + 1.6, roof, Enum.Material.Metal) -- toit plat moderne
	else
		box("HouseRoof", 0, 1.6 + h + 0.7, zc, w + 2, 1.4, depth * 0.6, roof, Enum.Material.Slate) -- toit : dalle haute et large
		box("HouseRoofLow", 0, 1.6 + h + 0.2, zc, w + 2, 0.5, depth + 2, roof:Lerp(Color3.new(0, 0, 0), 0.15), Enum.Material.Slate)
	end
	box("HouseDoor", 0, 1.6 + 1.6, zc - depth / 2 - 0.1, 2.6, 3.2, 0.3, wood)
	for _, sx in ipairs({ -w * 0.3, w * 0.3 }) do
		box("HouseWindow", sx, 1.6 + h * 0.6, zc - depth / 2 - 0.1, 2.4, 2, 0.2, Color3.fromRGB(150, 205, 235), Enum.Material.Glass)
	end
	box("HouseChimney", w * 0.3, 1.6 + h + 2, zc + depth * 0.2, 1.6, 3, 1.6, Color3.fromRGB(120, 110, 108), Enum.Material.Brick)
	for k = 0, 2 do -- perron
		box("HouseStep", 0, 1.1 + k * 0.25, zc - depth / 2 - 1 - (2 - k) * 0.9, 4.2, 0.25, 0.9, Color3.fromRGB(170, 170, 176), Enum.Material.Slate)
	end
	if level >= 3 then
		for _, sx in ipairs({ -w / 2 - 1, w / 2 + 1 }) do
			local post = box("LampPost", sx, 2.8, zc - depth / 2 - 1, 0.5, 5.2, 0.5, Color3.fromRGB(50, 52, 60), Enum.Material.Metal)
			local lamp = box("Lantern", sx, 5.6, zc - depth / 2 - 1, 1.1, 1.1, 1.1, Color3.fromRGB(255, 232, 160), Enum.Material.Neon)
			local l = Instance.new("PointLight")
			l.Color, l.Range, l.Brightness = Color3.fromRGB(255, 224, 150), 14, 0.9
			l.Parent = lamp
			post.CanQuery = false
		end
	end
	if level >= 4 then -- auvent ou garage latéral
		box("HouseGarage", -w / 2 - 4, 1.6 + 2.2, zc, 7, 4.4, depth * 0.8, wall:Lerp(Color3.fromRGB(120, 120, 128), 0.3), Enum.Material.Concrete)
		box("HouseGarageDoor", -w / 2 - 4, 1.6 + 1.6, zc - depth * 0.4 - 0.1, 5, 3.2, 0.2, Color3.fromRGB(90, 92, 100), Enum.Material.Metal)
	end
	if level >= 5 then
		box("HouseTerrace", w / 2 + 3, 1.6 + 0.4, zc, 6, 0.4, depth * 0.8, wood, Enum.Material.WoodPlanks)
	end
	if golden then
		local glow = box("GoldGlow", 0, 1.6 + h + 4, zc, 3, 3, 3, Color3.fromRGB(255, 205, 70), Enum.Material.Neon)
		local l = Instance.new("PointLight")
		l.Color, l.Range, l.Brightness = Color3.fromRGB(255, 205, 70), 26, 1.4
		l.Parent = glow
	end
	return zc -- lot 8B : centre du bâtiment (repère de plot.cf), repère du décor intérieur (HouseDecor)
end

---------------------------------------------------------------- Lot modèles texturés (étape 5) : porte, portail et pads des maisons entrables
-- Pads des emplacements : `pads` = HouseLayout.compute(...).pads (positions locales x, z et hauteur y du plancher / du SlotPet) ou nil (positions
-- habituelles Config.padLocal). Déplace pad, cadre ; masque la dalle de piédestal d'un pad déplacé. plot.padsChanged = true si un pad a bougé.
-- PASSE 3 MONDE (budget de Parts) : la dalle de piédestal d'un emplacement (cylindre de 0,5, centré à PEDESTAL_Y) est ENTIÈREMENT sous le dessus de
-- la plateforme de la base (dessus à platformTop = 1) : 20 Parts invisibles par base (100 sur la carte), et au niveau 1 la rangée du fond dépassait de
-- 1,3 stud sous l'arrière de la plateforme (liseré de marbre au ras de l'herbe). Une dalle n'est posée que si son dessus dépasse la plateforme. Pur.
-- Diamètre de la barrière d'un domaine verrouillé : 2r + 2 ; pour un domaine posé sur le plateau du château (C = Map2.castle), borné pour que le disque reste
-- 0,5 stud en deçà du muret de chaque bord du plateau. Pur, testé (tests/carte.luau).
function Builder.gateDiameter(t, C)
	local d = t.r * 2 + 2
	if C and t.x >= C.x0 and t.x <= C.x1 and t.z >= C.z0 and t.z <= C.z1 then
		local edge = math.min(t.x - C.x0, C.x1 - t.x, t.z - C.z0, C.z1 - t.z) - 0.5 - (Scenery.PLATEAU_WALL and Scenery.PLATEAU_WALL.t or 0) -- en deçà du muret
		d = math.min(d, 2 * edge)
	end
	return d
end
-- RETOURS STUDIO 4 (« œufs mal posés ») : hauteur du centre d'un œuf de nid au-dessus du sol du nid. Paille de 0,3 centrée à NEST_STRAW_Y (dessus à
-- 0,87) ; la coque (Config.eggHeight : 1,8 à 2,8) s'y enfonce de NEST_SINK. Avant : centre à 3,2 du sol, l'œuf flottait de 0,8 à 1,3 stud. Pur, testé.
Builder.NEST_STRAW_Y = 0.72
Builder.NEST_SINK = 0.15
function Builder.nestEggY(tier)
	return Builder.NEST_STRAW_Y + 0.15 - Builder.NEST_SINK + Config.eggHeight(tier) / 2
end
Builder.CASTLE_ENTRY_PARTS = { CastleEntry = true, CastleGatePillar = true, CastleGateTop = true, CastleBoard = true } -- portique du Château, à la porte du donjon
Builder.PEDESTAL_Y = 0.62
Builder.PEDESTAL_H = 0.5
function Builder.pedestalVisible(platformTop)
	return Builder.PEDESTAL_Y + Builder.PEDESTAL_H / 2 > (platformTop or 1) + 0.01
end

function Builder.layoutPads(plot, pads)
	if not (plot and plot.pads and plot.cf) then
		return
	end
	for idx, pad in pairs(plot.pads) do
		pcall(function()
			local lx, lz = Config.padLocal(idx)
			local y, moved = 1.2, false
			local want = pads and pads[idx]
			if want then
				moved = want.x ~= lx or want.z ~= lz or want.y ~= nil
				lx, lz = want.x, want.z
				if want.y then
					y = want.y + 0.2
				end
			end
			local key = ("%.2f,%.2f,%.2f"):format(lx, y, lz)
			pad.layoutKey = pad.layoutKey or ("%.2f,%.2f,%.2f"):format(Config.padLocal(idx), 1.2, select(2, Config.padLocal(idx)))
			if pad.layoutKey ~= key then
				pad.part.CFrame = plot.cf * CFrame.new(lx, y, lz)
				if pad.frame then
					pad.frame.CFrame = plot.cf * CFrame.new(lx, y - 0.08, lz)
				end
				if pad.slab then
					pad.slab.Transparency = moved and 1 or 0
				end
				pad.layoutKey = key
				plot.padsChanged = true
			end
		end)
	end
end

-- Porte de la maison : vantail tournant autour de l'arête x MIN de la pièce (charnière), vers l'intérieur ; fermée = bloquante (pièce solide).
-- ProximityPrompt « Ouvrir la porte » (tag HouseDoor, attribut Plot) : le serveur ne l'accepte que du propriétaire (ou pour SORTIR, voir Builder.doorAllowed).
function Builder.setupDoor(plot, folder, door, kind)
	local closed = door.CFrame
	local hingeW = (closed * CFrame.new(-door.Size.X / 2, 0, 0)).Position
	local hl = plot.cf:PointToObjectSpace(hingeW)
	local dl = plot.cf:PointToObjectSpace(door.Position)
	local theta = HouseLayoutMod.openAngle(hl.X, dl.X)
	local hingeCF = plot.cf * CFrame.new(hl)
	local open = hingeCF * CFrame.Angles(0, theta, 0) * hingeCF:Inverse() * closed
	door.CanCollide = true
	local pr = Instance.new("ProximityPrompt")
	pr.Name = "HouseDoorPrompt"
	pr.ActionText = "Ouvrir la porte"
	pr.ObjectText = "Maison"
	pr.HoldDuration = 0
	pr.MaxActivationDistance = 9
	pr.RequiresLineOfSight = false
	pr:SetAttribute("Plot", plot.index)
	pr:SetAttribute("Kind", kind)
	pr.Parent = door
	CollectionService:AddTag(pr, "HouseDoor")
	plot.houseDoor = { parts = { door }, closed = { closed }, open = { open }, isOpen = false, prompt = pr, folder = folder }
end
-- Portail du garage (niveaux 4 et 5) : lames et cadre `Portail` qui montent d'un bloc (hauteur du portail), fermé = bloquant.
function Builder.setupGate(plot, folder, gates)
	local y0, y1 = math.huge, -math.huge
	for _, g in ipairs(gates) do
		y0, y1 = math.min(y0, g.Position.Y - g.Size.Y / 2), math.max(y1, g.Position.Y + g.Size.Y / 2)
	end
	local lift = math.max(1, y1 - y0) * 0.95
	local rec = { parts = {}, closed = {}, open = {}, isOpen = false, folder = folder }
	for i, g in ipairs(gates) do
		g.CanCollide = true
		rec.parts[i], rec.closed[i], rec.open[i] = g, g.CFrame, g.CFrame + plot.cf.UpVector * lift
	end
	local pr = Instance.new("ProximityPrompt")
	pr.Name = "HouseGatePrompt"
	pr.ActionText = "Ouvrir le garage"
	pr.ObjectText = "Maison"
	pr.HoldDuration = 0
	pr.MaxActivationDistance = 10
	pr.RequiresLineOfSight = false
	pr:SetAttribute("Plot", plot.index)
	pr:SetAttribute("Kind", "gate")
	pr.Parent = gates[1]
	CollectionService:AddTag(pr, "HouseDoor")
	rec.prompt = pr
	plot.houseGate = rec
end
-- Le joueur (position monde `pos`) est-il DANS la maison de `plot` (rectangle du plancher, repère de la base) ? Pur côté calcul.
function Builder.insideHouse(plot, pos)
	local f = plot and plot.model and plot.model:FindFirstChild("BaseUpgrade")
	if not (f and pos) then
		return false
	end
	local x0, x1, z0, z1 = f:GetAttribute("HouseX0"), f:GetAttribute("HouseX1"), f:GetAttribute("HouseZ0"), f:GetAttribute("HouseZ1")
	if type(x0) ~= "number" or type(x1) ~= "number" or type(z0) ~= "number" or type(z1) ~= "number" then
		return false
	end
	local l = plot.cf:PointToObjectSpace(pos)
	return l.X >= x0 - 0.5 and l.X <= x1 + 0.5 and l.Z >= z0 - 0.5 and l.Z <= z1 + 0.5 and l.Y < 14
end
-- Ouvre ou ferme la porte (kind "door") ou le portail ("gate"). Retourne le nouvel état (true = ouvert) ou nil.
function Builder.toggleHouseDoor(plot, kind, wantOpen)
	local rec = plot and (kind == "gate" and plot.houseGate or plot.houseDoor)
	if not rec or not rec.parts[1] or rec.parts[1].Parent == nil then
		return nil
	end
	local open = wantOpen
	if open == nil then
		open = not rec.isOpen
	end
	rec.isOpen = open
	for i, part in ipairs(rec.parts) do
		pcall(function()
			game:GetService("TweenService"):Create(part, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = open and rec.open[i] or rec.closed[i] }):Play()
		end)
	end
	pcall(function()
		rec.prompt.ActionText = open and (kind == "gate" and "Fermer le garage" or "Fermer la porte") or (kind == "gate" and "Ouvrir le garage" or "Ouvrir la porte")
	end)
	return open
end

function Builder.baseUpgrade(plot, level, opts)
	local made = 0
	pcall(function()
		if not (plot and plot.model and plot.cf) then
			return
		end
		local animate = opts ~= nil and opts.animate == true
		Builder.finishUpgrade(plot) -- une animation précédente encore en cours est terminée d'abord
		local old = plot.model:FindFirstChild("BaseUpgrade")
		if animate and old then
			old.Name = "BaseUpgradeOld"
			Builder.clearBase(plot, true)
		else
			Builder.clearBase(plot)
		end
		local folder = Instance.new("Model")
		folder.Name = "BaseUpgrade"
		local cf0 = plot.cf
		folder.WorldPivot = cf0
		local def = levelDef(level)
		local halfX, backZ = Config.baseExtent(level)
		-- dalle de la plateforme agrandie : couvre l'ancienne plateforme (dessus à 1,02 : jamais de scintillement) et déborde sur les côtés et l'arrière
		do
			local plat = plot.platform
			local zFront = -(Config.Map2.basePlatform / 2)
			made += 1
			part({ Name = "BasePlate", Size = Vector3.new(halfX * 2, 1, backZ - zFront), CFrame = cf0 * CFrame.new(0, 0.52, (backZ + zFront) / 2),
				Color = plat and plat.Color or Color3.fromRGB(70, 110, 90), Material = Enum.Material.Concrete, CanCollide = true }, folder)
		end
		local function box(name, x, y, z, sx, sy, sz, color, material, rot)
			made += 1
			-- VAGUE 1 : les volumes porteurs de la maison de repli sont SOLIDES (on les traversait) ; portes, fenêtres, lampes restent décoratives
			return part({ Name = name, Size = Vector3.new(sx, sy, sz), CFrame = cf0 * CFrame.new(x, y, z) * CFrame.Angles(0, rot or 0, 0), Color = color, Material = material or Enum.Material.WoodPlanks, CanCollide = Builder.HOUSE_SOLID[name] == true }, folder)
		end
		-- modèle Blender : niveau 1 et 8 = base.levelN (emprise centrée, entrée -Z) ; niveaux 2 à 7 = house.lN (bâtiment à l'arrière, devant -Z)
		local placed = false
		local parkPads, parkFloor = nil, nil -- lot taille : emplacements posés et plancher de la maison (Parc des pets)
		local anchorY, anchorZ = 1.02, 0 -- niveau 1 et 8 (emprise centrée, dessus de la dalle) ; maisons : remplacé ci-dessous
		do
			local isHouse = level >= 2 and level <= 7
			local clone = eggAssets and eggAssets.cloneModel and (isHouse and eggAssets.cloneModel("house", "l" .. level) or eggAssets.cloneModel("base", "level" .. level))
			if clone then
				local ok = pcall(function()
					-- lot modèles texturés (étape 5) : disposition PURE (HouseLayout, testée sur les FBX livrés) d'après la boîte de chaque pièce : sens
					-- (porte devant, -Z), échelle uniforme (plus grande arête = size - 4, maison <= 26 de profondeur), position, pièces solides, porte, SlotPet, pads
					local list = {}
					local wx0, wy0, wz0, wx1, wz1 = math.huge, math.huge, math.huge, -math.huge, -math.huge
					local okList = pcall(function()
						for _, d in ipairs(clone:GetDescendants()) do
							if d:IsA("BasePart") then
								local c, sz = d.CFrame, d.Size
								local hx = math.abs(c.RightVector.X) * sz.X / 2 + math.abs(c.UpVector.X) * sz.Y / 2 + math.abs(c.LookVector.X) * sz.Z / 2
								local hy = math.abs(c.RightVector.Y) * sz.X / 2 + math.abs(c.UpVector.Y) * sz.Y / 2 + math.abs(c.LookVector.Y) * sz.Z / 2
								local hz = math.abs(c.RightVector.Z) * sz.X / 2 + math.abs(c.UpVector.Z) * sz.Y / 2 + math.abs(c.LookVector.Z) * sz.Z / 2
								local p = c.Position
								if type(hx) ~= "number" or type(p.X) ~= "number" then
									error("pièce illisible")
								end
								list[#list + 1] = { d.Name, p.X - hx, p.Y - hy, p.Z - hz, p.X + hx, p.Y + hy, p.Z + hz }
								wx0, wy0, wz0, wx1, wz1 = math.min(wx0, p.X - hx), math.min(wy0, p.Y - hy), math.min(wz0, p.Z - hz), math.max(wx1, p.X + hx), math.max(wz1, p.Z + hz)
							end
						end
					end)
					if not okList or #list == 0 then
						-- pièces illisibles : boîte du modèle entier (ni porte ni pièce solide repérées : maison posée comme avant, non entrable)
						local bcf, bsz = clone:GetBoundingBox()
						local bp = bcf.Position
						list = { { "Modele", bp.X - bsz.X / 2, bp.Y - bsz.Y / 2, bp.Z - bsz.Z / 2, bp.X + bsz.X / 2, bp.Y + bsz.Y / 2, bp.Z + bsz.Z / 2 } }
						wx0, wy0, wz0, wx1, wz1 = list[1][2], list[1][3], list[1][4], list[1][5], list[1][7]
					end
					local L, why = HouseLayoutMod.compute(list, level, { size = def.size, halfX = halfX, backZ = backZ, padLocal = Config.padLocal, slots = Config.SLOTS_MAX })
					if not L then
						error(why or "mesure impossible")
					end
					clone.PrimaryPart = nil
					clone.WorldPivot = CFrame.new((wx0 + wx1) / 2, wy0, (wz0 + wz1) / 2) -- pivot = centre de l'emprise au sol (le bas de la boîte)
					clone:ScaleTo(clone:GetScale() * L.scale)
					clone:PivotTo(cf0 * CFrame.new(L.center.x, L.center.y - L.size.y / 2, L.center.z) * CFrame.Angles(0, L.flip and math.pi or 0, 0))
					local door, gates, furnished = nil, {}, false
					for _, d in ipairs(clone:GetDescendants()) do
						if d:IsA("BasePart") then
							local base = HouseLayoutMod.baseName(d.Name)
							d.Anchored = true
							d.CanQuery = false
							d.CanCollide = L.enterable and HouseLayoutMod.SOLID[base] == true -- maisons entrables : murs, toit, sol... pièce par pièce
							if base == HouseLayoutMod.SLOT then
								d.Transparency = 1 -- disque repère des emplacements de pets
							elseif base == HouseLayoutMod.DOOR and door == nil then
								door = d
							elseif base == HouseLayoutMod.GATE then
								gates[#gates + 1] = d
							elseif base == "Lit" or base == "Table" then
								furnished = true
							end
						end
					end
					clone.Name = "BaseModel"
					clone.Parent = folder
					if isHouse then
						anchorY, anchorZ = 1.6, L.center.z
						folder:SetAttribute("Furnished", furnished) -- intérieur meublé du modèle : HouseDecor ne pose pas ses meubles en double
						local f = L.floor
						if f then
							folder:SetAttribute("HouseX0", f.x0)
							folder:SetAttribute("HouseX1", f.x1)
							folder:SetAttribute("HouseZ0", f.z0)
							folder:SetAttribute("HouseZ1", f.z1)
						end
						if door then
							Builder.setupDoor(plot, folder, door, "door")
						end
						if #gates > 0 then
							Builder.setupGate(plot, folder, gates)
						end
					end
					Builder.layoutPads(plot, L.pads)
					parkPads, parkFloor = L.pads, isHouse and L.floor or nil
				end)
				if ok then
					made += Config.Assets.modelsMaxParts[(isHouse and "house.l" or "base.level") .. level] or 80
					placed = true
				else
					anchorY, anchorZ = 1.02, 0
					pcall(function()
						clone:Destroy()
					end)
				end
			end
		end
		if not placed then
			Builder.layoutPads(plot, nil) -- repli procédural : pads aux positions habituelles
			plot.houseDoor, plot.houseGate = nil, nil
			if level >= 2 then
				anchorY = 1.6 -- dessus du socle de la maison procédurale
			end
			if level == 1 then
				-- enclos de bois procédural (niveau 1) : lisse et poteaux autour de la plateforme
				local wood, wood2 = Color3.fromRGB(150, 104, 62), Color3.fromRGB(110, 76, 46)
				local E = 28.5
				box("Rail", -E, 1.6, 0, 0.6, 0.5, 2 * E, wood)
				box("Rail", E, 1.6, 0, 0.6, 0.5, 2 * E, wood)
				box("Rail", 0, 1.6, E, 2 * E, 0.5, 0.6, wood)
				for k = -3, 3 do
					local t = k * (E / 3)
					box("Post", -E, 1.0, t, 0.8, 2.1, 0.8, wood2)
					box("Post", E, 1.0, t, 0.8, 2.1, 0.8, wood2)
					box("Post", t, 1.0, E, 0.8, 2.1, 0.8, wood2)
				end
			else
				anchorZ = proceduralHouse(level, box, backZ)
				if level <= 7 then -- plancher de la maison procédurale (mêmes dimensions que proceduralHouse)
					local w, depth = math.min(def.size - 8, 22 + level * 3.5), 11 + level
					parkFloor = { x0 = -w / 2, x1 = w / 2, z0 = anchorZ - depth / 2, z1 = anchorZ + depth / 2 }
				end
			end
		end
		made += Builder.petPark(folder, cf0, level, parkPads, parkFloor, halfX, backZ)
		-- lot 8B-meubles : repère du décor intérieur (HouseDecor.apply, offset), dans le repère de plot.cf : centre du bâtiment au niveau du plancher
		folder:SetAttribute("DecorY", anchorY)
		folder:SetAttribute("DecorZ", anchorZ)
		folder.Parent = plot.model
		if animate then
			folder:SetAttribute("FinalPivot", cf0)
			folder:PivotTo(cf0 * CFrame.new(0, -Config.UPGRADE_FX.hide, 0)) -- la nouvelle maison attend sous le sol ; le client la fait monter
			plot.upgrading = true
		end
	end)
	return made
end

-- LOT TAILLE : « Parc des pets » (retour Studio : pets mêlés au mobilier de la maison). Barrière BASSE décorative (sans collision, requête ni contact : les
-- chemins, les vols et les invites ne changent pas) autour des emplacements du dehors (HouseLayout.park) et un panneau « 🐾 Parc des pets ». Les
-- emplacements dans la maison (SlotPet) restent les « compagnons ». Aucun emplacement ne bouge. Niveau 1 (enclos) : l'enclos est le parc, panneau seul.
-- Retourne le nombre de Parts posées (au plus 9). Ne lève jamais d'erreur.
Builder.PARK = { railY = 1.55, railH = 0.22, railW = 0.22, postH = 1.1, color = Color3.fromRGB(176, 128, 78), post = Color3.fromRGB(120, 84, 50), signColor = Color3.fromRGB(255, 226, 150) }
function Builder.petPark(folder, cf0, level, pads, floor, halfX, backZ)
	local n = 0
	pcall(function()
		local list = {}
		for idx = 1, Config.SLOTS_MAX do
			local want = type(pads) == "table" and pads[idx] or nil
			if want and type(want.x) == "number" then
				list[idx] = { x = want.x, z = want.z }
			else
				local lx, lz = Config.padLocal(idx)
				list[idx] = { x = lx, z = lz }
			end
		end
		local P = Builder.PARK
		local r = HouseLayoutMod.park(list, floor, halfX, backZ)
		local function deco(name, x, y, z, sx, sy, sz, color)
			n += 1
			return part({ Name = name, Size = Vector3.new(sx, sy, sz), CFrame = cf0 * CFrame.new(x, y, z), Color = color, Material = Enum.Material.Wood, CanCollide = false, CanQuery = false, CanTouch = false }, folder)
		end
		local sx, sz
		if r and level ~= 1 then
			local w, d = r.x1 - r.x0, r.z1 - r.z0
			local cx, cz = (r.x0 + r.x1) / 2, (r.z0 + r.z1) / 2
			deco("ParkRail", cx, P.railY, r.z0, w, P.railH, P.railW, P.color)
			deco("ParkRail", cx, P.railY, r.z1, w, P.railH, P.railW, P.color)
			deco("ParkRail", r.x0, P.railY, cz, P.railW, P.railH, d, P.color)
			deco("ParkRail", r.x1, P.railY, cz, P.railW, P.railH, d, P.color)
			for _, c in ipairs({ { r.x0, r.z0 }, { r.x1, r.z0 }, { r.x0, r.z1 }, { r.x1, r.z1 } }) do
				deco("ParkPost", c[1], 1.02 + P.postH / 2, c[2], 0.4, P.postH, 0.4, P.post)
			end
			sx, sz = r.x0 + 1.2, r.z0
		elseif level == 1 then
			sx, sz = -8, -12 -- enclos : panneau près de l'entrée
		end
		if sx then
			local board = deco("ParkSign", sx, 1.02 + 2.2, sz, 3.4, 1.2, 0.25, P.post)
			deco("ParkSignPost", sx, 1.02 + 0.8, sz, 0.3, 1.6, 0.3, P.post)
			local lbl = sign(board, "🐾 Parc des pets", P.signColor, 1.4, 170, { maxDist = 60 })
			lbl:SetAttribute("PetPark", true)
		end
		folder:SetAttribute("PetParkInside", r and #r.inside or 0) -- compagnons dans la maison (diagnostic)
	end)
	return n
end

-- Fin de l'animation de montée de niveau : la nouvelle maison reprend sa place exacte, l'ancienne disparaît. Sans effet s'il n'y a rien à finir.
function Builder.finishUpgrade(plot)
	pcall(function()
		local model = plot and plot.model
		if not model then
			return
		end
		local new = model:FindFirstChild("BaseUpgrade")
		local final = new and new:GetAttribute("FinalPivot")
		if new and final then
			pcall(function()
				if new:GetScale() ~= 1 then
					new:ScaleTo(1)
				end
			end)
			new:PivotTo(final)
			new:SetAttribute("FinalPivot", nil)
		end
		local old = model:FindFirstChild("BaseUpgradeOld")
		if old then
			old:Destroy()
		end
		plot.upgrading = nil
	end)
end

function Builder.clearBase(plot, keepOld)
	pcall(function()
		local f = plot.model and plot.model:FindFirstChild("BaseUpgrade")
		if f then
			f:Destroy()
		end
		if not keepOld then
			local o = plot.model and plot.model:FindFirstChild("BaseUpgradeOld")
			if o then
				o:Destroy()
			end
			plot.upgrading = nil
		end
		plot.baseBlender = 0
	end)
end

-- Décor fin (fleurs, touffes, pierres, lanternes) : budget SÉPARÉ (decoBudgetParts) posé après la carte, coût mesuré d'après les Parts réelles des modèles ;
-- repli procédural limité (decoFallbackMax Parts de fleurs) si les modèles manquent. Retourne (objets posés, Parts utilisées, Parts de repli).
function Builder.dressDeco(assets)
	local placed, used, fallback = 0, 0, 0
	pcall(function()
		local world = workspace:FindFirstChild("World")
		local waited = 0
		while not world and waited < 30 do
			task.wait(0.25)
			waited = waited + 0.25
			world = workspace:FindFirstChild("World")
		end
		if not world then
			return
		end
		local folder = Instance.new("Folder")
		folder.Name = "BlenderDeco"
		folder.Parent = world
		local P = PlacementMod.new(Config)
		local items = P.decor(P.plan().items)
		for _, it in ipairs(items) do
			local st = assets.status and assets.status["m:deco." .. it.kind]
			local cost = (st and st.ok and st.parts) or 0
			local clone = cost > 0 and assets.cloneModel("deco", it.kind) or nil
			if clone then
				if used + cost <= Config.Assets.decoBudgetParts then
					local ok = assets.place(clone, it.x, it.z, it.rot, Config.Assets.decoHeights[it.kind], folder, nil, it.y)
					if ok then
						used = used + cost
						placed = placed + 1
					end
				else
					clone:Destroy()
				end
			elseif it.kind:sub(1, 6) == "flower" and fallback + 2 <= Config.Assets.decoFallbackMax then
				local col = ({ flower_a = Color3.fromRGB(255, 120, 154), flower_b = Color3.fromRGB(255, 210, 63), flower_c = Color3.fromRGB(255, 255, 255) })[it.kind]
				part({ Name = "FlowerStem", Size = Vector3.new(0.2, 0.9, 0.2), Position = Vector3.new(it.x, 0.45 + (it.y or 0), it.z), Color = Color3.fromRGB(62, 142, 68), CanCollide = false, CanQuery = false }, folder)
				ball({ Name = "FlowerHead", Size = Vector3.new(0.7, 0.7, 0.7), Position = Vector3.new(it.x, 1 + (it.y or 0), it.z), Color = col, CanQuery = false }, folder)
				fallback = fallback + 2
			end
		end
	end)
	pcall(Builder.dressGraphics, assets)
	return placed, used, fallback
end

-- Lot graphismes : sol vivant posé après la carte, budget SÉPARÉ (Config.GRAPHICS.budgetParts). Dalles de variation sur les chemins (couleurs et matières proches), taches
-- d'herbe irrégulières le long des bords, touffes et grappes de fleurs sur du sol libre. Le plan est PUR (Graphics.groundPlan, déterministe, sans pièce sur une zone
-- bloquée) ; ici seules les Parts sont créées, avec un compte réel qui ne dépasse jamais le budget. Retourne (Parts posées, statistiques du plan).
function Builder.dressGraphics(_assets)
	local created, stats = 0, nil
	pcall(function()
		if not Config.GRAPHICS.enabled then
			return
		end
		local world = workspace:FindFirstChild("World")
		if not world then
			return
		end
		local old = world:FindFirstChild("GraphicsGround")
		if old then
			old:Destroy()
		end
		local P = PlacementMod.new(Config)
		local okP, plan = pcall(function()
			local items = P.plan().items
			local blockers = {}
			for _, it in ipairs(items) do
				blockers[#blockers + 1] = it
			end
			for _, it in ipairs(P.scenery(items)) do
				blockers[#blockers + 1] = it
			end
			for _, it in ipairs(P.decor(items)) do
				blockers[#blockers + 1] = it
			end
			return GraphicsMod.groundPlan(Config, P, blockers)
		end)
		if not okP then
			logWarn("Builder", "sol : plan impossible : " .. tostring(plan))
			return
		end
		local cap = Config.GRAPHICS.budgetParts
		local folder = Instance.new("Folder")
		folder.Name = "GraphicsGround"
		folder.Parent = world
		local function room()
			return created < cap
		end
		local function soft(p)
			p.CanCollide, p.CanQuery, p.CanTouch, p.CastShadow = false, false, false, false
			created = created + 1
			return p
		end
		for _, t in ipairs(plan.pathPatches) do
			if room() and not Builder.blenderPaths[t.path] then
				soft(part({ Name = "GfxPathPatch", Size = Vector3.new(t.w, 0.05, t.d), CFrame = CFrame.new(t.x, t.y, t.z) * CFrame.Angles(0, math.rad(t.rot), 0), Color = c3(t.color), Material = Enum.Material[t.material] or Enum.Material.Cobblestone }, folder))
			end
		end
		for _, e in ipairs(plan.edges) do
			if room() then
				soft(part({ Name = "GfxEdge", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.06, e.r * 2, e.r * 2), CFrame = CFrame.new(e.x, e.y, e.z) * CFrame.Angles(0, 0, math.pi / 2), Color = c3(e.color), Material = Enum.Material.Grass }, folder))
			end
		end
		for _, t in ipairs(plan.tufts) do
			if room() then
				soft(ball({ Name = "GfxTuft", Size = Vector3.new(t.size, t.size * 0.55, t.size), Position = Vector3.new(t.x, t.y + t.size * 0.2, t.z), Color = c3(t.color), Material = Enum.Material.Grass }, folder))
			end
		end
		for _, c in ipairs(plan.clusters) do
			if created + 1 + #c.flowers <= cap then
				soft(ball({ Name = "GfxTuft", Size = Vector3.new(c.size, c.size * 0.55, c.size), Position = Vector3.new(c.x, c.y + c.size * 0.2, c.z), Color = c3(c.color), Material = Enum.Material.Grass }, folder))
				for _, f in ipairs(c.flowers) do
					soft(ball({ Name = "GfxFlower", Size = Vector3.new(0.5, 0.5, 0.5), Position = Vector3.new(c.x + f.dx, c.y + c.size * 0.45 + 0.1, c.z + f.dz), Color = c3(f.color) }, folder))
				end
			end
		end
		stats = plan.stats
		Builder.groundStats = { created = created, plan = plan.stats }
		DebugLog.print("[Assets] sol vivant : " .. created .. " Parts (budget " .. cap .. ") : " .. plan.stats.pathPatches .. " dalles, " .. plan.stats.edges .. " bordures, " .. plan.stats.tufts .. " touffes, " .. plan.stats.clusters .. " grappes de fleurs")
	end)
	return created, stats
end

-- PASSE 4 DÉCOR : identité visuelle des zones (Shared/ZoneDecor, plan pur), budget SÉPARÉ Config.ZONE_DECOR.budgetParts. Appelé APRÈS le décor fin
-- et le relief, AVANT Builder.dressDecor (l'ancre arena_colosseum masque alors aussi ArenaPattern). Évite tout le décor déjà planifié (Placement,
-- Decor.plan avec les emprises des vendeurs, objets des domaines réellement posés, secrets, cabane) ; retire l'herbe du sol vivant sous les kits.
-- Les kits d'un domaine vont dans « ZoneDecor_<clé> » (masqué de loin avec le territoire, Culling.client) ; les autres dans « ZoneDecor ».
-- Retourne (Parts posées, kits posés).
Builder.ZONE_ROOTS = { BarnWalls = true, HayBale = true, ScarecrowPole = true, DeadTrunk = true, MushroomStem = true, Tombstone = true, WitchPond = true, ObsidianSpire = true, LavaPool = true }
function Builder.dressZones(_assets)
	local created, kits = 0, 0
	local okZ, errZ = pcall(function()
		local ZC = Config.ZONE_DECOR
		if not (ZC and ZC.enabled) then
			return
		end
		local world = workspace:FindFirstChild("World")
		if not world then
			return
		end
		for _, d in ipairs(world:GetChildren()) do
			if d.Name == "ZoneDecor" or d.Name:sub(1, 10) == "ZoneDecor_" then
				d:Destroy()
			end
		end
		local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
		local ZoneDecorMod = require(Shared:WaitForChild("ZoneDecor"))
		local DecorData = require(Shared:WaitForChild("DecorData"))
		local G = MapGeoMod.new(Config)
		local P = PlacementMod.new(Config)
		local avoid = {}
		local function push(x, z, r)
			avoid[#avoid + 1] = { x = x, z = z, r = r }
		end
		local plan = P.plan()
		for _, it in ipairs(plan.items) do
			push(it.x, it.z, it.r)
		end
		for _, t in ipairs(plan.forest) do
			push(t.x, t.z, t.r)
		end
		for _, it in ipairs(P.scenery(plan.items)) do
			push(it.x, it.z, it.r)
		end
		for _, it in ipairs(P.decor(plan.items)) do
			push(it.x, it.z, it.r)
		end
		local occupied = {}
		pcall(function()
			local SD = require(Shared:WaitForChild("SellersData"))
			occupied = SD.footprints(SD.layout(Config.Map2, require(Shared:WaitForChild("KioskData")), { decor = DecorData }))
		end)
		for _, f in ipairs(occupied) do
			push(f.x, f.z, f.r)
		end
		task.wait()
		local okD, dplan = pcall(DecorMod.plan, G, Config, DecorData, { placement = P, occupied = occupied })
		task.wait()
		if okD and dplan then
			for _, sl in ipairs(dplan.slots) do
				if not sl.anchor then
					push(sl.x, sl.z, sl.r)
				end
			end
		end
		for _, t in ipairs(G.terrs) do
			local folder = world:FindFirstChild(Config.territoryFolder(t.key))
			for _, d in ipairs(folder and folder:GetDescendants() or {}) do
				if d:IsA("BasePart") and Builder.ZONE_ROOTS[d.Name] then
					local sz = d.Size
					local r
					if d.Shape == Enum.PartType.Ball then
						r = sz.X / 2
					elseif d.Shape == Enum.PartType.Cylinder then
						r = math.max(sz.Y, sz.Z) / 2
					else
						r = math.sqrt(sz.X * sz.X + sz.Z * sz.Z) / 2
					end
					push(d.Position.X, d.Position.Z, r)
				end
			end
		end
		for _, sct in ipairs(Config.SECRETS or {}) do
			push(sct.x, sct.z, 6)
		end
		local zplan = ZoneDecorMod.plan(Config, G, { avoid = avoid, traps = TrapsMod, clear = MapGeoMod.PATH_CLEAR, budget = ZC.budgetParts, yield = function()
			task.wait()
		end })
		local folders = {}
		local function folderFor(k)
			local name = k.terr and ("ZoneDecor_" .. k.terr) or "ZoneDecor"
			if not folders[name] then
				local f = Instance.new("Folder")
				f.Name = name
				f.Parent = world
				folders[name] = f
			end
			return folders[name]
		end
		local h = { part = part }
		for _, k in ipairs(zplan.kits) do
			local parent = folderFor(k)
			for _, sp in ipairs(k.specs) do
				if created >= ZC.budgetParts then
					break
				end
				local p = Scenery.specPart(h, sp, parent)
				created = created + 1
				if sp.light then
					local l = Instance.new("PointLight")
					l.Range, l.Brightness, l.Color = sp.light.range, sp.light.brightness, c3(sp.light.color)
					l.Parent = p
				end
				if sp.fx then
					local e = Instance.new("ParticleEmitter")
					e.Texture = "rbxasset://textures/particles/smoke_main.dds"
					e.LightEmission = (sp.fx == "ember") and 0.8 or 0
					e.Color = ColorSequence.new(c3(sp.color))
					e.Rate = (sp.fx == "mist") and 3 or 4
					e.Lifetime = NumberRange.new(2, 4)
					e.Speed = NumberRange.new(0.5, (sp.fx == "smoke") and 4 or 1.5)
					e.Size = NumberSequence.new((sp.fx == "mist") and 5 or 1.4, (sp.fx == "mist") and 9 or 0.2)
					e.Transparency = NumberSequence.new((sp.fx == "mist") and 0.75 or 0.4, 1)
					e.Parent = p
				end
				if sp.label then
					local dl = sign(p, sp.label, Color3.fromRGB(255, 226, 150), 0, 220)
					dl.TextSize = 20
				end
			end
			kits = kits + 1
		end
		pcall(function() -- herbe et fleurs du sol vivant restées sous un kit : retirées (aucun chevauchement)
			local gg = world:FindFirstChild("GraphicsGround")
			if gg then
				for _, d in ipairs(gg:GetChildren()) do
					if (d.Name == "GfxTuft" or d.Name == "GfxFlower") and d:IsA("BasePart") and GraphicsMod.underSolid(zplan.kits, d.Position.X, d.Position.Z, 1.5) then
						d:Destroy()
					end
				end
			end
		end)
		Builder.zoneStats = { parts = created, kits = kits, byZone = zplan.byZone }
		DebugLog.print(("[Assets] identité des zones : %d kits, %d Parts (budget %d)"):format(kits, created, ZC.budgetParts))
	end)
	if not okZ then
		logWarn("Builder", "identité des zones : " .. tostring(errZ))
	end
	return created, kits
end

-- Chemins sinueux Blender (tuiles droites/virages bordés de pierres, touffes sur les bords) posés sur les polylignes de Config.Map2.paths ; les pavés
-- procéduraux (PathStone) proches d'une polyligne habillée sont retirés (jamais de superposition). Retourne (tuiles posées, Parts utilisées).
function Builder.dressPaths(assets)
	local tiles, used = 0, 0
	if not (Config.PATH_STYLE and Config.PATH_STYLE.blenderTiles) then -- REFONTE V3 : un seul langage de chemins (dalles procédurales de Config.PATH_STYLE)
		return 0, 0
	end
	pcall(function()
		local world = workspace:FindFirstChild("World")
		if not world then
			return
		end
		local A = Config.Assets
		local straight = assets.status and assets.status["m:paths.path_straight"]
		if not (straight and straight.ok) then
			return
		end
		local folder = Instance.new("Folder")
		folder.Name = "BlenderPaths"
		folder.Parent = world
		local P = PlacementMod.new(Config)
		local function cost(key)
			local st = assets.status["m:paths." .. key]
			return st and st.ok and st.parts or 0
		end
		local PL = Config.Map2.plaza
		local Gp = MapGeoMod.new(Config)
		for _, path in ipairs(Config.Map2.paths) do
			local poly = path.pts
			local plan = PlacementMod.pathTiles(poly, A.pathTile, A.pathWind)
			local placedHere, wanted = 0, 0
			for _, t in ipairs(plan.tiles) do
				local key = t.kind
				local c = cost(key)
				if c <= 0 and key == "path_curve" then
					key, c = "path_straight", cost("path_straight")
				end
				local onPlaza = math.sqrt((t.x - PL.x) ^ 2 + (t.z - PL.z) ^ 2) < PL.r -- la place est déjà pavée
				for bi = 1, #Gp.bases do -- VAGUE 1 : aucune tuile sous la plateforme d'une base (Parts gaspillées, invisibles)
					if Gp.distToBase(bi, t.x, t.z, Config.Map2.basePlatform / 2) <= 0 then
						onPlaza = true
					end
				end
				if not onPlaza and not (P.blocked(t.x, t.z, 2, { allowDomain = true, allowPlateau = true }) == "eau") then
					wanted = wanted + 1
					if c > 0 and used + c <= A.pathBudgetParts then
						local clone = assets.cloneModel("paths", key)
						if clone and assets.place(clone, t.x, t.z, t.rot, nil, folder, A.pathTile, (path.y or 0) + 0.2) then
							used, tiles, placedHere = used + c, tiles + 1, placedHere + 1
						end
					end
				end
			end
			local sc = cost("path_stones")
			for i, b in ipairs(plan.borders) do
				if sc > 0 and used + sc <= A.pathBudgetParts and i % 2 == 0 then -- une pierre sur deux : bordure aérée
					local clone = assets.cloneModel("paths", "path_stones")
					if clone and assets.place(clone, b.x, b.z, b.rot, A.pathBorderHeight, folder, nil, 0.08) then
						used = used + sc
					end
				end
			end
			if placedHere > 0 and placedHere == wanted then -- tout le tracé est habillé : les dalles procédurales de ce chemin sont retirées
				Builder.blenderPaths[path.name] = true -- lot graphismes : pas de dalles de variation sur un chemin dont les pavés sont remplacés
				for _, d in ipairs(world:GetDescendants()) do
					-- VAGUE 1 : seulement les dalles de CE chemin (attribut Path posé par Scenery.paths) : un chemin voisin qui croise ou longe celui-ci
				-- garde les siennes (avant : trous aux croisements, comme en (0, -140))
				if (d.Name == "PathStone" or d.Name == "PathJoint" or d.Name == "DirtPath") and d:IsA("BasePart") and d:GetAttribute("Path") == path.name then
						for k = 1, #poly - 1 do
							if PlacementMod.distToSegment(d.Position.X, d.Position.Z, poly[k][1], poly[k][2], poly[k + 1][1], poly[k + 1][2]) < A.pathWind + 6 then
								d:Destroy()
								break
							end
						end
					end
				end
			end
		end
	end)
	return tiles, used
end

-- Décor de village Blender sur la carte (tour, maisons à colombages, puits, pins hauts, rochers) : planifié par Placement.scenery, budget séparé.
-- Retourne (objets posés, Parts utilisées).
function Builder.dressScenery(assets)
	local placed, used = 0, 0
	pcall(function()
		local world = workspace:FindFirstChild("World")
		if not world then
			return
		end
		local folder = Instance.new("Folder")
		folder.Name = "BlenderVillage"
		folder.Parent = world
		local P = PlacementMod.new(Config)
		local dims = Config.Assets.sceneryDims
		for _, it in ipairs(P.scenery(P.plan().items)) do
			local st = assets.status and assets.status["m:scenery." .. it.kind]
			local cost = st and st.ok and st.parts or 0
			if cost > 0 and used + cost <= Config.Assets.sceneryBudgetParts then
				local clone = assets.cloneModel("scenery", it.kind)
				local d = dims[it.kind]
				if clone and assets.place(clone, it.x, it.z, it.rot, d.h, folder, d.len, it.y) then
					used, placed = used + cost, placed + 1
				end
			end
		end
	end)
	return placed, used
end

-- Panneaux de difficulté Blender (étoiles Etoile1..Etoile5 recolorées : or pour les étoiles acquises, gris sinon) à la place du panneau procédural.
function Builder.dressSigns(assets)
	local n = 0
	pcall(function()
		local world = workspace:FindFirstChild("World")
		if not world then
			return
		end
		for _, d in ipairs(world:GetDescendants()) do
			if d.Name == "DifficultyBoard" and d:IsA("BasePart") then
				local clone = assets.cloneModel("deco", "sign_stars")
				if clone then
					local stars = d:GetAttribute("Stars") or 1
					local pos = d.Position
					if setModel(clone, pos.X, pos.Y - 6.8, pos.Z, nil, Config.Assets.decoHeights.sign_stars, d.Parent, 0) then
						for _, q in ipairs(clone:GetDescendants()) do
							local idx = q:IsA("BasePart") and tonumber(AssetsMod.baseName(q.Name):match("^Etoile(%d)$"))
							if idx then
								q.Color = idx <= stars and Color3.fromRGB(255, 205, 70) or Color3.fromRGB(120, 120, 130)
							end
						end
						clone.Name = "StarSign"
						d.Transparency = 1
						n = n + 1
					end
				end
			end
		end
	end)
	return n
end

-- Lot 8B-décor : décor de carte des lots 15 à 17 (dôme de la halle, Grand Œuf, colisée, étals, arbres, lacs...). Decor.lua charge ses modèles par lots
-- parallèles (Assets.loadMany, clés m:decor.<famille>), pose chaque exemplaire en modèle ou en repli procédural dans World/BlenderDecor, jamais dans le disque
-- du kiosque (Config.Map2.kiosk). Retourne (exemplaires, Parts Blender, Parts de repli). Builder.refreshDecor reconstruit avec les modèles arrivés depuis.
local decorHandle = nil
function Builder.dressDecor(assets)
	local n, used, fallback = 0, 0, 0
	pcall(function()
		local world = workspace:FindFirstChild("World")
		local waited = 0
		while not world and waited < 30 do
			task.wait(0.25)
			waited = waited + 0.25
			world = workspace:FindFirstChild("World")
		end
		if not world then
			return
		end
		-- lot 16 : emprises des 8 vendeurs PNJ (SellersData.layout, mêmes calculs que Sellers.build) exclues du décor de carte
		local occupied = {}
		pcall(function()
			local Shared = game:GetService("ReplicatedStorage"):WaitForChild("Shared")
			local SD = require(Shared:WaitForChild("SellersData"))
			occupied = SD.footprints(SD.layout(Config.Map2, require(Shared:WaitForChild("KioskData")), { decor = require(Shared:WaitForChild("DecorData")) }))
		end)
		-- VAGUE 1 : colliders invisibles des arbres, rochers, puits et étals du décor (dans le dossier du décor : nettoyés avec lui ; compteurs remis
		-- à zéro à chaque construction par Decor, handle.colliders)
		local function collide(famName, clone, x, z, gy, rot, folder, counts)
			return AssetsMod.addCollider(famName, clone, x, z, gy, rot, folder, counts, Builder.colliderCounts) -- plafond commun avec dressWorld
		end
		decorHandle = DecorMod.build(world, MapGeoMod.new(Config), Config, { assets = assets, placement = PlacementMod.new(Config), root = world, warn = warn, occupied = occupied, collide = collide })
		Builder.decorColliderCounts = decorHandle.colliders
		pcall(function() -- PASSE 2 MONDE : touffes et fleurs du sol vivant restées SOUS un rocher du décor : retirées (chevauchement)
			local gg = world:FindFirstChild("GraphicsGround")
			if gg then
				for _, d in ipairs(gg:GetChildren()) do
					if (d.Name == "GfxTuft" or d.Name == "GfxFlower") and d:IsA("BasePart") and GraphicsMod.underSolid(decorHandle.items, d.Position.X, d.Position.Z, 1.5) then
						d:Destroy()
					end
				end
			end
		end)
		Builder.groundSafety(world) -- VAGUE 1 : étiquettes du décor (panneaux des chemins, arène) jamais sous le sol
		for _, l in ipairs(decorHandle.lines or {}) do
			DebugLog.print(l)
		end
		n, used, fallback = #decorHandle.items, decorHandle.used or 0, decorHandle.fallbackUsed or 0
	end)
	return n, used, fallback
end

function Builder.refreshDecor()
	if decorHandle then
		pcall(function()
			decorHandle = DecorMod.refresh(decorHandle)
		end)
	end
end

-- Relief en toile de fond (budget séparé reliefBudgetParts) : crête de falaises sur deux niveaux au nord de la carte (décor de fond, au-delà de la borne
-- nord), cascades, escaliers ; un mur invisible garde les joueurs hors de la crête. Retourne (pièces posées, Parts utilisées).
function Builder.dressRelief(assets)
	local n, used = 0, 0
	pcall(function()
		local world = workspace:FindFirstChild("World")
		local waited = 0
		while not world and waited < 30 do
			task.wait(0.25)
			waited = waited + 0.25
			world = workspace:FindFirstChild("World")
		end
		if not world then
			return
		end
		local folder = Instance.new("Folder")
		folder.Name = "BlenderRelief"
		folder.Parent = world
		local B = Config.Map2.bounds
		local budget = Config.Assets.reliefBudgetParts
		local function cost(key)
			local st = assets.status and assets.status["m:terrain." .. key]
			return (st and st.ok and st.parts) or nil
		end
		local function put(key, x, y0, z, span, height, rot)
			local c = cost(key)
			if not c or used + c > budget then
				return false
			end
			local clone = assets.cloneModel("terrain", key)
			if clone and setModel(clone, x, y0, z, span, height, folder, rot) then
				used = used + c
				n = n + 1
				return true
			end
			return false
		end
		if not cost("cliff_a") or Config.Assets.reliefRow == false then -- PASSE 2 MONDE : crête de falaises retirée (roche grise au bord du vide) ; lisière de collines (Scenery.relief)
			return
		end
		local zRow = B.z0 - 22 -- crête au nord, dans le décor de fond (au-delà de la borne nord de la zone jouable)
		-- mur invisible : les joueurs ne montent pas sur la crête (doublé par la borne de la carte)
		part({ Name = "ReliefWall", Size = Vector3.new(B.x1 - B.x0, 14, 1.5), Position = Vector3.new(0, 7, zRow + 8), Transparency = 1, CanCollide = true, CanQuery = false, CanTouch = false }, folder)
		local x = B.x0 + 20
		local k = 0
		while x <= B.x1 - 20 do
			local key = k % 3 == 2 and "cliff_b" or "cliff_a"
			put(key, x, 0, zRow, 16, nil, 180)
			x = x + 16
			k = k + 1
		end
		put("cliff_corner", B.x0 + 4, 0, zRow, 12, nil, 180)
		put("cliff_corner", x, 0, zRow, 12, nil, 180)
		-- deuxième niveau (terrasse supérieure) sur la partie centrale, dans la limite du budget
		local x2 = -200
		while x2 <= 200 and put(k % 2 == 0 and "cliff_a" or "cliff_b", x2, 8, zRow - 5, 16, nil, 180) do
			x2 = x2 + 16
			k = k + 1
		end
		-- cascades devant la crête et escaliers (décor de fond)
		for _, wx in ipairs({ -260, 90 }) do
			put("waterfall", wx, 0, zRow + 4, nil, 8, 180)
		end
		for _, sx in ipairs({ -300, 260 }) do
			put("stairs", sx, 0, zRow + 8, 8, nil, 180)
		end
	end)
	return n, used
end

-- Anime la herse de la salle d'après l'état de la porte procédurale (appelé 10 fois par seconde, ne change que sur changement d'état).
function Builder.animDoor(rec, open)
	local vis = rec.vis
	if vis and vis.last ~= open then
		vis.last = open
		vis.part.CFrame = vis.base * CFrame.new(0, open and 9 or 0, 0)
	end
end

-- Ouvre le couvercle du coffre final quelques secondes.
function Builder.openChest()
	local cv = builtCastle and builtCastle.chestVis
	if cv then
		cv.part.CFrame = cv.base * CFrame.Angles(-1.2, 0, 0)
		task.delay(4, function()
			if cv.part.Parent then
				cv.part.CFrame = cv.base
			end
		end)
	end
end

-- Habille les chevaliers du château avec guards.knight (hauteur Config.Assets.guardHeights.knight). Le pilote procédural devient invisible.
function Builder.dressKnights(assets)
	local n = 0
	pcall(function()
		local waited = 0
		while not builtCastle and waited < 30 do
			task.wait(0.25)
			waited = waited + 0.25
		end
		local parent = builtCastle and builtCastle.rooms[1] and builtCastle.rooms[1].door and builtCastle.rooms[1].door.Parent
		if not parent then
			return
		end
		for _, rec in ipairs(builtCastle.rooms) do
			for _, v in ipairs(rec.knights) do
				local clone = assets.cloneModel("guards", "knight")
				if clone then
					clone.Name = "CastleKnightModel"
					-- PNJ v2 : le garde (Config.Assets.modelsV2.guards.knight) remplace le chevalier à sa hauteur propre (attribut TargetHeight, 5 studs)
					local okH, th = pcall(function()
						return clone:GetAttribute("TargetHeight")
					end)
					local kh = (okH and type(th) == "number" and th > 0) and th or Config.Assets.guardHeights.knight
					if setModel(clone, v.part.Position.X, 0, v.wz, nil, kh, parent, 0) then
						local old = v.vis
						v.vis = { model = clone, off = CFrame.new(v.part.Position.X, 0, v.wz):ToObjectSpace(clone:GetPivot()) }
						if old and old.fallback and old.model then -- le modèle Blender remplace la silhouette de repli
							pcall(function()
								old.model:Destroy()
							end)
						end
						v.part.Transparency = 1
						n = n + 1
					end
				end
			end
		end
		pcall(function() -- mobs étape 3 : silhouette de repli pour chaque chevalier resté sans modèle Blender (absent, refusé, coupé)
			Builder.knightFallbacks(builtCastle)
		end)
	end)
	return n
end

-- Mobs, étape 3 : silhouette de repli du chevalier (sans modèle Blender) : jambes, ceinture, tronc, bras, casque à visière et plume, bouclier, lance
-- (hampe + pointe). Blocs lisses SmoothPlastic à couleur plate (palette de BLENDER_REQUESTS : armure 6E7280, corps 8E93A0, plume C8323C, bouclier
-- FFCD46), aucune sphère, ~4,5 studs de haut (lance un peu plus haute), devant vers -Z, pivot aux pieds (y = 0), dans l'emprise 3 x 3 du pilote.
-- Pièces ancrées, sans collision, requête ni contact : le pilote CastleKnight (3 x 6 x 3, logique, territoire, vitesse) n'est PAS modifié, il devient
-- seulement invisible ; le repli suit le pilote comme le modèle Blender (v.vis, Builder.animKnight).
Builder.KNIGHT_SHAPE = {
	{ "LegL", { 0.7, 1.6, 0.8 }, { -0.45, 0.8, 0 }, "armor" },
	{ "LegR", { 0.7, 1.6, 0.8 }, { 0.45, 0.8, 0 }, "armor" },
	{ "Belt", { 2.0, 0.3, 1.2 }, { 0, 1.65, 0 }, "dark" },
	{ "Torso", { 1.9, 1.8, 1.1 }, { 0, 2.5, 0 }, "body" },
	{ "ArmL", { 0.55, 1.6, 0.6 }, { -1.25, 2.45, 0 }, "armor" },
	{ "ArmR", { 0.55, 1.6, 0.6 }, { 1.25, 2.45, 0 }, "armor" },
	{ "Helmet", { 1.2, 1.1, 1.2 }, { 0, 3.9, 0 }, "armor" },
	{ "Visor", { 1.0, 0.2, 0.1 }, { 0, 3.95, -0.62 }, "dark" },
	{ "Plume", { 0.25, 0.45, 0.9 }, { 0, 4.6, 0.1 }, "plume" },
	{ "Shield", { 0.25, 1.6, 1.2 }, { -1.65, 2.4, -0.2 }, "shield" },
	{ "LanceShaft", { 0.2, 4.2, 0.2 }, { 1.6, 2.3, -0.3 }, "wood" },
	{ "LanceTip", { 0.3, 0.6, 0.3 }, { 1.6, 4.7, -0.3 }, "armor" },
}
Builder.KNIGHT_COLORS = { armor = { 110, 114, 128 }, body = { 142, 147, 160 }, dark = { 40, 40, 48 }, plume = { 200, 50, 60 }, shield = { 255, 205, 70 }, wood = { 139, 90, 43 } }

function Builder.knightModel()
	local model = Instance.new("Model")
	model.Name = "CastleKnightFallback"
	for _, d in ipairs(Builder.KNIGHT_SHAPE) do
		local c = Builder.KNIGHT_COLORS[d[4]]
		part({
			Name = d[1], CanCollide = false, CanQuery = false, CanTouch = false,
			Size = Vector3.new(d[2][1], d[2][2], d[2][3]), CFrame = CFrame.new(d[3][1], d[3][2], d[3][3]), Color = Color3.fromRGB(c[1], c[2], c[3]),
		}, model)
	end
	model.WorldPivot = CFrame.new(0, 0, 0) -- pivot aux pieds, au centre
	return model
end

-- Pose la silhouette de repli sur chaque chevalier du château encore SANS habillage (appelé par dressKnights après la tentative Blender : les Parts du repli
-- n'existent que si le modèle manque, jamais dans le budget de la carte au démarrage) ; le pilote devient invisible. Retourne le nombre posé.
function Builder.knightFallbacks(castle)
	local n = 0
	pcall(function()
		for _, rec in ipairs(castle and castle.rooms or {}) do
			for _, v in ipairs(rec.knights or {}) do
				local ok = v.vis == nil and pcall(function()
					local m = Builder.knightModel()
					local x = v.part.Position.X
					m:PivotTo(CFrame.new(x, 0, v.wz))
					m.Parent = v.part.Parent
					v.vis = { model = m, off = CFrame.new(), fallback = true }
					v.part.Transparency = 1
				end)
				if ok then
					n = n + 1
				end
			end
		end
	end)
	return n
end

-- Place le modèle du chevalier sur sa position et le tourne dans le sens de la marche (devant = -Z : vers +X = -90°).
function Builder.animKnight(v, x, z, dir, speed)
	local vis = v.vis
	if vis then
		local by, roll = GuardMod.walkPose(os.clock() + (v.wz or 0), speed or 8) -- rebond et roulis de marche
		vis.model:PivotTo(CFrame.new(x, by, z) * CFrame.Angles(0, dir > 0 and -math.pi / 2 or math.pi / 2, 0) * CFrame.Angles(0, 0, roll) * vis.off)
	end
end

-- Anime le modèle d'un piège d'après la position de son pilote procédural (appelé 10 fois par seconde par le château).
function Builder.animSpike(v, tipY, state)
	local vis = v.vis
	if vis and vis.last ~= state then
		vis.last = state
		vis.part.CFrame = vis.base * CFrame.new(0, tipY - 0.9, 0) -- le modèle est dessiné pics sortis
	end
end
function Builder.animBlade(v, angle)
	local vis = v.vis
	if vis then
		local c = vis.center
		vis.part.CFrame = CFrame.new(c) * CFrame.Angles(0, angle, 0) * CFrame.new(-c) * vis.base
	end
end
function Builder.animBall(v, x, y, z)
	local vis = v.vis
	if vis then
		vis.model:PivotTo(CFrame.new(x, y, z) * CFrame.Angles(0, 0, -x / math.max(0.5, vis.d / 2)))
	end
end

-- Habille les gardiens des domaines avec les modèles Blender chargés (guards.dog / wolf / bear). Retourne le nombre de gardiens remplacés.
function Builder.dressGuards(assets)
	local n = 0
	pcall(function()
		local waited = 0
		while #builtGuards == 0 and waited < 30 do
			task.wait(0.25)
			waited = waited + 0.25
		end
		for _, g in ipairs(builtGuards) do
			local kind = Config.Assets.guardKinds[g.rival]
			local clone = kind and assets.cloneModel("guards", kind)
			if clone and fitGuard(g.model, clone, Config.Assets.guardHeights[kind]) then
				n = n + 1
			end
		end
	end)
	return n
end

-- Mobs, étape 2 : repli procédural PROPRE À CHAQUE ANIMAL (le modèle Blender, quand il est chargé, remplace tout sauf Body : Builder.dressGuards).
-- Body (3 x 2,4 x 4,4, centre à 2,4 studs du sol) reste le repère inchangé (étiquette, pivot, déplacements) et devient invisible : la silhouette est faite de
-- blocs lisses à couleur plate (une pièce par membre, aucune sphère), pieds au sol (y = -2,4 dans le repère du gardien), devant vers -Z, sans collision,
-- requête ni contact (le comportement des gardiens ne dépend que de Body et de la position). Pièces : { nom, taille, position, couleur, rotation x, rotation z,
-- matière }. Couleurs de Config.RIVALS[i].color assombrie (corps) et des demandes de BLENDER_REQUESTS (collier, ventre, armure, yeux).
Builder.GUARD_SHAPES = {
	dog = { -- Gus : chien trapu, oreilles tombantes, collier rouge, queue courte relevée (2,5 de haut, ~4,4 de long)
		emoji = "🐕", height = 2.5,
		parts = {
			{ "Torso", { 2.6, 1.8, 3.4 }, { 0, -0.6, 0 }, "body" },
			{ "LegFL", { 0.7, 0.9, 0.7 }, { -0.8, -1.95, -1.1 }, "body" },
			{ "LegFR", { 0.7, 0.9, 0.7 }, { 0.8, -1.95, -1.1 }, "body" },
			{ "LegBL", { 0.7, 0.9, 0.7 }, { -0.8, -1.95, 1.1 }, "body" },
			{ "LegBR", { 0.7, 0.9, 0.7 }, { 0.8, -1.95, 1.1 }, "body" },
			{ "Head", { 1.8, 1.5, 1.5 }, { 0, -0.15, -2.1 }, "body" },
			{ "Snout", { 1.0, 0.7, 0.8 }, { 0, -0.45, -3.2 }, "light" },
			{ "Nose", { 0.45, 0.3, 0.2 }, { 0, -0.2, -3.7 }, "dark" },
			{ "EarL", { 0.35, 1.0, 0.7 }, { -1.05, -0.35, -2.0 }, "ear", 0, 0.25 },
			{ "EarR", { 0.35, 1.0, 0.7 }, { 1.05, -0.35, -2.0 }, "ear", 0, -0.25 },
			{ "Tail", { 0.35, 0.35, 1.0 }, { 0, 0.15, 1.95 }, "body", -0.7, 0 },
			{ "Collar", { 1.9, 0.3, 1.55 }, { 0, -0.95, -1.95 }, "collar" },
			{ "EyeL", { 0.3, 0.3, 0.1 }, { -0.45, 0.15, -2.87 }, "eye" },
			{ "EyeR", { 0.3, 0.3, 0.1 }, { 0.45, 0.15, -2.87 }, "eye" },
		},
		colors = { collar = { 200, 50, 60 }, eye = { 255, 60, 60 } },
	},
	wolf = { -- Mara : loup long et fin, museau long, oreilles pointues dressées, queue touffue à bout clair, ventre clair (3 de haut, ~6 de long)
		emoji = "🐺", height = 3,
		parts = {
			{ "Torso", { 2.0, 1.4, 4.6 }, { 0, -0.75, 0 }, "body" },
			{ "Belly", { 1.6, 0.3, 3.6 }, { 0, -1.5, 0 }, "belly" },
			{ "LegFL", { 0.55, 0.95, 0.55 }, { -0.65, -1.925, -1.6 }, "body" },
			{ "LegFR", { 0.55, 0.95, 0.55 }, { 0.65, -1.925, -1.6 }, "body" },
			{ "LegBL", { 0.55, 0.95, 0.55 }, { -0.65, -1.925, 1.6 }, "body" },
			{ "LegBR", { 0.55, 0.95, 0.55 }, { 0.65, -1.925, 1.6 }, "body" },
			{ "Head", { 1.3, 1.2, 1.4 }, { 0, 0.05, -2.75 }, "body" },
			{ "Snout", { 0.7, 0.5, 1.3 }, { 0, -0.15, -4.0 }, "body" },
			{ "Nose", { 0.4, 0.3, 0.2 }, { 0, -0.05, -4.72 }, "dark" },
			{ "EarL", { 0.4, 0.6, 0.3 }, { -0.4, 0.9, -2.6 }, "body", 0, 0.15 },
			{ "EarR", { 0.4, 0.6, 0.3 }, { 0.4, 0.9, -2.6 }, "body", 0, -0.15 },
			{ "Tail", { 0.7, 0.7, 2.0 }, { 0, -0.6, 3.1 }, "body", 0.45, 0 },
			{ "TailTip", { 0.6, 0.6, 0.5 }, { 0, -1.1, 4.05 }, "belly", 0.45, 0 },
			{ "EyeL", { 0.28, 0.22, 0.1 }, { -0.36, 0.3, -3.48 }, "eye" },
			{ "EyeR", { 0.28, 0.22, 0.1 }, { 0.36, 0.3, -3.48 }, "eye" },
		},
		colors = { belly = { 214, 214, 222 }, eye = { 255, 205, 70 } },
	},
	bear = { -- Zed : ours massif en armure, épaules larges, petites oreilles, queue courte (5 de haut, ~5 de large)
		emoji = "🐻", height = 5,
		parts = {
			{ "Torso", { 3.6, 2.8, 3.8 }, { 0, 0.2, 0 }, "body" },
			{ "Shoulders", { 4.2, 1.0, 1.6 }, { 0, 1.8, -0.9 }, "body" },
			{ "Armor", { 3.8, 1.3, 2.2 }, { 0, 0.85, 0.5 }, "armor", 0, 0, "metal" },
			{ "LegFL", { 1.1, 1.4, 1.1 }, { -1.15, -1.7, -1.2 }, "body" },
			{ "LegFR", { 1.1, 1.4, 1.1 }, { 1.15, -1.7, -1.2 }, "body" },
			{ "LegBL", { 1.1, 1.4, 1.1 }, { -1.15, -1.7, 1.2 }, "body" },
			{ "LegBR", { 1.1, 1.4, 1.1 }, { 1.15, -1.7, 1.2 }, "body" },
			{ "Head", { 2.0, 1.8, 1.8 }, { 0, 1.7, -2.45 }, "body" },
			{ "Snout", { 1.1, 0.8, 0.7 }, { 0, 1.25, -3.65 }, "light" },
			{ "Nose", { 0.5, 0.35, 0.2 }, { 0, 1.55, -4.05 }, "dark" },
			{ "EarL", { 0.6, 0.6, 0.35 }, { -0.8, 2.85, -2.3 }, "body" },
			{ "EarR", { 0.6, 0.6, 0.35 }, { 0.8, 2.85, -2.3 }, "body" },
			{ "Tail", { 0.6, 0.5, 0.4 }, { 0, 0.7, 2.1 }, "body" },
			{ "EyeL", { 0.32, 0.28, 0.1 }, { -0.5, 2.05, -3.4 }, "eye" },
			{ "EyeR", { 0.32, 0.28, 0.1 }, { 0.5, 2.05, -3.4 }, "eye" },
		},
		colors = { armor = { 110, 114, 128 }, eye = { 200, 50, 60 } },
	},
}

function Builder.guard(rivalIdx)
	local r = Config.RIVALS[rivalIdx]
	local col = r.color:Lerp(Color3.fromRGB(60, 40, 30), 0.6)
	local model = Instance.new("Model")
	model.Name = "Guard" .. rivalIdx
	local body = part({ Name = "Body", CanCollide = false, Size = Vector3.new(3, 2.4, 4.4), CFrame = CFrame.new(0, 0, 0), Color = col, Transparency = 1 }, model)
	model.PrimaryPart = body
	local kind = Config.Assets.guardKinds[rivalIdx] or "dog"
	local shape = Builder.GUARD_SHAPES[kind] or Builder.GUARD_SHAPES.dog
	local palette = {
		body = col, light = col:Lerp(Color3.new(1, 1, 1), 0.3), dark = Color3.fromRGB(30, 26, 26), ear = col:Lerp(Color3.new(0, 0, 0), 0.3),
	}
	for k, c in pairs(shape.colors) do
		palette[k] = Color3.fromRGB(c[1], c[2], c[3])
	end
	for _, d in ipairs(shape.parts) do
		local role = d[4]
		local glow = role == "eye"
		part({
			Name = d[1], CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = not glow,
			Size = Vector3.new(d[2][1], d[2][2], d[2][3]), CFrame = CFrame.new(d[3][1], d[3][2], d[3][3]) * CFrame.Angles(d[5] or 0, 0, d[6] or 0),
			Color = palette[role] or col, Material = glow and Enum.Material.Neon or (d[7] == "metal" and Enum.Material.Metal or Enum.Material.SmoothPlastic),
		}, model)
	end
	if r.gentle then -- anneau de vision au sol (disque jaune translucide de la portée de vue) : on voit jusqu'où Gus repère
		part({ Name = "VisionRing", Size = Vector3.new(0.1, r.viewDist * 2, r.viewDist * 2), CFrame = CFrame.new(0, -2.25, 0) * CFrame.Angles(0, 0, math.pi / 2), Shape = Enum.PartType.Cylinder, Color = Color3.fromRGB(255, 220, 90), Material = Enum.Material.SmoothPlastic, Transparency = 0.8, CanCollide = false, CanQuery = false }, model)
	end
	model:SetAttribute("Kind", kind)
	local s = sign(body, shape.emoji .. " Gardien de " .. r.name, Color3.fromRGB(255, 120, 120), 4, 220, { alwaysOnTop = true, maxDist = 60 })
	s.TextSize = 14
	return model
end

---------------------------------------------------------------- Éclairage
-- Ambiance « jour doré » : toutes les valeurs viennent de Config.LIGHTING (une palette chaude pour toute la carte ; le client Ambience glisse d'une zone à l'autre).
-- Le serveur applique la zone « hub » (village et place) : soleil chaud, brume légère, bloom discret, étalonnage doux.
function Builder.setupLighting()
	local L = Config.LIGHTING
	local z, g = L.zones.hub, L.global
	Lighting.ClockTime = z.clock
	Lighting.Brightness = g.Brightness
	Lighting.Ambient = c3(z.ambient)
	Lighting.OutdoorAmbient = c3(z.outdoor)
	Lighting.ColorShift_Top = c3(g.ColorShift_Top)
	Lighting.EnvironmentDiffuseScale = g.EnvironmentDiffuseScale
	Lighting.EnvironmentSpecularScale = g.EnvironmentSpecularScale
	Lighting.ShadowSoftness = g.ShadowSoftness
	Lighting.GlobalShadows = g.GlobalShadows

	local function effect(class, name, props)
		local e = Lighting:FindFirstChild(name)
		if not e then
			e = Instance.new(class)
			e.Name = name
			e.Parent = Lighting
		end
		for k, v in pairs(props) do
			e[k] = v
		end
		return e
	end

	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atm then
		atm = Instance.new("Atmosphere")
		atm.Parent = Lighting
	end
	atm.Density = z.density -- brouillard léger : les lointains se fondent dans le ciel
	atm.Offset = 0.25
	atm.Color = c3(z.atmo)
	atm.Decay = c3(z.decay)
	atm.Glare = z.glare
	atm.Haze = z.haze

	effect("BloomEffect", "ChipeBloom", { Intensity = z.bloom.intensity, Size = z.bloom.size, Threshold = z.bloom.threshold })
	effect("SunRaysEffect", "ChipeSunRays", { Intensity = L.sunRays.intensity, Spread = L.sunRays.spread })
	effect("ColorCorrectionEffect", "ChipeGrade", { Saturation = z.grade.saturation, Contrast = z.grade.contrast, Brightness = z.grade.brightness, TintColor = c3(z.tint) })
end

---------------------------------------------------------------- Grand Œuf de l'énigme (ancien Grand Nid ; REFONTE lot 2 : place à l'est de la place du marché)
-- Les noms (GrandNid, RuneStone, RiddleBoard), tags (RuneStone) et attributs (Kind, Idx) lus par le serveur et le client sont conservés.
function Builder.monument(parent)
	local gold = Color3.fromRGB(255, 214, 120)
	local E = Config.Map2.bigEgg
	local ox, oz = E.x, E.z
	part({ Name = "BigEggPlace", Size = Vector3.new(0.2, E.r * 2, E.r * 2), CFrame = CFrame.new(ox, 0.48, oz) * CFrame.Angles(0, 0, math.pi / 2), Shape = Enum.PartType.Cylinder, Color = Color3.fromRGB(190, 176, 150), Material = Enum.Material.Cobblestone, CanCollide = false }, parent)
	part({ Name = "MonumentBase", Size = Vector3.new(1.4, 17, 17), CFrame = CFrame.new(ox, 0.8, oz) * CFrame.Angles(0, 0, math.pi / 2), Shape = Enum.PartType.Cylinder, Color = Color3.fromRGB(176, 160, 128), Material = Enum.Material.Slate }, parent)
	part({ Name = "MonumentStep", Size = Vector3.new(0.8, 12, 12), CFrame = CFrame.new(ox, 1.7, oz) * CFrame.Angles(0, 0, math.pi / 2), Shape = Enum.PartType.Cylinder, Color = Color3.fromRGB(130, 116, 92), Material = Enum.Material.Slate }, parent)
	local egg = Instance.new("Part")
	egg.Name = "GrandNid"
	egg.Anchored = true
	egg.Size = Vector3.new(E.h * 0.72, E.h, E.h * 0.72)
	local eggY = 2.1 + E.h / 2
	egg.CFrame = CFrame.new(ox, eggY, oz)
	egg.Color = gold
	egg.Material = Enum.Material.Metal
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = egg
	local glow = Instance.new("PointLight")
	glow.Color = gold
	glow.Range = 32
	glow.Brightness = 1.5
	glow.Parent = egg
	local sparks = Instance.new("ParticleEmitter")
	sparks.Texture = SPARK
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 235, 160))
	sparks.Rate = 8
	sparks.Lifetime = NumberRange.new(2, 3.5)
	sparks.Speed = NumberRange.new(1, 3)
	sparks.Acceleration = Vector3.new(0, 2, 0)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	sparks.Parent = egg
	egg.Parent = parent
	local ew = E.h * 0.36
	for k, c in ipairs({ { 0, 0.42, -0.98, 0.3 }, { 0.15, 0.05, -1, -0.5 }, { -0.14, -0.28, -0.97, 0.6 } }) do -- fissures lumineuses (face nord)
		part({ Name = "Crack" .. k, Size = Vector3.new(0.35, 3.6, 0.35), CFrame = CFrame.new(ox + c[1] * ew, eggY + c[2] * E.h / 2, oz + c[3] * ew) * CFrame.Angles(0, 0, c[4]), Color = Color3.fromRGB(255, 248, 200), Material = Enum.Material.Neon, CanCollide = false }, parent)
	end
	-- Quatre runes cardinales (Nord = côté des rivaux). Chaque joueur règle ses propres runes : le symbole affiché est local au client
	-- (étiquette « Label » modifiée côté client), l'état est tenu par le serveur.
	for k, rs in ipairs(Config.Map2.runeStones) do -- ordre N, E, S, O (= Config.RUNE_DIRECTIONS)
		local x, z = rs.x, rs.z
		local stone = part({ Name = "RuneStone", Size = Vector3.new(2.4, 5, 1.2), CFrame = CFrame.lookAt(Vector3.new(x, 2.7, z), Vector3.new(ox, 2.7, oz)), Color = Color3.fromRGB(110, 104, 96), Material = Enum.Material.Slate }, parent)
		stone:SetAttribute("Idx", k)
		CollectionService:AddTag(stone, "RuneStone")
		part({ Name = "RuneGlow", Size = Vector3.new(1.1, 3.4, 0.2), CFrame = stone.CFrame * CFrame.new(0, 0.2, -0.65), Color = gold, Material = Enum.Material.Neon, CanCollide = false }, parent)
		local lbl = sign(stone, "?", Color3.fromRGB(255, 240, 190), 4.4, 120)
		lbl.TextSize = 44
		local pr = Instance.new("ProximityPrompt")
		pr.ActionText = "Tourner la rune"
		pr.ObjectText = "Rune du " .. Config.RUNE_DIRECTIONS[k]
		pr.HoldDuration = 0
		pr.MaxActivationDistance = 9
		pr.RequiresLineOfSight = false
		pr:SetAttribute("Kind", "Rune")
		pr:SetAttribute("Idx", k)
		pr.Parent = stone
	end
	-- Valider la combinaison en touchant le Grand Nid
	local confirm = Instance.new("ProximityPrompt")
	confirm.ActionText = "Poser la combinaison"
	confirm.ObjectText = "Grand Œuf"
	confirm.HoldDuration = 0.5
	confirm.MaxActivationDistance = 14
	confirm.RequiresLineOfSight = false
	confirm:SetAttribute("Kind", "RuneConfirm")
	confirm.Parent = egg
	-- Panneau de l'énigme de Mère Poule (texte mis à jour chaque jour par le serveur), lisible des deux côtés
	local bx, bz = ox + 16, oz + 14
	local board = part({ Name = "RiddleBoard", Size = Vector3.new(12, 4.6, 0.5), Position = Vector3.new(bx, 3.8, bz), Color = Color3.fromRGB(120, 84, 56), Material = Enum.Material.WoodPlanks }, parent)
	part({ Name = "RiddlePostL", Size = Vector3.new(0.7, 4, 0.7), Position = Vector3.new(bx - 5.4, 2, bz), Color = Color3.fromRGB(90, 60, 40), Material = Enum.Material.Wood }, parent)
	part({ Name = "RiddlePostR", Size = Vector3.new(0.7, 4, 0.7), Position = Vector3.new(bx + 5.4, 2, bz), Color = Color3.fromRGB(90, 60, 40), Material = Enum.Material.Wood }, parent)
	local labels = {}
	for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
		local sg = Instance.new("SurfaceGui")
		sg.Face = face
		sg.CanvasSize = Vector2.new(720, 300)
		sg.LightInfluence = 0
		sg.Adornee = board
		sg.Parent = board
		local title = Instance.new("TextLabel")
		title.BackgroundTransparency = 1
		title.Size = UDim2.new(1, 0, 0, 56)
		title.Font = FONT
		title.TextSize = 40
		title.TextColor3 = gold
		title.Text = "📜 La berceuse du Grand Œuf"
		title.Parent = sg
		local body = Instance.new("TextLabel")
		body.BackgroundTransparency = 1
		body.Position = UDim2.fromOffset(16, 60)
		body.Size = UDim2.new(1, -32, 1, -64)
		body.Font = Enum.Font.GothamMedium
		body.TextSize = 29
		body.TextWrapped = true
		body.TextColor3 = Color3.fromRGB(255, 244, 220)
		body.TextYAlignment = Enum.TextYAlignment.Top
		body.Text = "Parle à la Mère Poule 🐔 : trouve ses 4 plumes dorées, règle les 4 runes, puis chante la berceuse. Un nouveau défi chaque jour !" -- texte fixe : les indices sont sur les plumes (lot 6)
		body.Parent = sg
		labels[#labels + 1] = body
	end
	local result = { labels = labels, center = Vector3.new(ox, eggY, oz) }
	local t = sign(egg, "✨ Le Grand Œuf ✨\nRéveille la Couvée, Chipeur !", gold, E.h / 2 + 3, 340)
	t.TextSize = 20
	return result
end

---------------------------------------------------------------- Mère Poule (gardienne du Grand Nid, guide de l'histoire)
-- Les parties de la tête portent un nom préfixé « Hen » : le client les fait picorer (Animations.client.lua) et la cinématique
-- d'introduction la met en scène (ancre « hen » = tag Hen).
function Builder.hen(parent)
	local white, red, orange, dark = Color3.fromRGB(250, 248, 240), Color3.fromRGB(235, 60, 60), Color3.fromRGB(255, 170, 40), Color3.fromRGB(30, 28, 32)
	local model = Instance.new("Model")
	model.Name = "MerePoule"
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent -- cinématiques et énigme : toujours présente côté client
	local body = ball({ Name = "Body", Size = Vector3.new(4, 4, 4), CFrame = CFrame.new(0, 0, 0), Color = white }, model)
	model.PrimaryPart = body
	part({ Name = "Tail", Size = Vector3.new(1.2, 2.2, 0.6), CFrame = CFrame.new(0, 0.8, 2.1) * CFrame.Angles(-0.5, 0, 0), Color = white, CanCollide = false }, model)
	for _, side in ipairs({ -1, 1 }) do
		part({ Name = "Wing", Size = Vector3.new(0.3, 2, 2.2), CFrame = CFrame.new(side * 2.05, 0, 0.2) * CFrame.Angles(0, 0, side * 0.15), Color = Color3.fromRGB(238, 232, 220), CanCollide = false }, model)
		part({ Name = "Leg", Size = Vector3.new(0.3, 1.3, 0.3), CFrame = CFrame.new(side * 0.8, -2.5, 0), Color = orange, CanCollide = false }, model)
		part({ Name = "Foot", Size = Vector3.new(0.9, 0.2, 1.1), CFrame = CFrame.new(side * 0.8, -3.15, -0.3), Color = orange, CanCollide = false }, model)
		ball({ Name = "HenEye" .. (side < 0 and "L" or "R"), Size = Vector3.new(0.38, 0.38, 0.38), CFrame = CFrame.new(side * 0.6, 2.55, -2.6), Color = dark }, model)
	end
	ball({ Name = "HenHead", Size = Vector3.new(2.3, 2.3, 2.3), CFrame = CFrame.new(0, 2.3, -1.7), Color = white }, model)
	part({ Name = "HenComb", Size = Vector3.new(0.5, 0.9, 1.2), CFrame = CFrame.new(0, 3.6, -1.7), Color = red, CanCollide = false }, model)
	part({ Name = "HenBeak", Size = Vector3.new(0.8, 0.5, 0.9), CFrame = CFrame.new(0, 2.15, -3.0), Color = orange, CanCollide = false }, model)
	ball({ Name = "HenWattle", Size = Vector3.new(0.6, 0.8, 0.5), CFrame = CFrame.new(0, 1.6, -2.8), Color = red }, model)
	local label = sign(body, "🐔 Mère Poule\nGardienne du Grand Œuf", Color3.fromRGB(255, 220, 140), 5.5, 260)
	label.TextSize = 17
	-- Lot 6 : « Parler » ouvre le dialogue de l'énigme (le serveur choisit la réplique selon l'étape du joueur et envoie son identifiant).
	local talk = Instance.new("ProximityPrompt")
	talk.ActionText = "Parler"
	talk.ObjectText = "Mère Poule"
	talk.HoldDuration = 0
	talk.MaxActivationDistance = Config.HEN.talkDistance - 2
	talk.RequiresLineOfSight = false
	talk:SetAttribute("Kind", "HenTalk")
	talk.Parent = body
	model:SetAttribute("Seed", 3)
	CollectionService:AddTag(model, "Hen")
	local H, E = Config.Map2.hen, Config.Map2.bigEgg
	model:PivotTo(CFrame.lookAt(Vector3.new(H.x, 3.2, H.z), Vector3.new(E.x, 3.2, E.z))) -- regarde le Grand Œuf
	model.Parent = parent
	return model
end

-- Plume dorée de l'énigme (lot 6) : UNE Part néon (visible de tous), ramassée PAR JOUEUR (le serveur tient le masque `puzzle.feathers` ; le client cache la plume
-- de celui qui l'a prise). Déplacée chaque jour par le serveur (HenQuest) ; l'émetteur d'étincelles est coupé : le client l'allume à moins de 40 studs.
function Builder.feather(parent, dir)
	local f = part({ Name = "Feather", Size = Vector3.new(0.3, 3.4, 1.3), Color = Color3.fromRGB(255, 214, 90), Material = Enum.Material.Neon, CanCollide = false, CanQuery = false }, parent)
	f:SetAttribute("Dir", dir)
	CollectionService:AddTag(f, "Feather")
	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "Sparkle"
	sparks.Texture = SPARK
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 240, 170))
	sparks.Rate = 14
	sparks.Lifetime = NumberRange.new(1, 1.8)
	sparks.Speed = NumberRange.new(1, 3)
	sparks.SpreadAngle = Vector2.new(180, 180)
	sparks.LightEmission = 1
	sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 0) })
	sparks.Enabled = false
	sparks.Parent = f
	local glow = Instance.new("PointLight")
	glow.Color = Color3.fromRGB(255, 214, 90)
	glow.Range = 10
	glow.Brightness = 1.2
	glow.Parent = f
	local pr = Instance.new("ProximityPrompt")
	pr.ActionText = "Ramasser"
	pr.ObjectText = "Plume dorée"
	pr.HoldDuration = 0.5
	pr.MaxActivationDistance = Config.HEN.pickupDistance
	pr.RequiresLineOfSight = false
	pr:SetAttribute("Kind", "Feather")
	pr:SetAttribute("Dir", dir)
	pr.Parent = f
	return f
end

---------------------------------------------------------------- Monde
local PLOT_COLORS = {
	Color3.fromRGB(255, 120, 120), Color3.fromRGB(255, 180, 80), Color3.fromRGB(255, 230, 90), Color3.fromRGB(140, 230, 110),
	Color3.fromRGB(80, 220, 200), Color3.fromRGB(90, 170, 255), Color3.fromRGB(170, 130, 255), Color3.fromRGB(255, 130, 220),
	Color3.fromRGB(235, 235, 235), Color3.fromRGB(170, 190, 160),
}
Builder.PLOT_COLORS = PLOT_COLORS

local function tree(pos, parent, rng)
	local s = rng:NextNumber(0.85, 1.3)
	part({ Name = "Trunk", Size = Vector3.new(2 * s, 8 * s, 2 * s), Position = pos + Vector3.new(0, 4 * s, 0), Color = Color3.fromRGB(110, 78, 50), Material = Enum.Material.Wood }, parent)
	local dark, light = Color3.fromRGB(62, 142, 68), Color3.fromRGB(92, 178, 86)
	ball({ Name = "Leaves", Size = Vector3.new(11 * s, 11 * s, 11 * s), Position = pos + Vector3.new(0, 11 * s, 0), Color = dark, Material = Enum.Material.Grass }, parent)
	ball({ Name = "Leaves", Size = Vector3.new(7 * s, 7 * s, 7 * s), Position = pos + Vector3.new(3.2 * s, 9.2 * s, 1.5 * s), Color = light, Material = Enum.Material.Grass }, parent)
	ball({ Name = "Leaves", Size = Vector3.new(6 * s, 6 * s, 6 * s), Position = pos + Vector3.new(-2.8 * s, 14 * s, -1 * s), Color = light, Material = Enum.Material.Grass }, parent)
end

local function torch(pos, parent)
	part({ Name = "TorchPost", Size = Vector3.new(0.8, 5, 0.8), Position = pos + Vector3.new(0, 2.5, 0), Color = Color3.fromRGB(90, 60, 40), Material = Enum.Material.Wood }, parent)
	local head = ball({ Name = "TorchHead", Size = Vector3.new(1.3, 1.3, 1.3), Position = pos + Vector3.new(0, 5.4, 0), Color = Color3.fromRGB(255, 150, 60), Material = Enum.Material.Neon }, parent)
	local fire = Instance.new("Fire")
	fire.Size = 3
	fire.Heat = 6
	fire.Color = Color3.fromRGB(255, 170, 70)
	fire.SecondaryColor = Color3.fromRGB(255, 90, 30)
	fire.Parent = head
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 170, 90)
	l.Range = 18
	l.Brightness = 1.2
	l.Parent = head
end

-- Décale de dy toutes les Parts d'un dossier (contenu d'un territoire posé sur le plateau du château).
local function liftFolder(folder, dy)
	if dy == 0 then
		return
	end
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CFrame = d.CFrame + Vector3.new(0, dy, 0)
		end
	end
end

-- Retourne { plots, nests, treadmill, guards, treadmillContains, partCount, ... }
-- REFONTE (lot 2) : carte Config.Map2 (700 x 500) : place du marché au centre, 5 bases tournées vers la place, territoires de Config.TERR,
-- château sur plateau au nord-est, arène au sud-ouest, lacs, rivières en polylignes. Géométrie dérivée : MapGeo.
function Builder.build()
	local world = Instance.new("Folder")
	world.Name = "World"
	world.Parent = workspace

	local old = workspace:FindFirstChild("Baseplate")
	if old then
		old:Destroy()
	end
	for _, c in ipairs(workspace:GetChildren()) do
		if c:IsA("SpawnLocation") then
			c:Destroy()
		end
	end

	Builder.setupLighting()
	local M2 = Config.Map2
	local G = MapGeoMod.new(Config)
	local P = PlacementMod.new(Config, MapGeoMod)

	-- Sol (herbe : zone jouable + décor de fond), bornes, collines, forêts --------------------------
	part({ Name = "Ground", Size = Vector3.new(M2.backdrop.w, 2, M2.backdrop.d), Position = Vector3.new(0, -1, 0), Color = Color3.fromRGB(92, 160, 82), Material = Enum.Material.Grass }, world)
	local sceneryHelpers = { part = part, ball = ball, tree = tree, torch = torch, sign = sign }
	local sceneryParts = 0
	local function deco(name, fn)
		local okS, countS = pcall(fn)
		if okS then
			sceneryParts += countS or 0
		else
			logWarn("Builder", "décor « " .. name .. " » : " .. tostring(countS))
		end
	end
	deco("relief", function()
		local savedYield = PlacementMod.yield -- la carte se construit d'un bloc (pas de pause) : le serveur n'est prêt qu'après
		PlacementMod.yield = nil
		local okF, forest = pcall(P.forest)
		if Config.GRAPHICS.enabled and okF and forest then -- lot graphismes : forme, taille et teinte de chaque arbre procédural (mêmes Parts qu'avant)
			local okS, styles, stats = pcall(GraphicsMod.styleForest, Config, forest)
			if okS then
				sceneryHelpers.forestStyle = styles
				Builder.forestStyleStats = stats
			end
		end
		local okPl, planT = pcall(P.plan) -- PASSE 2 MONDE : les thèmes des domaines évitent les cabanes du plan (Scenery : h.planItems)
		if okPl and planT then
			sceneryHelpers.planItems = planT.items
		end
		PlacementMod.yield = savedYield
		return Scenery.relief(sceneryHelpers, world, Config, okF and forest or {})
	end)
	deco("plaza", function()
		return Scenery.plaza(sceneryHelpers, world, Config)
	end)

	local monument = Builder.monument(world)
	local henModel = Builder.hen(world)

	local result = { plots = {}, nests = {}, guards = {}, riddleLabels = monument.labels, monumentCenter = monument.center, geo = G, hen = henModel, folder = world }

	-- Territoires (Config.TERR) : nids, postes des gardiens, décor, barrière des zones verrouillées, panneau de difficulté ---------------
	local gIndex = {} -- numéro du gardien dans son rival (Guard<rival>_<j>)
	for _, t in ipairs(G.terrs) do
		local folder = Instance.new("Folder")
		local riv = t.rival > 0 and Config.RIVALS[t.rival] or nil
		folder.Name = Config.territoryFolder(t.key)
		folder:SetAttribute("Territory", t.key)
		folder.Parent = world
		local y0 = G.groundY(t.x, t.z)
		local nestRival = riv and t.rival or 1 -- enclos sauvage : rattaché au domaine de Gus (toujours ouvert), poids propres (Config.TERR.wild)
		local color = riv and riv.color or Color3.fromRGB(200, 170, 110)
		local hedged = false
		if riv then
			-- PASSE 2 MONDE : plus de disque teinté aux couleurs du rival (orange, rouge) ; une haie basse (Scenery.enclosure) borde le domaine
			local _ = color
			local okE, nE = pcall(Scenery.enclosure, sceneryHelpers, t, folder, Config, G)
			hedged = okE and (nE or 0) > 0
			if okE then
				sceneryParts += nE or 0
			else
				logWarn("Builder", "haie du territoire " .. t.key .. " : " .. tostring(nE))
			end
			-- RETOURS STUDIO 4 : torches et panneau hors du chemin et de l'approche (MapGeo.entryProps, pur et testé), au niveau du sol de l'entrée
			-- (avant : ± 4 et + 8 en X, plantés dans le sentier de Gus ouest ; sous le plateau à Zed)
			local ep = G.entryProps(t)
			for _, tp in ipairs(ep.torches) do
				torch(Vector3.new(tp[1], G.groundY(tp[1], tp[2]) - y0, tp[2]), folder) -- relatif : le dossier est relevé de y0 (liftFolder)
			end
			-- REFONTE V3 : UN seul panneau par territoire, à son entrée (nom, étoiles, gardiens) ; l'ancien mât à drapeau planté dans le territoire est retiré
			local dx, dz = ep.sign.x, ep.sign.z
			local sy = G.groundY(dx, dz) - y0 -- relatif : le dossier est relevé de y0 (liftFolder)
			local count = #t.posts
			local post = part({ Name = "DifficultySign", Size = Vector3.new(0.8, 6, 0.8), Position = Vector3.new(dx, sy + 3, dz), Color = Color3.fromRGB(110, 76, 46), Material = Enum.Material.Wood, CanCollide = false }, folder)
			local board = part({ Name = "DifficultyBoard", Size = Vector3.new(7, 3, 0.5), CFrame = CFrame.lookAt(Vector3.new(dx, sy + 6.8, dz), Vector3.new(dx + ep.sign.fx, sy + 6.8, dz + ep.sign.fz)), Color = Color3.fromRGB(70, 50, 36), Material = Enum.Material.WoodPlanks, CanCollide = false }, folder)
			local dl = sign(board, riv.emoji .. " " .. riv.name .. "\n" .. string.rep("⭐", riv.stars) .. string.rep("☆", 5 - riv.stars) .. " · " .. count .. " gardien" .. (count > 1 and "s" or ""), Color3.fromRGB(255, 220, 120), 0, 200)
			dl.TextSize = 16
			post.Anchored = true
			board:SetAttribute("Stars", riv.stars)
			local theme = Scenery[Config.Map.zoneKeys[t.rival]]
			if theme then
				local okS, countS = pcall(theme, sceneryHelpers, t, folder, Random.new(100 + t.rival * 7 + #t.key), 0)
				if okS then
					sceneryParts += countS
				else
					logWarn("Builder", "décor du territoire " .. t.key .. " : " .. tostring(countS))
				end
			end
			local zone = Config.ZONES[t.rival]
			if zone and zone.chapter > 0 then
				-- Barrière du territoire verrouillé. Elle est solide pour tous ; le client la rend traversable (localement) dès que le
				-- joueur a réussi le chapitre requis. Le serveur refuse de toute façon tout vol dans une zone verrouillée.
				-- PASSE 2 MONDE : plus de grand cylindre rouge néon translucide autour du domaine ; la barrière solide est INVISIBLE (attribut Steady :
				-- le client ne la fait plus pulser) et ce qu'on voit est la haie basse et, à l'entrée, un portail de bois fermé (Scenery.enclosure).
				-- Sans haie (citadelle de Zed : le plateau et ses remparts la bordent), la barrière reste à peine visible, gris pierre (jamais un mur invisible).
				local gateT = hedged and 1 or 0.85
				-- PASSE 3 MONDE : sur le plateau du château (Zed), le disque de la barrière ne dépasse plus de la falaise (rayon r + 1 = 39 : il sortait de
				-- 4 studs côté sud, plaque grise translucide de 12 de haut au pied de la falaise) ; ailleurs inchangé (Builder.gateDiameter, pur)
				local gd = Builder.gateDiameter(t, M2.castle)
				local gate = part({ Name = "ZoneGate", Size = Vector3.new(12, gd, gd), CFrame = CFrame.new(t.x, 6, t.z) * CFrame.Angles(0, 0, math.pi / 2), Shape = Enum.PartType.Cylinder, Color = hedged and Color3.fromRGB(96, 70, 46) or Color3.fromRGB(150, 146, 136), Material = Enum.Material.SmoothPlastic, Transparency = gateT, CastShadow = false }, folder)
				gate:SetAttribute("Rival", t.rival)
				gate:SetAttribute("Chapter", zone.chapter)
				gate:SetAttribute("Steady", true)
				gate:SetAttribute("BaseT", gateT)
				CollectionService:AddTag(gate, "ZoneGate")
				sign(gate, "🔒 " .. zone.name .. "\nHistoire : chapitre " .. zone.chapter, Color3.fromRGB(255, 226, 180), 10, 300)
				for _, d in ipairs(folder:GetChildren()) do
					if d.Name == "ZoneGateDoor" and d:IsA("BasePart") then -- vantail du portail de bois : s'efface aussi quand le domaine s'ouvre
						d:SetAttribute("Rival", t.rival)
						d:SetAttribute("Chapter", zone.chapter)
						d:SetAttribute("Steady", true)
						d:SetAttribute("BaseT", 0)
						CollectionService:AddTag(d, "ZoneGate")
					end
				end
			end
		else
			-- enclos sauvage : clôture basse ouverte au sud, sans gardien
			local W = M2.wildPen
			for _, r in ipairs({ { 0, -W.d / 2, W.w, 0.4 }, { -W.w / 2, 0, 0.4, W.d }, { W.w / 2, 0, 0.4, W.d } }) do
				part({ Name = "PenRail", Size = Vector3.new(r[3], 0.5, r[4]), Position = Vector3.new(t.x + r[1], 2, t.z + r[2]), Color = Color3.fromRGB(140, 104, 70), Material = Enum.Material.Wood }, folder)
			end
			for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
				part({ Name = "PenPost", Size = Vector3.new(0.7, 3, 0.7), Position = Vector3.new(t.x + c[1] * W.w / 2, 1.5, t.z + c[2] * W.d / 2), Color = Color3.fromRGB(120, 88, 58), Material = Enum.Material.Wood }, folder)
			end
			local pole = part({ Name = "Sign", Size = Vector3.new(0.8, 6, 0.8), Position = Vector3.new(t.x - W.w / 2 - 2, 3, t.z + W.d / 2), Color = Color3.fromRGB(90, 60, 40), Material = Enum.Material.Wood }, folder)
			sign(pole, "🧺 Enclos sauvage\nÀ chiper sans gardien !", Color3.fromRGB(255, 230, 150), 5, 240)
		end
		for ni, np in ipairs(t.nests or {}) do
			local nx, nz = np[1], np[2]
			-- RETOURS STUDIO 4 : l'œuf du nid repose dans la paille (Builder.nestEggY) au sol DU NID (G.groundY) ; avant il était centré à 3,2 studs du
			-- sol et flottait de 0,8 à 1,3 stud au-dessus de la paille. Tertre et paille : relatifs au dossier, relevé ensuite de y0 (liftFolder).
			local ny = G.groundY(nx, nz)
			local dy = ny - y0
			-- VAGUE 1 : tertre POSÉ sur l'herbe (centre 0,35, épaisseur 0,7 : bas à 0 ; avant il flottait de 0,65), paille dessus (0,72)
			local mound = part({ Name = "Nest", Size = Vector3.new(0.7, 6, 6), CFrame = CFrame.new(nx, dy + 0.35, nz) * CFrame.Angles(0, 0, math.pi / 2), Shape = Enum.PartType.Cylinder, Color = Color3.fromRGB(120, 84, 56), Material = Enum.Material.Wood, CanCollide = false }, folder)
			part({ Name = "NestStraw", Size = Vector3.new(0.3, 4.4, 4.4), CFrame = CFrame.new(nx, dy + Builder.NEST_STRAW_Y, nz) * CFrame.Angles(0, 0, math.pi / 2), Shape = Enum.PartType.Cylinder, Color = Color3.fromRGB(226, 196, 120), Material = Enum.Material.Fabric, CanCollide = false }, folder)
			Scenery.marker(sceneryHelpers, Vector3.new(nx, dy + 0.5 + ni * 0.06, nz), folder, "✋", 8) -- hauteurs distinctes : nids proches (enclos sauvage) sans z-fighting
			sceneryParts += 1
			local ground = Vector3.new(nx, ny, nz)
			result.nests[#result.nests + 1] = { rival = nestRival, terr = t.key, weights = (not riv) and t.data.weights or nil, pos = ground + Vector3.new(0, Builder.nestEggY(Config.TIER_COUNT), 0), ground = ground, mound = mound, folder = folder, egg = nil, rt = math.random() * 6 }
		end
		-- gardiens : un par poste ; territoire = disque du territoire (clampToDisc), patrouille de ± patrolHalf autour du poste
		for _, post in ipairs(t.posts) do
			gIndex[t.rival] = (gIndex[t.rival] or 0) + 1
			local j = gIndex[t.rival]
			local gx, gz = post[1], post[2]
			local g = Builder.guard(t.rival)
			g.Name = "Guard" .. t.rival .. "_" .. j
			g:SetAttribute("Territory", t.key)
			g.Parent = folder
			builtGuards[#builtGuards + 1] = { model = g, rival = t.rival }
			local inner = t.r - Config.GUARD.territoryMargin
			local dPost = math.sqrt((gx - t.x) ^ 2 + (gz - t.z) ^ 2)
			local patrolHalf = math.max(4, math.min(12, inner - dPost))
			result.guards[#result.guards + 1] = {
				model = g, rival = t.rival, terr = t.key, tx = t.x, tz = t.z, clampR = math.max(inner, dPost + patrolHalf + 0.5), patrolHalf = patrolHalf,
				cx = gx, patrolZ = gz, pos = Vector3.new(gx, 2.4, gz), dir = ((t.rival + j) % 2 == 0) and -1 or 1, state = "patrol", cd = 0, lost = 0,
			}
			g:PivotTo(CFrame.new(gx, 2.4, gz))
		end
		-- contenu posé sur le sol réel (plateau du château pour la cour de Zed)
		liftFolder(folder, y0)
		if y0 ~= 0 then
			for _, g in ipairs(result.guards) do
				if g.terr == t.key then
					g.pos = g.pos + Vector3.new(0, y0, 0)
				end
			end
		end
	end

	-- Terrain d'entraînement (ancienne piste ; clé `train` inchangée ; mission Monde : plus de piste mobile ni de rayures) : une dalle de pierre
	-- immobile, quatre bornes aux coins et un panneau ; on s'entraîne en COURANT dessus (même gain qu'avant : Main.fastTick).
	do
		local T = M2.track
		local track = part({ Name = "TrainingTrack", Size = Vector3.new(T.w, 1, T.d), Position = Vector3.new(T.x, 0.6, T.z), Color = Color3.fromRGB(150, 146, 134), Material = Enum.Material.Cobblestone }, world)
		for _, cx in ipairs({ -T.w / 2, T.w / 2 }) do
			for _, cz in ipairs({ -T.d / 2, T.d / 2 }) do
				part({ Name = "TrainingPost", Size = Vector3.new(1.2, 2.4, 1.2), Position = Vector3.new(T.x + cx, 1.7, T.z + cz), Color = Color3.fromRGB(255, 210, 63), Material = Enum.Material.Neon }, world)
			end
		end
		local pole = part({ Name = "TreadSign", Size = Vector3.new(1, 8, 1), Position = Vector3.new(T.x + T.w / 2 + 3, 4, T.z + T.d / 2 - 2), Color = Color3.fromRGB(90, 60, 40), Material = Enum.Material.Wood }, world)
		sign(pole, "🏃 TERRAIN D'ENTRAÎNEMENT\nCours dessus pour gagner en vitesse !", Color3.fromRGB(255, 220, 90), 6, 300)
		result.treadmill = { cf = track.CFrame, size = track.Size }
	end

	-- Carrousel d'œufs (mission Monde) au centre de la place. Décor + sélection ; la rotation est faite côté client (tag EggCarouselEgg, voir Animations).
	Builder.carousel(world)
	Builder.securityDesk(world) -- REFONTE V3 : comptoir de sécurité au marché (achats des modules de protection)

	-- Bases des joueurs : façade (-Z local) tournée vers la place, spawn devant ---------------------------
	local N = Config.PLOT_COUNT
	local half = M2.basePlatform / 2
	for i = 1, N do
		local pc = PLOT_COLORS[(i - 1) % #PLOT_COLORS + 1]
		local b = G.bases[(i - 1) % #G.bases + 1]
		local pos = Vector3.new(b.x, 0, b.z)
		local cf = CFrame.lookAt(pos, Vector3.new(M2.plaza.x, 0, M2.plaza.z)) -- l'avant (-Z) regarde la place
		local model = Instance.new("Model")
		model.Name = "Plot" .. i
		model.Parent = world
		local plat = part({ Name = "Platform", Size = Vector3.new(half * 2, 1, half * 2), CFrame = cf * CFrame.new(0, 0.5, 0), Color = Color3.fromRGB(62, 112, 88):Lerp(pc, 0.15), Material = Enum.Material.Concrete }, model)
		for _, e in ipairs({ { 0, -half + 0.5, half * 2, 1 }, { 0, half - 0.5, half * 2, 1 }, { -half + 0.5, 0, 1, half * 2 }, { half - 0.5, 0, 1, half * 2 } }) do -- liseré néon aux couleurs de la base
			part({ Name = "Edge", Size = Vector3.new(e[3], 0.25, e[4]), CFrame = cf * CFrame.new(e[1], 1.1, e[2]), Color = pc, Material = Enum.Material.Neon, CanCollide = false }, model)
		end
		for _, c in ipairs({ { -half + 1, -half + 1 }, { half - 1, -half + 1 }, { -half + 1, half - 1 }, { half - 1, half - 1 } }) do -- lampadaires
			part({ Name = "LampPost", Size = Vector3.new(0.9, 7, 0.9), CFrame = cf * CFrame.new(c[1], 4.5, c[2]), Color = Color3.fromRGB(50, 52, 60), Material = Enum.Material.Metal }, model)
			ball({ Name = "Lamp", Size = Vector3.new(1.8, 1.8, 1.8), CFrame = cf * CFrame.new(c[1], 8.4, c[2]), Color = Color3.fromRGB(255, 235, 170), Material = Enum.Material.Neon }, model)
		end
		-- VAGUE 1 : marche d'accès devant la plateforme (ressaut de 1 stud coupé en deux demi-marches), dans l'axe du spawn et des routes
		part({ Name = "BaseStep", Size = Vector3.new(16, 0.5, 2.4), CFrame = cf * CFrame.new(0, 0.25, -half - 1.2), Color = Color3.fromRGB(62, 112, 88):Lerp(pc, 0.15), Material = Enum.Material.Concrete }, model)
		local glow = Instance.new("PointLight")
		glow.Color = Color3.fromRGB(255, 235, 190)
		glow.Range = 45
		glow.Brightness = 0.7
		glow.Parent = plat

		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "Spawn"
		spawn.Anchored = true
		spawn.Neutral = true
		spawn.Duration = 0
		spawn.Size = Vector3.new(6, 0.4, 6)
		spawn.CFrame = cf * CFrame.new(0, 1.2, -M2.spawnForward)
		spawn.Color = pc
		spawn.Material = Enum.Material.Neon
		spawn.Transparency = 0.4
		spawn.Parent = model

		local pads = {}
		for idx = 1, Config.SLOTS_MAX do
			local lx, lz = Config.padLocal(idx)
			local frame = part({ Name = "PadFrame" .. idx, Size = Vector3.new(8.8, 0.3, 8.8), CFrame = cf * CFrame.new(lx, 1.12, lz), Color = pc, Material = Enum.Material.Neon, CanCollide = false }, model)
			local pad = part({ Name = "Pad" .. idx, Size = Vector3.new(8, 0.4, 8), CFrame = cf * CFrame.new(lx, 1.2, lz), Color = Color3.fromRGB(255, 255, 255), Transparency = 0.7, CanCollide = false }, model)
			local lockText = sign(pad, "🔒", Color3.new(1, 1, 1), 2.5, 80)
			pads[idx] = { part = pad, lock = lockText.Parent, frame = frame, content = nil }
			if Config.Map.pedestals and Builder.pedestalVisible(1) then
				sceneryParts += Scenery.pedestal(sceneryHelpers, (cf * CFrame.new(lx, Builder.PEDESTAL_Y, lz)).Position, model, nil, 8.6, true)
			end
		end
		if Config.Map.pedestals and Builder.pedestalVisible(1) then
			pcall(function() -- lot modèles texturés : chaque dalle de piédestal rattachée au pad le plus proche (masquée si le pad est déplacé dans une maison)
				for _, c in ipairs(model:GetChildren()) do
					if c.Name == "PedestalSlab" then
						local lp = cf:PointToObjectSpace(c.Position)
						local best, bd = nil, 2
						for idx = 1, Config.SLOTS_MAX do
							local lx, lz = Config.padLocal(idx)
							local dd = math.abs(lp.X - lx) + math.abs(lp.Z - lz)
							if dd < bd then
								best, bd = idx, dd
							end
						end
						if best and pads[best] then
							pads[best].slab = c
						end
					end
				end
			end)
		end

		local board = part({ Name = "Board", Size = Vector3.new(1, 7, 1), CFrame = cf * CFrame.new(17, 4.5, -25), Color = Color3.fromRGB(90, 60, 40), Material = Enum.Material.Wood }, model) -- lot 5 : le panneau passe devant (les emplacements occupent désormais tout le centre)
		local plank = part({ Name = "Plank", Size = Vector3.new(18, 4.2, 0.7), CFrame = cf * CFrame.new(17, 8.6, -25.4), Color = Color3.fromRGB(120, 84, 56), Material = Enum.Material.WoodPlanks }, model)
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Front -- face -Z de la planche = côté place
		sg.CanvasSize = Vector2.new(720, 168)
		sg.LightInfluence = 0
		sg.Adornee = plank
		sg.Parent = plank
		local nameLabel = Instance.new("TextLabel")
		nameLabel.BackgroundTransparency = 1
		nameLabel.Size = UDim2.fromScale(1, 1)
		nameLabel.Font = FONT
		nameLabel.TextScaled = true
		nameLabel.TextColor3 = pc
		nameLabel.TextStrokeTransparency = 0.3
		nameLabel.Text = "Base libre"
		nameLabel.Parent = sg
		board.Name = "BoardPole"

		builtPlots[i] = { spawn = spawn }
		result.plots[i] = { model = model, cf = cf, pads = pads, spawn = spawn, nameLabel = nameLabel, owner = nil, platform = plat, color = pc, index = i }
	end

	-- Chemins, eau, château, arène, secrets (chaque bloc est isolé : une erreur de décor ne bloque jamais le jeu)
	deco("paths", function()
		return Scenery.paths(sceneryHelpers, world, Config, G)
	end)
	deco("rivers", function()
		return Scenery.rivers(sceneryHelpers, world, Config, G)
	end)
	deco("lakes", function()
		return Scenery.lakes(sceneryHelpers, world, Config, G)
	end)
	local doorPos = nil
	deco("castlePlateau", function()
		local count, door = Scenery.castlePlateau(sceneryHelpers, world, Config, G)
		doorPos = door
		return count
	end)
	deco("castle", function()
		-- PASSE 3 MONDE : les salles à pièges (hors carte, à l'est) vont dans le dossier CastleRun, masqué de loin côté client (Culling.offMapZones) ;
		-- l'entrée posée à la porte du donjon (portique, invite, tableau des temps) reste dans World, visible sur la carte
		local run = Instance.new("Folder")
		run.Name = "CastleRun"
		run.Parent = world
		local cw, cn = Scenery.castle(sceneryHelpers, run, Castle, doorPos)
		for _, c in ipairs(run:GetChildren()) do
			if Builder.CASTLE_ENTRY_PARTS[c.Name] then
				c.Parent = world
			end
		end
		result.castle = cw
		builtCastle = cw
		return cn
	end)
	deco("arena", function()
		return Scenery.arena(sceneryHelpers, world, Config)
	end)
	deco("secrets", function()
		return Scenery.secrets(sceneryHelpers, world, Config, G)
	end)

	-- Retour Studio (refonte v3) : plus de voyages rapides (portails de la rose, tapis de retour, arches « Retour à la base ») ; tout se rejoint à
	-- pied par les routes, et le menu Plus garde un bouton « Retour à ma base » (Main : actions.toBase, validé par le serveur).

	-- Pièges des territoires (REFONTE lot 4) : le plan vient de Traps.layout (pur, dérivé de Config.TERR) ; < 40 Parts au total. Le serveur (Main) les anime.
	result.traps = { layouts = {}, lights = {}, plates = {}, gate = nil, parts = 0 }
	do
		local function addPart(props, parent)
			props.CanCollide = props.CanCollide == true
			result.traps.parts += 1
			return part(props, parent)
		end
		for _, key in ipairs(Config.TERR_ORDER) do
			local L = TrapsMod.layout(Config, key)
			if L then
				result.traps.layouts[key] = L
				local folder = Instance.new("Folder")
				folder.Name = "Traps_" .. key
				folder.Parent = world
				local gy = G.groundY(L.cx, L.cz)
				for _, b in ipairs(L.bells) do
					local len = math.sqrt((b.bx - b.ax) ^ 2 + (b.bz - b.az) ^ 2)
					for _, e in ipairs({ { b.ax, b.az }, { b.bx, b.bz } }) do
						addPart({ Name = "BellPost", Size = Vector3.new(0.5, 3.4, 0.5), Position = Vector3.new(e[1], gy + 1.7, e[2]), Color = Color3.fromRGB(110, 76, 46), Material = Enum.Material.Wood }, folder)
					end
					local wire = addPart({ Name = "BellWire", Size = Vector3.new(0.12, 0.12, len), CFrame = CFrame.lookAt(Vector3.new(b.x, gy + 2.7, b.z), Vector3.new(b.bx, gy + 2.7, b.bz)), Color = Color3.fromRGB(255, 214, 90), Material = Enum.Material.Metal }, folder)
					sign(wire, "🔔", Color3.fromRGB(255, 226, 120), 1.2, 60)
				end
				for _, m in ipairs(L.mud) do
					addPart({ Name = "MudPuddle", Size = Vector3.new(0.15, m.r * 2, m.r * 2), CFrame = CFrame.new(m.x, gy + 0.3, m.z) * CFrame.Angles(0, 0, math.pi / 2), Shape = Enum.PartType.Cylinder, Color = Color3.fromRGB(88, 62, 42), Material = Enum.Material.Mud }, folder)
				end
				for plIdx, pl in ipairs(L.plates) do
					local plate = addPart({ Name = "AlarmPlate", Size = Vector3.new(0.25, pl.r * 2, pl.r * 2), CFrame = CFrame.new(pl.x, gy + 0.32, pl.z) * CFrame.Angles(0, 0, math.pi / 2), Shape = Enum.PartType.Cylinder, Color = Color3.fromRGB(150, 60, 60), Material = Enum.Material.Metal }, folder)
					result.traps.plates[#result.traps.plates + 1] = { part = plate, key = key, index = plIdx }
				end
				for liIdx, l in ipairs(L.lights) do
					addPart({ Name = "LanternPole", Size = Vector3.new(0.6, 5.2, 0.6), Position = Vector3.new(l.x, gy + 2.6, l.z), Color = Color3.fromRGB(70, 70, 78), Material = Enum.Material.Metal }, folder)
					local beam = addPart({ Name = "LanternBeam", Size = Vector3.new(0.5, 0.5, l.range), Position = Vector3.new(l.x, gy + 5.2, l.z + l.range / 2), Color = Color3.fromRGB(255, 240, 160), Material = Enum.Material.Neon, Transparency = 0.55 }, folder)
					result.traps.lights[#result.traps.lights + 1] = { part = beam, key = key, index = liIdx, light = l, y = gy + 5.2 }
				end
			end
		end
		-- herse de la cour de Zed : la Part CourtGate de Scenery (levée, sans collision) devient une vraie herse de la hauteur du mur, animée par le serveur
		for _, d in ipairs(world:GetDescendants()) do
			if d.Name == "CourtGate" and d:IsA("BasePart") then
				d.Size = Vector3.new(d.Size.X, 8, d.Size.Z)
				result.traps.gate = { part = d, baseCF = d.CFrame, lift = -1 }
				break
			end
		end
	end

	local total = 0
	for _, d in ipairs(world:GetDescendants()) do
		if d:IsA("BasePart") then
			total += 1
		end
	end
	result.partCount = total
	result.sceneryParts = sceneryParts
	if total > Config.Map.budgetParts then
		logWarn("Builder", "budget mobile dépassé : " .. total .. " Parts (budget " .. Config.Map.budgetParts .. "). Réduis le décor (Scenery) ou Config.Map.budgetParts.")
	else
		DebugLog.print("[Builder] carte construite : " .. total .. " Parts (budget " .. Config.Map.budgetParts .. ")")
	end

	result.treadmillContains = function(p)
		local rel = result.treadmill.cf:PointToObjectSpace(p)
		local s = result.treadmill.size
		return math.abs(rel.X) <= s.X / 2 and math.abs(rel.Z) <= s.Z / 2 and rel.Y > 0 and rel.Y < 8
	end
	result.groundFixes = Builder.groundSafety(world) -- VAGUE 1 : aucune étiquette ni aucun panneau sous le sol

	return result
end

---------------------------------------------------------------- Effets
-- Explosion de particules + flash lumineux à l'éclosion (disparaît seule).
function Builder.burst(position, color, count, big)
	local anchor = Instance.new("Part")
	anchor.Name = "Burst"
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.Transparency = 1
	anchor.Size = Vector3.new(1, 1, 1)
	anchor.Position = position
	local e = Instance.new("ParticleEmitter")
	e.Texture = SPARK
	e.Color = ColorSequence.new(color, Color3.new(1, 1, 1))
	e.LightEmission = 1
	e.Lifetime = NumberRange.new(0.8, 1.6)
	e.Speed = NumberRange.new(big and 14 or 8, big and 32 or 18)
	e.SpreadAngle = Vector2.new(180, 180)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, big and 1.8 or 1), NumberSequenceKeypoint.new(1, 0) })
	e.Rate = 0
	e.Parent = anchor
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = big and 26 or 14
	l.Brightness = big and 6 or 3
	l.Parent = anchor
	anchor.Parent = workspace
	e:Emit(count)
	local ring = Instance.new("Part")
	ring.Name = "Shockwave"
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.3, 3, 3)
	ring.CFrame = CFrame.new(position - Vector3.new(0, 2.4, 0)) * CFrame.Angles(0, 0, math.pi / 2)
	ring.Color = color
	ring.Material = Enum.Material.Neon
	ring.Transparency = 0.2
	ring:SetAttribute("Big", big == true)
	CollectionService:AddTag(ring, "Shockwave") -- animée côté client
	ring.Parent = workspace
	game:GetService("Debris"):AddItem(ring, 1.5)
	game:GetService("TweenService"):Create(l, TweenInfo.new(0.7), { Brightness = 0 }):Play()
	game:GetService("Debris"):AddItem(anchor, 2.5)
end

-- Œuf qui vole vers le joueur qui vient de le prendre (animé côté client grâce au tag FlyEgg).
function Builder.flyEgg(tier, fromPos, userId)
	local egg = Builder.egg(tier, true)
	egg.Name = "FlyEgg"
	egg.CFrame = CFrame.new(fromPos)
	egg:SetAttribute("Target", userId)
	egg:SetAttribute("Start", fromPos)
	CollectionService:AddTag(egg, "FlyEgg")
	egg.Parent = workspace
	game:GetService("Debris"):AddItem(egg, 1.2)
	return egg
end

-- Pet suiveur : version miniature d'un pet, sans étiquette.
-- Aura d'une rareté élevée : cercle runique, particules, pilier de lumière (voir Scenery.aura), détruite seule. Retourne true si créée.
function Builder.aura(position, color, tier, secret)
	local style = Config.auraStyle(tier, secret, false)
	if not style then
		return false
	end
	local ok, anchor = pcall(function()
		local a = Scenery.aura({ part = part, ball = ball }, position, workspace, style, color)
		CollectionService:AddTag(a, "AuraFx")
		return a
	end)
	if not ok then
		return false
	end
	game:GetService("Debris"):AddItem(anchor, style.seconds)
	return true
end

-- Nid sous un œuf (paille : plateau, bord, brins) ; remplacé par le modèle Blender NidOeufs si disponible. Retourne le nombre de Parts du repli.
-- Protection Blender de l'œuf d'un emplacement selon la rareté (nid à barrière, dôme de verre, cage, cristaux) : mise à la largeur cible, vitre du dôme
-- translucide, lumière proportionnelle à la rareté. `budget` = { used = n } (Parts de protection déjà posées dans la base). Retourne le nombre de Parts
-- posées ou nil (repli : nid procédural). Ne lève jamais d'erreur.
function Builder.eggGuard(position, parent, tier, budget)
	if not eggAssets or not eggAssets.cloneModel then
		return nil
	end
	local key = Config.eggGuardKey(tier)
	local st = eggAssets.status and eggAssets.status["m:eggguard." .. key]
	local cost = (st and st.ok and st.parts) or 0
	if cost <= 0 or (budget and budget.used + cost > Config.Assets.eggGuardBudgetPerBase) then
		return nil
	end
	local clone = eggAssets.cloneModel("eggguard", key)
	if not clone then
		return nil
	end
	local ok, count = eggAssets.place(clone, position.X, position.Z, 0, nil, parent, Config.Assets.eggGuardWidth[key], position.Y)
	if not ok then
		return nil
	end
	pcall(function()
		clone.Name = "EggGuard"
		local glow = Config.eggGuardGlow(tier)
		local tint = Config.TIERS[math.min(math.max(tier, 1), #Config.TIERS)].color
		local first
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				first = first or d
				if AssetsMod.baseName(d.Name) == "Dome_Verre" then
					d.Transparency = 0.7
					d.Material = Enum.Material.Glass
					d.Color = d.Color:Lerp(tint, 0.35)
					d.CastShadow = false
				end
			end
		end
		if first then
			local l = Instance.new("PointLight")
			l.Name = "RarityGlow"
			l.Color = tint
			l.Brightness = glow.brightness
			l.Range = glow.range
			l.Parent = first
		end
	end)
	if budget then
		budget.used = budget.used + (count or cost)
	end
	pcall(function()
		parent:SetAttribute("GuardParts", count or cost) -- relu par clearPad pour rendre le budget à la base
	end)
	return count or cost
end

function Builder.nest(position, parent, tier, budget)
	if tier and Builder.eggGuard(position, parent, tier, budget) then
		return 0
	end
	-- modèle Blender NidOeufs s'il est chargé (cloné, jamais rechargé), sinon nid de paille procédural
	local clone = eggAssets and eggAssets.cloneProp and eggAssets.cloneProp("nest")
	if clone then
		local ok = eggAssets.place(clone, position.X, position.Z, 0, Config.Assets.propsHeight.nest, parent, nil, position.Y)
		if ok then
			return 0
		end
	end
	local ok, n = pcall(Scenery.nest, { part = part, ball = ball }, position, parent)
	return ok and n or 0
end

-- Pose les accessoires Blender sur la carte une fois chargés (arbres, sapins, rochers, buissons, cabanes, barrières, ponts) avec un budget de Parts :
-- le placement s'arrête dès que Config.Assets.propsBudgetParts serait dépassé. Positions déterministes, hors domaines, secrets, rivières et bases.
-- Retourne le nombre de Parts posées. Ne lève jamais d'erreur (tout sous pcall) ; rien n'est posé si les modèles sont absents (la carte reste procédurale).
function Builder.dressWorld(assets)
	local total, placed = 0, 0
	local ok = pcall(function()
		local world = workspace:FindFirstChild("World")
		local waited = 0
		while not world and waited < 30 do -- la carte est construite en parallèle : on l'attend (30 s au plus)
			task.wait(0.25)
			waited = waited + 0.25
			world = workspace:FindFirstChild("World")
		end
		if not world then
			return
		end
		local folder = Instance.new("Folder")
		folder.Name = "BlenderProps"
		folder.Parent = world
		-- VAGUE 1 : colliders invisibles (tronc des arbres, rochers, cabanes) dans un dossier à part : les budgets de Parts du décor restent inchangés
		local colliders = Instance.new("Folder")
		colliders.Name = "PropColliders"
		colliders.Parent = world
		Builder.colliderCounts = {}
		-- Pose PLANIFIÉE (Placement) : grille, empreintes sans recouvrement, rien dans l'eau ni sur un chemin, cabanes face à leur domaine, barrières
		-- alignées, ponts centrés sur leurs rivières et plus longs qu'elles.
		local plan = PlacementMod.new(Config).plan()
		local huts, treeIdx, fences = 0, 0, 0
		-- Lot graphismes : style (modèle + classe de taille) de chaque arbre, jamais deux styles identiques à moins de minSameDist studs (voir Graphics.assignStyles)
		local styleOf = {}
		if Config.GRAPHICS.enabled then
			pcall(function()
				local trees = {}
				for _, it in ipairs(plan.items) do
					if it.kind == "tree" or it.kind == "fir" then
						trees[#trees + 1] = it
					end
				end
				local classes = #Config.GRAPHICS.trees.sizeClasses
				local keys, stats = GraphicsMod.assignStyles(trees, function(it)
					return GraphicsMod.blenderKeys(PlacementMod.treePool(Config, it.kind, it.x, it.z), classes)
				end, Config.GRAPHICS.trees.minSameDist)
				for i, it in ipairs(trees) do
					styleOf[it] = keys[i]
				end
				Builder.treeStyleStats = stats
			end)
		end
		local function put(key, x, z, rot, length, gy, style)
			if total + (Config.Assets.propsMaxParts[key] or 0) > Config.Assets.propsBudgetParts then
				return
			end
			local clone, height = nil, Config.Assets.propsHeight[key]
			if key == "bridge" then
				clone = assets.cloneModel("props", "bridge_rail") -- pont à rampes (repli : pont simple)
			elseif key == "hut" then
				huts = huts + 1
				local alt = huts % 2 == 1 and "hut_big" or "hut_small"
				clone = assets.cloneModel("props", alt)
				height = clone and Config.Assets.targetHeights[alt] or height
			end
			if key == "fence" then
				fences = fences + 1
				clone = assets.cloneModel("props", fences % 4 == 0 and "fence_gate" or "fence_corner") -- barrières Blender (le catalogue d'accessoires reste le repli)
			end
			if key == "tree" or key == "fir" then
				treeIdx = treeIdx + 1
				local variant = PlacementMod.treeVariant(Config, key, x, z, treeIdx)
				local sizeMul, jitter = 1, Config.Assets.treeScaleJitter
				if style then -- style choisi par Graphics.assignStyles (modèle de la zone, classe de taille) : remplace la variante par rang
					local sty = GraphicsMod.blenderStyle(Config, style)
					variant, sizeMul, jitter = sty.model, sty.scale, Config.GRAPHICS.trees.scaleJitter
				end
				local st = assets.status and assets.status["m:trees." .. variant]
				local vc = st and st.ok and st.parts or Config.Assets.propsMaxParts[key]
				if st and st.ok and total + vc <= Config.Assets.propsBudgetParts then
					clone = assets.cloneModel("trees", variant)
					if clone then
						height = (Config.Assets.treeHeights[variant] or height) * sizeMul * PlacementMod.jitter(x, z, jitter)
					end
				end
			end
			clone = clone or assets.cloneProp(key)
			if not clone then
				return
			end
			local okPlace, count = assets.place(clone, x, z, rot, height, folder, length, gy)
			if okPlace then
				total = total + count
				placed = placed + 1
				AssetsMod.addCollider(key, clone, x, z, gy or 0, rot, colliders, Builder.colliderCounts, Builder.decorColliderCounts)
				if key == "fence" then
					pcall(Builder.tagGate, clone)
				end
			end
		end
		for _, it in ipairs(plan.items) do
			put(it.kind, it.x, it.z, it.rot, nil, it.y, styleOf[it])
		end
		if Config.Assets.bridgeModel == true then -- PASSE 4 DÉCOR : désactivé (le modèle se superposait au pont procédural de Shared/BridgeKit)
			for _, b in ipairs(plan.bridges) do
				put("bridge", b.x, b.z, b.rot, b.length)
			end
		end
	end)
	return ok and total or 0, placed
end

Builder.FOLLOW_LIFT = 0.8 -- VAGUE 1 : le client place le pivot d'un suiveur à racine - 2,2 (~0,8 au-dessus du sol) : le bas d'un modèle Blender y touche le sol
function Builder.follower(petIdx, sizeIdx, mutIdx, form)
	local model = Builder.pet(petIdx, sizeIdx, mutIdx, form) -- idée 2 : forme 2 (agrandie de visualScale avant la réduction à 0,45)
	-- RELATIVE (audit modèles) : ScaleTo(0.45) ABSOLU annulait la mise à la taille d'un modèle Blender (échelle posée par fitHeight) : un FBX livré
	-- 30 studs de haut, ramené à ~1,7 (échelle ~0,06), repassait à 0,45 x 30 = 13,5 studs (pet suiveur géant). Pet procédural : échelle 1, inchangé.
	model:ScaleTo(model:GetScale() * Config.PET_CEILING.followerK) -- 0,45 x la hauteur posée (lot taille : Config.petHeight « follower »)
	-- LOT TAILLE : plafond ABSOLU du suiveur (Config.petCeiling « follower » : 2 studs Commun -> 3 Mythique et au-delà, lot taille 2), boîte alignée sur le
	-- monde ; LOT TAILLE 2 : largeur / profondeur <= Config.petSpanCeiling (1,3 x ce plafond : grenouille, tortue). minFactor 0 : jamais de refus ici.
	local def = Config.PETS[petIdx]
	local tierF = def and def.tier or 1
	AssetsMod.clampModel(model, { maxHeight = Config.petCeiling("follower", tierF), maxSpan = Config.petSpanCeiling("follower", tierF), minFactor = 0 }, AssetsMod.worldBox)
	stampHeight(model)
	model:SetAttribute("SizeCtx", "follower") -- diagnostic Studio (DebugTaille.server.lua)
	if model:GetAttribute("PivotBase") and model.PrimaryPart then
		pcall(function()
			model.PrimaryPart.PivotOffset = model.PrimaryPart.PivotOffset * CFrame.new(0, Builder.FOLLOW_LIFT, 0)
		end)
	end
	model:SetAttribute("Seed", petIdx * 31 + sizeIdx * 7 + mutIdx)
	return model
end

---------------------------------------------------------------- Corbeau chipeur (lot 7)
-- Corbeau du vol à distance : modèle Blender `npc.raven` s'il a été chargé (aucun ID pour l'instant : REPLI procédural), sinon 6 Parts minuscules (corps, tête, bec, 2 ailes,
-- queue), sans collision, TEMPORAIRES (détruites à la fin du vol ; au plus un par joueur voleur). Retourne le modèle (PrimaryPart = corps) ; `Builder.ravenFlap` bat des ailes.
function Builder.raven(parent)
	local ok, model = pcall(function()
		local clone = eggAssets and eggAssets.cloneModel and eggAssets.cloneModel("npc", "raven")
		if not (clone and clone:IsA("Model")) then
			if clone then
				clone:Destroy()
			end
			return nil
		end
		local first
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				first = first or d
			end
		end
		if not first then
			clone:Destroy()
			return nil
		end
		local fitted = AssetsMod.fitHeight(clone, (Config.LOT19 and Config.LOT19.ravenHeight) or 2.4) -- lot 19 : npc_raven normalisé à 1,2 stud
		if not fitted or not AssetsMod.clampModel(clone, { maxHeight = ((Config.LOT19 and Config.LOT19.ravenHeight) or 2.4) * 1.1, maxSpan = ((Config.LOT19 and Config.LOT19.ravenHeight) or 2.4) * 5 }) then -- garde-fou : ailes <= 5 x la hauteur
			clone:Destroy()
			return nil
		end
		local body = nil
		for _, d in ipairs(clone:GetDescendants()) do
			if d:IsA("BasePart") and AssetsMod.baseName(d.Name) == "Corps" then
				body = d
			end
		end
		clone.PrimaryPart = body or clone.PrimaryPart or first
		clone:SetAttribute("RavenModel", true) -- lot 19 : corbeau Blender (sinon oiseau procédural)
		local root = clone.PrimaryPart
		for _, d in ipairs(clone:GetDescendants()) do -- ailes Aile_G / Aile_D : position de repos relative au corps (battement par Builder.ravenFlap)
			local b = d:IsA("BasePart") and AssetsMod.baseName(d.Name) or ""
			if b == "Aile_G" or b == "Aile_D" then
				d:SetAttribute("FlapRest", root.CFrame:ToObjectSpace(d.CFrame))
				d:SetAttribute("FlapSide", b == "Aile_G" and -1 or 1)
			end
		end
		clone.Name = "Raven"
		return clone
	end)
	if not (ok and model) then
		model = Instance.new("Model")
		model.Name = "Raven"
		local black, grey = Color3.fromRGB(28, 28, 36), Color3.fromRGB(52, 52, 64)
		local function bit(name, size, off, color)
			local p = part({ Name = name, Size = size, CFrame = CFrame.new(off.X, off.Y, off.Z), Color = color, CanCollide = false, CanTouch = false, CanQuery = false }, model)
			return p
		end
		local body = bit("Body", Vector3.new(1.6, 1.4, 2.6), Vector3.new(0, 0, 0), black)
		bit("Head", Vector3.new(1.1, 1.1, 1.1), Vector3.new(0, 0.5, -1.7), black)
		bit("Beak", Vector3.new(0.4, 0.4, 0.9), Vector3.new(0, 0.4, -2.5), Color3.fromRGB(235, 170, 50))
		bit("WingL", Vector3.new(2.6, 0.2, 1.6), Vector3.new(-2, 0.2, 0), grey)
		bit("WingR", Vector3.new(2.6, 0.2, 1.6), Vector3.new(2, 0.2, 0), grey)
		bit("Tail", Vector3.new(1, 0.2, 1.4), Vector3.new(0, 0, 1.9), grey)
		model.PrimaryPart = body
	end
	model:SetAttribute("Flap", false)
	model.Parent = parent
	return model
end

-- Bat des ailes (alterne deux poses : pas de rotation, simple décalage vertical) : appelée quelques fois par seconde par le serveur pendant le vol.
function Builder.ravenFlap(model, up)
	local body = model and model.PrimaryPart
	if not body then
		return
	end
	local dy = up and 0.55 or -0.2
	for _, w in ipairs(model:GetDescendants()) do -- lot 19 : ailes du modèle Blender (rotation autour de l'épaule, pose de repos FlapRest)
		local restCf = w:IsA("BasePart") and w:GetAttribute("FlapRest")
		if restCf ~= nil and restCf ~= false and type(restCf) ~= "number" and type(restCf) ~= "string" then
			local sd = w:GetAttribute("FlapSide") or 1
			w.CFrame = body.CFrame * restCf * CFrame.Angles(0, 0, sd * (up and 0.45 or -0.25))
		end
	end
	for name, dx in pairs({ WingL = -2, WingR = 2 }) do
		local w = model:FindFirstChild(name)
		if w then
			w.CFrame = body.CFrame * CFrame.new(dx, dy, 0)
		end
	end
end

-- Carrousel d'œufs de la place (Config.CAROUSEL) : socle de pierre, pilier central avec panneau, un œuf par rareté (10) sur un anneau ; chaque œuf porte une invite
-- (tag EggCarousel, attribut Tier) et un panneau « nom · prix ». Rien d'aléatoire. Les œufs sont posés à leur place de départ ; le client les fait tourner.
function Builder.carousel(world, dress)
	Builder.carouselWorld = world
	local C = Config.CAROUSEL
	local folder = Instance.new("Folder")
	folder.Name = "EggCarousel"
	folder.Parent = world
	local function p(props)
		return part(props, folder)
	end
	local base = p({ Name = "CarouselBase", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.8, C.platformR * 2, C.platformR * 2), CFrame = CFrame.new(C.x, 0.4, C.z) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(176, 166, 148), Material = Enum.Material.Cobblestone })
	p({ Name = "CarouselRing", Shape = Enum.PartType.Cylinder, Size = Vector3.new(0.2, C.platformR * 2 - 1.5, C.platformR * 2 - 1.5), CFrame = CFrame.new(C.x, 0.9, C.z) * CFrame.Angles(0, 0, math.pi / 2), Color = Color3.fromRGB(255, 214, 90), Material = Enum.Material.SmoothPlastic, CanCollide = false })
	local PL = C.pillar or { w = 2.2, h = 7 }
	local pillar = p({ Name = "CarouselPillar", Size = Vector3.new(PL.w, PL.h, PL.w), Position = Vector3.new(C.x, 0.8 + PL.h / 2, C.z), Color = Color3.fromRGB(120, 96, 70), Material = Enum.Material.Wood })
	sign(pillar, "🥚 CARROUSEL D'ŒUFS\nChoisis l'œuf que tu veux : prix fixe, jamais un tirage", Color3.fromRGB(255, 232, 160), PL.h / 2 + 2.5, 330).Parent.MaxDistance = 120
	base:SetAttribute("CenterX", C.x)
	base:SetAttribute("CenterZ", C.z)
	local tiers = {}
	for t = 1, Config.TIER_COUNT do
		if Config.tierLive(t) or (Config.EGG_PRICE[t] or 0) <= 0 then -- raretés publiées (+ Exclusif, vendu en Robux)
			tiers[#tiers + 1] = t
		end
	end
	for i, t in ipairs(tiers) do
		local a0 = (i - 1) / #tiers * math.pi * 2
		-- LOT TAILLE (retour Studio : « les œufs du carrousel sont des sphères ») : la VRAIE forme d'œuf, celle des emplacements et des nids : modèle
		-- Blender de la rareté soudé à la Part (dressEgg, comme Builder.egg) ; sans modèle, une seule Part OVALE (SpecialMesh sphère 2,4 x 3,2 x 2,4, mêmes
		-- proportions que Builder.egg, budget de Parts de la carte inchangé). Avant : une Part « Ball » (toujours une sphère parfaite). Aucune lumière propre ;
		-- le halo de rareté est celui d'EggAura (client, plafonné). Reconstruit à l'arrivée des modèles (Builder.refreshCarousel). Le client fait
		-- tourner la Part : le modèle soudé suit.
		local look = Config.EggFx.Enabled and Config.eggLook(t) or nil
		local es = C.eggScale or 1 -- échelle des œufs du carrousel (forme procédurale et modèle Blender) ; RETOURS STUDIO 5 : 1,2
		local egg = part({ Name = "CarouselEgg" .. t, Size = Vector3.new(2.4 * es, 3.2 * es, 2.4 * es), Color = look and look.color or Config.TIERS[t].color, Material = look and Enum.Material[look.material] or Enum.Material.SmoothPlastic, CanCollide = false, CanTouch = false }, nil)
		egg:SetAttribute("Tier", t)
		CollectionService:AddTag(egg, "EggAura")
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = egg
		local mx = Config.eggMaxSize()
		if dress == true and dressEgg(egg, t, { height = Config.eggHeight(t) * es, maxSize = { w = mx.w * es, h = mx.h * es } }) then -- jamais pendant Builder.build (budget de Parts de la carte compté juste après)
			mesh:Destroy()
		end
		egg.CFrame = CFrame.new(C.x + math.cos(a0) * C.ringR, C.eggY, C.z + math.sin(a0) * C.ringR)
		egg.Parent = folder
		egg:SetAttribute("A0", a0)
		egg:SetAttribute("R", C.ringR)
		egg:SetAttribute("CX", C.x)
		egg:SetAttribute("CZ", C.z)
		egg:SetAttribute("Y", C.eggY)
		egg:SetAttribute("Deg", C.degPerSec)
		CollectionService:AddTag(egg, "EggCarouselEgg")
		local price = Config.EGG_PRICE[t] or 0
		local pr = Instance.new("ProximityPrompt")
		pr.ObjectText = Config.TIERS[t].name
		pr.ActionText = price > 0 and ("Acheter : " .. Config.fmt(price) .. " 🪙") or "Voir l'offre (Robux)"
		pr.HoldDuration = 0.4
		pr.MaxActivationDistance = 12
		pr.RequiresLineOfSight = false
		pr:SetAttribute("Tier", t)
		pr.Parent = egg
		CollectionService:AddTag(pr, "EggCarousel")
		sign(egg, Config.TIERS[t].name .. (price > 0 and (" · " .. Config.fmt(price) .. " 🪙") or " · Robux"), Config.TIERS[t].color, C.labelY or 3.2, 200, { maxDist = C.labelDist })
	end
	return folder
end

-- LOT TAILLE : reconstruit le carrousel quand les modèles d'œufs sont arrivés (au démarrage, Builder.build tourne avant le chargement : œufs procéduraux).
-- Sans effet si aucun modèle d'œuf n'est disponible. Retourne true si reconstruit. Ne lève jamais d'erreur.
function Builder.refreshCarousel()
	local ok, done = pcall(function()
		local world = Builder.carouselWorld
		if not (world and world.Parent and eggAssets and eggAssets.cloneEgg) then
			return false
		end
		local probe = eggAssets.cloneEgg(1)
		if not probe then
			return false
		end
		probe:Destroy()
		local old = world:FindFirstChild("EggCarousel")
		if old then
			old:Destroy()
		end
		Builder.carousel(world, true)
		return true
	end)
	return ok and done == true
end

-- Modules de sécurité d'une base (mission Monde) : dossier « Security » du modèle de la base. Un POSTE d'achat par module (devant la maison : z local Config.SECURITY.postZ,
-- un tous les postStep studs), avec une invite réservée au propriétaire (tag SecBuy, attributs Module et Owner : Main revalide tout) ; un module possédé ajoute son
-- appareil visible (sirène, caméra, faisceaux laser, garde, poteaux de clôture : au plus fenceMaxPosts). Aucune pièce de ce dossier ne gêne la marche (appareils sans
-- collision ; seuls les postes de 2,4 studs sont solides). `owned` = profil sec, `level` = niveau de la base. Retourne le dossier.
-- REFONTE V3 : comptoir de sécurité du marché (Config.Map2.security) : 5 postes d'achat des modules (tag SecBuy, attribut Module, PAS de propriétaire :
-- chacun achète pour SA base, le serveur revalide tout, distance comprise, Main Lot7.secBuy) et un comptoir « Protections » (tag ProtShop) qui ouvre
-- la boutique des protections (ProtectionsUi). Remplace les postes plantés devant chaque maison. Retourne le dossier « SecurityDesk ».
function Builder.securityDesk(world)
	local M2 = Config.Map2
	local D = M2.security
	if not D then
		return nil
	end
	local C = Config.SECURITY
	local folder = Instance.new("Folder")
	folder.Name = "SecurityDesk"
	local mk = M2.market or M2.plaza
	local origin = Vector3.new(D.x, 0, D.z)
	local cf = CFrame.lookAt(origin, Vector3.new(mk.x, 0, mk.z)) -- l'avant (-Z) regarde le centre du marché
	local gy = (Config.PATH_STYLE and Config.PATH_STYLE.plazaTop) or 0.2
	local counter = part({ Name = "ProtCounter", Size = Vector3.new(9, 3, 2.4), CFrame = cf * CFrame.new(0, gy + 1.5, 2.5), Color = Color3.fromRGB(70, 74, 88), Material = Enum.Material.Metal }, folder)
	part({ Name = "ProtCounterTop", Size = Vector3.new(9.4, 0.3, 2.8), CFrame = cf * CFrame.new(0, gy + 3.15, 2.5), Color = Color3.fromRGB(46, 160, 90), Material = Enum.Material.SmoothPlastic, CanCollide = false }, folder)
	sign(counter, "🛡️ Sécurité de la base", Color3.fromRGB(150, 255, 190), 4.2, 240)
	CollectionService:AddTag(counter, "ProtShop")
	for i, key in ipairs(SecurityMod.ORDER) do
		local def = C.modules[key]
		local a = (i - 3) * 0.42 -- arc de cercle devant le comptoir
		local local3 = CFrame.new(math.sin(a) * 7, 0, -math.cos(a) * 7 + 5)
		local pcf = cf * local3
		local post = part({ Name = "SecPost_" .. key, Size = Vector3.new(2, 3, 2), CFrame = pcf * CFrame.new(0, gy + 1.5, 0), Color = Color3.fromRGB(70, 74, 88), Material = Enum.Material.Metal }, folder)
		part({ Name = "SecCap_" .. key, Size = Vector3.new(2.2, 0.3, 2.2), CFrame = pcf * CFrame.new(0, gy + 3.15, 0), Color = Color3.fromRGB(255, 200, 80), Material = Enum.Material.Neon, CanCollide = false, CanTouch = false, CanQuery = false }, folder)
		local lbl = sign(post, def.emoji .. " " .. def.name .. "\n💰 " .. def.cost .. " · maison niv. " .. def.level, Color3.fromRGB(255, 235, 170), 3.6, 200)
		lbl.TextSize = 14
		local pr = Instance.new("ProximityPrompt")
		pr.ActionText = "Acheter pour ma base"
		pr.ObjectText = def.emoji .. " " .. def.name
		pr.HoldDuration = 0.5
		pr.MaxActivationDistance = 8
		pr.RequiresLineOfSight = false
		pr:SetAttribute("Module", key)
		pr.Parent = post
		CollectionService:AddTag(pr, "SecBuy")
	end
	folder.Parent = world
	Builder.secDesk = folder
	return folder
end

function Builder.security(plot, owned, level, _ownerId)
	Builder.clearSecurity(plot)
	local C = Config.SECURITY
	local folder = Instance.new("Folder")
	folder.Name = "Security"
	local has = type(owned) == "table" and owned or {}
	local function dev(props)
		props.CanCollide = false
		props.CanTouch = false
		props.CanQuery = false
		return part(props, folder)
	end
	-- REFONTE V3 : les postes d'ACHAT sont au comptoir de sécurité du marché (Builder.securityDesk) ; la base ne montre plus que les appareils installés
	-- (et le panneau d'état des protections, Protections.lua). Le 4e paramètre (UserId du propriétaire) n'est plus lu (appelants inchangés).
	for i, key in ipairs(SecurityMod.ORDER) do
		local mine = has[key] == true
		local x = (i - 3) * C.postStep
		if mine then
			if key == "alarm" then
				dev({ Name = "SirenPole", Size = Vector3.new(0.5, 4.6, 0.5), CFrame = plot.cf * CFrame.new(x, 2.3, C.postZ), Color = Color3.fromRGB(60, 62, 70), Material = Enum.Material.Metal })
				ball({ Name = "Siren", Size = Vector3.new(1.6, 1.6, 1.6), CFrame = plot.cf * CFrame.new(x, 5.4, C.postZ), Color = Color3.fromRGB(255, 60, 60), Material = Enum.Material.Neon, CanTouch = false, CanQuery = false }, folder)
			elseif key == "camera" then
				for _, sx in ipairs({ -1, 1 }) do -- une caméra à chaque coin avant de la plateforme
					local half = Config.baseExtent(level)
					local cx, cz = sx * (half - 3), -24
					dev({ Name = "CamPole", Size = Vector3.new(0.5, 7, 0.5), CFrame = plot.cf * CFrame.new(cx, 4.5, cz), Color = Color3.fromRGB(60, 62, 70), Material = Enum.Material.Metal })
					dev({ Name = "CamBody", Size = Vector3.new(1.6, 1.2, 2.6), CFrame = plot.cf * CFrame.new(cx, 8.2, cz) * CFrame.Angles(0, 0, 0), Color = Color3.fromRGB(40, 42, 50), Material = Enum.Material.Metal })
					ball({ Name = "CamLens", Size = Vector3.new(0.9, 0.9, 0.9), CFrame = plot.cf * CFrame.new(cx, 8.2, cz + 1.5), Color = Color3.fromRGB(255, 70, 70), Material = Enum.Material.Neon, CanTouch = false, CanQuery = false }, folder)
				end
			elseif key == "laser" then
				for _, sx in ipairs({ -1, 1 }) do
					dev({ Name = "LaserPost", Size = Vector3.new(0.8, 6, 0.8), CFrame = plot.cf * CFrame.new(sx * C.laserHalf, 4, C.laserZ), Color = Color3.fromRGB(50, 52, 60), Material = Enum.Material.Metal })
				end
				for _, y in ipairs({ 2, 3.6, 5.2 }) do
					dev({ Name = "LaserBeam", Size = Vector3.new(C.laserHalf * 2, 0.18, 0.18), CFrame = plot.cf * CFrame.new(0, y, C.laserZ), Color = Color3.fromRGB(255, 30, 30), Material = Enum.Material.Neon, Transparency = 0.25 })
				end
			elseif key == "guard" then
				local gx, gz = 12, -22
				dev({ Name = "GuardLegs", Size = Vector3.new(1.8, 2, 1), CFrame = plot.cf * CFrame.new(gx, 2.2, gz), Color = Color3.fromRGB(40, 50, 90), Material = Enum.Material.SmoothPlastic })
				dev({ Name = "GuardBody", Size = Vector3.new(2.4, 2.6, 1.4), CFrame = plot.cf * CFrame.new(gx, 4.5, gz), Color = Color3.fromRGB(60, 80, 160), Material = Enum.Material.SmoothPlastic })
				ball({ Name = "GuardHead", Size = Vector3.new(1.6, 1.6, 1.6), CFrame = plot.cf * CFrame.new(gx, 6.5, gz), Color = Color3.fromRGB(240, 200, 160), Material = Enum.Material.SmoothPlastic, CanTouch = false, CanQuery = false }, folder)
				dev({ Name = "GuardHelmet", Size = Vector3.new(1.9, 0.7, 1.9), CFrame = plot.cf * CFrame.new(gx, 7.4, gz), Color = Color3.fromRGB(190, 190, 205), Material = Enum.Material.Metal })
				dev({ Name = "GuardSpear", Size = Vector3.new(0.3, 8, 0.3), CFrame = plot.cf * CFrame.new(gx + 1.9, 5, gz), Color = Color3.fromRGB(150, 110, 70), Material = Enum.Material.Wood })
			elseif key == "fence" then
				for _, q in ipairs(SecurityMod.fencePosts(Config, level)) do
					dev({ Name = "FencePost", Size = Vector3.new(0.6, 4, 0.6), CFrame = plot.cf * CFrame.new(q.x, 3, q.z), Color = Color3.fromRGB(70, 74, 88), Material = Enum.Material.Metal })
					ball({ Name = "FenceSpark", Size = Vector3.new(1, 1, 1), CFrame = plot.cf * CFrame.new(q.x, 5.3, q.z), Color = Color3.fromRGB(90, 200, 255), Material = Enum.Material.Neon, CanTouch = false, CanQuery = false }, folder)
				end
			end
		end
	end
	folder.Parent = plot.model
	plot.security = folder
	return folder
end

function Builder.clearSecurity(plot)
	local f = plot and plot.security
	if plot then
		plot.security = nil
	end
	if f then
		pcall(function()
			f:Destroy()
		end)
	end
end

return Builder
