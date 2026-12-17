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

-- BEGIN ART3 DECOR (genere par blender/v5_assets_lua.py depuis art/out/decor/ids_decor.json : ids « Approved » seulement)
-- Decor de course (famille Decor, <= 8 pieces) : cles lues par Scenery.Biomes[...].Assets ; copies dans WildRushDecor par le serveur.
Assets.Decor = {
	acacia_a = 136091626931794, -- decor_acacia_a
	acacia_b = 118484838972325, -- decor_acacia_b
	rock_a = 116914115482587, -- decor_rock_big
	rock_b = 84776568146958, -- decor_rock_small
	termite_mound = 140199321495105, -- decor_termite_m
	termite_small = 74960465710472, -- decor_termite_s
	termite_tall = 138565252728131, -- decor_termite_l
	baobab = 110808969060081, -- decor_baobab
	cactus = 124323090562517, -- decor_cactus
	cactus_small = 115571129108663, -- decor_cactus_small
	pine = 91855521404581, -- decor_pine
	pine_snow = 97678413693287, -- decor_pine_snow
	palm = 116159631186142, -- decor_palm
	bush = 86655681374625, -- decor_bush
	cherry = 121599797042675, -- decor_cherry
	grass_tuft = 88581099430063, -- decor_grass_tuft
	pebbles = 81630519834204, -- decor_pebbles
}
-- Props (tonneaux, caisses, foin, clotures, panneau, drapeau, arche d'arrivee, pont, charrette, feu de camp, lanterne sur poteau, rails, wagon).
Assets.Props = {
	barrel = 89121928215886, -- prop_barrel
	barrels = 74384319594099, -- prop_barrels
	bridge = 140257253686275, -- prop_bridge
	campfire = 135551841182970, -- prop_campfire
	cart = 119960922468215, -- prop_cart
	crate = 125630315710466, -- prop_crate
	crates = 131020653476716, -- prop_crates
	fence = 127365126348109, -- prop_fence
	fence_corner = 79019221116562, -- prop_fence_corner
	finish_arch = 82853462870636, -- prop_finish_arch
	flag = 97247877339717, -- prop_flag
	haybales = 78199856766666, -- prop_haybales
	lantern = 126471058814195, -- prop_lantern
	minecart = 109623191036834, -- prop_minecart
	rails = 72351326871014, -- prop_rails
	sign = 126106704687097, -- prop_sign
}
-- Tuiles de sol 4 x 4 (herbe, sable, glace, eau), blocs biseautes pour le hub et les enclos.
Assets.Tiles = {
	grass = 140101284521142, -- tile_grass
	ice = 119733305493086, -- tile_ice
	sand = 105409391817284, -- tile_sand
	water = 103221239980180, -- tile_water
}
-- Batiments modulaires (famille Structure).
Assets.Buildings = {
	barn = 108632237221542, -- bld_barn
	lighthouse = 73425717189018, -- bld_lighthouse
	market_stall = 132307518548117, -- bld_market_stall
	pyramid = 120784406862725, -- bld_pyramid
	ruin_arch = 128851366483832, -- bld_ruin_arch
	saloon = 137466014678781, -- bld_saloon
	shelter = 110632833235555, -- bld_shelter
	temple = 78187463253572, -- bld_temple
	watchtower = 125618034612776, -- bld_watchtower
	windmill = 134479473317186, -- bld_windmill
}
-- Enclos-dioramas 11 x 11 par biome et par apparence (1 = niveaux 1-3, 2 = niveaux 4-6, 3 = niveaux 7-9 : Assets.penFor).
Assets.PenBiome = {
	Savanna = { 111899877948810, 81936583514559, 73585601703904 },
	Arctic = { 85739795041063, 106693406849060, 135942068913612 },
	Jungle = { 77191646849733, 112456840063835, 80013401803522 },
	Desert = { 81402904235177, 126069607869525, 76522269622243 },
	Mountain = { 106194863694515, 92212748547344, 94845327514207 },
	Ruins = { 90017935199478, 127748598555995, 126408636740160 },
	Farm = { 93443876754902, 114926945173842, 91778871156567 },
	Lake = { 135151975567115, 83318462978799, 107186994032267 },
	Taiga = { 117453393782969, 131454094664906, 106261193747700 },
	Plains = { 127242503171339, 72751082052902, 90619362766608 },
	Cherry = { 90146282037647, 135759447024780, 88717647556232 },
	Meadow = { 133016859650461, 106314782183342, 70658500952830 },
}
-- Enclos generiques par niveau d'amelioration (1 a 3), clones par BoatFactory : enclos savane Art V3.
Assets.Pen = { 111899877948810, 81936583514559, 73585601703904 }
-- Anciens ids (retour arriere) : remettre ces valeurs dans Assets.Decor / Assets.Pen.
Assets.Legacy = {
	Decor = {
		acacia_a = 89724348743135,
		acacia_b = 103316058129625,
		rock_a = 129844434780610,
		rock_b = 138889005115791,
		termite_mound = 75306880059404,
	},
	Pen = { 137854786186684, 127621461697596, 88115787612262 },
}
-- END ART3 DECOR

-- RETOURS v98 S14 : enclos-dioramas V6 (sol texture : bordure usee, grains, cailloux ; portillon a chapeaux dores) et
-- parcelles sans animal (Assets.PenState : Locked = enclos ferme sous bache rayee et cadenas, Free = herbe, sillons,
-- piquets). blender/v5_pens.py, ids Approved dans art/out/decor/ids_decor.json. Affectations de cles seulement ; les ids
-- V5 restent dans Assets.Legacy.PenBiomeV5 / PenV5.
Assets.Legacy.PenBiomeV5 = {}
for biome, set in pairs(Assets.PenBiome) do
	Assets.Legacy.PenBiomeV5[biome] = set
end
Assets.Legacy.PenV5 = table.clone(Assets.Pen)
for biome, set in pairs({
	Savanna = { 119821407565454, 127215587888491, 121607414318352 },
	Arctic = { 107316274610602, 109268890723521, 140667014208508 },
	Jungle = { 81301477281998, 79897640422995, 121211635915824 },
	Desert = { 82336944416749, 85010906342677, 86941581069481 },
	Mountain = { 82802478225963, 79747531289283, 130119948101377 },
	Ruins = { 125533778905577, 118035926824954, 87126271811832 },
	Farm = { 129776483873409, 84438923123568, 80299496392796 },
	Lake = { 111519734947665, 97094647051589, 83729494742062 },
	Taiga = { 74878602403423, 85354396370823, 111633323690451 },
	Plains = { 133436044849985, 109621303352481, 139959494623734 },
	Cherry = { 75852712342616, 94127027720246, 101473422063332 },
	Meadow = { 74250019504237, 110587715901492, 127572119893278 },
}) do
	Assets.PenBiome[biome] = set
end
for i, id in ipairs(Assets.PenBiome.Savanna) do
	Assets.Pen[i] = id
end
Assets.PenState = { Locked = 98470514337851, Free = 125182842350560 }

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
for key, old in pairs({
	Boat = { 104970672846797, 85040529417175, 73584111225317 },
	Cannon = 75794775628158,
}) do
	Assets.Legacy[key] = old
end

-- RETOURS v98 S14 (« ameliorer le graphisme des elements et du bateau ») : coque V6 (pont en planches miel a joints,
-- rambardes a balustres, cabine a colombages et toit rouge, mat et voile de poupe, proue effilee a volute et beaupre,
-- bouees, ancres, hublots en laiton), canon V6 (laiton, affut rouge-brun, grandes roues) et dirigeables lointains V6.
-- Ids Approved : art/out/bateau/ids_bateau.json. Mesures : manifest_bateau.json. Affectations de cles seulement ; les
-- ids V5 restent dans Assets.Legacy (BoatV5 / CannonV5 / ShipsV5) pour revenir en arriere.
Assets.Legacy.BoatV5 = { 75077402978923, 108517595796269, 120322967729756 }
Assets.Legacy.CannonV5 = { Id = 132032638857258, Size = { 1.926, 1.951, 3.085 }, OffZ = 0.056 }
Assets.Legacy.ShipsV5 = { 89702539966295, 76478802605610, 111226497617689 }
for i, v6 in ipairs({
	{ Id = 107627787705773, Size = { 26.532, 7.735, 20.567 }, DeckUp = 2.686, DeckZ = -0.947 },
	{ Id = 71767141033611, Size = { 26.532, 7.735, 35.138 }, DeckUp = 2.686, DeckZ = -8.232 },
	{ Id = 111089209744421, Size = { 26.532, 7.735, 49.71 }, DeckUp = 2.686, DeckZ = -15.518 },
}) do
	for k, v in pairs(v6) do
		Assets.Boat[i][k] = v
	end
end
Assets.Cannon = 85822589985547
Assets.CannonInfo.Size = { 2.188, 2.262, 3.619 }
Assets.CannonInfo.OffZ = 0.21
for i, v6 in ipairs({
	{ Id = 71791581503215, Size = { 2.628, 3.515, 5.518 } },
	{ Id = 85227233468985, Size = { 2.628, 3.515, 5.803 } },
	{ Id = 97753559271242, Size = { 2.686, 3.628, 4.089 } },
}) do
	Assets.Ambient.Ships[i].Id = v6.Id
	Assets.Ambient.Ships[i].Size = v6.Size
end
-- Saloon (ilot de fond, savane) et tour de guet (decor du pont) V6 plus riches (retours v98 S14 ; blender/v5_decor.py
-- bld_saloon_v6 / bld_watchtower_v6, ids Approved dans ids_decor.json). Anciens ids : Assets.Legacy.Buildings.
Assets.Legacy.Buildings = { saloon = Assets.Buildings.saloon, watchtower = Assets.Buildings.watchtower }
Assets.Buildings.saloon = 117334279908171
Assets.Buildings.watchtower = 83337826490814

-- Ilots flottants de l'arriere-plan du zoo (retours v98 S14 ; BoatFactory.mountBackdrop, repli : Assets.Tiles puis bloc
-- procedural) : une entree par tuile de biome. Span = plus grande dimension XZ (m), Top = dessus de l'ilot au-dessus du bas
-- de la boite (m) ; manifest_bateau.json, ids Approved dans ids_bateau.json.
Assets.Islets = {}
for key, v in pairs({
	sand = { Id = 132028490704421, Span = 4.63, Top = 3.214 },
	grass = { Id = 98714702367910, Span = 4.55, Top = 3.214 },
	ice = { Id = 83679392883095, Span = 4.618, Top = 3.214 },
	water = { Id = 105722262923446, Span = 4.643, Top = 3.214 },
}) do
	Assets.Islets[key] = v
end

-- Enclos-diorama d'un biome (Assets.PenBiome) pour un niveau d'habitat 1 a 9 : 3 apparences (1-3, 4-6, 7-9, REGLES R40).
-- Biome inconnu ou absent : enclos generique Assets.Pen (savane) ; nil si rien n'est approuve (enclos procedural).
function Assets.penTier(level: number?): number
	local lv = tonumber(level) or 1
	return math.clamp(math.ceil(lv / 3), 1, 3)
end
function Assets.penFor(biome: string?, level: number?): number?
	local tier = Assets.penTier(level)
	local set = biome and Assets.PenBiome and Assets.PenBiome[biome]
	return (set and set[tier]) or (Assets.Pen and Assets.Pen[tier]) or nil
end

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
	Leopard = 126838574805561, -- v5 (ART BIBLE V3, lot animaux felins)
	Hyena = 126269467252322, -- v5 (ART BIBLE V3, lot animaux felins)
	Cheetah = 123225015882002, -- v5 (ART BIBLE V3, lot animaux felins)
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
	-- Lot ART BIBLE V3 « animaux autres » : especes entrees au catalogue le 13/12 (Bison Glacier, Chameau Grande Muraille, Flamant Savane).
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

-- Anciens ids (modeles v4 de la Savane, 2026-12-07) remplaces par le lot v5 « animaux felins » (art/out/animaux_felins/
-- ids_animaux_felins.json, blender/v5_animaux_felins.py) : pour revenir en arriere.
for species, old in pairs({
	Leopard = 75188764422265,
	Hyena = 111730150294349,
	Cheetah = 112290992955780,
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

-- Retours de test 2 (S8 « meilleur graphisme des animaux ») : lot « animaux de base » refait en v6 (blender/v5_animaux_base.py :
-- corps, cous et tetes en loft arrondis, pattes articulees, criniere en touffes ; approuves 2026-12-14,
-- art/out/animaux_base/ids_animaux_base.json). Affectation par cle : l'id v5 precedent passe dans Assets.Legacy.
for species, id in pairs({
	Buffalo = 128300570269810,
	Zebra = 119993705791746,
	Elephant = 110681304643512,
	Giraffe = 115178135464018,
	Lion = 117384907379267,
	Gorilla = 89965143783279,
	Crocodile = 71391932945250,
	Tiger = 97887503865314,
	Rhino = 87674748028322,
	Ostrich = 83114366851926,
	Hippo = 91919659584350,
}) do
	Assets.Legacy[species] = Assets.Animals[species]
	Assets.Animals[species] = id
end

-- Retours de test 2 (S8) : lots « animaux autres » et « animaux felins » retouches (pattes articulees et musclees de
-- v5_kit_autres.leg, vautour trapu, bison hirsute, mouflon sans taches « vache », bois palmes de l'elan, rosettes du jaguar,
-- favoris du lynx, taches rondes des felins ; approuves 2026-12-14, ids_animaux_autres.json / ids_animaux_felins.json).
-- Affectation par cle : l'id precedent passe dans Assets.Legacy.
for species, id in pairs({
	Panda = 90785007235188,
	Wolf = 111724198435501,
	Fox = 131643992799109,
	Vulture = 109695768602800,
	Oryx = 115130952476887,
	Bison = 126568530492427,
	PolarBear = 81746348451351,
	Bear = 120023067479164,
	Camel = 106174831069175,
	Goat = 81241344661525,
	Mouflon = 101043035814748,
	Reindeer = 139601558283828,
	Deer = 77173652414192,
	Moose = 82675125803285,
	Yak = 120062896148999,
	Jaguar = 119670931235061,
	Lynx = 89749743072346,
	Llama = 112530221086737,
	Boar = 82387212683811,
	Leopard = 131846042940164,
	Hyena = 97319816571969,
	Cheetah = 114972796944772,
}) do
	Assets.Legacy[species] = Assets.Animals[species]
	Assets.Animals[species] = id
end

-- Test v114 « Ameliore le DETAIL des animaux » : animaux de base v7 (blender/v7_animaux_base.py : yeux a liseré et reflet,
-- naseaux, bouche, oreilles creuses, cornes a pointe sombre, sabots fendus, criniere en meches etagees, rayures et taches
-- suivant le corps, plis contrastes ; approuves 2026-12-17, art/out/animaux_base/ids_animaux_base.json).
-- Affectation par cle : l'id v6 precedent passe dans Assets.Legacy (retour arriere : le recopier dans Assets.Animals).
for species, id in pairs({
	Buffalo = 76259417005771,
	Zebra = 83529952469704,
	Elephant = 130295186707657,
	Giraffe = 102441361851469,
	Lion = 101583413048971,
	Rhino = 98867024447884,
	Hippo = 113411630120775,
	Ostrich = 135366704704797,
	Crocodile = 86392885540746,
	Gorilla = 118986781590317,
	Tiger = 125240654103883,
}) do
	Assets.Legacy[species] = Assets.Animals[species]
	Assets.Animals[species] = id
end

-- Test v114 (detail) : felins v7 (blender/v7_animaux_felins.py : pattes articulees coude / jarret, cou fondu dans le
-- poitrail, rosettes en anneaux ouverts, yeux a liseré ; approuves 2026-12-17, art/out/animaux_felins/ids_animaux_felins.json).
-- Affectation par cle : l'id v6 precedent passe dans Assets.Legacy.
for species, id in pairs({
	Leopard = 118030494881564,
	Hyena = 118131296355565,
	Cheetah = 130309466927762,
}) do
	Assets.Legacy[species] = Assets.Animals[species]
	Assets.Animals[species] = id
end

-- Test v114 (detail) : lot « animaux autres » v7 pour les especes les plus vues en course (blender/v7_animaux_autres.py :
-- yeux a liseré, bouche, doigts, selle du loup, bosse de l'ours, meches claires du bison, vautour epais, mouflon moins haut
-- sur pattes, rosettes du jaguar ; approuves 2026-12-17, art/out/animaux_autres/ids_animaux_autres.json).
-- Affectation par cle : l'id v6 precedent passe dans Assets.Legacy.
for species, id in pairs({
	Wolf = 77698757544031,
	Bear = 77124195936106,
	Panda = 86282749527983,
	Camel = 91430814840238,
	Bison = 124697376290766,
	Vulture = 122982173714445,
	Mouflon = 75878359781750,
	Jaguar = 113222066974052,
}) do
	Assets.Legacy[species] = Assets.Animals[species]
	Assets.Animals[species] = id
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
	Lion = 6.0, -- v7 : criniere moins haute (modele 2,02 au lieu de 2,16) : meme taille de corps qu'en v6 (6,4)
	-- Savane v4 : buffle ramene a 4.6 (audit V2 : la bosse faisait 1.2x le cavalier) ; les autres suivent RideHeight x 1.14,
	-- plafonnes pour que la longueur reste <= 11,5 studs (gabarit AssetGauge, troupeaux a MinSpacing 7). Le vautour est dimensionne sur son envergure.
	Buffalo = 4.6,
	Zebra = 5.9,
	Elephant = 7.1, -- v7 : oreilles plus hautes (modele 2,73 au lieu de 2,62) : meme taille de corps qu'en v6 (6,8)
	Giraffe = 9.1,
	Ostrich = 5.9,
	Vulture = 3.4, -- envergure ~7,5 pour 3,4 de haut (retours 2 : vautour trop petit, releve de 3,0)
	Leopard = 4.8,
	Hyena = 5.0,
	Cheetah = 4.8,
	Gorilla = 8.2, -- v7 : crete sagittale (modele 2,38 au lieu de 2,32) : meme taille de corps qu'en v6 (8,0)
	Crocodile = 2.8, -- audit final E5 : >= 2,8 (au-dessus des obstacles sautables de 2,5)
	Tiger = 5.2,
	Rhino = 6.0, -- v7 : oreilles en cornet (modele 1,96 au lieu de 1,91) : meme taille de corps qu'en v6 (5,9)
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
	Bear = 6.6, -- v7 : bosse plus haute (longueur 1,52 au lieu de 1,58 x hauteur) : meme taille de corps qu'en v6 (6,4)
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
	-- Lot v5 « animaux autres » (au catalogue depuis le 13/12) ; cervides, bouquetin et oryx releves : bois et cornes v5 plus hauts.
	Bison = 5.0,
	Camel = 6.5,
	Flamingo = 5.0,
}

-- Graphismes 2 (passe graphique des courses) : 5 petits decors de course Blender (blender/v5_graphismes2.py, ids « Approved »
-- dans art/out/graphismes2/ids_graphismes2.json) branches par AFFECTATION de cles (Assets.Decor n'est pas redeclare) ;
-- copies dans WildRushDecor par le serveur comme les autres cles Decor ; repli procedural dans Scenery.Kinds.
Assets.Decor.flower_tuft = 87815394984489 -- decor_flower_tuft (FlowerTuft)
Assets.Decor.rock_back = 78792109949817 -- decor_rock_back (BackRock : pierre et mousse)
Assets.Decor.rock_snow = 126170200616434 -- decor_rock_snow (BackRock : granit enneige)
Assets.Decor.ice_crystal = 71716025553759 -- decor_ice_crystal (IceSpike)
Assets.Decor.column_broken = 130269783763726 -- decor_column_broken (BrokenColumn)

return Assets
