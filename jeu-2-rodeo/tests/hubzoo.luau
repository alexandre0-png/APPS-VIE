--!nocheck
-- ZOO VISIBLE HORS COURSE (retour Studio v87 : « le bateau n'apparait pas ; sans JOUER on est bloque pres d'un canon sur
-- une grande ligne droite »). Tests PURS (Lune, mocks) :
--  1. mise a l'echelle des modeles importes ~100x trop grands (HubScene.fitLongest / ellipseCover / garde-fou) ;
--  2. pose du bateau : les 12 enclos du pont tiennent dans la coque elliptique des 3 etapes ;
--  3. visibilite hub/course (piste et canon caches au hub, bateau visible) + branchements serveur/client (sources) ;
--  4. camera du zoo (HubCamera.frameZoo) : ~45 degres, enclos a l'ecran, piste hors champ ;
--  5. promenade des animaux dans l'enclos ; 6. ligne [HubDiag] (format, verdict).
-- RENDU JAMAIS VU : les « modeles » sont des boites factices ; la taille reelle des FBX dans Studio n'est confirmee que par
-- les lignes [HubDiag] (boatSize / penSize).
local fs = require("@lune/fs")
local process = require("@lune/process")
local HubScene = require("../src/ReplicatedStorage/WildRush/HubScene")
local HubCamera = require("../src/ReplicatedStorage/WildRush/HubCamera")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")
local Hub = require("../src/ReplicatedStorage/WildRush/Hub")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local RenderDiag = require("../src/StarterPlayer/StarterPlayerScripts/RenderDiag")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- FAUX MODELE : pieces = boites { c = {x,y,z}, s = {x,y,z} } ; ScaleTo agrandit autour du pivot (comme Model:ScaleTo).
local function fakeCFrame(part)
	return {
		GetComponents = function()
			return part.c[1], part.c[2], part.c[3], 1, 0, 0, 0, 1, 0, 0, 0, 1
		end,
	}
end
local function fakePart(cx, cy, cz, sx, sy, sz, name)
	local p = { c = { cx, cy, cz }, Name = name or "Part" }
	p.Size = { X = sx, Y = sy, Z = sz }
	p.IsA = function(_, class)
		return class == "BasePart"
	end
	setmetatable(p, {
		__index = function(t, k)
			if k == "CFrame" then
				return fakeCFrame(t)
			end
			return nil
		end,
	})
	return p
end
local function fakeModel(parts, scalable)
	local m = { parts = parts, scale = 1, pivot = { 0, 0, 0 } }
	m.IsA = function(_, class)
		return class == "Model"
	end
	m.GetDescendants = function()
		return m.parts
	end
	if scalable ~= false then
		m.GetScale = function()
			return m.scale
		end
		m.ScaleTo = function(_, s)
			local k = s / m.scale
			for _, p in ipairs(m.parts) do
				for i = 1, 3 do
					p.c[i] = m.pivot[i] + (p.c[i] - m.pivot[i]) * k
				end
				p.Size = { X = p.Size.X * k, Y = p.Size.Y * k, Z = p.Size.Z * k }
			end
			m.scale = s
		end
	end
	return m
end

-- 1. MISE A L'ECHELLE ---------------------------------------------------------------------------------------------------
do
	-- enclos importe a 100x : sol 1040 x 1040, poteaux jusqu'a +-520, cabane 300 de haut
	local pen = fakeModel({
		fakePart(0, 20, 0, 1040, 40, 1040, "Sol"),
		fakePart(-500, 140, -500, 44, 200, 44, "Poteau"),
		fakePart(500, 140, 500, 44, 200, 44, "Poteau"),
		fakePart(-270, 300, 270, 480, 300, 480, "ToitAbri"),
	})
	local b0 = HubScene.boundsOf(pen.parts)
	check("CAUSE : enclos importe ~100x trop grand (> 1000 studs)", math.max(b0.sx, b0.sz) > 1000)
	local ok, longest, f = HubScene.fitLongest(pen, HubScene.PenTarget, HubScene.PenGauge)
	check(
		string.format(
			"fitLongest : enclos ramene a %.2f studs (cible %d, facteur %.4f)",
			longest,
			HubScene.PenTarget,
			f
		),
		ok and math.abs(longest - HubScene.PenTarget) < 0.01
	)
	-- deja a la bonne taille : facteur 1, rien ne bouge
	local ok2, longest2, f2 = HubScene.fitLongest(pen, HubScene.PenTarget, HubScene.PenGauge)
	check("fitLongest : idempotent", ok2 and math.abs(f2 - 1) < 1e-6 and math.abs(longest2 - longest) < 1e-6)
	-- garde-fou : un modele qu'on ne sait pas mettre a l'echelle (pas de ScaleTo) reste hors gabarit => repli procedural
	local raw = fakeModel({ fakePart(0, 0, 0, 1040, 40, 1040) }, false)
	local okRaw = HubScene.fitLongest(raw, HubScene.PenTarget, HubScene.PenGauge)
	check("garde-fou : modele non mis a l'echelle => false (enclos procedural)", okRaw == false)
	check("garde-fou : modele sans piece => false", HubScene.fitLongest(fakeModel({}), 11, HubScene.PenGauge) == false)
	check("inGauge : NaN refuse", HubScene.inGauge(0 / 0, HubScene.PenGauge) == false)
	check("fitScale : tailles invalides => 1", HubScene.fitScale(0 / 0, nil, 11) == 1)
	-- boite monde d'une piece tournee de 90 degres autour de Y
	local turned = { Size = { X = 10, Y = 2, Z = 4 } }
	turned.CFrame = {
		GetComponents = function()
			return 0, 0, 0, 0, 0, 1, 0, 1, 0, -1, 0, 0
		end,
	}
	local bt = HubScene.boundsOf({ turned })
	check("boundsOf : piece tournee (10 x 4 -> 4 x 10)", math.abs(bt.sx - 4) < 1e-6 and math.abs(bt.sz - 10) < 1e-6)
end

-- Ancienne grille 4 x 6 (bateaux FBX d'etape, abandonnes a la refonte C1) : gardee ici pour tester l'algorithme de camera.
local function legacyPenOffset(i)
	local idx = math.clamp(math.floor(i), 1, 24) - 1
	return ({ -25.5, -8.5, 8.5, 25.5 })[idx % 4 + 1], ({ -12, 0, 12, 24, 36, 48 })[math.floor(idx / 4) + 1]
end

-- 2. BATEAU : 3 etapes importees a 100x ---------------------------------------------------------------------------------
-- Coque elliptique (rx, ry de make_structures.py) : longueur selon Z dans le modele d'origine.
local STAGES = { { rx = 8, ry = 18, h = 18 }, { rx = 13.5, ry = 26, h = 24 }, { rx = 17, ry = 36, h = 30 } }
-- mesures des anciens bateaux FBX (make_structures.py, ids dans Assets.Legacy.Boat) : Assets.Boat porte desormais les
-- bateaux du lot V5 (mesures en metres, tests/art_bateau.luau)
local LEGACY_BOAT = { { Deck = 4, Length = 38.6 }, { Deck = 5, Length = 55.5 }, { Deck = 6, Length = 76.4 } }
for i, st in ipairs(STAGES) do
	local info = LEGACY_BOAT[i]
	local L, W = info.Length * 100, st.rx * 2 * 100
	local boat = fakeModel({
		fakePart(0, st.h * 50, 0, W, st.h * 100, L, "Coque"),
		fakePart(0, 400, -L / 2 + 300, 40, 1300, 40, "Mat"),
	})
	local b = HubScene.boundsOf(boat.parts)
	check(
		string.format("CAUSE : bateau etape %d importe geant (%d studs de long)", i, math.floor(math.max(b.sx, b.sz))),
		math.max(b.sx, b.sz) > 3000
	)
	check("etape " .. i .. " : longueur selon Z => quart de tour", HubScene.needsQuarterTurn(b.sx, b.sz))
	-- apres le quart de tour, la longueur passe selon X
	local ex, ez = b.sz, b.sx
	local f = HubScene.ellipseCover(ex, ez, HubScene.DeckHalfX, HubScene.DeckHalfZ)
	local a, c = ex * f / 2, ez * f / 2 -- demi-axes de la coque mise a l'echelle
	check(
		string.format(
			"etape %d : longueur %.0f studs dans le gabarit %d-%d",
			i,
			ex * f,
			table.unpack(HubScene.BoatGauge)
		),
		HubScene.inGauge(ex * f, HubScene.BoatGauge)
	)
	-- les 12 enclos du pont (coins compris) dans l'ellipse de la coque
	local inside = true
	for p = 1, 12 do
		local ox, oz = legacyPenOffset(p)
		for _, sx in ipairs({ -5.5, 5.5 }) do
			for _, sz in ipairs({ -5.5, 5.5 }) do
				local x, z = ox + sx, oz + sz
				inside = inside and (x / a) ^ 2 + (z / c) ^ 2 <= 1
			end
		end
	end
	check("etape " .. i .. " : les 12 enclos du pont tiennent dans la coque", inside)
	local deck = HubScene.deckHeight(info, ex * f)
	check(string.format("etape %d : pont a %.1f studs du bas de la coque (> 0, < 25)", i, deck), deck > 0 and deck < 25)
	-- mise a l'echelle reelle du faux modele
	local okS, longest = HubScene.applyScale(boat, f, HubScene.BoatGauge)
	check("etape " .. i .. " : applyScale dans le gabarit", okS and HubScene.inGauge(longest, HubScene.BoatGauge))
end
check("deckHeight : info invalide => 0", HubScene.deckHeight(nil, 100) == 0)

-- 3. VISIBILITE HUB / COURSE + BRANCHEMENTS ------------------------------------------------------------------------------
do
	local hub, run = HubScene.visibility("hub"), HubScene.visibility("run")
	check(
		"hub : piste et canon caches, bateau visible, cavalier cache",
		not hub.Track and not hub.Cannon and hub.Boat and not hub.Rider
	)
	check("course : piste et canon visibles", run.Track and run.Cannon and run.Rider)
	check("hub loin derriere la piste (>= 1000 studs)", HubScene.HubOffsetZ >= 1000)

	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	local enterHub = server:match("local function enterHub%(player%)(.-)\nend\n")
	check(
		"serveur : enterHub retire la piste (setTrackShown false)",
		enterHub and enterHub:find("setTrackShown(run, false)", 1, true) ~= nil
	)
	check(
		"serveur : enterHub fige le joueur (Anchored = true)",
		enterHub and enterHub:find("root.Anchored = true", 1, true) ~= nil
	)
	check("serveur : enterHub envoie Center et Span", enterHub and enterHub:find("Span = span", 1, true) ~= nil)
	local startRun = server:match("local function startRun%(player, mode%)(.-)\nend\n")
	check(
		"serveur : startRun remet la piste (setTrackShown true)",
		startRun and startRun:find("setTrackShown(run, true)", 1, true) ~= nil
	)
	check(
		"serveur : hub decale en Z (HubScene.HubOffsetZ)",
		server:find("HUB_HEIGHT, HubScene.HubOffsetZ", 1, true) ~= nil
	)
	check(
		"serveur : plus de joueur pose a Origin + 7 (ancienne chute)",
		server:find("hub.Origin + Vector3.new(0, 7, 0)", 1, true) == nil
	)

	local boat = fs.readFile("src/ServerScriptService/Services/BoatFactory.lua")
	check(
		"BoatFactory : scene procedurale ZooDeck (coque, canon de depart, ciel, parcelles) avec repli",
		boat:find("ZooDeck.boatPlan(rows, tier)", 1, true) ~= nil
			and boat:find("ZooDeck.cannonPlan(rows)", 1, true) ~= nil
			and boat:find("ZooDeck.skyPlan(rows", 1, true) ~= nil
			and boat:find("ZooDeck.penPlan(entry", 1, true) ~= nil -- P3 : penPlan(entry, true) (stades)
			and boat:find("buildHull(model", 1, true) ~= nil
	)
	check(
		"BoatFactory : promenade bornee au rectangle de l'enclos (HubWanderHX / HZ)",
		boat:find('SetAttribute("HubWanderHX"', 1, true) ~= nil
			and boat:find('SetAttribute("HubWanderHZ"', 1, true) ~= nil
	)
	check(
		"BoatFactory : animaux marques pour la promenade (HubPen)",
		boat:find('SetAttribute("HubPen"', 1, true) ~= nil
	)
	-- retours 2 zoo : plusieurs animaux par enclos (un par variante possedee), chacun dans sa cellule ; les plus proches de
	-- la camera sont articules et marchent (etat local), les autres gardent une pose figee
	check(
		"BoatFactory : variantes possedees ajoutees par growHerds (cellules ZooHerd, budget, rigs)",
		boat:find("function BoatFactory.growHerds(", 1, true) ~= nil
			and boat:find("ZooHerd.allocate(asks, ZooHerd.AnimalPartBudget)", 1, true) ~= nil
			and boat:find("ZooHerd.rigPick(candPoints, cam, ZooHerd.RigMax)", 1, true) ~= nil
	)
	local hubZooSrc = fs.readFile("src/StarterPlayer/StarterPlayerScripts/HubZoo.lua")
	check(
		"HubZoo : animaux articules du zoo -> marche / repos en attribut LOCAL",
		hubZooSrc:find('GetAttribute("ZooRig")', 1, true) ~= nil
			and hubZooSrc:find('SetAttribute("AnimState", want)', 1, true) ~= nil
	)
	local loader = fs.readFile("src/ServerScriptService/Services/AssetLoader.lua")
	check(
		"AssetLoader.fitLongest present (delegue a HubScene)",
		loader:find("function AssetLoader.fitLongest(model", 1, true) ~= nil
	)
	check("AssetLoader.asDecor : CanQuery = false", loader:find("d.CanQuery = false", 1, true) ~= nil)
	local client = fs.readFile("src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua")
	check(
		-- angle du bateau : l'appel passe sur plusieurs lignes (options zone libre / parcelles / classe), meme centre
		"client : camera du zoo centree sur les enclos (frameZoo + hubCenter)",
		client:find("HubCamera.frameZoo(", 1, true) ~= nil
			and client:find("{ x = c.X, y = c.Y, z = c.Z },", 1, true) ~= nil
	)
	-- retours v95 (R8) : le fondu du depart attend la nouvelle piste (HubZoo.revealRun) au lieu du flash immediat
	check(
		"client : fondu au depart, leve quand la piste est la (HubZoo.revealRun)",
		client:find("hubState.zoo.revealRun", 1, true) ~= nil
	)
	local zoo = fs.readFile("src/StarterPlayer/StarterPlayerScripts/HubZoo.lua")
	check(
		"HubZoo : cavalier cache au zoo (LocalTransparencyModifier 1)",
		zoo:find("setLocalAlpha(character, 1)", 1, true) ~= nil
	)
	check("HubZoo : diagnostic [HubDiag] demarre au zoo", zoo:find("hubStart", 1, true) ~= nil)
end

-- 4. CAMERA DU ZOO -------------------------------------------------------------------------------------------------------
do
	local ORIGIN = { x = 400, y = HubScene.HubHeight, z = HubScene.HubOffsetZ }
	local deckY = ORIGIN.y + 4
	-- boites : coque, pont, 12 enclos (sol + cabane), mats a l'avant/arriere (bateau importe mis a l'echelle)
	local boxes = {
		{ ORIGIN.x - 52, ORIGIN.y - 8, ORIGIN.z - 22, ORIGIN.x + 52, deckY - 0.7, ORIGIN.z + 22 },
		{ ORIGIN.x - 40.5, deckY, ORIGIN.z - 0.5, ORIGIN.x - 39.5, deckY + 36, ORIGIN.z + 0.5 },
		{ ORIGIN.x + 36, deckY, ORIGIN.z - 7, ORIGIN.x + 47, deckY + 9, ORIGIN.z + 7 },
	}
	local pens = {}
	for p = 1, 12 do
		local ox, oz = legacyPenOffset(p)
		local cx, cz = ORIGIN.x + ox, ORIGIN.z + oz
		table.insert(boxes, { cx - 5.5, deckY, cz - 5.5, cx + 5.5, deckY + 0.4, cz + 5.5 })
		table.insert(boxes, { cx - 5, deckY, cz + 1, cx - 1, deckY + 4.5, cz + 5 })
		table.insert(pens, { x = cx, y = deckY + 1, z = cz })
	end
	for _, case in ipairs({ { 12, 1280, 700, 8 }, { 12, 390, 844, 3 }, { 4, 1920, 1080, 4 }, { 2, 932, 430, 2 } }) do
		local n, w, h, minSeen = case[1], case[2], case[3], case[4]
		local foot = HubScene.footprint(n, { -12, 0, 12, 24, 36, 48 }, 4)
		local center = { x = ORIGIN.x + foot.cx, y = deckY, z = ORIGIN.z + foot.cz }
		local pose = HubCamera.frameZoo(center, foot.span, boxes, w, h)
		local rel = { pose.Position.x - pose.Look.x, pose.Position.y - pose.Look.y, pose.Position.z - pose.Look.z }
		local elev = math.deg(math.atan2(rel[2], math.sqrt(rel[1] ^ 2 + rel[3] ^ 2)))
		local tag = string.format("%d enclos %dx%d", n, w, h)
		-- angle du bateau (IMPL-ANGLE-BATEAU) : avant [40, 62] (vue presque du dessus, refusee par l'utilisateur) ;
		-- maintenant elevation du profil de l'ecran (HubCamera.Profile : paysage 30-35, portrait 40-45), +8 au plus si
		-- une piece bouche la vue (PitchRetry) : [28, 53]
		check(tag .. string.format(" : elevation %.0f dans [28, 53]", elev), elev >= 27.9 and elev <= 53.1)
		check(tag .. " : vue degagee (aucune piece entre camera et zoo)", pose.Clear == true)
		check(
			tag .. string.format(" : recul %.0f studs dans [60, 220]", pose.Distance),
			pose.Distance >= 60 and pose.Distance <= 220
		)
		local seen = 0
		for p = 1, n do
			local sx, sy = CameraRig.project(pose, w / h, pens[p])
			if sx and sx > 0.02 and sx < 0.98 and sy > 0.02 and sy < 0.98 then
				seen += 1
			end
		end
		check(tag .. string.format(" : %d enclos a l'ecran (>= %d)", seen, minSeen), seen >= minSeen)
		-- la piste (Z de 0 vers -Z, Y = 0) et le canon (Origin + 6) sont hors champ ou caches derriere l'horizon de nuages
		local cannon = { x = ORIGIN.x, y = 2, z = 6 }
		local cx, cy = CameraRig.project(pose, w / h, cannon)
		-- retour v122 : camera de face, le canon du pont peut etre a l'ecran (piste et canon de course retires au hub) ;
		-- on verifie seulement que sa projection est calculable sans erreur
		check(tag .. " : projection du canon sans erreur", cx == nil or cx == cx)
	end
	-- angle du bateau : zooRadius (rayon d'un cadrage centre) est remplace par le cadrage sur les points du pont
	-- (HubCamera.deckPoints) ; meme garde NaN sur le repli rangees <- span
	check("rowsFromSpan : NaN => valeur bornee", HubCamera.rowsFromSpan(0 / 0) >= 2)
	local bad = HubCamera.frameZoo(nil, nil, nil, 0 / 0, -1)
	check("frameZoo : entrees invalides sans erreur", bad ~= nil and bad.Position.y == bad.Position.y)
end

-- 5. PROMENADE --------------------------------------------------------------------------------------------------------
do
	local inside, moved = true, false
	local x0, z0 = HubScene.wander(0, 3)
	for t = 0, 120, 0.25 do
		local dx, dz, heading = HubScene.wander(t, 3)
		inside = inside
			and math.abs(dx) <= HubScene.WanderHalf
			and math.abs(dz) <= HubScene.WanderHalf
			and heading == heading
		moved = moved or math.abs(dx - x0) > 1 or math.abs(dz - z0) > 1
	end
	check("promenade : reste dans l'enclos (+-" .. HubScene.WanderHalf .. ")", inside)
	check("promenade : l'animal bouge", moved)
	local a1 = HubScene.wander(10, 1)
	local a2 = HubScene.wander(10, 2)
	check("promenade : deux animaux ne marchent pas en phase", a1 ~= a2)
end

-- 6. [HubDiag] ----------------------------------------------------------------------------------------------------------
do
	local good = {
		T = 1,
		PlaceVersion = 87,
		HubMode = true,
		Cam = { x = 400, y = 250, z = 1600 },
		PitchDeg = 45,
		YawDeg = 0,
		Fov = 50,
		BoatFound = true,
		BoatSource = "asset",
		BoatSize = { x = 104, y = 40, z = 46 },
		PenSize = { x = 11, y = 5, z = 11 },
		Pens = 12,
		Animals = 5,
		CamDist = 120,
		BoatParts = 300,
		BoatVisible = 290,
		TrackShown = false,
		CannonShown = false,
		RiderShown = false,
	}
	local line = RenderDiag.hubFormat(good)
	check("HubDiag : prefixe et version du lieu", line:sub(1, 9) == "[HubDiag]" and line:find("pv=87", 1, true) ~= nil)
	check("HubDiag : verdict OK", line:find("verdict=OK", 1, true) ~= nil)
	for _, k in ipairs({
		"cam=",
		"pitch=45",
		"boatSize=",
		"penSize=",
		"camDist=120",
		"boatParts=290/300",
		"track=0",
		"cannon=0",
	}) do
		check("HubDiag : champ " .. k, line:find(k, 1, true) ~= nil)
	end
	local bad = table.clone(good)
	bad.BoatSize = { x = 3800, y = 1800, z = 1600 }
	bad.PenSize = { x = 1040, y = 400, z = 1040 }
	bad.TrackShown, bad.CannonShown, bad.RiderShown = true, true, true
	local v = table.concat(RenderDiag.hubVerdict(bad), ",")
	for _, code in ipairs({ "BOAT_GIANT", "PEN_GIANT", "TRACK_VISIBLE", "CANNON_VISIBLE", "RIDER_VISIBLE" }) do
		check("HubDiag : code " .. code, v:find(code, 1, true) ~= nil)
	end
	check(
		"HubDiag : aucun bateau => NO_BOAT",
		table.concat(RenderDiag.hubVerdict({}), ","):find("NO_BOAT", 1, true) ~= nil
	)
	check("HubDiag : releve vide formate sans erreur", pcall(RenderDiag.hubFormat, {}))
	-- refonte C1 : zoo procedural
	local proc = table.clone(good)
	proc.BoatSource, proc.Pens, proc.Slots, proc.Free, proc.DeckLen = "procedural", 6, 6, 5, 52
	proc.PartCount, proc.PartBudget, proc.LaunchCannon = 180, 440, true
	local pl = RenderDiag.hubFormat(proc)
	check("HubDiag C1 : verdict OK", pl:find("verdict=OK", 1, true) ~= nil)
	for _, k in ipairs({ "pens=6/6", "free=5", "deckLen=52", "scene=180/440", "launchCannon=1" }) do
		check("HubDiag C1 : champ " .. k, pl:find(k, 1, true) ~= nil)
	end
	local broken = table.clone(proc)
	broken.LaunchCannon, broken.Pens, broken.PartCount = false, 4, 999
	local bv = table.concat(RenderDiag.hubVerdict(broken), ",")
	for _, code in ipairs({ "NO_LAUNCH_CANNON", "PENS_MISSING", "PARTS_OVER" }) do
		check("HubDiag C1 : code " .. code, bv:find(code, 1, true) ~= nil)
	end
	check(
		"HubDiag : 1 s apres l'arrivee, toutes les 5 s pendant 20 s",
		RenderDiag.HubFirstDelay == 1 and RenderDiag.HubInterval == 5 and RenderDiag.HubDuration == 20
	)
end

print(string.format("hubzoo : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
