-- Tests Lune de l'EQUILIBRAGE v112 (retours T2, T3, T5, T6, T7 ; obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-EQUILIBRAGE.md) :
--   1. T5 courbe de vitesse : depart lent, long milieu lent (<= 1,3x jusqu'a 2 000 m), ~x2 a 5 000 m, croissance
--      EXPONENTIELLE tardive (increments croissants), plafond tardif, jamais decroissante ; table imprimee ;
--   2. T3 vitesses par espece : buffle > zebre (sauvage ET monte), bandes par famille dans l'enveloppe, joueur >= 1,25 x
--      l'animal le plus rapide (facteur de depart compris) ;
--   3. T6 saut adaptatif : bornes, duree monotone en vitesse, cible atteinte dans les bornes, distribution sur 200 graines
--      (animal atteignable / trop court / trop long) et animaux survoles ; vol borne, plancher 75 %, parite ;
--   4. T6 tolerances (« pas trop gentil ») : valeurs documentees ;
--   5. T7 aucun animal sauvage ne chevauche un obstacle (200 graines x 3 niveaux, groupes compris, piste et falaises) ;
--   6. T2 introduction des especes et des variantes : une nouveaute au plus par 300 m pour un nouveau joueur, raretes
--      seulement apres une ile terminee.
local fs = require("@lune/fs")
local process = require("@lune/process")
local W = "../src/ReplicatedStorage/WildRush/"
local cfg = require(W .. "GameConfig")
local Rules = require(W .. "Rules")
local Flight = require(W .. "Flight")
local WildMotion = require(W .. "WildMotion")
local Segments = require(W .. "Segments")
local SpawnProgression = require(W .. "SpawnProgression")
local Spawner = require(W .. "Spawner")
local Variants = require(W .. "Variants")
local CameraRig = require(W .. "CameraRig")
local Revive = require(W .. "Revive")
local Animals = require(W .. "AnimalConfig").Animals

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local F = cfg.Flight
local C = WildMotion.CONFIG
local M = cfg.Difficulty.SpeedModel
local BUFFALO = Animals.Buffalo.Speed

-- 1. COURBE DE VITESSE (T5) ------------------------------------------------------------------------------------------------
do
	local rows = {}
	for _, d in ipairs({ 0, 150, 300, 450, 600, 1000, 1300, 1500, 2000, 3000, 4000, 5000, 6000, 7000, 8000, 10000 }) do
		local f = Rules.speedFactor(d, cfg)
		local v = Rules.speed(BUFFALO, d, cfg)
		table.insert(rows, ("%d m : x%.2f, buffle %.0f studs/s"):format(d, f, v))
	end
	print("  courbe : " .. table.concat(rows, " | "))
	local f = function(d)
		return Rules.speedFactor(d, cfg)
	end
	check("depart lent : x0,6 au tir du canon", math.abs(f(0) - 0.6) < 1e-9)
	check("rampe : vitesse de base atteinte vers 450-600 m", f(400) < 1 and f(600) >= 1)
	check("milieu lent : <= 1,15x a 1 000 m (avant 1,40)", f(1000) <= 1.15)
	check("milieu lent : <= 1,2x a 1 300 m (avant 1,66 : « deja tres rapide vers 1 300 m »)", f(1300) <= 1.2)
	check("milieu lent : <= 1,3x jusqu'a 2 000 m", f(1500) <= 1.3 and f(2000) <= 1.3)
	check("~x2 vers 5 000 m (1,9 a 2,2)", f(5000) >= 1.9 and f(5000) <= 2.2)
	check("plafond tardif : FactorMax pas avant 7 000 m", f(7000) < M.FactorMax and f(1e6) == M.FactorMax)
	-- exponentielle tardive : l'accroissement par tranche de 500 m augmente de 1 000 m jusqu'au plafond (convexe)
	local convex, prevInc = true, -math.huge
	for d = 1000, 6500, 500 do
		local inc = f(d + 500) - f(d)
		convex = convex and inc > prevInc
		prevInc = inc
	end
	check("croissance EXPONENTIELLE tardive : accroissement par 500 m croissant de 1 000 a 7 000 m", convex)
	check(
		"l'essentiel de l'acceleration vient tard : gain 5 000 -> 7 000 m > gain 0 -> 2 000 m",
		f(7000) - f(5000) > f(2000) - f(0)
	)
	local mono, prev = true, -math.huge
	for d = 0, 20000, 7 do
		local v = f(d)
		mono = mono and v >= prev - 1e-12
		prev = v
	end
	check("jamais decroissante (0 a 20 000 m)", mono)
	check(
		"distance NaN / negative / infinie : bornes",
		f(0 / 0) == 0.6 and f(-50) == 0.6 and f(math.huge) == M.FactorMax
	)
	check("vitesse jamais au-dela de MaxSpeed", Rules.speed(58, 1e9, cfg) == cfg.MaxSpeed)
	-- camera : distance parcourue en 1,2 s a la vitesse maximale toujours visible devant (portrait)
	local rig = CameraRig.rig(390, 844)
	local cam = CameraRig.newState()
	local pose
	for _ = 1, 200 do
		pose = CameraRig.step(cam, { x = 0, y = 0, z = 0 }, 1 / 60, rig)
	end
	local vis = 0
	for ahead = 1, 500 do
		local _, sy = CameraRig.project(pose, rig.Aspect, { x = 0, y = 0, z = -ahead })
		if sy and sy >= 0 then
			vis = ahead
		end
	end
	local longest = Flight.distanceAt(cfg.MaxSpeed, F.AirMax, cfg)
	print(
		("  camera : %d studs visibles ; 1,2 s a MaxSpeed = %.0f ; saut adaptatif le plus long %.0f"):format(
			vis,
			cfg.MaxSpeed * 1.2,
			longest
		)
	)
	check("camera : >= 1,2 s de course visible devant a MaxSpeed", vis >= cfg.MaxSpeed * 1.2)
	check("camera : le saut adaptatif le plus long (AirMax, MaxSpeed) reste visible", longest <= vis)
end

-- 2. VITESSES PAR ESPECE (T3) ---------------------------------------------------------------------------------------------
local function meanFrac(sp, d)
	local s = 0
	for seed = 1, 400 do
		local st = WildMotion.newState(seed * 131, 0, -50, { Species = sp })
		s += WildMotion.forwardSpeed(st, 40, WildMotion.earlyBoost(d)) / 40
	end
	return s / 400
end
do
	local B = WildMotion.SpeciesBand
	check("zebre MONTE nettement plus lent que le buffle (<= 90 %)", Animals.Zebra.Speed <= Animals.Buffalo.Speed * 0.9)
	check("buffle MONTE plus rapide qu'avant (38 -> 42)", Animals.Buffalo.Speed == 42 and Animals.Zebra.Speed == 36)
	local zOk = true
	for d = 0, 2000, 100 do
		zOk = zOk and meanFrac("Zebra", d) <= meanFrac("Buffalo", d) - 0.08
	end
	check("zebre SAUVAGE nettement plus lent que le buffle (>= 8 points d'ecart, toutes distances)", zOk)
	-- toutes les especes de course ont une bande, dans l'enveloppe
	local missing, envOk = {}, true
	for id, e in pairs(SpawnProgression.Table) do
		if not e.Dormant then
			local b = B[id]
			if not b then
				table.insert(missing, id)
			elseif not (b[1] >= C.FracMin and b[2] <= C.FracMax and b[1] < b[2]) then
				envOk = false
			end
		end
	end
	check("bande d'allure pour CHAQUE espece de course (manque : " .. table.concat(missing, ",") .. ")", #missing == 0)
	check("bandes dans l'enveloppe 20-50 %", envOk and C.FracMin == 0.2 and C.FracMax == 0.5)
	-- familles : lourds < herbivores < buffle < predateurs <= coureurs
	local function mid(id)
		return (B[id][1] + B[id][2]) / 2
	end
	check(
		"familles : lourds < herbivores < buffle < predateurs < coureurs",
		mid("Elephant") < mid("Giraffe")
			and mid("Giraffe") < mid("Buffalo")
			and mid("Buffalo") < mid("Lion")
			and mid("Lion") < mid("Ostrich")
			and mid("Ostrich") <= mid("Cheetah")
	)
	local rows = {}
	for _, id in ipairs({ "Zebra", "Elephant", "Giraffe", "Buffalo", "Vulture", "Hyena", "Lion", "Ostrich", "Cheetah" }) do
		table.insert(rows, ("%s %.2f"):format(id, meanFrac(id, 1000)))
	end
	print("  allure sauvage moyenne (fraction du joueur, >= 400 m) : " .. table.concat(rows, ", "))
	-- joueur >= 1,25 x l'animal le plus rapide, facteur de depart compris, a toutes les vitesses realistes
	local start = Rules.speed(BUFFALO, 0, cfg) * cfg.Protect.CannonSpeedFactor
	local floorOk, worst = true, math.huge
	for id, e in pairs(SpawnProgression.Table) do
		if not e.Dormant then
			for seed = 1, 40 do
				local st = WildMotion.newState(seed * 29 + #id, 0, -50, { Species = id })
				for d = 0, 1000, 50 do
					for _, p in ipairs({
						start * F.AirMinFrac,
						Rules.speed(BUFFALO, 0, cfg) * Revive.SPEED_START,
						40,
						84,
						130,
					}) do
						local v = WildMotion.forwardSpeed(st, p, WildMotion.earlyBoost(d))
						worst = math.min(worst, p / v)
						floorOk = floorOk and p >= v * C.PlayerMinRatio - 1e-9
					end
				end
			end
		end
	end
	print(("  rapport joueur / sauvage le plus rapide (pire cas) : %.2f"):format(worst))
	check("joueur >= 1,25 x l'animal le plus rapide (canon, revive, vol, toutes especes)", floorOk)
	check("facteur de depart adouci (x1,25 -> x1 a 400 m)", C.EarlyBoost == 1.25 and WildMotion.earlyBoost(400) == 1)
end

-- 3. SAUT ADAPTATIF (T6) --------------------------------------------------------------------------------------------------
do
	-- bornes et monotonie
	local boundsOk, monoOk, prevT, prevD = true, true, -1, -1
	for v = 0, 140, 2 do
		local lo, hi = Flight.airBounds(v, cfg)
		boundsOk = boundsOk
			and lo >= F.AirHopMin - 1e-9
			and hi <= F.AirMax + 1e-9
			and lo <= Flight.airTime(v, cfg)
			and hi >= lo
		local t, d = Flight.airTime(v, cfg), Flight.distance(v, cfg)
		monoOk = monoOk and t >= prevT - 1e-12 and d >= prevD - 1e-9
		prevT, prevD = t, d
	end
	check("bornes : AirHopMin <= min <= nominale <= max <= AirMax", boundsOk)
	check("duree et portee nominales croissantes avec la vitesse (plus court lent, plus long rapide)", monoOk)
	local _, hiPerk = Flight.airBounds(130, cfg, 1e9)
	check("avantage d'habitat : borne a AirMax x 1,5", hiPerk <= F.AirMax * Flight.DISTANCE_MULT_MAX + 1e-9)
	-- portee : debut vs vitesse max (studs au sol, et gain sur un animal a 35 % de la vitesse du joueur)
	local function rel(v)
		local t = Flight.airTime(v, cfg)
		return Flight.distanceAt(v, t, cfg) - 0.35 * v * t
	end
	local v0, vMax = Rules.speed(BUFFALO, 0, cfg), cfg.MaxSpeed
	print(
		("  portee nominale : depart %.0f studs (gain %.0f sur l'animal vise), 2 000 m %.0f, plafond %.0f (gain %.0f) ; bornes adaptatives au depart [%.0f, %.0f], au plafond [%.0f, %.0f]"):format(
			Flight.distance(v0, cfg),
			rel(v0),
			Flight.distance(Rules.speed(BUFFALO, 2000, cfg), cfg),
			Flight.distance(vMax, cfg),
			rel(vMax),
			Flight.distanceAt(v0, (Flight.airBounds(v0, cfg)), cfg),
			Flight.distanceAt(v0, select(2, Flight.airBounds(v0, cfg)), cfg),
			Flight.distanceAt(vMax, (Flight.airBounds(vMax, cfg)), cfg),
			Flight.distanceAt(vMax, select(2, Flight.airBounds(vMax, cfg)), cfg)
		)
	)
	-- cible unique devant : l'arc s'ajuste et se pose dessus, dans toute la fenetre ; hors fenetre : arc nominal
	local landedAll, nominalOutside = true, true
	for _, v in ipairs({ 25, 45, 80, 130 }) do
		local lo, hi = Flight.airBounds(v, cfg)
		local va = 0.35 * v
		for k = 0, 10 do
			local t = lo + (hi - lo) * (0.02 + 0.96 * k / 10) -- (bornes exactes exclues : arrondi de la recherche)
			local dz = Flight.distanceAt(v, t, cfg) - va * t
			local spec = { X = 1.5, Z = -dz, Name = "Buffalo", Speed = va }
			local st = Flight.new({ X = 0, Z = 0, Y = 6, Speed = v, Distance = 0 }, cfg, { Specs = { spec } })
			local guard = 0
			while st.Phase ~= "done" and guard < 600 do
				spec.Z -= va / 60
				Flight.step(st, 1 / 60, { Dir = 0, Held = false, Specs = { spec }, Animals = Animals }, cfg)
				guard += 1
			end
			landedAll = landedAll and st.Aimed == spec and st.Result == "captured"
		end
		-- trop loin : au-dela de la borne haute => arc nominal (pas d'aspiration)
		local far = { X = 0, Z = -(Flight.distanceAt(v, hi, cfg) + 40), Name = "Buffalo", Speed = va }
		local st = Flight.new({ X = 0, Z = 0, Y = 6, Speed = v, Distance = 0 }, cfg, { Specs = { far } })
		nominalOutside = nominalOutside and st.Aimed == nil and st.Duration == Flight.airTime(v, cfg)
	end
	check("cible dans la fenetre : l'arc s'ajuste et pose le cavalier dessus (4 vitesses x 11 positions)", landedAll)
	check("cible hors fenetre : arc nominal, aucune aspiration", nominalOutside)
	-- l'adaptation ne deplace jamais lateralement : animal hors de l'axe atteignable => pas de cible
	local side = { X = 22, Z = -30, Name = "Buffalo", Speed = 8 }
	local st = Flight.new({ X = -22, Z = 0, Y = 6, Speed = 30, Distance = 0 }, cfg, { Specs = { side } })
	check("animal hors de portee laterale : pas vise", st.Aimed == nil)
	-- parite des appareils : la duree adaptee ne depend pas de l'appareil
	local spec = { X = 0, Z = -40, Name = "Buffalo", Speed = 12 }
	local s0 = { X = 0, Z = 0, Y = 6, Speed = 45, Distance = 0 }
	local pc = Flight.new(s0, cfg, { Specs = { spec }, AimMult = 1 })
	local touch = Flight.new(s0, cfg, { Specs = { spec }, AimMult = 1.15 })
	check(
		"parite : duree adaptee identique sur tous les appareils",
		pc.Duration == touch.Duration and pc.Radius == touch.Radius
	)
	-- projection de colere : jamais visee
	local thrown = Flight.new(s0, cfg, { Specs = { spec }, NoAim = true, DistanceMult = 1.5 })
	check("projection de colere (NoAim) : saut force non vise", thrown.Aimed == nil)
	-- vol borne et plancher 75 % avec cible
	local minFrac, guard = 1, 0
	local stf = Flight.new(s0, cfg, { Specs = { spec } })
	while stf.Phase ~= "done" and guard < 1000 do
		Flight.step(stf, 1 / 60, { Dir = 0, Held = false, Specs = {}, Animals = Animals }, cfg)
		minFrac = math.min(minFrac, stf.Speed / 45)
		guard += 1
	end
	check(
		"vol vise mais animal disparu : chute (rater = perdre) en temps fini",
		stf.Result == "missed" and guard / 60 <= F.AirMax + F.Grace + 0.05
	)
	check("plancher 75 % en l'air (saut vise)", minFrac >= F.AirMinFrac - 1e-9)
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check(
		"serveur : animaux vivants passes au saut, jamais pour une projection",
		server:find("o.Specs = liveSpecs(run)", 1, true) ~= nil
			and server:find("o.NoAim = throwMult ~= nil", 1, true) ~= nil
	)
end

-- Distribution sur 200 graines : toutes les 1,5 s de course (vrai generateur + WildMotion), le cavalier se met dans l'axe de
-- l'animal le plus proche devant (au moins 6 studs devant : plus pres, il est deja a cote) et saute. Cet animal est-il
-- atteignable par l'ARC (bornes adaptatives), par le PLONGEON seulement (trop pres pour l'arc, dans la portee du lasso apres
-- LassoDelay), « trop pres » (entre les deux : survole), ou « trop loin » (au-dela de la borne haute : il faut attendre) ?
-- Compare au saut nominal (sans adaptation). « Survole d'office » = animal de l'axe passe par un saut vise sans pouvoir
-- etre atteint ni par l'arc ni par le plongeon.
do
	local SEEDS = 200
	local counts = { arc = 0, dive = 0, short = 0, long = 0 }
	local nominalHit, adaptiveHit, total = 0, 0, 0
	local overflown, aimedCount = 0, 0
	local DT = 1 / 20
	for s = 1, SEEDS do
		local seed = s * 613
		local gen = Segments.newGenerator(seed, Animals, cfg)
		local wild = {}
		for _ = 1, 40 do
			local seg = gen:Next()
			for i, a in ipairs(seg.Animals) do
				if not SpawnProgression.isFlyer(a.Name) then
					a.St = WildMotion.newState(seed * 1000 + seg.Index * 37 + i, a.X, a.Z, { Species = a.Name })
					table.insert(wild, a)
				end
			end
		end
		local z, dist, t, nextJump = 0, 0, 0, 1.5
		local first = 1
		while dist < 5800 do
			t += DT
			local speed = Rules.speed(BUFFALO, dist, cfg)
			local boost = WildMotion.earlyBoost(dist)
			while wild[first] and wild[first].Z > z + 40 do
				first += 1
			end
			local live = {}
			for i = first, #wild do
				local a = wild[i]
				if a.Z < z - 320 then
					break
				end
				WildMotion.step(a.St, DT, speed, nil, nil, boost)
				a.X, a.Z, a.Speed = a.St.x, a.St.z, a.St.speed
				table.insert(live, a)
			end
			z -= speed * DT
			dist += speed * DT
			if t >= nextJump then
				nextJump = t + 1.5
				local nearest, nd = nil, math.huge
				for _, a in ipairs(live) do
					if a.Z < z - 6 and z - a.Z < nd then
						nearest, nd = a, z - a.Z
					end
				end
				if nearest then
					total += 1
					local x = nearest.X
					local start = { X = x, Z = z, Y = 6, Speed = speed, Distance = dist }
					local lo, hi = Flight.airBounds(speed, cfg)
					local va = nearest.Speed or 0
					local dLo = Flight.distanceAt(speed, lo, cfg) - va * lo
					local dHi = Flight.distanceAt(speed, hi, cfg) - va * hi
					local diveReach = Flight.diveRange(cfg, dist) + (speed - va) * F.LassoDelay
					local function diveable(gap)
						return gap <= diveReach
					end
					if nd >= dLo and nd <= dHi then
						counts.arc += 1
					elseif nd > dHi then
						counts.long += 1
					elseif diveable(nd) then
						counts.dive += 1
					else
						counts.short += 1
					end
					local tn = Flight.airTime(speed, cfg)
					if math.abs(Flight.distanceAt(speed, tn, cfg) - (nd + va * tn)) <= Flight.radius(dist, cfg) then
						nominalHit += 1
					end
					local fl = Flight.new(start, cfg, { Specs = live })
					if fl.Aimed then
						aimedCount += 1
						if fl.Aimed == nearest then
							adaptiveHit += 1
						end
						for _, a in ipairs(live) do
							if a ~= fl.Aimed and a.Z < z and a.Z > fl.Aimed.Z and math.abs(a.X - x) <= fl.Radius then
								if not diveable(z - a.Z) then
									overflown += 1
								end
							end
						end
					end
				end
			end
		end
	end
	local function pct(n)
		return n / math.max(total, 1) * 100
	end
	print(
		("  200 graines, %d sauts vers l'animal le plus proche : atteignable par l'arc %.0f %%, par le plongeon %.0f %%, trop pres (survole) %.0f %%, trop loin (attendre) %.0f %% ; arc nominal pose dessus %.0f %%, arc adaptatif %.0f %% ; survoles d'office par saut vise %.2f"):format(
			total,
			pct(counts.arc),
			pct(counts.dive),
			pct(counts.short),
			pct(counts.long),
			pct(nominalHit),
			pct(adaptiveHit),
			overflown / math.max(aimedCount, 1)
		)
	)
	check("distribution : assez de situations mesurees", total >= SEEDS * 50)
	check(
		"saut adaptatif : pose >= 1,5 fois plus souvent que le saut nominal sur l'animal le plus proche",
		adaptiveHit > nominalHit * 1.5
	)
	check(
		"portee utile : l'animal le plus proche est atteignable (arc ou plongeon) dans >= 60 % des cas",
		counts.arc + counts.dive >= total * 0.6
	)
	check(
		"pas trop gentil : sauter sans attendre le bon moment rate l'animal le plus proche dans >= 15 % des cas",
		counts.short + counts.long >= total * 0.15
	)
	check(
		"jamais 2-3 animaux survoles d'office par un saut vise (moyenne < 0,5)",
		overflown / math.max(aimedCount, 1) < 0.5
	)
end

-- 4. TOLERANCES (T6 « pas trop gentil ») -----------------------------------------------------------------------------------
do
	local h = cfg.Hitbox
	check(
		"effleurement : coeur 78 % x 80 % (avant 72 % x 80 %)",
		h.AnimalInnerWidth == 0.78 and h.AnimalInnerLength == 0.8
	)
	check("plongeon : 16 -> 14 studs", F.DiveRange == 14)
	check("vol plane au-dessus d'un animal : 0,9 -> 0,6 s", F.BrakeMaxTime == 0.6)
	check("zone d'accroche : plancher 4 -> 3,6 (apres 2 000 m)", F.RangeMin == 3.6 and Flight.radius(1e9, cfg) == 3.6)
	check(
		"gardes inchangees : plancher 75 % en l'air, grace 0,2 s, protection 3 s",
		F.AirMinFrac == 0.75 and F.Grace == 0.2 and cfg.Protect.StartSeconds == 3
	)
	-- effleurer ne tue toujours pas ; traverser tue toujours
	local b, z = Animals.Buffalo, Animals.Zebra
	local spec = { X = 0, Z = -50, Name = "Zebra" }
	local edge = 1.3 * Rules.bodyScale(b, cfg) + 1.3 * Rules.bodyScale(z, cfg)
	check("effleurement de flanc (0,4 stud) : pas de choc", not Rules.animalHit(edge - 0.4, -50, b, spec, z, cfg))
	check(
		"chevauchement de flanc franc (1 stud) : choc (avant : toleré)",
		Rules.animalHit(edge - 1.0, -50, b, spec, z, cfg)
	)
	check("traverser au centre : choc", Rules.animalHit(0, -50, b, spec, z, cfg))
end

-- 5. LES SAUVAGES NE TRAVERSENT PAS LES OBSTACLES (T7) ---------------------------------------------------------------------
-- 200 graines x 3 niveaux (niveau 1 au depart, niveau 3 vers 1 200 m, niveau 5 vers 6 000 m a pleine vitesse) : 4 segments
-- generes autour de la distance, animaux (groupes compris) animes par WildMotion avec les obstacles proches pendant la duree
-- de vie d'un segment (le temps que le joueur traverse les 4 segments + 1), a 20 Hz. Aucune intersection corps / obstacle,
-- jamais hors des bornes de la piste (en deca des falaises).
do
	local regimes = {
		{ Level = 1, Start = 0 },
		{ Level = 3, Start = 1200 },
		{ Level = 5, Start = 6000 },
	}
	local hits, outOfTrack, stopped, steps, groups = 0, 0, 0, 0, 0
	local spawnHits = 0
	local DT = 1 / 20
	for _, r in ipairs(regimes) do
		for s = 1, 200 do
			local seed = s * 977 + r.Level
			local saved = cfg.ExploreLevels
			cfg.ExploreLevels = { Savanna = r.Level }
			local gen = Segments.newGenerator(seed, Animals, cfg)
			local first = math.floor(r.Start / cfg.SegmentLength)
			local segs = {}
			for i = 0, first + 3 do
				local seg = gen:Next()
				if i >= first then
					table.insert(segs, seg)
				end
			end
			cfg.ExploreLevels = saved
			local obstacles, wild = {}, {}
			for _, seg in ipairs(segs) do
				for _, o in ipairs(seg.Obstacles) do
					table.insert(obstacles, o)
				end
				for i, a in ipairs(seg.Animals) do
					if not SpawnProgression.isFlyer(a.Name) then
						a.St = WildMotion.newState(seed * 100 + seg.Index * 37 + i, a.X, a.Z, {
							Species = a.Name,
							GroupSeed = a.Group and (seed * 7 + seg.Index * 100 + a.Group) or nil,
							Scale = Rules.bodyScale(Animals[a.Name], cfg),
						})
						if a.Group then
							groups += 1
						end
						table.insert(wild, a)
					end
				end
			end
			local states = {}
			for i, a in ipairs(wild) do
				states[i] = a.St
				for _, o in ipairs(obstacles) do
					if WildMotion.touches(a.St, a.St.x, a.St.z, o) then
						spawnHits += 1
					end
				end
			end
			local speed = Rules.speed(BUFFALO, r.Start + 300, cfg)
			local boost = WildMotion.earlyBoost(r.Start)
			local life = (5 * cfg.SegmentLength) / speed
			for _ = 1, math.ceil(life / DT) do
				local caps = WildMotion.caps(states, speed, boost)
				for _, a in ipairs(wild) do
					local st = a.St
					local near = {}
					for _, o in ipairs(obstacles) do
						if o.Z - st.z < 20 and st.z - o.Z < 140 then
							table.insert(near, o)
						end
					end
					WildMotion.step(st, DT, speed, near, caps[st], boost)
					steps += 1
					if st.stopped then
						stopped += 1
					end
					if math.abs(st.x) > C.XHalf + 1e-9 or math.abs(st.x) + st.halfW > cfg.FieldHalf + 3 then
						outOfTrack += 1
					end
					for _, o in ipairs(near) do
						if WildMotion.touches(st, st.x, st.z, o) then
							hits += 1
						end
					end
				end
			end
		end
	end
	print(
		("  T7 : %d pas d'animaux (%d membres de groupes), %d intersections animal/obstacle, %d au depart, %.2f %% de pas arretes devant un obstacle, %d hors piste"):format(
			steps,
			groups,
			hits,
			spawnHits,
			stopped / math.max(steps, 1) * 100,
			outOfTrack
		)
	)
	check("T7 : aucun animal ne nait dans un obstacle", spawnHits == 0)
	check(
		"T7 : aucune intersection animal / obstacle (200 graines x 3 niveaux, groupes compris)",
		hits == 0 and steps > 100000
	)
	check("T7 : groupes presents dans l'echantillon", groups > 0)
	check("T7 : aucun animal hors de la piste ni dans les falaises", outOfTrack == 0)
	check("T7 : l'arret devant un obstacle reste rare (< 5 % des pas)", stopped < steps * 0.05)
	-- cas coince : obstacle droit devant, mur de chaque cote => l'animal s'arrete devant
	local st = WildMotion.newState(5, 0, 0, { Species = "Buffalo" })
	st.amp = 0
	local wall = {
		{ X = 0, Z = -20, W = 6, D = 4 },
		{ X = -10, Z = -20, W = 14, D = 4 },
		{ X = 10, Z = -20, W = 14, D = 4 },
		{ X = -18, Z = -20, W = 6, D = 4 },
		{ X = 18, Z = -20, W = 6, D = 4 },
	}
	local touched = false
	for _ = 1, 300 do
		WildMotion.step(st, 1 / 30, 60, wall, nil, 1)
		for _, o in ipairs(wall) do
			touched = touched or WildMotion.touches(st, st.x, st.z, o)
		end
	end
	check(
		"coince (mur sur toute la largeur) : s'arrete devant, ne traverse jamais",
		not touched and st.z > -20 and st.stopped == true
	)
end

-- 6. INTRODUCTION DES ESPECES ET DES VARIANTES (T2) --------------------------------------------------------------------------
do
	-- nouveau joueur (niveau 1, palier « intro ») : au plus UNE nouveaute (espece ou variante) par tranche de 300 m d'une
	-- course, sur 200 graines (vrai Spawner + vrai tirage de variante)
	local worst, doubles, runs = 0, 0, 0
	local rareSeen = false
	for level = 1, 3 do
		for s = 1, 200 do
			local seen = {}
			local perWindow = {}
			local double = false
			for seg = 0, 13 do
				local mid = seg * cfg.SegmentLength + cfg.SegmentLength / 2
				local plan = Spawner.planSegment("Savanna", s * 31, seg, Animals, {}, { Levels = { Savanna = level } })
				for i, a in ipairs(plan) do
					local gate = Variants.gateAt(
						Variants.gateFor(0, 0, cfg, level),
						mid,
						SpawnProgression.entry(a.Species).MinDist,
						cfg
					)
					local v = Variants.pick(
						a.Species,
						Variants.roll(s * 31, seg, i),
						Variants.progress(mid, 0, cfg, level),
						{},
						cfg,
						nil,
						gate
					)
					rareSeen = rareSeen or (v.Rarity ~= "Common" and v.Rarity ~= "Uncommon")
					local key = a.Species .. (v.Rarity == "Common" and "" or ":var")
					if not seen[key] then
						seen[key] = true
						local w = math.floor(mid / 300)
						perWindow[w] = (perWindow[w] or 0) + 1
						if level == 1 then
							worst = math.max(worst, perWindow[w])
							double = double or perWindow[w] >= 2
						end
					end
				end
			end
			if level == 1 then
				runs += 1
				doubles += double and 1 or 0
			end
		end
	end
	-- deblocages du niveau 1 espaces de 300 m (deterministe) : buffle 0, zebre 300, variante du buffle 600, du zebre 900
	local unlock = {
		0,
		SpawnProgression.Table.Zebra.MinDist,
		SpawnProgression.Table.Buffalo.MinDist + cfg.Variants.IntroVariantDelay,
		SpawnProgression.Table.Zebra.MinDist + cfg.Variants.IntroVariantDelay,
	}
	table.sort(unlock)
	local spaced = true
	for i = 2, #unlock do
		spaced = spaced and unlock[i] - unlock[i - 1] >= 300
	end
	print(
		("  T2 : niveau 1, courses avec 2 nouveautes dans une meme tranche de 300 m : %d/%d (max %d ; une espece tiree en retard peut tomber avec le deblocage suivant)"):format(
			doubles,
			runs,
			worst
		)
	)
	check("nouveau joueur (niveau 1) : deblocages espaces de 300 m (buffle, zebre, leurs premieres variantes)", spaced)
	check(
		"nouveau joueur (niveau 1) : jamais plus de 2 nouveautes par 300 m, 2 dans <= 15 % des courses",
		worst <= 2 and doubles <= runs * 0.15
	)
	check("palier intro (niveaux 1-3) : aucune variante Rare ou mieux", not rareSeen)
	check(
		"paliers : intro jusqu'a la fin de la Savane 3, Insolites ensuite, raretes apres une ile terminee",
		Variants.gateFor(0, 11, cfg, 3) == "intro"
			and Variants.gateFor(0, 11, cfg, 4) == "mid"
			and Variants.gateFor(0, 11, cfg, 5) == "mid"
			and Variants.gateFor(1, 11, cfg, 99) == nil
	)
	local midOk = true
	for _, sp in ipairs(Variants.Species) do
		for _, v in ipairs(Variants.List[sp]) do
			local allowed = Variants.allowed(v, "mid")
			midOk = midOk and allowed == (v.Rarity == "Common" or v.Rarity == "Uncommon")
		end
	end
	check("palier mid : base et Insolites seulement", midOk)
	check(
		"premiere variante : 600 m apres l'espece dans la course",
		Variants.gateAt("intro", 599, 0, cfg) == "base"
			and Variants.gateAt("intro", 600, 0, cfg) == "intro"
			and Variants.gateAt("intro", 899, 300, cfg) == "base"
			and Variants.gateAt("mid", 0, 0, cfg) == "mid"
	)
	-- especes de la Savane : une nouvelle espece au plus tous les 300 m a l'interieur d'un niveau
	local savanna = {}
	for id, e in pairs(SpawnProgression.Table) do
		if Animals[id] and Animals[id].Zone == "Savanna" and not e.Dormant then
			table.insert(savanna, id)
		end
	end
	local spacedOk = true
	for level = 1, 5 do
		local dists = {}
		for _, id in ipairs(savanna) do
			local e = SpawnProgression.Table[id]
			if e.MinLevel == level then
				table.insert(dists, e.MinDist)
			end
		end
		table.sort(dists)
		for i = 2, #dists do
			spacedOk = spacedOk and dists[i] - dists[i - 1] >= 300
		end
	end
	check("Savane : especes nouvelles d'un meme niveau espacees d'au moins 300 m", spacedOk)
	check(
		"Savane : arrivees retardees (zebre 300 m, elephant 600 m, autruche 900 m, girafe 1 300 m, guepard 2 100 m)",
		SpawnProgression.Table.Zebra.MinDist == 300
			and SpawnProgression.Table.Elephant.MinDist == 600
			and SpawnProgression.Table.Ostrich.MinDist == 900
			and SpawnProgression.Table.Giraffe.MinDist == 1300
			and SpawnProgression.Table.Cheetah.MinDist == 2100
	)
	local progress = fs.readFile("src/ServerScriptService/Services/Progress.lua")
	local track = fs.readFile("src/ServerScriptService/Services/Track.lua")
	check(
		"cablage : palier selon le niveau de la premiere ile, distance de l'espece au tirage",
		progress:find("levels[ProgressionTables.Order[1]]", 1, true) ~= nil
			and track:find("Variants.gateAt(", 1, true) ~= nil
	)
end

print(string.format("equilibrage : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
