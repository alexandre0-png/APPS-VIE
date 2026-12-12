-- TutorialCourse : course d'entrainement du tutoriel (logique PURE, testable sous Lune).
-- Piste scriptee de ~200 m avec les VRAIES mecaniques : monture de depart, quelques caisses d'argent (non bloquantes),
-- un seul animal sauvage immobile a lasser, ligne d'arrivee. Ni barriere, ni hasard, ni colere.
-- Le serveur lit ces constantes (vitesse reduite, plafonds d'allure par etape) et le generateur ci-dessous remplace
-- celui de Segments pour la piste du joueur (Track:Reset, 4e parametre).
local Segments
if script and script.Parent then
	Segments = require(script.Parent:WaitForChild("Segments"))
else
	Segments = require("./Segments")
end

local Course = {}

Course.LENGTH = 200 -- distance d'arrivee (studs = metres affiches) : courte course de depart
Course.SPEED_FACTOR = 0.65 -- la monture va a 65 % de sa vitesse : le temps de lire et de reagir
Course.STEER_MIN = 8 -- decalage lateral (studs) qui valide « esquiver »
Course.CAP_STEER = 60 -- tant que « esquiver » n'est pas fait, la monture ralentit puis s'arrete ici
Course.CAP_LASSO = 170 -- ... et ici tant que l'animal n'est pas capture (l'arrivee reste inaccessible)
Course.SLOW_ZONE = 22 -- distance avant le plafond sur laquelle la monture ralentit
Course.ANIMAL_FROM = 20 -- l'animal a lasser n'est pose qu'apres cette distance
Course.ANIMAL_AHEAD = 80 -- l'animal a lasser est place a cette distance devant le cavalier (puis replace s'il est depasse)
Course.ANIMAL_MIN_AHEAD = 8 -- jamais plus pres (il reste devant la monture et visible a l'ecran)
-- l'animal n'est JAMAIS pose au-dela de (plafond + CAP_REACH) : arretee au plafond (vitesse ~0), la monture saute sur place
-- et seule la portee du plongeon (Flight.diveRange = 16 studs, v87) porte. Bug v80 : pose a plafond + 26..30, il etait hors
-- de portee depuis l'arret : le tutoriel restait bloque a 169 m.
Course.CAP_REACH = 12
Course.ANIMAL_PASSED = 6 -- animal derriere le cavalier de plus de n studs : il est replace devant
Course.CLAMP_X = 12 -- l'animal reste dans les couloirs +-12 (1,5 couloir de 8 studs)
-- Decor (v3) : meme plaine a falaises que la course normale, fermee par un mur transversal apres l'arrivee (plaine plus
-- courte). 450 = arrivee + un vol de saut-lasso au pire cas (la course ne se termine qu'a l'atterrissage).
Course.WALL_AT = 450

-- Plafond de progression selon l'etape du tutoriel (1..3, 14 = termine). nil = aucun plafond.
-- captured : un animal a deja ete capture (sans capture, la fin de course reste hors de portee).
function Course.cap(step: number?, captured: boolean?): number?
	step = step or 14
	if step <= 1 then
		return Course.CAP_STEER
	elseif step == 2 or (step == 3 and not captured) then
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
		ahead = math.min(ahead, cap + Course.CAP_REACH - distance)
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

local function crate(cfg, crates, x, dist)
	table.insert(crates, { X = x, Z = -dist, Y = cfg.CrateY, Zone = "Savanna" })
end

-- Segment scripte d'index 0, 1 (caisses) ou >= 2 (vide : terrain seulement). Meme forme que Segments (Generator:Next).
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
		-- caisses d'argent a droite puis a gauche : elles invitent a se decaler ; la course ne s'arrete pas quand on les touche.
		-- v87 : AUCUNE caisse dans une zone de ralentissement d'etape (SLOW_ZONE avant CAP_STEER / CAP_LASSO) : les anciennes
		-- caisses a 62 et 170 m tombaient pile sur les plafonds (60 et 170 m), la monture freinait « en approchant de la caisse ».
		crate(cfg, seg.Crates, Segments.laneX(5, cfg), 28)
		crate(cfg, seg.Crates, Segments.laneX(2, cfg), 100)
	elseif index == 1 then
		crate(cfg, seg.Crates, Segments.laneX(4, cfg), 185)
	end
	return seg
end

-- Generateur compatible avec Track (champs Index et methode Next) : segments 0 et 1 scriptes (caisses seulement), ensuite des terrains vides.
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
