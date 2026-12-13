-- BossDefs : boss des iles autres que la savane (donnees + generateur, logique PURE). 3 boss par ile, niveaux 3, 4 et 5.
-- La savane (Buffle alpha, Eléphant ancestral, Lion ancestral) est definie a la main dans LionBoss.lua.
-- Rang 1 = 2 phases, rang 2 et 3 = 3 phases ; la difficulte monte avec l'ile (preavis des charges plus court, pieces plus
-- elevees). Chaque phase suit le meme principe que le Lion : charges (hasard, visees, feinte) puis une epreuve de monture
-- (Heavy / High / Swift). Toutes les valeurs sont des DEFAUTS a regler au playtest. Les especes des boss viennent du Dex.
-- Iles branchees au jeu (Progress, BossRoster) : Jungle, Montagnes glacees (Glacier), Terrains polaires (Polar) et Antique
-- (3 boss chacune : niveaux 3, 4 et 5 ; le boss de niveau 5 est le boss final de l'ile, celui de l'Antique est le boss final
-- du jeu). Desert, Canyon violet et Neige sont EN SOMMEIL : leurs boss restent definis (trophees et animaux exclusifs deja
-- gagnes, rejeu de BossRoster.list) mais n'ouvrent plus aucune ile. Les autres iles restent des DONNEES.
local Islands
local Economy
if script and script.Parent then
	Islands = require(script.Parent:WaitForChild("Islands"))
	Economy = require(script.Parent:WaitForChild("Economy"))
else
	Islands = require("./Islands")
	Economy = require("./Economy")
end

local BossDefs = {}

-- Chaine de progression (Islands.Order) : l'ile suivante est ouverte par la victoire sur le dernier boss de l'ile.
BossDefs.IslandOrder = Islands.Order
-- Toutes les iles dont les boss sont enregistres (LionBoss.BOSSES) : chaine, puis sommeil, puis iles futures.
BossDefs.Future = { "Outback", "Jurassic", "Fantasy", "Ocean" }
BossDefs.AllIslands = {}
for _, list in ipairs({ Islands.Order, Islands.Dormant, BossDefs.Future }) do
	for _, id in ipairs(list) do
		table.insert(BossDefs.AllIslands, id)
	end
end

-- Couleurs du contour par phase (3 teintes) pour chaque ile.
BossDefs.Colors = {
	Jungle = { { 60, 160, 60 }, { 20, 110, 70 }, { 200, 240, 90 } },
	Antique = { { 236, 228, 210 }, { 212, 170, 70 }, { 70, 170, 130 } }, -- marbre, or, jade
	Desert = { { 176, 71, 44 }, { 214, 150, 90 }, { 255, 210, 90 } },
	PurpleCanyon = { { 176, 150, 214 }, { 150, 125, 200 }, { 232, 220, 250 } },
	Snow = { { 226, 236, 246 }, { 150, 195, 230 }, { 255, 255, 255 } },
	Glacier = { { 120, 190, 230 }, { 70, 130, 220 }, { 235, 248, 255 } },
	Outback = { { 220, 130, 50 }, { 190, 70, 40 }, { 255, 210, 90 } },
	Polar = { { 200, 225, 240 }, { 120, 170, 220 }, { 255, 255, 255 } },
	Jurassic = { { 150, 130, 60 }, { 170, 70, 40 }, { 230, 200, 80 } },
	Fantasy = { { 190, 90, 220 }, { 100, 120, 240 }, { 255, 230, 140 } },
	Ocean = { { 40, 130, 200 }, { 20, 80, 160 }, { 120, 230, 230 } },
}

-- Boss par ile : Id, Name, Species (Dex), Level, Rank (1 a 3), Needs = etapes d'epreuve de chaque phase, Moves = nom de
-- l'epreuve de chaque phase, Height (studs).
BossDefs.Islands = {
	-- Antique (Olympe + Grande Muraille) : Minotaure alpha et Kirin ancestral (defis des niveaux 3 et 4), Hydre ancestrale
	-- (boss final du jeu, niveau 5). Especes du Dex : Minotaur, Hydra (Olympus), Kirin (GreatWall).
	Antique = {
		{
			Id = "MinotaurAlpha",
			Name = "Minotaure alpha",
			Species = "Minotaur",
			Level = 3,
			Rank = 1,
			Height = 9,
			Needs = { { "Heavy" }, { "Swift" } },
			Moves = { "Coup de cornes", "Labyrinthe" },
		},
		{
			Id = "KirinAncestral",
			Name = "Kirin ancestral",
			Species = "Kirin",
			Level = 4,
			Rank = 2,
			Height = 9,
			Needs = { { "Swift" }, { "High", "Swift" }, { "Heavy", "High" } },
			Moves = { "Galop céleste", "Nuage de jade", "Tonnerre impérial" },
		},
		{
			Id = "HydraAncestral",
			Name = "Hydre ancestrale",
			Species = "Hydra",
			Level = 5,
			Rank = 3,
			Height = 11,
			Needs = { { "High" }, { "Heavy", "Swift" }, { "Swift", "High", "Heavy" } },
			Moves = { "Sept têtes", "Marée venimeuse", "Renaissance de l'hydre" },
		},
	},
	Jungle = {
		{
			Id = "GorillaAlpha",
			Name = "Gorille alpha",
			Species = "Gorilla",
			Level = 3,
			Rank = 1,
			Height = 8,
			Needs = { { "Swift" }, { "Heavy" } },
			Moves = { "Bond", "Martèlement" },
		},
		{
			Id = "JaguarAncestral",
			Name = "Jaguar ancestral",
			Species = "Jaguar",
			Level = 4,
			Rank = 2,
			Height = 8,
			Needs = { { "Heavy" }, { "Swift", "High" }, { "High", "Swift" } },
			Moves = { "Embuscade", "Double bond", "Griffes de la nuit" },
		},
		{
			Id = "AnacondaAncestral",
			Name = "Anaconda ancestrale",
			Species = "Anaconda",
			Level = 5,
			Rank = 3,
			Height = 9,
			Needs = { { "High" }, { "Heavy", "Swift" }, { "Swift", "High", "Heavy" } },
			Moves = { "Constriction", "Étreinte", "Mue ancestrale" },
		},
	},
	Desert = {
		{
			Id = "OryxAncestral",
			Name = "Oryx ancestral",
			Species = "Oryx",
			Level = 5,
			Rank = 3,
			Height = 9,
			Needs = { { "Heavy" }, { "Swift", "High" }, { "High", "Heavy", "Swift" } },
			Moves = { "Charge des cornes", "Ruée du canyon", "Fureur de l'Oryx" },
		},
	},
	PurpleCanyon = {
		{
			Id = "PumaAncestral",
			Name = "Puma ancestral",
			Species = "Puma",
			Level = 5,
			Rank = 3,
			Height = 8,
			Needs = { { "Swift" }, { "Heavy", "High" }, { "Swift", "High", "Heavy" } },
			Moves = { "Bond des falaises", "Écho de cristal", "Griffes d'améthyste" },
		},
	},
	Snow = {
		{
			Id = "SnowPantherAncestral",
			Name = "Panthère des neiges ancestrale",
			Species = "SnowPanther",
			Level = 5,
			Rank = 3,
			Height = 8,
			Needs = { { "High" }, { "Swift", "Heavy" }, { "Heavy", "High", "Swift" } },
			Moves = { "Filature", "Tempête blanche", "Éclipse des neiges" },
		},
	},
	Glacier = {
		{
			Id = "WolfAlpha",
			Name = "Loup alpha",
			Species = "Wolf",
			Level = 3,
			Rank = 1,
			Height = 7,
			Needs = { { "Swift" }, { "High" } },
			Moves = { "Meute", "Hurlement" },
		},
		{
			Id = "BearAncestral",
			Name = "Ours ancestral",
			Species = "Bear",
			Level = 4,
			Rank = 2,
			Height = 9,
			Needs = { { "High" }, { "Heavy", "High" }, { "Swift", "Heavy" } },
			Moves = { "Patte glacée", "Avalanche", "Rugissement des cimes" },
		},
		{
			Id = "EagleAncestral",
			Name = "Aigle ancestral",
			Species = "Eagle",
			Level = 5,
			Rank = 3,
			Height = 8,
			Needs = { { "Swift" }, { "High", "Swift" }, { "Heavy", "Swift", "High" } },
			Moves = { "Piqué", "Tempête", "Cri du sommet" },
		},
	},
	Outback = {
		{
			Id = "DingoAlpha",
			Name = "Dingo alpha",
			Species = "Dingo",
			Level = 3,
			Rank = 1,
			Height = 7,
			Needs = { { "Heavy" }, { "Swift" } },
			Moves = { "Morsure", "Course folle" },
		},
		{
			Id = "KangarooAncestral",
			Name = "Kangourou ancestral",
			Species = "Kangaroo",
			Level = 4,
			Rank = 2,
			Height = 9,
			Needs = { { "High" }, { "Swift", "High" }, { "Heavy", "High" } },
			Moves = { "Bond géant", "Direct du droit", "Coup de queue" },
		},
		{
			-- (avant : Chameau ancestral ; le Chameau est passe a la Grande Muraille pour entrer au catalogue de course, et un boss
			-- prend une espece de son ile. Ile future : donnees seulement, aucun joueur ne l'a rencontre.)
			Id = "EmuAncestral",
			Name = "Émeu ancestral",
			Species = "Emu",
			Level = 5,
			Rank = 3,
			Height = 10,
			Needs = { { "Heavy" }, { "High", "Heavy" }, { "Swift", "Heavy", "High" } },
			Moves = { "Tempête de sable", "Mirage", "Colère du bush" },
		},
	},
	Polar = {
		{
			Id = "WalrusAlpha",
			Name = "Morse alpha",
			Species = "Walrus",
			Level = 3,
			Rank = 1,
			Height = 8,
			Needs = { { "Heavy" }, { "High" } },
			Moves = { "Défenses", "Banquise" },
		},
		{
			Id = "MuskOxAncestral",
			Name = "Bœuf musqué ancestral",
			Species = "MuskOx",
			Level = 4,
			Rank = 2,
			Height = 9,
			Needs = { { "Swift" }, { "Heavy", "Swift" }, { "High", "Heavy" } },
			Moves = { "Charge givrée", "Rempart", "Blizzard" },
		},
		{
			Id = "PolarBearAncestral",
			Name = "Ours polaire ancestral",
			Species = "PolarBear",
			Level = 5,
			Rank = 3,
			Height = 11,
			Needs = { { "High" }, { "Swift", "Heavy" }, { "Heavy", "High", "Swift" } },
			Moves = { "Fissure", "Souffle arctique", "Fureur blanche" },
		},
	},
	Jurassic = {
		{
			Id = "VelociraptorAlpha",
			Name = "Vélociraptor alpha",
			Species = "Velociraptor",
			Level = 3,
			Rank = 1,
			Height = 7,
			Needs = { { "Swift" }, { "High" } },
			Moves = { "Chasse en meute", "Griffe faucille" },
		},
		{
			Id = "TriceratopsAncestral",
			Name = "Tricératops ancestral",
			Species = "Triceratops",
			Level = 4,
			Rank = 2,
			Height = 10,
			Needs = { { "Heavy" }, { "Swift", "Heavy" }, { "High", "Heavy" } },
			Moves = { "Charge à trois cornes", "Piétinement", "Cataclysme" },
		},
		{
			Id = "TRexAncestral",
			Name = "Tyrannosaure ancestral",
			Species = "TRex",
			Level = 5,
			Rank = 3,
			Height = 12,
			Needs = { { "Swift" }, { "Heavy", "High" }, { "High", "Swift", "Heavy" } },
			Moves = { "Mâchoire", "Rugissement du roi", "Extinction" },
		},
	},
	Fantasy = {
		{
			Id = "GriffinAlpha",
			Name = "Griffon alpha",
			Species = "Griffin",
			Level = 3,
			Rank = 1,
			Height = 8,
			Needs = { { "High" }, { "Swift" } },
			Moves = { "Serres", "Vent d'orage" },
		},
		{
			Id = "PhoenixAncestral",
			Name = "Phénix ancestral",
			Species = "Phoenix",
			Level = 4,
			Rank = 2,
			Height = 9,
			Needs = { { "Swift" }, { "High", "Swift" }, { "Heavy", "High" } },
			Moves = { "Flamme", "Renaissance", "Soleil noir" },
		},
		{
			Id = "DragonAncestral",
			Name = "Dragon ancestral",
			Species = "Dragon",
			Level = 5,
			Rank = 3,
			Height = 12,
			Needs = { { "Heavy" }, { "High", "Heavy" }, { "Swift", "High", "Heavy" } },
			Moves = { "Souffle", "Tempête de feu", "Colère du dragon" },
		},
	},
	Ocean = {
		{
			Id = "HammerheadAlpha",
			Name = "Requin-marteau alpha",
			Species = "Hammerhead",
			Level = 3,
			Rank = 1,
			Height = 8,
			Needs = { { "Swift" }, { "Heavy" } },
			Moves = { "Rôdeur", "Coup de marteau" },
		},
		{
			Id = "OrcaAncestral",
			Name = "Orque ancestrale",
			Species = "Orca",
			Level = 4,
			Rank = 2,
			Height = 10,
			Needs = { { "High" }, { "Swift", "High" }, { "Heavy", "Swift" } },
			Moves = { "Bond", "Chant des abysses", "Raz-de-marée" },
		},
		{
			Id = "GiantSquidAncestral",
			Name = "Calmar géant ancestral",
			Species = "GiantSquid",
			Level = 5,
			Rank = 3,
			Height = 12,
			Needs = { { "Heavy" }, { "Swift", "High" }, { "High", "Heavy", "Swift" } },
			Moves = { "Tentacules", "Encre", "Kraken" },
		},
	},
}

local PHASE_NAMES = { "L'assaut", "La traque", "La furie" }
local AIMS = { "random", "aimed", "feint" }
local HP = { { 2, 3 }, { 2, 3, 3 }, { 3, 3, 4 } } -- points de vie par phase, selon le rang
local HEARTS = { 4, 3, 3 }

-- Palier de difficulte et de pieces : rang dans la chaine ; une ile en sommeil garde son ancien rang (Islands.LegacyOrder :
-- memes pieces qu'avant pour ses rejeux) ; une ile future vient apres l'Antique.
local function islandIndex(island: string): number
	local r = Islands.rank(island) or table.find(Islands.LegacyOrder, island)
	if r then
		return r
	end
	local f = table.find(BossDefs.Future, island)
	return f and (#Islands.Order + f) or 1
end
BossDefs.tier = islandIndex

-- Ile ouverte par la victoire sur le dernier boss de l'ile (nil pour l'Antique, ile finale, et hors chaine).
function BossDefs.nextIsland(island: string): string?
	return Islands.next(island)
end

-- Configuration de combat d'un boss (meme forme que LionBoss.CONFIG).
function BossDefs.build(island: string, def)
	local tier = islandIndex(island)
	local phases = {}
	for i, steps in ipairs(def.Needs) do
		local aim = AIMS[math.min(i, #AIMS)]
		local telegraph = math.max(1.0, 1.6 - 0.1 * (i - 1) - 0.03 * (tier - 1))
		local lanes = (def.Rank == 1) and 2 or 3
		local pattern = { { Kind = "charge", Lanes = lanes, Aim = aim, Telegraph = telegraph, Active = 0.45 } }
		if def.Rank == 3 and i >= 2 then
			table.insert(
				pattern,
				{ Kind = "charge", Lanes = 3, Aim = aim, Telegraph = math.max(1.0, telegraph - 0.1), Active = 0.45 }
			)
		end
		table.insert(pattern, {
			Kind = "trial",
			Id = def.Moves[i],
			Steps = steps,
			StepTime = math.max(2.4, 4.4 - 0.6 * (#steps - 1) - 0.05 * tier),
		})
		table.insert(phases, {
			Id = i,
			Name = PHASE_NAMES[math.min(i, 3)] .. " : " .. def.Moves[i],
			Behaviour = aim,
			Hp = HP[def.Rank][i],
			Pattern = pattern,
		})
	end
	local isFinal = def.Level == 5
	local zone = Islands.zonesOf(island)[1] or island -- l'Antique : multiplicateur de sa premiere zone
	local mult = Economy.zoneMult(zone)
	local future = table.find(BossDefs.Future, island)
	if future then
		mult = 3.2 + 0.4 * future -- iles futures (donnees seulement) : apres l'Antique (3,2)
	end
	return {
		Id = def.Id,
		Name = def.Name,
		Species = def.Species,
		Island = island,
		Height = def.Height,
		StageColors = BossDefs.Colors[island],
		Hearts = HEARTS[def.Rank],
		Invuln = 1.5,
		IntroTime = 2.5,
		PhaseBreak = 3,
		Gap = 0.9,
		Reward = {
			-- Lot 4 (V2 section 3.6) : rejeu 200 x mult. d'ile (boss final) ou 100 x mult. (defi facultatif) ; premiere victoire
			-- d'un defi 300 (niveau 3) / 500 (niveau 4) x mult. ; boss final : 0 (recompense du niveau 5, LevelRewards).
			Coins = math.floor((isFinal and 200 or 100) * mult + 1e-6),
			FirstBonus = isFinal and 0 or math.floor((def.Level == 3 and 300 or 500) * mult + 1e-6),
			Trophy = def.Id,
			Animal = def.Id,
			AnimalName = def.Name,
			Unlocks = isFinal and BossDefs.nextIsland(island) or nil,
		},
		Phases = phases,
	}
end

return BossDefs
