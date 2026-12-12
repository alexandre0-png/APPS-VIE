-- Tests de la course d'entrainement du tutoriel (piste scriptee, plafonds d'allure, aide a la capture). Logique pure.
local process = require("@lune/process")
local Course = require("../src/ReplicatedStorage/WildRush/TutorialCourse")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")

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
	"piste : courte course de depart (150 a 250 m), dans deux segments scriptes",
	Course.LENGTH >= 150 and Course.LENGTH <= 250 and Course.LENGTH <= 2 * GameConfig.SegmentLength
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

-- ABSENCE des anciennes barrieres : plus aucun obstacle (le saut n'est plus enseigne) ni constante de barriere
local noObstacle = true
for _, seg in ipairs(chain) do
	noObstacle = noObstacle and #seg.Obstacles == 0 and #seg.Rows == 0
end
check("aucune barriere ni obstacle sur la piste", noObstacle)
check(
	"constantes des anciennes barrieres et du plafond de saut supprimees",
	Course.BARRIER_DIST == nil and Course.BARRIER2_DIST == nil and Course.BARRIER_KIND == nil and Course.CAP_JUMP == nil
)
local first, second = chain[1], chain[2]
-- caisses d'argent : dans leur segment, la premiere invite a se decaler
local coinsOk, steerCoin = true, false
for _, seg in ipairs(chain) do
	for _, c in ipairs(seg.Crates) do
		coinsOk = coinsOk and c.Z <= seg.StartZ and c.Z > seg.EndZ and -c.Z < Course.LENGTH
		if math.abs(c.X) >= Course.STEER_MIN and -c.Z < Course.CAP_STEER then
			steerCoin = true
		end
	end
end
check("caisses : dans le bon segment, avant l'arrivee", coinsOk and #first.Crates > 0)
check("caisses : une caisse invite a se decaler avant le plafond d'esquive", steerCoin)
local nCrates = #first.Crates + #second.Crates
check(
	"caisses : quelques-unes (3), toutes en Savane, aucune piece au sol",
	nCrates == 3 and first.Coins == nil and second.Coins == nil and first.Crates[1].Zone == "Savanna"
)

-- v87 (retour Studio « ca ralentit quand on se rapproche d'une caisse ») : aucune caisse dans une zone de ralentissement
-- d'etape ; entre les plafonds, la monture garde sa vitesse en traversant chaque caisse.
do
	local GC = require("../src/ReplicatedStorage/WildRush/GameConfig")
	local clear = true
	for _, seg in ipairs(chain) do
		for _, c in ipairs(seg.Crates) do
			for _, cap in ipairs({ Course.CAP_STEER, Course.CAP_LASSO }) do
				local d = -c.Z
				if d >= cap - Course.SLOW_ZONE - GC.CrateRadius - 2 and d <= cap + GC.CrateRadius + 4 then
					clear = false
				end
			end
		end
	end
	check("caisses : jamais dans une zone de ralentissement d'etape (plafonds)", clear)
	local full = true
	for _, seg in ipairs(chain) do
		for _, c in ipairs(seg.Crates) do
			for _, cap in ipairs({ Course.CAP_STEER, Course.CAP_LASSO }) do
				-- seul un plafond encore devant compte (au-dela, il est leve : l'etape est validee pour y arriver)
				if cap > -c.Z then
					for dd = -GC.CrateRadius - 2, GC.CrateRadius + 2 do
						full = full and Course.paceFactor(-c.Z + dd, cap) == 1
					end
				end
			end
		end
	end
	check("caisses : allure pleine (paceFactor = 1) en traversant chaque caisse", full)
end

-- plafonds d'allure
check(
	"plafond par etape (esquiver, lasso, puis libre)",
	Course.cap(1) == Course.CAP_STEER
		and Course.cap(2) == Course.CAP_LASSO
		and Course.cap(3) == Course.CAP_LASSO
		and Course.cap(3, false) == Course.CAP_LASSO
		and Course.cap(3, true) == nil
		and Course.cap(14) == nil
		and Course.cap(nil) == nil
)
check(
	"plafonds croissants et en deca de l'arrivee",
	Course.CAP_STEER > 0 and Course.CAP_STEER < Course.CAP_LASSO and Course.CAP_LASSO < Course.LENGTH
)
check("l'animal n'apparait pas avant le depart", Course.ANIMAL_FROM > 0 and Course.ANIMAL_FROM < Course.CAP_STEER)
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
	local x, z = Course.animalSpot(60, 3, Course.CAP_LASSO)
	check("animal : devant le cavalier, a 80 m, dans la voie du cavalier", z == -(60 + Course.ANIMAL_AHEAD) and x == 3)
	local xc = Course.animalSpot(0, 99, nil)
	check(
		"animal : reste dans les couloirs",
		xc == Course.CLAMP_X and select(1, Course.animalSpot(0, -99, nil)) == -Course.CLAMP_X
	)
	local _, zNear = Course.animalSpot(Course.CAP_LASSO - 15, 0, Course.CAP_LASSO)
	check(
		"animal : pres du plafond, devant le cavalier et jamais au-dela du plafond + CAP_REACH",
		-zNear - (Course.CAP_LASSO - 15) >= Course.ANIMAL_MIN_AHEAD and -zNear <= Course.CAP_LASSO + Course.CAP_REACH
	)
	local Flight = require("../src/ReplicatedStorage/WildRush/Flight")
	-- regression v80 : monture ARRETEE au plafond (vitesse 0, saut sur place) : l'animal doit etre dans le cercle de ciblage,
	-- quel que soit le moment ou il a ete pose (approche lente, replacement apres depassement)
	local radiusAtCap = Flight.diveRange(GameConfig) -- v87 : le plongeon (bouton lasso en l'air) porte a DiveRange
	local reachable = true
	for d = Course.ANIMAL_FROM, Course.CAP_LASSO do
		local _, zz = Course.animalSpot(d, 0, Course.CAP_LASSO)
		local stopGap = -zz - Course.CAP_LASSO -- distance de l'animal a la monture arretee au plafond
		if -zz > d + Course.ANIMAL_PASSED then
			reachable = reachable and stopGap <= radiusAtCap - 2 and -zz - d >= Course.ANIMAL_MIN_AHEAD
		end
	end
	check("lasso : arretee au plafond, l'animal est TOUJOURS a portee du plongeon (saut sur place)", reachable)
	check("lasso : saut a vitesse nulle = sur place (le cercle seul porte)", Flight.distance(0, GameConfig) == 0)
	-- le lasso porte : distance d'un saut a la vitesse d'entrainement + cercle de ciblage
	local Catalog = require("../src/ReplicatedStorage/WildRush/Catalog")
	local buffalo
	for _, sp in ipairs(Catalog.Species) do
		if sp.Id == "Buffalo" then
			buffalo = sp
		end
	end
	local speed = buffalo.Speed * Course.SPEED_FACTOR
	local reach = Flight.distance(speed, GameConfig) + Flight.diveRange(GameConfig)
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
