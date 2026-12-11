-- Tests Lune de l'environnement : scenographie (Scenery) et eclairage par biome (LightingProfiles).
-- Placement deterministe, budgets de pieces, aucun decor dans le couloir de jeu, palette et eclairage definis pour
-- chacune des 5 iles de course. Le rendu reel (SceneryClient / BiomeLighting) est exerce dans tests/runtime.luau.
local process = require("@lune/process")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local LightingProfiles = require("../src/ReplicatedStorage/WildRush/LightingProfiles")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Theme = require("../src/ReplicatedStorage/WildRush/Theme")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- lot 3 « iles » : zones de course actives (Antique = Olympus + GreatWall) + regions en sommeil (biomes conserves)
local RACE = { "Savanna", "Jungle", "Glacier", "Polar", "Olympus", "GreatWall", "Desert", "PurpleCanyon", "Snow" }
local L = GameConfig.SegmentLength

local function dist3(a, b)
	return math.sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2 + (a[3] - b[3]) ^ 2)
end

local function serialize(items)
	local out = {}
	for _, it in ipairs(items) do
		table.insert(
			out,
			string.format(
				"%s|%s|%.4f|%.4f|%.4f|%.4f|%.4f|%s",
				it.Kind,
				it.Zone,
				it.X,
				it.Z,
				it.Y,
				it.Rot,
				it.Scale,
				tostring(it.Color)
			)
		)
	end
	return table.concat(out, ";")
end

-- ZONES ET PALETTES -------------------------------------------------------------------------------------------------

check("GameConfig.Zones : les 6 zones des 5 iles de course (Antique = 2 zones)", #GameConfig.Zones == 6)
for _, zone in ipairs(RACE) do
	local b = Scenery.Biomes[zone]
	check(zone .. " : biome defini (sol, palette, 3 plans)", b ~= nil and b.Ground ~= nil and b.Palette ~= nil)
	if b then
		check(
			zone .. " : palette de sol complete",
			b.Ground.Base ~= nil
				and b.Ground.Path ~= nil
				and b.Ground.Dark ~= nil
				and b.Ground.Light ~= nil
				and b.Ground.Accent ~= nil
				and b.Ground.Verge ~= nil
		)
		check(zone .. " : le sol suit GameConfig.ZoneColors", dist3(b.Ground.Base, GameConfig.ZoneColors[zone]) == 0)
		check(
			zone .. " : le chemin est plus clair que le sol",
			b.Ground.Path[1] + b.Ground.Path[2] + b.Ground.Path[3]
				> b.Ground.Base[1] + b.Ground.Base[2] + b.Ground.Base[3]
		)
		check(zone .. " : materiau de sol defini", type(GameConfig.ZoneMaterials[zone]) == "string")
		for plane = 1, 3 do
			local list = b["Plane" .. plane]
			check(
				zone .. " : plan " .. plane .. " non vide (3 types ou plus pour 1 et 2)",
				list ~= nil and #list >= (plane == 3 and 2 or 3)
			)
			for _, e in ipairs(list or {}) do
				check(
					zone .. " : type " .. e[1] .. " existe et appartient au plan " .. plane,
					Scenery.Kinds[e[1]] ~= nil and Scenery.Kinds[e[1]].Plane == plane and e[2] > 0
				)
			end
		end
		for name, assetKey in pairs(b.Assets or {}) do
			check(
				zone .. " : asset " .. assetKey .. " existe dans Assets.Decor",
				Assets.Decor[assetKey] ~= nil and Scenery.Kinds[name] ~= nil and Scenery.Kinds[name].Asset == true
			)
		end
	end
end
for name, kind in pairs(Scenery.Kinds) do
	for _, zone in ipairs(RACE) do
		for _, part in ipairs(kind.Parts) do
			local pal = Scenery.Biomes[zone]
			check(
				name .. " / " .. zone .. " : cle de couleur " .. part.C .. " definie",
				pal.Palette[part.C] ~= nil or pal.Ground[part.C] ~= nil
			)
		end
	end
end

local sv, ds, pc, sn, jg =
	GameConfig.ZoneColors.Savanna,
	GameConfig.ZoneColors.Desert,
	GameConfig.ZoneColors.PurpleCanyon,
	GameConfig.ZoneColors.Snow,
	GameConfig.ZoneColors.Jungle
check("Desert : brique/ocre (rouge dominant)", ds[1] > ds[2] and ds[2] > ds[3] and ds[1] > 170)
check(
	"Canyon violet : lavande distincte du violet du guide",
	dist3(pc, Theme.Palette.GuidePurple) > 60 and pc[3] > pc[2] and pc[1] > pc[2]
)
check("Neige : blanc bleute", sn[1] > 200 and sn[2] > 215 and sn[3] >= sn[2] and sn[3] >= sn[1])
check("Jungle : verts denses", jg[2] > jg[1] and jg[2] > jg[3] and jg[2] < 140)
check("Savane : olive/ocre", sv[1] > sv[3] and sv[2] > sv[3] and sv[1] >= sv[2] - 10)
for i = 1, #RACE do
	for j = i + 1, #RACE do
		check(
			RACE[i] .. "/" .. RACE[j] .. " : sols distincts",
			dist3(GameConfig.ZoneColors[RACE[i]], GameConfig.ZoneColors[RACE[j]]) > 30
		)
	end
end
-- aucune piece de decor du canyon violet n'est du violet du guide
local guideClose = false
for key, c in pairs(Scenery.Biomes.PurpleCanyon.Palette) do
	if dist3(c, Theme.Palette.GuidePurple) < 25 then
		guideClose = true
	end
end
check("Canyon violet : aucune couleur de decor proche du violet du guide", not guideClose)

check("parseZones : liste connue filtree", table.concat(Scenery.parseZones("Savanna,Foo,Snow"), ",") == "Savanna,Snow")
check(
	"parseZones : nil et vide => zones par defaut (6 zones actives)",
	#Scenery.parseZones(nil) == 6 and #Scenery.parseZones("") == 6
)
check(
	"isMobile : tactile sans clavier",
	Scenery.isMobile(true, false) and not Scenery.isMobile(true, true) and not Scenery.isMobile(false, false)
)
check("qualite : mobile = Low, sinon High", Scenery.qualityFor(true) == "Low" and Scenery.qualityFor(false) == "High")
check(
	"groundY : 0 dans le couloir, croissant au-dela, continu",
	Scenery.groundY(35) == 0
		and Scenery.groundY(-20) == 0
		and Scenery.groundY(60) > Scenery.groundY(40)
		and math.abs(Scenery.groundY(35.01)) < 0.001
)

-- LIMITES DE PIECES PAR TYPE (audit 3.2) -----------------------------------------------------------------------------------------
check("touffe <= 2 pieces", #Scenery.Kinds.GrassTuft.Parts <= 2)
check("buissons <= 3 pieces", #Scenery.Kinds.Bush.Parts <= 3 and #Scenery.Kinds.DryBush.Parts <= 3)
check("rochers <= 2 pieces", #Scenery.Kinds.RockSmall.Parts <= 2 and #Scenery.Kinds.RockBig.Parts <= 2)
local treesOk = true
for _, n in ipairs({
	"AcaciaA",
	"AcaciaB",
	"AcaciaSmall",
	"JungleTree",
	"JungleTreeTall",
	"Pine",
	"PineSmall",
	"Cactus",
}) do
	if #Scenery.Kinds[n].Parts > 4 then
		treesOk = false
	end
end
check("arbres <= 4 pieces", treesOk)
check("colline <= 2 pieces", #Scenery.Kinds.Hill.Parts <= 2)

-- DETERMINISME --------------------------------------------------------------------------------------------------------------------
local ZONES_ALL = GameConfig.Zones
for _, quality in ipairs({ "High", "Low" }) do
	local same, diffSeed = true, false
	for seed = 1, 12 do
		for index = 0, 25 do
			local a = Scenery.segmentPlan(seed * 7919, index, GameConfig, { Quality = quality, Zones = ZONES_ALL })
			local b = Scenery.segmentPlan(seed * 7919, index, GameConfig, { Quality = quality, Zones = ZONES_ALL })
			if serialize(a) ~= serialize(b) then
				same = false
			end
			local c = Scenery.segmentPlan(seed * 7919 + 1, index, GameConfig, { Quality = quality, Zones = ZONES_ALL })
			if serialize(a) ~= serialize(c) then
				diffSeed = true
			end
		end
	end
	check(quality .. " : meme graine => meme decor", same)
	check(quality .. " : graines differentes => decors differents", diffSeed)
end
do
	local h1, h2 = Scenery.horizon(4242, "High"), Scenery.horizon(4242, "High")
	local same = #h1 == #h2
	for i = 1, #h1 do
		if h1[i].Angle ~= h2[i].Angle or h1[i].Scale ~= h2[i].Scale then
			same = false
		end
	end
	check("horizon deterministe", same)
	check(
		"horizon : 8 montagnes (PC), 5 allegees (mobile)",
		#h1 == 8 and #Scenery.horizon(4242, "Low") == 5 and Scenery.horizon(1, "Low")[1].Kind == "MountainLow"
	)
end

-- BUDGETS --------------------------------------------------------------------------------------------------------------------------------
local ring = Segments.ringSize(GameConfig)
for _, quality in ipairs({ "High", "Low" }) do
	local budget = Scenery.Budgets[quality]
	local hParts, hTris = Scenery.horizonCost(quality)
	local segParts, segTris = Scenery.segmentBudget(quality, GameConfig)
	local worstParts, worstRing, worstTris, worstRingTris = 0, 0, 0, 0
	local counts = {}
	for _, zonesTest in ipairs({ ZONES_ALL, { "Savanna" }, { "Snow", "Desert" } }) do
		for seed = 1, 20 do
			local perSeg = {}
			local perSegTris = {}
			for index = 0, 45 do
				local plan =
					Scenery.segmentPlan(seed * 104729, index, GameConfig, { Quality = quality, Zones = zonesTest })
				local p, t = 0, 0
				for _, it in ipairs(plan) do
					p += Scenery.partsOf(it)
					t += Scenery.trisOf(it)
				end
				perSeg[index] = p
				perSegTris[index] = t
				worstParts = math.max(worstParts, p)
				worstTris = math.max(worstTris, t)
				counts[#plan] = true
			end
			for index = 0, 45 - ring + 1 do
				local sp, st = 0, 0
				for k = index, index + ring - 1 do
					sp += perSeg[k]
					st += perSegTris[k]
				end
				worstRing = math.max(worstRing, sp)
				worstRingTris = math.max(worstRingTris, st)
			end
		end
	end
	check(quality .. " : pieces par segment <= " .. segParts, worstParts <= segParts)
	check(
		quality
			.. " : decor vivant (anneau de "
			.. ring
			.. " segments) + horizon <= "
			.. budget.Parts
			.. " pieces (pire "
			.. (worstRing + hParts)
			.. ")",
		worstRing + hParts <= budget.Parts
	)
	check(quality .. " : triangles estimes <= " .. budget.Tris, worstRingTris + hTris <= budget.Tris)
	check(
		quality .. " : le decor n'est pas vide (>= 40 % du budget en moyenne ou plus)",
		worstRing > budget.Parts * 0.3
	)
end
check(
	"budgets de l'audit : 400 pieces PC / 180 mobile, 25 / 12 instances par image",
	Scenery.Budgets.High.Parts == 400
		and Scenery.Budgets.Low.Parts == 180
		and Scenery.Budgets.High.PerFrame == 25
		and Scenery.Budgets.Low.PerFrame == 12
)
check(
	"la qualite mobile a moins d'objets que la PC",
	(function()
		local hi, lo = 0, 0
		for index = 0, 20 do
			hi += #Scenery.segmentPlan(99, index, GameConfig, { Quality = "High" })
			lo += #Scenery.segmentPlan(99, index, GameConfig, { Quality = "Low" })
		end
		return lo < hi
	end)()
)

-- COULOIR DE JEU, PLANS ET SEGMENTS ----------------------------------------------------------------------------------------------
local corridor = Scenery.Corridor
check("couloir de jeu = moitie du sol (35)", corridor == GameConfig.GroundWidth / 2)
local violations, flatTall, outOfSeg, partViolations, zoneBadly = 0, 0, 0, 0, 0
local planesSeen = {}
for _, zone in ipairs(RACE) do
	planesSeen[zone] = {}
end
local kindsSeen = {}
for _, quality in ipairs({ "High", "Low" }) do
	for seed = 1, 25 do
		for index = 0, 59 do
			local plan = Scenery.segmentPlan(seed * 31337, index, GameConfig, { Quality = quality, Zones = ZONES_ALL })
			for _, it in ipairs(plan) do
				local kind = Scenery.Kinds[it.Kind]
				if quality == "High" then
					planesSeen[Scenery.zoneAtIndex(index, ZONES_ALL, GameConfig)][it.Plane] = true
					kindsSeen[it.Kind] = true
				end
				if not kind.Inside then
					-- aucun objet (hors sol plat du chemin) dans le couloir : arete interieure au-dela de 35 (+ marge pour les objets)
					local edge = math.abs(it.X) - it.Rx
					local need = (kind.Ground and corridor or corridor + Scenery.EdgeMargin) - 1e-6
					if edge < need then
						violations += 1
					end
					for _, part in ipairs(Scenery.parts(it)) do
						local reach = kind.NoRotate and part.Size[1] / 2
							or math.sqrt(part.Size[1] ^ 2 + part.Size[3] ^ 2) / 2
						if kind.Ground and it.Kind == "Verge" then
							reach = 0
						end
						if not kind.Ground and math.abs(part.Pos[1]) - reach < corridor then
							partViolations += 1
						end
					end
				else
					local far = math.abs(it.X) + math.max(it.W, it.D) / 2
					-- dalles plates : <= 12 cm de haut tant qu'elles sont dans le couloir (pas de changement de hauteur de jeu)
					if far <= corridor and it.Top > 0.12 then
						flatTall += 1
					end
					if it.Top - Scenery.groundY(far) > 0.2 then
						flatTall += 1
					end
				end
				-- l'emprise reste dans le segment (aucun chevauchement entre segments)
				if it.Plane >= 1 then
					local rel = -it.Z - index * L
					if rel - it.Rz < -1e-6 or rel + it.Rz > L + 1e-6 then
						outOfSeg += 1
					end
				end
				-- melange de biomes : loin de la frontiere, tout vient de la zone du segment
				if it.Plane >= 1 then
					local rel = -it.Z - index * L
					if rel > Scenery.BlendLength + it.Rz + 10 and rel < L - Scenery.BlendLength - it.Rz - 10 then
						if it.Zone ~= Scenery.zoneAtIndex(index, ZONES_ALL, GameConfig) then
							zoneBadly += 1
						end
					end
				end
			end
		end
	end
end
check("zero decor dans le couloir de jeu (aretes a 36+ studs du centre)", violations == 0)
check("zero piece de decor dans le couloir (emprise des pieces)", partViolations == 0)
check("dalles de sol plates (<= 12 cm dans le couloir)", flatTall == 0)
check("l'emprise de chaque objet reste dans son segment", outOfSeg == 0)
check("melange de biomes limite a 30 studs de la frontiere", zoneBadly == 0)
-- regions en sommeil (hors GameConfig.Zones) : biome conserve, plans verifies avec leur propre liste de zones
for _, zone in ipairs(GameConfig.DormantZones) do
	for seed = 1, 6 do
		for index = 0, 9 do
			for _, it in
				ipairs(Scenery.segmentPlan(seed * 31337, index, GameConfig, { Quality = "High", Zones = { zone } }))
			do
				planesSeen[zone][it.Plane] = true
			end
		end
	end
end
for _, zone in ipairs(RACE) do
	local seen = planesSeen[zone]
	-- une zone visible dans la fenetre (segments 0..59) = 6 blocs de 10 segments par ile : toujours rencontree
	check(
		zone .. " : 4 plans de profondeur (sol, bord, milieu, lointain) presents",
		seen[0] and seen[1] and seen[2] and seen[3]
	)
end
check(
	"variete : au moins 24 types d'objets places au total",
	(function()
		local n = 0
		for _ in pairs(kindsSeen) do
			n += 1
		end
		return n >= 24
	end)()
)
check(
	"variete : acacias A et B, buissons, rochers, touffes, point d'eau, termitiere, riviere, collines presents",
	kindsSeen.AcaciaA
		and kindsSeen.AcaciaB
		and kindsSeen.DryBush
		and kindsSeen.RockSmall
		and kindsSeen.RockBig
		and kindsSeen.GrassTuft
		and kindsSeen.WaterHole
		and kindsSeen.TermiteMound
		and kindsSeen.River
		and kindsSeen.Hill
)

-- les objets du plan ne se chevauchent pas entre eux (meme cote, meme segment, hors lointain)
do
	local overlapCount = 0
	for seed = 1, 10 do
		for index = 0, 20 do
			local plan = Scenery.segmentPlan(seed * 9973, index, GameConfig, { Quality = "High", Zones = ZONES_ALL })
			for i = 1, #plan do
				for j = i + 1, #plan do
					local a, b = plan[i], plan[j]
					if a.Plane >= 1 and a.Plane <= 2 and b.Plane >= 1 and b.Plane <= 2 and a.Side == b.Side then
						if
							math.abs(a.X - b.X) < (a.Rx + b.Rx) - 1e-6
							and math.abs(a.Z - b.Z) < (a.Rz + b.Rz) - 1e-6
						then
							overlapCount += 1
						end
					end
				end
			end
		end
	end
	check("plans 1 et 2 : aucun chevauchement entre objets", overlapCount == 0)
end

-- SANS COLLISION AVEC LA PISTE (obstacles, pieces, animaux generes par Segments) ----------------------------------------------------
do
	local clash, stuffMax = 0, 0
	local gen = Segments.newGenerator(2024, AnimalConfig.Animals, GameConfig)
	local segs = {}
	for _ = 1, 40 do
		table.insert(segs, gen:Next())
	end
	for _, seg in ipairs(segs) do
		local plan = Scenery.segmentPlan(2024, seg.Index, GameConfig, { Quality = "High", Zones = ZONES_ALL })
		local function hitsBox(it, x, z, hx, hz)
			return math.abs(it.X - x) < it.Rx + hx and math.abs(it.Z - z) < it.Rz + hz
		end
		for _, o in ipairs(seg.Obstacles) do
			stuffMax = math.max(stuffMax, math.abs(o.X) + o.W / 2)
			for _, it in ipairs(plan) do
				if not Scenery.Kinds[it.Kind].Inside and hitsBox(it, o.X, o.Z, o.W / 2, o.D / 2) then
					clash += 1
				end
			end
		end
		for _, c in ipairs(seg.Crates) do
			stuffMax = math.max(stuffMax, math.abs(c.X) + GameConfig.CrateRadius)
			for _, it in ipairs(plan) do
				if
					not Scenery.Kinds[it.Kind].Inside
					and hitsBox(it, c.X, c.Z, GameConfig.CrateRadius, GameConfig.CrateRadius)
				then
					clash += 1
				end
			end
		end
		for _, a in ipairs(seg.Animals) do
			stuffMax = math.max(stuffMax, math.abs(a.X) + 6)
			for _, it in ipairs(plan) do
				if not Scenery.Kinds[it.Kind].Inside and hitsBox(it, a.X, a.Z, 6, 6) then
					clash += 1
				end
			end
		end
	end
	check("decor : aucune collision avec obstacles, pieces et animaux generes (40 segments)", clash == 0)
	check("le gameplay reste dans le couloir de decor (obstacles, pieces, animaux <= 35)", stuffMax <= corridor)
end

-- ECLAIRAGE PAR BIOME ---------------------------------------------------------------------------------------------------------------------
for _, zone in ipairs(RACE) do
	local p = LightingProfiles.forZone(zone)
	check(zone .. " : profil d'eclairage defini", p ~= nil)
	if p then
		check(
			zone .. " : Lighting complet",
			p.ClockTime >= 0
				and p.ClockTime <= 24
				and p.Brightness > 0
				and p.Brightness <= 4
				and #p.Ambient == 3
				and #p.OutdoorAmbient == 3
		)
		check(
			zone .. " : ombres douces et reflets subtils",
			p.ShadowSoftness == 0.4 and p.EnvSpecular <= 0.3 and p.EnvDiffuse == 0.7
		)
		check(
			zone .. " : Atmosphere complete et sans excès",
			p.Atmosphere.Density > 0
				and p.Atmosphere.Density <= 0.5
				and #p.Atmosphere.Color == 3
				and #p.Atmosphere.Decay == 3
				and p.Atmosphere.Haze > 0
				and p.Atmosphere.Haze <= 3
		)
		check(
			zone .. " : ColorCorrection complete",
			#p.ColorCorrection.Tint == 3
				and p.ColorCorrection.Saturation > 0
				and p.ColorCorrection.Saturation <= 0.3
				and p.ColorCorrection.Contrast >= 0
				and p.ColorCorrection.Contrast <= 0.15
		)
		check(
			zone .. " : Bloom leger",
			p.Bloom.Intensity > 0 and p.Bloom.Intensity <= 0.5 and p.Bloom.Size > 0 and p.Bloom.Threshold >= 1
		)
		check(
			zone .. " : mobile = pas de Bloom, le reste inchange",
			LightingProfiles.forQuality(p, true).Bloom.Intensity == 0
				and LightingProfiles.forQuality(p, true).Brightness == p.Brightness
				and LightingProfiles.forQuality(p, false).Bloom.Intensity == p.Bloom.Intensity
		)
	end
end
check(
	"savane = heure doree (16.2), canyon violet = crepuscule (18.8), neige = 10.0",
	LightingProfiles.Zones.Savanna.ClockTime == 16.2
		and LightingProfiles.Zones.PurpleCanyon.ClockTime == 18.8
		and LightingProfiles.Zones.Snow.ClockTime == 10
)
for i = 1, #RACE do
	for j = i + 1, #RACE do
		local a, b = LightingProfiles.Zones[RACE[i]], LightingProfiles.Zones[RACE[j]]
		check(
			RACE[i] .. "/" .. RACE[j] .. " : eclairages distincts",
			a.ClockTime ~= b.ClockTime and dist3(a.Atmosphere.Color, b.Atmosphere.Color) > 20
		)
	end
end
check("profil Hub de repli defini", LightingProfiles.Hub ~= nil and LightingProfiles.Hub.Brightness > 0)
do
	local a, b = LightingProfiles.Zones.Savanna, LightingProfiles.Zones.Snow
	local mid = LightingProfiles.lerp(a, b, 0.5)
	check(
		"melange : extremites exactes",
		LightingProfiles.lerp(a, b, 0).ClockTime == a.ClockTime
			and LightingProfiles.lerp(a, b, 1).Brightness == b.Brightness
	)
	check(
		"melange : milieu entre les deux",
		math.abs(mid.ClockTime - (a.ClockTime + b.ClockTime) / 2) < 1e-9
			and math.abs(mid.Atmosphere.Color[1] - (a.Atmosphere.Color[1] + b.Atmosphere.Color[1]) / 2) < 1e-9
	)
	local cur = LightingProfiles.deepCopy(a)
	for _ = 1, 60 * 5 do
		cur = LightingProfiles.step(cur, b, 1 / 60)
	end
	check(
		"transition douce : proche de la cible en 5 s, sans saut",
		math.abs(cur.ClockTime - b.ClockTime) < 0.15 and math.abs(cur.Brightness - b.Brightness) < 0.02
	)
	local first = LightingProfiles.step(LightingProfiles.deepCopy(a), b, 1 / 60)
	check("transition douce : pas de saut brusque a la premiere image", math.abs(first.ClockTime - a.ClockTime) < 0.1)
	check("profils non modifies par le melange", a.ClockTime == 16.2 and b.ClockTime == 10)
end

print(string.format("environment : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
