-- Tests de la course d'entrainement du tutoriel (piste scriptee, plafonds d'allure, aide a la capture). Logique pure.
local process = require("@lune/process")
local Course = require("../src/ReplicatedStorage/WildRush/TutorialCourse")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Segments = require("../src/ReplicatedStorage/WildRush/Segments")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local gen = Course.newGenerator(GameConfig)
local chain = {}
for _ = 1, 6 do
	table.insert(chain, gen:Next())
end
check(
	"generateur : index qui avance, segments consecutifs",
	gen.Index == 6 and chain[1].Index == 0 and chain[6].Index == 5
)
check(
	"piste : ~300 m en deux segments scriptes",
	Course.LENGTH == 300 and Course.LENGTH <= 2 * GameConfig.SegmentLength
)
local empty = true
for i = 3, 6 do
	empty = empty and #chain[i].Obstacles == 0 and #chain[i].Animals == 0 and #chain[i].Crates == 0
end
check("au-dela de l'arrivee : terrain vide", empty)
local noAnimal = true
for _, seg in ipairs(chain) do
	noAnimal = noAnimal and #seg.Animals == 0 and seg.Zone == "Savanna" and seg.Tutorial == true
end
check("aucun animal du hasard (l'animal a lasser est place par le serveur), savane seule", noAnimal)

-- barriere precoce, sautable, pleine largeur
local first = chain[1]
check(
	"premiere barriere tres tot (110 m, ~4 s)",
	#first.Obstacles == GameConfig.LaneCount
		and Course.BARRIER_DIST == 110
		and Course.BARRIER_DIST < GameConfig.FirstRowStart + 30
)
local allJumpable, lanes, sameZ = true, {}, true
for _, o in ipairs(first.Obstacles) do
	allJumpable = allJumpable and o.Jumpable == true and o.H < GameConfig.JumpHeight and o.Breakable == false
	lanes[o.Lane] = true
	sameZ = sameZ and o.Z == -Course.BARRIER_DIST and o.X == Segments.laneX(o.Lane, GameConfig)
end
local nLanes = 0
for _ in pairs(lanes) do
	nLanes += 1
end
check(
	"barriere : tous les couloirs, sautable, jamais cassable, centree sur son couloir",
	allJumpable and nLanes == GameConfig.LaneCount and sameZ
)
check(
	"barriere : dimensions de l'obstacle de la savane (GameConfig)",
	first.Obstacles[1].W == GameConfig.Obstacles.Savanna.Fence.W
		and first.Obstacles[1].H == GameConfig.Obstacles.Savanna.Fence.H
)
-- une barriere doit etre franchissable : le saut passe au-dessus (hauteur de saut > hauteur d'obstacle)
check("saut : la hauteur du saut depasse l'obstacle", GameConfig.JumpHeight > first.Obstacles[1].H + 2)
local second = chain[2]
local freeLanes = {}
for lane = 1, GameConfig.LaneCount do
	freeLanes[lane] = true
end
for _, o in ipairs(second.Obstacles) do
	freeLanes[o.Lane] = false
	check("seconde barriere dans son segment", o.Z <= second.StartZ and o.Z > second.EndZ)
end
check(
	"seconde barriere : deux couloirs centraux libres, apres 200 m",
	freeLanes[3]
		and freeLanes[4]
		and not freeLanes[1]
		and not freeLanes[6]
		and Course.BARRIER2_DIST > 200
		and Course.BARRIER2_DIST < Course.LENGTH
)
-- caisses d'argent : dans leur segment, jamais dans un obstacle, la premiere invite a se decaler
local coinsOk, steerCoin = true, false
for _, seg in ipairs(chain) do
	for _, c in ipairs(seg.Crates) do
		coinsOk = coinsOk and c.Z <= seg.StartZ and c.Z > seg.EndZ
		for _, o in ipairs(seg.Obstacles) do
			if math.abs(c.X - o.X) < o.W / 2 and math.abs(c.Z - o.Z) < o.D / 2 then
				coinsOk = false
			end
		end
		if math.abs(c.X) >= Course.STEER_MIN and -c.Z < Course.BARRIER_DIST then
			steerCoin = true
		end
	end
end
check("caisses : dans le bon segment, hors des obstacles", coinsOk and #first.Crates > 0)
check("caisses : une caisse invite a se decaler avant la barriere", steerCoin)
local nCrates = #chain[1].Crates + #chain[2].Crates
check(
	"caisses : quelques-unes (4), toutes en Savane, aucune piece au sol",
	nCrates == 4 and chain[1].Coins == nil and chain[2].Coins == nil and chain[1].Crates[1].Zone == "Savanna"
)
check(
	"obstacles : entre l'indice de segment et la limite de piste",
	(function()
		for _, seg in ipairs({ chain[1], chain[2] }) do
			for _, o in ipairs(seg.Obstacles) do
				if o.Z > seg.StartZ or o.Z <= seg.EndZ then
					return false
				end
			end
		end
		return true
	end)()
)

-- plafonds d'allure
check(
	"plafond par etape",
	Course.cap(5) == Course.CAP_STEER
		and Course.cap(1) == Course.CAP_STEER
		and Course.cap(6) == Course.CAP_JUMP
		and Course.cap(7) == Course.CAP_LASSO
		and Course.cap(8) == Course.CAP_LASSO
		and Course.cap(9) == nil
		and Course.cap(14) == nil
		and Course.cap(nil) == nil
)
check(
	"plafonds croissants et en deca de l'arrivee",
	Course.CAP_STEER < Course.BARRIER_DIST
		and Course.CAP_JUMP > Course.BARRIER_DIST
		and Course.CAP_JUMP < Course.CAP_LASSO
		and Course.CAP_LASSO < Course.LENGTH
)
check("entrainement libre : aucun plafond", Course.cap(5, true) == nil)
check(
	"allure : pleine loin du plafond, nulle au plafond, progressive entre",
	Course.paceFactor(0, 70) == 1
		and Course.paceFactor(70, 70) == 0
		and Course.paceFactor(80, 70) == 0
		and Course.paceFactor(59, 70) > 0
		and Course.paceFactor(59, 70) < 1
		and Course.paceFactor(1000, nil) == 1
)
local monotone = true
for d = 0, 69 do
	monotone = monotone and Course.paceFactor(d, 70) >= Course.paceFactor(d + 1, 70)
end
check("allure : jamais croissante en s'approchant du plafond", monotone)
check("allure reduite", Course.SPEED_FACTOR > 0.3 and Course.SPEED_FACTOR < 1)

-- animal a lasser : toujours attrapable
do
	local x, z = Course.animalSpot(120, 3, Course.CAP_LASSO)
	check("animal : devant le cavalier, a 80 m, dans la voie du cavalier", z == -(120 + Course.ANIMAL_AHEAD) and x == 3)
	local xc = Course.animalSpot(0, 99, nil)
	check(
		"animal : reste dans les couloirs",
		xc == Course.CLAMP_X and select(1, Course.animalSpot(0, -99, nil)) == -Course.CLAMP_X
	)
	local _, zNear = Course.animalSpot(275, 0, Course.CAP_LASSO)
	check(
		"animal : pres du plafond, assez proche pour etre lasse (jamais derriere le plafond)",
		-zNear - 275 >= Course.ANIMAL_MIN_AHEAD and -zNear - 275 <= Course.ANIMAL_AHEAD
	)
	-- le lasso porte : distance d'un saut a la vitesse d'entrainement + cercle de ciblage
	local Flight = require("../src/ReplicatedStorage/WildRush/Flight")
	local Catalog = require("../src/ReplicatedStorage/WildRush/Catalog")
	local buffalo
	for _, sp in ipairs(Catalog.Species) do
		if sp.Id == "Buffalo" then
			buffalo = sp
		end
	end
	local speed = buffalo.Speed * Course.SPEED_FACTOR
	local reach = Flight.distance(speed, GameConfig) + Flight.radius(Course.LENGTH, GameConfig)
	check(
		"lasso : l'animal place a 80 m est atteignable en deux temps (portee du saut + cercle > 30 m)",
		reach > Course.ANIMAL_MIN_AHEAD + 10
	)
	check("lasso : la fenetre de saut dure plus d'une seconde a la vitesse d'entrainement", reach / speed > 1)
end
check(
	"animal a replacer : jamais place, depasse ou capture",
	Course.needsAnimal(nil, -100) == true
		and Course.needsAnimal({ Z = -190, Taken = false }, -100) == false
		and Course.needsAnimal({ Z = -190, Taken = false }, -200) == true
		and Course.needsAnimal({ Z = -190, Taken = true }, -100) == false
)
check("animal depasse de peu : conserve", Course.needsAnimal({ Z = -100, Taken = false }, -100 - 3) == false)

print(("tutorialcourse : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
