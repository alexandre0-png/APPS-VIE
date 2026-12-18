-- Tests Lune de la DIFFICULTE (regles R10, R11) : courbe de vitesse selon la distance (depart lent ; equilibrage v112 :
-- long milieu lent puis exponentielle tardive jusqu'au plafond, detail dans equilibrage.luau), zone d'accroche du lasso qui
-- retrecit (9 -> ~4,5 studs a 2 000 m, puis 3,6 vers 8 000 m), rangees d'obstacles plus rapprochees avec la distance. Simulation : un bot PARFAIT (connait le chemin libre, reagit sans delai) passe 5 000 m ;
-- un bot HUMAIN (ne voit que ce qui est a l'ecran, reagit en 0,35 s, choisit le couloir libre le plus proche) meurt avant
-- 5 000 m. Logique PURE (GameConfig.Difficulty, Rules, Flight, Segments en lecture, CameraRig).
local process = require("@lune/process")
local cfg = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")
local Flight = require("../src/ReplicatedStorage/WildRush/Flight")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")
local CameraRig = require("../src/ReplicatedStorage/WildRush/CameraRig")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local animals = AnimalConfig.Animals
local D = cfg.Difficulty
local base = animals.Buffalo.Speed

-- 1. Courbe de vitesse : documentee, monotone, bornee
check("table Difficulty documentee dans GameConfig", type(D) == "table" and type(D.SpeedModel) == "table")
check("depart lent : 60 % de la vitesse de base", math.abs(Rules.speedFactor(0, cfg) - 0.6) < 1e-9)
-- equilibrage v112 (T5) : « deja tres rapide vers 1 300 m » : l'ancien plafond 2,2x a 2 000 m devient <= 1,3x a 2 000 m,
-- et le plafond (FactorMax) n'est atteint que vers 8 000 m
check("milieu lent : <= 1,3x a 2 000 m", Rules.speedFactor(2000, cfg) <= 1.3)
check(
	"plafond FactorMax atteint tard (>= 7 500 m) et tenu au-dela",
	Rules.speedFactor(7500, cfg) < D.SpeedModel.FactorMax
		and Rules.speedFactor(300000, cfg) == D.SpeedModel.FactorMax
		and Rules.speedFactor(1e9, cfg) == D.SpeedModel.FactorMax
)
local prev, mono = -math.huge, true
for d = 0, 12000, 5 do
	local f = Rules.speedFactor(d, cfg)
	mono = mono and f >= prev - 1e-12
	prev = f
end
check("vitesse monotone croissante avec la distance", mono)
check(
	"distance negative / NaN : facteur de depart",
	Rules.speedFactor(-50, cfg) == 0.6 and Rules.speedFactor(0 / 0, cfg) == 0.6
)
check(
	"vitesse jamais au-dela de MaxSpeed",
	Rules.speed(animals.Cheetah and animals.Cheetah.Speed or 58, 1e9, cfg) <= cfg.MaxSpeed
)
for name, a in pairs(animals) do
	check(name .. " : vitesse max sous MaxSpeed", Rules.speed(a.Speed, 1e9, cfg) <= cfg.MaxSpeed)
end
-- depart lent : ~15 s de rampe douce (temps pour atteindre la vitesse de base, a l'allure de la courbe)
do
	local t, d = 0, 0
	while Rules.speedFactor(d, cfg) < 1 and t < 120 do
		d += Rules.speed(base, d, cfg) * 0.05
		t += 0.05
	end
	check(string.format("rampe de depart douce : ~15 s avant la vitesse de base (%.1f s)", t), t >= 12 and t <= 22)
	-- R11 : changer de couloir (8 studs) dans les 3 premieres secondes est toujours possible
	check(
		"vitesse laterale : x1 au depart, au plus x1,2",
		Rules.lateralScale(0, cfg) == 1 and Rules.lateralScale(1e9, cfg) <= 1.2
	)
	local x, vel, steps = 0, 0, 0
	while x < cfg.LaneWidth and steps < 600 do
		x, vel = Rules.stepLateral(x, vel, 1, 1 / 60, cfg)
		steps += 1
	end
	check("depart : un couloir en moins de 3 s", steps / 60 < 3)
end

-- 2. Lasso : zone d'accroche qui retrecit, plancher
check("zone d'accroche : 9 au depart", Flight.radius(0, cfg) == 9)
check("zone d'accroche : ~4,5 a 2 000 m", math.abs(Flight.radius(2000, cfg) - 4.5) < 1e-6)
-- equilibrage v112 : la zone continue de retrecir apres 2 000 m (plancher 4 -> 3,6 vers 8 000 m : plus strict)
check("zone d'accroche : plancher 3,6 (vers 8 000 m)", Flight.radius(1e9, cfg) == 3.6)
check(
	"zone d'accroche : continue de retrecir apres 2 000 m",
	Flight.radius(5000, cfg) < Flight.radius(2000, cfg) and Flight.radius(7900, cfg) > 3.6
)
prev, mono = math.huge, true
for d = 0, 12000, 10 do
	local r = Flight.radius(d, cfg)
	mono = mono and r <= prev + 1e-12 and r >= 3.6
	prev = r
end
check("zone d'accroche : monotone decroissante, jamais sous 3,6", mono)
check("plongeon : retrecit dans la meme proportion", Flight.diveRange(cfg, 2000) < Flight.diveRange(cfg, 0))
-- equilibrage v112 : portee de depart 16 -> 14 (saut adaptatif ; tolerance resserree)
check(
	"plongeon : portee de depart = DiveRange (14)",
	Flight.diveRange(cfg, 0) == cfg.Flight.DiveRange and cfg.Flight.DiveRange == 14
)

-- 3. Densite : rangees plus rapprochees avec la distance
do
	local gen = Segments.newGenerator(7, animals, cfg)
	local early, late = {}, {}
	for _ = 1, 30 do
		local seg = gen:Next()
		for i = 2, #seg.Rows do
			local gap = seg.Rows[i - 1].Z - seg.Rows[i].Z
			if seg.Index < 3 then
				table.insert(early, gap)
			elseif seg.Index * cfg.SegmentLength >= 2000 then
				table.insert(late, gap)
			end
		end
	end
	local function mean(t)
		local s = 0
		for _, v in ipairs(t) do
			s += v
		end
		return s / math.max(#t, 1)
	end
	check(
		string.format("rangees plus rapprochees apres 2 000 m (%.0f -> %.0f)", mean(early), mean(late)),
		mean(late) < mean(early) - 10
	)
	check("ecart des rangees jamais sous MinRowSpacing", D.RowSpacingAt2000 >= cfg.MinRowSpacing)
end

-- 4. SIMULATION : bot parfait vs bot humain (temps de reaction 0,35 s)
-- Profondeur visible devant le cavalier (portrait 390x844, camera de course) : point le plus loin encore a l'ecran.
local function visibleAhead()
	local rig = CameraRig.rig(390, 844)
	local st = CameraRig.newState()
	local pose
	for _ = 1, 200 do
		pose = CameraRig.step(st, { x = 0, y = 0, z = 0 }, 1 / 60, rig)
	end
	local best = 0
	for ahead = 1, 400 do
		local _, sy = CameraRig.project(pose, rig.Aspect, { x = 0, y = 0, z = -ahead })
		if sy and sy >= 0 then
			best = ahead
		end
	end
	return best
end
local VIS = visibleAhead()
-- v98 (S5) : camera a 40 degres / champ 38 (images de reference) : ~250 studs visibles devant en portrait (avant 188) ; borne
-- haute recentree de 200 a 300 (le decor est construit >= 300 studs devant : Scenery.Ahead 2 x 150 ; serveur 3 x 150) et
-- borne basse relevee de 40 a 150 (saut le plus long + plongeon toujours visibles)
check(string.format("profondeur visible devant le cavalier raisonnable (%d studs)", VIS), VIS >= 150 and VIS <= 300)

local function simulate(seed: number, human: boolean, maxDist: number): number
	local gen = Segments.newGenerator(seed, animals, cfg)
	local obstacles, rows = {}, {}
	local generated = 0
	local function ensure(dist)
		while generated < dist + 400 do
			local seg = gen:Next()
			for _, o in ipairs(seg.Obstacles) do
				table.insert(obstacles, o)
			end
			for _, r in ipairs(seg.Rows) do
				table.insert(rows, r)
			end
			generated += cfg.SegmentLength
		end
	end
	local dt = 1 / 60
	local x, vel, z, dist = 0, 0, 0, 0
	local history = {} -- positions passees (perception retardee du bot humain)
	local REACT = 0.35
	local mountDef = animals.Buffalo
	local target = 0
	local firstObs = 1
	while dist < maxDist do
		ensure(dist)
		local speed = Rules.speed(base, dist, cfg)
		table.insert(history, z)
		local perceivedZ = z
		if human then
			local back = math.floor(REACT / dt)
			perceivedZ = history[math.max(1, #history - back)]
		end
		-- prochaine rangee pas encore franchie (vue a perceivedZ pour le bot humain)
		local row = nil
		for _, r in ipairs(rows) do
			if r.Z < z + 6 and (not human or r.Z >= perceivedZ - VIS) then
				row = r
				break
			end
		end
		if row then
			if human then
				-- position libre la plus proche de la sienne, d'apres les obstacles de cette rangee (rangees epaisses du
				-- lot B : obstacles decales et amas a moins de RowBand de la rangee ; corps reel + 0,3 de marge)
				local band = {}
				for _, o in ipairs(obstacles) do
					if math.abs(o.Z - row.Z) <= 6 then
						table.insert(band, o)
					end
				end
				local bestX, bestD = x, math.huge
				for i = -46, 46 do
					local cx = i / 2
					local clear = true
					for _, o in ipairs(band) do
						if math.abs(cx - o.X) < o.W / 2 + cfg.Hitbox.BodyHalfWidth + 0.3 then
							clear = false
							break
						end
					end
					if clear and math.abs(cx - x) < bestD then
						bestX, bestD = cx, math.abs(cx - x)
					end
				end
				target = bestX
			else
				target = Segments.laneX(row.PathLane, cfg)
			end
		end
		local delta = target - x
		local braking = vel * vel / (2 * cfg.LateralAccel * Rules.lateralScale(dist, cfg))
		local dir = 0
		if math.abs(delta) > 0.3 then
			if vel ~= 0 and (delta > 0) ~= (vel > 0) then
				dir = delta > 0 and 1 or -1
			elseif math.abs(delta) > braking + 0.3 then
				dir = delta > 0 and 1 or -1
			end
		end
		x, vel = Rules.stepLateral(x, vel, dir, dt, cfg, Rules.lateralScale(dist, cfg))
		z -= speed * dt
		dist += speed * dt
		while obstacles[firstObs] and obstacles[firstObs].Z > z + 20 do
			firstObs += 1
		end
		for i = firstObs, #obstacles do
			local o = obstacles[i]
			if o.Z < z - 20 then
				break
			end
			if Rules.obstacleHit(x, z, 0, o, cfg, mountDef) then
				return dist
			end
		end
	end
	return dist
end

do
	-- Fusion lot B (rangees epaisses, ecart mini 46) : le bot humain, qui choisit maintenant une position libre (et non
	-- plus un centre de couloir), survit parfois a 5 000 m. Le critere devient la probabilite de survie extrapolee :
	-- q = part des graines ou il passe 5 000 m ; survivre a 300 000 m = 60 troncons de 5 000 m => q^60 (independance des
	-- troncons supposee). Exige : bot parfait toujours >= 5 000 m ; bot humain mort avant 5 000 m sur au moins 1/3 des
	-- graines (CRITERE AFFAIBLI a la fusion : avant, 6/6), et q^60 < 1e-3.
	-- retours v103 (saut x1,4, tests/retours3course.luau) : 12 -> 200 graines (critere RENFORCE, memes seuils ; mesure a
	-- la base c95d5c9 : bot humain mort sur 92/200 graines, bot parfait >= 5 000 m sur les 200)
	-- EQUILIBRAGE v112 (T5 « le milieu doit etre lent, l'acceleration forte a la fin, exponentielle ») : entre 2 000 et
	-- 5 000 m la vitesse du buffle (42) est maintenant 54 -> 88 studs/s (avant : plafond 84 des 2 000 m). Mesure : le bot
	-- humain meurt avant 5 000 m sur ~32 % des graines (avant 46 %). CRITERE LEGEREMENT AFFAIBLI, consequence directe de la
	-- demande : « >= 1/3 avant 5 000 m » devient « >= 30 % avant 5 000 m » ; en contrepartie, deux criteres plus forts :
	-- >= 1/3 avant 7 000 m et >= 95 % avant 12 000 m (simulation menee jusqu'a 12 000 m au lieu d'une extrapolation seule ;
	-- l'extrapolation q^60 est gardee). Le bot parfait doit toujours franchir 5 000 m.
	local SEEDS = 200
	local perfectMin, humanDeaths, humanSum = math.huge, 0, 0
	local deaths7, deaths12 = 0, 0
	for seed = 1, SEEDS do
		perfectMin = math.min(perfectMin, simulate(seed * 101, false, 5000))
		local hd = simulate(seed * 101, true, 12000)
		humanSum += math.min(hd, 5000)
		if hd < 5000 then
			humanDeaths += 1
		end
		if hd < 7000 then
			deaths7 += 1
		end
		if hd < 12000 then
			deaths12 += 1
		end
	end
	local q = 1 - humanDeaths / SEEDS
	print(
		string.format(
			"  simulation : bot parfait >= %.0f m ; bot humain (0,35 s) mort avant 5 000 m sur %d/%d graines, avant 7 000 m sur %d, avant 12 000 m sur %d ; survie extrapolee a 300 000 m = %.2g",
			perfectMin,
			humanDeaths,
			SEEDS,
			deaths7,
			deaths12,
			q ^ 60
		)
	)
	check("bot parfait : franchit 5 000 m sans erreur (la course est juste)", perfectMin >= 5000)
	check(
		"bot humain (reaction 0,35 s) : meurt avant 5 000 m sur au moins 30 % des graines",
		humanDeaths >= SEEDS * 0.3
	)
	check("bot humain : meurt avant 7 000 m sur au moins 1/3 des graines", deaths7 >= SEEDS / 3)
	check("bot humain : meurt avant 12 000 m sur au moins 95 % des graines", deaths12 >= SEEDS * 0.95)
	check("bot humain : 300 000 m pas facile (survie extrapolee < 0,1 %)", q ^ 60 < 1e-3)
end

print(string.format("difficulte : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
