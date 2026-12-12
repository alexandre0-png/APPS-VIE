-- Assets : identifiants Roblox des modeles approuves (obsidian-studio/Assets/Assets-crees.md, « Rodéo modèles v1 »).
-- Chargement dans Services/AssetLoader ; en cas d'echec, le jeu garde ses formes provisoires.
-- ATTENTION : decors et visiteurs sont a l'echelle reelle en studs ; les animaux sont normalises (hauteur 1) et doivent etre mis a l'echelle.
local Assets = {}

Assets.Visitors = {
	family1 = 130913172000186,
	guide = 74625492292885,
	kid = 101125271155206,
	scout = 82419950589019,
}

Assets.Decor = {
	acacia_a = 89724348743135,
	acacia_b = 103316058129625,
	rock_a = 129844434780610,
	rock_b = 138889005115791,
	termite_mound = 75306880059404,
}

-- LOT « BATEAU » V5 (art bible V3, blender/v5_bateau.py ; ids Approved par l'Assets API : art/out/bateau/ids_bateau.json).
-- Modeles en metres (1 m = Assets.StudsPerM studs dans le plan ZooDeck), avant du modele = -Z (Assets.ModelFront : passer
-- a "+Z" si Studio montre la proue a l'envers ; une seule valeur pour bateau, canon et ciel).
-- Mesures (manifest_bateau.json) : Size = boite englobante { X, Y, Z } en m (Z = longueur, proue a -Z) ; DeckUp = dessus du
-- pont au-dessus du bas de la boite ; DeckZ = z de l'origine ZooDeck (centre de la rangee 1, dessus du pont) par rapport au
-- centre de la boite. Repli : coque procedurale ZooDeck (BoatFactory) si le modele ne charge pas ou sort du gabarit.
Assets.StudsPerM = 3.5
Assets.ModelFront = "-Z"

-- Bateau : 3 etapes. Rows = rangees de parcelles du plan ZooDeck portees par la coque (2, 5, 8 : 6, 15, 24 parcelles) ;
-- Slots = ancienne regle d'etape (boatStageFor, conservee pour compatibilite).
Assets.Boat = {
	{ Id = 75077402978923, Slots = 2, Rows = 2, Size = { 27.828, 7.228, 20.486 }, DeckUp = 2.614, DeckZ = -0.957 },
	{ Id = 108517595796269, Slots = 4, Rows = 5, Size = { 27.828, 7.228, 35.057 }, DeckUp = 2.614, DeckZ = -8.242 },
	{ Id = 120322967729756, Slots = 6, Rows = 8, Size = { 27.828, 7.228, 49.629 }, DeckUp = 2.614, DeckZ = -15.529 },
}

-- Enclos par niveau d'amelioration d'habitat (1 a 3).
Assets.Pen = { 137854786186684, 127621461697596, 88115787612262 }

-- Canon (lot bateau V5) : canon de depart de la proue (BoatFactory, pieces Tube / Affut separees pour le recul) et canon de
-- la piste (Track). Mesures : Size en m, OffZ = z de l'origine du plan (ZooDeck.cannonPlan, centre du socle) par rapport au
-- centre de la boite ; le bas de la boite est sur le pont.
Assets.Cannon = 132032638857258
Assets.CannonInfo = { Size = { 1.926, 1.951, 3.085 }, OffZ = 0.056 }

function Assets.boatStageFor(penCount: number): number
	for i, stage in ipairs(Assets.Boat) do
		if penCount <= stage.Slots then
			return i
		end
	end
	return #Assets.Boat
end

-- Plus petite etape dont la coque porte `rows` rangees du plan ZooDeck (la derniere sinon).
function Assets.boatStageForRows(rows: number): number
	local r = (type(rows) == "number" and rows == rows) and rows or 0
	for i, stage in ipairs(Assets.Boat) do
		if r <= stage.Rows then
			return i
		end
	end
	return #Assets.Boat
end

-- Ciel d'ambiance du zoo (lot bateau V5) : 4 nuages voxel et 3 dirigeables lointains. Size en m (boite englobante).
Assets.Ambient = {
	Clouds = {
		{ Id = 100884907828759, Size = { 6.0, 2.314, 2.858 } },
		{ Id = 111854235631030, Size = { 7.714, 2.6, 2.572 } },
		{ Id = 74083862070773, Size = { 4.0, 2.314, 4.0 } },
		{ Id = 134511572329297, Size = { 7.857, 1.486, 1.714 } },
	},
	Ships = {
		{ Id = 89702539966295, Size = { 3.542, 3.658, 5.518 } },
		{ Id = 76478802605610, Size = { 3.542, 3.658, 5.803 } },
		{ Id = 111226497617689, Size = { 3.658, 3.771, 4.089 } },
	},
}

-- Anciens ids (retour arriere possible) : bateaux et canon FBX de blender/make_structures.py (abandonnes a la refonte C1).
Assets.Legacy = {
	Boat = { 104970672846797, 85040529417175, 73584111225317 },
	Cannon = 75794775628158,
}

Assets.Maps = {
	island1_diamond = 81419587477730, -- carte de l'ile 1 : losange 60x60, 5 socles (approuvee, commit ecaf75c)
}

-- Animaux approuves (aspect seulement) : identifiant par espece. Une espece absente garde sa forme procedurale.
Assets.Animals = {
	-- V5 « animaux de base » (Blender, ART BIBLE V3, approuves 2026-12-12 ; art/out/animaux_base/ids_animaux_base.json) :
	-- Buffalo, Zebra, Elephant, Giraffe, Lion, Gorilla, Crocodile, Tiger, Rhino, Ostrich, Hippo. Anciens ids : Assets.Legacy.
	-- (remplacent la Savane v4 du 2026-12-07 ; le lion v1 105771904895118 reste approuve mais n'est plus utilise)
	Buffalo = 107430572957931,
	Zebra = 104706111714056,
	Elephant = 108746094882280,
	Giraffe = 85669288184605,
	Lion = 82063978318038,
	-- (remplacent la Jungle R1 v1 : Gorille, Crocodile, Tigre, Rhinoceros)
	Gorilla = 124925721339745,
	Crocodile = 117556655556882,
	Tiger = 71627154889007,
	Rhino = 78583234349177,
	-- Savane v4 (approuves 2026-12-07, note Assets-crees.md « Rodéo modèles v4 »). Inertes tant que l'espèce n'est pas au catalogue.
	-- Lion ancestral (boss) : modele v4 approuve (note Rodeo modeles v4, 2026-12-07).
	LionAncestral = 81309476923403,
	Ostrich = 115897946343576,
	Vulture = 88156276967391, -- v5 (ART BIBLE V3, lot animaux autres)
	Leopard = 75188764422265,
	Hyena = 111730150294349,
	Cheetah = 112290992955780,
	-- Jungle, Desert, Canyon violet et Neige : modeles v1 style voxel approuves (note Assets-crees.md, 2026-12-07).
	-- Les cles sont les Id du Dex (Hippo = Hippopotame).
	Hippo = 112674560670293,
	Jaguar = 110358400185684, -- v5 (ART BIBLE V3, lot animaux autres)
	Parrot = 125858326165248, -- v5 (ART BIBLE V3, lot animaux autres)
	Boar = 107171467932816, -- v5 (ART BIBLE V3, lot animaux autres)
	Toucan = 128159903183160, -- v5 (ART BIBLE V3, lot animaux autres)
	Anaconda = 123991056577036, -- v5 (ART BIBLE V3, lot animaux autres)
	Fennec = 133182900541777,
	Jackal = 112321063650811,
	Falcon = 121802362636103,
	Oryx = 116567511504793, -- v5 (ART BIBLE V3, lot animaux autres)
	Puma = 82281703840955,
	Bat = 79707853704276,
	Monitor = 138586072988541,
	SnowPanther = 126449909101965,
	Mouflon = 94538461769127, -- v5 (ART BIBLE V3, lot animaux autres)
	Marmot = 138146680210782,
	Ptarmigan = 89284005527026,
	-- Iles 3 a 5 (v1 voxel, tools/blender/make_islands_v1.py ; approuves, ids rendus par l API Assets, art/out/assets_ids_iles.json) : Montagnes glacees, Terrains polaires, Antique.
	-- Glacier
	Goat = 82210319896853, -- v5 (ART BIBLE V3, lot animaux autres)
	Llama = 120022014131987, -- v5 (ART BIBLE V3, lot animaux autres)
	Fox = 72036459698942, -- v5 (ART BIBLE V3, lot animaux autres)
	Wolf = 137265013703023, -- v5 (ART BIBLE V3, lot animaux autres)
	Yak = 72335586456639, -- v5 (ART BIBLE V3, lot animaux autres)
	Moose = 92434204696358, -- v5 (ART BIBLE V3, lot animaux autres)
	Bear = 115620741427419, -- v5 (ART BIBLE V3, lot animaux autres)
	Lynx = 121441429738263, -- v5 (ART BIBLE V3, lot animaux autres)
	Eagle = 130524490232878, -- v5 (ART BIBLE V3, lot animaux autres)
	-- Polar
	Seal = 97025866398528,
	ArcticFox = 92128058801497,
	Reindeer = 91430491329670, -- v5 (ART BIBLE V3, lot animaux autres)
	Hare = 100978779104502,
	KingPenguin = 119755002144517, -- v5 (ART BIBLE V3, lot animaux autres)
	Walrus = 89467067279770,
	MuskOx = 136854814907345,
	EmperorPenguin = 107654030238968, -- v5 (ART BIBLE V3, lot animaux autres)
	SnowOwl = 138206515746150,
	PolarBear = 87438869857446, -- v5 (ART BIBLE V3, lot animaux autres)
	-- Olympus
	Deer = 132458737275943, -- v5 (ART BIBLE V3, lot animaux autres)
	Tortoise = 135736287001187,
	Minotaur = 102011923703645,
	Hydra = 91964031044054,
	-- GreatWall
	Horse = 83460920256366,
	Monkey = 85977669557984, -- v5 (ART BIBLE V3, lot animaux autres)
	Rooster = 116476451136015,
	Crane = 139010578344213,
	Pangolin = 122406465250587,
	Panda = 111272485260249, -- v5 (ART BIBLE V3, lot animaux autres)
	Kirin = 76737660469660,
	ChineseDragon = 75620082139914,
	-- Lot ART BIBLE V3 « animaux autres » : especes hors catalogue (modeles prets, inertes tant qu'elles n'y sont pas).
	Bison = 132524050493759,
	Camel = 134722669298983,
	Flamingo = 115084604053800,
}
-- Anciens ids (modeles v1 voxel / v4) remplaces par le lot v5 « animaux autres » : pour revenir en arriere.
for species, old in pairs({
	Anaconda = 95730770459269,
	Bear = 109527575288192,
	Boar = 120678990911284,
	Deer = 103525296951786,
	Eagle = 90970523099310,
	EmperorPenguin = 113948571556953,
	Fox = 106573952282449,
	Goat = 126993938591908,
	Jaguar = 75397904212601,
	KingPenguin = 121878912989404,
	Llama = 109083155443548,
	Lynx = 89026006325884,
	Monkey = 94325547241168,
	Moose = 78946154882591,
	Mouflon = 99626585355652,
	Oryx = 111174958200240,
	Panda = 88514789987135,
	Parrot = 125563956562713,
	PolarBear = 86417728852156,
	Reindeer = 74000867972828,
	Toucan = 117043508542908,
	Vulture = 109664361974312,
	Wolf = 127038441476579,
	Yak = 78574293699581,
}) do
	Assets.Legacy[species] = old
end

-- Faune d'ambiance (decor, <= 8 pieces) : oiseau perche v5 (ART BIBLE V3).
Assets.Ambient.Bird = 125381402957010
-- Anciens modeles approuves remplaces par le lot V5 « animaux de base » (retour arriere : recopier l'id dans Assets.Animals).
for species, old in pairs({
	Buffalo = 101316280094946,
	Zebra = 92995114132111,
	Elephant = 78255550485357,
	Giraffe = 120857279711131,
	Lion = 119021357725206,
	Gorilla = 88803706146227,
	Crocodile = 83937925629139,
	Tiger = 84937855671378,
	Rhino = 127529494743406,
	Ostrich = 105306996316867,
	Hippo = 120167606261918,
}) do
	Assets.Legacy[species] = old
end

-- Hauteur visee (studs) des modeles approuves a l'echelle de jeu (modeles normalises a 1 au depart).
-- Hauteur TOTALE du modele (boite englobante) ; point de depart historique : RideHeight x 1.14 (Lion 5.6 -> 6.4), avec des
-- exceptions (buffle, elephant, vautour...). La coherence avec RideHeight passe par le DOS (SeatPose) : RideHeight - dos
-- reste dans [-0.5 ; 2.5] studs (tests/assetgauge.luau), ecart compense cote client par RideFX.
-- Audit final : plancher 2,8 studs (Assets.MinAnimalHeight), longueur <= 11,5 (AssetGauge.Families.Animal.MaxLen,
-- verifie contre les manifestes art/out/models*/manifest_*.json par tests/assetgauge.luau). Le dos (selle) = SeatPose.
Assets.MinAnimalHeight = 2.8
Assets.AnimalHeight = {
	LionAncestral = 9, -- boss (BOSS_HEIGHT) ; aussi utilisable comme monture exclusive (audit E13)
	Lion = 6.4,
	-- Savane v4 : buffle ramene a 4.6 (audit V2 : la bosse faisait 1.2x le cavalier) ; les autres suivent RideHeight x 1.14,
	-- plafonnes pour que la longueur reste <= 11,5 studs (gabarit AssetGauge, troupeaux a MinSpacing 7). Le vautour est dimensionne sur son envergure.
	Buffalo = 4.6,
	Zebra = 5.9,
	Elephant = 6.8,
	Giraffe = 9.1,
	Ostrich = 5.9,
	Vulture = 3.0, -- envergure ~7 pour 3 de haut (ailes deployees : 2.4x la hauteur)
	Leopard = 4.8,
	Hyena = 5.0,
	Cheetah = 4.8,
	Gorilla = 8.0,
	Crocodile = 2.8, -- audit final E5 : >= 2,8 (au-dessus des obstacles sautables de 2,5)
	Tiger = 5.2,
	Rhino = 5.9,
	Hippo = 5.3, -- longueur 2,14 x 5,3 = 11,3 (avant 12,2)
	Jaguar = 4.7, -- audit final E5 : longueur 2,42 x 4,7 = 11,4 (avant 13,8)
	Parrot = 4.3,
	Boar = 3.6,
	Toucan = 4.1,
	Anaconda = 2.8, -- >= 2,8 (longueur 3,05 x 2,8 = 8,5)
	Fennec = 3.4,
	Jackal = 3.6,
	Falcon = 4.1,
	Oryx = 5.8,
	Puma = 4.6, -- longueur 2,46 x 4,6 = 11,3 (avant 12,8)
	Bat = 3.9,
	Monitor = 2.8, -- >= 2,8 (longueur 3,8 x 2,8 = 10,6)
	SnowPanther = 4.4, -- longueur 2,58 x 4,4 = 11,4 (avant 14,2)
	Mouflon = 4.1,
	Marmot = 2.8, -- >= 2,8
	Ptarmigan = 3.4,
	-- Iles 3 a 5 : RideHeight x 1.14, plafonne pour que la longueur reste <= ~11.5 studs.
	-- Glacier
	Goat = 4.6,
	Llama = 5.7,
	Fox = 3.4,
	Wolf = 5.0,
	Yak = 6.3, -- plafonne : longueur ~11.5 studs
	Moose = 7.3,
	Bear = 6.4,
	Lynx = 4.8,
	Eagle = 5.0,
	-- Polar
	Seal = 2.8, -- >= 2,8
	ArcticFox = 3.4,
	Reindeer = 6.8,
	Hare = 3.0,
	KingPenguin = 3.6,
	Walrus = 4.6,
	MuskOx = 5.9,
	EmperorPenguin = 4.1,
	SnowOwl = 4.1,
	PolarBear = 5.4, -- plafonne : longueur 2,1 x 5,4 = 11,3 studs
	-- Olympus
	Deer = 5.8,
	Tortoise = 3.4,
	Minotaur = 7.5,
	Hydra = 4.7, -- plafonne : longueur ~11.5 studs
	-- GreatWall
	Horse = 6.2,
	Monkey = 3.9,
	Rooster = 3.0,
	Crane = 5.2,
	Pangolin = 2.8, -- >= 2,8
	Panda = 5.7,
	Kirin = 6.4,
	ChineseDragon = 3.5, -- plafonne : longueur ~11.5 studs
	-- Lot v5 « animaux autres » (hors catalogue) ; cervides, bouquetin et oryx releves : bois et cornes v5 plus hauts.
	Bison = 5.0,
	Camel = 6.5,
	Flamingo = 5.0,
}

return Assets
