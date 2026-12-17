-- SpawnProgression : TABLE UNIQUE d'apparition progressive des especes en course (regle R1, R24 ; logique PURE, Lune).
-- Une espece n'apparait dans la course que si :
--   * la distance de course (studs = metres) a atteint MinDist ;
--   * le niveau d'exploration de SON ile (Progress.currentLevel, 1 a 5 ; 99 = ile terminee) est >= MinLevel.
-- Retours v98 (S7 : « les nouveaux animaux arrivent plus tard ») et recherche (Rodeo Stampedia : une espece nouvelle par
-- sous-zone de la Savane, Girafe et Lion seulement apres 1 000 m ; voir obsidian-studio/Jeux/
-- Jeu-2-Rodeo-IMPL-RETOURS2-ANIMAUX.md), puis equilibrage v112 (T2, Jeu-2-Rodeo-IMPL-EQUILIBRAGE.md) : au depart d'un
-- nouveau joueur, SEULEMENT des Buffles ; le Zebre arrive au niveau 1 apres 300 m (objectif du niveau 1 : courir 300 m et
-- capturer 2 especes : il reste atteignable). Niveau 2 : Elephant (600 m), Autruche (900 m) ; niveau 3 : Hyene (1 000 m),
-- Girafe (1 300 m) ; niveau 4 : Vautour (1 000 m), Lion (1 300 m), Flamant (1 600 m) ; niveau 5 : Leopard (1 800 m),
-- Guepard (2 100 m). Les niveaux se gagnent par les
-- OBJECTIFS de l'ile (ProgressionTables) : une espece apparait donc par la progression (objectifs passes) ET la distance.
-- Les autres iles ont leur propre ordre (niveaux d'exploration). Une ile FERMEE ne fait jamais apparaitre ses especes
-- (Access.config ne genere que les zones des iles ouvertes).
-- Bias = poids relatif de l'espece DANS sa rarete (le Buffle domine : ~85 % des animaux des videos de reference).
-- MaxGroup = taille maxi d'un groupe de cette espece (elephants et oiseaux solitaires, gros animaux au plus par deux).
-- Flyer = oiseau volant (WildMotion : altitude, ombre, traversee en diagonale).
-- Dormant = region en sommeil : jamais tiree en course (donnees conservees, liste complete des especes du catalogue).
-- Rarete croissante avec la distance (R24) : poids de rarete x (1 + RareGain[rarete] x min(1, distance / RareRamp)).
-- Les MinLevel sont verifies par tests/refonteb.luau : a chaque niveau, assez d'especes disponibles pour remplir
-- les objectifs « especes decouvertes / capturees » de ce niveau (ProgressionTables) : aucun blocage de progression.
local SpawnProgression = {}

SpawnProgression.RareRamp = 4000 -- m : distance a laquelle le bonus de rarete est plein
SpawnProgression.RareGain = { Common = 0, Uncommon = 0.15, Rare = 0.3, Epic = 0.5, Legendary = 0.6 }
SpawnProgression.MaxLevel = 99 -- niveau « ile terminee » (et niveau sans filtrage : outils, tests)

local function e(minDist, minLevel, bias, maxGroup, flags)
	local out = { MinDist = minDist, MinLevel = minLevel, Bias = bias or 1, MaxGroup = maxGroup or 4 }
	for k, v in pairs(flags or {}) do
		out[k] = v
	end
	return out
end
local FLY = { Flyer = true }
local SLEEP = { Dormant = true }

-- espece -> { MinDist (m), MinLevel (niveau d'exploration de son ile), Bias, MaxGroup, Flyer?, Dormant? }
SpawnProgression.Table = {
	-- Ile 1 : Savane (11). Equilibrage v112 (T2 « pas trop en mettre d'un coup ») : une espece nouvelle au plus tous les
	-- ~300 m pour un niveau donne (et la premiere variante de chaque espece 600 m apres elle : Variants.introDistance) ;
	-- Flamant decale du niveau 3 au niveau 4 (le niveau 3 demande 6 especes decouvertes : 6 disponibles).
	Buffalo = e(0, 1, 1.6, 4),
	Zebra = e(300, 1, 1.0, 4), -- S7 puis T2 : apres les premiers buffles (niveau 1, 300 m)
	Elephant = e(600, 2, 1, 1),
	Ostrich = e(900, 2, 1, 3),
	Hyena = e(1000, 3, 1, 3),
	Giraffe = e(1300, 3, 1, 2), -- reference : apres 1 000 m
	Vulture = e(1000, 4, 1, 1, FLY), -- Savane 4 dans le jeu de reference
	Lion = e(1300, 4, 1, 2), -- reference : apres 1 000 m
	Flamingo = e(1600, 4, 1, 3), -- vol de flamants pres des points d'eau, apres la Girafe
	Leopard = e(1800, 5, 1, 1),
	Cheetah = e(2100, 5, 1, 1),
	-- Ile 2 : Jungle (10) ; la zone Jungle commence a 1 500 m dans la boucle des zones
	Gorilla = e(0, 1, 1.3, 3),
	Crocodile = e(0, 1, 1, 2),
	Boar = e(0, 1, 1, 4),
	Parrot = e(0, 1, 0.8, 1, FLY),
	Toucan = e(0, 2, 0.8, 1, FLY),
	Hippo = e(2000, 2, 1, 2),
	Tiger = e(2000, 3, 1, 1),
	Rhino = e(2500, 3, 1, 1),
	Jaguar = e(2500, 3, 1, 1),
	Anaconda = e(3000, 3, 1, 1),
	-- Ile 3 : Montagnes glacees (10)
	Goat = e(0, 1, 1.3, 4),
	Llama = e(0, 1, 1, 3),
	Fox = e(0, 1, 1, 2),
	Wolf = e(0, 1, 1, 3),
	Yak = e(0, 2, 1, 3),
	Moose = e(2000, 2, 1, 2),
	Bison = e(1500, 2, 1, 3), -- petits troupeaux, avant l'Elan
	Lynx = e(2500, 3, 1, 1),
	Bear = e(2500, 3, 1, 1),
	Eagle = e(3000, 3, 1, 1, FLY),
	-- Ile 4 : Terrains polaires (10)
	Seal = e(0, 1, 1.2, 3),
	Reindeer = e(0, 1, 1.3, 4),
	ArcticFox = e(0, 1, 1, 2),
	Hare = e(0, 1, 1, 3),
	Walrus = e(0, 2, 1, 2),
	KingPenguin = e(0, 2, 1, 4),
	MuskOx = e(2000, 2, 1, 3),
	SnowOwl = e(2500, 3, 1, 1, FLY),
	EmperorPenguin = e(2500, 3, 1, 3),
	PolarBear = e(3000, 3, 1, 1),
	-- Ile 5 : Antique (Olympe 4 + Grande Muraille 9)
	Deer = e(0, 1, 1.3, 4),
	Tortoise = e(0, 2, 1, 2),
	Minotaur = e(2500, 3, 1, 1),
	Hydra = e(3500, 3, 1, 1),
	Horse = e(0, 1, 1.3, 4),
	Camel = e(800, 2, 1, 3), -- caravane : apres les premiers metres de la Grande Muraille
	Monkey = e(0, 1, 1, 3),
	Rooster = e(0, 1, 1, 2),
	Crane = e(0, 2, 1, 1, FLY),
	Pangolin = e(0, 2, 1, 2),
	Panda = e(2500, 3, 1, 1),
	Kirin = e(3000, 3, 1, 1),
	ChineseDragon = e(3500, 3, 1, 1),
	-- Regions EN SOMMEIL (jamais tirees en course)
	Fennec = e(0, 1, 1, 3, SLEEP),
	Jackal = e(0, 1, 1, 3, SLEEP),
	Falcon = e(0, 1, 1, 1, { Dormant = true, Flyer = true }),
	Oryx = e(0, 1, 1, 3, SLEEP),
	Puma = e(0, 1, 1, 1, SLEEP),
	Bat = e(0, 1, 1, 1, { Dormant = true, Flyer = true }),
	Monitor = e(0, 1, 1, 2, SLEEP),
	SnowPanther = e(0, 1, 1, 1, SLEEP),
	Mouflon = e(0, 1, 1, 3, SLEEP),
	Marmot = e(0, 1, 1, 3, SLEEP),
	Ptarmigan = e(0, 1, 1, 3, SLEEP),
}

-- Entree par defaut d'une espece absente de la table (catalogues de test) : toujours disponible.
local DEFAULT = { MinDist = 0, MinLevel = 1, Bias = 1, MaxGroup = 4 }

function SpawnProgression.entry(species: string)
	return SpawnProgression.Table[species] or DEFAULT
end

function SpawnProgression.isFlyer(species: string): boolean
	local t = SpawnProgression.Table[species]
	return t ~= nil and t.Flyer == true
end

-- Niveau d'exploration de l'ile d'une zone. levels = { [ile] = niveau } ; nil = aucun filtrage (outils, tests) ;
-- une ile absente de la table vaut 1 (ile ouverte, premier niveau).
function SpawnProgression.levelOf(levels, island: string?): number
	if type(levels) ~= "table" then
		return SpawnProgression.MaxLevel
	end
	local v = island and levels[island]
	return type(v) == "number" and v == v and v or 1
end

-- Espece disponible a cette distance (m) pour ce niveau d'exploration ?
function SpawnProgression.available(species: string, distance: number, level: number): boolean
	local t = SpawnProgression.entry(species)
	if t.Dormant then
		return false
	end
	local d = (type(distance) == "number" and distance == distance) and distance or 0
	return d >= t.MinDist and (level or 1) >= t.MinLevel
end

-- Multiplicateur de rarete a cette distance (>= 1, borne).
function SpawnProgression.rareFactor(rarity: string, distance: number): number
	local gain = SpawnProgression.RareGain[rarity] or 0
	local d = (type(distance) == "number" and distance == distance) and math.max(distance, 0) or 0
	return 1 + gain * math.min(1, d / SpawnProgression.RareRamp)
end

-- Densite d'animaux au debut de la progression (retour v95 R6 : « trop d'animaux au depart ») : facteur applique au
-- nombre attendu d'animaux d'un segment selon le niveau d'exploration de son ile (1 = nouveau joueur). Sans table de
-- niveaux (outils, tests) : 1. Le plancher MinCount du premier segment (un animal a apprivoiser) reste garanti.
SpawnProgression.EarlyDensity = { [1] = 0.8, [2] = 0.9 }

function SpawnProgression.densityFactor(level: number?): number
	return SpawnProgression.EarlyDensity[level or SpawnProgression.MaxLevel] or 1
end

-- Especes qu'on peut rencontrer sur cette ile a ce niveau d'exploration (toutes distances) : sert au zoo (enclos « ??? »
-- seulement pour ce qui est debloquable maintenant).
function SpawnProgression.discoverable(species: string, level: number?): boolean
	return SpawnProgression.available(species, math.huge, level or 1)
end

-- Especes disponibles d'une liste (triee : determinisme).
function SpawnProgression.filter(list: { string }, distance: number, level: number): { string }
	local out = {}
	for _, name in ipairs(list) do
		if SpawnProgression.available(name, distance, level) then
			table.insert(out, name)
		end
	end
	return out
end

return SpawnProgression
