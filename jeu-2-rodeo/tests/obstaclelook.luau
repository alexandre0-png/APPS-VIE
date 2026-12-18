-- Tests Lune de la LISIBILITE des obstacles (retours v103 « mets les obstacles plus voyants », « les PIERRES ne sont pas
-- assez voyantes » ; ObstacleLook). Mesures CIELAB (D65) des couleurs de base : l'eclairage de Studio n'est pas simule.
-- 1. Chaque ile de course et le tutoriel : chaque obstacle a une palette dediee ; ecarts L* / DeltaE / chromatique au sol
--    au-dessus des seuils (plus exigeants pour les pierres) ; contre toutes les teintes du sol ; contre le decor des couloirs.
-- 2. Cailloux de DECOR (non mortels) : discrets (proches du sol, petits, plats, sans contour, plus de modele rouge).
-- 3. Hitbox honnete : dimensions de collision INCHANGEES ; aides visuelles dans la boite ou a plat au sol ; pierres en
--    bloc plein (plus de sphere qui cachait les coins de la boite mortelle).
-- 4. Sources : aucune collision des aides, aucune piece en plus, aucun Highlight / SelectionBox / marqueur.
local fs = require("@lune/fs")
local process = require("@lune/process")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
local TrackChunks = require("../src/ReplicatedStorage/WildRush/TrackChunks")
local TutorialCourse = require("../src/ReplicatedStorage/WildRush/TutorialCourse")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Access = require("../src/ReplicatedStorage/WildRush/Access")
local Look = require("../src/ReplicatedStorage/WildRush/ObstacleLook")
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
local function fmt(x: number): string
	return string.format("%.1f", x)
end

-- 0. Mesure elle-meme : blanc / noir / gris
do
	local lw = Look.lab({ 255, 255, 255 })
	local lk = Look.lab({ 0, 0, 0 })
	local lg, ag, bg = Look.lab({ 119, 119, 119 })
	check("L* blanc = 100, noir = 0", math.abs(lw - 100) < 0.1 and math.abs(lk) < 0.1)
	check("gris neutre : a* b* ~ 0, L* ~ 50", math.abs(ag) < 0.5 and math.abs(bg) < 0.5 and math.abs(lg - 50) < 1)
end

-- 1. Palette par ile ----------------------------------------------------------------------------------------------------
local STONES = {
	Boulder = true,
	Scree = true,
	Serac = true,
	SnowBank = true,
	IceFloe = true,
	FallenColumn = true,
	Statue = true,
	StoneStep = true,
}
local function decorColors(zone: string)
	local out = {}
	for _, e in ipairs(Scenery.Biomes[zone].Plane1) do
		for _, p in ipairs(Scenery.Kinds[e[1]].Parts or {}) do
			if p.C then
				out[e[1] .. ":" .. p.C] = Scenery.partColor(zone, p.C, 1)
			end
		end
	end
	return out
end

local zones = table.clone(GameConfig.Zones)
local tutoZone = TutorialCourse.segment(GameConfig, 0).Zone
check("tutoriel : zone de decor connue (" .. tostring(tutoZone) .. ")", Look.Zones[tutoZone] ~= nil)
table.insert(zones, tutoZone)
check("5 iles de course (6 zones) couvertes", #GameConfig.Zones == 6)

local report = {}
for _, zone in ipairs(zones) do
	local ground = Scenery.Biomes[zone].Ground
	for name, kind in pairs(GameConfig.Obstacles[zone]) do
		local entry = Look.Zones[zone] and Look.Zones[zone][name]
		check(zone .. "/" .. name .. " : palette dediee", entry ~= nil)
		local look = Look.get(zone, name, kind)
		local stone = STONES[name] == true
		check(zone .. "/" .. name .. " : statut pierre", look.Stone == stone)
		local th = stone and Look.Thresholds.Stone or Look.Thresholds.Other
		-- couleur dominante vue d'en haut : couronne de l'acacia, corps sinon
		local seen = kind.Tree and look.Accent or look.Body
		local dl, de, dc = Look.diff(seen, ground.Base)
		local tag = zone .. "/" .. name .. (stone and " (pierre)" or "")
		check(tag .. " : DL* sol " .. fmt(dl) .. " >= " .. th.DL, dl >= th.DL)
		check(tag .. " : DeltaE sol " .. fmt(de) .. " >= " .. th.DE, de >= th.DE)
		check(tag .. " : ecart de teinte " .. fmt(dc) .. " >= " .. th.DC, dc >= th.DC)
		local minFloor = math.huge
		for _, t in ipairs(Look.floorTones(ground)) do
			minFloor = math.min(minFloor, (Look.diff(seen, t)))
		end
		check(tag .. " : DL* contre toutes les teintes du sol " .. fmt(minFloor), minFloor >= th.DLFloor)
		for dname, c in pairs(decorColors(zone)) do
			local _, e = Look.diff(seen, c)
			check(tag .. " : distinct du decor des couloirs " .. dname .. " (DeltaE " .. fmt(e) .. ")", e >= th.DEDecor)
		end
		if look.Aids then
			local rl = Look.diff(look.Rim, look.Body)
			check(tag .. " : liseré clair contraste " .. fmt(rl), rl >= th.DLRim)
			local fl = select(1, Look.lab(look.Foot))
			check(tag .. " : ombre de pied plus sombre que le sol", fl < select(1, Look.lab(ground.Base)) - 15)
		end
		check(
			tag .. " : matiere lisible (Slate pour une pierre de roche, sinon couleur fidele)",
			look.Material == "Slate" or look.Material == "SmoothPlastic"
		)
		report[#report + 1] = string.format("%s/%s DL=%s DE=%s DC=%s", zone, name, fmt(dl), fmt(de), fmt(dc))
	end
end
check(
	"pierres de roche en Slate (Boulder, Scree, SnowBank, FallenColumn, StoneStep)",
	Look.get("Savanna", "Boulder", GameConfig.Obstacles.Savanna.Boulder).Material == "Slate"
		and Look.Zones.Glacier.Scree.Material == "Slate"
		and Look.Zones.Polar.SnowBank.Material == "Slate"
		and Look.Zones.Olympus.FallenColumn.Material == "Slate"
		and Look.Zones.GreatWall.StoneStep.Material == "Slate"
)
-- zones en sommeil : style d'origine (repli GameConfig), sans aides
check(
	"zone en sommeil : repli sur GameConfig (couleur d'origine, sans aides)",
	Look.get("Desert", "LowRock", GameConfig.Obstacles.Desert.LowRock).Aids == false
		and Look.get("Desert", "LowRock", GameConfig.Obstacles.Desert.LowRock).Body
			== GameConfig.Obstacles.Desert.LowRock.Color
)

-- 2. Cailloux de decor discrets ----------------------------------------------------------------------------------------
do
	local P = Look.Thresholds.Pebble
	local kind = Scenery.Kinds.Pebble
	local part = kind.Parts[1]
	local maxSide = math.max(part.Z[1], part.Z[2], part.Z[3]) * kind.Scale[2]
	check("caillou de decor : petit (" .. fmt(maxSide) .. " <= " .. P.MaxSize .. ")", maxSide <= P.MaxSize)
	check("caillou de decor : plat (hauteur < moitie de la largeur)", part.Z[2] < part.Z[1] * 0.5)
	check(
		"caillou de decor : 4x plus petit que le plus petit obstacle (amas 2,5)",
		maxSide * 4 <= TrackChunks.Companion.H
	)
	check("caillou de decor : plan 1, une piece, sans ombre ni contour", kind.Plane == 1 and #kind.Parts == 1)
	for _, zone in ipairs(zones) do
		local base = Scenery.Biomes[zone].Ground.Base
		local pc = Scenery.partColor(zone, "Pebble", 1)
		local dl, de = Look.diff(pc, base)
		check(zone .. " : caillou de decor proche du sol (DL* " .. fmt(dl) .. ")", dl <= P.MaxDL)
		check(zone .. " : caillou de decor neutre (DeltaE " .. fmt(de) .. ")", de <= P.MaxDE)
		check(
			zone .. " : pas de modele de cailloux rouges (recette proceduale)",
			Scenery.assetFor(zone, "Pebble") == nil
		)
		for name, k in pairs(GameConfig.Obstacles[zone]) do
			if STONES[name] then
				local _, e = Look.diff(pc, Look.get(zone, name, k).Body)
				check(
					zone .. "/" .. name .. " : jamais confondu avec un caillou de decor (" .. fmt(e) .. ")",
					e >= P.MinDEStone
				)
			end
		end
	end
end

-- 3. Hitbox honnete ----------------------------------------------------------------------------------------------------
-- dimensions de collision gelees (aucune emphase d'echelle : les tests hitbox / difficulte / bots restent valables)
local DIMS = {
	Savanna = { Boulder = { 6, 3, 2.5 }, Rock = { 6, 5, 12 }, Tree = { 5, 5, 10 } },
	Jungle = { Log = { 6, 3, 2.5 }, Thicket = { 6, 4, 11 } },
	Glacier = { Scree = { 6, 3, 2.5 }, Serac = { 6, 5, 12 } },
	Polar = { SnowBank = { 6, 3, 2.5 }, IceFloe = { 6, 5, 12 } },
	Olympus = { FallenColumn = { 6, 3, 2.5 }, Statue = { 6, 5, 12 } },
	GreatWall = { StoneStep = { 6, 3, 2.5 }, Watchtower = { 6, 5, 12 } },
}
for zone, kinds in pairs(DIMS) do
	for name, d in pairs(kinds) do
		local k = GameConfig.Obstacles[zone][name]
		check(zone .. "/" .. name .. " : hitbox inchangee", k.W == d[1] and k.D == d[2] and k.H == d[3])
	end
end
check(
	"amas : hitbox inchangee 2,5",
	TrackChunks.Companion.W == 2.5 and TrackChunks.Companion.D == 2.5 and TrackChunks.Companion.H == 2.5
)
check("tolerance de hitbox inchangee (0,15)", GameConfig.Hitbox.Tolerance == 0.15)

local EPS = 1e-6
local function inBox(o, spec)
	for axis, half in ipairs({ o.W / 2, nil, o.D / 2 }) do
		if half then
			local c = spec.Pos[axis] - (axis == 1 and o.X or o.Z)
			if math.abs(c) + spec.Size[axis] / 2 > half + EPS then
				return false
			end
		end
	end
	return spec.Pos[2] - spec.Size[2] / 2 >= -EPS and spec.Pos[2] + spec.Size[2] / 2 <= o.H + EPS
end
local function footOk(o, spec)
	local m = Look.FootMargin
	return spec.Size[1] <= o.W + 2 * m + EPS
		and spec.Size[3] <= o.D + 2 * m + EPS
		and spec.Pos[2] + spec.Size[2] / 2 <= 0.2
		and spec.Pos[2] - spec.Size[2] / 2 >= 0
end
check("ombre de pied : debord <= 0,5 stud par cote, a plat", Look.FootMargin <= 0.5 and Look.FootH <= 0.1)

-- obstacles reels de toutes les iles (6 graines x 70 segments), amas compris
do
	local allOpen = Access.config(
		GameConfig,
		{ JungleUnlocked = true, UnlockedIslands = { "Jungle", "Glacier", "Polar", "Antique" } }
	)
	local n, rimOk, footInside, styled, sphereStone, companions, perSeg = 0, true, true, true, false, 0, 0
	local zonesSeen = {}
	for seed = 1, 6 do
		local gen = Segments.newGenerator(seed * 101, AnimalConfig.Animals, allOpen)
		for _ = 1, 70 do
			local seg = gen:Next()
			zonesSeen[seg.Zone] = true
			perSeg = math.max(perSeg, #seg.Obstacles)
			for _, o in ipairs(seg.Obstacles) do
				n += 1
				local kind = GameConfig.Obstacles[seg.Zone][o.Kind]
				local look = Look.get(seg.Zone, o.Kind, kind)
				if not (Look.Zones[seg.Zone] and Look.Zones[seg.Zone][o.Kind]) then
					styled = false
				end
				if look.Stone and look.Mesh == "Sphere" then
					sphereStone = true
				end
				if look.Aids then
					local aids = Look.aids(o, look.Mesh == "CylinderX")
					rimOk = rimOk and inBox(o, aids.Rim)
					footInside = footInside and footOk(o, aids.Foot)
				end
				if o.Companion then
					companions += 1
				end
			end
		end
	end
	check("obstacles generes : " .. n .. " (dont " .. companions .. " amas)", n > 500 and companions > 0)
	check("chaque obstacle genere a sa palette d'ile", styled)
	check("liseré toujours DANS la boite de collision", rimOk)
	check("ombre de pied toujours a plat, debord borne", footInside)
	check("aucune pierre en sphere (coins de la boite mortelle visibles)", not sphereStone)
	-- budget serveur : 3 pieces par obstacle (corps + 2 etages reutilises), anneau de 5 segments
	local ring = Segments.ringSize(GameConfig)
	local parts = perSeg * ring * 3
	print("  budget obstacles : " .. perSeg .. " par segment au pire x " .. ring .. " segments x 3 pieces = " .. parts)
	check(
		"pieces d'obstacles par piste au pire : " .. parts .. " (" .. perSeg .. " x " .. ring .. " x 3) <= 600",
		parts <= 600
	)
	-- RenderDiag : aucune aide « geante »
	local biggest = 6 + 2 * Look.FootMargin
	check("RenderDiag : aides loin du seuil GIANT_PART", biggest < RenderDiag.GiantSize / 10)
end

-- 4. Sources ------------------------------------------------------------------------------------------------------------
do
	local track = fs.readFile("src/ServerScriptService/Services/Track.lua")
	local s0 = track:find("local function newObstaclePart", 1, true)
	local s1 = track:find("-- Caisse d'argent", s0, true)
	local body = track:sub(s0, s1)
	local _, nParts = body:gsub('Instance.new%("Part"%)', "")
	check("obstacle : toujours 3 pieces (corps + Tier1 + Tier2), aucune en plus", nParts == 2)
	local _, nNoCollide = body:gsub("CanCollide = false", "")
	local _, nNoQuery = body:gsub("CanQuery = false", "")
	local _, nNoTouch = body:gsub("CanTouch = false", "")
	check(
		"obstacle et aides : CanCollide / CanQuery / CanTouch = false (corps + etages)",
		nNoCollide == 2 and nNoQuery == 2 and nNoTouch == 2
	)
	local a0 = track:find("local function styleAids", 1, true)
	local a1 = track:find("-- Place un animal sauvage", a0, true)
	local style = track:sub(a0, a1)
	check(
		"style : aucune nouvelle instance, aucun Highlight / SelectionBox / Billboard / texte",
		style:find("Instance.new", 1, true) == nil
			and track:find("Highlight", 1, true) == nil
			and track:find("SelectionBox", 1, true) == nil
			and track:find("BillboardGui", 1, true) == nil
			and style:find("CanCollide = true", 1, true) == nil
			and style:find("CanQuery = true", 1, true) == nil
	)
	check(
		"style : palette ObstacleLook + aides + matiere",
		style:find("ObstacleLook.get(o.Zone, o.Kind, kind)", 1, true) ~= nil
			and style:find("ObstacleLook.aids(o, cylinder)", 1, true) ~= nil
			and style:find("part.Material = material(look.Material)", 1, true) ~= nil
			and style:find("tier2.CastShadow = false", 1, true) ~= nil
	)
	check(
		"collision toujours par les donnees (Rules.obstacleHit sur W x D x H), jamais par les pieces",
		fs.readFile("src/ReplicatedStorage/WildRush/Rules.lua"):find("function Rules.obstacleHit", 1, true) ~= nil
	)
	-- fluidite (A) : oiseaux perches supprimes (AmbientFauna) ; l'attribut « Perch » n'a plus de lecteur et n'est plus ecrit
	check(
		"oiseaux perches supprimes : plus d'attribut Perch",
		not fs.isFile("src/StarterPlayer/StarterPlayerScripts/AmbientFauna.lua")
			and track:find('"Perch"', 1, true) == nil
	)
	check("DangerFX toujours absent (regle R9)", not fs.isFile("src/StarterPlayer/StarterPlayerScripts/DangerFX.lua"))
end

for _, line in ipairs(report) do
	print("  " .. line)
end
print(string.format("obstaclelook : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
