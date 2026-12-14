# Jeu 2 : retours v98 S14 — graphisme du bateau et des éléments du hub

Écrit le 2026-12-14. Retour utilisateur (RETOURS-TEST-V95, S14) : « améliorer le graphisme des éléments et du bateau ».
Capture de départ : bateau pastel à grands aplats sable, enclos « ??? » noirs et plats, bordure crénelée blanche, îlots de
fond simplistes, canon petit et sombre, dirigeables translucides. Branche `retours2-bateau-art` (base 0e00634).

## Ce qui est refait (Blender, ids « Approved » par l'Assets API)

| Élément | Script | Modèle | Id | Pièces | Ancien id (Assets.Legacy) |
|---|---|---|---|---|---|
| Coque étape 1 (2 rangées) | blender/v5_bateau.py | boat_s1 | 107627787705773 | 117 | BoatV5[1] 75077402978923 |
| Coque étape 2 (5 rangées) | idem | boat_s2 | 71767141033611 | 123 | BoatV5[2] 108517595796269 |
| Coque étape 3 (8 rangées) | idem | boat_s3 | 111089209744421 | 129 | BoatV5[3] 120322967729756 |
| Canon de départ | idem | launch_cannon | 85822589985547 | 12 | CannonV5 132032638857258 |
| Dirigeables lointains | idem | farship_a/b/c | 71791581503215 / 85227233468985 / 97753559271242 | 14-15 | ShipsV5 |
| Îlots flottants | idem | islet_sand/grass/ice/water | 132028490704421 / 98714702367910 / 83679392883095 / 105722262923446 | 7-8 | (nouveau ; repli Assets.Tiles) |
| Saloon (îlot savane) | blender/v5_decor.py | bld_saloon_v6 | 117334279908171 | 12 | Legacy.Buildings.saloon |
| Tour de guet (pont) | idem | bld_watchtower_v6 | 83337826490814 | 8 | Legacy.Buildings.watchtower |
| Enclos ??? | blender/v5_pens.py | pen_locked | voir ids_decor.json | ~18 | (nouveau ; repli procédural) |
| Parcelle libre | idem | pen_free | voir ids_decor.json | ~18 | (nouveau ; repli procédural) |
| 36 enclos-dioramas | idem | pen_<biome>_<1..3> | voir ids_decor.json | ≤ 33 | Legacy.PenBiomeV5 |

Rendus relus : `jeu-2-rodeo/art/out/preview/bateau/bateau_planche.png` (coques, canon, dirigeables, îlots) et
`jeu-2-rodeo/art/out/preview/pens_planche.png` (enclos).

### Coque V6
- Pont en planches de 1,75 stud en 3 tons de miel, aboutements décalés, joints sombres (sous-face visible entre les
  planches) ; liseré bleu nuit le long du plat-bord, comme la référence `zoo_ref_titre.jpg`.
- Contour de navire : proue effilée (x = W (1 − t^1,7)^0,85 sur 18,6 studs), coins de poupe arrondis ; coque en
  bordages étagés (bandeau bleu nuit, liseré doré, bordage bleu, liston blanc, deux bordages en retrait, quille).
- Rambarde : plat-bord en bois sombre, balustres blancs tous les 2,15 studs, lisse basse, main courante en bois,
  poteaux d'angle à pommeau doré (fin de la bordure en « dents de scie »).
- Proue ouvragée : étrave, volute dorée, écusson rouge à bord doré, beaupré à bague dorée et étais, lanternes sur
  poteau, ancres sur les flancs. Hublots cerclés de laiton, bouées rouge et blanc, rouleaux de cordage.
- Cabine de poupe : murs crème à colombages, croix sur les pignons, toit rouge à deux pans avec rangs de tuiles et
  faîtage, porte et enseigne à étoile dorée, fenêtres à volets bleu nuit et jardinières fleuries, cheminée en pierre.
- Mât de poupe (entre la façade et la rambarde) : vergues, voile bombée crème à bande rouge, hune dorée, flamme,
  haubans et guirlandes de fanions.
- Dirigeables : fuseaux en relief, sangles brunes et filets orange, nez cuivré, empennage rouge à bord doré, nacelle.
  **Pièces nommées par côté (G / D)** : avant, une pièce fusionnée d'un flanc à l'autre (« Ballon », « Mat »...) avait
  une boîte englobante couvrant tout le pont ; `HubCamera.blockers` la jugeait gênante et le client la rendait
  translucide (cause des « dirigeables translucides »). `blocker_check` du script refuse désormais toute pièce dont la
  boîte contient l'axe du pont à 4 studs.
- Mesures (manifest) : Size 26,53 × 7,74 × (20,57 / 35,14 / 49,71) m, DeckUp 2,686, DeckZ −0,947 / −8,232 / −15,518.
  Proue du modèle (beaupré) à zF − 21,2 (le test exige [ProwTip − 2 ; ProwTip]).

### Canon V6
Tube en laiton à bagues bronze, bouche évasée, culasse à bouton ; affût rouge-brun à ferrures et liseré doré ; roues de
2,2 studs à 6 rayons et moyeu laiton ; mèche rouge et étincelle. Longueur 12,7 studs (avant 10,8), tourillon toujours à
(0, 3, 0). La bouche est à **`ZooDeck.CannonMuzzle` = 7** studs le long de l'axe (avant 5,6) : `ZooDeck.cannonPlan`
(attribut `Muzzle`) et `LaunchCannon` (tourillon = bouche − CannonMuzzle) l'utilisent. Le canon procédural de repli est
passé en laiton/bois. Le canon de la piste (Track) reprend le même id (garde-fou à sa cible).

### Enclos
- `ground_detail` : bordure usée le long de la clôture, grains sombres et clairs semés, cailloux au pied des poteaux ;
  `gate` : portillon de bois clair à poteaux et chapeaux dorés sur la clôture avant (côté caméra).
- `pen_locked` (« ??? ») : clôture blanche à chapeaux dorés, portillon cadenassé (cadenas doré, chaîne), grande bâche
  rayée crème et rouge, cordes d'arrimage, point d'interrogation doré sur le pan avant.
- `pen_free` (« LIBRE ») : herbe fraîche, sillons de terre avec pousses, piquets à ruban, pile de planches, foin,
  portillon entrouvert vers l'intérieur.
- Branchement : `Assets.PenState = { Locked, Free }` ; `BoatFactory.approvedStatePen(kind)` (même garde-fou que les
  dioramas) ; repli `ZooDeck.penPlan` (sol clair SmoothPlastic / Grass au lieu du matériau Ground presque noir, bâche
  bicolore et cadenas pour ???).

### Îlots de fond
`Assets.Islets[tuile] = { Id, Span, Top }` (sand, grass, ice, water) : dessus du biome à coulures, terre, roche en
gradins effilée, stalactites, décor du pourtour (le centre reste libre pour le bâtiment), cascade sur l'îlot « water ».
`BoatFactory.mountBackdrop` : îlot V6, sinon tuile (ancien comportement), sinon bloc procédural.
`ZooDeck.isletArtTop(info, longest)` donne la hauteur du dessus ; `ZooDeck.IsletArtParts` = manifeste.

## Budgets (tests)
- `ZooDeck.partBudget(24)` = 133 (bateau) + 45 (ciel) + 8 (canon) + 22 (décor du pont) + 32 (arrière-plan) + 24 × 40 =
  **1 200** (inchangé au maximum). BoatBudget 150 → 133 (coque 129 ; plan procédural 8 rangées 133), PropsBudget 18 → 22
  (tour V6 8 pièces), BackdropBudget 19 → 32 (savane : îlot 7 + saloon 12 + îlot 7 + moulin 6).
- Coque : ≤ 10 000 triangles par pièce (8 756 au plus, boat_s3), groupes coupés à 9 000.
- Ciel Blender réel : 4 × 2 (nuages, 10 posés = 20) + 3 dirigeables (14-15) = 63 pièces, au-dessus du SkyBudget
  procédural (45) comme avant (V5 : 63) ; le total de la scène reste sous 1 200 car les enclos réels font ≤ 35 pièces.

## Tests modifiés (dits explicitement)
- `tests/art_bateau.luau` : longueur du canon **10-15 studs** (avant 8-12 ; le canon V6 fait 12,7 : demande « plus grand »),
  + bouche du plan au bout du tube du modèle ; + section îlots (Approved, Span/Top = manifeste, pièces, clairance des
  nuages, budget d'arrière-plan par zone, branchement BoatFactory).
- `tests/art_pose.luau` : `isletParts` = max(tuile, îlot V6) + bâtiments (avant : tuile + bâtiments) ; clairance des
  nuages calculée avec la profondeur de l'îlot V6.
- `tests/artwiring.luau` / `tests/art_decor.luau` : parcelles ??? / LIBRE branchées sur Assets.PenState (voir commit).

## Défauts restants / risques
- **Orientation FBX** : tous les modèles gardent l'avant à −Y Blender (Assets.ModelFront = "-Z") comme le lot V5. Si
  Studio montre la proue, la façade de la cabine ou le « ? » de la bâche à l'envers, basculer `Assets.ModelFront`.
  Les enclos sont tournés de `PenArtYaw` (π) : le portillon et le « ? » doivent faire face à la caméra.
- Non testé dans Studio : rendu réel des couleurs (pas de textures, couleur par pièce), lisibilité du « ? » à la
  distance de la caméra du zoo, la voile de poupe ne doit pas masquer la dernière rangée (calcul : non).
- Le mât et la voile peuvent être estompés par `fadeBlockers` s'ils coupent l'axe caméra → point visé (pas le cas sur
  le calcul de cadrage actuel, pitch 45°).
- Les nuages V5 ne sont pas refaits (déjà propres) ; le décor de course n'est pas touché.
- Ids intermédiaires approuvés mais inutilisés (première version des dirigeables V6) : 102174087330597,
  71501915391678, 100373443777171.
