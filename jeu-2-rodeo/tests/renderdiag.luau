-- Tests Lune du rendu de course (retour Studio v80 : « au debut on voit rien, c'est flou ») : modules PURS uniquement.
-- 1. Cadrage : ce que la camera de course DOIT voir (cavalier, pied des falaises, animal du tutoriel, premier obstacle)
--    pour 1280x700 (fenetre Client de Studio), 390x844 (telephone portrait) et 1920x1080.
-- 2. Eclairage en course : brume, Bloom et correction plafonnes (jamais de voile couleur Atmosphere).
-- 3. Course du tutoriel : memes falaises, meme sol, meme eclairage que la Savane d'une course normale.
-- 4. Garde-fou des modeles de decor (jamais de piece geante) et format / verdict de RenderDiag.
-- NON couvert (Studio requis) : rendu reel ; la cause exacte de l'aplat beige est a confirmer par les lignes [RenderDiag].
local process = require("@lune/process")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")
local Canyon = require("../src/ReplicatedStorage/WildRush/Canyon")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local LightingProfiles = require("../src/ReplicatedStorage/WildRush/LightingProfiles")
local TutorialCourse = require("../src/ReplicatedStorage/WildRush/TutorialCourse")
local RenderDiag = require("../src/StarterPlayer/StarterPlayerScripts/RenderDiag")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function onScreen(sx, sy, margin)
	margin = margin or 0
	return sx ~= nil and sy ~= nil and sx >= margin and sx <= 1 - margin and sy >= margin and sy <= 1 - margin
end

-- 1. CADRAGE ------------------------------------------------------------------------------------------------------------
local seat = 7 -- hauteur de la racine du cavalier (monture + selle), ordre de grandeur
for _, size in ipairs({ { 1280, 700 }, { 390, 844 }, { 1920, 1080 } }) do
	local w, h = size[1], size[2]
	local label = string.format("%dx%d : ", w, h)
	local rig = CameraRig.rig(w, h)
	-- course lancee : cavalier a 169 m (la ou le tutoriel s'arrete), apres quelques images de suivi
	local state = CameraRig.newState()
	local rider = { x = 0, y = seat, z = -169 }
	local pose
	for _ = 1, 30 do
		pose = CameraRig.step(state, rider, 1 / 60, rig)
	end
	check(label .. "camera au-dessus du sol et du cavalier", pose.Position.y > rider.y + 20)
	check(label .. "camera derriere le cavalier (cap -Z)", pose.Position.z > rider.z)
	local rx, ry = CameraRig.project(pose, rig.Aspect, rider)
	-- retours v95 (R10) : cavalier a ~0,55 de la hauteur comme la reference (avant : tiers inferieur, 0,55-0,8)
	check(
		label .. "cavalier a l'ecran, mi-hauteur ou dessous (0,45-0,8)",
		onScreen(rx, ry, 0.05) and ry > 0.45 and ry < 0.8
	)
	local gx, gy = CameraRig.project(pose, rig.Aspect, { x = 0, y = 0, z = rider.z })
	check(label .. "sol sous le cavalier a l'ecran", onScreen(gx, gy, 0))
	-- pied des falaises (bord interieur le plus recule, WallMax) au niveau du cavalier, des deux cotes
	local lx, ly = CameraRig.project(pose, rig.Aspect, { x = -Canyon.CONFIG.WallMax, y = 0, z = rider.z })
	local fx, fy = CameraRig.project(pose, rig.Aspect, { x = Canyon.CONFIG.WallMax, y = 0, z = rider.z })
	check(label .. "pied de la falaise gauche visible", onScreen(lx, ly, 0))
	check(label .. "pied de la falaise droite visible", onScreen(fx, fy, 0))
	-- sommet des falaises (hauteur moyenne) un peu plus loin : visible aussi (la plaine est encadree)
	local tx, ty =
		CameraRig.project(pose, rig.Aspect, { x = Canyon.CONFIG.WallMin, y = Canyon.CONFIG.HMid, z = rider.z - 20 })
	check(label .. "sommet de falaise droite visible", onScreen(tx, ty, 0))
	-- animal du tutoriel arrete au plafond (au plus CAP_REACH devant) et premier obstacle a 30 m : visibles
	local ax, ay = CameraRig.project(pose, rig.Aspect, { x = 0, y = 3, z = rider.z - TutorialCourse.CAP_REACH })
	check(label .. "animal du tutoriel (plafond + CAP_REACH) visible", onScreen(ax, ay, 0.02))
	local ox, oy = CameraRig.project(pose, rig.Aspect, { x = 8, y = 2, z = rider.z - 30 })
	check(label .. "premier obstacle a 30 m visible", onScreen(ox, oy, 0.02))
	-- profondeur : le cavalier est a la distance du rig (jamais colle a la camera, jamais a perte de vue)
	local dx, dy, dz = pose.Position.x - rider.x, pose.Position.y - rider.y, pose.Position.z - rider.z
	local d = math.sqrt(dx * dx + dy * dy + dz * dz)
	-- v98 (S5) : champ vertical 38 (au lieu de 55) => camera plus loin pour la meme largeur visible ; borne haute recentree
	-- de 170 a 260 (portrait ~233) : au-dela, brume (Density plafonnee 0,06) et niveau de detail deviendraient visibles
	check(label .. "distance camera-cavalier raisonnable (" .. string.format("%.0f", d) .. ")", d > 30 and d < 260)
end
-- paysage Studio : la camera recule juste assez pour voir MinSeeAhead studs devant (v98 S5 ; avant : MinDistance 50, ~66
-- studs visibles devant seulement) et reste bien plus proche qu'en portrait (la brume ne peut pas la noyer)
do
	local land = CameraRig.rig(1280, 700)
	check(
		"1280x700 : sol visible devant = MinSeeAhead",
		math.abs(land.SeeAhead - CameraRig.Profile.MinSeeAhead) < 0.5 and land.Distance >= CameraRig.MinDistance
	)
	check("1280x700 : camera plus proche qu'en portrait", land.Distance < CameraRig.rig(390, 844).Distance)
end

-- 2. ECLAIRAGE EN COURSE ------------------------------------------------------------------------------------------------
local caps = LightingProfiles.RunCaps
for zone, p in pairs(LightingProfiles.Zones) do
	local r = LightingProfiles.forRun(p)
	check(
		zone .. " : brume plafonnee en course",
		r.Atmosphere.Density <= caps.Density and r.Atmosphere.Haze <= caps.Haze
	)
	check(zone .. " : pas d'eblouissement en course", r.Atmosphere.Glare <= caps.Glare)
	check(zone .. " : Bloom coupe en course", r.Bloom.Intensity == 0)
	check(
		zone .. " : correction neutre (ni voile clair, ni contraste/saturation negatifs)",
		r.ColorCorrection.Brightness <= 0 and r.ColorCorrection.Contrast >= 0 and r.ColorCorrection.Saturation >= 0
	)
	check(
		zone .. " : couleurs et soleil du profil conserves",
		r.ClockTime == p.ClockTime
			and r.Brightness == p.Brightness
			and r.Atmosphere.Color[1] == p.Atmosphere.Color[1]
			and r.Ambient[2] == p.Ambient[2]
	)
	check(zone .. " : le profil d'origine n'est pas modifie", p.Atmosphere.Density > 0 and p.Bloom.Intensity > 0)
end
check("hub : profil intact (brume du bateau conservee)", LightingProfiles.Hub.Atmosphere.Density > caps.Density)

-- 3. TUTORIEL = SAVANE --------------------------------------------------------------------------------------------------
do
	local zones = Scenery.parseZones(table.concat(GameConfig.Zones, ","))
	local seed = 1797000000 + 4242
	check(
		"tutoriel : zone du depart = Savane (eclairage et palette)",
		Scenery.zoneAtZ(-100, zones, GameConfig) == "Savanna"
	)
	check(
		"tutoriel : segments scriptes en Savane cote serveur (sol)",
		TutorialCourse.segment(GameConfig, 0).Zone == "Savanna"
			and TutorialCourse.segment(GameConfig, 1).Zone == "Savanna"
	)
	local same, wallsTut = true, 0
	for index = 0, 2 do
		local normal = Scenery.segmentPlan(seed, index, GameConfig, { Quality = "High", Zones = zones })
		local tut = Scenery.segmentPlan(
			seed,
			index,
			GameConfig,
			{ Quality = "High", Zones = zones, CloseAt = TutorialCourse.WALL_AT }
		)
		local function walls(plan)
			local out = {}
			for _, it in ipairs(plan) do
				if it.Plane == 5 then
					table.insert(
						out,
						string.format(
							"%s:%.2f:%.2f:%.2f:%s:%s",
							it.Kind,
							it.X,
							it.Z,
							it.Top,
							tostring(it.Color),
							it.Zone
						)
					)
				end
			end
			table.sort(out)
			return out
		end
		local a, b = walls(normal), walls(tut)
		wallsTut += #b
		same = same and #a == #b and #a > 0
		for i = 1, math.min(#a, #b) do
			same = same and a[i] == b[i]
		end
		local floorTut = 0
		for _, it in ipairs(tut) do
			if it.Plane <= 1 then
				floorTut += 1
			end
		end
		same = same and floorTut > 0
	end
	check(
		"tutoriel : falaises identiques a la Savane normale sur les 450 premiers metres (" .. wallsTut .. " blocs)",
		same
	)
	local light = LightingProfiles.forRun(LightingProfiles.forZone(Scenery.zoneAtZ(-169, zones, GameConfig)))
	local savanna = LightingProfiles.forRun(LightingProfiles.Zones.Savanna)
	check(
		"tutoriel : eclairage de course = celui de la Savane",
		light.ClockTime == savanna.ClockTime and light.Atmosphere.Density == savanna.Atmosphere.Density
	)
end

-- 4. GARDE-FOU DES MODELES DE DECOR -------------------------------------------------------------------------------------
do
	local acacia = Scenery.Kinds.AcaciaA
	local s = 1
	check(
		"decor : modele approuve a la bonne taille accepte",
		Scenery.assetSizeOk(acacia, s, acacia.R * 2, acacia.H, acacia.R * 2)
	)
	check("decor : modele plat agrandi (emprise geante) refuse", not Scenery.assetSizeOk(acacia, s, 400, acacia.H, 400))
	check("decor : modele trop haut refuse", not Scenery.assetSizeOk(acacia, s, 4, acacia.H * 4, 4))
	check("decor : valeurs invalides refusees", not Scenery.assetSizeOk(acacia, s, 0 / 0, 1, 1))
end

-- 5. RENDERDIAG : format et verdict --------------------------------------------------------------------------------------
do
	check(
		"RenderDiag : actif par defaut, coupe par l'attribut false",
		RenderDiag.enabled(nil) and not RenderDiag.enabled(false)
	)
	local good = {
		T = 5,
		InRun = true,
		HubMode = false,
		Tutorial = true,
		ViewW = 1280,
		ViewH = 700,
		Aspect = 1280 / 700,
		Rig = {
			Distance = 50,
			Portrait = false,
			PitchDeg = 40,
			Fov = 38,
			RiderScreenY = 0.6,
			SeeAhead = 120,
			SeeBehind = 30,
			Profile = "v98-s5",
		},
		Cam = { x = 0, y = 50, z = -150 },
		Look = { x = 0, y = -0.87, z = -0.5 },
		CameraType = "Scriptable",
		Subject = "Humanoid",
		Fov = 55,
		Focus = { x = 0, y = 7, z = -178 },
		Rider = { x = 0, y = 7, z = -169 },
		RiderScreen = { x = 0.5, y = 0.68, on = true, depth = 45 },
		RiderAlpha = 0,
		MountFound = true,
		MountAlpha = 0,
		SceneryMode = "run",
		DecorParts = 300,
		DecorNear = 120,
		Segments = 3,
		TrackNear = 20,
		Inside = 0,
		Giant = 0,
		Atmosphere = { Density = 0.04, Offset = 0.2, Haze = 0, Color = { 238, 224, 186 } },
		CC = { Enabled = true, Brightness = 0, Contrast = 0.01, Saturation = 0.03, Tint = { 255, 248, 232 } },
		Bloom = { Enabled = false, Intensity = 0, Threshold = 1.2 },
		PostFx = {},
		FogEnd = 100000,
		Ambient = { 128, 120, 100 },
		OutdoorAmbient = { 168, 160, 136 },
		Brightness = 2.5,
		Exposure = 0,
		ClockTime = 14,
		Zone = "Savanna",
		Water = 0,
		Overlays = 0,
		Errors = 0,
	}
	local line = RenderDiag.format(good)
	check(
		"RenderDiag : une seule ligne prefixee",
		string.sub(line, 1, 12) == "[RenderDiag]" and not string.find(line, "\n")
	)
	check("RenderDiag : verdict OK quand tout est sain", string.find(line, "verdict=OK", 1, true) ~= nil)
	for _, key in ipairs({
		"vp=1280x700",
		"rig=d50.0/land/p40.0/f38.0/ry0.60/see120+30/v98-s5",
		"pitch=60.5",
		"type=Scriptable",
		"scr=(0.50,0.68,on)",
		"atm=d0.04",
		"zone=Savanna",
	}) do
		check("RenderDiag : champ " .. key, string.find(line, key, 1, true) ~= nil)
	end
	local bad = table.clone(good)
	bad.Atmosphere = { Density = 0.26, Offset = 0.2, Haze = 1.2, Color = { 238, 224, 186 } }
	bad.RiderAlpha = 1
	bad.DecorNear = 0
	bad.RayHit = "Workspace.Thing@20"
	bad.RiderScreen = { x = 0.5, y = 1.4, on = false, depth = 45 }
	bad.PostFx = { "BlurEffect" }
	bad.Overlays, bad.OverlayName = 1, "PlayerGui.X.Veil"
	local codes = table.concat(RenderDiag.verdict(bad), ",")
	for _, code in ipairs({
		"HAZE",
		"RIDER_HIDDEN",
		"NO_DECOR_NEAR",
		"OCCLUDED_BY:",
		"RIDER_OFFSCREEN",
		"POSTFX:BlurEffect",
		"UI_OVERLAY:",
	}) do
		check("RenderDiag : verdict signale " .. code, string.find(codes, code, 1, true) ~= nil)
	end
	local partial = RenderDiag.format({ T = 0 })
	check("RenderDiag : releve incomplet formate sans erreur", string.find(partial, "verdict=", 1, true) ~= nil)
end

print(string.format("renderdiag : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
