--!strict
-- Config/PerfBudget : plafonds de rendu CLIENT par qualité (Ski_Quality 1..4), triangles estimés et réglages de l'adaptation automatique.
-- Logique pure dans Shared/PerfKit (testée par tests/perf_client.luau). Chiffres : docs/PERF.md. NON MESURÉ EN STUDIO.
local PerfBudget = {}

-- Forêt locale (ForestClient). Qualité 4 = valeurs historiques de WorldLife.Forest (900 studs / 1 700 éléments).
-- lod1 / lod2 : distance (studs) à partir de laquelle la variante _LOD1 / _LOD2 est prise ; lod2 <= 150 partout (LOD le plus bas dès 150 studs),
-- lod1 <= 100 partout (aucun LOD0 de plus de 6 k triangles au-delà de 100 studs). maxLod0 : nombre maximal d'éléments en LOD0 vivants.
-- maxTris : budget de triangles estimés (forêt seule). budgetMs : temps de création par image. shadowDist : CastShadow seulement en deçà.
PerfBudget.Forest = {
	[1] = { radius = 320, maxItems = 250, maxTris = 120000, maxLod0 = 12, lod1 = 45, lod2 = 90, budgetMs = 1.0, density = 0.4, shadowDist = 0 },
	[2] = { radius = 450, maxItems = 450, maxTris = 220000, maxLod0 = 24, lod1 = 60, lod2 = 110, budgetMs = 1.5, density = 0.5, shadowDist = 0 },
	[3] = { radius = 600, maxItems = 900, maxTris = 420000, maxLod0 = 50, lod1 = 80, lod2 = 130, budgetMs = 2.0, density = 1, shadowDist = 50 },
	[4] = { radius = 900, maxItems = 1700, maxTris = 900000, maxLod0 = 120, lod1 = 100, lod2 = 150, budgetMs = 3.0, density = 1, shadowDist = 80 },
}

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

-- Triangles estimés (assets/MESURES.txt, docs/FORET.md). Hors table : valeur par défaut selon le suffixe.
PerfBudget.Tris = {
	Tree_Spruce_A = 2484,
	Tree_Spruce_B = 2984,
	Tree_Spruce_C = 2044,
	Tree_Larch_A = 2876,
	Tree_Larch_B = 2348,
	Tree_Spruce_A_LOD1 = 352,
	Tree_Spruce_B_LOD1 = 444,
	Tree_Spruce_C_LOD1 = 432,
	Tree_Larch_A_LOD1 = 430,
	Tree_Larch_B_LOD1 = 464,
	Tree_Spruce_D = 5909,
	Tree_Spruce_D_LOD1 = 1631,
	Tree_Spruce_D_LOD2 = 823,
	Tree_Spruce_E = 3479,
	Tree_Spruce_E_LOD1 = 1163,
	Tree_Spruce_E_LOD2 = 599,
	Tree_Spruce_F = 7665,
	Tree_Spruce_F_LOD1 = 2051,
	Tree_Spruce_F_LOD2 = 883,
	Tree_Fir_A = 4217,
	Tree_Fir_A_LOD1 = 1217,
	Tree_Fir_A_LOD2 = 589,
	Sapling_Spruce = 1455,
	Sapling_Spruce_LOD1 = 555,
	Sapling_Spruce_LOD2 = 495,
	Tree_Pine_A = 1094,
	Tree_Pine_A_LOD1 = 270,
	Tree_Pine_A_LOD2 = 270,
	Tree_Birch_A = 792,
	Tree_Birch_A_LOD1 = 288,
	Tree_Birch_A_LOD2 = 288,
	Tree_Birch_B = 792,
	Tree_Birch_B_LOD1 = 288,
	Tree_Birch_B_LOD2 = 288,
	Shrub_Snow_A = 480,
	Shrub_Snow_B = 480,
	Log_Fallen = 140,
	Pole_Marker = 186,
	Chalet_A = 4215,
	Chalet_B = 2771,
	Chalet_C = 5675,
	Shop_Rental = 4024,
	Office_Pistes = 2494,
	Lodge_VIP = 4502,
}
PerfBudget.DefaultTris = { mesh = 1500, mesh_lod1 = 500, mesh_lod2 = 250, part = 12 } -- 12 = un pavé

-- Adaptation automatique de la qualité (AutoQuality) : abaisse d'un cran quand le p10 des fps passe sous `lowFps` pendant `windowSec`,
-- remonte seulement après `raiseAfterSec` stables (p10 >= raiseFps), avec un temps de blocage doublé à chaque nouvelle baisse (anti-oscillation).
PerfBudget.Auto = {
	sampleSec = 0.5, -- période d'échantillonnage des fps
	warmupSec = 15, -- rien avant : le chargement du monde ne compte pas
	windowSec = 10, -- fenêtre du p10 pour baisser
	lowFps = 24,
	raiseAfterSec = 60,
	raiseFps = 40,
	holdStartSec = 60, -- blocage de remontée après une baisse ; doublé à chaque baisse, plafonné à holdMaxSec
	holdMaxSec = 600,
	minQuality = 1,
}

PerfBudget.Diag = { intervalSec = 10 } -- journal [PerfSys] (attribut Workspace PerfDebug = true)

return PerfBudget
