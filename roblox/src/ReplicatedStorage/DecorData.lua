-- ModuleScript : ReplicatedStorage/Shared/DecorData
-- Lot 8B-décor : DONNÉES PURES des modèles Blender de décor de carte (lots 15, 16 et 17 de Assets-crees). Aucune logique, aucun service Roblox :
-- la logique est dans ServerScriptService/Decor (placement, budgets, repli procédural) et les tests dans tests/decor.luau.
-- Une « famille » = un modèle Blender + sa règle de pose RELATIVE à la carte (zone), sa taille cible, son empreinte, son quota et son repli procédural.
-- Les modèles déjà branchés AILLEURS ne sont PAS repris ici (voir `wired`) : maisons house.l2..l7 (Config.Assets.models.house), arbres lot 11
-- (models.trees), décor de village lot 12 (models.scenery). Les 12 modèles du lot 17 sont de NOUVELLES variétés qui s'ajoutent sans les remplacer.
--
-- Champs d'une famille :
--   id        identifiant InsertService du modèle (entier > 0) ; lot = lot de Assets-crees ; cap = plafond de Parts accepté au chargement
--   zone      règle de pose : "plazaRim" (couronne de la place du marché), "stallSide" (autour des étals), "region" (rectangle de la carte),
--             "pathSide" (le long des chemins pavés), "pathSign" (premier point d'un chemin hors de la place, avec libellé), "lakeShore",
--             "lakeWater", "lakeIsle", et les ANCRES "hall", "bigEgg", "arena", "arenaGate" (superpositions d'un élément procédural existant)
--   count     nombre d'exemplaires voulus ; height | length = taille cible en studs (length = plus grande arête horizontale) ; r = rayon d'empreinte
--   share     part maximale du budget Blender (0..1) que la famille peut consommer ; fb = repli procédural { name, ... } ou nil (ancres : le procédural existe déjà)
--   fbMax     nombre maximal d'exemplaires de repli procédural pour la famille
local DecorData = {}

DecorData.version = 1
DecorData.keyPrefix = "m:decor." -- clé de statut Assets : "m:decor.<famille>" (rapport F3 : catégorie « decor »)

-- Budgets (Parts). `blender` = pire cas réel des modèles posés (coût MESURÉ au chargement, pas le plafond) ; `fallback` = Parts procédurales de repli.
-- Surchargés par Config.Assets.decorBudgetParts / decorFallbackParts. Somme <= 1240 : la carte reste sous Config.Map.totalBudgetParts (7000) (marge mesurée : 7000 - 4990 = 2010 dans le calcul de tests/run.luau).
DecorData.budget = { blender = 1000, fallback = 240, groves = 800 } -- groves : bosquets texturés (lot « modèles texturés »), budget propre, surchargé par Config.Assets.groveBudgetParts

-- Kiosque central (autre mission) : disque réservé au centre de la place, rien n'y est posé. Surchargé par Config.Map2.kiosk ou Config.KIOSK ({ x, z, r }).
-- Mesure du modèle hub_kiosk : socle de diamètre 15,4 -> rayon 7,7 ; marge de circulation comprise.
DecorData.kiosk = { x = 0, z = 0, r = 12 }

-- Emprises déjà posées par Builder.dressArena : { x, z, r }. REFONTE V3 : vide (plus de bancs ni de lampadaires sur la place, qui reste dégagée).
DecorData.existing = {}

-- Fixtures de la place du marché (rayons d'exclusion, studs) ajoutés à ceux lus dans Config.Map2 (fontaine, halle, étals, emprise centrale Map2.belt, piste, portails, arrivée,
-- enclos de la poule, Grand Œuf, arches des bases, secrets). Marge de circulation autour de chaque élément.
DecorData.plaza = {
	fountainMargin = 4, hallMargin = 4, stallRadius = 8.5, portalPad = 8, arrivalRadius = 7, henRadius = 6, runeRadius = 5, archRadius = 8, secretRadius = 14,
	beltPad = { x0 = 3, x1 = 8, z0 = 14, z1 = 8 }, -- rectangle de l'emprise centrale (Config.Map2.belt, carrousel) : x0 - x0pad .. bin.x + x1pad ; z : -(width/2 + z0) .. width/2 + z1
	trackPad = 5,
}

-- Modèles déjà branchés ailleurs (NE PAS les poser ici) : clé Config.Assets.models.<groupe>.<clé> pour chaque modèle des lots 15 à 17 concerné.
DecorData.wired = {
	house_lvl2 = "house.l2", house_lvl3 = "house.l3", house_lvl4 = "house.l4", house_lvl5 = "house.l5", house_lvl6 = "house.l6", house_lvl7 = "house.l7",
}

-- Libellés des panneaux (sign_base est livré SANS lettrage : le texte est ajouté par le code), par chemin de Config.Map2.paths.
-- REFONTE V3 : UN panneau par zone, à son entrée, jamais sur la place : les bases ont leur tableau, l'arène son panneau « Arène des pets » (Scenery.arena), les territoires leur panneau de
-- difficulté, le marché se voit depuis la place, le lac du Moulin a son ponton ; reste le château (embranchement de l'allée du Nord).
DecorData.signLabels = {
	Castle = "🏰 Château",
}
DecorData.signPaths = { "Castle" }

-- Ordre de pose = priorité sur le budget (les ancres d'abord : elles remplacent des éléments déjà là).
DecorData.order = {
	"hub_dome", "grand_oeuf", "arena_colosseum", "arena_gate", -- refonte v3 : arena_gate retirée (voir `retired`), gardée ici comme place réservée : l'index fi sert de graine aux familles suivantes
	-- REFONTE V3 : plus d'accessoires de marché en couronne de la place (étals décoratifs, drapeaux, lanternes, caisses, puits, buissons) ni de
	-- décor au bord des chemins (bancs, massifs, tournesols, baies : cahier des références §5, rien à moins de 5 studs d'un chemin). Familles gardées
	-- dans `families` (données des modèles), simplement plus posées.
	"sign_base",
	"lily_pad", "reeds", -- l'îlot de sakura n'est plus posé : le lac du Moulin (rayon 16) est trop petit
	"grove_mixed", "grove_pine", "clearing", -- REFONTE V3 : bosquets avant les petits objets (carte compacte : ils ont besoin de place)
	"rock_cluster_a", "rock_small",
	"fern", "grass_tuft",
}

-- REFONTE V3 : familles gardées dans `families` (données des modèles, identifiants) mais retirées de la pose. Chaque famille est soit dans `order`,
-- soit ici, jamais les deux (tests/decor.luau).
DecorData.retired = {
	stall_a = "étals décoratifs : la place reste dégagée",
	stall_b = "étals décoratifs : la place reste dégagée",
	flag_banner = "drapeaux de la place : inutiles (retour du propriétaire)",
	lantern_post = "lampadaires de la place : inutiles (retour du propriétaire)",
	crate_stack = "accessoires de marché en couronne de la place",
	barrel_pair = "accessoires de marché en couronne de la place",
	hay_bale = "accessoires de marché en couronne de la place",
	well_small = "accessoires de marché en couronne de la place",
	bush_round = "accessoires de marché en couronne de la place",
	island_sakura = "le lac du Moulin (rayon 16) est trop petit pour un îlot",
	bench_park = "bord des chemins : rien à moins de 5 studs d'un chemin",
	flowerbed = "bord des chemins : rien à moins de 5 studs d'un chemin",
	sunflower = "bord des chemins : rien à moins de 5 studs d'un chemin",
	berry_bush = "bord des chemins : rien à moins de 5 studs d'un chemin",
	arena_gate = "arche blanche massive sans collision : la caméra passait dedans à l'entrée de l'arène (retour Studio refonte v3) ; piliers et linteau procéduraux (Shared/ArenaGate) la remplacent",
	forest_border = "lisière de 45 studs : trop large pour la carte compacte (les forêts procédurales de Map2.forests la remplacent)",
	-- PASSE 2 MONDE (« refonte décor ») : objets semés au hasard sur la carte, sans rôle ni lien avec une zone
	well_roofed = "puits isolés semés au hasard : sans rôle (passe 2 monde)",
	boulder_cluster = "gros rochers semés au hasard : lisent comme des cailloux géants (passe 2 monde)",
	tree_dead = "arbres morts isolés : les arbres vont en lisière et en bosquets (passe 2 monde)",
	stump_roots = "souches semées au hasard : sans rôle (passe 2 monde)",
	log_hollow = "troncs creux semés au hasard : sans rôle (passe 2 monde)",
	mushroom = "champignons semés au hasard hors du bois de Mara : sans rôle (passe 2 monde)",
	grove_sakura = "feuillage rose hors palette (herbe verte, chemins gris, bois brun, toits brique) ; les autres bosquets restent (passe 2 monde)",
}

local function rect(x0, x1, z0, z1)
	return { x0 = x0, x1 = x1, z0 = z0, z1 = z1 }
end

local F = {}
DecorData.families = F

---------------------------------------------------------------- Lot 15 : ancres (superpositions d'éléments procéduraux, repli = l'élément procédural reste)
-- Dôme du hall : 60 x 60 x 24,4 ramené à la largeur du hall (2 r + 2) et posé sur les 8 piliers (haut 15). Masque les gradins procéduraux HallDome / HallDomeTop.
-- Lot 19 : nouveau dôme au bon gabarit (36 x 36 x 14,9, pivot = origine) ; l'ancien (60 x 60 x 24,4) reste le repli (prevId). Même règle de pose (largeur du hall + 2).
F.hub_dome = { id = 97705602902379, prevId = 106786001814640, lot = 15, cap = 250, zone = "hall", y0 = 15, yFrac = 0.55, spanPad = 2, share = 0.25, hide = { "HallDome", "HallDomeTop" }, dims = { 60, 24.4, 60 } }
-- Grand Œuf : 13,6 x 15,7 ; hauteur du Grand Œuf de la carte (Map2.bigEgg.h), posé sur la marche du monument (y 2,1) ; masque la Part GrandNid (lumière et étincelles restent).
-- Lot 20 : nouveau Grand Œuf (socle à deux gradins, œuf de pierre claire, 6 runes séparées Runes_G1..G6 qui pulsent côté client : pulse) ; ancien en repli (prevId).
F.grand_oeuf = { id = 105937533403248, prevId = 140225439366673, pulse = "Runes_G", lot = 15, cap = 150, zone = "bigEgg", y0 = 2.1, share = 0.15, hide = { "GrandNid" }, dims = { 13.6, 15.7, 13.6 } }
-- Colisée : 70,8 x 21 ramené au diamètre de l'arène (2 r), devant tourné vers l'entrée ; masque ArenaWall et ArenaSteps (les murs procéduraux gardent la collision).
-- VAGUE 1 : y0 = 0,3 : le disque de sable procédural ArenaSand (opaque, dessus à 0,27, rayon 28) recouvrait les 0,27 premiers studs du modèle
-- (sol, inscription, pied de drapeau au ras du sol) : « inscription Arène sous le sol ». Le bas du modèle est maintenant au-dessus du sable.
-- Lot 19 : nouveau colisée, ouverture (arc triomphal) sur -Z : le code tourne déjà -Z vers l'entrée de l'arène ; ancien modèle en repli (prevId).
-- Lot 20 : colisée refait (3 pièces Murs / Gradins / Sable, pierre claire, ouverture sur -Z) ; le colisée du lot 19 devient le repli (prevId).
F.arena_colosseum = { id = 82892534145235, prevId = 88938422442726, lot = 15, cap = 300, zone = "arena", y0 = 0.3, share = 0.30, hide = { "ArenaWall", "ArenaSteps", "ArenaPattern" }, dims = { 70.8, 21, 70.8 } }

---------------------------------------------------------------- Lot 16 : accessoires de marché
-- Étals décoratifs (sans fonction de jeu) en couronne de la place, de face vers le centre ; les 3 étals interactifs procéduraux restent intacts.
F.stall_a = { id = 121243958605530, lot = 16, cap = 90, zone = "plazaRim", ring = { 30, 53 }, count = 1, height = 8, r = 6, gap = 2, share = 0.08, fb = { name = "stall", awning = { 214, 90, 80 } }, fbMax = 2 }
F.stall_b = { id = 94658977878853, lot = 16, cap = 90, zone = "plazaRim", ring = { 30, 53 }, count = 1, height = 8, r = 6, gap = 2, share = 0.08, fb = { name = "stall", awning = { 90, 160, 214 } }, fbMax = 2 }
F.flag_banner = { id = 138453260076216, lot = 16, cap = 30, tex = true, zone = "plazaRim", ring = { 40, 57 }, count = 6, height = 7, r = 1.6, gap = 6, share = 0.05, fb = { name = "flag" }, fbMax = 6 }
F.lantern_post = { id = 91410728826528, lot = 16, cap = 30, tex = true, zone = "plazaRim", ring = { 30, 56 }, count = 6, height = 6.5, r = 1.4, gap = 8, share = 0.05, fb = { name = "lantern" }, fbMax = 6 }
-- Accessoires qui s'agglutinent autour des étals (décoratifs et procéduraux) : « satellites ».
F.crate_stack = { id = 106748682704762, lot = 16, cap = 30, tex = true, zone = "stallSide", offset = { 10.5, 13 }, count = 4, height = 2.6, r = 1.8, gap = 1, share = 0.04, fb = { name = "crates" }, fbMax = 4 }
F.barrel_pair = { id = 107428155557673, lot = 16, cap = 30, tex = true, zone = "stallSide", offset = { 10.5, 13 }, count = 3, height = 2.4, r = 1.8, gap = 1, share = 0.04, fb = { name = "barrels" }, fbMax = 3 }
F.hay_bale = { id = 128082340241032, lot = 16, cap = 20, tex = true, zone = "stallSide", offset = { 10.5, 13.5 }, count = 4, height = 2.2, r = 1.6, gap = 1, share = 0.04, fb = { name = "hay" }, fbMax = 4 }
F.well_small = { id = 140033477297106, lot = 16, cap = 60, zone = "plazaRim", ring = { 30, 50 }, count = 1, height = 4.5, r = 2.6, gap = 3, share = 0.04, fb = { name = "well" }, fbMax = 1 }
-- lot 8B (intégration) : 3 buissons (et non 4) : avec le kiosque réel (14, 22, r 12) et le tapis Blender, la couronne n'offre que 3 places libres.
F.bush_round = { id = 75626376381000, lot = 16, cap = 12, tex = true, zone = "plazaRim", ring = { 28, 57 }, count = 3, height = 2.4, r = 1.8, gap = 3, share = 0.04, fb = { name = "bush" }, fbMax = 4 }
-- Panneaux (livrés sans lettrage) : au premier point de chaque chemin hors de la place ; le libellé vient de `signLabels` (BillboardGui ajouté par le code).
-- Lot 19 : nouveau panneau avec face plane `Planche` : libellé en SurfaceGui collé au bois (plaqueV2) ; ancien modèle sans lettrage en repli (BillboardGui).
F.sign_base = { id = 132753655795882, prevId = 94092682688830, plaqueV2 = "Planche", lot = 16, cap = 30, tex = true, zone = "pathSign", signAfter = 66, count = 1, height = 4.5, r = 1.5, gap = 3, share = 0.04, fb = { name = "sign" }, fbMax = 1 }
-- Îlot de sakura au centre de chaque lac, à l'opposé du ponton ; nénuphars sur l'eau, roseaux sur la rive de sable.
F.island_sakura = { id = 77134124755209, lot = 17, cap = 220, zone = "lakeIsle", length = 16, r = 9, gap = 1, count = 1, y0 = 0.3, share = 0.12, fb = { name = "isle" }, fbMax = 1 }
F.lily_pad = { id = 108143670859973, lot = 16, cap = 12, zone = "lakeWater", length = 1.6, r = 1.2, gap = 1.5, count = 5, y0 = 0.22, share = 0.04, fb = { name = "lily" }, fbMax = 6 }
F.reeds = { id = 83409451845816, lot = 16, cap = 20, zone = "lakeShore", height = 4, r = 1.2, gap = 3, count = 6, y0 = 0.03, share = 0.05, fb = { name = "reeds" }, fbMax = 6 }

---------------------------------------------------------------- Lot 17 : décor de carte (nouvelles variétés)
F.bench_park = { id = 111026022818017, lot = 17, cap = 30, tex = true, zone = "pathSide", pathMinPlaza = 72, step = 46, offset = 4, count = 6, height = 2.5, r = 2.2, gap = 4, share = 0.05, fb = { name = "bench" }, fbMax = 6 }
F.flowerbed = { id = 101510385871814, lot = 17, cap = 30, tex = true, zone = "pathSide", pathMinPlaza = 70, step = 58, offset = 6, count = 6, height = 1.2, r = 2.6, gap = 3, share = 0.05, fb = { name = "flowerbed" }, fbMax = 6 }
F.well_roofed = { id = 109171277598148, lot = 17, cap = 30, tex = true, zone = "region", region = rect(-165, 165, -310, 165), minPlaza = 85, count = 2, height = 8, r = 3.5, gap = 6, share = 0.06, fb = { name = "well" }, fbMax = 2 }
F.boulder_cluster = { id = 95986431822172, lot = 17, cap = 15, tex = true, zone = "region", region = rect(-165, 165, -310, 165), minPlaza = 85, count = 5, length = 9, r = 5, gap = 4, share = 0.06, fb = { name = "rock" }, fbMax = 5 }
F.tree_dead = { id = 132512193499331, lot = 17, cap = 60, tex = true, zone = "region", region = rect(60, 168, -196, -150), minPlaza = 95, count = 4, height = 9, r = 3, gap = 4, share = 0.06, fb = { name = "tree", trunk = { 84, 70, 60 }, shape = "none" }, fbMax = 4 }
F.stump_roots = { id = 87227064315207, lot = 17, cap = 12, tex = true, zone = "region", region = rect(-168, 168, -314, 168), minPlaza = 95, count = 6, height = 2.2, r = 2.6, gap = 3, share = 0.04, fb = { name = "stump" }, fbMax = 6 }
F.log_hollow = { id = 112003214612428, lot = 17, cap = 12, tex = true, zone = "region", region = rect(-168, 168, -314, 168), minPlaza = 95, count = 4, length = 6, r = 3.2, gap = 3, share = 0.04, fb = { name = "log" }, fbMax = 4 }

---------------------------------------------------------------- Lot « modèles texturés » (pipeline DA, 2026-12-10) : `tex = true` = modèle texturé (`Nom__RRGGBB__cle`, Textures.lua)
-- Les familles ci-dessus marquées `tex` ont reçu l'identifiant de la version texturée (même rôle, même zone). Les 4 arbres isolés du lot 17 (tree_wide,
-- tree_autumn, tree_fork, tree_pine_tier, non texturés) sont remplacés par des BOSQUETS posés d'un bloc (pool « groves », budget propre).
-- Plafonds de Parts : STYLE.md (rocher <= 15, plante <= 12, objet <= 30, arbre <= 60) ; bosquets = Parts mesurées (+ marge) ; dims = mesure FBX (X, Y, Z).
F.rock_cluster_a = { id = 85900053186042, lot = 18, cap = 15, tex = true, zone = "region", region = rect(-165, 165, -310, 165), minPlaza = 85, count = 4, length = 7, r = 4, gap = 4, share = 0.02, fb = { name = "rock" }, fbMax = 4, dims = { 6.94, 3.04, 4.12 } }
F.rock_small = { id = 99101393472055, lot = 18, cap = 15, tex = true, zone = "region", region = rect(-168, 168, -314, 168), minPlaza = 80, count = 6, length = 2.8, r = 1.8, gap = 3, share = 0.015, fb = { name = "rock" }, fbMax = 2, dims = { 2.81, 1.34, 1.79 } }
-- végétation : bord des chemins (tournesols, baies) et clairières de la carte (fougères, touffes, champignons)
F.sunflower = { id = 84046266858714, lot = 18, cap = 12, tex = true, zone = "pathSide", pathMinPlaza = 75, step = 52, offset = 5, count = 6, height = 2.5, r = 1.2, gap = 3, share = 0.07, fb = { name = "flowerbed" }, fbMax = 2, dims = { 1.93, 2.51, 1.49 } }
F.berry_bush = { id = 136536086400440, lot = 18, cap = 12, tex = true, zone = "pathSide", pathMinPlaza = 80, step = 64, offset = 5.5, count = 6, height = 2, r = 2, gap = 3, share = 0.05, fb = { name = "bush" }, fbMax = 3, dims = { 3.71, 2.03, 2.79 } }
F.fern = { id = 131435437129918, lot = 18, cap = 12, tex = true, zone = "region", region = rect(-168, 168, -314, 168), minPlaza = 90, count = 8, height = 1.45, r = 1.8, gap = 3, share = 0.06, fb = { name = "bush" }, fbMax = 2, dims = { 3.47, 1.45, 3.55 } }
F.grass_tuft = { id = 75664114013607, lot = 18, cap = 12, tex = true, zone = "region", region = rect(-168, 168, -314, 168), minPlaza = 70, count = 10, height = 2.2, r = 1, gap = 3, share = 0.06, fb = { name = "bush" }, fbMax = 2, dims = { 1.72, 2.2, 1.3 } }
F.mushroom = { id = 98444543085476, lot = 18, cap = 12, tex = true, zone = "region", region = rect(-168, 168, -314, 168), minPlaza = 90, count = 6, height = 1.55, r = 0.9, gap = 3, share = 0.05, fb = { name = "stump" }, fbMax = 2, dims = { 1.47, 1.55, 1.47 } }
-- bosquets : un modèle = plusieurs arbres + sous-bois (sol, fougères, rochers) ; échelle 1 (UV en studs), colliders PAR TRONC (Assets.trunkSpots)
F.grove_mixed = { id = 78514954506080, lot = 18, cap = 160, tex = true, pool = "groves", zone = "region", region = rect(-160, 160, -305, 160), minPlaza = 110, count = 1, length = 26.3, r = 14, gap = 8, share = 0.4, fb = { name = "tree", trunk = { 110, 76, 46 }, leaf = { 84, 150, 70 }, shape = "ball" }, fbMax = 2, dims = { 26, 10.33, 26.32 } }
F.grove_pine = { id = 119877418923038, lot = 18, cap = 80, tex = true, pool = "groves", zone = "region", region = rect(-160, 160, -305, -60), minPlaza = 110, count = 1, length = 26, r = 14, gap = 8, share = 0.18, fb = { name = "tree", trunk = { 92, 64, 40 }, leaf = { 40, 110, 72 }, shape = "cone" }, fbMax = 2, dims = { 26, 13.21, 26 } }
F.grove_sakura = { id = 105141433628253, lot = 18, cap = 110, tex = true, pool = "groves", zone = "region", region = rect(-160, 160, -305, 160), minPlaza = 100, count = 1, length = 24, r = 13, gap = 8, share = 0.14, fb = { name = "tree", trunk = { 100, 70, 44 }, leaf = { 245, 169, 192 }, shape = "ball" }, fbMax = 1, dims = { 24, 9.25, 24 } }
F.clearing = { id = 75260537370268, lot = 18, cap = 100, tex = true, pool = "groves", zone = "region", region = rect(-160, 160, -305, 160), minPlaza = 110, count = 1, length = 21.6, r = 11.5, gap = 8, share = 0.13, fb = { name = "tree", trunk = { 96, 68, 44 }, leaf = { 96, 160, 84 }, shape = "ball" }, fbMax = 1, dims = { 20, 10.26, 21.54 } }
F.forest_border = { id = 131458531065484, lot = 18, cap = 170, tex = true, pool = "groves", zone = "region", region = rect(-160, 160, -300, 160), minPlaza = 120, count = 1, length = 45, r = 23, gap = 8, share = 0.22, fb = { name = "tree", trunk = { 92, 64, 40 }, leaf = { 62, 142, 68 }, shape = "ball" }, fbMax = 2, dims = { 45.05, 11.29, 14.98 } }

-- arche d'entrée de l'arène (agrandie à 24 x 18 : mission Monde, porte beaucoup plus lisible ; modèle de 16 x 12) : porte lisible posée sur le bord de l'arène côté entrée, décorative (aucun collider : accès inchangé) ;
-- `Lanterne` en Neon (Config.Assets.neonParts) ; texte « ⚔️ ARÈNE » sur la pièce plane `Pancarte`
F.arena_gate = { id = 138412124783112, lot = 18, cap = 60, tex = true, zone = "arenaGate", height = 18, r = 12, y0 = 0.3, share = 0.06, plaque = { part = "Pancarte", text = "⚔️ ARÈNE" }, dims = { 16, 12, 3 } }

---------------------------------------------------------------- Modèles inutilisés ici (documentés)
-- lots 18 et 19 (petits objets et gros meubles de maison) : intérieurs de maison, pas du décor de carte (autre mission).
-- scn_ile_sakura (lot 12, déjà dans Config.Assets.models.scenery mais jamais posé par Placement.VILLAGE) : island_sakura le remplace sur les lacs.

return DecorData
