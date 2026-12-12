-- TutorialCourse : course d'entrainement du tutoriel (logique PURE, testable sous Lune).
-- Piste scriptee de ~300 m avec les VRAIES mecaniques : monture de depart, une barriere sautable tres tot, un animal
-- sauvage immobile a lasser, quelques caisses d'argent (non bloquantes), une seconde barriere, ligne d'arrivee. Aucun hasard, aucune colere.
-- Le serveur lit ces constantes (vitesse reduite, plafonds d'allure par etape) et le generateur ci-dessous remplace
-- celui de Segments pour la piste du joueur (Track:Reset, 4e parametre).
local Segments
if script and script.Parent then
	Segments = require(script.Parent:WaitForChild("Segments"))
else
	Segments = require("./Segments")
end

local Course = {}

Course.LENGTH = 300 -- distance d'arrivee (studs = metres affiches)
Course.SPEED_FACTOR = 0.65 -- la monture va a 65 % de sa vitesse : le temps de lire et de reagir
Course.STEER_MIN = 8 -- decalage lateral (studs) qui valide « se deplacer »
Course.BARRIER_DIST = 110 -- premiere barriere (tres tot : ~4 s apres le depart)
Course.BARRIER2_DIST = 235 -- seconde barriere (apres la capture) : tous les couloirs sauf deux
Course.BARRIER_KIND = "Fence" -- obstacle sautable de la savane (GameConfig.Obstacles.Savanna)
Course.CAP_STEER = 70 -- tant que « se deplacer » n'est pas fait, la monture ralentit puis s'arrete ici
Course.CAP_JUMP = 140 -- ... et ici tant que la barriere n'est pas franchie en sautant
Course.CAP_LASSO = 280 -- ... et ici tant que l'animal n'est pas capture (l'arrivee reste inaccessible)
Course.SLOW_ZONE = 22 -- distance avant le plafond sur laquelle la monture ralentit
Course.ANIMAL_AHEAD = 80 -- l'animal a lasser est place a cette distance devant le cavalier (puis replace s'il est depasse)
Course.ANIMAL_MIN_AHEAD = 30
Course.ANIMAL_PASSED = 6 -- animal derriere le cavalier de plus de n studs : il est replace devant
Course.CLAMP_X = 21 -- l'animal reste dans les couloirs +-21 (1,5 couloir de 14 studs)
-- Decor (v3) : meme plaine a falaises que la course normale, fermee par un mur transversal apres l'arrivee (plaine plus
-- courte). 450 = arrivee (300) + un vol de saut-lasso au pire cas (la course ne se termine qu'a l'atterrissage).
Course.WALL_AT = 450

-- Plafond de progression selon l'etape du tutoriel (numero 1..14). nil = aucun plafond.
function Course.cap(step: number?, practice: boolean?): number?
	if practice then
		return nil
	end
	step = step or 14
	if step <= 5 then
		return Course.CAP_STEER
	elseif step == 6 then
		return Course.CAP_JUMP
	elseif step <= 8 then
		return Course.CAP_LASSO
	end
	return nil
end

-- Facteur de vitesse (0..1) pres du plafond : plein jusqu'a SLOW_ZONE avant lui, nul au plafond.
function Course.paceFactor(distance: number, cap: number?): number
	if cap == nil then
		return 1
	end
	local left = cap - distance
	if left <= 0 then
		return 0
	end
	if left >= Course.SLOW_ZONE then
		return 1
	end
	return left / Course.SLOW_ZONE
end

-- Position d'apparition de l'animal a lasser : (x, z) en repere piste, ou nil s'il n'en faut pas.
-- distance : progression du cavalier (studs, positive) ; x : sa position laterale.
function Course.animalSpot(distance: number, x: number, cap: number?)
	local ahead = Course.ANIMAL_AHEAD
	if cap then
		ahead = math.min(ahead, math.max(Course.ANIMAL_MIN_AHEAD, cap - distance - 10))
	end
	ahead = math.max(ahead, Course.ANIMAL_MIN_AHEAD)
	local sx = math.max(-Course.CLAMP_X, math.min(Course.CLAMP_X, x))
	return sx, -(distance + ahead)
end

-- Faut-il (re)placer l'animal ? spec = animal courant ({ Z, Taken }) ou nil ; z = position du cavalier.
function Course.needsAnimal(spec, z: number): boolean
	if spec == nil or spec.Taken then
		return spec == nil
	end
	return spec.Z > z + Course.ANIMAL_PASSED -- depasse : il est derriere (Z plus grand)
end

local function obstacle(cfg, kind, lane, z, index)
	local k = cfg.Obstacles.Savanna[kind]
	return {
		Kind = kind,
		X = Segments.laneX(lane, cfg),
		Z = z,
		W = k.W,
		D = k.D,
		H = k.H,
		Jumpable = k.Jumpable,
		Breakable = k.Breakable,
		Lane = lane,
		Row = index,
	}
end

local function crate(cfg, crates, x, dist)
	table.insert(crates, { X = x, Z = -dist, Y = cfg.CrateY, Zone = "Savanna" })
end

-- Segment scripte d'index 0, 1 (contenu) ou >= 2 (vide : terrain seulement). Meme forme que Segments (Generator:Next).
function Course.segment(cfg, index: number)
	local L = cfg.SegmentLength
	local start = index * L
	local seg = {
		Index = index,
		Zone = "Savanna",
		Difficulty = 0,
		StartZ = -start,
		EndZ = -(start + L),
		Rows = {},
		Obstacles = {},
		Crates = {},
		Animals = {},
		Tutorial = true,
	}
	if index == 0 then
		-- caisses d'argent a droite puis a gauche : elles invitent a se decaler (etape « commandes ») ; la course ne
		-- s'arrete pas quand on les touche
		crate(cfg, seg.Crates, Segments.laneX(5, cfg), 28)
		crate(cfg, seg.Crates, Segments.laneX(2, cfg), 62)
		-- barriere pleine largeur : seul le saut la franchit (jamais bloquante : elle est sautable)
		local z = -Course.BARRIER_DIST
		table.insert(seg.Rows, { Z = z, Dist = Course.BARRIER_DIST, PathLane = 3 })
		for lane = 1, cfg.LaneCount do
			table.insert(seg.Obstacles, obstacle(cfg, Course.BARRIER_KIND, lane, z, 1))
		end
	elseif index == 1 then
		crate(cfg, seg.Crates, Segments.laneX(4, cfg), L + 20)
		-- seconde barriere : deux couloirs centraux restent libres (on peut l'esquiver ou la sauter)
		local d2 = Course.BARRIER2_DIST
		local z = -d2
		table.insert(seg.Rows, { Z = z, Dist = d2 - L, PathLane = 3 })
		for lane = 1, cfg.LaneCount do
			if lane ~= 3 and lane ~= 4 then
				table.insert(seg.Obstacles, obstacle(cfg, Course.BARRIER_KIND, lane, z, 2))
			end
		end
		crate(cfg, seg.Crates, Segments.laneX(3, cfg), d2 + 25)
	end
	return seg
end

-- Generateur compatible avec Track (champs Index et methode Next) : segments 0 et 1 scriptes, ensuite des terrains vides.
function Course.newGenerator(cfg)
	local gen = { Index = 0, cfg = cfg, CourseEnd = Course.WALL_AT } -- CourseEnd : lu par Track (attribut RunCourseEnd)
	function gen:Next()
		local seg = Course.segment(self.cfg, self.Index)
		self.Index += 1
		return seg
	end
	return gen
end

return Course
