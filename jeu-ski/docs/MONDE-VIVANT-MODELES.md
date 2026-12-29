# Lot « monde vivant » — 23 nouveaux modèles Blender (2026-12-17, demande utilisateur : plus de maisons, de contenu, d'arbres ; moins aléatoire ; habitations vivantes)
Téléversés (Models, Approved), ids dans `Config/DecorAssets.luau`. Dimensions = mesures réelles (studs, L × H × P, origine au sol, devant = −Y) à reporter dans `Config/DecorModels.luau` par Montagne (le test de taille tolère 15 %). Pièces `Nom__RRGGBB`, fenêtres lumineuses = pièces `Fenetres` (tag NightWindow côté jeu).
| Nom | L × H × P | Triangles | Usage |
|---|---|---|---|
| Hotel_A | 70,5 × 53,8 × 45,0 | 6 596 | hôtel 4 étages, balcons, auvent, lucarnes — front de place |
| Hotel_B | 71,0 × 44,9 × 41,1 | 4 834 | hôtel 3 étages + aile — rue principale |
| Restaurant_Terrasse | 53,5 × 28,4 × 45,2 | 2 504 | restaurant, terrasse bois, parasols, tables |
| Eglise | 25,4 × 49,6 × 53,0 | 790 | église à clocher, horloge — place |

| Ecole_Ski | 45,4 × 25,2 × 36,1 | 3 460 | école de ski, fanions, râteliers |
| Mazot_A / Mazot_B | 18,0 × 16,6 × 16,9 / 15,0 × 16,7 × 14,9 | 1 172 / 1 108 | petits mazots sur pieds de pierre — périphérie, alpages |
| Refuge_Sommet | 54,5 × 32,0 × 46,5 | 2 036 | refuge/restaurant d'altitude, terrasse, drapeau |
| Lampadaire | 3,6 × 15,9 × 2,2 | 252 | rues, pistes nocturnes (pièce `Lueur`) |
| Banc | 7,0 × 4,2 × 2,0 | 176 | place, front de neige |
| Buches | 6,4 × 5,1 × 3,8 | 592 | tas de bûches près des chalets |
| BonhommeNeige | 10,2 × 12,7 × 5,9 | 812 | place, jardin des enfants |
| CanonNeige | 7,2 × 15,4 × 8,3 | 288 | bord de piste (jet à animer en jeu) |
| Dameuse | 12,2 × 10,0 × 19,3 | 912 | dameuse animée sur les pistes, garée au village |
| RatelierSkis | 10,0 × 7,2 × 1,4 | 444 | devant location/école/remontées |
| Banniere | 3,9 × 18,0 × 0,6 | 78 | place, départ de course |
| Fontaine | 13,6 × 6,6 × 13,6 | 808 | place centrale (gelée) |
| Rocher_A / B / C | 15,9 × 6,1 × 12,4 · 28,0 × 11,3 × 23,3 · 9,0 × 3,8 × 8,0 | ≈ 6 700 chacun (à décimer en LOD) | blocs enneigés (remplacent les falaises en strates) |
| Pin_Nain | 7,8 × 5,3 × 8,6 | 664 | limite des arbres |
| Arbre_Mort | 8,8 × 21,2 × 7,5 | 332 | forêt, bois mort |
| Souche | 3,4 × 2,8 × 3,4 | 148 | pied de forêt, clairières |
| Boutique_A / Boutique_B | 22,0 × 18,0 × 24,0 | 3 930 / 4 695 | boutiques entre les ruelles et la place (vitrines creuses, enseignes sans texte) |
| Garderie | 26,0 × 20,0 × 26,0 | 5 547 | jardin d'enfants, front de neige |
| Remisage_Dameuses | 44,0 × 18,0 × 30,0 | 4 943 | hangar à dameuses, trois portes sectionnelles |
| Salon_VIP | 69,8 × 47,4 × 52,6 | 5 947 | peau extérieure seule du salon creux de 60 × 30 × 44 (repère `SkinAnchor`, `SwapFade` : le toit plat devient invisible, garde collision et tag Interior) |
| Gare_Remontee | 18,0 × 17,0 × 22,0 (3 enterrés) | 3 736 | bas et haut des tapis, téléskis et télésièges ; potence d'un seul côté, passage libre de x = -6 au bord droit sous 10 studs |
| Gare_Telecabine_Haute | 33,1 × 32,0 × 52,0 (10 enterrés) | 4 764 | haut de la télécabine : halle traversante, voies à ±4 (décalage de 4 studs), murs de pierre côté talus ; volume balayé par cabines, câble et joueurs contrôlé tranche par tranche. Quai central affleurant (0,25) : à 1 stud, il couperait les cabines ; banquettes latérales à 1 stud. Source `assets/src/make_gare_haute.py` |
| Mur_Neige_A / Mur_Neige_B | 13,4 × 5,6 × 5,2 (0,4 enterré) | 694 chacun | abris de l'arène : segments bout à bout, étirés (`DecorFit.wallTiles`) ; entourent le pavé, débord ≤ 0,3 stud (congère de pied 0,58). Source `assets/src/make_mur_neige.py` |
Ces six modèles : `assets/src/make_village2.py` (bibliothèques `lib_ski.py`, `bld_lib.py` ; contrôle des passages libres inclus), aperçus `assets/apercu/village2/`.
Source : `assets/src/make_world2.py` (aperçus `assets/apercu/<nom>.png`). Limites : Rocher_* trop lourds (6,7 k tri) pour du semis dense, utiliser en petit nombre ou décimer ; la neige des rochers a quelques trous ; rien vérifié en jeu.
Règles de placement attendues (Montagne, `Config/WorldLife.luau`) : quartiers et rues (pas de semis aléatoire), hôtels et restaurants autour de la place, chalets/mazots en périphérie, forêt par altitude/pente avec bosquets et clairières, corridors dégagés le long des pistes et des câbles.

## Revue des pistes et vie du monde (claude/ski-finition-monde)
- Panneaux `Sign_Trail_*` et piquets `Pole_Marker` branchés (DecorSwap : `SwapDestroy`, `SwapHides`, `SwapPlate`, `SwapBand`). Plaque de texte : `SignPlan.PLATE` (planche des FBX mesurée : 3,58 × 3,0, centre à 4,58 de hauteur). Sans modèle (snowpark, danger, virage, limite, arrivée) : panneau procédural inchangé.
- Revue des 18 pistes (`tests/world_review.luau`) : noms traduits et uniques dans 6 langues ; licences croissantes ; départs et arrivées sur un plateau ; aucun chevauchement de rubans ; forêt écartée par `ForestWorld.clearance` (`tests/forest.luau`). Constat : les départs des pistes rouges, noires et freeride sont étalés sur le plateau des Mélèzes (x 3285 à 4584) alors que l'arrivée du télésiège est à x 3830 : jusqu'à ≈ 755 studs de marche (noire_couloir), et les arrivées de ces pistes sont à ≈ 790 studs de la remontée du bas. Les remontées `telesiege_crete` et `teleski_couloir` (secteur Aiguille) restent fermées. Choix de design à confirmer : approcher les départs ou ajouter un sentier.
- Gares : pas d'ouverture/fermeture horaire ajoutée (elle changerait l'accès au jeu, hors « pas de gameplay nouveau »).
