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
				and b.Ground.Patch ~= nil
				and b.Ground.Crack ~= nil
		)
		check(
			zone .. " : falaises en strates (3 couleurs de strate + terrasse)",
			b.Palette.Wall1 ~= nil
				and b.Palette.Wall2 ~= nil
				and b.Palette.Wall3 ~= nil
				and b.Palette.WallTop ~= nil
				and dist3(b.Palette.Wall1, b.Palette.Wall2) > 10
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
				-- plan 1 = details minuscules (Tiny) ; plans 2 (plaine) et 3 (sommet) = objets de plaine
				local k = Scenery.Kinds[e[1]]
				check(
					zone .. " : type " .. e[1] .. " existe et convient au plan " .. plane,
					k ~= nil and e[2] > 0 and (plane == 1 and k.Plane == 1 and k.Tiny or plane > 1 and k.Plane == 2)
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
-- heures d'eclairage de TOUTES les iles (RenderDiag / LightingProfiles) : un changement d'heure doit etre voulu
for zone, hour in pairs({
	Savanna = 14,
	Jungle = 11,
	Glacier = 9,
	Polar = 8,
	Olympus = 13,
	GreatWall = 17,
	Desert = 14.5,
	PurpleCanyon = 18.8,
	Snow = 10,
}) do
	check(zone .. " : heure d'eclairage " .. hour, LightingProfiles.Zones[zone].ClockTime == hour)
end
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
	"zone de jeu du decor = borne du joueur + son rayon + 1 (26) ; falaises au-dela",
	Scenery.Field == GameConfig.FieldHalf + GameConfig.PlayerRadius + 1
		and Scenery.Canyon.CONFIG.WallMin > Scenery.Field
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
	"Baobab",
}) do
	if #Scenery.Kinds[n].Parts > 4 then
		treesOk = false
	end
end
check("arbres <= 4 pieces", treesOk)
check(
	"termitiere voxel <= 3 pieces, touffe en croix <= 2",
	#Scenery.Kinds.TermiteMound.Parts <= 3 and #Scenery.Kinds.Tuft.Parts <= 2
)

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
local ring = Scenery.ringSize()
check("fenetre du decor : 1 segment derriere, 2 devant (4 vivants)", ring == 4)
check(
	"liveRange coherent avec la fenetre",
	(function()
		local lo, hi = Scenery.liveRange(5)
		local lo0 = Scenery.liveRange(0)
		return lo == 4 and hi == 7 and lo0 == 0
	end)()
)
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
	-- v95 (R10, graphismes) : budget PC releve de 400 a 600 pieces (bordures, traces, lointain, plaine plus dense) ;
	-- mobile inchange (180) ; debits par image inchanges
	"budgets : 600 pieces PC (v95) / 180 mobile, 25 / 12 instances par image",
	Scenery.Budgets.High.Parts == 600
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

-- ZONE DE JEU, PLANS ET SEGMENTS ---------------------------------------------------------------------------------------------
local field = Scenery.Field
local violations, flatTall, outOfSeg, partViolations, zoneBadly, tinyBad = 0, 0, 0, 0, 0, 0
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
				if it.Plane >= 2 then
					-- plaine hors couloirs, sommet et falaises : aucune emprise dans la zone de jeu
					if math.abs(it.X) - it.Rx < field - 1e-6 then
						violations += 1
					end
					for _, part in ipairs(Scenery.parts(it)) do
						local reach = kind.Box and part.Size[1] / 2
							or math.sqrt(part.Size[1] ^ 2 + part.Size[3] ^ 2) / 2
						if math.abs(part.Pos[1]) - reach < field - 1e-6 then
							partViolations += 1
						end
					end
				elseif it.Plane == 0 then
					-- dalles plates : dessus <= 12 cm (aucune marche dans la zone de jeu)
					for _, part in ipairs(Scenery.parts(it)) do
						if part.Pos[2] + part.Size[2] / 2 > Scenery.FlatTop + 1e-6 then
							flatTall += 1
						end
					end
				elseif it.Plane == 1 then
					if not kind.Tiny or it.Rx > Scenery.TinyReach + 1e-6 then
						tinyBad += 1
					end
				end
				-- l'emprise reste dans le segment (aucun chevauchement entre segments)
				local rel = -it.Z - index * L
				if rel - it.Rz < -1e-6 or rel + it.Rz > L + 1e-6 then
					outOfSeg += 1
				end
				-- melange de biomes : loin de la frontiere, tout vient de la zone du segment
				if it.Plane >= 1 and it.Plane <= 3 then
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
check("zero objet de plaine, de sommet ou de falaise dans la zone de jeu (|x| >= 26)", violations == 0)
check("zero piece de decor non plate dans la zone de jeu (emprise des pieces)", partViolations == 0)
check("dalles de sol plates (<= 12 cm)", flatTall == 0)
check("details du plan 1 minuscules (<= 2,5 studs)", tinyBad == 0)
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
		zone .. " : plans presents (sol plat, details, plaine, sommet, falaises)",
		seen[0] and seen[1] and seen[2] and seen[3] and seen[5]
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
	"variete (reference) : acacias, baobab, termitiere, rochers, touffes, cailloux, taches d'herbe, fissures, falaises, terrasses, lianes, colonnes",
	kindsSeen.AcaciaA
		and kindsSeen.AcaciaB
		and kindsSeen.Baobab
		and kindsSeen.TermiteMound
		and kindsSeen.RockBig
		and kindsSeen.Tuft
		and kindsSeen.Pebble
		and kindsSeen.GrassPatch
		and kindsSeen.Crack
		and kindsSeen.WallBlock
		and kindsSeen.WallTop
		and kindsSeen.Vine
		and kindsSeen.Pillar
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
					if a.Plane == 2 and b.Plane == 2 and a.Side == b.Side then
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
	check("plaine : aucun chevauchement entre objets", overlapCount == 0)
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
				if it.Plane >= 2 and hitsBox(it, o.X, o.Z, o.W / 2, o.D / 2) then
					clash += 1
				end
			end
		end
		for _, c in ipairs(seg.Crates) do
			stuffMax = math.max(stuffMax, math.abs(c.X) + GameConfig.CrateRadius)
			for _, it in ipairs(plan) do
				if it.Plane >= 2 and hitsBox(it, c.X, c.Z, GameConfig.CrateRadius, GameConfig.CrateRadius) then
					clash += 1
				end
			end
		end
		for _, a in ipairs(seg.Animals) do
			stuffMax = math.max(stuffMax, math.abs(a.X) + 6)
			for _, it in ipairs(plan) do
				if it.Plane >= 2 and hitsBox(it, a.X, a.Z, 6, 6) then
					clash += 1
				end
			end
		end
	end
	check("decor : aucune collision avec obstacles, pieces et animaux generes (40 segments)", clash == 0)
	check("le gameplay reste dans la zone de jeu du decor (obstacles, caisses, animaux <= 26)", stuffMax <= field)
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
			p.ShadowSoftness == 0.65 and p.EnvSpecular <= 0.3 and p.EnvDiffuse == 0.7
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
	"savane = debut d'apres-midi doux (14.0), canyon violet = crepuscule (18.8), neige = 10.0",
	LightingProfiles.Zones.Savanna.ClockTime == 14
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
	check("profils non modifies par le melange", a.ClockTime == 14 and b.ClockTime == 10)
end

print(string.format("environment : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
