-- Tests Lune du saut-lasso (Flight) : trajectoire, ciblage, maintien, corde, traction, atterrissage, robustesse.
local process = require("@lune/process")
local cfg = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Flight = require("../src/ReplicatedStorage/WildRush/Flight")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local dt = 1 / 60
local animals = AnimalConfig.Animals
local f = cfg.Flight

-- 1. La vitesse de la monture determine la duree, la hauteur et la distance du saut
check(
	"duree croissante avec la vitesse",
	Flight.airTime(20, cfg) < Flight.airTime(40, cfg) and Flight.airTime(40, cfg) < Flight.airTime(70, cfg)
)
check("hauteur croissante avec la vitesse", Flight.peak(20, cfg) < Flight.peak(60, cfg))
check("distance croissante avec la vitesse", Flight.distance(30, cfg) < Flight.distance(60, cfg))
-- equilibrage v112 (T6) : la duree NOMINALE plafonne a AirNominalMax (1,7 s) ; le saut adaptatif peut aller jusqu'a AirMax
check(
	"duree bornee",
	Flight.airTime(1e9, cfg) == f.AirNominalMax
		and f.AirNominalMax <= f.AirMax
		and Flight.airTime(-5, cfg) == f.AirBase
)
check("hauteur bornee", Flight.peak(1e9, cfg) == f.PeakMax)

-- 2. Difficulte progressive : le cercle retrecit puis se stabilise
check("rayon initial = CatchRadius", Flight.radius(0, cfg) == f.CatchRadius)
check(
	"v87 : zone d'accroche raisonnable (8 a 10 studs, au lieu de ~21,7)",
	-- refonte A (R10) : plancher abaisse a 4 (zone d'accroche 9 -> 4,5 a 2 000 m, Difficulty) au lieu de 6..8 ;
	-- equilibrage v112 : plancher 3,6 atteint vers 8 000 m (« 300 000 m pas facile ») : borne basse 4 -> 3,5 (plus strict
	-- pour le joueur, pas plus indulgent)
	f.CatchRadius >= 8 and f.CatchRadius <= 10 and f.RangeMin >= 3.5 and f.RangeMin <= f.CatchRadius
)
check("v87 : portee du plongeon > zone d'accroche, bornee", f.DiveRange > f.CatchRadius and f.DiveRange <= 20)
check("rayon : distance NaN = rayon initial", Flight.radius(0 / 0, cfg) == f.CatchRadius)
check("rayon decroit avec la distance", Flight.radius(2000, cfg) < Flight.radius(0, cfg))
check("rayon plancher", Flight.radius(1e9, cfg) == f.RangeMin)
check("rayon jamais sous le plancher ni NaN-safe", Flight.radius(-100, cfg) == f.CatchRadius)

-- 3. Maintien selon l'espece : plus long pour les especes difficiles, borne
local minHold, maxHold = math.huge, 0
for _, a in pairs(animals) do
	local h = Flight.holdTime(a, cfg)
	minHold, maxHold = math.min(minHold, h), math.max(maxHold, h)
end
check("maintien dans les bornes", minHold >= f.HoldMin and maxHold <= f.HoldMax)
check(
	"especes rares : maintien >= commun",
	Flight.holdTime(animals.Elephant, cfg) >= Flight.holdTime(animals.Zebra, cfg)
)

-- 4. Ciblage : le plus proche dans le cercle, pas les animaux pris, pas ceux hors cercle
local specs = {
	{ X = 0, Z = -30, Name = "Zebra" },
	{ X = 5, Z = -12, Name = "Zebra" },
	{ X = 0, Z = -60, Name = "Zebra" },
	{ X = 3, Z = -5, Name = "Zebra", Taken = true },
}
local t = Flight.pickTarget(0, 0, specs, 22)
check("cible la plus proche non prise", t == specs[2])
check("hors du cercle : aucune cible", Flight.pickTarget(0, 0, { specs[3] }, 22) == nil)
check("inCircle : surligne ceux du cercle seulement", #Flight.inCircle(0, 0, specs, 22) == 1)
check("liste vide : aucune cible", Flight.pickTarget(0, 0, {}, 22) == nil)

-- 5. Trajectoire de traction : continue, arc, arrive exactement
local x, y, z = Flight.pullPosition(0, 5, 0, 10, 3, -20, 0, 3)
check("traction : depart", x == 0 and y == 5 and z == 0)
x, y, z = Flight.pullPosition(0, 5, 0, 10, 3, -20, 1, 3)
check("traction : arrivee exacte", math.abs(x - 10) < 1e-9 and math.abs(y - 3) < 1e-9 and math.abs(z + 20) < 1e-9)
local px, py, pz = 0, 5, 0
local maxJump = 0
for i = 1, 100 do
	local nx, ny, nz = Flight.pullPosition(0, 5, 0, 10, 3, -20, i / 100, 3)
	maxJump = math.max(maxJump, math.sqrt((nx - px) ^ 2 + (ny - py) ^ 2 + (nz - pz) ^ 2))
	px, py, pz = nx, ny, nz
end
check("traction : pas de teleportation (pas max < 1,2 stud)", maxJump < 1.2)
check(
	"traction : duree bornee",
	Flight.pullTime(1, cfg) == f.PullMinTime and Flight.pullTime(1e6, cfg) == f.PullMaxTime
)

-- 6. Vol complet avec capture
-- vitesse en l'air sans freinage au-dessus d'un animal : v0 x AirDrag^T (refonte A, R6), jamais sous AirFloor x v0
-- (retours v95, R2 : on continue d'avancer ; avant : decroissance sans plancher)
local function dragOnly(st, v0)
	return math.abs(st.Speed - math.max(v0 * f.AirDrag ^ st.T, v0 * f.AirFloor)) < 1e-6
end
local function newFlight(speed, x, z)
	return Flight.new({ X = x or 0, Z = z or 0, Y = 3, Speed = speed, Distance = 0 }, cfg)
end
local function run(state, ctx, maxSteps)
	local log = {}
	local n = 0
	while state.Phase ~= "done" and n < (maxSteps or 600) do
		for _, e in ipairs(Flight.step(state, dt, ctx, cfg)) do
			table.insert(log, e.type)
		end
		n += 1
	end
	return log, n
end

do
	local target = { X = 2, Z = -25, Name = "Zebra" }
	local st = newFlight(38)
	local log, n = run(st, { Dir = 0, Held = true, Specs = { target }, Animals = animals, TargetY = 4 })
	check("capture : issue captured", st.Result == "captured")
	check(
		"capture : evenements dans l'ordre Candidate, Rope, Captured",
		table.concat(log, ",") == "Candidate,Rope,Captured"
	)
	check("capture : arrivee a la position de l'animal", st.X == target.X and st.Z == target.Z)
	check("capture : duree totale bornee", n * dt < f.AirMax + f.Grace + f.RopeTime + f.PullMaxTime + 0.2)
	check("capture : la corde met RopeTime a se deployer", st.Rope == 1)
end

-- 7. Pas de maintien et aucun animal sur la trajectoire : retombe (manque), distance = vitesse x duree
do
	local far = { X = 20, Z = -300, Name = "Zebra" }
	local st = newFlight(38)
	local log = run(st, { Dir = 0, Held = false, Specs = { far }, Animals = animals })
	check("sans maintien : manque", st.Result == "missed")
	check("sans maintien : aucune corde", not table.find(log, "Rope") and table.find(log, "Missed") ~= nil)
	-- refonte A (R6) : la vitesse d'avant-saut decroit en l'air (x AirDrag par seconde) : distance = integrale, plus v x t
	local T = Flight.airTime(38, cfg) + f.Grace
	-- retours v95 (R2) : decroissance jusqu'au plancher AirFloor puis vitesse constante
	local tF = math.log(f.AirFloor) / math.log(f.AirDrag)
	local expectedZ = T <= tF and -38 * (1 - f.AirDrag ^ T) / -math.log(f.AirDrag)
		or -(38 * (1 - f.AirFloor) / -math.log(f.AirDrag) + 38 * f.AirFloor * (T - tF))
	check("sans maintien : distance parcourue = integrale de la vitesse", math.abs(st.Z - expectedZ) < 38 * dt * 1.5)
	check("sans maintien : retombe a la hauteur de selle", st.Y == st.BaseY and st.Height == 0)
	-- refonte A (R6) : sans freinage au-dessus d'un animal, seule la decroissance AirDrag s'applique
	check("sans animal sous soi : aucun freinage", not table.find(log, "Brake") and dragOnly(st, 38))
end

-- 7b. v87 : au-dessus d'un animal SANS rien presser : freinage progressif puis pose dessus a la fin de l'arc
do
	local st = newFlight(38)
	local landX, landZ = 0, -38 * st.Duration * 0.75 -- sur la trajectoire, aux trois quarts du vol sans freinage
	local target = { X = landX, Z = landZ, Name = "Zebra" }
	local speeds, log, n = {}, {}, 0
	while st.Phase ~= "done" and n < 600 do
		for _, e in ipairs(Flight.step(st, dt, { Dir = 0, Held = false, Specs = { target }, Animals = animals }, cfg)) do
			table.insert(log, e.type)
		end
		table.insert(speeds, st.Speed)
		n += 1
	end
	local monotone = true
	for i = 2, #speeds do
		monotone = monotone and speeds[i] <= speeds[i - 1] + 1e-9
	end
	check("freinage : evenement Brake emis au-dessus de l'animal", table.find(log, "Brake") ~= nil)
	check("freinage : la vitesse ne remonte jamais pendant le vol", monotone)
	-- retours v95 (R2) : AVANT « presque l'arret (<= 15 %) » ; desormais on ralentit seulement un peu (75-80 %)
	check("freinage : ralentit un peu (< 80 % de la vitesse du saut)", st.Speed < 38 * 0.8 + 1e-6)
	check("freinage R2 v95 : jamais l'arret (>= 75 % de la vitesse du saut)", st.Speed >= 38 * f.AirMinFrac - 1e-6)
	check("freinage : jamais sous le plancher BrakeFloor", st.Speed >= 38 * f.BrakeFloor - 1e-6)
	check("freinage : se pose sur l'animal sans maintien", st.Result == "captured" and st.Landing == true)
	check("freinage : cumule borne a BrakeMaxTime", st.BrakeT <= f.BrakeMaxTime + dt)
end

-- 7c. Freinage : fonction pure (facteur par BrakeTau, plancher, entrees invalides)
do
	local v = Flight.brakeSpeed(40, 40, f.BrakeTau, cfg)
	check("brakeSpeed : x BrakeFactor par BrakeTau", math.abs(v - 40 * f.BrakeFactor) < 1e-9)
	check("brakeSpeed : plancher", Flight.brakeSpeed(40, 40, 100, cfg) == 40 * f.BrakeFloor)
	check("brakeSpeed : sous le plancher, inchange", Flight.brakeSpeed(1, 40, 0.1, cfg) == 1)
	check(
		"brakeSpeed : dt NaN / negatif sans effet",
		Flight.brakeSpeed(30, 40, 0 / 0, cfg) == 30 and Flight.brakeSpeed(30, 40, -1, cfg) == 30
	)
	-- retours v95 (R2) : AVANT constantes v87 0,35 / plancher < 10 % (arret quasi complet au-dessus d'un troupeau)
	check(
		"brakeSpeed : constantes v95 (freinage doux, plancher >= plancher absolu 75 %)",
		f.BrakeFactor >= 0.8 and f.BrakeFloor >= f.AirMinFrac and f.AirMinFrac >= 0.75
	)
end

-- 7d. Freinage : jamais au-dessus d'un obstacle (seuls les animaux comptent) ni hors de la zone d'accroche
do
	local st = newFlight(38)
	local side = { X = f.CatchRadius + 3, Z = -20, Name = "Zebra" } -- a cote, hors zone d'accroche
	local log = run(st, { Dir = 0, Held = false, Specs = { side }, Animals = animals })
	check(
		"pas de freinage si l'animal est hors de la zone d'accroche",
		not table.find(log, "Brake") and dragOnly(st, 38)
	)
	local st2 = newFlight(38)
	local taken = { X = 0, Z = -20, Name = "Zebra", Taken = true }
	run(st2, { Dir = 0, Held = false, Specs = { taken }, Animals = animals })
	check("pas de freinage au-dessus d'un animal deja pris", dragOnly(st2, 38) and st2.Result == "missed")
end

-- 7e. v87 : PLONGEON (bouton lasso en l'air) : cible devant/en dessous acquise et atteinte en 0,25-0,4 s ; hors de portee = retombe
do
	local st = newFlight(38)
	-- vol sans maintien jusqu'au sommet, puis un animal apparait a 13 studs devant, decale de 6 (hors zone d'accroche)
	local ctx = { Dir = 0, Held = false, Specs = {}, Animals = animals }
	while st.T < st.Duration * 0.4 do
		Flight.step(st, dt, ctx, cfg)
	end
	local target = { X = st.X + 6, Z = st.Z - 12, Name = "Zebra" }
	ctx.Specs = { target }
	Flight.step(st, dt, ctx, cfg)
	check("plongeon : cible acquise (Candidate) sans maintien", st.Candidate == target)
	ctx.Held = true
	local t0, ropeAt, doneAt = st.T, nil, nil
	local guard = 0
	while st.Phase ~= "done" and guard < 200 do
		for _, e in ipairs(Flight.step(st, dt, ctx, cfg)) do
			if e.type == "Rope" then
				ropeAt = st.T
			end
		end
		guard += 1
	end
	doneAt = st.T
	check("plongeon : atterrit sur la cible", st.Result == "captured" and st.X == target.X and st.Z == target.Z)
	check(
		"plongeon : corde + traction entre 0,25 et 0,4 s (" .. string.format("%.2f", doneAt - (ropeAt or 0)) .. " s)",
		ropeAt ~= nil and doneAt - ropeAt >= 0.25 - 2 * dt and doneAt - ropeAt <= 0.4 + 2 * dt
	)
	check("plongeon : declenche vite (maintien <= HoldMax)", ropeAt ~= nil and ropeAt - t0 <= f.HoldMax + 2 * dt)

	local miss = newFlight(38)
	local farSide = { X = 0, Z = -400, Name = "Zebra" }
	local behind = { X = 0, Z = 30, Name = "Zebra" } -- derriere le cavalier : jamais visee
	local log = run(miss, { Dir = 0, Held = true, Specs = { farSide, behind }, Animals = animals })
	check(
		"plongeon hors de portee : aucune corde, retombe (missed)",
		miss.Result == "missed" and not table.find(log, "Rope")
	)
	check(
		"diveTarget : devant ou dessous seulement, portee DiveRange",
		Flight.diveTarget(0, 0, { { X = 0, Z = 10, Name = "Zebra" } }, f.DiveRange, nil, cfg) == nil
			and Flight.diveTarget(0, 0, { { X = 0, Z = -f.DiveRange - 1, Name = "Zebra" } }, f.DiveRange, nil, cfg) == nil
			and Flight.diveTarget(0, 0, { { X = 0, Z = -f.DiveRange + 1, Name = "Zebra" } }, f.DiveRange, nil, cfg) ~= nil
			and Flight.diveTarget(0, 0, { { X = 1, Z = 2, Name = "Zebra" } }, f.DiveRange, nil, cfg) ~= nil
	)
end

-- 8. Aucune cible
do
	local st = newFlight(38)
	run(st, { Dir = 0, Held = true, Specs = {}, Animals = animals })
	check("aucun animal : manque", st.Result == "missed")
end

-- 9. Relacher interrompt le maintien (pas de lasso si moins que le temps requis)
do
	local target = { X = 0, Z = -25, Name = "Elephant" }
	local st = newFlight(38)
	local ctx = { Dir = 0, Held = true, Specs = { target }, Animals = animals }
	local needed = Flight.holdTime(animals.Elephant, cfg)
	local steps = 0
	while st.Phase == "air" and steps < 1000 do
		-- maintient par rafales plus courtes que le temps requis
		ctx.Held = (steps % math.max(2, math.floor(needed / dt * 0.5))) ~= 0
			and (steps % math.max(2, math.floor(needed / dt * 0.5))) < math.floor(needed / dt * 0.4)
		Flight.step(st, dt, ctx, cfg)
		steps += 1
	end
	check("maintien interrompu : pas de capture", st.Result == "missed" or st.Result == nil)
end

-- 9b. Maintien : la jauge redescend progressivement au lieu de tout perdre
do
	local target = { X = 0, Z = -25, Name = "Elephant" }
	local st = newFlight(38)
	local ctx = { Dir = 0, Held = true, Specs = { target }, Animals = animals }
	local needed = Flight.holdTime(animals.Elephant, cfg)
	local guard = 0
	while st.HoldT < needed * 0.6 and st.Phase == "air" and guard < 300 do
		Flight.step(st, dt, ctx, cfg)
		guard += 1
	end
	local before = st.HoldT
	ctx.Held = false
	Flight.step(st, dt, ctx, cfg)
	check("relache : la jauge baisse sans tomber a zero", st.HoldT < before and st.HoldT > 0)
	ctx.Held = true
	local steps = 0
	while st.Phase == "air" and steps < 300 do
		Flight.step(st, dt, ctx, cfg)
		steps += 1
	end
	check(
		"reprise du maintien : la capture aboutit",
		st.Result == "captured" or st.Phase == "rope" or st.Phase == "pull" or st.Phase == "done"
	)
end

-- 9c. Delai de grace : le plongeon reste possible apres la fin de l'arc
do
	local st = newFlight(38)
	local quick = { Zebra = { TameTime = 0.5 } } -- maintien minimal
	local ctx = { Dir = 0, Held = true, Specs = {}, Animals = quick }
	while st.T < st.Duration + dt do
		Flight.step(st, dt, ctx, cfg)
	end
	check(
		"grace : le cavalier reste en vol apres la fin de l'arc (glisse, hauteur nulle)",
		st.Phase == "air" and st.Height == 0
	)
	-- animal decale de 12 studs (hors zone d'accroche, dans la portee du plongeon) qui n'apparait qu'apres la fin de l'arc
	ctx.Specs = { { X = st.X + 12, Z = st.Z - 3, Name = "Zebra" } }
	local guard = 0
	while st.Phase ~= "done" and guard < 400 do
		Flight.step(st, dt, ctx, cfg)
		guard += 1
	end
	check("grace : le plongeon en cours aboutit malgre la fin de l'arc", st.Result == "captured")
end

-- 10. Fenetre de capture : pas de lasso avant LassoDelay
do
	local target = { X = 0, Z = -3, Name = "Zebra" }
	local st = newFlight(38)
	Flight.step(st, dt, { Dir = 0, Held = true, Specs = { target }, Animals = animals }, cfg)
	check("fenetre : pas de cible avant le delai", st.Candidate == nil and st.Phase == "air")
end

-- 11. Pilotage en l'air : borne au terrain ; entrees invalides ignorees
do
	local st = newFlight(38, 15)
	run(st, { Dir = 1, Held = false, Specs = {}, Animals = animals })
	check("pilotage borne a FieldHalf", st.X <= cfg.FieldHalf and st.X >= 15)
	local nan = newFlight(38, 0)
	run(nan, { Dir = 0 / 0, Held = false, Specs = {}, Animals = animals })
	check("direction NaN ignoree", nan.X == 0)
	local big = newFlight(38, 0)
	run(big, { Dir = 1e9, Held = false, Specs = {}, Animals = animals })
	check("direction enorme bornee a +-1", big.X <= (Flight.airTime(38, cfg) + f.Grace + dt) * f.AirSteer + 1e-6)
	local dead = newFlight(38)
	check(
		"dt invalide : aucun effet",
		#Flight.step(dead, 0 / 0, { Specs = {}, Animals = animals }, cfg) == 0 and dead.T == 0
	)
	check(
		"dt negatif : aucun effet",
		#Flight.step(dead, -1, { Specs = {}, Animals = animals }, cfg) == 0 and dead.T == 0
	)
end

-- 12. Vitesse invalide
do
	local st = Flight.new({ X = 0, Z = 0, Y = 3, Speed = 0 / 0 }, cfg)
	check("vitesse NaN : duree de base", st.Duration == f.AirBase and st.Speed == 0)
end

-- 13. Fuzz : mondes aleatoires, aucun NaN, termine toujours, transitions valides
do
	local seed = 12345
	local function rnd()
		seed = (seed * 1103515245 + 12345) % 2147483648
		return seed / 2147483648
	end
	local names = {}
	for name in pairs(animals) do
		table.insert(names, name)
	end
	table.sort(names)
	local ok, captures, misses = true, 0, 0
	for _ = 1, 400 do
		local specs = {}
		for _ = 1, math.floor(rnd() * 6) do
			table.insert(
				specs,
				{ X = (rnd() - 0.5) * 55, Z = -rnd() * 90, Name = names[math.floor(rnd() * #names) + 1] }
			)
		end
		local st =
			Flight.new({ X = (rnd() - 0.5) * 50, Z = 0, Y = 3, Speed = 20 + rnd() * 60, Distance = rnd() * 4000 }, cfg)
		local ctx = { Dir = 0, Held = true, Specs = specs, Animals = animals }
		local steps = 0
		while st.Phase ~= "done" and steps < 1000 do
			ctx.Dir = rnd() < 0.05 and 1 or (rnd() < 0.05 and -1 or 0)
			if rnd() < 0.03 then
				ctx.Held = not ctx.Held
			end
			local before = st.Phase
			Flight.step(st, dt, ctx, cfg)
			if st.X ~= st.X or st.Y ~= st.Y or st.Z ~= st.Z then
				ok = false
			end
			local legal = (before == st.Phase)
				or (before == "air" and (st.Phase == "rope" or st.Phase == "done"))
				or (before == "rope" and st.Phase == "pull")
				or (before == "pull" and st.Phase == "done")
			if not legal then
				ok = false
			end
			steps += 1
		end
		if st.Phase ~= "done" then
			ok = false
		end
		if st.Result == "captured" then
			captures += 1
		else
			misses += 1
		end
	end
	check("fuzz : 400 vols, aucun NaN, phases valides, toujours termines", ok)
	check(
		"fuzz : des captures et des manques se produisent (" .. captures .. "/" .. misses .. ")",
		captures > 20 and misses > 20
	)
end

print(string.format("flight : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
