-- Tests Lune des falaises laterales (decor v3, Canyon.lua + Scenery.segmentPlan) : murs des deux cotes de chaque segment,
-- continuite entre segments, aucune emprise dans la zone de jeu (joueur, animaux, couloirs, caisses), determinisme par
-- graine, mur transversal du tutoriel, budget d'instances. Logique pure : le rendu reel n'est PAS verifie ici.
local process = require("@lune/process")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Canyon = require("../src/ReplicatedStorage/WildRush/Canyon")
local Scenery = require("../src/ReplicatedStorage/WildRush/Scenery")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")
local Behaviour = require("../src/ReplicatedStorage/WildRush/Behaviour")
local Flight = require("../src/ReplicatedStorage/WildRush/Flight")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local TutorialCourse = require("../src/ReplicatedStorage/WildRush/TutorialCourse")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local cfg = GameConfig
local C = Canyon.CONFIG
local L = cfg.SegmentLength

-- 1. Largeur de la plaine et reglages coherents ---------------------------------------------------------------------------
local lanesEdge = Segments.laneX(cfg.LaneCount, cfg) + cfg.LaneWidth / 2
check("plaine de 6 couloirs de 8 = 48 studs, cadree par la camera (voir vuev3)", cfg.LaneCount * cfg.LaneWidth == 48)
check(
	"chaque couloir est atteignable (centre <= FieldHalf, le corps couvre le bord exterieur)",
	Segments.laneX(cfg.LaneCount, cfg) <= cfg.FieldHalf and cfg.FieldHalf + cfg.PlayerRadius >= lanesEdge
)
check(
	"la borne du joueur + son rayon reste avant le pied des falaises",
	cfg.FieldHalf + cfg.PlayerRadius < C.WallMin - 2
)
do
	local lo, hi = Behaviour.bounds()
	check("animaux : bornes de Behaviour avant le pied des falaises (corps compris)", hi + 4 < C.WallMin and lo == -hi)
	check(
		"animaux : les couloirs extremes restent atteignables par les animaux",
		hi >= Segments.laneX(cfg.LaneCount, cfg)
	)
end
check(
	"sol serveur : couvre la plaine jusqu'au pied des falaises les plus reculees",
	cfg.GroundWidth / 2 >= C.WallMax + C.Jitter
)
check(
	"obstacles : tiennent dans leur couloir (marge 2)",
	(function()
		for _, kinds in pairs(cfg.Obstacles) do
			for _, k in pairs(kinds) do
				if k.W > cfg.LaneWidth - 2 then
					return false
				end
			end
		end
		return true
	end)()
)
check(
	"obstacles : deux obstacles voisins ne laissent pas de faille pour le cavalier",
	(function()
		for _, kinds in pairs(cfg.Obstacles) do
			for _, k in pairs(kinds) do
				if k.W / 2 + cfg.PlayerRadius <= cfg.LaneWidth / 2 then
					return false
				end
			end
		end
		return true
	end)()
)
check(
	"vitesse laterale a l'echelle des couloirs (changement de couloir en <= 0,4 s a pleine vitesse)",
	cfg.LaneWidth / cfg.LateralSpeed <= 0.4
)

-- 2. Profil : continuite, bornes, asymetrie, variation ------------------------------------------------------------------------
local edgeOk, contOk, asym, widthMin, widthMax = true, true, false, math.huge, 0
for seed = 1, 30 do
	local s = seed * 7919
	local prevL, prevR = Canyon.edge(s, -1, 0), Canyon.edge(s, 1, 0)
	for d = 1, 6000, 1 do
		local eL, eR = Canyon.edge(s, -1, d), Canyon.edge(s, 1, d)
		if eL < C.WallMin or eL > C.WallMax or eR < C.WallMin or eR > C.WallMax then
			edgeOk = false
		end
		if math.abs(eL - prevL) > 0.5 or math.abs(eR - prevR) > 0.5 then
			contOk = false
		end
		if math.abs(eL - eR) > 1 then
			asym = true
		end
		widthMin = math.min(widthMin, eL + eR)
		widthMax = math.max(widthMax, eL + eR)
		prevL, prevR = eL, eR
	end
	local h = Canyon.height(s, 1, 123)
	edgeOk = edgeOk and h >= C.HMin and h <= C.HMax
end
check("bord interieur borne a [WallMin, WallMax] sur 6 km et 30 graines", edgeOk)
check("profil continu (aucun saut > 0,5 stud par stud)", contOk)
check("gauche et droite non symetriques", asym)
check("largeur de plaine variable (ecart >= 4 studs)", widthMax - widthMin >= 4)
check(
	"plaine large : 94 studs au plus etroit, ~8 a 10 fois la largeur d'une monture ou plus",
	widthMin >= 2 * C.WallMin - 1e-6
)

-- 3. Blocs par segment : deux cotes, tranches contigues, continuite aux raccords, determinisme -----------------------------
for _, quality in ipairs({ "High", "Low" }) do
	local q = Canyon.Quality[quality]
	local bothSides, contiguous, seamOk, innerOk, sameSeed, diffSeed, topOk = true, true, true, true, true, false, true
	for seed = 1, 15 do
		local s = seed * 104729
		local prevLast = {}
		for index = 0, 40 do
			local blocks = Canyon.segmentBlocks(s, index, cfg, quality)
			local again = Canyon.segmentBlocks(s, index, cfg, quality)
			local other = Canyon.segmentBlocks(s + 1, index, cfg, quality)
			for i, b in ipairs(blocks) do
				local a = again[i]
				if not a or a.Inner ~= b.Inner or a.Top ~= b.Top or a.D0 ~= b.D0 then
					sameSeed = false
				end
				if other[i] and other[i].Inner ~= b.Inner then
					diffSeed = true
				end
			end
			for _, side in ipairs({ -1, 1 }) do
				local slices = {}
				local count = 0
				for _, b in ipairs(blocks) do
					if b.Side == side then
						count += 1
						if b.Tier == 1 then
							table.insert(slices, b)
						end
						if
							b.Inner < C.WallMin - 1e-6
							or b.Inner > C.WallMax + C.Jitter + 3 * (C.SetbackMin + C.SetbackVar)
						then
							innerOk = false
						end
						if b.Tier == "Top" and b.Top < C.HMin then
							topOk = false
						end
					end
				end
				if count ~= q.Slices * (q.Tiers + 1) then
					bothSides = false
				end
				table.sort(slices, function(x, y)
					return x.D0 < y.D0
				end)
				local start = index * L
				if
					#slices ~= q.Slices
					or math.abs(slices[1].D0 - start) > 1e-6
					or math.abs(slices[#slices].D1 - (start + L)) > 1e-6
				then
					contiguous = false
				end
				for k = 2, #slices do
					if math.abs(slices[k].D0 - slices[k - 1].D1) > 1e-6 then
						contiguous = false
					end
				end
				-- raccord entre segments : derniere tranche du segment precedent / premiere de celui-ci
				local per = L / q.Slices
				local maxStep = (C.A1 / C.L1 + C.A2 / C.L2) * per + C.Jitter + 1e-6
				if prevLast[side] and math.abs(prevLast[side].Inner - slices[1].Inner) > maxStep then
					seamOk = false
				end
				prevLast[side] = slices[#slices]
			end
		end
	end
	check(quality .. " : falaises des deux cotes de chaque segment (tranches x (strates + terrasse))", bothSides)
	check(quality .. " : tranches contigues couvrant tout le segment, sans trou", contiguous)
	check(quality .. " : continuite entre segments (ecart au raccord <= pente x tranche + decalage voxel)", seamOk)
	check(quality .. " : strates en gradins au-dela du pied (WallMin)", innerOk)
	check(quality .. " : terrasse d'herbe au sommet", topOk)
	check(quality .. " : meme graine => memes falaises", sameSeed)
	check(quality .. " : graines differentes => falaises differentes", diffSeed)
end

-- 4. Aucune collision bloquante dans la piste ----------------------------------------------------------------------------------
-- Les falaises (et tout objet de plaine, de sommet) restent hors de la zone ou peut aller le cavalier ou un animal.
do
	local intrusion, wallParts = 0, 0
	local reach = cfg.FieldHalf + cfg.PlayerRadius
	for _, quality in ipairs({ "High", "Low" }) do
		for seed = 1, 20 do
			for index = 0, 30 do
				for _, it in ipairs(Scenery.segmentPlan(seed * 31, index, cfg, { Quality = quality })) do
					if it.Plane >= 2 then
						for _, part in ipairs(Scenery.parts(it)) do
							local half = Scenery.Kinds[it.Kind].Box and part.Size[1] / 2
								or math.sqrt(part.Size[1] ^ 2 + part.Size[3] ^ 2) / 2
							if math.abs(part.Pos[1]) - half < reach then
								intrusion += 1
							end
							if it.Plane == 5 then
								wallParts += 1
							end
						end
					end
				end
			end
		end
	end
	check("aucune piece de falaise ou de decor solide a portee du cavalier (|x| < FieldHalf + rayon)", intrusion == 0)
	check("des falaises sont bien posees", wallParts > 0)
	-- le cavalier pousse contre le bord s'arrete a FieldHalf (avant le mur), au sol comme en l'air
	local x, vel = 0, 0
	for _ = 1, 600 do
		x, vel = Rules.stepLateral(x, vel, 1, 1 / 60, cfg)
	end
	check("au sol : borne laterale avant la falaise", x == cfg.FieldHalf and x + cfg.PlayerRadius < C.WallMin)
	local st = Flight.new({ X = 30, Z = 0, Y = 3, Speed = 38, Distance = 0 }, cfg)
	for _ = 1, 120 do
		Flight.step(st, 1 / 60, { Dir = 1, Held = false, Specs = {}, Animals = AnimalConfig.Animals }, cfg)
	end
	check("en vol : borne laterale avant la falaise", st.X <= cfg.FieldHalf and st.X + cfg.PlayerRadius < C.WallMin)
	-- tout le contenu de jeu genere (obstacles, caisses, animaux) est dans la zone atteignable
	local gen = Segments.newGenerator(77, AnimalConfig.Animals, cfg)
	local worst = 0
	for _ = 1, 60 do
		local seg = gen:Next()
		for _, o in ipairs(seg.Obstacles) do
			worst = math.max(worst, math.abs(o.X) + o.W / 2)
		end
		for _, cr in ipairs(seg.Crates) do
			worst = math.max(worst, math.abs(cr.X))
		end
		for _, a in ipairs(seg.Animals) do
			worst = math.max(worst, math.abs(a.X))
		end
	end
	check("obstacles, caisses d'argent et animaux dans la zone atteignable (<= FieldHalf)", worst <= cfg.FieldHalf)
end

-- 5. Tutoriel : meme plaine a falaises, fermee par un mur transversal apres l'arrivee ---------------------------------------
do
	local gen = TutorialCourse.newGenerator(cfg)
	local closeAt = gen.CourseEnd
	check("tutoriel : mur transversal apres l'arrivee (et apres un vol au pire cas)", closeAt == TutorialCourse.WALL_AT)
	check(
		"tutoriel : mur au-dela de l'arrivee + un saut-lasso lent (vitesse de tutoriel)",
		closeAt
			>= TutorialCourse.LENGTH
				+ cfg.MaxSpeed * TutorialCourse.SPEED_FACTOR * (cfg.Flight.AirMax + cfg.Flight.Grace + cfg.Flight.PullMaxTime)
	)
	local before, sidesBefore, after, fullWidth = 0, true, 0, true
	for index = 0, 4 do
		local plan =
			Scenery.segmentPlan(4242, index, cfg, { Quality = "High", Zones = { "Savanna" }, CloseAt = closeAt })
		local left, right = false, false
		for _, it in ipairs(plan) do
			if it.Plane == 5 and it.Side == 0 then
				local d0 = -it.Z - it.D / 2
				if d0 < closeAt - 1e-6 then
					before += 1
				end
				after += 1
				if it.W < 2 * C.Outer then
					fullWidth = false
				end
			elseif it.Plane == 5 and it.Side == -1 then
				left = true
			elseif it.Plane == 5 and it.Side == 1 then
				right = true
			end
		end
		if (index + 1) * L <= closeAt and not (left and right) then
			sidesBefore = false
		end
	end
	check("tutoriel : falaises des deux cotes jusqu'au mur", sidesBefore)
	check("tutoriel : le mur transversal ne commence jamais avant CloseAt", before == 0 and after > 0)
	check("tutoriel : mur transversal pleine largeur", fullWidth)
	check("tutoriel : arrivee de la course avant le mur", TutorialCourse.LENGTH < closeAt)
end

-- 6. Budget d'instances (fenetre de decor) --------------------------------------------------------------------------------------
for _, quality in ipairs({ "High", "Low" }) do
	local per = Scenery.segmentBudget(quality, cfg)
	local hParts = Scenery.horizonCost(quality)
	local worstRing = 0
	for seed = 1, 10 do
		local perSeg = {}
		for index = 0, 30 do
			local p = 0
			for _, it in ipairs(Scenery.segmentPlan(seed * 13, index, cfg, { Quality = quality })) do
				p += Scenery.partsOf(it)
			end
			perSeg[index] = p
		end
		for index = 0, 30 - Scenery.ringSize() + 1 do
			local sum = 0
			for k = index, index + Scenery.ringSize() - 1 do
				sum += perSeg[k]
			end
			worstRing = math.max(worstRing, sum)
		end
	end
	check(
		quality
			.. " : falaises + decor de la fenetre + horizon <= "
			.. Scenery.Budgets[quality].Parts
			.. " (pire "
			.. (worstRing + hParts)
			.. ")",
		worstRing + hParts <= Scenery.Budgets[quality].Parts and per > 0
	)
	-- les falaises ne mangent pas tout le budget : il reste de quoi poser la plaine
	local q = Canyon.Quality[quality]
	local wallsPerSeg = 2 * q.Slices * (q.Tiers + 1)
	check(quality .. " : falaises <= 65 % du budget d'un segment", wallsPerSeg <= per * 0.65)
end

print(string.format("canyon : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
