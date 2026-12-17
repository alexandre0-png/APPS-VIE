-- ModuleScript : ServerScriptService/HubWorld (lieu HUB uniquement)
-- Construit le hub : place pavée avec fontaine, 5 portails de lancement (solo, 2, 3, 4, 5 joueurs) en arc, panneau des parties d'amis,
-- décor et ambiance. Tout en Parts, matériaux et lumières de base Roblox. Léger : pensé pour les téléphones. Emprise : 300 x 300 studs (PASSE 3 MONDE).
local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local HubWorld = {}

local FONT = Enum.Font.GothamBold
local ZONE_COLORS = {
	Color3.fromRGB(255, 210, 63), -- solo
	Color3.fromRGB(91, 227, 125), -- 2
	Color3.fromRGB(74, 163, 255), -- 3
	Color3.fromRGB(184, 120, 255), -- 4
	Color3.fromRGB(255, 107, 107), -- 5
}

local function part(props, parent)
	local p = Instance.new("Part")
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = Enum.Material.SmoothPlastic
	for k, v in pairs(props) do
		p[k] = v
	end
	p.Parent = parent
	return p
end

-- PASSE 4 DÉCOR : pont de bois de la mare décrit par Shared/BridgeKit (même module que la carte du jeu). Les tests hors Roblox l'injectent
-- (HubWorld.BridgeKit) faute de `require`.
function HubWorld.kit()
	if HubWorld.BridgeKit then
		return HubWorld.BridgeKit
	end
	local ok, mod = pcall(function()
		return require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("BridgeKit"))
	end)
	if ok and type(mod) == "table" then
		HubWorld.BridgeKit = mod
	end
	return HubWorld.BridgeKit
end

-- Plan pur du pont de la mare (Config.HubBridge) : nil si pas de pont configuré ou module absent.
function HubWorld.bridgePlan(Config)
	local b, kit = Config.HubBridge, HubWorld.kit()
	if type(b) ~= "table" or not kit then
		return nil
	end
	return kit.wood({ x = b.x, z = b.z, axis = b.axis, len = b.len, w = b.w, deckTop = b.deckTop or 0.7, piles = b.piles, bedY = -0.1, groundY = 0 })
end

local function cylinder(props, parent) -- cylindre à axe vertical
	props.Shape = Enum.PartType.Cylinder
	local h, d = props.Height, props.Diameter
	props.Size = Vector3.new(h, d, d)
	props.Height, props.Diameter = nil, nil
	local pos = props.Position
	props.Position = nil
	props.CFrame = CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2)
	return part(props, parent)
end

-- opts (étiquettes de portail) : { key = clé du portail, kind = "title" | "status" } : taille fixe en pixels, visible à moins de 40 studs seulement,
-- et affichée uniquement pour le portail le plus proche (HubClient).
local function billboard(adornee, text, offsetY, width, height, opts)
	local bb = Instance.new("BillboardGui")
	bb.Adornee = adornee
	if not opts then -- panneaux d'information : plus petits (le texte était énorme et se chevauchait au point d'apparition)
		width, height = math.floor(width * 0.55), math.floor(height * 0.55)
	end
	bb.Size = UDim2.fromOffset(width, height)
	bb.StudsOffset = Vector3.new(0, offsetY, 0)
	bb.AlwaysOnTop = false
	bb.MaxDistance = opts and opts.maxDist or 14 -- étiquettes de panneaux : lisibles de près seulement (140 studs : tous les textes du hub se chevauchaient au point d'apparition)
	if opts then
		bb.Name = "PortalLabel_" .. opts.kind
		bb:SetAttribute("PortalKey", opts.key)
		bb:SetAttribute("Kind", opts.kind)
		CollectionService:AddTag(bb, "PortalLabel")
	end
	bb.LightInfluence = 0
	bb.Parent = adornee
	local l = Instance.new("TextLabel")
	l.BackgroundTransparency = 1
	l.Size = UDim2.fromScale(1, 1)
	l.Font = FONT
	l.TextScaled = true
	l.TextColor3 = Color3.new(1, 1, 1)
	l.TextStrokeTransparency = 0.3
	l.Text = text
	l.Parent = bb
	-- polish : TextScaled borné (sans borne, un texte court devenait énorme et un long illisible)
	local cap = Instance.new("UITextSizeConstraint")
	cap.MaxTextSize = opts and 28 or 20
	cap.MinTextSize = 8
	cap.Parent = l
	return l, cap
end

local function tree(pos, parent, rng)
	local s = rng:NextNumber(0.9, 1.4)
	part({ Name = "Trunk", Size = Vector3.new(2 * s, 8 * s, 2 * s), Position = pos + Vector3.new(0, 4 * s, 0), Color = Color3.fromRGB(110, 78, 50), Material = Enum.Material.Wood }, parent)
	part({ Name = "Leaves", Shape = Enum.PartType.Ball, Size = Vector3.new(11 * s, 11 * s, 11 * s), Position = pos + Vector3.new(0, 11 * s, 0), Color = Color3.fromRGB(70, 150, 80), Material = Enum.Material.Grass }, parent)
end

local function lamp(pos, parent)
	local post = part({ Name = "LampPost", Size = Vector3.new(0.8, 7, 0.8), Position = pos + Vector3.new(0, 3.5, 0), Color = Color3.fromRGB(50, 52, 60), Material = Enum.Material.Metal }, parent)
	local head = part({ Name = "Lamp", Shape = Enum.PartType.Ball, Size = Vector3.new(1.8, 1.8, 1.8), Position = pos + Vector3.new(0, 7.6, 0), Color = Color3.fromRGB(255, 235, 170), Material = Enum.Material.Neon }, parent)
	local l = Instance.new("PointLight")
	l.Color = Color3.fromRGB(255, 225, 160)
	l.Range = 24
	l.Brightness = 1.2
	l.Parent = head
	return { post = post, head = head, x = pos.X, z = pos.Z }
end

-- Lot graphismes : le lieu Hub partage la palette chaude de Config.LIGHTING (zone « lobby » : un peu plus tard dans la journée, bloom un peu plus fort pour les portails).
-- Sans Config.LIGHTING (appel ancien), les réglages d'origine servent de repli.
function HubWorld.setupLighting(Config)
	local L = Config and Config.LIGHTING
	local z = L and L.zones and L.zones.lobby
	local function c3(c)
		return Color3.fromRGB(c[1], c[2], c[3])
	end
	Lighting.ClockTime = z and z.clock or 17.6
	Lighting.Brightness = L and L.global.Brightness or 2.2
	Lighting.Ambient = z and c3(z.ambient) or Color3.fromRGB(110, 100, 130)
	Lighting.OutdoorAmbient = z and c3(z.outdoor) or Color3.fromRGB(140, 125, 150)
	Lighting.ColorShift_Top = L and c3(L.global.ColorShift_Top) or Color3.fromRGB(255, 200, 150)
	Lighting.GlobalShadows = true
	local atm = Lighting:FindFirstChildOfClass("Atmosphere") or Instance.new("Atmosphere")
	atm.Density = z and z.density or 0.32
	atm.Offset = 0.25
	atm.Color = z and c3(z.atmo) or Color3.fromRGB(255, 205, 170)
	atm.Decay = z and c3(z.decay) or Color3.fromRGB(180, 120, 160)
	atm.Haze = z and z.haze or 1.6
	atm.Parent = Lighting
	local bloom = Lighting:FindFirstChild("HubBloom") or Instance.new("BloomEffect")
	bloom.Name = "HubBloom"
	bloom.Intensity = z and z.bloom.intensity or 0.5
	bloom.Size = z and z.bloom.size or 30
	bloom.Threshold = z and z.bloom.threshold or 0.9
	bloom.Parent = Lighting
end

-- Place une copie d'un modèle de décor : mise à l'échelle à `height` studs, posée au sol en (x, z), tournée de `rotDeg`. Tout est ancré,
-- sans collision ni requête (décor). Retourne true si le modèle est en place ; en cas d'erreur, tout est défait. Ne lève jamais d'erreur.
function HubWorld.placeModel(model, x, z, rotDeg, height, parent)
	local ok = pcall(function()
		if not model:IsA("Model") then
			error("pas un Model")
		end
		local _, size = model:GetBoundingBox()
		if size.Y < 0.05 then
			error("hauteur nulle")
		end
		model:ScaleTo(model:GetScale() * height / size.Y) -- RELATIVE (audit modèles) : jamais d'échelle absolue
		local bbox, size2 = model:GetBoundingBox()
		local target = CFrame.new(x, size2.Y / 2, z) * CFrame.Angles(0, math.rad(rotDeg), 0)
		model:PivotTo(target * bbox:ToObjectSpace(model:GetPivot()))
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
			end
		end
		model.Parent = parent
	end)
	if not ok then
		pcall(function()
			model:Destroy()
		end)
	end
	return ok
end

-- Retourne { spawn, zones = { [taille] = { part, label, center, radius } }, folder }
-- VAGUE 1 : un arbre du village peut-il pousser en (x, z) ? Non s'il est à moins de 18 studs du centre d'un portail (arcs de rayon 62 et 108, angles
-- -72° à 72° par pas de 36°, `count` portails par arc) ou à moins de 6 studs de la mare (rectangle pond = { x, z, w, d }). Pur, testé.
function HubWorld.treeFree(x, z, count, pond)
	if type(x) ~= "number" or type(z) ~= "number" then
		return false
	end
	for i = 1, (count or 5) do
		local a = math.rad(-72 + (i - 1) * 36)
		for _, R in ipairs({ 62, 108 }) do
			local cx, cz = math.sin(a) * R, -math.cos(a) * R
			if (x - cx) ^ 2 + (z - cz) ^ 2 < 18 * 18 then
				return false
			end
		end
	end
	if type(pond) == "table" and type(pond.x) == "number" then
		if math.abs(x - pond.x) < pond.w / 2 + 6 and math.abs(z - pond.z) < pond.d / 2 + 6 then
			return false
		end
	end
	return true
end

-- PASSE 3 MONDE : emprise du hub (300 x 300 studs, demi-côté HALF), collines basses comme la lisière de la carte du jeu (Scenery.relief : calottes
-- d'herbe, deux verts en alternance), un seul matériau pour tout ce qui est chemin (place, anneau, pas japonais : Config.PATH_STYLE).
HubWorld.HALF = 150
HubWorld.WALL_T = 2 -- murs invisibles posés DANS l'emprise (centre à HALF - WALL_T / 2)
HubWorld.HILL_COLORS = { { 86, 148, 76 }, { 98, 158, 84 } } -- mêmes verts que la lisière de la carte (Scenery.relief)
HubWorld.HILL = { hMin = 6, hMax = 9, rMin = 13, rMax = 19 } -- calottes basses et larges (pente au pied < 50°)
HubWorld.PLAZA_R = 50 -- rayon extérieur de l'anneau de la place
HubWorld.STONE_D = 4.4 -- diamètre d'un pas japonais

local function rgbT(t)
	return Color3.fromRGB(t[1], t[2], t[3])
end

-- Un décor de rayon r posé en (x, z) déborde-t-il de l'emprise ? Si oui, il est rapproché du centre (même direction) jusqu'à tenir dedans avec 1 stud
-- de marge. Sert au décor catalogue (Config.HubScenery, Config.HubDecor) prévu pour l'ancien hub de 420 studs. Pur, testé.
function HubWorld.fitSpot(x, z, r)
	if type(x) ~= "number" or type(z) ~= "number" or x ~= x or z ~= z then
		return 0, 0
	end
	r = type(r) == "number" and r or 0
	local lim = HubWorld.HALF - HubWorld.WALL_T - 1 - r
	local m = math.max(math.abs(x), math.abs(z))
	if m <= lim or m < 1e-6 then
		return x, z
	end
	local k = math.max(0, lim) / m
	return x * k, z * k
end

-- Centres des 10 portails (arène : rayon 62 ; château : 108 ; angles -72° à 72° par pas de 36°). Pur.
function HubWorld.portalCenters(count)
	local out = {}
	for i = 1, (count or 5) do
		local a = math.rad(-72 + (i - 1) * 36)
		for _, R in ipairs({ 62, 108 }) do
			out[#out + 1] = { x = math.sin(a) * R, z = -math.cos(a) * R, ring = R == 108 }
		end
	end
	return out
end

-- Pas japonais : de l'arrivée (0, 34) vers chaque portail de l'arène, puis de chaque portail de l'arène vers son jumeau « château ». 7 pierres par
-- trajet ; aucune sous l'anneau d'un portail (13,5) ni sur la place (déjà pavée : pierre cachée = Part inutile). Pur : { x, z, zone }.
function HubWorld.pathStones(count)
	local centers = HubWorld.portalCenters(count)
	local stones = {}
	for i = 1, #centers, 2 do
		local arena, castle = centers[i], centers[i + 1]
		for _, run in ipairs({ { 0, 34, arena }, { arena.x, arena.z, castle } }) do
			local ox, oz, to = run[1], run[2], run[3]
			for k = 1, 7 do
				local t = k / 8
				local sx, sz = ox + (to.x - ox) * t, oz + (to.z - oz) * t
				local ok = math.sqrt(sx * sx + sz * sz) > HubWorld.PLAZA_R + HubWorld.STONE_D / 2 + 0.5
				for _, c in ipairs(centers) do
					if (sx - c.x) ^ 2 + (sz - c.z) ^ 2 < 13.5 * 13.5 then
						ok = false
					end
				end
				if ok then
					stones[#stones + 1] = { x = sx, z = sz, zone = (i + 1) / 2, castle = run[3] == castle }
				end
			end
		end
	end
	return stones
end

-- Emprises réservées (disques { x, z, r }) : place, portails, pas japonais, mare, panneaux, décor catalogue (positions ramenées dans l'emprise).
-- Les collines, arbres et fleurs procéduraux les évitent. Pur.
function HubWorld.reserved(Config)
	local list = { { x = 0, z = 0, r = HubWorld.PLAZA_R + 2 }, { x = 0, z = 78, r = 9 } } -- place ; panneau du mode Château
	for _, c in ipairs(HubWorld.portalCenters(Config.Game and Config.Game.Sizes and #Config.Game.Sizes or 5)) do
		list[#list + 1] = { x = c.x, z = c.z, r = 14 }
	end
	for _, s in ipairs(HubWorld.pathStones(Config.Game and Config.Game.Sizes and #Config.Game.Sizes or 5)) do
		list[#list + 1] = { x = s.x, z = s.z, r = HubWorld.STONE_D / 2 + 1.5 }
	end
	local pond = Config.HubPond
	if type(pond) == "table" and type(pond.x) == "number" then
		list[#list + 1] = { x = pond.x, z = pond.z, r = math.sqrt(pond.w ^ 2 + pond.d ^ 2) / 2 + 3 }
	end
	local dims = Config.Assets and Config.Assets.sceneryDims or {}
	for _, e in ipairs(Config.HubScenery or {}) do
		local d = dims[e[1]]
		local r = d and d.r or 5
		local x, z = HubWorld.fitSpot(e[2], e[3], r)
		list[#list + 1] = { x = x, z = z, r = r + 1, scenery = e[1] }
	end
	for _, e in ipairs(Config.HubDecor or {}) do
		local x, z = HubWorld.fitSpot(e[2], e[3], 4)
		list[#list + 1] = { x = x, z = z, r = 4 }
	end
	return list
end

local function clearOfList(list, x, z, r)
	for _, b in ipairs(list) do
		if (x - b.x) ^ 2 + (z - b.z) ^ 2 < (b.r + r) ^ 2 then
			return false
		end
	end
	return true
end
HubWorld.clearOf = clearOfList

-- Collines basses du pourtour : candidats réguliers le long des quatre bords (et dans les coins), gardés s'ils tiennent dans l'emprise et ne touchent ni
-- une emprise réservée ni une autre colline. Pur et déterministe : { x, z, r (rayon au sol), h (hauteur) }.
function HubWorld.hillPlan(Config)
	local H = HubWorld.HILL
	local reserved = HubWorld.reserved(Config)
	local hills = {}
	local inner = HubWorld.HALF - HubWorld.WALL_T
	local k = 0
	-- la sphère entière (rayon R, centre sous le sol) reste dans l'emprise : rien ne dépasse sous le bord du sol, même vu d'en haut d'une colline
	local function sphereR(r, h)
		return (r * r + h * h) / (2 * h)
	end
	HubWorld.sphereR = sphereR
	local function try(x, z, r, h)
		local R = sphereR(r, h)
		if math.abs(x) + R <= inner and math.abs(z) + R <= inner and clearOfList(reserved, x, z, r) and clearOfList(hills, x, z, r + 2) then
			hills[#hills + 1] = { x = x, z = z, r = r, h = h }
			return true
		end
		return false
	end
	for _, sx in ipairs({ -1, 1 }) do -- coins d'abord (les plus grandes)
		for _, sz in ipairs({ -1, 1 }) do
			local r = H.rMax
			local e = inner - sphereR(r, H.hMax)
			try(sx * e, sz * e, r, H.hMax)
		end
	end
	for step = -6, 6 do
		for side = 1, 4 do
			k += 1
			local r = H.rMin + (k * 7 % (H.rMax - H.rMin + 1))
			local h = H.hMin + (k * 5 % (H.hMax - H.hMin + 1))
			local along = step * 22
			local edge = inner - sphereR(r, h)
			local x = (side == 1 and along) or (side == 2 and along) or (side == 3 and -edge) or edge
			local z = (side == 1 and -edge) or (side == 2 and edge) or along
			if not try(x, z, r, h) then
				local e2 = inner - sphereR(H.rMin, H.hMin)
				local k2 = e2 / math.max(edge, 1)
				try(x * (side <= 2 and 1 or k2), z * (side <= 2 and k2 or 1), H.rMin, H.hMin) -- plus petite, contre le bord
			end
		end
	end
	return hills
end

function HubWorld.build(Config)
	local world = Instance.new("Folder")
	world.Name = "HubWorld"
	world.Parent = workspace
	HubWorld.setupLighting(Config)
	local rng = Random.new(11)

	-- PASSE 3 MONDE : sol carré de 300 x 300 (avant : disque de 420 et grosses sphères vertes jusqu'à 250 du centre) ; un seul matériau de chemin
	local HALF, WT = HubWorld.HALF, HubWorld.WALL_T
	local PS = Config.PATH_STYLE or {}
	local pathMat = (PS.material and Enum.Material[PS.material]) or Enum.Material.Cobblestone
	local pathCol = PS.color and rgbT(PS.color) or Color3.fromRGB(178, 172, 160)
	part({ Name = "Ground", Size = Vector3.new(HALF * 2, 2, HALF * 2), Position = Vector3.new(0, -1, 0), Color = Color3.fromRGB(88, 150, 84), Material = Enum.Material.Grass }, world)
	cylinder({ Name = "Plaza", Height = 0.6, Diameter = 96, Position = Vector3.new(0, 0.1, 0), Color = pathCol:Lerp(Color3.new(1, 1, 1), 0.12), Material = pathMat }, world)
	cylinder({ Name = "PlazaRing", Height = 0.5, Diameter = HubWorld.PLAZA_R * 2, Position = Vector3.new(0, 0, 0), Color = pathCol:Lerp(Color3.new(0, 0, 0), 0.25), Material = pathMat }, world)
	-- Murs et plafond INVISIBLES, posés dans l'emprise : on ne sort jamais du hub, ni par les côtés ni en sautant très haut (hauteur des murs = plafond).
	local CEIL = 130
	local wc = HALF - WT / 2
	for _, w in ipairs({ { 0, -wc, HALF * 2, WT }, { 0, wc, HALF * 2, WT }, { wc, 0, WT, HALF * 2 }, { -wc, 0, WT, HALF * 2 } }) do
		part({ Name = "InvisibleWall", Size = Vector3.new(w[3], CEIL, w[4]), Position = Vector3.new(w[1], CEIL / 2, w[2]), Transparency = 1, CanQuery = false }, world)
	end
	part({ Name = "InvisibleCeiling", Size = Vector3.new(HALF * 2, 4, HALF * 2), Position = Vector3.new(0, CEIL + 2, 0), Transparency = 1, CanQuery = false }, world)

	-- Mare du village (décor : on la traverse sans nager) ; le pont de pierre Blender l'enjambe, des rochers la bordent. Même eau que la carte du jeu
	-- (verre bleu-vert, transparence 0,3), dessus à 0,2, bas enfoncé dans le sol (ni plaque qui flotte, ni dessous dans le plan de l'herbe).
	local pond = Config.HubPond
	part({ Name = "Pond", Size = Vector3.new(pond.w, 0.3, pond.d), Position = Vector3.new(pond.x, 0.05, pond.z), Color = Color3.fromRGB(84, 150, 158), Material = Enum.Material.Glass, Transparency = 0.3, CanCollide = false, CanQuery = false }, world)
	-- PASSE 4 DÉCOR : pont de bois procédural sur la mare (avant : modèle Blender scn_pont_pierre de 40 studs posé sur une mare de 18) ; planches
	-- jointives, garde-corps parallèles à poteaux réguliers, culées sur l'herbe des deux rives, pieux dans le fond
	local bp = HubWorld.bridgePlan(Config)
	for _, sp in ipairs(bp and bp.specs or {}) do
		local c = sp.color
		local bpart = part({ Name = sp.name, Size = Vector3.new(sp.size[1], sp.size[2], sp.size[3]), CFrame = CFrame.new(sp.pos[1], sp.pos[2], sp.pos[3]) * CFrame.Angles(0, sp.yaw, 0), Color = Color3.fromRGB(c[1], c[2], c[3]), Material = Enum.Material[sp.mat], CanCollide = sp.collide ~= false, Transparency = sp.transp or 0 }, world)
		if sp.canQuery == false then
			bpart.CanQuery = false
		end
		if sp.canTouch == false then
			bpart.CanTouch = false
		end
	end

	-- Fontaine centrale
	local fBase = cylinder({ Name = "FountainBase", Height = 2.4, Diameter = 16, Position = Vector3.new(0, 1.2, 0), Color = Color3.fromRGB(170, 170, 178), Material = Enum.Material.Marble }, world)
	local fWater = cylinder({ Name = "FountainWater", Height = 0.4, Diameter = 14, Position = Vector3.new(0, 2.5, 0), Color = Color3.fromRGB(90, 200, 255), Material = Enum.Material.Neon, Transparency = 0.35, CanCollide = false }, world)
	local spout = part({ Name = "Spout", Size = Vector3.new(1.4, 6, 1.4), Position = Vector3.new(0, 5, 0), Color = Color3.fromRGB(190, 190, 200), Material = Enum.Material.Marble }, world)
	local spray = Instance.new("ParticleEmitter")
	spray.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	spray.Color = ColorSequence.new(Color3.fromRGB(160, 225, 255))
	spray.Rate = 14
	spray.Lifetime = NumberRange.new(1, 1.6)
	spray.Speed = NumberRange.new(6, 10)
	spray.SpreadAngle = Vector2.new(25, 25)
	spray.Acceleration = Vector3.new(0, -14, 0)
	spray.Size = NumberSequence.new(0.5, 0)
	spray.LightEmission = 0.7
	spray.Parent = spout
	local fl = Instance.new("PointLight")
	fl.Color = Color3.fromRGB(120, 210, 255)
	fl.Range = 22
	fl.Brightness = 1.4
	fl.Parent = spout

	-- Point d'arrivée au sud de la place
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(14, 0.4, 14)
	spawn.Position = Vector3.new(0, 0.62, 34) -- bas à 0,42 : jamais dans le plan du dessus de la place (0,4), visible à travers le néon translucide
	spawn.Color = Color3.fromRGB(255, 226, 150)
	spawn.Material = Enum.Material.Neon
	spawn.Transparency = 0.45
	spawn.Parent = world

	-- Titre au-dessus de l'entrée
	local titlePost = part({ Name = "TitlePost", Size = Vector3.new(1.2, 14, 1.2), Position = Vector3.new(0, 7, 50), Color = Color3.fromRGB(90, 60, 40), Material = Enum.Material.Wood }, world)
	local titleBoard = part({ Name = "TitleBoard", Size = Vector3.new(24, 6, 0.8), Position = Vector3.new(0, 13, 49.5), Color = Color3.fromRGB(120, 84, 56), Material = Enum.Material.WoodPlanks }, world)
	billboard(titleBoard, Config.TITLE .. " : le hub", 0, 360, 70)
	local _, postCap = billboard(titlePost, "Entre dans un portail pour lancer ta partie", -4, 360, 40)
	postCap.MaxTextSize = 16 -- polish : l'ancien « .TextSize = 18 » était sans effet (TextScaled)

	-- Panneau des parties d'amis (la liste cliquable est dans l'interface, en haut à droite)
	local fp = part({ Name = "FriendsPost", Size = Vector3.new(1, 8, 1), Position = Vector3.new(-26, 4, 28), Color = Color3.fromRGB(90, 60, 40), Material = Enum.Material.Wood }, world)
	local fb = part({ Name = "FriendsBoard", Size = Vector3.new(11, 5, 0.7), Position = Vector3.new(-26, 8.6, 28), Color = Color3.fromRGB(46, 110, 80), Material = Enum.Material.WoodPlanks }, world)
	billboard(fb, "Parties de tes amis\nBouton « Amis » en haut à droite", 0, 300, 90)
	CollectionService:AddTag(fp, "HubFriendsPost")

	-- Portails de lancement : un arc au nord de la place, du solo à 5 joueurs
	local zones = {}
	local sizes = Config.Game.Sizes
	local R = 62
	for i, size in ipairs(sizes) do
		local a = math.rad(-72 + (i - 1) * 36) -- -72°..72° autour du nord (-Z)
		local cx, cz = math.sin(a) * R, -math.cos(a) * R
		local color = ZONE_COLORS[(i - 1) % #ZONE_COLORS + 1]
		local rot = CFrame.lookAt(Vector3.new(cx, 0, cz), Vector3.new(0, 0, 0))
		cylinder({ Name = "PortalRing" .. size, Height = 0.7, Diameter = 21, Position = Vector3.new(cx, 0.35, cz), Color = color:Lerp(Color3.new(1, 1, 1), 0.15), Material = Enum.Material.SmoothPlastic, CanCollide = false }, world)
		local padPart = cylinder({ Name = "PortalZone" .. size, Height = 0.6, Diameter = 18, Position = Vector3.new(cx, 0.55, cz), Color = color:Lerp(Color3.new(0, 0, 0), 0.55), Material = Enum.Material.SmoothPlastic, CanCollide = false }, world)
		padPart:SetAttribute("Size", size)
		CollectionService:AddTag(padPart, "PortalZone")
		for _, sx in ipairs({ -10.5, 10.5 }) do -- piliers de l'arche
			part({ Name = "Pillar", Size = Vector3.new(2, 14, 2), CFrame = rot * CFrame.new(sx, 7, -2), Color = Color3.fromRGB(205, 200, 210), Material = Enum.Material.Marble }, world)
		end
		local lintel = part({ Name = "Lintel", Size = Vector3.new(24, 2.4, 2.4), CFrame = rot * CFrame.new(0, 15, -2), Color = color, Material = Enum.Material.Neon }, world)
		local pl = Instance.new("PointLight")
		pl.Color = color
		pl.Range = 30
		pl.Brightness = 1.6
		pl.Parent = lintel
		local PL = Config.PORTAL_LABEL
		local label = billboard(lintel, "", 4 + (i % 2) * 1.5, PL.titleSize[1], PL.titleSize[2], { key = tostring(size), kind = "title", maxDist = PL.maxDist })
		label.Text = size == 1 and "SOLO" or (size .. " JOUEURS")
		local status = billboard(padPart, "Libre", 7 + (i % 2) * 1.2, PL.statusSize[1], PL.statusSize[2], { key = tostring(size), kind = "status", maxDist = PL.maxDist })
		status.TextColor3 = color:Lerp(Color3.new(1, 1, 1), 0.5)
		zones[size] = { part = padPart, status = status, center = Vector3.new(cx, 0, cz), radius = 9, color = color, title = label, size = size, mode = "arena" }
	end

	-- Portails du mode CHÂTEAU : second arc, plus au nord, couleur pierre et feu (clés « c1 » à « c5 »)
	local castleColor = Color3.fromRGB(255, 110, 60)
	for i, size in ipairs(sizes) do
		local a = math.rad(-72 + (i - 1) * 36)
		local cx, cz = math.sin(a) * 108, -math.cos(a) * 108
		local rot = CFrame.lookAt(Vector3.new(cx, 0, cz), Vector3.new(0, 0, 0))
		cylinder({ Name = "CastlePortalRing" .. size, Height = 0.7, Diameter = 21, Position = Vector3.new(cx, 0.35, cz), Color = castleColor, Material = Enum.Material.SmoothPlastic, CanCollide = false }, world)
		local padPart = cylinder({ Name = "CastlePortalZone" .. size, Height = 0.6, Diameter = 18, Position = Vector3.new(cx, 0.55, cz), Color = Color3.fromRGB(70, 36, 24), Material = Enum.Material.Slate, CanCollide = false }, world)
		padPart:SetAttribute("Size", size)
		padPart:SetAttribute("Mode", "castle")
		CollectionService:AddTag(padPart, "PortalZone")
		for _, sx in ipairs({ -10.5, 10.5 }) do -- piliers en pierre sombre, créneaux
			part({ Name = "CastlePillar", Size = Vector3.new(2.6, 16, 2.6), CFrame = rot * CFrame.new(sx, 8, -2), Color = Color3.fromRGB(112, 108, 120), Material = Enum.Material.Slate }, world)
			part({ Name = "CastleMerlon", Size = Vector3.new(3.4, 1.4, 3.4), CFrame = rot * CFrame.new(sx, 16.7, -2), Color = Color3.fromRGB(96, 92, 104), Material = Enum.Material.Slate }, world)
		end
		local lintel = part({ Name = "CastleLintel", Size = Vector3.new(24, 2.4, 2.4), CFrame = rot * CFrame.new(0, 15.5, -2), Color = castleColor, Material = Enum.Material.Neon }, world)
		local pl = Instance.new("PointLight")
		pl.Color = castleColor
		pl.Range = 30
		pl.Brightness = 1.6
		pl.Parent = lintel
		local PL = Config.PORTAL_LABEL
		local label = billboard(lintel, "", 4 + (i % 2) * 1.5, PL.titleSize[1] + 40, PL.titleSize[2], { key = "c" .. size, kind = "title", maxDist = PL.maxDist })
		label.Text = "CHÂTEAU · " .. (size == 1 and "SOLO" or (size .. " JOUEURS"))
		local status = billboard(padPart, "Libre", 7 + (i % 2) * 1.2, PL.statusSize[1], PL.statusSize[2], { key = "c" .. size, kind = "status", maxDist = PL.maxDist })
		status.TextColor3 = Color3.fromRGB(255, 190, 150)
		zones["c" .. size] = { part = padPart, status = status, center = Vector3.new(cx, 0, cz), radius = 9, color = castleColor, title = label, size = size, mode = "castle" }
	end
	local cb = part({ Name = "CastleBoard", Size = Vector3.new(15, 9, 0.7), CFrame = CFrame.lookAt(Vector3.new(0, 10, 78), Vector3.new(0, 10, 36)), Color = Color3.fromRGB(70, 46, 40), Material = Enum.Material.WoodPlanks }, world)
	for _, px in ipairs({ -6.5, 6.5 }) do -- PASSE 3 MONDE : le panneau flottait à 5,5 du sol ; deux poteaux le portent
		part({ Name = "CastleBoardPost", Size = Vector3.new(0.9, 11, 0.9), Position = Vector3.new(px, 5.5, 78.8), Color = Color3.fromRGB(90, 60, 40), Material = Enum.Material.Wood }, world)
	end
	billboard(cb, "Mode Château\nSalles à pièges : pics, lames, boulets, portes.\nCoffre final : œuf rare. Classement des temps.", 0, 420, 130)

	-- Panneaux d'explication : planches lisibles (SurfaceGui) tournées vers le point d'arrivée (0, 34).
	-- Retour Studio : l'ancien panneau (15 x 9 studs, 10 studs de haut, texte 27 px) était énorme, en l'air et passait sous le HUD. Maintenant :
	-- BOARD.w x BOARD.h studs (<= 14 x 7) à hauteur des yeux, texte <= 22 px (40 px par stud), 3 lignes courtes sans emoji, visibles jusqu'à 60 studs.
	local BOARD = { w = 12, h = 6, y = 4.6, canvas = Vector2.new(480, 240), title = 22, body = 18, maxDist = 60 }
	local SPAWN_LOOK = Vector3.new(0, 0, 34)
	local function board(name, pos, title, lines, color)
		local cy = BOARD.y
		local post = part({ Name = name .. "Post", Size = Vector3.new(0.8, cy - BOARD.h / 2 + 0.4, 0.8), Position = pos + Vector3.new(0, (cy - BOARD.h / 2 + 0.4) / 2, 0), Color = Color3.fromRGB(90, 60, 40), Material = Enum.Material.Wood }, world)
		local face = part({ Name = name, Size = Vector3.new(BOARD.w, BOARD.h, 0.5), CFrame = CFrame.lookAt(pos + Vector3.new(0, cy, 0), Vector3.new(SPAWN_LOOK.X, cy, SPAWN_LOOK.Z)), Color = Color3.fromRGB(46, 90, 64), Material = Enum.Material.WoodPlanks }, world)
		local sg = Instance.new("SurfaceGui")
		sg.Face = Enum.NormalId.Front
		sg.CanvasSize = BOARD.canvas
		sg.LightInfluence = 0
		sg.MaxDistance = BOARD.maxDist
		sg.Adornee = face
		sg.Parent = face
		local head = Instance.new("TextLabel")
		head.BackgroundTransparency = 1
		head.Position = UDim2.fromOffset(16, 12)
		head.Size = UDim2.new(1, -32, 0, 30)
		head.Font = FONT
		head.TextSize = BOARD.title
		head.TextColor3 = color
		head.Text = title
		head.Parent = sg
		local body = Instance.new("TextLabel")
		body.BackgroundTransparency = 1
		body.Position = UDim2.fromOffset(20, 52)
		body.Size = UDim2.new(1, -40, 1, -64)
		body.Font = Enum.Font.GothamMedium
		body.TextSize = BOARD.body
		body.TextWrapped = true
		body.TextXAlignment = Enum.TextXAlignment.Left
		body.TextYAlignment = Enum.TextYAlignment.Top
		body.TextColor3 = Color3.fromRGB(240, 250, 242)
		body.Text = table.concat(lines, "\n")
		body.Parent = sg
		return post
	end
	local G = Config.Game
	board("BoardHow", Vector3.new(22, 0, 22), "Comment jouer", {
		"Chipe des œufs et fais-les éclore.",
		"Cours sur le terrain pour aller plus vite.",
		"Tes pets rapportent des pièces.",
	}, Color3.fromRGB(255, 210, 63))
	-- PASSE 3 : panneau écarté du dossier de banc voisin (avant : à 1,2 stud, en (-14, 18))
	board("BoardParty", Vector3.new(-17, 0, 21), "Lancer une partie", {
		"1. Solo ou 2 à " .. G.MaxPlayers .. " joueurs : un portail.",
		"2. Entre dans le cercle du portail.",
		"3. Départ " .. G.CountdownFull .. " s après le dernier arrivé.",
	}, Color3.fromRGB(91, 227, 125))
	board("BoardFriends", Vector3.new(26, 0, 6), "Rejoindre des amis", {
		"Bouton « Amis » en haut à droite.",
		"Rejoins une partie ouverte d'un ami.",
		"Tes œufs sont protégés " .. G.LateJoinGrace .. " s en arrivant.",
	}, Color3.fromRGB(74, 163, 255))
	local benchItems, lampItems = {}, {}
	for i = 1, 6 do -- bancs autour de la fontaine
		local a = i / 6 * math.pi * 2 + 0.5
		local bx, bz = math.sin(a) * 15, math.cos(a) * 15
		-- VAGUE 1 : assise PLEINE posée au sol (bas à 0, dessus à 1,6 comme avant ; avant : planche de 0,6 qui flottait à 1,3), dossier posé dessus
		local look = CFrame.lookAt(Vector3.new(bx, 0.8, bz), Vector3.new(0, 0.8, 0))
		local seat = part({ Name = "BenchSeat", Size = Vector3.new(6, 1.6, 2), CFrame = look, Color = Color3.fromRGB(150, 104, 70), Material = Enum.Material.WoodPlanks }, world)
		local back = part({ Name = "BenchBack", Size = Vector3.new(6, 1.8, 0.4), CFrame = look * CFrame.new(0, 1.7, 0.8), Color = Color3.fromRGB(130, 90, 60), Material = Enum.Material.WoodPlanks }, world)
		benchItems[#benchItems + 1] = { seat = seat, back = back, x = bx, z = bz, rot = math.deg(a) }
	end
	-- Pas japonais (HubWorld.pathStones, pur) : posés sur l'herbe (bas à 0 ; avant : 0,35 à 0,5 au-dessus du sol), jamais l'un sur l'autre, même
	-- matériau que la place, teintés à peine de la couleur du portail visé
	for _, st in ipairs(HubWorld.pathStones(#sizes)) do
		local tint = st.castle and castleColor or ZONE_COLORS[(st.zone - 1) % #ZONE_COLORS + 1]
		cylinder({ Name = "PathStone", Height = 0.3, Diameter = HubWorld.STONE_D, Position = Vector3.new(st.x, 0.15, st.z), Color = pathCol:Lerp(tint, 0.18), Material = pathMat, CanCollide = false }, world)
	end
	local sparks = part({ Name = "Fireflies", Size = Vector3.new(160, 14, 160), Position = Vector3.new(0, 9, 0), Transparency = 1, CanCollide = false, CanQuery = false }, world)
	local ff = Instance.new("ParticleEmitter")
	ff.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	ff.Color = ColorSequence.new(Color3.fromRGB(255, 240, 150))
	ff.Rate = 10
	ff.Lifetime = NumberRange.new(4, 6)
	ff.Speed = NumberRange.new(0.5, 1.5)
	ff.SpreadAngle = Vector2.new(180, 180)
	ff.Size = NumberSequence.new(0.35)
	ff.LightEmission = 1
	ff.Parent = sparks

	-- Décor : lampadaires autour de la place, arbres, fleurs, rochers, collines
	for k = 0, 15 do
		local a = k / 16 * math.pi * 2
		lampItems[#lampItems + 1] = lamp(Vector3.new(math.sin(a) * 47, 0, math.cos(a) * 47), world)
	end
	-- Collines basses du pourtour (HubWorld.hillPlan, pur) : calottes d'herbe comme la lisière de la carte du jeu, mêmes verts, solides (on peut y
	-- monter), sans ombre portée. Remplacent les 12 sphères vertes de 120 à 200 studs (jusqu'à 48 de haut) posées à 250 du centre.
	local hills = HubWorld.hillPlan(Config)
	for k, hl in ipairs(hills) do
		local R = (hl.r * hl.r + hl.h * hl.h) / (2 * hl.h)
		local b = part({ Name = "Hill", Shape = Enum.PartType.Ball, Size = Vector3.new(R * 2, R * 2, R * 2), Position = Vector3.new(hl.x, hl.h - R, hl.z), Color = rgbT(HubWorld.HILL_COLORS[(k % 2) + 1]), Material = Enum.Material.Grass }, world)
		b.CastShadow = false
	end
	-- VAGUE 1 : jamais d'arbre sur un portail (arcs de rayon 62 et 108) ni dans la mare (HubWorld.treeFree, pur et testé) ; PASSE 3 : ni sur un chemin,
	-- une colline, le décor catalogue, ni hors de l'emprise
	local reserved = HubWorld.reserved(Config)
	local planted, tries = 0, 0
	local trees = {}
	while planted < 46 and tries < 600 do
		tries += 1
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(62, 140)
		local tx, tz = math.sin(a) * r, math.cos(a) * r
		local inside = math.abs(tx) <= HALF - WT - 9 and math.abs(tz) <= HALF - WT - 9
		if inside and HubWorld.treeFree(tx, tz, #sizes, Config.HubPond) and clearOfList(reserved, tx, tz, 5) and clearOfList(hills, tx, tz, 7) and clearOfList(trees, tx, tz, 9) then
			planted += 1
			trees[#trees + 1] = { x = tx, z = tz, r = 0 }
			tree(Vector3.new(tx, 0, tz), world, rng)
		end
	end
	local flowerColors = { Color3.fromRGB(255, 120, 150), Color3.fromRGB(255, 220, 90), Color3.fromRGB(190, 140, 255), Color3.fromRGB(120, 220, 255) }
	for _ = 1, 90 do
		local a, r = rng:NextNumber(0, math.pi * 2), rng:NextNumber(52, 120)
		local fx, fz = math.sin(a) * r, math.cos(a) * r
		if clearOfList(reserved, fx, fz, 0.6) and clearOfList(hills, fx, fz, 1) and clearOfList(trees, fx, fz, 1.8) then
			part({ Name = "Flower", Shape = Enum.PartType.Ball, Size = Vector3.new(0.9, 0.9, 0.9), Position = Vector3.new(fx, 0.45, fz), Color = flowerColors[rng:NextInteger(1, #flowerColors)], CanCollide = false }, world)
		end
	end
	return { spawn = spawn, zones = zones, folder = world, fountainParts = { fBase, fWater, spout }, benchItems = benchItems, lampItems = lampItems }
end

return HubWorld
