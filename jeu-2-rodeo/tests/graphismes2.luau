-- Tests Lune de la passe graphique 2 des courses (« ameliorer les graphismes », camera 40 deg / FOV 38 plus plate).
-- 1. Eclairage par ile : soleil (latitude, taille), grading modere, valeurs bornees ; hub et iles en sommeil neutres ;
--    repli mobile ; plafonds de course conserves.
-- 2. Sol : chemin de galop au centre de chaque segment, bandes de bord, dalles ; plats ; couleurs a l'ecart des obstacles
--    (DL* >= seuil des PIERRES d'ObstacleLook pour TOUS les obstacles, plus exigeant que le seuil des autres obstacles).
-- 3. Falaises : aretes eclaircies et franges posees SUR un bloc, jamais dans un mur ni dans la zone de jeu.
-- 4. Aucun decor dans le couloir (hors dalles plates et details minuscules), aucun decor dans un mur.
-- 5. Budgets PC 600 / mobile 180 par ile (oiseaux compris), repli mobile (ni aretes, ni dalles, ni oiseaux, ni herbes
--    animees), herbes animees bornees, oiseaux au-dessus des falaises.
-- 6. Modeles Blender du lot graphismes2 : Approved, branches par affectation, garde-fou Decor, emprise reservee.
-- 7. RenderDiag : verdict simule OK sur les 5 iles (6 zones) en portrait et en paysage (aucun GREY / OCCLUDED / GIANT /
--    CAM_INSIDE_PART / HAZE / BLOOM / CC_WASH).
-- Rien n'est vu dans Studio : ces tests portent sur le plan pur et les valeurs, pas sur le rendu reel.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local Canyon = require("../src/ReplicatedStorage/WildRush/Canyon")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local LightingProfiles = require("../src/ReplicatedStorage/WildRush/LightingProfiles")
local IslandFx = require("../src/ReplicatedStorage/WildRush/IslandFx")
local ObstacleLook = require("../src/ReplicatedStorage/WildRush/ObstacleLook")
local DeviceProfile = require("../src/ReplicatedStorage/WildRush/DeviceProfile")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local AssetGauge = require("../src/ReplicatedStorage/WildRush/AssetGauge")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")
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
local function fmt(x)
	return string.format("%.1f", x)
end

local RACE = { "Savanna", "Jungle", "Glacier", "Polar", "Olympus", "GreatWall" }
local C = Canyon.CONFIG
local L = GameConfig.SegmentLength
local EPS = 1e-6

-- 1. ECLAIRAGE PAR ILE -------------------------------------------------------------------------------------------------------
-- luminosites epinglees (environment / runtime / graphismes) : la passe ne change pas la lumiere de base
local BRIGHT = { Savanna = 2.9, Jungle = 2.6, Glacier = 3.0, Polar = 2.8, Olympus = 3.1, GreatWall = 2.7 }
for _, zone in ipairs(RACE) do
	local p = LightingProfiles.Zones[zone]
	check(zone .. " : luminosite inchangee (" .. p.Brightness .. ")", p.Brightness == BRIGHT[zone])
	check(
		zone .. " : soleil propre a l'ile (latitude 0..70, taille 8..30, differente du defaut Roblox)",
		p.Sun ~= nil
			and p.Sun.Latitude >= 0
			and p.Sun.Latitude <= 70
			and p.Sun.Size >= 8
			and p.Sun.Size <= 30
			and (p.Sun.Latitude ~= 41.73 or p.Sun.Size ~= 21)
	)
	local cc = p.ColorCorrection
	check(
		zone .. " : grading modere (saturation 0,08..0,2, contraste 0,04..0,08, luminosite 0)",
		cc.Saturation >= 0.08
			and cc.Saturation <= 0.2
			and cc.Contrast >= 0.04
			and cc.Contrast <= 0.08
			and cc.Brightness == 0
	)
	check(
		zone .. " : teinte de grading douce (chaque canal >= 215)",
		cc.Tint[1] >= 215 and cc.Tint[2] >= 215 and cc.Tint[3] >= 215
	)
	check(zone .. " : exposition legere (<= 0,12)", p.Exposure >= 0 and p.Exposure <= 0.12)
	check(zone .. " : nuages doux (Cover <= 0,65)", p.Clouds.Cover <= 0.65)
	local m = LightingProfiles.forQuality(p, true)
	check(
		zone .. " : mobile = meme soleil et meme grading (lisibilite identique)",
		m.Sun.Latitude == p.Sun.Latitude
			and m.Sun.Size == p.Sun.Size
			and m.ColorCorrection.Contrast == cc.Contrast
			and m.ColorCorrection.Saturation == cc.Saturation
	)
	check(
		zone .. " : mobile = ni nuages ni rayons ni Bloom",
		m.Clouds.Cover == 0 and m.SunRays.Intensity == 0 and m.Bloom.Intensity == 0
	)
	local r = LightingProfiles.forRun(p)
	check(
		zone .. " : course = soleil conserve, brume plafonnee, Bloom coupe",
		r.Sun.Latitude == p.Sun.Latitude
			and r.Atmosphere.Density <= LightingProfiles.RunCaps.Density
			and r.Atmosphere.Haze <= LightingProfiles.RunCaps.Haze
			and r.Bloom.Intensity == 0
	)
end
check(
	"soleils varies : au moins 5 latitudes differentes sur 6 zones",
	(function()
		local seen, n = {}, 0
		for _, z in ipairs(RACE) do
			local lat = LightingProfiles.Zones[z].Sun.Latitude
			if not seen[lat] then
				seen[lat] = true
				n += 1
			end
		end
		return n >= 5
	end)()
)
check(
	"polaire : soleil le plus bas (latitude la plus haute)",
	(function()
		for _, z in ipairs(RACE) do
			if LightingProfiles.Zones[z].Sun.Latitude > LightingProfiles.Zones.Polar.Sun.Latitude then
				return false
			end
		end
		return true
	end)()
)
for _, name in ipairs({ "Desert", "PurpleCanyon", "Snow" }) do
	local sun = LightingProfiles.Zones[name].Sun
	check(name .. " (en sommeil) : soleil par defaut Roblox", sun.Latitude == 41.73 and sun.Size == 21)
end
check(
	"hub : soleil par defaut (le lieu garde le sien, releve par BiomeLighting)",
	LightingProfiles.Hub.Sun.Latitude == 41.73 and LightingProfiles.Hub.Sun.Size == 21
)
do
	local mid = LightingProfiles.lerp(LightingProfiles.Zones.Savanna, LightingProfiles.Zones.Polar, 0.5)
	check(
		"transition entre iles : soleil interpole",
		math.abs(mid.Sun.Latitude - (28 + 64) / 2) < 1e-6 and math.abs(mid.Sun.Size - 20) < 1e-6
	)
end

-- 2-4. PLANS DE SEGMENT ------------------------------------------------------------------------------------------------------
local function blocksOf(seed, index, quality, closeAt)
	local blocks = Canyon.segmentBlocks(seed, index, GameConfig, quality, { CloseAt = closeAt })
	for _, b in ipairs(Canyon.closingBlocks(seed, index, GameConfig, quality, closeAt)) do
		table.insert(blocks, b)
	end
	return blocks
end
-- boite d'une piece (Scenery.parts) : centre, demi-tailles (les objets du sol et des falaises sont alignes)
local function partBox(part)
	return part.Pos[1], part.Pos[2], part.Pos[3], part.Size[1] / 2, part.Size[2] / 2, part.Size[3] / 2
end
-- volume d'un bloc de falaise en repere piste (X signe, Z = -dist)
local function blockBox(b)
	local x0, x1
	if b.Side == 0 then
		x0, x1 = -b.Outer, b.Outer
	else
		x0, x1 = b.Inner, b.Outer
		if b.Side < 0 then
			x0, x1 = -b.Outer, -b.Inner
		end
	end
	return x0, x1, b.Bottom, b.Top, -b.D1, -b.D0
end
local function intersects(part, b)
	local cx, cy, cz, hx, hy, hz = partBox(part)
	local x0, x1, y0, y1, z0, z1 = blockBox(b)
	return cx + hx > x0 + 1e-4
		and cx - hx < x1 - 1e-4
		and cy + hy > y0 + 1e-4
		and cy - hy < y1 - 1e-4
		and cz + hz > z0 + 1e-4
		and cz - hz < z1 - 1e-4
end

local counts = {}
local laneMissing, laneOff, laneBad, edgeBad, slabBad, lipBad, lipInWall, corridorBad, flatBad =
	0, 0, 0, 0, 0, 0, 0, 0, 0
local lowExtras, lowLane, segs = 0, 0, 0
local worstWindow = { High = 0, Low = 0 }
local ring = Scenery.ringSize()
for _, quality in ipairs({ "High", "Low" }) do
	local hParts = Scenery.horizonCost(quality)
	for _, zone in ipairs(RACE) do
		for seed = 1, 8 do
			local s = seed * 7919 + 13
			local per = {}
			for index = 0, 19 do
				local plan = Scenery.segmentPlan(s, index, GameConfig, { Quality = quality, Zones = { zone } })
				local blocks = blocksOf(s, index, quality)
				local p, lanes = 0, 0
				segs += 1
				for _, it in ipairs(plan) do
					p += Scenery.partsOf(it)
					counts[it.Kind] = (counts[it.Kind] or 0) + 1
					local kind = Scenery.Kinds[it.Kind]
					local parts = Scenery.parts(it)
					-- aucun decor non plat dans le couloir (|x| < Field) : dalles plates ou details minuscules seulement
					for _, part in ipairs(parts) do
						local cx, cy, _, hx, hy = partBox(part)
						if math.abs(cx) - hx < Scenery.Field - EPS then
							local flat = it.Plane == 0 and cy + hy <= Scenery.FlatTop + EPS
							local tiny = it.Plane == 1 and kind.Tiny
							if not (flat or tiny) then
								corridorBad += 1
							end
						end
						if it.Plane == 0 and cy + hy > Scenery.FlatTop + EPS then
							flatBad += 1
						end
					end
					-- aucun objet de decor (hors falaises elles-memes) dans un bloc de falaise
					if it.Kind ~= "WallBlock" and it.Kind ~= "WallTop" and it.Kind ~= "Vine" then
						for _, part in ipairs(parts) do
							for _, b in ipairs(blocks) do
								-- (les objets de sommet et les aretes sont POSES sur un bloc : dessous = dessus du bloc ; une congere
								-- de sommet, demi-boule, s'enfonce volontairement de moins d'un stud dans la terrasse qui la porte)
								if intersects(part, b) then
									local sunk = it.Plane == 3 and part.Pos[2] - part.Size[2] / 2 >= b.Top - 1
									if not sunk then
										lipInWall += 1
									end
								end
							end
						end
					end
					if it.Kind == "Lane" then
						lanes += 1
						if math.abs(it.X) - it.W / 2 > Scenery.Lane.Drift + 1e-6 and it.W >= Scenery.Lane.Width then
							laneOff += 1
						end
						if it.Top > Scenery.FlatTop or math.abs(it.X) + it.W / 2 > Scenery.Field then
							laneBad += 1
						end
					elseif it.Kind == "EdgeBand" then
						local inner = Canyon.innerOver(blocks, it.Side, -it.Z - it.Rz, -it.Z + it.Rz)
						local laneEdge = Scenery.Lane.Width / 2 + Scenery.Lane.Drift + Scenery.Lane.SpurWidth
						if math.abs(it.X) + it.Rx > inner + EPS or math.abs(it.X) - it.Rx < laneEdge then
							edgeBad += 1
						end
					elseif it.Kind == "Slabs" then
						if it.Plane ~= 0 then
							slabBad += 1
						end
					elseif it.Kind == "Lip" then
						-- posee sur le dessus d'un bloc lateral, au bord interieur, plus etroite que le recul de strate
						local on = false
						for _, b in ipairs(blocks) do
							if
								b.Side == it.Side
								and math.abs(b.Top - it.Y) < 1e-9
								and math.abs(b.Inner - it.Inner) < 1e-9
								and math.abs(-(b.D0 + b.D1) / 2 - it.Z) < 1e-9
							then
								on = true
							end
						end
						if
							not on
							or it.W >= C.SetbackMin
							or math.abs(it.X) - it.W / 2 < it.Inner - EPS
							or math.abs(it.X) - it.W / 2 < Scenery.Field
						then
							lipBad += 1
						end
					end
					if quality == "Low" and (it.Kind == "Lip" or it.Kind == "Slabs" or it.Kind == "EdgeBand") then
						lowExtras += 1
					end
				end
				if lanes == 0 then
					laneMissing += 1
				end
				if quality == "Low" and lanes == 1 then
					lowLane += 1
				end
				per[index] = p
			end
			for index = 0, 19 - ring + 1 do
				local sp = 0
				for k = index, index + ring - 1 do
					sp += per[k]
				end
				worstWindow[quality] = math.max(worstWindow[quality], sp + hParts)
			end
		end
	end
end
check("chemin de galop dans chaque segment (" .. laneMissing .. " manquants)", laneMissing == 0)
check("chemin de galop au centre du couloir (" .. laneOff .. ")", laneOff == 0)
check("chemin de galop plat et dans la zone de jeu (" .. laneBad .. ")", laneBad == 0)
check("bandes de bord : devant les falaises, a l'ecart du chemin (" .. edgeBad .. ")", edgeBad == 0)
check("dalles du motif au sol (" .. slabBad .. ")", slabBad == 0)
check("aretes et franges posees sur un bloc, au bord interieur (" .. lipBad .. ")", lipBad == 0)
check("aucun decor dans un mur de falaise (" .. lipInWall .. ")", lipInWall == 0)
check("aucun decor non plat dans le couloir (" .. corridorBad .. ")", corridorBad == 0)
check("dalles de sol plates (<= FlatTop) (" .. flatBad .. ")", flatBad == 0)
check("mobile : ni aretes, ni dalles, ni bandes de bord (" .. lowExtras .. ")", lowExtras == 0)
check("mobile : chemin principal seul (" .. lowLane .. ")", lowLane == #RACE * 8 * 20)
check(
	"PC : variete posee (chemin, bandes, dalles, aretes, touffes fleuries)",
	(counts.Lane or 0) > 0
		and (counts.EdgeBand or 0) > 0
		and (counts.Slabs or 0) > 0
		and (counts.Lip or 0) > 0
		and (counts.FlowerTuft or 0) > 0
)
check(
	"PC : budget 600 tenu sur chaque ile (pire fenetre + horizon + oiseaux " .. worstWindow.High .. ")",
	worstWindow.High <= 600 and Scenery.Budgets.High.Parts == 600
)
check(
	"mobile : budget 180 tenu sur chaque ile (" .. worstWindow.Low .. ")",
	worstWindow.Low <= 180 and Scenery.Budgets.Low.Parts == 180
)
print(string.format("[mesure] pire fenetre PC %d / 600, mobile %d / 180", worstWindow.High, worstWindow.Low))

-- continuite du chemin d'un segment au suivant
do
	local worst = 0
	for seed = 1, 20 do
		for index = 0, 30 do
			local a = Scenery.laneX(seed * 31, index * L + L / 2)
			local b = Scenery.laneX(seed * 31, (index + 1) * L + L / 2)
			worst = math.max(worst, math.abs(a - b))
		end
	end
	check("chemin : raccord entre segments <= 1,2 stud (" .. fmt(worst) .. ")", worst <= 1.2)
end
-- tutoriel : le chemin s'arrete au mur transversal
do
	local closeAt = TutorialCourse.WALL_AT
	local bad = 0
	for index = 0, 8 do
		for _, it in
			ipairs(
				Scenery.segmentPlan(
					4242,
					index,
					GameConfig,
					{ Quality = "High", Zones = { "Savanna" }, CloseAt = closeAt }
				)
			)
		do
			if (it.Kind == "Lane" or it.Kind == "EdgeBand") and -it.Z + it.Rz > closeAt + EPS then
				bad += 1
			end
		end
	end
	check("tutoriel : chemin et bandes jamais sous le mur transversal (" .. bad .. ")", bad == 0)
end

-- COULEURS DE SOL : a l'ecart des obstacles mortels ----------------------------------------------------------------------------
local stoneDL = ObstacleLook.Thresholds.Stone.DLFloor
for _, zone in ipairs(RACE) do
	local g = Scenery.Biomes[zone].Ground
	for _, key in ipairs({ "Lane", "Edge", "Tile", "Tile2" }) do
		check(zone .. " : teinte de sol " .. key .. " definie", type(g[key]) == "table" and #g[key] == 3)
	end
	local _, laneDE = ObstacleLook.diff(g.Lane, g.Base)
	check(zone .. " : chemin de galop visible sur le sol (DeltaE " .. fmt(laneDE) .. " >= 6)", laneDE >= 6)
	local _, tileDE = ObstacleLook.diff(g.Tile, g.Tile2)
	check(zone .. " : dalles en deux tons (DeltaE " .. fmt(tileDE) .. " >= 6)", tileDE >= 6)
	local inTones = 0
	for _, t in ipairs(ObstacleLook.floorTones(g)) do
		if t == g.Lane or t == g.Edge or t == g.Tile or t == g.Tile2 then
			inTones += 1
		end
	end
	check(zone .. " : nouvelles teintes comptees dans ObstacleLook.floorTones", inTones == 4)
	for name, kind in pairs(GameConfig.Obstacles[zone]) do
		local look = ObstacleLook.get(zone, name, kind)
		local seen = kind.Tree and look.Accent or look.Body
		for _, key in ipairs({ "Lane", "Edge", "Tile", "Tile2" }) do
			local dl = ObstacleLook.diff(seen, g[key])
			check(zone .. "/" .. name .. " : DL* contre " .. key .. " " .. fmt(dl) .. " >= " .. stoneDL, dl >= stoneDL)
		end
	end
	-- aretes de falaise : plus claires que la strate ; franges distinctes du sommet
	local pal = Scenery.Biomes[zone].Palette
	check(zone .. " : arete eclaircie (L* Lip > L* strate)", ObstacleLook.lab(pal.Lip) > ObstacleLook.lab(pal.Wall2))
	local _, fe = ObstacleLook.diff(pal.Fringe, pal.WallTop)
	check(zone .. " : frange de terrasse distincte du sommet (DeltaE " .. fmt(fe) .. ")", fe >= 4)
	-- strates contrastees (au moins 8 de L* entre la plus claire et la plus sombre)
	local l1, l2, l3 = ObstacleLook.lab(pal.Wall1), ObstacleLook.lab(pal.Wall2), ObstacleLook.lab(pal.Wall3)
	check(
		zone .. " : strates contrastees (" .. fmt(math.max(l1, l2, l3) - math.min(l1, l2, l3)) .. ")",
		math.max(l1, l2, l3) - math.min(l1, l2, l3) >= 8
	)
	-- bordure assombrie (ombre douce au pied)
	check(zone .. " : bordure du pied des falaises assombrie", ObstacleLook.lab(g.Verge) < ObstacleLook.lab(g.Edge) + 1)
end

-- 5. HERBES ANIMEES, OISEAUX, APPAREILS -------------------------------------------------------------------------------------
do
	local S = Scenery.Sway
	local maxA, varies, phases = 0, false, false
	local a0 = Scenery.swayAngles(0, 3, -40)
	for t = 0, 30, 0.07 do
		local ax, az = Scenery.swayAngles(t, 3, -40)
		maxA = math.max(maxA, math.abs(ax), math.abs(az))
		if math.abs(ax - a0) > 0.01 then
			varies = true
		end
		local bx = Scenery.swayAngles(t, 17, -230)
		if math.abs(bx - ax) > 0.01 then
			phases = true
		end
	end
	check(
		"herbes : inclinaison bornee (" .. fmt(math.deg(maxA)) .. " deg <= " .. fmt(math.deg(S.Max)) .. ")",
		maxA <= S.Max + 1e-9
	)
	check("herbes : mouvement leger (Max <= 6 deg)", S.Max <= math.rad(6))
	check("herbes : elles bougent, chacune avec sa phase", varies and phases)
	check("herbes : au plus 40 touffes animees, <= 20 mises a jour par seconde", S.Limit <= 40 and S.Hz <= 20)
	check(
		"herbes animees : touffes, herbes, fougeres, touffes fleuries",
		Scenery.Kinds.Tuft.Sway
			and Scenery.Kinds.GrassTuft.Sway
			and Scenery.Kinds.Fern.Sway
			and Scenery.Kinds.FlowerTuft.Sway
	)
end
check(
	"appareils : mobile = herbes immobiles et sans oiseaux ; PC = les deux",
	DeviceProfile.QUALITY.Low.GrassSway == false
		and DeviceProfile.QUALITY.Low.Birds == false
		and DeviceProfile.QUALITY.High.GrassSway == true
		and DeviceProfile.QUALITY.High.Birds == true
)
check(
	"oiseaux : PC 3 (2 pieces chacun, comptes dans l'horizon), mobile 0",
	Scenery.Budgets.High.Birds == 3 and Scenery.Budgets.Low.Birds == 0 and Scenery.BirdParts == 2
)
do
	local hi = Scenery.horizonCost("High")
	check("horizon PC (montagnes + lointain + oiseaux) = 62 pieces", hi == 62)
	local B = Scenery.Birds
	local low, far, behind, headBad, flapBad = 0, 0, 0, 0, 0
	local summit = C.HMax + C.TopStep
	for seed = 1, 10 do
		for i = 1, 3 do
			local last
			for t = 0, 60, 0.1 do
				local p = Scenery.birdPose(seed * 101, i, t)
				if p.Y < summit + 10 then
					low += 1
				end
				if math.abs(p.X) > B.SideMax + B.Radius[2] + EPS then
					far += 1
				end
				if p.Z > -B.AheadMin + B.Radius[2] + EPS then
					behind += 1
				end
				if math.abs(p.Flap) > B.FlapMax + EPS then
					flapBad += 1
				end
				if last then
					-- cap = direction de vol (avant -Z tourne de Yaw : (-sin, -cos))
					local vx, vz = p.X - last.X, p.Z - last.Z
					local n = math.sqrt(vx * vx + vz * vz)
					if n > 1e-3 then
						local dot = (vx * -math.sin(p.Yaw) + vz * -math.cos(p.Yaw)) / n
						if dot < 0.9 then
							headBad += 1
						end
					end
				end
				last = p
			end
		end
	end
	check("oiseaux toujours au-dessus des falaises (+10 studs) (" .. low .. ")", low == 0)
	check("oiseaux pres de la course (" .. far .. ")", far == 0)
	check("oiseaux devant le cavalier (dans le champ) (" .. behind .. ")", behind == 0)
	check("oiseaux : battements bornes (" .. flapBad .. ")", flapBad == 0)
	check("oiseaux : volent dans le sens de leur cap (" .. headBad .. ")", headBad == 0)
end

-- FX d'ambiance : densites revues, plafonds tenus
for _, zone in ipairs(RACE) do
	check(
		zone .. " : particules d'ambiance sous les plafonds (PC 84, mobile 30)",
		IslandFx.maxLive(zone, "High") <= 84 and IslandFx.maxLive(zone, "Low") <= 30
	)
end

-- 6. MODELES BLENDER DU LOT -------------------------------------------------------------------------------------------------
local manifest = serde.decode("json", fs.readFile("art/out/graphismes2/manifest_graphismes2.json"))
local ids = serde.decode("json", fs.readFile("art/out/graphismes2/ids_graphismes2.json"))
local MODELS = {
	flower_tuft = { "decor_flower_tuft", "FlowerTuft" },
	rock_back = { "decor_rock_back", "BackRock" },
	rock_snow = { "decor_rock_snow", "BackRock" },
	ice_crystal = { "decor_ice_crystal", "IceSpike" },
	column_broken = { "decor_column_broken", "BrokenColumn" },
}
local assetsSrc = fs.readFile("src/ReplicatedStorage/WildRush/Assets.lua")
local _, declCount = string.gsub(assetsSrc, "\nAssets%.Decor = {", "")
check("Assets.Decor declare une seule fois (branchement par affectation)", declCount == 1)
for key, info in pairs(MODELS) do
	local mid, kindName = info[1], info[2]
	local m, r = manifest[mid], ids[mid]
	check(mid .. " : au manifest", m ~= nil)
	check(mid .. " : Approved", r ~= nil and r.moderation == "Approved")
	check(mid .. " : id branche dans Assets.Decor." .. key, r ~= nil and Assets.Decor[key] == tonumber(r.assetId))
	check(
		mid .. " : affectation Assets.Decor." .. key .. " (pas de redeclaration)",
		string.find(assetsSrc, "Assets.Decor." .. key .. " = ", 1, true) ~= nil
	)
	if m then
		check(mid .. " : <= 8 pieces (" .. m.parts .. ")", m.parts <= Scenery.MaxAssetParts)
		check(mid .. " : <= 3500 triangles (" .. m.tris .. ")", m.tris <= 3500)
		local named = true
		for _, n in ipairs(m.names) do
			named = named and string.match(n, "^[%a_]+__%x%x%x%x%x%x$") ~= nil
		end
		check(mid .. " : pieces nommees Nom__RRGGBB", named)
		local kind = Scenery.Kinds[kindName]
		check(mid .. " : type " .. kindName .. " avec modele possible", kind ~= nil and kind.Asset == true)
		for _, scale in ipairs({ Scenery.PlainMinScale, kind.Scale[1] * 0.7, kind.Scale[1], kind.Scale[2] }) do
			local sx, sy, sz = m.max[1] - m.min[1], m.height, m.max[2] - m.min[2]
			local target, maxLen = Scenery.assetTarget(kind, scale), Scenery.assetMaxFoot(kind, scale)
			local f = AssetGauge.fitFactor("Decor", { X = sx, Y = sy, Z = sz }, { Target = target, MaxLen = maxLen })
			local ok, why = AssetGauge.check(
				"Decor",
				{ X = sx * f, Y = sy * f, Z = sz * f },
				{ Target = target, MaxLen = maxLen, Parts = m.parts }
			)
			check(mid .. " x" .. fmt(scale) .. " : garde-fou Decor (" .. tostring(why) .. ")", ok)
			local reach = math.sqrt((sx * f) ^ 2 + (sz * f) ^ 2) / 2
			check(
				mid
					.. " x"
					.. fmt(scale)
					.. " : dans l'emprise reservee ("
					.. fmt(reach)
					.. " <= "
					.. fmt(kind.R * scale)
					.. ")",
				reach <= kind.R * scale + 0.05
			)
		end
	end
end
-- branchement par ile, repli procedural sans id
for zone, kinds in pairs({
	Savanna = { "FlowerTuft" },
	Jungle = { "FlowerTuft" },
	Glacier = { "IceSpike", "BackRock" },
	Polar = { "IceSpike", "BackRock" },
	Olympus = { "FlowerTuft", "BrokenColumn", "BackRock" },
	GreatWall = { "FlowerTuft", "BackRock" },
}) do
	for _, k in ipairs(kinds) do
		check(zone .. "." .. k .. " : modele approuve mappe", Scenery.assetFor(zone, k) ~= nil)
	end
end
do
	local saved = Assets.Decor.flower_tuft
	Assets.Decor.flower_tuft = nil
	check("sans id : touffe fleurie procedurale (repli)", Scenery.assetFor("Savanna", "FlowerTuft") == nil)
	Assets.Decor.flower_tuft = saved
	check("touffe fleurie : detail minuscule du plan 1", Scenery.Kinds.FlowerTuft.Tiny == true)
	check(
		"repli procedural <= 3 pieces",
		#Scenery.Kinds.FlowerTuft.Parts <= 3
			and #Scenery.Kinds.BrokenColumn.Parts <= 3
			and #Scenery.Kinds.BackRock.Parts <= 3
	)
end

-- 7. RENDERDIAG : VERDICT SIMULE SUR LES 5 ILES ------------------------------------------------------------------------------
local function insideBox(part, p)
	local cx, cy, cz, hx, hy, hz = partBox(part)
	return math.abs(p.x - cx) < hx and math.abs(p.y - cy) < hy and math.abs(p.z - cz) < hz
end
for _, zone in ipairs(RACE) do
	for _, size in ipairs({ { 390, 844 }, { 1920, 1080 } }) do
		for _, quality in ipairs({ "High", "Low" }) do
			local rig = CameraRig.rig(size[1], size[2])
			local state = CameraRig.newState()
			local rider = { x = 0, y = 7, z = -(4 * L + 40) }
			local pose
			for _ = 1, 30 do
				pose = CameraRig.step(state, rider, 1 / 60, rig)
			end
			local cam = pose.Position
			local decorNear, giant, inside = 0, 0, 0
			local cur = math.floor(-rider.z / L)
			for index = cur - Scenery.Behind, cur + Scenery.Ahead do
				for _, it in
					ipairs(Scenery.segmentPlan(4242, index, GameConfig, { Quality = quality, Zones = { zone } }))
				do
					for _, part in ipairs(Scenery.parts(it)) do
						local cx, cy, cz = part.Pos[1], part.Pos[2], part.Pos[3]
						local reach = math.max(part.Size[1], part.Size[2], part.Size[3]) / 2
						local dr = math.sqrt((cx - rider.x) ^ 2 + (cy - rider.y) ^ 2 + (cz - rider.z) ^ 2)
						if dr - reach <= RenderDiag.Near then
							decorNear += 1
						end
						local dc = math.sqrt((cx - cam.x) ^ 2 + (cy - cam.y) ^ 2 + (cz - cam.z) ^ 2)
						if dc - reach <= RenderDiag.Near and reach * 2 > RenderDiag.GiantSize then
							giant += 1
						end
						if insideBox(part, cam) then
							inside += 1
						end
					end
				end
			end
			-- lointain : dalles et collines autour du cavalier
			for _, it in ipairs(Scenery.farLands(4242, quality)) do
				local w = math.max(it.W or 0, it.D or 0, (it.R or 0) * 2)
				if w > RenderDiag.GiantSize then
					giant += 1
				end
			end
			local p =
				LightingProfiles.forRun(LightingProfiles.forQuality(LightingProfiles.Zones[zone], quality == "Low"))
			local codes = RenderDiag.verdict({
				InRun = true,
				HubMode = false,
				CameraType = "Scriptable",
				Rider = rider,
				RiderScreen = { on = true },
				Cam = cam,
				MountFound = true,
				LookGround = true, -- le sol de piste du serveur est toujours sous l'axe (renderdiag.luau)
				TrackNear = 1,
				SceneryMode = "run",
				DecorNear = decorNear,
				Inside = inside,
				Giant = giant,
				Atmosphere = { Density = p.Atmosphere.Density, Haze = p.Atmosphere.Haze },
				Bloom = { Enabled = p.Bloom.Intensity > 0.001, Intensity = p.Bloom.Intensity },
				CC = { Contrast = p.ColorCorrection.Contrast, Brightness = p.ColorCorrection.Brightness },
			})
			check(
				string.format(
					"%s %dx%d %s : verdict RenderDiag OK (%s)",
					zone,
					size[1],
					size[2],
					quality,
					table.concat(codes, ",")
				),
				#codes == 0
			)
		end
	end
end
-- decor jamais interrogeable (aucun OCCLUDED : le rayon camera -> cavalier ignore le decor client)
do
	local src = fs.readFile("src/StarterPlayer/StarterPlayerScripts/SceneryClient.lua")
	check(
		"decor client sans collision ni requete",
		src:find("part.CanQuery = false", 1, true) ~= nil and src:find("d.CanQuery = false", 1, true) ~= nil
	)
	check("oiseaux : pieces du pool du decor (sans requete)", src:find('acquire("Block")', 1, true) ~= nil)
	check(
		"herbes animees seulement si DeviceProfile le permet (PC)",
		src:find("profile.Settings.GrassSway == true", 1, true) ~= nil
	)
	check(
		"modeles approuves jamais poses en qualite basse",
		src:find('if state.Quality ~= "High" then', 1, true) ~= nil
	)
	local light = fs.readFile("src/StarterPlayer/StarterPlayerScripts/BiomeLighting.lua")
	check(
		"BiomeLighting : soleil par ile applique",
		light:find('"GeographicLatitude", p.Sun.Latitude', 1, true) ~= nil
			and light:find('"SunAngularSize"', 1, true) ~= nil
	)
end

print(string.format("graphismes2 : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
