-- Levels : identite des iles de course (5 niveaux chacune), ordre de deblocage des especes et enclos du bateau (logique PURE).
-- Les objectifs reels des niveaux sont dans ProgressionTables (moteur Objectives / IslandProgress, utilise par Progress) ;
-- le serveur ne lit ici que penSlots / allPenSlots. Islands et UnlockOrder restent des donnees de reference controlees
-- par tests/raceislands.luau (nettoyage v107 : l'ancien moteur de niveaux par especes / familles a ete retire).
local Levels = {}

Levels.Islands = {
	{
		Id = "Savanna",
		Name = "Savane",
		Levels = {
			{ Id = 1, Name = "Premiers pas", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 2, Name = "Le troupeau", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 3, Name = "Point d’eau", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 4, Name = "Grande migration", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 5, Name = "Le buffle alpha", Objectives = { { Kind = "IslandSpecies" } } },
		},
	},
	-- Iles de course 2 a 5 : meme structure de 5 niveaux. Les objectifs reels de ces iles sont dans ProgressionTables
	-- (moteur Objectives, utilise par Progress) ; ici seulement l'identite des iles et l'ordre de deblocage des especes.
	{
		Id = "Jungle",
		Name = "Jungle",
		Levels = {
			{ Id = 1, Name = "Sous la canopée", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 2, Name = "Le fleuve", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 3, Name = "Les lianes", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 4, Name = "Le territoire du tigre", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 5, Name = "L’anaconda ancestral", Objectives = { { Kind = "IslandSpecies" } } },
		},
	},
	-- Iles 3 a 5 (lot 3) : Montagnes glacees, Terrains polaires, Antique (noms de niveau : ProgressionTables.LevelNames).
	{
		Id = "Glacier",
		Name = "Montagnes glacées",
		Levels = {
			{ Id = 1, Name = "Contreforts", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 2, Name = "Cols venteux", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 3, Name = "Glaciers suspendus", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 4, Name = "Crête des aigles", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 5, Name = "L’aigle ancestral", Objectives = { { Kind = "IslandSpecies" } } },
		},
	},
	{
		Id = "Polar",
		Name = "Terrains polaires",
		Levels = {
			{ Id = 1, Name = "Premières neiges", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 2, Name = "La banquise", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 3, Name = "Aurores", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 4, Name = "Blizzard", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 5, Name = "L’ours polaire ancestral", Objectives = { { Kind = "IslandSpecies" } } },
		},
	},
	{
		Id = "Antique",
		Name = "Antique",
		Levels = {
			{ Id = 1, Name = "Les ruines", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 2, Name = "La Grande Muraille", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 3, Name = "Le temple", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 4, Name = "Le labyrinthe", Objectives = { { Kind = "IslandSpecies" } } },
			{ Id = 5, Name = "L’hydre ancestrale", Objectives = { { Kind = "IslandSpecies" } } },
		},
	},
}

-- Deblocage des especes (regle V4) : l'espece de depart puis UNE espece par niveau passe.
-- Ordre fixe par ile. Le declencheur de fin de niveau reste celui des objectifs (non remplace ici).
Levels.UnlockOrder = {
	Savanna = { "Buffalo", "Zebra", "Giraffe", "Elephant", "Lion" },
	-- Iles de course suivantes : l'espece la plus accessible d'abord, la plus rare au niveau 5 (au plus 5 par ile).
	Jungle = { "Gorilla", "Crocodile", "Boar", "Tiger", "Jaguar" },
	Glacier = { "Goat", "Llama", "Wolf", "Lynx", "Eagle" },
	Polar = { "Seal", "Reindeer", "Walrus", "SnowOwl", "PolarBear" },
	Antique = { "Deer", "Horse", "Crane", "Panda", "Hydra" },
}

-- Places d'enclos : 3 au niveau 1, puis +2 par niveau (11 au niveau 5, Savane). Depuis les enclos manquants (v116) ce
-- nombre ne borne QUE les enclos « ??? » : chaque espece capturee a toujours son enclos (Hub.penEntries). PenMax = plafond d'affichage du bateau
-- (Hub.MaxPens) : apres la Savane tous les enclos des zones achetees sont ouverts.
Levels.PenBase = 3
Levels.PenPerLevel = 2
Levels.PenMax = 24

local function count(v: any): number
	if type(v) == "number" and v == v and v > 0 and v < math.huge then
		return math.floor(v)
	end
	return 0
end

-- Enclos du bateau pour un niveau donne.
function Levels.penSlots(levelId: number): number
	local l = math.clamp(count(levelId), 1, 5)
	return math.min(Levels.PenBase + Levels.PenPerLevel * (l - 1), Levels.PenMax)
end

-- Enclos affichables hors Savane : tous (plafond PenMax).
function Levels.allPenSlots(): number
	return Levels.PenMax
end

return Levels
