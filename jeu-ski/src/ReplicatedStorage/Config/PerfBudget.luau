--!strict
-- Config/PerfBudget : plafonds de rendu CLIENT par qualité (Ski_Quality 1..4), triangles estimés et réglages de l'adaptation automatique.
-- Logique pure dans Shared/PerfKit (testée par tests/perf_client.luau). Chiffres : docs/PERF.md. NON MESURÉ EN STUDIO.
local PerfBudget = {}

-- Forêt locale (ForestClient). Qualité 4 = valeurs historiques de WorldLife.Forest (900 studs / 1 700 éléments).
-- lod1 / lod2 : distance (studs) à partir de laquelle la variante _LOD1 / _LOD2 est prise ; lod2 <= 150 partout (LOD le plus bas dès 150 studs),
-- lod1 <= 100 partout (aucun LOD0 de plus de 6 k triangles au-delà de 100 studs). maxLod0 : nombre maximal d'éléments en LOD0 vivants.
-- maxTris : budget de triangles estimés (forêt seule). Temps par image : ForestTime. shadowDist : CastShadow seulement en deçà.
PerfBudget.Forest = {
	[1] = { radius = 320, maxItems = 250, maxTris = 120000, maxLod0 = 12, lod1 = 45, lod2 = 90, density = 0.4, shadowDist = 0 },
	[2] = { radius = 450, maxItems = 450, maxTris = 220000, maxLod0 = 24, lod1 = 60, lod2 = 110, density = 0.5, shadowDist = 0 },
	[3] = { radius = 600, maxItems = 900, maxTris = 420000, maxLod0 = 50, lod1 = 80, lod2 = 130, density = 1, shadowDist = 50 },
	[4] = { radius = 900, maxItems = 1700, maxTris = 900000, maxLod0 = 120, lod1 = 100, lod2 = 150, density = 1, shadowDist = 80 },
}

-- Premier cran de l'adaptation automatique, avant de descendre d'une qualité : les arbres restent, en variante légère plus tôt et sans ombre ; le
-- sous-bois (buissons, souches, rochers, jeunes plants : un tiers des triangles) est éclairci par `under`, seuls les arbres les plus lointains
-- disparaissent. Sans ce cran, passer de 3 à 2 retirait d'un coup 70 % des arbres. Jamais choisi par le joueur. Chiffres : docs/PERF.md.
PerfBudget.ForestSoft = {
	[2] = { radius = 410, maxItems = 450, maxTris = 160000, maxLod0 = 6, lod1 = 25, lod2 = 60, density = 0.5, under = 0.4, shadowDist = 0 },
	[3] = { radius = 530, maxItems = 900, maxTris = 300000, maxLod0 = 12, lod1 = 35, lod2 = 70, density = 1, under = 0.42, shadowDist = 0 },
	[4] = { radius = 780, maxItems = 1700, maxTris = 600000, maxLod0 = 30, lod1 = 50, lod2 = 90, density = 1, under = 0.5, shadowDist = 0 },
}

-- Temps par image (ms) du calcul et de la création d'un bloc : part de la durée de l'image, bornée. Avant : un sous-bloc entier (11 à 56 ms) dans
-- une image. fill : premier remplissage et bloc sous les pieds du joueur (téléportation), rien d'autre à montrer. build : en jeu, assez pour suivre
-- une descente à 100 studs/s. idle : plan des blocs voisins préparé d'avance quand il n'y a rien à construire. refresh : variantes des arbres posés.
PerfBudget.ForestTime = {
	fill = { share = 0.35, min = 8, max = 20 },
	build = { share = 0.2, min = 2, max = 8 },
	idle = { share = 0.05, min = 0.5, max = 1.5 },
	refresh = { share = 0.05, min = 0.5, max = 2 },
}
-- Qualités 1 et 2 : plafonds plus bas (PerfKit.forestTime), l'image d'un téléphone lent est déjà longue. La descente à 100 studs/s reste servie :
-- `lune run tools/perf_forest_estimate.luau` et tests/perf_mobile.luau comparent le travail à fournir au temps alloué.
PerfBudget.ForestTimeLow = { maxQuality = 2, fill = 10, build = 4 }

-- Sapins plantés du village (World/PlantingVisuals) : détail complet en qualités 3 et 4, seuils de la forêt (Forest / ForestSoft) en dessous.
PerfBudget.Plantings = { fullFromQuality = 3 }

-- Détails de façade et mobilier (tag DecorDetail posé par DecorSwap, World/DetailClient) : masqués localement au-delà de `beyond` studs du
-- bâtiment, retour à `beyond - band`, seulement jusqu'à la qualité de décor `maxQuality`. Aucun élément solide ni interactif.
PerfBudget.Details = { beyond = 120, band = 20, maxQuality = 2, intervalSec = 0.5 }

-- Petites pièces d'équipement des AUTRES joueurs (World/RemoteGearClient), mêmes règles. Casque, skis et corps restent toujours affichés.
PerfBudget.RemoteGear = { beyond = 90, band = 10, maxQuality = 2, intervalSec = 0.5 }

-- Figurants articulés : la pose (clips + chaîne d'os) est recalculée 1 image sur N ; la position avance à chaque image.
PerfBudget.DollPoseEvery = { 2, 2, 1, 1 }

-- Textes d'écran réécrits à cette cadence (flèches, boussole et effets restent à chaque image). chronoFrameFrom : à partir de cette qualité, les
-- chronos au centième défilent à chaque image.
PerfBudget.Hud = { textHz = 10, chronoFrameFrom = 3 }

-- Rapport de performance (PerfReporter -> Analytics) : période et longueur d'un échantillon de fps.
PerfBudget.Report = { intervalSec = 30, sampleSec = 0.5 }

-- Piquets locaux (PoleClient) : pièces vivantes maximales par qualité (limites / bords de piste). Le rayon de lecture de la signalisation
-- reste >= 180 studs partout (signalisation visible à 150 studs).
PerfBudget.Poles = {
	[1] = { limitParts = 90, edgeParts = 90, limitRadius = 200, edgeRadius = 180, createPerPass = 12 },
	[2] = { limitParts = 120, edgeParts = 110, limitRadius = 260, edgeRadius = 180, createPerPass = 16 },
	[3] = { limitParts = 250, edgeParts = 220, limitRadius = 420, edgeRadius = 300, createPerPass = 24 },
	[4] = { limitParts = 250, edgeParts = 220, limitRadius = 420, edgeRadius = 300, createPerPass = 32 },
}

-- Particules d'ambiance (canons à neige, AmbientClient) : plafond de particules vivantes estimées (Rate × durée de vie) et de canons actifs.
-- Avant : 14 canons × 90 /s × ~2,1 s = jusqu'à ~2 600 particules vivantes. La neige d'ambiance est plafonnée à part (Config/Ambiences).
PerfBudget.Particles = {
	[1] = { maxLive = 80, cannons = 2 },
	[2] = { maxLive = 200, cannons = 4 },
	[3] = { maxLive = 400, cannons = 6 },
	[4] = { maxLive = 700, cannons = 8 },
}

-- Glisse : liaison animation-physique et retours sensoriels du joueur LOCAL (Modules/Glisse/GlisseAnimLink, GlisseFeedback).
-- ikRays : pieds posés par lancers de rayon (6 par image à ski) ; false = plan du sol de la physique (0 rayon).
-- lipRays : recherche de la lèvre des tremplins (16 rayons par recherche, 10 recherches par seconde).
-- maxEmitters : émetteurs de neige de glisse vivants (2 pour le joueur local, le reste pour les skieurs les plus proches).
-- maxRate : particules/s émises par le joueur local (gerbe + nuage) ; particules vivantes <= maxRate × 1,6 s (durée de vie max).
-- maxBurst : particules d'une gerbe de réception. maxLoops : boucles sonores de glisse audibles en même temps (les plus fortes).
-- maxSounds : sons de glisse simultanés, boucles comprises. hapticHz : cadence maximale des ordres de vibration.
-- Appareil tactile : plafonné à la qualité `GlisseMobileMax`, quelle que soit la qualité choisie.
PerfBudget.Glisse = {
	[1] = { ikRays = false, lipRays = false, maxEmitters = 3, maxRate = 90, maxBurst = 30, maxLoops = 3, maxSounds = 4, hapticHz = 15 },
	[2] = { ikRays = true, lipRays = true, maxEmitters = 4, maxRate = 140, maxBurst = 45, maxLoops = 4, maxSounds = 5, hapticHz = 20 },
	[3] = { ikRays = true, lipRays = true, maxEmitters = 6, maxRate = 220, maxBurst = 80, maxLoops = 5, maxSounds = 7, hapticHz = 30 },
	[4] = { ikRays = true, lipRays = true, maxEmitters = 8, maxRate = 320, maxBurst = 80, maxLoops = 5, maxSounds = 8, hapticHz = 30 },
}
PerfBudget.GlisseMobileMax = 1 -- aucun rayon d'animation sur tactile tant que le coût n'est pas mesuré sur un appareil
PerfBudget.GlisseDefault = 3

-- Triangles de chaque modèle, comptés dans les FBX livrés (tools/gen_model_parts.py ; tests/perf_rendu.luau vérifie l'égalité). Hors table : valeur
-- par défaut selon le suffixe.
PerfBudget.Tris = {
	Arbre_Mort = 332,
	Banc = 176,
	Banniere = 78,
	BonhommeNeige = 812,
	Bosquet_A = 4764,
	Bosquet_B = 6692,
	Bosquet_C = 3940,
	Boutique_A = 3930,
	Boutique_B = 4695,
	Buches = 592,
	CanonNeige = 288,
	Carpet_Belt = 1064,
	Carpet_Canopy = 1364,
	Chair_3 = 1084,
	Chair_4 = 1084,
	Chair_6 = 1084,
	Chalet_A = 4215,
	Chalet_B = 2771,
	Chalet_C = 5675,
	Dameuse = 912,
	Dragline_Plate = 628,
	Ecole_Ski = 4052,
	Fontaine = 2592,
	Garderie = 5547,
	Gare_Remontee = 3736,
	Gare_Telecabine_Haute = 4764,
	Gondola_Cabin = 2792,
	Gondola_Cabin_LOD1 = 748,
	Gondola_StationBottom = 3128,
	Gondola_StationTop = 2938,
	Hotel_A = 7188,
	Hotel_B = 5425,
	Lamp_Night = 280,
	Lampadaire = 252,
	Lodge_VIP = 4502,
	Log_Fallen = 140,
	Mazot_A = 1734,
	Mazot_B = 1638,
	Mur_Neige_A = 694,
	Mur_Neige_B = 694,
	Net_Fence_8 = 464,
	Office_Pistes = 3086,
	Pin_Nain = 292,
	Pole_Marker = 186,
	Pylon_Lift_A = 5162,
	Pylon_Lift_A_LOD1 = 516,
	Pylon_Lift_B = 6056,
	Pylon_Lift_B_LOD1 = 516,
	RatelierSkis = 444,
	Refuge_Sommet = 2628,
	Remisage_Dameuses = 4943,
	Restaurant_Terrasse = 3095,
	Rocher_A = 6731,
	Rocher_B = 6794,
	Rocher_C = 6636,
	Salon_VIP = 5947,
	Sapling_Spruce = 1384,
	Sapling_Spruce_LOD1 = 528,
	Sapling_Spruce_LOD2 = 290,
	Shop_Rental = 4616,
	Shrub_Snow_A = 324,
	Shrub_Snow_B = 324,
	Sign_Trail_Black = 452,
	Sign_Trail_Blue = 436,
	Sign_Trail_Freeride = 496,
	Sign_Trail_Green = 516,
	Sign_Trail_Red = 516,
	Souche = 280,
	Tree_Birch_A = 792,
	Tree_Birch_A_LOD1 = 288,
	Tree_Birch_A_LOD2 = 288,
	Tree_Birch_B = 792,
	Tree_Birch_B_LOD1 = 288,
	Tree_Birch_B_LOD2 = 288,
	Tree_Fir_A = 3931,
	Tree_Fir_A_LOD1 = 1196,
	Tree_Fir_A_LOD2 = 286,
	Tree_Larch_A = 1648,
	Tree_Larch_A_LOD1 = 360,
	Tree_Larch_B = 1688,
	Tree_Larch_B_LOD1 = 360,
	Tree_Pine_A = 1065,
	Tree_Pine_A_LOD1 = 236,
	Tree_Pine_A_LOD2 = 124,
	Tree_Spruce_A = 2409,
	Tree_Spruce_A_LOD1 = 246,
	Tree_Spruce_B = 2890,
	Tree_Spruce_B_LOD1 = 282,
	Tree_Spruce_C = 2036,
	Tree_Spruce_C_LOD1 = 226,
	Tree_Spruce_D = 4187,
	Tree_Spruce_D_LOD1 = 1484,
	Tree_Spruce_D_LOD2 = 278,
	Tree_Spruce_E = 3069,
	Tree_Spruce_E_LOD1 = 1084,
	Tree_Spruce_E_LOD2 = 272,
	Tree_Spruce_F = 5415,
	Tree_Spruce_F_LOD1 = 1692,
	Tree_Spruce_F_LOD2 = 294,
	-- équipement du joueur (ski : un seul ; la paire compte double)
	Equip_Baton = 632,
	Equip_Botte = 516,
	Equip_Casque = 1454,
	Equip_Cou = 504,
	Equip_Fixation = 396,
	Equip_Masque = 436,
	Equip_Sac = 680,
	Equip_Ski = 1080,
	Equip_Snowboard = 1732,
}
-- Triangles des pièces masquables de chaque bâtiment (DecorFit.isDetail) : retirés du compte quand World/DetailClient les masque. Vérifié par
-- tests/perf_mobile.luau contre les FBX. Le mobilier (DecorFit.FURNITURE) est masqué en entier.
PerfBudget.DetailTris = {
	Boutique_A = 1126,
	Boutique_B = 1204,
	Chalet_A = 1934,
	Chalet_B = 1214,
	Chalet_C = 2722,
	Ecole_Ski = 1182,
	Garderie = 1664,
	Gare_Remontee = 948,
	Gare_Telecabine_Haute = 878,
	Gondola_StationBottom = 274,
	Gondola_StationTop = 224,
	Hotel_A = 2662,
	Hotel_B = 2062,
	Lodge_VIP = 1202,
	Mazot_A = 784,
	Mazot_B = 784,
	Office_Pistes = 810,
	Refuge_Sommet = 458,
	Remisage_Dameuses = 1714,
	Restaurant_Terrasse = 630,
	Salon_VIP = 2160,
	Shop_Rental = 1174,
} :: { [string]: number }
PerfBudget.DefaultTris = { mesh = 1500, mesh_lod1 = 500, mesh_lod2 = 250, part = 12 } -- 12 = un pavé

-- Remontées locales (Lifts/LiftVisuals, Lifts/PylonVisuals), distances en studs depuis la caméra. lod1 : cabine et pylône en variante _LOD1
-- au-delà (hystérésis `lodBand` : retour au détail à lod - lodBand). full / half : porteur replacé à chaque image en deçà de `full`,
-- 1 image sur 2 jusqu'à `half`, 1 sur 3 ensuite. cut : au-delà, le porteur n'est ni affiché ni calculé (perdu dans le brouillard).
PerfBudget.Lifts = {
	[1] = { cabinLod1 = 90, pylonLod1 = 120, full = 120, half = 260, cut = 500 },
	[2] = { cabinLod1 = 120, pylonLod1 = 160, full = 160, half = 340, cut = 750 },
	[3] = { cabinLod1 = 150, pylonLod1 = 200, full = 200, half = 450, cut = 1100 },
	[4] = { cabinLod1 = 200, pylonLod1 = 260, full = 250, half = 600, cut = 1500 },
}
PerfBudget.LiftLodBand = 25
PerfBudget.LiftCutBand = 60

-- Traces de ski locales (World/MarkClient) : rayon d'existence autour de la caméra et création par passage (4 passages par seconde).
PerfBudget.Marks = {
	[1] = { radius = 140, createPerPass = 20 },
	[2] = { radius = 180, createPerPass = 30 },
	[3] = { radius = 250, createPerPass = 40 },
	[4] = { radius = 250, createPerPass = 60 },
}

-- Adaptation automatique de la qualité (AutoQuality). Deux limites, abaissées dans cet ordre quand le p10 des fps passe sous `lowFps`
-- pendant `windowSec` : d'abord la forêt ALLÉGÉE (attribut Ski_DecorSoft, ForestSoft : le premier cran ne se voit presque pas), puis le
-- DÉCOR (attribut Ski_DecorCap : forêt, porteurs, pylônes, traces, particules), cran par cran jusqu'à 1 ;
-- ensuite seulement la qualité générale (Ski_AutoCap : ombres du soleil, post-effets). Remontée dans l'ordre inverse, un cran après
-- `raiseAfterSec` stables (p10 >= raiseFps), avec un temps de blocage doublé quand une baisse annule une remontée (anti-oscillation).
PerfBudget.Auto = {
	sampleSec = 0.5, -- période d'échantillonnage des fps
	warmupSec = 15, -- rien avant : 15 s de jeu APRÈS la fin du chargement (gate)
	windowSec = 10, -- fenêtre du p10 pour baisser
	lowFps = 24,
	raiseAfterSec = 60,
	raiseFps = 33,
	holdStartSec = 60, -- blocage de remontée après une baisse ; doublé à chaque baisse qui annule une remontée, plafonné à holdMaxSec
	holdMaxSec = 600,
	manualGraceSec = 60, -- le joueur vient de choisir sa qualité : aucune baisse automatique pendant ce temps
	minQuality = 1,
	-- appareil très lent : réglage du joueur <= maxBase et médiane < medianFps sur windowSec -> décor 1 et qualité 1 d'un coup (sinon 3 crans, 30 s)
	direct = { maxBase = 2, medianFps = 16 },
	-- fin du chargement : terrain prêt, écran de chargement fermé, plus aucun modèle depuis modelsCalmSec ; attente totale bornée à maxWaitSec
	gate = { modelsCalmSec = 2, maxWaitSec = 200 },
}

-- Journal [PerfSys] (attribut Workspace PerfDebug = true). trial : mesure guidée, une fois par activation : après `afterSec`, chaque élément est
-- coupé `offSec` secondes ; les fps sont relevés après `settleSec` (stabilisation) et comparés aux `baseSec` précédentes.
PerfBudget.Diag = { intervalSec = 10, trial = { afterSec = 60, offSec = 8, settleSec = 2, baseSec = 4 } }

return PerfBudget
