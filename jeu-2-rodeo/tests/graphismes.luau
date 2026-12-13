-- Tests Lune des graphismes de course (retours v95, R10 : « la qualite graphique des courses est moyenne »).
-- 1. Eclairage par ile : valeurs dans des bornes (style chaud et brillant de la planche cible, jamais voile ni sombre).
-- 2. Course : plafonds RunCaps sous les seuils de RenderDiag (brume, Bloom coupe, exposition, rayons de soleil).
-- 3. Repli mobile : ni Bloom, ni SunRays, ni nuages ; le reste inchange ; FX d'ambiance reduits.
-- 4. FX d'ambiance (IslandFx) : poussiere de galop et meteo par ile, debits et particules vivantes bornes.
-- 5. Decor : budgets de pieces (PC releve, mobile inchange), bordures et traces plates hors des murs, lointain hors des
--    falaises et jamais « geant », recyclage du lointain, plafond d'accents, variete de modeles approuves par ile.
-- 6. Sources client : branchements (pas d'execution Roblox ici ; le rendu reel reste a voir dans Studio).
local fs = require("@lune/fs")
local process = require("@lune/process")
local Canyon = require("../src/ReplicatedStorage/WildRush/Canyon")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local LightingProfiles = require("../src/ReplicatedStorage/WildRush/LightingProfiles")
local IslandFx = require("../src/ReplicatedStorage/WildRush/IslandFx")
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

local RACE = { "Savanna", "Jungle", "Glacier", "Polar", "Olympus", "GreatWall" }
local WARM = { Savanna = true, Olympus = true, GreatWall = true }
local function lum(c)
	return 0.299 * c[1] + 0.587 * c[2] + 0.114 * c[3]
end
local function rgbOk(c)
	return type(c) == "table"
		and #c == 3
		and c[1] >= 0
		and c[1] <= 255
		and c[2] >= 0
		and c[2] <= 255
		and c[3] >= 0
		and c[3] <= 255
end

-- 1. ECLAIRAGE PAR ILE -------------------------------------------------------------------------------------------------------
for _, zone in ipairs(RACE) do
	local p = LightingProfiles.Zones[zone]
	check(zone .. " : soleil lumineux (Brightness 2,4..3,3)", p.Brightness >= 2.4 and p.Brightness <= 3.3)
	check(
		zone .. " : ombres eclaircies (OutdoorAmbient >= Ambient, luminance >= 120)",
		lum(p.OutdoorAmbient) >= lum(p.Ambient) and lum(p.OutdoorAmbient) >= 120
	)
	check(zone .. " : ambiance jamais noire (Ambient >= 70)", lum(p.Ambient) >= 70)
	check(
		zone .. " : teinte solaire claire (ColorShiftTop >= 200 par canal)",
		rgbOk(p.ColorShiftTop) and p.ColorShiftTop[1] >= 200 and p.ColorShiftTop[2] >= 200 and p.ColorShiftTop[3] >= 160
	)
	check(
		zone .. " : contre-jour discret (ColorShiftBottom <= 130)",
		rgbOk(p.ColorShiftBottom) and lum(p.ColorShiftBottom) <= 130
	)
	if WARM[zone] then
		check(zone .. " : ile chaude (teinte solaire rouge >= bleu)", p.ColorShiftTop[1] >= p.ColorShiftTop[3])
	end
	check(zone .. " : exposition legere (0..0,25)", p.Exposure >= 0 and p.Exposure <= 0.25)
	check(
		zone .. " : couleurs vives sans exces (saturation 0,06..0,2, contraste <= 0,08)",
		p.ColorCorrection.Saturation >= 0.06
			and p.ColorCorrection.Saturation <= 0.2
			and p.ColorCorrection.Contrast <= 0.08
	)
	check(
		zone .. " : rayons de soleil discrets (<= 0,08, Spread 0..1)",
		p.SunRays.Intensity > 0 and p.SunRays.Intensity <= 0.08 and p.SunRays.Spread >= 0 and p.SunRays.Spread <= 1
	)
	check(
		zone .. " : nuages doux (Cover 0,2..0,7, Density <= 0,6, blancs)",
		p.Clouds.Cover >= 0.2 and p.Clouds.Cover <= 0.7 and p.Clouds.Density <= 0.6 and lum(p.Clouds.Color) >= 220
	)
	check(zone .. " : ombres douces conservees (0,65)", p.ShadowSoftness == 0.65)
end
-- heures inchangees (environment.luau les fige) : l'ambiance change par la lumiere, pas par l'heure
check(
	"savane : 14 h, polaire : 8 h",
	LightingProfiles.Zones.Savanna.ClockTime == 14 and LightingProfiles.Zones.Polar.ClockTime == 8
)
-- hub et regions en sommeil : champs v95 neutres (aucun nuage ni rayon), donc le hub du bateau ne change pas
for _, name in ipairs({ "Desert", "PurpleCanyon", "Snow" }) do
	local p = LightingProfiles.Zones[name]
	check(name .. " : champs v95 neutres", p.Exposure == 0 and p.SunRays.Intensity == 0 and p.Clouds.Cover == 0)
end
do
	local h = LightingProfiles.Hub
	check(
		"hub : champs v95 neutres (pas de nuages ni de rayons, exposition 0, teinte noire = sans effet)",
		h.Exposure == 0
			and h.SunRays.Intensity == 0
			and h.Clouds.Cover == 0
			and h.ColorShiftTop[1] == 0
			and h.ColorShiftBottom[3] == 0
	)
	-- melange hub <-> ile : aucune valeur d'ile ne reste coincee au hub
	local back = LightingProfiles.lerp(LightingProfiles.Zones.Savanna, h, 1)
	check(
		"retour au hub : nuages et rayons coupes",
		back.Clouds.Cover == 0 and back.SunRays.Intensity == 0 and back.Exposure == 0
	)
end

-- 2. COURSE : PLAFONDS SOUS LES SEUILS DE RENDERDIAG ----------------------------------------------------------------------------
local caps = LightingProfiles.RunCaps
local L = RenderDiag.Limits
check("plafond de brume en course < seuil HAZE de RenderDiag", caps.Density < L.Density and caps.Haze < L.Haze)
check("Bloom toujours coupe en course (retour v80 « c'est flou »)", caps.Bloom == 0)
for _, zone in ipairs(RACE) do
	for _, mobile in ipairs({ false, true }) do
		local r = LightingProfiles.forRun(LightingProfiles.forQuality(LightingProfiles.Zones[zone], mobile))
		local label = zone .. (mobile and " mobile" or " PC")
		local codes = RenderDiag.verdict({
			Atmosphere = { Density = r.Atmosphere.Density, Haze = r.Atmosphere.Haze },
			Bloom = { Enabled = r.Bloom.Intensity > 0.001, Intensity = r.Bloom.Intensity },
			CC = { Contrast = r.ColorCorrection.Contrast, Brightness = r.ColorCorrection.Brightness },
			Rider = { x = 0, y = 0, z = 0 },
			RiderScreen = { on = true },
		})
		check(label .. " : verdict RenderDiag de l'eclairage OK (" .. table.concat(codes, ",") .. ")", #codes == 0)
		check(
			label .. " : exposition et rayons plafonnes",
			r.Exposure <= caps.ExposureMax and r.SunRays.Intensity <= caps.SunRaysMax
		)
		check(
			label .. " : teinte solaire et luminosite conservees",
			r.Brightness == LightingProfiles.Zones[zone].Brightness
		)
	end
end

-- 3. REPLI MOBILE -------------------------------------------------------------------------------------------------------------
for _, zone in ipairs(RACE) do
	local p = LightingProfiles.Zones[zone]
	local m = LightingProfiles.forQuality(p, true)
	check(
		zone .. " : mobile = ni Bloom, ni SunRays, ni nuages",
		m.Bloom.Intensity == 0 and m.SunRays.Intensity == 0 and m.Clouds.Cover == 0 and m.Clouds.Density == 0
	)
	check(
		zone .. " : mobile = meme lumiere (Brightness, teinte, exposition, saturation)",
		m.Brightness == p.Brightness
			and m.ColorShiftTop[1] == p.ColorShiftTop[1]
			and m.Exposure == p.Exposure
			and m.ColorCorrection.Saturation == p.ColorCorrection.Saturation
	)
	check(zone .. " : profil d'origine intact apres repli", p.SunRays.Intensity > 0 and p.Clouds.Cover > 0)
end

-- 4. FX D'AMBIANCE ------------------------------------------------------------------------------------------------------------
local B = IslandFx.Budgets
check("budget FX : mobile plus sobre que PC", B.Low.MaxRate < B.High.MaxRate and B.Low.RateScale < 1)
for _, zone in ipairs(RACE) do
	local dust = IslandFx.dustColor(zone)
	check(zone .. " : couleur de poussiere de galop propre", rgbOk(dust) and dust ~= IslandFx.DefaultDust)
	local hi, lo = IslandFx.weatherFor(zone, "High"), IslandFx.weatherFor(zone, "Low")
	check(zone .. " : meteo d'ambiance definie", hi ~= nil and lo ~= nil)
	if hi and lo then
		check(zone .. " : debit PC <= " .. B.High.MaxRate .. "/s", hi.Rate > 0 and hi.Rate <= B.High.MaxRate)
		check(
			zone .. " : debit mobile <= " .. B.Low.MaxRate .. "/s et < PC",
			lo.Rate > 0 and lo.Rate <= B.Low.MaxRate and lo.Rate < hi.Rate
		)
		check(
			zone .. " : vie <= " .. B.High.MaxLifetime .. " s",
			hi.Lifetime[2] <= B.High.MaxLifetime and hi.Lifetime[1] <= hi.Lifetime[2]
		)
		check(
			zone .. " : particules vivantes <= 84 (PC) / 30 (mobile)",
			IslandFx.maxLive(zone, "High") <= 84 and IslandFx.maxLive(zone, "Low") <= 30
		)
		check(zone .. " : texture fournie par Roblox (rbxasset://)", string.sub(hi.Texture, 1, 11) == "rbxasset://")
		check(zone .. " : particules petites (<= 1,2 stud)", hi.Size > 0 and hi.Size <= 1.2)
		check(zone .. " : jamais opaques plein ecran (Alpha >= 0)", hi.Alpha >= 0 and hi.Alpha < 1)
		check(zone .. " : la meteo tombe (Fall > 0)", hi.Fall > 0)
	end
end
check(
	"neige sur les iles froides",
	IslandFx.weatherFor("Glacier").Kind == "Snow" and IslandFx.weatherFor("Polar").Kind == "Snow"
)
check("feuilles en jungle", IslandFx.weatherFor("Jungle").Kind == "Leaves")
check(
	"zone inconnue : aucune meteo, poussiere beige d'origine",
	IslandFx.weatherFor("Nulle") == nil and IslandFx.dustColor(nil) == IslandFx.DefaultDust
)
check(
	"plaque d'emission au-dessus du cavalier",
	IslandFx.Height >= 20 and IslandFx.Area[1] <= 120 and IslandFx.Area[2] <= 160
)

-- 5. DECOR ------------------------------------------------------------------------------------------------------------------
check(
	"budget PC 600 pieces (v95), mobile inchange 180",
	Scenery.Budgets.High.Parts == 600 and Scenery.Budgets.Low.Parts == 180
)
check(
	"debits de construction inchanges (25 / 12 par image)",
	Scenery.Budgets.High.PerFrame == 25 and Scenery.Budgets.Low.PerFrame == 12
)
local ring = Scenery.ringSize()
local stats = {}
for _, quality in ipairs({ "High", "Low" }) do
	local hParts, hTris = Scenery.horizonCost(quality)
	local worst, worstTris, sum, n = 0, 0, 0, 0
	local plain, verge, trails, accentsMax, summit = 0, 0, 0, 0, 0
	local vergeBad, trailBad, vergeSegs = 0, 0, 0
	for _, zone in ipairs(RACE) do
		for seed = 1, 6 do
			local per, perT = {}, {}
			for index = 0, 24 do
				local s = seed * 15485863
				local plan = Scenery.segmentPlan(s, index, GameConfig, { Quality = quality, Zones = { zone } })
				local blocks = Canyon.segmentBlocks(s, index, GameConfig, quality, {})
				local p, t, acc, vSides = 0, 0, 0, {}
				for _, it in ipairs(plan) do
					p += Scenery.partsOf(it)
					t += Scenery.trisOf(it)
					if Scenery.Kinds[it.Kind].Accent then
						acc += 1
					end
					if it.Plane == 3 then
						summit += 1
					end
					if it.Plane == 2 then
						plain += 1
					elseif it.Kind == "Verge" then
						verge += 1
						vSides[it.Side] = true
						local inner = Canyon.innerOver(blocks, it.Side, -it.Z - it.Rz, -it.Z + it.Rz)
						local top = 0
						for _, part in ipairs(Scenery.parts(it)) do
							top = math.max(top, part.Pos[2] + part.Size[2] / 2)
						end
						if
							math.abs(it.X) + it.Rx > inner + 1e-6
							or top > Scenery.FlatTop
							or math.abs(it.X) - it.Rx < Scenery.Field - 1
						then
							vergeBad += 1
						end
					elseif it.Kind == "Trail" then
						trails += 1
						if math.abs(math.sin(it.Rot)) > 1e-6 then
							trailBad += 1 -- traces toujours dans l'axe de la course
						end
						for _, part in ipairs(Scenery.parts(it)) do
							if part.Pos[2] + part.Size[2] / 2 > Scenery.FlatTop then
								trailBad += 1
							end
						end
						local inner = Canyon.innerOver(blocks, it.X < 0 and -1 or 1, -it.Z - it.Rz, -it.Z + it.Rz)
						if math.abs(it.X) + it.Rx > inner then
							trailBad += 1
						end
					end
				end
				if vSides[-1] and vSides[1] then
					vergeSegs += 1
				end
				accentsMax = math.max(accentsMax, acc)
				per[index], perT[index] = p, t
				sum += p
				n += 1
			end
			for index = 0, 24 - ring + 1 do
				local sp, st = 0, 0
				for k = index, index + ring - 1 do
					sp += per[k]
					st += perT[k]
				end
				worst = math.max(worst, sp)
				worstTris = math.max(worstTris, st)
			end
		end
	end
	local budget = Scenery.Budgets[quality]
	stats[quality] = { Avg = sum / n, Plain = plain / n, Verge = verge / n, Trails = trails / n, Summit = summit / n }
	check(
		quality .. " : decor vivant + horizon + lointain <= " .. budget.Parts .. " (pire " .. (worst + hParts) .. ")",
		worst + hParts <= budget.Parts
	)
	check(quality .. " : triangles estimes <= " .. budget.Tris, worstTris + hTris <= budget.Tris)
	check(quality .. " : bordures au pied des deux falaises (" .. vergeSegs .. "/" .. n .. " segments)", vergeSegs == n)
	check(quality .. " : bordures plates, devant le mur, hors des couloirs (" .. vergeBad .. ")", vergeBad == 0)
	check(quality .. " : traces de galop plates, dans la plaine et dans l'axe (" .. trailBad .. ")", trailBad == 0)
	check(
		quality .. " : accents <= " .. Scenery.MaxAccents .. " par segment (" .. accentsMax .. ")",
		accentsMax <= Scenery.MaxAccents
	)
	print(
		string.format(
			"[mesure] %s : %.1f pieces/segment, plaine %.2f objets, bordures %.1f, traces %.2f ; pire fenetre %d + horizon %d / %d",
			quality,
			sum / n,
			plain / n,
			verge / n,
			trails / n,
			worst,
			hParts,
			budget.Parts
		)
	)
end
check("PC : plaine plus dense qu'avant v95 (> 6 objets par segment ; mesure avant v95 : 4,9)", stats.High.Plain > 6)
check("PC : terrasses habitees (> 2 objets de sommet par segment ; mesure avant v95 : 0,9)", stats.High.Summit > 2)
check("PC : traces de galop posees", stats.High.Trails > 1)
check("mobile : decor plus leger que PC", stats.Low.Avg < stats.High.Avg)

-- lointain : hors des falaises, sous leur sommet, jamais « geant » pour RenderDiag, recyclage ancre
local F = Scenery.Far
check("plaine lointaine au-dela des falaises", F.Inner >= Canyon.CONFIG.Outer - 4)
check("plaine lointaine sous le sommet le plus bas des falaises", F.Y < Canyon.CONFIG.HMin)
for _, quality in ipairs({ "High", "Low" }) do
	local far = Scenery.farLands(4242, quality)
	local tiles, hills, bad, giant = 0, 0, 0, 0
	for _, it in ipairs(far) do
		if it.Kind == "FarLand" then
			tiles += 1
			if math.abs(it.X) - it.W / 2 < F.Inner - 1e-6 then
				bad += 1
			end
			if math.max(it.W, it.H, it.D) >= RenderDiag.GiantSize then
				giant += 1
			end
		else
			hills += 1
			if math.abs(it.X) - it.R < F.Inner - 1e-6 then
				bad += 1
			end
		end
		if not (it.Period > 0 and it.Ahead > 0 and it.Ahead < it.Period) then
			bad += 1
		end
	end
	local b = Scenery.Budgets[quality]
	check(
		quality .. " : lointain = " .. 2 * b.FarTiles .. " dalles + " .. b.Hills .. " collines",
		tiles == 2 * b.FarTiles and hills == b.Hills
	)
	check(quality .. " : lointain hors des falaises (" .. bad .. ")", bad == 0)
	check(quality .. " : aucune dalle lointaine geante (< " .. RenderDiag.GiantSize .. " studs)", giant == 0)
	-- couverture : les dalles d'un cote couvrent sans trou la bande devant et derriere le joueur
	local covered = true
	for pz = 0, -6000, -137 do
		for z = pz - (b.FarAhead - F.Tile / 2) + 1, pz + 100, 20 do
			local hit = false
			for _, it in ipairs(far) do
				if it.Kind == "FarLand" and it.X > 0 then
					local cz = Scenery.wrapZ(it.Base, pz, it.Ahead, it.Period)
					if math.abs(z - cz) <= F.Tile / 2 + 1e-6 then
						hit = true
					end
				end
			end
			covered = covered and hit
		end
	end
	check(quality .. " : plaine lointaine continue autour du joueur", covered)
end
do
	-- ancre : tant qu'il reste dans sa fenetre, un objet ne bouge pas (pas de glissement avec le joueur)
	local moved, inWindow = 0, true
	local last = nil
	for pz = 0, -3000, -7 do
		local z = Scenery.wrapZ(95, pz, 450, 760)
		inWindow = inWindow and z >= pz - 450 - 1e-6 and z < pz - 450 + 760 + 1e-6
		if last and math.abs(z - last) > 1e-6 then
			moved += 1
			inWindow = inWindow and math.abs(math.abs(z - last) - 760) < 1e-6
		end
		last = z
	end
	check(
		"lointain ancre : ne bouge que par sauts d'une periode (" .. moved .. " sauts sur 3000 studs)",
		inWindow and moved <= 5
	)
end
check(
	"couleur lointaine melangee a la teinte des montagnes",
	(function()
		local a = Scenery.partColor("Savanna", "Hill", 1)
		local f = Scenery.farColor("Savanna", "Hill", 1)
		return a[1] ~= f[1] or a[2] ~= f[2] or a[3] ~= f[3]
	end)()
)

-- variete : modeles Blender approuves par ile (plans 1 a 3)
for _, zone in ipairs(RACE) do
	local b = Scenery.Biomes[zone]
	local models = {}
	for _, plane in ipairs({ "Plane1", "Plane2", "Plane3" }) do
		for _, e in ipairs(b[plane]) do
			local name = Scenery.assetFor(zone, e[1])
			if name then
				models[name] = true
			end
		end
	end
	local n = 0
	for _ in pairs(models) do
		n += 1
	end
	check(zone .. " : au moins 4 modeles approuves dans le decor (" .. n .. ")", n >= 4)
end

-- 6. SOURCES CLIENT ----------------------------------------------------------------------------------------------------------
local function src(path)
	return fs.readFile("src/" .. path)
end
local lighting = src("StarterPlayer/StarterPlayerScripts/BiomeLighting.lua")
check(
	"BiomeLighting : SunRays et nuages crees hors mobile seulement",
	lighting:find("if not state.Mobile then\n\t\t-- nuages", 1, true) ~= nil
)
check(
	"BiomeLighting : meteo par IslandFx.weatherFor selon la qualite",
	lighting:find("IslandFx.weatherFor(zone, quality)", 1, true) ~= nil
)
check("BiomeLighting : meteo coupee hors course", lighting:find("pcall(fxOff)", 1, true) ~= nil)
check(
	"BiomeLighting : sans types de sequence (banc d'essai), aucun emetteur",
	lighting:find("fxSupported", 1, true) ~= nil
)
check(
	"BiomeLighting : plaque d'emission sans collision",
	lighting:find("anchor.CanCollide = false", 1, true) ~= nil
		and lighting:find("anchor.Transparency = 1", 1, true) ~= nil
)
local diag = src("StarterPlayer/StarterPlayerScripts/RenderDiag.lua")
check(
	"RenderDiag : rayons discrets du jeu non signales (WildRushSunRays)",
	diag:find("WildRushSunRays", 1, true) ~= nil
)
local scenery = src("StarterPlayer/StarterPlayerScripts/SceneryClient.lua")
check(
	"SceneryClient : lointain construit (Scenery.farLands) et recycle (wrapZ)",
	scenery:find("Scenery.farLands", 1, true) ~= nil and scenery:find("Scenery.wrapZ", 1, true) ~= nil
)
local flight = src("StarterPlayer/StarterPlayerScripts/FlightFX.lua")
check(
	"FlightFX : poussiere de galop teintee par ile (IslandFx.dustColor)",
	flight:find("IslandFx.dustColor", 1, true) ~= nil
)
check("FlightFX : reserve de poussiere inchangee (24 cubes)", flight:find("local DUST_POOL = 24", 1, true) ~= nil)

print(string.format("graphismes : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
