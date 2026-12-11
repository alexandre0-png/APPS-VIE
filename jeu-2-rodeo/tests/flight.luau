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
check("duree bornee", Flight.airTime(1e9, cfg) == f.AirMax and Flight.airTime(-5, cfg) == f.AirBase)
check("hauteur bornee", Flight.peak(1e9, cfg) == f.PeakMax)

-- 2. Difficulte progressive : le cercle retrecit puis se stabilise
check("rayon initial = LassoRange", Flight.radius(0, cfg) == cfg.LassoRange)
check("rayon decroit avec la distance", Flight.radius(2000, cfg) < Flight.radius(0, cfg))
check("rayon plancher", Flight.radius(1e9, cfg) == f.RangeMin)
check("rayon jamais sous le plancher ni NaN-safe", Flight.radius(-100, cfg) == cfg.LassoRange)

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

-- 7. Pas de maintien : pas de lasso, chute a l'atterrissage
do
	local target = { X = 0, Z = -25, Name = "Zebra" }
	local st = newFlight(38)
	local log = run(st, { Dir = 0, Held = false, Specs = { target }, Animals = animals })
	check("sans maintien : manque", st.Result == "missed")
	check("sans maintien : aucune corde", not table.find(log, "Rope") and table.find(log, "Missed") ~= nil)
	local expectedZ = -38 * (Flight.airTime(38, cfg) + f.Grace)
	check("sans maintien : distance parcourue = vitesse x duree", math.abs(st.Z - expectedZ) < 38 * dt * 1.5)
	check("sans maintien : retombe a la hauteur de selle", st.Y == st.BaseY and st.Height == 0)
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

-- 9c. Delai de grace : le lasso reste possible apres la fin de l'arc
do
	local st = newFlight(38)
	local late = { X = 0, Z = -(38 * (st.Duration + 0.05)) - 3, Name = "Zebra" }
	local quick = { Zebra = { TameTime = 0.5 } } -- maintien minimal (0,12 s)
	local ctx = { Dir = 0, Held = true, Specs = {}, Animals = quick }
	while st.T < st.Duration - 0.1 do
		Flight.step(st, dt, ctx, cfg)
	end
	ctx.Specs = { { X = st.X, Z = st.Z - 4, Name = "Zebra" } }
	local guard = 0
	local passedEnd = false
	while st.Phase == "air" and guard < 200 do
		Flight.step(st, dt, ctx, cfg)
		passedEnd = passedEnd or (st.T > st.Duration and st.Phase == "air")
		guard += 1
	end
	check(
		"grace : le cavalier reste en vol apres la fin de l'arc (glisse, hauteur nulle)",
		passedEnd and st.Height == 0
	)
	while st.Phase ~= "done" and guard < 400 do
		Flight.step(st, dt, ctx, cfg)
		guard += 1
	end
	check("grace : le lasso en cours aboutit malgre la fin de l'arc", st.Result == "captured")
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
	local st = newFlight(38, 25)
	run(st, { Dir = 1, Held = false, Specs = {}, Animals = animals })
	check("pilotage borne a FieldHalf", st.X <= cfg.FieldHalf and st.X >= 25)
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
