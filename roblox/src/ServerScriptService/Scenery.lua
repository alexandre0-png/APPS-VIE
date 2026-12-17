-- ModuleScript : ServerScriptService/Scenery
-- Décor de la carte (REFONTE lot 2 : carte 700 x 500, géométrie de MapGeo) : place du marché, territoires, chemins, eau, château, arène, relief,
-- secrets. Tout en Parts de base ; les outils de construction de Builder sont injectés (h.part, h.ball, h.tree, h.torch, h.sign). Chaque fonction
-- retourne le nombre de Parts créées (budget mobile).
local CollectionService = game:GetService("CollectionService")

local Scenery = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local function cyl(h, props, parent, diameter, height, pos, rotY)
	-- cylindre à axe vertical : height = hauteur, diameter = diamètre
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new(height, diameter, diameter)
	props.CFrame = CFrame.new(pos) * CFrame.Angles(0, rotY or 0, math.pi / 2)
	return h.part(props, parent)
end

local function light(parent, color, range, brightness)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Parent = parent
	return l
end

-- PASSE 4 DÉCOR : ponts et pontons de bois décrits par Shared/BridgeKit (pur, partagé avec le hub). Résolu au premier usage ; les tests hors
-- Roblox l'injectent (Scenery.BridgeKit = module chargé) faute de `require`.
function Scenery.kit()
	if Scenery.BridgeKit then
		return Scenery.BridgeKit
	end
	local ok, mod = pcall(function()
		return require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("BridgeKit"))
	end)
	if ok and type(mod) == "table" then
		Scenery.BridgeKit = mod
	end
	return Scenery.BridgeKit
end

-- Plans purs des ponts de bois et des pontons (utilisés par la construction ET par tests/carte.luau) ; nil sans BridgeKit.
function Scenery.woodBridgePlan(b, M2)
	local kit = Scenery.kit()
	if not kit or b.stone then
		return nil
	end
	local rv = M2.rivers[b.river]
	local half = rv and rv.width / 2 or 4
	return kit.wood({ x = b.x, z = b.z, axis = b.axis, len = b.len, w = b.w, deckTop = Scenery.DECK_TOP, piles = { -(half - 1.5), half - 1.5 }, guardH = Scenery.RAIL_H, bedY = Scenery.BED_TOP })
end

function Scenery.dockPlan(dk)
	local kit = Scenery.kit()
	local len = math.sqrt((dk.bx - dk.ax) ^ 2 + (dk.bz - dk.az) ^ 2)
	if not kit or len <= 1 then
		return nil
	end
	local ux, uz = (dk.bx - dk.ax) / len, (dk.bz - dk.az) / len
	return kit.wood({ name = "Dock", x = (dk.ax + dk.bx) / 2, z = (dk.az + dk.bz) / 2, ux = ux, uz = uz, len = len, w = dk.w, deckTop = Scenery.DECK_TOP, abutments = "start",
		guards = false, postH = 2.4, railLevels = { 1 }, postEvery = 6, piles = { len / 2 - 0.8, len / 2 - 5 }, groundY = Scenery.SHORE_TOP, bedY = Scenery.BED_TOP })
end

-- Spec pure (BridgeKit, ZoneDecor) -> Part. shape "Block" | "Ball" | "Cylinder" (cylindre debout : size = { diamètre, hauteur, - }).
-- CFrame = position * rotation verticale (yaw) * inclinaison (rx, rz). Retourne la Part.
function Scenery.specPart(h, sp, parent)
	local c = sp.color or { 200, 200, 200 }
	local props = { Name = sp.name, Color = Color3.fromRGB(c[1], c[2], c[3]), Material = Enum.Material[sp.mat or "SmoothPlastic"], CanCollide = sp.collide ~= false, Transparency = sp.transp or 0 }
	if sp.canQuery == false then
		props.CanQuery = false
	end
	if sp.canTouch == false then
		props.CanTouch = false
	end
	if sp.shadow == false then
		props.CastShadow = false
	end
	local p, s = sp.pos, sp.size
	local cf = CFrame.new(p[1], p[2], p[3]) * CFrame.Angles(0, sp.yaw or 0, 0) * CFrame.Angles(sp.rx or 0, 0, sp.rz or 0)
	if sp.shape == "Cylinder" then
		props.Shape = Enum.PartType.Cylinder
		props.Size = Vector3.new(s[2], s[1], s[1])
		cf = cf * CFrame.Angles(0, 0, math.pi / 2)
	else
		if sp.shape == "Ball" then
			props.Shape = Enum.PartType.Ball
		end
		props.Size = Vector3.new(s[1], s[2], s[3])
	end
	props.CFrame = cf
	return h.part(props, parent)
end

local function emitter(parent, color, rate, speed, life, size, accel)
	local e = Instance.new("ParticleEmitter")
	e.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	e.Color = ColorSequence.new(color)
	e.Rate = rate
	e.Lifetime = NumberRange.new(life * 0.7, life)
	e.Speed = NumberRange.new(speed * 0.5, speed)
	e.SpreadAngle = Vector2.new(40, 40)
	e.Acceleration = accel or Vector3.new(0, 0, 0)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
	e.LightEmission = 0.8
	e.Parent = parent
	return e
end

---------------------------------------------------------------- Château : 5 salles à pièges, entrée, coffre final, tableau des temps
-- Construit le donjon décrit par Castle (géométrie pure). Retourne (monde, nombre de Parts) : monde.rooms[r] = { spikes = { {base, spikes} }, blades = {...},
-- balls = {...}, door }, monde.chest (Part), monde.entry (Part), monde.board (TextLabel). Les pièges sont animés côté serveur (voir Main).
-- REFONTE (lot 2) : `entry` (facultatif, Vector3) = porte du donjon sur le plateau du château ; l'entrée et le tableau des temps y sont posés.
function Scenery.castle(h, parent, Castle, entry)
	local world = { rooms = {} }
	local n = 0
	local function P(props)
		n += 1
		return h.part(props, parent)
	end
	local W, L = Castle.ROOM_WIDTH, Castle.ROOM_LENGTH
	for r = 1, Castle.ROOMS do
		local room = Castle.room(r)
		local cx, cz = Castle.toWorld(r, 0, L / 2)
		local rec = { spikes = {}, blades = {}, balls = {}, knights = {} }
		world.rooms[r] = rec
		P({ Name = "CastleFloor" .. r, Size = Vector3.new(W, 1, L), Position = Vector3.new(cx, -0.5, cz), Color = r % 2 == 0 and rgb(122, 118, 132) or rgb(104, 100, 114), Material = Enum.Material.Slate })
		for _, sx in ipairs({ -1, 1 }) do
			P({ Name = "CastleWall", Size = Vector3.new(2, 14, L), Position = Vector3.new(cx + sx * (W / 2 + 1), 7, cz), Color = rgb(96, 92, 106), Material = Enum.Material.Slate })
		end
		-- liseré de salle (couleur de difficulté : de vert à rouge) et torches
		local heat = (r - 1) / (Castle.ROOMS - 1)
		local ex, ez = Castle.toWorld(r, 0, 0.6)
		P({ Name = "CastleStartLine", Size = Vector3.new(W, 0.15, 1.2), Position = Vector3.new(ex, 0.08, ez), Color = Color3.fromRGB(math.floor(80 + 175 * heat), math.floor(230 - 150 * heat), 90), Material = Enum.Material.Neon, CanCollide = false })
		for _, sx in ipairs({ -1, 1 }) do
			local tx, tz = Castle.toWorld(r, sx * (W / 2 - 1), 4)
			local torch = P({ Name = "CastleTorch", Size = Vector3.new(1, 1, 1), Position = Vector3.new(tx, 6, tz), Color = rgb(255, 150, 60), Material = Enum.Material.Neon, CanCollide = false })
			light(torch, rgb(255, 170, 90), 22, 1)
		end
		-- pics : plaque + pointes (la pointe monte quand le danger approche)
		for i, sp in ipairs(Castle.spikes(room)) do
			local wx, wz = Castle.toWorld(r, sp.lx, sp.lz)
			local base = P({ Name = "SpikePlate", Size = Vector3.new(6.4, 0.3, 6.4), Position = Vector3.new(wx, 0.15, wz), Color = rgb(70, 70, 80), Material = Enum.Material.Metal, CanCollide = false })
			local tip = P({ Name = "SpikeTips", Size = Vector3.new(5, 1.6, 5), Position = Vector3.new(wx, -1, wz), Color = rgb(210, 214, 222), Material = Enum.Material.Metal, CanCollide = false })
			rec.spikes[i] = { base = base, tip = tip, wx = wx, wz = wz }
		end
		-- lames : un bras traversant (deux demi-bras) autour d'un moyeu
		for i, bl in ipairs(Castle.blades(room)) do
			local wx, wz = Castle.toWorld(r, bl.lx, bl.lz)
			P({ Name = "BladeHub", Size = Vector3.new(2.4, 2.4, 2.4), Position = Vector3.new(wx, 1.4, wz), Color = rgb(60, 60, 70), Material = Enum.Material.Metal, CanCollide = false })
			local arm = P({ Name = "BladeArm", Size = Vector3.new(bl.arm * 2, 0.5, 1.4), Position = Vector3.new(wx, 1.4, wz), Color = rgb(215, 220, 232), Material = Enum.Material.Metal, CanCollide = false })
			CollectionService:AddTag(arm, "CastleBlade") -- le client joue la boucle de la lame selon la distance
			rec.blades[i] = { arm = arm, wx = wx, wz = wz }
		end
		-- boulets : sphère qui traverse la salle (cachée sous le sol pendant la pause)
		for i, ba in ipairs(Castle.balls(room)) do
			local wx, wz = Castle.toWorld(r, 0, ba.lz)
			local ball = h.ball({ Name = "Boulder", Size = Vector3.new(ba.radius * 2, ba.radius * 2, ba.radius * 2), Position = Vector3.new(wx, -10, wz), Color = rgb(122, 127, 140), Material = Enum.Material.Slate }, parent)
			n += 1
			CollectionService:AddTag(ball, "CastleBall")
			rec.balls[i] = { part = ball, wz = wz }
		end
		-- chevaliers : silhouette d'armure (pilote de la logique ; remplacée par le modèle Blender si chargé)
		for i, kn in ipairs(Castle.knights(room)) do
			local wx, wz = Castle.toWorld(r, 0, kn.lz)
			local k = P({ Name = "CastleKnight", Size = Vector3.new(3, 6, 3), Position = Vector3.new(wx, 3, wz), Color = rgb(150, 156, 170), Material = Enum.Material.Metal, CanCollide = false })
			rec.knights[i] = { part = k, wz = wz }
		end
		-- porte de fin de salle (s'ouvre par intervalles)
		local dx, dz = Castle.toWorld(r, 0, L - 1)
		rec.door = P({ Name = "CastleDoor" .. r, Size = Vector3.new(W, 9, 1.2), Position = Vector3.new(dx, 4.5, dz), Color = rgb(74, 74, 82), Material = Enum.Material.Metal })
		rec.doorClosedY, rec.doorX, rec.doorZ = 4.5, dx, dz
	end
	-- entrée (le joueur peut y entrer depuis l'arène) : arche et invite
	local ex, ez = Castle.toWorld(1, 0, -6)
	local ey = 0
	if entry then
		ex, ey, ez = entry.X, entry.Y, entry.Z
	end
	local entryPart = P({ Name = "CastleEntry", Size = Vector3.new(14, 1, 8), Position = Vector3.new(ex, ey + 0.5, ez), Color = rgb(255, 110, 60), Material = Enum.Material.Neon, CanCollide = false, Transparency = 0.3 })
	for _, sx in ipairs({ -8, 8 }) do
		P({ Name = "CastleGatePillar", Size = Vector3.new(3, 16, 3), Position = Vector3.new(ex + sx, ey + 8, ez), Color = rgb(112, 108, 120), Material = Enum.Material.Slate })
	end
	P({ Name = "CastleGateTop", Size = Vector3.new(19, 3, 3), Position = Vector3.new(ex, ey + 17, ez), Color = rgb(96, 92, 104), Material = Enum.Material.Slate })
	local pr = Instance.new("ProximityPrompt")
	pr.ActionText = "Entrer"
	pr.ObjectText = "🏰 Le Château"
	pr.HoldDuration = 0.8
	pr.MaxActivationDistance = 14
	pr.RequiresLineOfSight = false
	CollectionService:AddTag(pr, "CastleEntry")
	pr.Parent = entryPart
	world.entry = entryPart
	-- coffre final au bout de la salle 5
	local cx2, cz2 = Castle.toWorld(Castle.ROOMS, 0, L - 5)
	local chest = P({ Name = "CastleChest", Size = Vector3.new(6, 4, 4), Position = Vector3.new(cx2, 2, cz2), Color = rgb(150, 98, 44), Material = Enum.Material.Wood })
	P({ Name = "CastleChestLid", Size = Vector3.new(6.4, 1.4, 4.4), Position = Vector3.new(cx2, 4.4, cz2), Color = rgb(232, 185, 35), Material = Enum.Material.Metal, CanCollide = false })
	light(chest, rgb(255, 215, 90), 26, 1.6)
	local cp = Instance.new("ProximityPrompt")
	cp.ActionText = "Ouvrir le coffre"
	cp.ObjectText = "🏆 Trésor du Château"
	cp.HoldDuration = 1
	cp.MaxActivationDistance = 12
	cp.RequiresLineOfSight = false
	CollectionService:AddTag(cp, "CastleChest")
	cp.Parent = chest
	world.chest = chest
	-- tableau des meilleurs temps, à l'entrée
	local bx, bz = Castle.toWorld(1, 18, -6)
	if entry then
		bx, bz = ex - 18, ez
	end
	local board = P({ Name = "CastleBoard", Size = Vector3.new(11, 7, 0.7), Position = Vector3.new(bx, ey + 6, bz), Color = rgb(40, 30, 34), Material = Enum.Material.WoodPlanks })
	local bb = Instance.new("BillboardGui")
	bb.Adornee = board
	bb.Size = UDim2.fromOffset(360, 200)
	bb.MaxDistance = 110
	bb.LightInfluence = 0
	bb.Parent = board
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(1, 1)
	label.Font = Enum.Font.GothamBold
	label.TextSize = 18
	label.TextColor3 = rgb(255, 214, 120)
	label.Text = "🏰 Meilleurs temps\n(aucun pour l'instant)"
	label.Parent = bb
	world.board = label
	return world, n
end

---------------------------------------------------------------- Nid de paille sous un œuf (repli procédural de NidOeufs)
function Scenery.nest(h, position, parent)
	local n = 0
	cyl(h, { Name = "NestBase", Color = rgb(196, 150, 70), Material = Enum.Material.Fabric, CanCollide = false, CanQuery = false }, parent, 6, 0.5, position + Vector3.new(0, 0.3, 0))
	cyl(h, { Name = "NestRim", Color = rgb(150, 104, 44), Material = Enum.Material.Fabric, CanCollide = false, CanQuery = false }, parent, 6.8, 0.35, position + Vector3.new(0, 0.2, 0))
	n += 2
	for i = 1, 8 do -- brins de paille dépassant du bord
		local a = i / 8 * math.pi * 2
		h.part({ Name = "NestStraw", Size = Vector3.new(0.3, 0.25, 1.6), CFrame = CFrame.new(position + Vector3.new(math.cos(a) * 3.2, 0.55, math.sin(a) * 3.2)) * CFrame.Angles(0, -a + math.pi / 2, 0), Color = rgb(226, 190, 100), Material = Enum.Material.Fabric, CanCollide = false, CanQuery = false }, parent)
		n += 1
	end
	return n
end

---------------------------------------------------------------- Piédestal hexagonal des emplacements (lumières chaudes)
-- Trois dalles croisées à 60° dessinent un hexagone ; liseré néon chaud. Retourne le nombre de Parts.
function Scenery.pedestal(h, position, parent, warm, diam, noGlow)
	-- diam / noGlow (lot 5) : les 20 emplacements d'une base sont espacés de 9 studs : dalle de 8,6 studs et pas d'anneau lumineux (budget de Parts, aucun chevauchement coplanaire)
	local d = diam or 9.6
	cyl(h, { Name = "PedestalSlab", Color = rgb(210, 200, 184), Material = Enum.Material.Marble, CanCollide = false }, parent, d, 0.5, position)
	if noGlow then
		return 1
	end
	cyl(h, { Name = "PedestalGlow", Color = warm or rgb(255, 190, 90), Material = Enum.Material.Neon, CanCollide = false, Transparency = 0.45 }, parent, d + 0.8, 0.15, position + Vector3.new(0, -0.15, 0))
	return 2
end

---------------------------------------------------------------- Aura des raretés élevées : cercle runique au sol, piliers, particules
-- style = Config.auraStyle(...) ; color = couleur de rareté. Disparaît seule après style.seconds (Debris côté appelant). Retourne (ancre, nombre de Parts).
function Scenery.aura(h, position, parent, style, color)
	local n = 0
	local anchor = h.part({ Name = "AuraAnchor", Size = Vector3.new(1, 1, 1), Position = position, Transparency = 1, CanCollide = false, CanQuery = false }, parent)
	n += 1
	-- lot 8A : toutes les pièces sont ENFANTS de l'ancre (le Debris de l'appelant détruit l'ancre seule : avant, anneaux, glyphes et sommet du pilier
	-- restaient dans le Workspace à chaque éclosion Légendaire+ ; fuite trouvée par le test de charge de 10 min)
	cyl(h, { Name = "RuneRing", Color = color, Material = Enum.Material.Neon, Transparency = 0.25, CanCollide = false, CanQuery = false }, anchor, 11, 0.15, position + Vector3.new(0, 0.2, 0))
	cyl(h, { Name = "RuneRingInner", Color = color, Material = Enum.Material.Neon, Transparency = 0.5, CanCollide = false, CanQuery = false }, anchor, 7, 0.15, position + Vector3.new(0, 0.25, 0))
	n += 2
	for i = 1, style.runes do -- glyphes : petits blocs néon répartis sur le cercle
		local a = i / style.runes * math.pi * 2
		h.part({ Name = "Rune", Size = Vector3.new(0.5, 0.2, 1.1), CFrame = CFrame.new(position + Vector3.new(math.cos(a) * 4.6, 0.3, math.sin(a) * 4.6)) * CFrame.Angles(0, -a, 0), Color = color, Material = Enum.Material.Neon, CanCollide = false, CanQuery = false }, anchor)
		n += 1
	end
	local em = emitter(anchor, color, style.rate, 7, 1.6, 0.5, Vector3.new(0, 2, 0))
	em.SpreadAngle = Vector2.new(25, 25)
	light(anchor, color, 24, 1.6)
	if style.pillar then -- Beam : pilier de lumière
		local top = h.part({ Name = "AuraTop", Size = Vector3.new(1, 1, 1), Position = position + Vector3.new(0, 26, 0), Transparency = 1, CanCollide = false, CanQuery = false }, anchor)
		n += 1
		local a0, a1 = Instance.new("Attachment"), Instance.new("Attachment")
		a0.Parent = anchor
		a1.Parent = top
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.Width0, beam.Width1 = 3.2, 1.2
		beam.Color = ColorSequence.new(color)
		beam.Transparency = NumberSequence.new(0.3)
		beam.LightEmission = 1
		beam.FaceCamera = true
		beam.Parent = anchor
	end
	return anchor, n
end

---------------------------------------------------------------- Eau : rivières en polylignes, murs invisibles, ponts, lacs, pontons, cabane, cascade
-- REFONTE (lot 2). Hauteurs des dessus (jamais deux surfaces coplanaires qui se recouvrent, écart >= 0,06) : chemins de terre 0,04 / 0,10 (coudes 0,16),
-- disques des territoires 0,22, routes pavées 0,28 / 0,34 (coudes 0,40), bord de la place 0,46, place 0,52, place du Grand Œuf 0,58, rives des lacs 0,16,
-- rivière du Nord et ruisseau des Saules 0,64 / 0,70 (coudes 0,76), ruisseau du Moulin 0,88, lacs 0,94, douve 1,00, pontons 1,10, fontaine 1,30.
-- Une Part d'eau par segment (deux hauteurs alternées, disque aux sommets : jamais deux faces coplanaires), pile sous le pont du château (on ne
-- passe pas dessous), planches des ponts de bois. VAGUE 1 : plus de mur invisible sur la rivière du Nord (G.riverWalls est vide sauf si
-- Map2.riverWall = true) ; garde-corps solides sur tous les ponts.
local WATER = Color3.fromRGB(84, 150, 158) -- PASSE 2 MONDE : bleu-vert doux (avant : bleu vif 60, 150, 220)
-- PASSE 2 MONDE (« eau bizarre », « eau qui s'arrête ») : l'eau est posée AU RAS du sol (dessus à WATER_TOP, avant 0,8 : une plaque bleue flottante
-- à bord droit), sur un lit sombre et entre deux berges de gravier au niveau du lit (aucune arête vive : herbe -> gravier -> eau). Les hauteurs sont
-- distinctes de celles des chemins (0,08 à 0,2) : pas de scintillement là où une dalle touche une berge.
Scenery.WATER_TOP = 0.2
Scenery.BED_TOP = 0.025
Scenery.BANK_TOP = 0.085 -- PASSE 2 MONDE : berges (galets) au-dessus du lit, rive des lacs encore au-dessus : 3 couches à 0,06 d'écart (jamais de z-fighting)
Scenery.SHORE_TOP = 0.145
Scenery.BANK_W = 3
local BED = Color3.fromRGB(58, 92, 88)
local GRAVEL = Color3.fromRGB(140, 134, 118)
Scenery.RAIL_H = 3.2 -- VAGUE 1 : hauteur des garde-corps des ponts (solides)
Scenery.DECK_TOP = 0.7 -- PASSE 4 DÉCOR : dessus du tablier des ponts et pontons de bois (eau à 0,2, chemins à 0,14 : petite marche franchissable)
-- VAGUE 1 (eau, niveau 1 : 0 Part de plus) : plaques d'eau en verre translucide avec un léger reflet ; elles restent SANS collision (on entre et on
-- sort de l'eau à pied, aucun mur invisible) ; la texture d'eau se pose sur la face plate des cylindres (voir Builder.dressTextures).
Scenery.WATER_REFLECT = 0.12

local function flatSeg(h, props, parent, ax, az, bx, bz, width, y, thick)
	local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
	props.Size = Vector3.new(width, thick or 0.3, len)
	props.CFrame = CFrame.lookAt(Vector3.new((ax + bx) / 2, y, (az + bz) / 2), Vector3.new(bx, y, bz))
	return h.part(props, parent)
end
Scenery.flatSeg = flatSeg

-- Distance d'un point à une polyligne { {x, z}, ... } (pur).
function Scenery.polyDist(px, pz, pts)
	local best = math.huge
	for k = 1, #pts - 1 do
		local ax, az, bx, bz = pts[k][1], pts[k][2], pts[k + 1][1], pts[k + 1][2]
		local dx, dz = bx - ax, bz - az
		local l2 = dx * dx + dz * dz
		local t = l2 > 0 and math.max(0, math.min(1, ((px - ax) * dx + (pz - az) * dz) / l2)) or 0
		best = math.min(best, math.sqrt((px - ax - dx * t) ^ 2 + (pz - az - dz * t) ^ 2))
	end
	return best
end

-- Extrémités d'une rivière posées sur une borne de la zone jouable : prolongées jusqu'au bord du sol (Map2.backdrop), la rivière traverse la carte. Pur.
function Scenery.riverRun(cfg, rv)
	local M2 = cfg.Map2
	local B, bw, bd = M2.bounds, M2.backdrop.w / 2, M2.backdrop.d / 2
	local pts = {}
	for k, p in ipairs(rv.pts) do
		pts[k] = { p[1], p[2] }
	end
	local function stretch(e, nb)
		local dx, dz = e[1] - nb[1], e[2] - nb[2]
		local onEdge = math.abs(e[1] - B.x0) < 0.5 or math.abs(e[1] - B.x1) < 0.5 or math.abs(e[2] - B.z0) < 0.5 or math.abs(e[2] - B.z1) < 0.5
		local l = math.sqrt(dx * dx + dz * dz)
		if not onEdge or l < 1e-6 then
			return
		end
		dx, dz = dx / l, dz / l
		local t = math.huge
		if math.abs(dx) > 1e-6 then
			t = math.min(t, ((dx > 0 and bw or -bw) - e[1]) / dx)
		end
		if math.abs(dz) > 1e-6 then
			t = math.min(t, ((dz > 0 and bd or -bd) - e[2]) / dz)
		end
		if t > 0 and t < math.huge then
			e[1], e[2] = e[1] + dx * t, e[2] + dz * t
		end
	end
	if #pts >= 2 then
		stretch(pts[1], pts[2])
		stretch(pts[#pts], pts[#pts - 1])
	end
	return pts
end

function Scenery.rivers(h, parent, cfg, G)
	local n = 0
	local M2 = cfg.Map2
	local WT, BT, BW = Scenery.WATER_TOP, Scenery.BED_TOP, Scenery.BANK_W
	for ri, rv in ipairs(M2.rivers) do
		local pts = Scenery.riverRun(cfg, rv)
		local bank = ri == 1 and BW or 1.5
		-- un affluent qui finit DANS un autre cours d'eau s'arrête à sa rive (+ 0,5) : pas de deux plaques d'eau superposées
		local last = pts[#pts]
		local bankCut = 0 -- berges d'un affluent : s'arrêtent au bord extérieur des berges du cours d'eau rejoint (pas de berges superposées)
		for rj, other in ipairs(M2.rivers) do
			local d = Scenery.polyDist(last[1], last[2], other.pts)
			if rj ~= ri and d < other.width / 2 then
				local prev = pts[#pts - 1]
				local dx, dz = last[1] - prev[1], last[2] - prev[2]
				local l = math.sqrt(dx * dx + dz * dz)
				local back = other.width / 2 - d - 0.5
				if l > back + 1 then
					last[1], last[2] = last[1] - dx / l * back, last[2] - dz / l * back
					bankCut = (rj == 1 and BW or 1.5) + 0.5
				end
			end
		end
		-- départ dans un bassin (Map2.fallPool) : l'eau du ruisseau commence au bord du bassin (+ 0,5)
		local fp = M2.fallPool
		if fp then
			local first, nxt = pts[1], pts[2]
			if math.sqrt((first[1] - fp.x) ^ 2 + (first[2] - fp.z) ^ 2) < fp.r then
				-- sortie du rayon (départ + t * u) au cercle de rayon r - 0,5 : l'eau du ruisseau mord de 0,5 dans celle du bassin
				local dx, dz = nxt[1] - first[1], nxt[2] - first[2]
				local l = math.sqrt(dx * dx + dz * dz)
				local ux, uz = dx / l, dz / l
				local fx, fz = first[1] - fp.x, first[2] - fp.z
				local b = ux * fx + uz * fz
				local rr = fp.r - 0.5
				local t = -b + math.sqrt(math.max(0, b * b - (fx * fx + fz * fz - rr * rr)))
				if t > 0 and t < l - 1 then
					first[1], first[2] = first[1] + ux * t, first[2] + uz * t
				end
			end
		end
		for k = 1, #pts - 1 do
			local ax, az, bx, bz = pts[k][1], pts[k][2], pts[k + 1][1], pts[k + 1][2]
			local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
			if len > 1e-6 then
				local nx, nz = -(bz - az) / len, (bx - ax) / len -- normale horizontale
				flatSeg(h, { Name = rv.name, Color = WATER, Material = Enum.Material.Glass, Transparency = 0.3, Reflectance = Scenery.WATER_REFLECT, CanCollide = false, CanQuery = false }, parent, ax, az, bx, bz, rv.width, WT - 0.1, 0.2)
				flatSeg(h, { Name = "RiverBed", Color = BED, Material = Enum.Material.Slate, CanCollide = false, CanQuery = false }, parent, ax, az, bx, bz, rv.width, BT - 0.1, 0.2)
				local ux, uz = (bx - ax) / len, (bz - az) / len
				local sEnd = len
				if k == #pts - 1 and bankCut > 0 and len > bankCut + 1 then
					sEnd = len - bankCut
				end
				-- berges interrompues sous chaque pont (le chemin y arrive : pas de galets sous la dalle du chemin, aucun z-fighting)
				local pieces = { [-1] = { { 0, sEnd } }, [1] = { { 0, sEnd } } } -- morceaux de berge, par côté
				local function cutOut(lo, hi, side)
					local nextP = {}
					for _, pc in ipairs(pieces[side]) do
						if hi <= pc[1] or lo >= pc[2] then
							nextP[#nextP + 1] = pc
						else
							if lo > pc[1] then
								nextP[#nextP + 1] = { pc[1], lo }
							end
							if hi < pc[2] then
								nextP[#nextP + 1] = { hi, pc[2] }
							end
						end
					end
					pieces[side] = nextP
				end
				for _, br in ipairs(G.bridges or {}) do
					if br.river == ri and br.cross then
						local s0 = (br.cross.x - ax) * ux + (br.cross.z - az) * uz
						local off = math.abs((br.cross.x - ax) * nx + (br.cross.z - az) * nz)
						local cut = math.max(br.w / 2, M2.pathHalf or 5) + 1.5
						if off < rv.width and s0 > -cut and s0 < sEnd + cut then
							cutOut(s0 - cut, s0 + cut, -1)
							cutOut(s0 - cut, s0 + cut, 1)
						end
					end
				end
				-- et partout où l'emprise d'un tronçon de chemin (rectangle englobant de la dalle tournée, + 1) recouvre la bande des berges
				for _, pth in ipairs(M2.paths or {}) do
					if (pth.y or 0) == 0 then
						local ph = pth.kind == "minor" and (M2.minorHalf or 3) or (M2.pathHalf or 5)
						for q = 1, #pth.pts - 1 do
							local qax, qaz, qbx, qbz = pth.pts[q][1], pth.pts[q][2], pth.pts[q + 1][1], pth.pts[q + 1][2]
							local ql = math.sqrt((qbx - qax) ^ 2 + (qbz - qaz) ^ 2)
							if ql > 1e-6 then
								local lx, lz = math.abs(qbx - qax) / ql, math.abs(qbz - qaz) / ql
								local hx = lz * ph + lx * ql / 2 + 1
								local hz = lx * ph + lz * ql / 2 + 1
								local mx, mz = (qax + qbx) / 2, (qaz + qbz) / 2
								-- coins du rectangle englobant projetés sur l'axe (s) et la normale (o) du tronçon de rivière
								local smin, smax, omin, omax = math.huge, -math.huge, math.huge, -math.huge
								for _, c in ipairs({ { -1, -1 }, { -1, 1 }, { 1, -1 }, { 1, 1 } }) do
									local cx, cz = mx + c[1] * hx - ax, mz + c[2] * hz - az
									local sc, oc = cx * ux + cz * uz, cx * nx + cz * nz
									smin, smax = math.min(smin, sc), math.max(smax, sc)
									omin, omax = math.min(omin, oc), math.max(omax, oc)
								end
								local inner, outer = rv.width / 2, rv.width / 2 + bank
								if omax > inner and omin < outer then
									cutOut(smin, smax, 1)
								end
								if omin < -inner and omax > -outer then
									cutOut(smin, smax, -1)
								end
							end
						end
					end
				end
				for _, side in ipairs({ -1, 1 }) do
					local o = side * (rv.width / 2 + bank / 2)
					for _, pc in ipairs(pieces[side]) do
						if pc[2] - pc[1] > 0.5 then
							local px0, pz0, px1, pz1 = ax + ux * pc[1], az + uz * pc[1], ax + ux * pc[2], az + uz * pc[2]
							flatSeg(h, { Name = "RiverBank", Color = GRAVEL, Material = Enum.Material.Pebble, CanCollide = false, CanQuery = false }, parent, px0 + nx * o, pz0 + nz * o, px1 + nx * o, pz1 + nz * o, bank, Scenery.BANK_TOP - 0.1, 0.2)
							n += 1
						end
					end
				end
				n += 2
			end
		end
	end
	-- murs invisibles de la rivière du Nord : le seul passage est un pont
	local WH = M2.wallHeight
	for _, w in ipairs(G.riverWalls(1)) do
		local len = math.sqrt((w[3] - w[1]) ^ 2 + (w[4] - w[2]) ^ 2)
		h.part({ Name = "RiverWall", Size = Vector3.new(1.5, WH, len + 0.5), CFrame = CFrame.lookAt(Vector3.new((w[1] + w[3]) / 2, WH / 2, (w[2] + w[4]) / 2), Vector3.new(w[3], WH / 2, w[4])), Transparency = 1, CanCollide = true, CanQuery = false, CanTouch = false }, parent)
		n += 1
	end
	-- ponts
	for _, b in ipairs(G.bridges) do
		local ns = b.axis == "NS"
		local dx, dz = ns and 0 or 1, ns and 1 or 0 -- axe du pont
		if b.stone then
			-- pont de pierre du château : rampe de 0 (rive sud) à la hauteur du plateau (rive nord), pile sous le tablier à la rivière
			local H = M2.castle.h
			local ax, az = b.x + dx * b.len / 2, b.z + dz * b.len / 2 -- extrémité sud (rive des joueurs)
			local bx, bz = b.x - dx * b.len / 2, b.z - dz * b.len / 2 -- extrémité nord (plateau)
			local mid = Vector3.new(b.x, H / 2 - 0.4, b.z)
			local len = math.sqrt(b.len * b.len + H * H)
			h.part({ Name = "CastleBridge", Size = Vector3.new(b.w, 1, len + 0.6), CFrame = CFrame.lookAt(mid, Vector3.new(bx, H - 0.4, bz)), Color = rgb(150, 146, 140), Material = Enum.Material.Slate }, parent)
			-- VAGUE 1 : garde-corps pleins de 3,2 de haut (au-dessus d'un saut de personnage depuis le tablier) et solides : on ne tombe plus du pont
			for _, side in ipairs({ -1, 1 }) do
				local ox, oz = dz * side * (b.w / 2 - 0.4), dx * side * (b.w / 2 - 0.4)
				h.part({ Name = "CastleBridgeRail", Size = Vector3.new(0.8, Scenery.RAIL_H, len), CFrame = CFrame.lookAt(mid + Vector3.new(ox, 0.4 + Scenery.RAIL_H / 2, oz), Vector3.new(bx + ox, H - 0.4 + 0.4 + Scenery.RAIL_H / 2, bz + oz)), Color = rgb(120, 116, 112), Material = Enum.Material.Slate, CanCollide = true }, parent)
			end
			local rx, rz = b.cross.x, b.cross.z
			local tY = (az - rz) / b.len * H -- hauteur du tablier au-dessus de la rivière
			local pierH = math.max(1, tY - 1.6)
			h.part({ Name = "RiverWall", Size = Vector3.new(b.w + 2, pierH, 1.5), Position = Vector3.new(rx, pierH / 2, rz), Color = rgb(120, 116, 112), Material = Enum.Material.Slate, CanQuery = false }, parent)
			n += 4
		else
			-- PASSE 4 DÉCOR : pont de bois propre (Shared/BridgeKit) : planches jointives de la largeur du tablier, deux garde-corps parallèles à
			-- poteaux réguliers, culées sur les berges, pieux dans le lit, garde-corps invisibles solides sur la ligne des poteaux. Plus de modèle
			-- Blender posé par-dessus (Builder.dressWorld : Config.Assets.bridgeModel = false), plus de planches qui se recouvrent.
			local built = Scenery.woodBridgePlan(b, M2)
			if built then
				for _, sp in ipairs(built.specs) do
					Scenery.specPart(h, sp, parent)
					n += 1
				end
			end
		end
	end
	return n
end

-- Lacs (disque d'eau au ras du sol sur un disque de gravier qui forme la rive : aucune arête), pontons sur pilotis, cabane du pêcheur, cascade du
-- château et son bassin rond (PASSE 2 MONDE : plus de douve rectangulaire qui s'arrêtait net ; le ruisseau FallBrook part du bassin vers la rivière).
function Scenery.lakes(h, parent, cfg, G)
	local n = 0
	local M2 = cfg.Map2
	local WT = Scenery.WATER_TOP
	local function pond(name, x, z, r, shore)
		cyl(h, { Name = "LakeShore", Color = GRAVEL, Material = Enum.Material.Pebble, CanCollide = false }, parent, (r + shore) * 2, 0.2, Vector3.new(x, Scenery.SHORE_TOP - 0.1, z))
		cyl(h, { Name = name, Color = WATER, Material = Enum.Material.Glass, Transparency = 0.3, Reflectance = Scenery.WATER_REFLECT, CanCollide = false, CanQuery = false }, parent, r * 2, 0.2, Vector3.new(x, WT - 0.1, z))
		n += 2
	end
	for _, lk in ipairs(M2.lakes) do
		pond(lk.name, lk.x, lk.z, lk.r, lk.shore)
	end
	local fp = M2.fallPool
	if fp then
		pond("FallPool", fp.x, fp.z, fp.r, 1.5)
	end
	-- PASSE 4 DÉCOR : ponton de bois (Shared/BridgeKit) : planches jointives, garde-corps à une lisse sur les deux bords, culée côté rive, pieux
	-- dans le lit ; ouvert côté rive (accès) et au bout (rien qui barre l'eau). Tablier à Scenery.DECK_TOP comme les ponts.
	for _, dk in ipairs(G.docks) do
		local built = Scenery.dockPlan(dk)
		if built then
			for _, sp in ipairs(built.specs) do
				Scenery.specPart(h, sp, parent)
				n += 1
			end
		end
	end
	local cab = M2.cabin
	h.part({ Name = "CabinWalls", Size = Vector3.new(cab.w, 7, cab.d), Position = Vector3.new(cab.x, 3.5, cab.z), Color = rgb(150, 104, 62), Material = Enum.Material.WoodPlanks }, parent)
	h.part({ Name = "CabinRoof", Size = Vector3.new(cab.w + 2, 1, cab.d + 2), Position = Vector3.new(cab.x, 7.5, cab.z), Color = rgb(150, 70, 52), Material = Enum.Material.Wood }, parent)
	h.part({ Name = "CabinDoor", Size = Vector3.new(2.4, 4.4, 0.3), Position = Vector3.new(cab.x, 2.2, cab.z + (cab.door == "north" and -1 or 1) * (cab.d / 2 + 0.1)), Color = rgb(96, 64, 40), Material = Enum.Material.Wood, CanCollide = false }, parent) -- PASSE 2 : porte côté sud, au bout du sentier
	n += 3
	-- cascade : du bord du plateau du château vers le bassin (Map2.fallPool), écume au pied
	local wf = M2.waterfall
	local fall = h.part({ Name = "Waterfall", Size = Vector3.new(6, wf.h, 0.6), Position = Vector3.new(wf.x, wf.h / 2 + WT, M2.castle.z1 + 0.4), Color = rgb(170, 215, 225), Material = Enum.Material.Glass, Transparency = 0.25, Reflectance = Scenery.WATER_REFLECT, CanCollide = false, CanQuery = false }, parent)
	emitter(fall, rgb(235, 248, 255), 10, 3, 1.4, 1.2, Vector3.new(0, -6, 0))
	n += 1
	return n
end

---------------------------------------------------------------- Marqueur d'élément interactif
-- Tout ce avec quoi on peut agir (nids à chiper, secrets) porte un anneau doré pulsant (tag Interactive, animé côté client) et une icône :
-- les décors n'utilisent jamais ce doré, on distingue donc d'un coup d'œil ce qui est cliquable de ce qui est décoratif.
function Scenery.marker(h, position, parent, icon, diameter)
	local ring = cyl(h, { Name = "InteractiveMarker", Color = rgb(255, 214, 64), Material = Enum.Material.Neon, Transparency = 0.35, CanCollide = false, CanQuery = false }, parent, diameter or 7, 0.2, position + Vector3.new(0, 0.3, 0))
	ring:SetAttribute("BaseT", 0.35)
	CollectionService:AddTag(ring, "Interactive")
	local bb = Instance.new("BillboardGui")
	bb.Name = "InteractiveIcon"
	bb.Adornee = ring
	bb.Size = UDim2.fromOffset(40, 40)
	bb.StudsOffsetWorldSpace = Vector3.new(0, 7, 0)
	bb.MaxDistance = 90
	bb.LightInfluence = 0
	bb.Parent = ring
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.TextScaled = true
	t.Text = icon or "✋"
	t.Parent = bb
	return ring
end

---------------------------------------------------------------- Territoires : décor identitaire (REFONTE lot 2 : centré sur le territoire, rayon r)
-- Chaque thème reste dans son disque (rayon r) et évite les nids et les postes des gardiens (5 studs). Retourne le nombre de Parts.
-- PASSE 2 MONDE : `avoid` = emprises déjà prévues dans le domaine (cabanes du plan Placement : h.planItems) : aucun objet du thème ne les chevauche.
local function clearOf(t, x, z, avoid, r)
	for _, a in ipairs(avoid or {}) do
		if math.sqrt((x - a.x) ^ 2 + (z - a.z) ^ 2) < (a.r or 3) + (r or 2.5) + 0.5 then
			return false
		end
	end
	for _, p in ipairs(t.nests or {}) do
		if math.sqrt((x - p[1]) ^ 2 + (z - p[2]) ^ 2) < 7 then
			return false
		end
	end
	for _, p in ipairs(t.posts or {}) do
		if math.sqrt((x - p[1]) ^ 2 + (z - p[2]) ^ 2) < 7 then
			return false
		end
	end
	return true
end

-- PASSE 2 MONDE (« murs rouges ») : bord d'un domaine de rival = HAIE BASSE (Gus : 3,5 de haut, vert de pré ; Mara : 4,5, vert sombre), en
-- segments sur un cercle de rayon r + 1, ouverte à l'entrée et partout où un chemin passe à moins de 2 studs (on ne coupe jamais un chemin). Domaine
-- verrouillé (Mara) : portail de bois à l'entrée (deux poteaux, linteau à 5,6, vantail « ZoneGateDoor » que Builder rattache à la barrière ZoneGate).
-- La cour de Zed a déjà son mur et sa herse (castlePlateau) : rien ici. Hauteur maximale 6. Retourne le nombre de Parts.
Scenery.HEDGE = { gus = { h = 3.5, col = { 104, 150, 122 } }, mara = { h = 4.5, col = { 52, 96, 58 } }, gap = 10, seg = 14, gateHalf = 6, gateInset = 1.5 }
function Scenery.enclosure(h, t, parent, cfg, G)
	local zoneKey = cfg.Map.zoneKeys[t.rival]
	local st = Scenery.HEDGE[zoneKey]
	if not st then
		return 0
	end
	local n = 0
	local R = t.r + 1
	local segs = math.max(8, math.floor(2 * math.pi * R / Scenery.HEDGE.seg + 0.5))
	local ex, ez = t.entry.x - t.x, t.entry.z - t.z
	local el = math.sqrt(ex * ex + ez * ez)
	local ux, uz = 1, 0
	if el > 1e-6 then
		ux, uz = ex / el, ez / el
	end
	local gapCos = math.cos(Scenery.HEDGE.gap / R + math.pi / segs) -- segment dans l'ouverture de l'entrée (pas de math.atan2 : produit scalaire)
	for k = 0, segs - 1 do
		local a0, a1 = k / segs * math.pi * 2, (k + 1) / segs * math.pi * 2
		local am = (a0 + a1) / 2
		local ax, az = t.x + math.cos(a0) * R, t.z + math.sin(a0) * R
		local bx, bz = t.x + math.cos(a1) * R, t.z + math.sin(a1) * R
		local mx, mz = (ax + bx) / 2, (az + bz) / 2
		local nearPath = G and G.pathEdgeDist and math.min(G.pathEdgeDist(ax, az), G.pathEdgeDist(mx, mz), G.pathEdgeDist(bx, bz)) < 2
		if math.cos(am) * ux + math.sin(am) * uz < gapCos and not nearPath then
			local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2) + 0.8
			h.part({ Name = "Hedge", Size = Vector3.new(2, st.h, len), CFrame = CFrame.lookAt(Vector3.new(mx, st.h / 2, mz), Vector3.new(bx, st.h / 2, bz)), Color = rgb(st.col[1], st.col[2], st.col[3]), Material = Enum.Material.Grass }, parent)
			n += 1
		end
	end
	local zone = cfg.ZONES and cfg.ZONES[t.rival]
	if zone and zone.chapter > 0 then
		local px, pz = -uz, ux -- le long du bord
		-- RETOURS STUDIO 4 (« un mur de bois bloque l'accès à Mara ») : portail 1,5 stud en retrait de la haie et ouverture de 12 (avant 16, sur la haie) :
		-- le poteau ouest était posé sur le sentier du lac (MillLake). Le vantail est purement VISUEL (CanCollide = false, attribut Visual) : seule
		-- la barrière invisible ZoneGate bloque un joueur qui n'a pas le chapitre ; le client efface le vantail quand le domaine s'ouvre.
		local cx, cz = t.x + ux * (R - Scenery.HEDGE.gateInset), t.z + uz * (R - Scenery.HEDGE.gateInset)
		local half = Scenery.HEDGE.gateHalf
		for _, side in ipairs({ -1, 1 }) do
			h.part({ Name = "GatePost", Size = Vector3.new(1.2, 5.6, 1.2), Position = Vector3.new(cx + px * side * half, 2.8, cz + pz * side * half), Color = rgb(96, 68, 44), Material = Enum.Material.Wood }, parent)
			n += 1
		end
		h.part({ Name = "GateLintel", Size = Vector3.new(half * 2 + 1.6, 0.8, 1), CFrame = CFrame.lookAt(Vector3.new(cx, 5.6, cz), Vector3.new(cx + ux, 5.6, cz + uz)), Color = rgb(96, 68, 44), Material = Enum.Material.Wood, CanCollide = false }, parent)
		local door = h.part({ Name = "ZoneGateDoor", Size = Vector3.new(half * 2 - 1.2, 4, 0.5), CFrame = CFrame.lookAt(Vector3.new(cx, 2.2, cz), Vector3.new(cx + ux, 2.2, cz + uz)), Color = rgb(128, 90, 56), Material = Enum.Material.WoodPlanks, CanCollide = false }, parent)
		if door and door.SetAttribute then
			door:SetAttribute("Visual", true)
		end
		n += 2
	end
	return n
end

-- Ferme de Gus : grange (Nord-Ouest) ou meules et épouvantail (Sud-Ouest).
function Scenery.gus(h, t, parent, rng, y0)
	local n = 0
	y0 = y0 or 0
	local cx, cz = t.x, t.z
	local function P(props)
		n += 1
		return h.part(props, parent)
	end
	local placed = {} -- PASSE 2 MONDE : la grange est une emprise que les meules évitent
	if t.key == "gusNW" then
		local bx, bz = cx - 14, cz - 12 -- PASSE 2 MONDE : à l'intérieur de la haie (avant cx - 22, cz + 18 : la grange dépassait du domaine), hors des nids
		placed[#placed + 1] = { x = bx, z = bz, r = 9 }
		P({ Name = "BarnWalls", Size = Vector3.new(14, 8, 11), Position = Vector3.new(bx, y0 + 4, bz), Color = rgb(168, 52, 46), Material = Enum.Material.WoodPlanks })
		for _, side in ipairs({ -1, 1 }) do
			P({ Name = "BarnRoof", Size = Vector3.new(8, 0.8, 12.5), CFrame = CFrame.new(bx + side * 3.4, y0 + 9.6, bz) * CFrame.Angles(0, 0, -side * 0.62), Color = rgb(96, 70, 52), Material = Enum.Material.Wood })
			-- PASSE 4 DÉCOR : domaine de la Glace (ferme enneigée) : neige sur chaque pan du toit (0,05 de débord, au-dessus du pan : pas de z-fighting)
			P({ Name = "BarnSnow", Size = Vector3.new(7.6, 0.3, 12.6), CFrame = CFrame.new(bx + side * 3.4, y0 + 9.6, bz) * CFrame.Angles(0, 0, -side * 0.62) * CFrame.new(0, 0.55, 0), Color = rgb(228, 236, 244), Material = Enum.Material.Snow, CanCollide = false })
		end
		P({ Name = "BarnDoor", Size = Vector3.new(4.6, 6, 0.5), Position = Vector3.new(bx + 7.2, y0 + 3, bz), Color = rgb(235, 225, 205), Material = Enum.Material.Wood, CanCollide = false })
	end
	for k = 1, 3 do
		local a = k * 2.1 + (t.key == "gusSW" and 0.7 or 0)
		local x, z = cx + math.cos(a) * 22, cz + math.sin(a) * 22
		if clearOf(t, x, z, h.planItems) and clearOf(t, x, z, placed) then
			n += 1
			cyl(h, { Name = "HayBale", Color = rgb(226, 196, 98), Material = Enum.Material.Fabric }, parent, 3.6, 3.2, Vector3.new(x, y0 + 1.8, z), rng:NextNumber(0, 3))
		end
	end
	if t.key == "gusSW" and clearOf(t, cx + 16, cz - 16, h.planItems) then
		local sx, sz = cx + 16, cz - 16
		P({ Name = "ScarecrowPole", Size = Vector3.new(0.5, 5, 0.5), Position = Vector3.new(sx, y0 + 2.5, sz), Color = rgb(120, 88, 58), Material = Enum.Material.Wood })
		P({ Name = "ScarecrowArms", Size = Vector3.new(4.6, 0.5, 0.5), Position = Vector3.new(sx, y0 + 4, sz), Color = rgb(120, 88, 58), Material = Enum.Material.Wood })
		n += 1
		h.ball({ Name = "ScarecrowHead", Size = Vector3.new(1.6, 1.6, 1.6), Position = Vector3.new(sx, y0 + 5.6, sz), Color = rgb(235, 200, 120) }, parent)
	end
	return n
end

-- Bois ensorcelés de Mara : arbres morts, champignons lumineux, tombes, mare violette.
function Scenery.mara(h, t, parent, rng, y0)
	local n = 0
	y0 = y0 or 0
	local cx, cz = t.x, t.z
	local placed = {} -- PASSE 2 MONDE : les objets du thème ne se chevauchent plus entre eux (champignon sur une tombe)
	local function free(x, z, r)
		return clearOf(t, x, z, h.planItems, r) and clearOf(t, x, z, placed, r)
	end
	local function P(props)
		n += 1
		return h.part(props, parent)
	end
	for k = 1, 4 do
		local a = k / 4 * math.pi * 2 + 0.4
		local x, z = cx + math.cos(a) * (t.r - 8), cz + math.sin(a) * (t.r - 8)
		if free(x, z, 1.5) then
			placed[#placed + 1] = { x = x, z = z, r = 1.5 }
			local s = rng:NextNumber(0.9, 1.3)
			P({ Name = "DeadTrunk", Size = Vector3.new(1.6 * s, 11 * s, 1.6 * s), CFrame = CFrame.new(x, y0 + 5.5 * s, z) * CFrame.Angles(rng:NextNumber(-0.1, 0.1), 0, rng:NextNumber(-0.12, 0.12)), Color = rgb(52, 40, 52), Material = Enum.Material.Slate })
			for b = 1, 2 do
				P({ Name = "DeadBranch", Size = Vector3.new(0.7, 5 * s, 0.7), CFrame = CFrame.new(x, y0 + (6 + b * 1.6) * s, z) * CFrame.Angles(0, b * 2.1, 0.9 + b * 0.1) * CFrame.new(0, 2.2 * s, 0), Color = rgb(52, 40, 52), Material = Enum.Material.Slate, CanCollide = false })
			end
		end
	end
	local colors = { rgb(190, 110, 255), rgb(90, 235, 235), rgb(255, 110, 200) }
	for k = 1, 6 do
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(8, t.r - 6)
		local x, z = cx + math.cos(a) * r, cz + math.sin(a) * r
		if free(x, z, 1.8) then
			placed[#placed + 1] = { x = x, z = z, r = 1.8 }
			local s = rng:NextNumber(0.8, 1.6)
			local col = colors[(k % #colors) + 1]
			P({ Name = "MushroomStem", Size = Vector3.new(0.7 * s, 1.8 * s, 0.7 * s), Position = Vector3.new(x, y0 + 0.9 * s, z), Color = rgb(230, 225, 235), CanCollide = false })
			n += 1
			local cap = h.ball({ Name = "MushroomCap", Size = Vector3.new(2.6 * s, 1.6 * s, 2.6 * s), Position = Vector3.new(x, y0 + 2 * s, z), Color = col, Material = Enum.Material.Neon }, parent)
			if k % 3 == 0 then
				light(cap, col, 14, 0.9)
			end
		end
	end
	for k = 1, 4 do
		local x, z = cx - 12 + k * 5, cz - t.r + 10
		if free(x, z, 1.4) then
			placed[#placed + 1] = { x = x, z = z, r = 1.4 }
			P({ Name = "Tombstone", Size = Vector3.new(2.4, 3.4, 0.7), CFrame = CFrame.new(x, y0 + 1.7, z) * CFrame.Angles(0, rng:NextNumber(-0.3, 0.3), rng:NextNumber(-0.08, 0.08)), Color = rgb(120, 118, 130), Material = Enum.Material.Slate })
		end
	end
	n += 1
	local pond = cyl(h, { Name = "WitchPond", Color = rgb(150, 70, 230), Material = Enum.Material.Glass, Transparency = 0.35, CanCollide = false }, parent, 10, 0.3, Vector3.new(cx, y0 + 0.4, cz - 4))
	emitter(pond, rgb(220, 255, 140), 6, 2, 3, 0.35, Vector3.new(0, 0.6, 0))
	light(pond, rgb(170, 90, 255), 28, 1.2)
	return n
end

-- Cour de Zed : aiguilles d'obsidienne et lacs de lave (sur le plateau, hauteur y0).
function Scenery.zed(h, t, parent, rng, y0)
	local n = 0
	y0 = y0 or 0
	local cx, cz = t.x, t.z
	for k = 1, 5 do
		local a = k / 5 * math.pi * 2 + 0.3
		local x, z = cx + math.cos(a) * (t.r - 7), cz + math.sin(a) * (t.r - 7)
		if clearOf(t, x, z, h.planItems) then
			local hgt = rng:NextNumber(8, 16)
			h.part({ Name = "ObsidianSpire", Size = Vector3.new(3.5, hgt, 3.5), CFrame = CFrame.new(x, y0 + hgt / 2, z) * CFrame.Angles(rng:NextNumber(-0.1, 0.1), rng:NextNumber(0, 3), rng:NextNumber(-0.1, 0.1)), Color = rgb(36, 32, 44), Material = Enum.Material.Slate }, parent)
			n += 1
		end
	end
	for k = 1, 3 do
		local a = k * 2.2
		local x, z = cx + math.cos(a) * 12, cz + math.sin(a) * 12
		if clearOf(t, x, z, h.planItems) then
			n += 1
			local lava = cyl(h, { Name = "LavaPool", Color = rgb(255, 110, 30), Material = Enum.Material.Neon, CanCollide = false }, parent, 7, 0.3, Vector3.new(x, y0 + 0.22, z))
			light(lava, rgb(255, 120, 40), 22, 1.4)
			if k == 2 then
				emitter(lava, rgb(255, 160, 60), 10, 8, 2, 0.5, Vector3.new(0, 4, 0))
			end
		end
	end
	return n
end

---------------------------------------------------------------- Chemins : routes pavées et chemins de terre (une dalle par segment, un disque à chaque coude)
-- Hauteurs distinctes par segment (aucune face coplanaire, même aux croisements) ; la partie dans la place (déjà pavée) n'est pas dessinée.
-- VAGUE 1 : un bout de chemin qui arrive au CENTRE d'une base s'arrête au bord de sa plateforme (+ 0,5) : plus de dalles cachées sous la dalle de
-- la base. Retourne (x, z) du point corrigé, ou le point d'origine s'il n'est pas un centre de base. Pur, testé.
function Scenery.trimToBase(G, half, ax, az, bx, bz)
	for i, b in ipairs(G.bases) do
		if math.abs(bx - b.x) < 1 and math.abs(bz - b.z) < 1 then
			local dx, dz = ax - bx, az - bz
			local len = math.sqrt(dx * dx + dz * dz)
			if len < 1e-6 then
				return bx, bz
			end
			local ua, us = G.baseLocal(i, bx + dx / len, bz + dz / len)
			local m = math.max(math.abs(ua), math.abs(us))
			local d = math.min(len, (half + 0.5) / math.max(m, 1e-6))
			return bx + dx / len * d, bz + dz / len * d
		end
	end
	return bx, bz
end

-- REFONTE V3 : un seul langage (Config.PATH_STYLE) : mêmes matériau et couleur pour routes et sentiers, dessus ras du sol. Les tronçons dans la place ou
-- le marché ne sont pas posés (le dallage les couvre) ; arrêt au bord des plateformes de base.
function Scenery.pathStyle(cfg)
	local st = cfg.PATH_STYLE or {}
	local c = st.color or { 178, 172, 160 }
	return rgb(c[1], c[2], c[3]), Enum.Material[st.material or "Cobblestone"] or Enum.Material.Cobblestone, st.top or 0.14, st.topJitter or 0.03
end

-- Point où le segment (a -> b) sort du disque (cx, cz, r) quand a est dedans et b dehors (sinon a).
local function exitDisc(ax, az, bx, bz, cx, cz, r)
	local dx, dz = bx - ax, bz - az
	local qa, qb, qc = dx * dx + dz * dz, 2 * ((ax - cx) * dx + (az - cz) * dz), (ax - cx) ^ 2 + (az - cz) ^ 2 - r * r
	local disc = qb * qb - 4 * qa * qc
	if qa < 1e-9 or disc < 0 then
		return ax, az
	end
	local t = (-qb + math.sqrt(disc)) / (2 * qa)
	return ax + dx * t, az + dz * t
end

function Scenery.paths(h, parent, cfg, G)
	local n = 0
	local M2 = cfg.Map2
	local bhalf = M2.basePlatform / 2
	local col, mat, top0, jit = Scenery.pathStyle(cfg)
	local lowTop = (cfg.PATH_STYLE and cfg.PATH_STYLE.lowTop) or (top0 - 0.06)
	local discs = { { M2.plaza.x, M2.plaza.z, M2.plaza.r - 1 } }
	if M2.market then
		discs[#discs + 1] = { M2.market.x, M2.market.z, M2.market.r - 1 }
	end
	local function inside(x, z)
		for _, d in ipairs(discs) do
			if (x - d[1]) ^ 2 + (z - d[2]) ^ 2 < d[3] * d[3] then
				return d
			end
		end
		return nil
	end
	local function atBase(x, z)
		for _, b in ipairs(M2.bases) do
			if math.abs(x - b.x) < 1 and math.abs(z - b.z) < 1 then
				return true
			end
		end
		return false
	end
	local function halfOf(p)
		return p.kind == "minor" and M2.minorHalf or M2.pathHalf
	end
	-- REFONTE V3 : jonctions hors des places et des bases, sans dalles superposées au même niveau (z-fighting) :
	-- (1) extrémité posée sur le MILIEU d'un autre chemin (T) : la dalle commence au bord de ce chemin ;
	-- (2) plusieurs extrémités au même point (Y) : un disque de jonction au niveau des chemins, les dalles qui y arrivent reculées d'une demi-largeur
	--     et posées au niveau bas (PATH_STYLE.lowTop, 6 centièmes plus bas : invisible à l'œil).
	local ground = {}
	for _, p in ipairs(M2.paths) do
		if (p.y or 0) == 0 then
			ground[#ground + 1] = p
		end
	end
	local trim, low, joints = {}, {}, {}
	for _, p in ipairs(ground) do
		for _, which in ipairs({ 1, #p.pts }) do
			local e = p.pts[which]
			local nb = p.pts[which == 1 and 2 or #p.pts - 1]
			if not inside(e[1], e[2]) and not atBase(e[1], e[2]) then
				local ex, ez = nb[1] - e[1], nb[2] - e[2]
				local el = math.sqrt(ex * ex + ez * ez)
				for _, q in ipairs(ground) do
					if q ~= p and el > 1e-6 then
						local qa, qb = q.pts[1], q.pts[#q.pts]
						local isEnd = (math.abs(qa[1] - e[1]) < 0.5 and math.abs(qa[2] - e[2]) < 0.5) or (math.abs(qb[1] - e[1]) < 0.5 and math.abs(qb[2] - e[2]) < 0.5)
						if isEnd then
							local key = string.format("%.1f,%.1f", e[1], e[2])
							joints[key] = joints[key] or { e[1], e[2], 0 }
							joints[key][3] = math.max(joints[key][3], halfOf(p), halfOf(q))
							trim[p.name .. "#" .. which] = math.max(trim[p.name .. "#" .. which] or 0, math.max(halfOf(p), halfOf(q)))
							low[p.name] = true
						else
							for k = 1, #q.pts - 1 do
								local ax, az, bx, bz = q.pts[k][1], q.pts[k][2], q.pts[k + 1][1], q.pts[k + 1][2]
								local dx, dz = bx - ax, bz - az
								local l2 = dx * dx + dz * dz
								local t = l2 > 0 and math.max(0, math.min(1, ((e[1] - ax) * dx + (e[2] - az) * dz) / l2)) or 0
								if (e[1] - ax - dx * t) ^ 2 + (e[2] - az - dz * t) ^ 2 < (halfOf(q) * 0.5) ^ 2 then
									local sinA = math.abs((dx * ez - dz * ex) / (math.sqrt(l2) * el))
									trim[p.name .. "#" .. which] = math.max(trim[p.name .. "#" .. which] or 0, math.min(halfOf(q) * 3, halfOf(q) / math.max(sinA, 1e-3)))
								end
							end
						end
					end
				end
			end
		end
	end
	for _, jn in pairs(joints) do
		local joint = cyl(h, { Name = "PathJoint", Color = col, Material = mat, CanCollide = false }, parent, jn[3] * 2, 0.2, Vector3.new(jn[1], top0 - 0.1, jn[2]))
		joint:SetAttribute("Path", "joint")
		n += 1
	end
	for _, p in ipairs(M2.paths) do
		local half = halfOf(p)
		local base = p.y or 0
		for k = 1, #p.pts - 1 do
			local ax, az, bx, bz = p.pts[k][1], p.pts[k][2], p.pts[k + 1][1], p.pts[k + 1][2]
			local dA, dB = base == 0 and inside(ax, az), base == 0 and inside(bx, bz)
			if dA and not dB then -- départ dans la place (ou le marché) : on commence à son bord
				ax, az = exitDisc(ax, az, bx, bz, dA[1], dA[2], dA[3])
			elseif dB and not dA then
				bx, bz = exitDisc(bx, bz, ax, az, dB[1], dB[2], dB[3])
			end
			local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2)
			local tA = (k == 1 and trim[p.name .. "#1"]) or 0
			local tB = (k == #p.pts - 1 and trim[p.name .. "#" .. #p.pts]) or 0
			if len > 1e-6 and (tA > 0 or tB > 0) and len > tA + tB + 1 then
				local ux, uz = (bx - ax) / len, (bz - az) / len
				ax, az, bx, bz = ax + ux * tA, az + uz * tA, bx - ux * tB, bz - uz * tB
			end
			if not (dA and dB) then
				local top = base + ((base == 0 and low[p.name]) and lowTop or (top0 + ((k % 2 == 1) and 0 or jit)))
				if G and G.bases then -- VAGUE 1 : arrêt au bord de la plateforme des bases (départ et arrivée)
					local ox, oz = ax, az
					ax, az = Scenery.trimToBase(G, bhalf, bx, bz, ax, az)
					bx, bz = Scenery.trimToBase(G, bhalf, ox, oz, bx, bz)
				end
				local slab = flatSeg(h, { Name = "PathStone", Color = col, Material = mat, CanCollide = false }, parent, ax, az, bx, bz, half * 2, top - 0.1, 0.2)
				slab:SetAttribute("Path", p.name) -- VAGUE 1 : dressPaths ne retire que les dalles de CE chemin
				n += 1
				if k > 1 then
					local joint = cyl(h, { Name = "PathJoint", Color = col, Material = mat, CanCollide = false }, parent, half * 2, 0.2, Vector3.new(p.pts[k][1], top + jit * 0.5 - 0.1, p.pts[k][2]))
					joint:SetAttribute("Path", p.name)
					n += 1
				end
			end
		end
	end
	return n
end

---------------------------------------------------------------- Place centrale et place du marché : dallage, halle aux œufs
-- REFONTE V3 : même matériau et même couleur que les chemins (Config.PATH_STYLE), dessus à plazaTop (ras du sol), sans liseré de couleur ; plus de
-- fontaine ni d'étals décoratifs (la place reste vide autour du carrousel, les vendeurs du marché remplacent les étals). Halle réduite (Map2.hall).
function Scenery.plaza(h, parent, cfg)
	local n = 0
	local M2 = cfg.Map2
	local function P(props)
		n += 1
		return h.part(props, parent)
	end
	local col, mat = Scenery.pathStyle(cfg)
	local topY = (cfg.PATH_STYLE and cfg.PATH_STYLE.plazaTop) or 0.2
	local pl = M2.plaza
	cyl(h, { Name = "Plaza", Color = col, Material = mat, CanCollide = false }, parent, pl.r * 2, 0.2, Vector3.new(pl.x, topY - 0.1, pl.z))
	n += 1
	if M2.market then
		local mk = M2.market
		cyl(h, { Name = "MarketPlaza", Color = col, Material = mat, CanCollide = false }, parent, mk.r * 2, 0.2, Vector3.new(mk.x, topY - 0.1, mk.z))
		n += 1
	end
	-- halle aux œufs : 8 piliers, dôme en gradins (haut `hall.h`), comptoir tourné vers le centre du marché
	local hl = M2.hall
	local front = M2.market or pl
	local fx, fz = front.x - hl.x, front.z - hl.z
	local fl = math.sqrt(fx * fx + fz * fz)
	if fl < 1e-6 then
		fx, fz, fl = 0, 1, 1
	end
	fx, fz = fx / fl, fz / fl
	local ph = hl.h * 0.55 -- hauteur des piliers
	-- PASSE 2 MONDE (« sol sous le kiosque et + de murs ») : la halle a un SOL (dallage des chemins, Config.PATH_STYLE, 6 centièmes au-dessus du
	-- dallage du marché qu'il recouvre en partie : pas de scintillement) et des CLOISONS de bois entre les piliers : pleines au dos, à hauteur d'appui
	-- (allège de 3,2 et fenêtre au-dessus) sur les côtés, AUCUNE devant (3 travées ouvertes vers le marché : boutique, vendeurs, comptoir Sécurité).
	-- Piliers en bois sombre (avant : marbre blanc isolé).
	cyl(h, { Name = "HallFloor", Color = col, Material = mat, CanCollide = false }, parent, hl.r * 2 + 3, 0.2, Vector3.new(hl.x, topY + 0.06 - 0.1, hl.z))
	n += 1
	local pr = hl.r - 1.5
	for k = 0, 7 do
		local a = k / 8 * math.pi * 2
		P({ Name = "HallPillar", Size = Vector3.new(1.4, ph, 1.4), Position = Vector3.new(hl.x + math.cos(a) * pr, ph / 2, hl.z + math.sin(a) * pr), Color = rgb(110, 78, 50), Material = Enum.Material.Wood })
	end
	for k = 0, 7 do
		local a0, a1 = k / 8 * math.pi * 2, (k + 1) / 8 * math.pi * 2
		local am = (a0 + a1) / 2
		local dot = math.cos(am) * fx + math.sin(am) * fz -- 1 = travée face au marché
		if dot < 0.3 then
			local ax, az = hl.x + math.cos(a0) * pr, hl.z + math.sin(a0) * pr
			local bx, bz = hl.x + math.cos(a1) * pr, hl.z + math.sin(a1) * pr
			local len = math.sqrt((bx - ax) ^ 2 + (bz - az) ^ 2) - 1.4
			local wh = dot < -0.6 and ph or 3.2 -- dos : cloison pleine ; côtés : allège
			local mid = Vector3.new((ax + bx) / 2, wh / 2, (az + bz) / 2)
			P({ Name = "HallWall", Size = Vector3.new(len, wh, 0.6), CFrame = CFrame.lookAt(mid, Vector3.new(hl.x, wh / 2, hl.z)), Color = rgb(150, 104, 62), Material = Enum.Material.WoodPlanks })
		end
	end
	for k, tier in ipairs({ { hl.r * 2 + 2, ph + 1.25 }, { hl.r * 1.5, ph + 3.75 }, { hl.r, ph + 6.25 } }) do
		n += 1
		cyl(h, { Name = "HallDome", Color = k == 1 and rgb(176, 96, 70) or rgb(196, 110, 80), Material = Enum.Material.Slate }, parent, tier[1], 2.5, Vector3.new(hl.x, tier[2], hl.z))
	end
	n += 1
	local top = h.ball({ Name = "HallDomeTop", Size = Vector3.new(hl.r * 0.5, hl.r * 0.5, hl.r * 0.5), Position = Vector3.new(hl.x, ph + 7.5 + hl.r * 0.15, hl.z), Color = rgb(255, 214, 120), Material = Enum.Material.Metal }, parent)
	light(top, rgb(255, 224, 160), 24, 0.8)
	local cpos = Vector3.new(hl.x + fx * 2, 1.7, hl.z + fz * 2)
	local counter = P({ Name = "EggCounter", Size = Vector3.new(10, 3.4, 2.4), CFrame = CFrame.lookAt(cpos, cpos + Vector3.new(fx, 0, fz)), Color = rgb(150, 104, 62), Material = Enum.Material.WoodPlanks })
	h.sign(counter, "🥚 Boutique d'œufs", rgb(255, 220, 140), 4, 220)
	return n
end

---------------------------------------------------------------- Château : plateau (h), palier du pont, cour fermée par des murs (herse), donjon
-- Retourne (nombre de Parts, position de la porte du donjon).
-- PASSE 3 MONDE : contour du plateau du château. Les autres domaines ont une haie ; le plateau de Zed n'avait qu'une falaise nue. Un MURET de pierre
-- sobre (1,6 de haut : on l'enjambe d'un saut, rien n'est fermé) borde ses quatre côtés, ouvert là où l'on passe : arrivée du pont de pierre, palier,
-- cascade, chemins posés sur le plateau. Et là où un chemin du plateau déborde de la falaise (sentier « Court » : 3 studs dans le vide), une
-- AVANCÉE de falaise le porte, avec son muret côté vide. Pur : { walls = { { ax, az, bx, bz } }, ledges = { { x0, x1, z0, z1, wall = { ax, az, bx, bz } } } }.
Scenery.PLATEAU_WALL = { h = 1.6, t = 1.2, minLen = 3, color = { 120, 116, 112 } }
function Scenery.plateauEdges(cfg, G)
	local M2 = cfg.Map2
	local C, H = M2.castle, M2.castle.h
	local T = Scenery.PLATEAU_WALL.t
	-- côtés : coordonnée le long du bord (u), ligne du bord (fixe), sens vers l'intérieur
	local sides = {
		S = { fixed = C.z1, u0 = C.x0, u1 = C.x1, alongX = true, inward = -1 },
		N = { fixed = C.z0, u0 = C.x0, u1 = C.x1, alongX = true, inward = 1 },
		W = { fixed = C.x0, u0 = C.z0 + T, u1 = C.z1 - T, alongX = false, inward = 1 },
		E = { fixed = C.x1, u0 = C.z0 + T, u1 = C.z1 - T, alongX = false, inward = -1 },
	}
	local cuts = { S = {}, N = {}, W = {}, E = {} }
	local function cut(side, a, b)
		cuts[side][#cuts[side] + 1] = { math.min(a, b), math.max(a, b) }
	end
	local bridgeDeck = nil -- bord est du tablier du pont de pierre
	for _, b in ipairs(G.bridges or {}) do
		if b.stone then
			bridgeDeck = b.x + b.w / 2
			cut("S", b.x - b.w / 2 - 1, b.x + b.w / 2 + 1)
		end
	end
	if G.landing then
		cut("W", G.landing.z0 - 1, G.landing.z1 + 1)
	end
	local wf = M2.waterfall
	if wf then
		cut("S", wf.x - 4, wf.x + 4)
	end
	-- RETOURS STUDIO 4 : muret ouvert devant l'entrée d'un domaine posé au bord du plateau (herse de la cour de Zed : le muret commençait à 2,4
	-- studs de l'axe d'approche, entre la fin du sentier Court et la herse)
	for _, t in ipairs(G.terrs or {}) do
		local e = t.entry
		if e and e.x >= C.x0 and e.x <= C.x1 and e.z >= C.z0 and e.z <= C.z1 then
			if math.abs(e.z - C.z1) < 8 then
				cut("S", e.x - 5, e.x + 5)
			elseif math.abs(e.z - C.z0) < 8 then
				cut("N", e.x - 5, e.x + 5)
			elseif math.abs(e.x - C.x0) < 8 then
				cut("W", e.z - 5, e.z + 5)
			elseif math.abs(e.x - C.x1) < 8 then
				cut("E", e.z - 5, e.z + 5)
			end
		end
	end
	local ledges = {}
	for _, pth in ipairs(M2.paths or {}) do
		if (pth.y or 0) == H then
			local half = pth.kind == "minor" and (M2.minorHalf or 3) or (M2.pathHalf or 5)
			for q = 1, #pth.pts - 1 do
				local ax, az, bx, bz = pth.pts[q][1], pth.pts[q][2], pth.pts[q + 1][1], pth.pts[q + 1][2]
				for key, sd in pairs(sides) do
					-- distance de la bande du chemin à la ligne du bord, et débord au-delà (côté vide)
					local ca, cb = sd.alongX and az or ax, sd.alongX and bz or bx
					local ua, ub = sd.alongX and ax or az, sd.alongX and bx or bz
					local outA, outB = (ca - sd.fixed) * -sd.inward, (cb - sd.fixed) * -sd.inward -- > 0 : au-delà du bord
					local reach = math.max(outA, outB) + half
					if reach > -(T + 1.5) then
						cut(key, math.min(ua, ub) - 1, math.max(ua, ub) + 1)
					end
					if reach > 0.05 and math.abs(outA - outB) < 0.5 then -- tronçon parallèle au bord qui déborde : avancée de falaise dessous
						local lo, hi = math.min(ua, ub), math.max(ua, ub)
						if bridgeDeck and sd.alongX and key == "S" then
							lo = math.max(lo, bridgeDeck + 0.05) -- le tablier du pont porte déjà le chemin de son côté
						end
						if hi - lo > 1 then
							local depth = reach + 0.6 -- avancée : sous le chemin et sa lèvre de muret
							local f0, f1 = sd.fixed, sd.fixed - sd.inward * depth
							local wallC = sd.fixed - sd.inward * (depth - 0.3)
							local L
							if sd.alongX then
								L = { x0 = lo, x1 = hi + 1, z0 = math.min(f0, f1), z1 = math.max(f0, f1), wall = { lo, wallC, hi + 1, wallC } }
							else
								L = { z0 = lo, z1 = hi + 1, x0 = math.min(f0, f1), x1 = math.max(f0, f1), wall = { wallC, lo, wallC, hi + 1 } }
							end
							ledges[#ledges + 1] = L
						end
					end
				end
			end
		end
	end
	local walls = {}
	for key, sd in pairs(sides) do
		local pieces = { { sd.u0, sd.u1 } }
		for _, c in ipairs(cuts[key]) do
			local nextP = {}
			for _, pc in ipairs(pieces) do
				if c[2] <= pc[1] or c[1] >= pc[2] then
					nextP[#nextP + 1] = pc
				else
					if c[1] > pc[1] then
						nextP[#nextP + 1] = { pc[1], c[1] }
					end
					if c[2] < pc[2] then
						nextP[#nextP + 1] = { c[2], pc[2] }
					end
				end
			end
			pieces = nextP
		end
		local line = sd.fixed + sd.inward * T / 2
		for _, pc in ipairs(pieces) do
			if pc[2] - pc[1] >= Scenery.PLATEAU_WALL.minLen then
				if sd.alongX then
					walls[#walls + 1] = { pc[1], line, pc[2], line, side = key }
				else
					walls[#walls + 1] = { line, pc[1], line, pc[2], side = key }
				end
			end
		end
	end
	table.sort(walls, function(a, b)
		return a.side .. a[1] .. a[2] < b.side .. b[1] .. b[2]
	end)
	return { walls = walls, ledges = ledges }
end

function Scenery.castlePlateau(h, parent, cfg, G)
	local n = 0
	local M2 = cfg.Map2
	local C = M2.castle
	local H = C.h
	local function P(props)
		n += 1
		return h.part(props, parent)
	end
	local w, d = C.x1 - C.x0, C.z1 - C.z0
	P({ Name = "CastleCliff", Size = Vector3.new(w, H + 1.5, d), Position = Vector3.new((C.x0 + C.x1) / 2, (H - 0.5 - 2) / 2, (C.z0 + C.z1) / 2), Color = rgb(92, 80, 78), Material = Enum.Material.Slate }) -- PASSE 4 DÉCOR : domaine du Feu (Zed) : falaise de basalte sombre
	P({ Name = "CastlePlateau", Size = Vector3.new(w - 1, 0.5, d - 1), Position = Vector3.new((C.x0 + C.x1) / 2, H - 0.25, (C.z0 + C.z1) / 2), Color = rgb(96, 84, 78), Material = Enum.Material.Ground }) -- cendre (ex-herbe verte)
	-- PASSE 3 MONDE : muret sobre sur le contour et avancées sous les chemins qui débordaient (Scenery.plateauEdges, pur)
	local PW = Scenery.PLATEAU_WALL
	local edges = Scenery.plateauEdges(cfg, G)
	local wallCol = rgb(PW.color[1], PW.color[2], PW.color[3])
	for _, w in ipairs(edges.walls) do
		local len = math.sqrt((w[3] - w[1]) ^ 2 + (w[4] - w[2]) ^ 2)
		local cy = H - 0.5 + PW.h / 2 -- posé sur le dessus de la falaise (sous le tapis d'herbe), dessus à H + 1,1
		P({ Name = "PlateauWall", Size = Vector3.new(PW.t, PW.h, len), CFrame = CFrame.lookAt(Vector3.new((w[1] + w[3]) / 2, cy, (w[2] + w[4]) / 2), Vector3.new(w[3], cy, w[4])), Color = wallCol, Material = Enum.Material.Slate })
	end
	for _, l in ipairs(edges.ledges) do
		P({ Name = "CastleLedge", Size = Vector3.new(l.x1 - l.x0, H + 2, l.z1 - l.z0), Position = Vector3.new((l.x0 + l.x1) / 2, (H - 2) / 2, (l.z0 + l.z1) / 2), Color = rgb(92, 80, 78), Material = Enum.Material.Slate })
		local w = l.wall
		local len = math.sqrt((w[3] - w[1]) ^ 2 + (w[4] - w[2]) ^ 2)
		P({ Name = "PlateauWall", Size = Vector3.new(0.6, PW.h, len), CFrame = CFrame.lookAt(Vector3.new((w[1] + w[3]) / 2, H + PW.h / 2, (w[2] + w[4]) / 2), Vector3.new(w[3], H + PW.h / 2, w[4])), Color = wallCol, Material = Enum.Material.Slate })
	end
	local L = G.landing
	P({ Name = "CastleLanding", Size = Vector3.new(L.x1 - L.x0 + 0.5, H, L.z1 - L.z0), Position = Vector3.new((L.x0 + L.x1) / 2 + 0.25, H / 2, (L.z0 + L.z1) / 2), Color = rgb(150, 146, 140), Material = Enum.Material.Slate })
	-- cour de Zed : disque pavé et mur circulaire (rayon r + 2), rabattu le long du bord sud du plateau ; herse à l'entrée (Map2/TERR : traps.gate)
	local zt = G.terr("zed")
	cyl(h, { Name = "CourtFloor", Color = rgb(96, 88, 92), Material = Enum.Material.Cobblestone, CanCollide = false }, parent, zt.r * 2, 0.2, Vector3.new(zt.x, H + 0.08, zt.z))
	n += 1
	local R = zt.r + 2
	local segs = 18
	local pts = {}
	for k = 0, segs - 1 do
		local a = k / segs * math.pi * 2
		pts[k + 1] = { zt.x + math.cos(a) * R, math.min(zt.z + math.sin(a) * R, C.z1 - 4) }
	end
	local gate = zt.entry
	local gateK, gd = 1, math.huge
	for k = 1, segs do
		local a, b = pts[k], pts[k % segs + 1]
		local mx, mz = (a[1] + b[1]) / 2, (a[2] + b[2]) / 2
		local dd = math.sqrt((mx - gate.x) ^ 2 + (mz - gate.z) ^ 2)
		if dd < gd then
			gateK, gd = k, dd
		end
	end
	for k = 1, segs do
		local a, b = pts[k], pts[k % segs + 1]
		local len = math.sqrt((b[1] - a[1]) ^ 2 + (b[2] - a[2]) ^ 2)
		if len > 0.5 then
			local mid = Vector3.new((a[1] + b[1]) / 2, H + 4, (a[2] + b[2]) / 2)
			if k == gateK then
				-- herse levée au-dessus du passage (le cycle ouvert/fermé est un piège du lot 4) et piliers
				P({ Name = "CourtGate", Size = Vector3.new(1, 3, len), CFrame = CFrame.lookAt(mid + Vector3.new(0, 5.5, 0), Vector3.new(b[1], H + 9.5, b[2])), Color = rgb(70, 70, 78), Material = Enum.Material.Metal, CanCollide = false })
			else
				P({ Name = "CourtWall", Size = Vector3.new(2, 8, len + 1.2), CFrame = CFrame.lookAt(mid, Vector3.new(b[1], H + 4, b[2])), Color = rgb(96, 92, 106), Material = Enum.Material.Slate })
			end
		end
	end
	-- donjon : bloc, quatre tours d'angle, toit ; la porte (Map2.castle.door) est l'entrée du mode Château
	local K = G.keep
	P({ Name = "Keep", Size = Vector3.new(K.half * 2, 22, K.half * 2), Position = Vector3.new(K.x, H + 11, K.z), Color = rgb(112, 108, 120), Material = Enum.Material.Slate })
	for _, c in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
		n += 1
		cyl(h, { Name = "KeepTower", Color = rgb(104, 100, 114), Material = Enum.Material.Slate }, parent, 6, 28, Vector3.new(K.x + c[1] * K.half, H + 14, K.z + c[2] * K.half))
	end
	P({ Name = "KeepRoof", Size = Vector3.new(K.half * 2 - 2, 2, K.half * 2 - 2), Position = Vector3.new(K.x, H + 23, K.z), Color = rgb(150, 60, 52), Material = Enum.Material.Slate })
	local flag = P({ Name = "KeepFlag", Size = Vector3.new(0.3, 4, 6), Position = Vector3.new(K.x, H + 28, K.z), Color = rgb(224, 87, 90), Material = Enum.Material.Fabric, CanCollide = false })
	light(flag, rgb(255, 140, 100), 40, 0.8)
	return n, Vector3.new(C.door.x, H, C.door.z)
end

---------------------------------------------------------------- Arène (colisée procédural simple) : sable, gradins, mur extérieur ouvert vers l'entrée (géométrie : Shared/ArenaGate)
function Scenery.arena(h, parent, cfg, gate)
	local n = 0
	local A = cfg.Map2.arena
	-- Retour Studio (refonte v3, entrée de l'arène) : géométrie de l'entrée calculée par Shared/ArenaGate (pure, testée) : couronnes ouvertes
	-- SYMÉTRIQUEMENT autour de l'axe d'entrée (couloir de 14 studs sans aucune pièce solide), piliers et linteau hors du passage, panneau en bois
	-- sur le côté (plus de poteau au milieu du couloir), dalle continue du chemin au sable, pierre claire jamais blanc pur.
	local AG = gate
	if not AG then
		local okG, mod = pcall(function()
			return require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("ArenaGate"))
		end)
		AG = okG and mod or nil
	end
	cyl(h, { Name = "ArenaSand", Color = rgb(214, 190, 140), Material = Enum.Material.Sand, CanCollide = false }, parent, A.sand * 2, 0.3, Vector3.new(A.x, 0.12, A.z))
	n += 1
	if not AG then
		return n
	end
	for _, rg in ipairs(AG.rings(A)) do
		local c = rg.color
		for _, sg in ipairs(AG.ring(A, rg.radius, rg.segs, rg.thick).list) do
			h.part({ Name = rg.name, Size = Vector3.new(rg.thick, rg.height, sg.len), CFrame = CFrame.lookAt(Vector3.new(sg.cx, rg.height / 2, sg.cz), Vector3.new(sg.mx, rg.height / 2, sg.mz)), Color = rgb(c[1], c[2], c[3]), Material = Enum.Material.Slate }, parent)
			n += 1
		end
	end
	local P = AG.plan(A)
	local st = AG.STONE
	-- dalle d'entrée : sol continu du bout du chemin jusqu'au sable (aucun trou, aucune marche)
	local pv = P.paving
	h.part({ Name = "ArenaEntryPaving", Size = Vector3.new(pv.w, 0.3, pv.len), CFrame = CFrame.lookAt(Vector3.new(pv.x, 0.27, pv.z), Vector3.new(A.x, 0.27, A.z)), Color = rgb(170, 160, 142), Material = Enum.Material.Cobblestone, CanCollide = false }, parent)
	n += 1
	-- deux piliers de pierre flanquent le passage (visibles de loin, lueur chaude) ; linteau mince et haut (19,4 studs : le passage reste dégagé,
	-- sans collision ni requête : la caméra ne s'y accroche jamais)
	for _, py in ipairs(P.pylons) do
		local pil = h.part({ Name = "ArenaPylon", Size = Vector3.new(py.size, py.height, py.size), Position = Vector3.new(py.x, py.height / 2, py.z), Color = rgb(150, 138, 120), Material = Enum.Material.Slate }, parent)
		h.part({ Name = "ArenaPylonLight", Size = Vector3.new(py.size + 1, 1.2, py.size + 1), Position = Vector3.new(py.x, py.height + 0.6, py.z), Color = rgb(255, 190, 70), Material = Enum.Material.Neon, CanCollide = false }, parent)
		n += 2
		if py.side == 1 then
			local lbl = h.sign(pil, "⚔️ ARÈNE", rgb(255, 224, 140), 15, 340) -- grande étiquette, lisible à distance
			if lbl then
				lbl.TextSize = 44
				lbl.Parent.Size = UDim2.fromOffset(340, 90)
				lbl.Parent.MaxDistance = 450
			end
		end
	end
	local L = P.lintel
	local lin = h.part({ Name = "ArenaArch", Size = Vector3.new(L.len, L.thick, L.depth), CFrame = CFrame.lookAt(Vector3.new(L.x, L.y, L.z), Vector3.new(L.x + P.ux, L.y, L.z + P.uz)),
		Color = rgb(st[1], st[2], st[3]), Material = Enum.Material.Slate, CanCollide = false, CanQuery = false, CastShadow = false }, parent)
	n += 1
	light(lin, rgb(255, 214, 160), 22, 0.8) -- éclairage doux du passage
	-- panneau en bois « Arène des pets » sur le côté du chemin : lettres nettes sur une planche opaque (SurfaceGui, deux faces), plus d'étiquette
	-- flottante corrompue ni de pancarte de modèle texturé
	local B = P.board
	-- RETOURS STUDIO 4 (« panneaux Arène des pets buggés ») : le poteau unique (0,8) traversait la planche (0,4) en son milieu et coupait le texte
	-- des deux faces. Deux poteaux AUX BOUTS de la planche, hors de sa largeur ; planche reculée de 3 studs du chemin (ArenaGate.BOARD.side).
	for _, pp in ipairs(P.boardPosts) do
		h.part({ Name = "ArenaSign", Size = Vector3.new(0.6, B.y + B.h / 2, 0.6), Position = Vector3.new(pp.x, (B.y + B.h / 2) / 2, pp.z), Color = rgb(90, 60, 40), Material = Enum.Material.Wood }, parent)
	end
	local board = h.part({ Name = "ArenaBoard", Size = Vector3.new(B.w, B.h, B.d), CFrame = CFrame.lookAt(Vector3.new(B.x, B.y, B.z), Vector3.new(B.x + B.faceX, B.y, B.z + B.faceZ)), Color = rgb(120, 84, 52), Material = Enum.Material.WoodPlanks, CanCollide = false }, parent)
	n += 1 + #P.boardPosts
	for _, face in ipairs({ "Front", "Back" }) do
		local g = Instance.new("SurfaceGui")
		g.Name = "BoardText" .. face
		g.Face = Enum.NormalId[face]
		g.LightInfluence = 0
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 50
		local t = Instance.new("TextLabel")
		t.Name = "Text"
		t.BackgroundTransparency = 0
		t.BackgroundColor3 = rgb(96, 66, 40)
		t.BorderSizePixel = 0
		t.Size = UDim2.fromScale(1, 1)
		t.Font = Enum.Font.GothamBlack
		t.TextScaled = true
		t.TextColor3 = rgb(255, 228, 160)
		t.TextStrokeTransparency = 0.5
		t.Text = B.text
		local tc = Instance.new("UITextSizeConstraint")
		tc.MinTextSize, tc.MaxTextSize = 20, 64
		tc.Parent = t
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft, pad.PaddingRight = UDim.new(0, 12), UDim.new(0, 12)
		pad.Parent = t
		t.Parent = g
		g.Parent = board
	end
	-- mission vol/gardiens (point 5) : arène garnie à petit coût (8 Parts décoratives, sans collision, aucune lumière). Refonte v3 : l'arche Blender
	-- arena_gate est retirée (DecorData.retired) : la porte lisible est le duo de piliers + linteau ci-dessus.
	for k = 0, 3 do -- quatre bannières aux couleurs des rivaux et du joueur, sur le bord du sable
		local a = k / 4 * math.pi * 2 + math.pi / 4
		local bx, bz = A.x + math.cos(a) * (A.sand + 1), A.z + math.sin(a) * (A.sand + 1)
		local col = ({ rgb(240, 196, 80), rgb(150, 110, 210), rgb(220, 90, 70), rgb(90, 170, 230) })[k + 1]
		h.part({ Name = "ArenaBannerPole", Size = Vector3.new(0.6, 10, 0.6), Position = Vector3.new(bx, 5, bz), Color = rgb(90, 64, 44), Material = Enum.Material.Wood, CanCollide = false }, parent)
		h.part({ Name = "ArenaBanner", Size = Vector3.new(0.2, 4, 2.6), CFrame = CFrame.lookAt(Vector3.new(bx, 7.6, bz), Vector3.new(A.x, 7.6, A.z)) * CFrame.new(0, 0, 1.4) * CFrame.Angles(0, math.pi / 2, 0), Color = col, Material = Enum.Material.Fabric, CanCollide = false }, parent)
		n += 2
	end
	return n
end

---------------------------------------------------------------- Relief : sol, bornes, collines et lisière (calottes sphériques basses), forêts procédurales
-- `forest` = Placement.forest() : { {x, z, y} } (2 Parts par arbre : tronc et feuillage). Retourne le nombre de Parts.
function Scenery.relief(h, parent, cfg, forest)
	local n = 0
	local M2 = cfg.Map2
	local B = M2.bounds
	local WH = M2.wallHeight
	for _, w in ipairs({ { 0, B.z0 - 1, B.x1 - B.x0 + 4, 2 }, { 0, B.z1 + 1, B.x1 - B.x0 + 4, 2 }, { B.x0 - 1, 0, 2, B.z1 - B.z0 + 4 }, { B.x1 + 1, 0, 2, B.z1 - B.z0 + 4 } }) do
		h.part({ Name = "BoundWall", Size = Vector3.new(w[3], WH * 2.5, w[4]), Position = Vector3.new(w[1], WH * 1.25, w[2]), Transparency = 1, CanQuery = false, CanTouch = false }, parent)
		n += 1
	end
	-- collines : calottes sphériques basses (pente < 50° au pied). PASSE 2 MONDE : plus de « montagnes de fond » (sphères grises en ardoise de 150 studs,
	-- 70 de haut, prises pour de gros cailloux) ; la lisière est faite des calottes `ridge` de Map2.hills (herbe, 8 à 16 studs, hors des bornes,
	-- sans collision : on ne les atteint jamais), deux verts en alternance pour que les croupes se détachent l'une de l'autre.
	for k, hl in ipairs(M2.hills) do
		local R = (hl.r * hl.r + hl.h * hl.h) / (2 * hl.h)
		n += 1
		local col = hl.ridge and ((k % 2 == 0) and rgb(86, 148, 76) or rgb(98, 158, 84)) or rgb(96, 158, 84)
		local b = h.ball({ Name = hl.ridge and "Ridge" or "Hill", Size = Vector3.new(R * 2, R * 2, R * 2), Position = Vector3.new(hl.x, hl.h - R, hl.z), Color = col, Material = Enum.Material.Grass }, parent)
		b.CanCollide = not hl.ridge
		b.CastShadow = false
	end
	for i, t in ipairs(forest or {}) do -- arbres procéduraux : tronc et feuillage (2 Parts)
		local y = t.y or 0
		local st = h.forestStyle and h.forestStyle[i] -- lot graphismes : { shape = { w, h, trunk, y }, scale, leaf = { r, g, b } } (Graphics.styleForest)
		if st then
			local sc, sh, lf = st.scale, st.shape, st.leaf
			h.part({ Name = "Trunk", Size = Vector3.new(1.8 * sc, sh.trunk * sc, 1.8 * sc), Position = Vector3.new(t.x, y + sh.trunk * sc / 2, t.z), Color = rgb(110, 78, 50), Material = Enum.Material.Wood }, parent)
			h.ball({ Name = "Leaves", Size = Vector3.new(sh.w * sc, sh.h * sc, sh.w * sc), Position = Vector3.new(t.x, y + sh.y * sc, t.z), Color = rgb(lf[1], lf[2], lf[3]), Material = Enum.Material.Grass }, parent)
		else
			local s = 0.9 + ((math.floor(t.x * 7 + t.z * 3) % 5) * 0.08)
			h.part({ Name = "Trunk", Size = Vector3.new(1.8 * s, 8 * s, 1.8 * s), Position = Vector3.new(t.x, y + 4 * s, t.z), Color = rgb(110, 78, 50), Material = Enum.Material.Wood }, parent)
			h.ball({ Name = "Leaves", Size = Vector3.new(10 * s, 10 * s, 10 * s), Position = Vector3.new(t.x, y + 10.5 * s, t.z), Color = (t.z < -180 or t.grove) and rgb(54, 120, 70) or rgb(70, 146, 72), Material = Enum.Material.Grass }, parent)
		end
		n += 2
	end
	return n
end

---------------------------------------------------------------- Secrets : un sanctuaire par domaine, fouillable une fois par jour
function Scenery.secrets(h, parent, cfg, G)
	local n = 0
	for _, sct in ipairs(cfg.SECRETS) do
		local base = Vector3.new(sct.x, (G and G.groundY) and G.groundY(sct.x, sct.z) or 0, sct.z) -- PASSE 2 MONDE : posé sur le sol réel (le cœur de lave est sur le plateau du château : avant, enfoui dans la falaise)
		n += 3
		cyl(h, { Name = "ShrineBase", Color = rgb(150, 146, 140), Material = Enum.Material.Marble }, parent, 12, 1.2, base + Vector3.new(0, 0.6, 0))
		h.part({ Name = "ShrinePillar", Size = Vector3.new(2.4, 7, 2.4), Position = base + Vector3.new(0, 4.7, 0), Color = rgb(190, 184, 176), Material = Enum.Material.Marble }, parent)
		local gem = h.ball({ Name = "Secret_" .. sct.id, Size = Vector3.new(3, 3, 3), Position = base + Vector3.new(0, 9.4, 0), Color = rgb(255, 214, 90), Material = Enum.Material.Neon }, parent)
		light(gem, rgb(255, 214, 120), 34, 1.4)
		emitter(gem, rgb(255, 230, 140), 5, 2, 2, 0.4, Vector3.new(0, 1, 0))
		local pr = Instance.new("ProximityPrompt")
		pr.ActionText = "Fouiller"
		pr.ObjectText = sct.emoji .. " " .. sct.name
		pr.HoldDuration = 1
		pr.MaxActivationDistance = 12
		pr.RequiresLineOfSight = false
		pr:SetAttribute("SecretId", sct.id)
		CollectionService:AddTag(pr, "SecretPrompt")
		pr.Parent = gem
		Scenery.marker(h, base + Vector3.new(0, 0.4, 0), parent, "🔍", 14)
		n += 1
	end
	return n
end

return Scenery
