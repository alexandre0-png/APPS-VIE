# Rapport de performance basique — socle technique

Source : `tests/perf.luau` (Lune 0.11.2, faux DataStore en mémoire, 100 joueurs simulés), exécuté le 2026-12-12 dans le conteneur cloud.
Ce rapport mesure le coût CPU de la logique Luau seule. La latence réelle des DataStore, le réseau et le rendu ne sont pas simulés : ils se mesurent en Studio / serveur live via `Analytics` (console serveur toutes les 60 s).

| Opération | Coût mesuré |
|---|---|
| Chargement profil (verrou + migration + reconcile) | ~13 µs |
| `Economy.grant` (journal plein, idempotence txId, copies défensives) | ~32-40 µs |
| `Economy.spend` | ~4-5 µs |
| Sauvegarde (copie profonde + UpdateAsync simulé) | ~120 µs |
| `Validator.checkArgs` (4 arguments) | ~0,3 µs |
| `RateLimiter.allow` | ~0,1 µs |
| Libération d'un profil | ~78 µs |

Lecture : à 50 joueurs, une vague de sauvegarde auto coûte ~6 ms CPU répartis sur la minute ; un versement de récompense coûte < 0,05 ms. Le coût dominant de `grant` vient des copies défensives (`PlayerData.get` copie `economy`, dont le journal de 30 entrées) : acceptable, optimisable plus tard (lecture ciblée de `daily`/`recentTx`) si les mesures live l'exigent.
Les seuils du test (grant < 500 µs, chargement/sauvegarde < 2 ms, filtre remote < 50 µs) détectent une régression d'un ordre de grandeur, pas une variation de machine.

À mesurer en Studio / live (non fait) : FPS serveur à 40-50 puis 100 joueurs, budget `UpdateAsync` pendant les vagues de sauvegarde, mémoire serveur après plusieurs heures, FPS/ping clients par palier de qualité.

## Budget de rendu (direction photoréaliste, 2026-12-16) — cibles, rien de mesuré en Studio
Réglages posés dans `default.project.json` :
- `Lighting.Technology = Future` (non modifiable par script). Le coût de Future est réduit automatiquement par le moteur sur les appareils faibles.
- `Workspace.StreamingEnabled = true`, `StreamingTargetRadius = 1024`, `StreamingMinRadius = 256`, `StreamOutBehavior = Opportunistic` et `ModelStreamingBehavior = Improved`.

Plafonds par modèle importé (à vérifier par lot, avec `docs/GUIDE-IMPORT-MODELES.md`) :
| Élément | LOD0 | LOD1 | LOD2 | Textures PBR (SurfaceAppearance) |
|---|---|---|---|---|
| Bâtiment du village | ≤ 6 k triangles | ≤ 1,5 k | ≤ 300 | 1 jeu par matériau, 1024² (2048² seulement pour façades proches) |
| Remontée : pylône ou cabine | ≤ 3 k | ≤ 600 | ≤ 200 | 1024² |
| Sapin (instancié) | ≤ 1,2 k (cartes alpha) | ≤ 300 | imposteur ≤ 50 | atlas 1024² partagé |
| Falaise ou rocher | ≤ 5 k | ≤ 1,2 k | ≤ 300 | 2048² (normal bakée) |
| Accessoire (panneau, banc) | ≤ 800 | — | — | 512² |

Règles :
- Un MeshPart par matériau ; `RenderFidelity = Automatic` (LOD du moteur) ; `CollisionFidelity = Box` ou Hull, jamais PreciseConvexDecomposition sur le décor.
- Un seul `SurfaceAppearance` partagé par matériau : réutiliser l'asset, ne pas dupliquer.
- Budget global visé dans un rayon de 1024 studs : ≤ 1,5 M triangles et ≤ 400 Mo de mémoire graphique sur PC, ≤ 600 k triangles sur mobile, ce que le streaming et le LOD rendent atteignable. Ces cibles sont à mesurer avec le MicroProfiler et la console développeur (F9) au premier lot importé.
- Ombres : `CastShadow = false` sur les petits accessoires et les feuillages lointains.
- Post-traitements selon le profil qualité de `Config/Ambiences.QualityProfiles` :
  - mobile (niveau 2) : correction colorimétrique seule ;
  - bas (niveau 1) : aucun post-traitement ;
  - ultra (niveau 4) : tous.
- Neige : émetteur unique autour de la caméra, densité × `snowScale` du profil (0,2 à 1), × 0,25 si « Réduire les effets ».

## Forêt et vie ambiante (2026-12-17) — plafonds posés, rien mesuré en Studio
Forêt 100 % locale (`StarterPlayerScripts/Forest/ForestClient`), aucune pièce de forêt côté serveur (l'ancienne version serveur comptait 9 678 pièces : retirée).
- Mesure Lune sur le massif réel (plan `Shared/ForestPlan`) : éléments (arbres + sous-bois) dans un rayon de 900 studs autour de la caméra, 920 à 1 300 selon le lieu (village 1 141, Prairie 1 301, gare des Mélèzes 921, mi-pente 317) ; dans 540 studs : 100 à 650 (village 500).
- Plafonds dans `Config/WorldLife.Forest` : `maxItems` 1 700 (PC) / 650 (mobile), `maxChunks` 40, rayon 900 / 540 studs, qualité mobile 0,5, 40 éléments instanciés par image, un seul bloc lancé à la fois.
- Pièces : repère procédural 1 à 3 pièces par élément (≤ 3 500 pièces au plus dense) ; modèles Blender : LOD0 seulement sous 260 studs (≈ 10 % des éléments), LOD1 sous 620, LOD2 sous 1 500 (jamais instancié au-delà du rayon). À mesurer au MicroProfiler : temps de création par image, mémoire des modèles, FPS mobile.
- Particules (`Ambient`) : canons ≤ 14 actifs × 90 /s, dameuses 4 × 22 /s ; échelle = min(qualité 0,2/0,5/0,8/1 ; `Ski_ParticleScale` ; 0,3 si réduction d'effets) ; test `tests/ambient.luau` : ≤ 500 particules à la qualité 1.

## Ambiances et tempête (mobile)
Source : `tests/ambience_budget.luau` (valeurs CALCULÉES depuis `Config/Ambiences`, pire cas sur les 6 ambiances en tempête pleine, sans intérieur, brume basse maximale ; le test échoue si un plafond est dépassé). Niveaux 1 et 2 = mobile.

| Qualité | Flocons simultanés max | Débit max (/s) | Lampes (lumières) | Surfaces Neon | Post-traitements | Nuages | Mises à jour météo (Hz) | Raycasts/s | Couches audio | Cadres de givre |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 (bas) | 216 | 36 | 4 | 24 | 0 | non | 1 | 24 | 2 | 0 (givre coupé) |
| 2 (mobile par défaut) | 486 | 81 | 8 | 48 | 1 | oui | 2 | 24 | 3 | 4 |
| 3 (haut) | 864 | 144 | 16 | 100 | 3 | oui | 3 | 24 | 4 | 4 |
| 4 (ultra) | 1080 | 180 | 32 | 200 | 4 | oui | 4 | 24 | 4 | 4 |

Constantes de tous les niveaux : 1 couche d'`Atmosphere` ; 1 seul émetteur de particules (la neige) ; scintillement et halo = Bloom, SunRays et ColorCorrection existants, 0 particule ; mises à jour de rendu pendant une transition d'ambiance : 15 Hz (`TickSeconds`), sinon `weatherHz` ; raycasts : 4 Hz x 2 sens x 3 tirs au plus = 24 par seconde, tous niveaux ; fondus audio et givre : un Heartbeat connecté seulement pendant un fondu, sans allocation. Rayon de la plaque de neige : 45 / 55 / 70 / 70 studs.

Non mesuré (aucun Studio dans l'environnement) : images par seconde réelles sur mobile en tempête, coût GPU de l'atmosphère, des nuages et des post-traitements, coût réel des particules et des lumières Future, mémoire audio, latence des raycasts. Les plafonds ci-dessus bornent le travail demandé, pas le temps qu'il prend.


## Monde vivant, balisage et figurants (2026-12-17, branche claude/ski-finition-monde) — plafonds posés et testés sous Lune, RIEN mesuré en Studio
Tout ce qui suit est local (client) sauf le balisage, aucun Remote, aucune collision, `CastShadow = false`. Tests : `tests/world_signs.luau`, `npc_skiers.luau`, `avalanche.luau`, `pedestrians.luau`, `world_review.luau`.

| Élément | Plafond | Détail |
|---|---|---|
| Piquets de limite `Pole_Marker` (CLIENT, par rayon) | ≤ 250 pièces vivantes sur PC (50 piquets de 5 pièces), ≤ 120 sur mobile (24 piquets), rayon 420 / 260 studs | 662 positions planifiées (60 studs, 18 pistes) mais jamais instanciées toutes : sélection des plus proches à 2 Hz (`Shared/PoleKit`), détruits au loin ; repli procédural 1 pièce si le modèle manque (≤ 250 / 120 pièces aussi) ; AUCUNE pièce serveur ; test `world_signs` |
| Piquets de bord de piste (CLIENT, par rayon) | ≤ 220 pièces vivantes sur PC, ≤ 110 sur mobile, rayon 300 / 180 studs | 1 690 positions planifiées (20 studs, couleur de difficulté, 1 pièce chacun), jamais toutes instanciées ; plafond séparé de celui des limites ; AUCUNE pièce serveur (seuls EntryL/EntryR des freeride restent) ; total piquets locaux ≤ 470 pièces PC / 230 mobile |
| Panneaux (`SignPlan`) | 348 panneaux (≈ 2 pièces chacun, procéduraux) dont 18 panneaux de piste `Sign_Trail_*` (8 pièces/modèle) | test : ≤ 400 panneaux ; texte sur plaque invisible (SurfaceGui double face, `MaxDistance` 160) |
| Filets `Net_Fence_8` | ≤ 14 par zone de rochers (5 pièces/modèle) | repère supprimé après remplacement |
| Skieurs PNJ | ≤ 12 simultanés (PC), 6 (qualité 2 / mobile), 2 (qualité 1) ; 3-4 avec « Réduire les effets » | 5 pièces chacun (≤ 60), 2 traces (`Trail`) chacun seulement si échelle d'effets ≥ 0,45 (≤ 24 traces) ; rayon 420 studs (PC) / 260 (mobile) ; sélection recalculée à 2 Hz, placement à chaque image (≤ 12 × 4 raycasts-free : hauteur calculée, pas de raycast) ; 26 définitions planifiées au plus |
| Passagers de remontées | ≤ 60 porteurs par remontée proche (`MAX_VISUALS`), 60 % (télécabine) / 70 % (siège) occupés, moitié en qualité réduite | 1 pièce par passager, déplacée dans le même `BulkMoveTo` que les porteurs |
| Piétons du village | ≤ 8 (PC), 4 à 0,5, 2 au minimum ; de jour seulement (7 h 30 – 17 h 30) | 4 pièces chacun (≤ 32) ; rayon 190 studs ; 14 définitions |
| Avalanche de signalisation | ≤ 2 coulées visibles, 1 émetteur chacune | ≤ 160 particules/s × échelle d'effets, durée de vie 2,2-3,6 s soit ≤ ≈ 580 particules vivantes par coulée à pleine qualité (≤ 1 160 au total) ; 1 son de grondement + 1 cloche par coulée ; rayon d'activation 520 / 340 studs |
| Fumée de cheminée (village) | ≤ 20 émetteurs (`WorldLife.Village.maxSmoke`, déjà posés) | inchangé |
| Lampes de nuit | plafonnées par profil qualité (`Ambiences`) : 4 / 8 / 16 / 32 | inchangé |

Pire cas ajouté par ce lot sur un client PC au village avec 12 skieurs, 8 piétons, 250 pièces de piquets et l'avalanche : ≈ 350 pièces ancrées, ≤ 24 traces et ≤ 1 200 particules. À mesurer au MicroProfiler (coût des `CFrame` par image, `Trail`, mémoire des 3 310 pièces de piquets en streaming) avant publication publique.

Panneaux « Départs » : 6 panneaux serveur (2 pièces chacun) + 1 ProximityPrompt chacun. « Aller au départ » : 1 Remote c2s limité à 1 / 8 s, aucun coût continu.


## Performance CLIENT (2026-12-18, branche claude/ski-perf-client) — plafonds posés et testés sous Lune, RIEN mesuré en Studio
Problème mesuré par le propriétaire en Studio (portable, un joueur) : fps client p50 13-14, p10 3-7, p90 16-18 ; mémoire du processus 3,18 → 3,43 Go en 3 min ; fps serveur 59. Le goulot est le client (rendu de la forêt, surtout). Aucun chiffre « après » ci-dessous n'est mesuré : ce sont des estimations de triangles (assets/MESURES.txt) et des plafonds testés.

### Ce qui change
| Levier | Avant | Après |
|---|---|---|
| Forêt, qualité par défaut PC (3) | 900 studs, 1 700 éléments, LOD1 à 260, LOD2 à 620 | 600 studs, 900 éléments, ≤ 50 LOD0, ≤ 420 k triangles estimés, LOD1 à 80, LOD2 à 130 |
| Forêt, qualité 4 (max) | idem | valeurs historiques 900 / 1 700 conservées, mais LOD1 à 100, LOD2 à 150, ≤ 120 LOD0, ≤ 900 k triangles |
| Forêt, qualité 2 (défaut mobile) / 1 | 540 studs, 650 éléments, densité 0,5 | q2 : 450 studs, 450 éléments, densité 0,5 ; q1 : 320 studs, 250 éléments, densité 0,4 |
| LOD | LOD0 jusqu'à 260 studs (modèles de 4-9 k triangles) | aucun LOD0 > 6 k triangles au-delà de 100 studs ; variante la plus basse dès 150 studs (toutes qualités) ; LOD0 plafonné par qualité |
| Création | 40 éléments par image | budget de temps par image (1 / 1,5 / 2 / 3 ms selon la qualité) et 40 éléments au plus ; un seul bloc à la fois ; éléments créés du plus proche au plus lointain |
| Par arbre | `GetDescendants` + 4 propriétés par pièce à chaque clone ; ombres par défaut | gabarit préparé une fois (Anchored, CanCollide/CanQuery/CanTouch faux, CastShadow, RenderFidelity Performance au loin, DoubleSided faux au loin), puis `Clone` seul |
| Ombres des arbres | toutes | seulement sous 50 studs (q3) / 80 studs (q4) ; aucune en q1-q2 |
| Reconstruction des blocs | selon la distance du centre, seuils proches de la caméra | selon le bord le plus proche du bloc, hystérésis de 60 studs vers un niveau plus grossier (pas de reconstruction en boucle) |
| Piquets locaux | ≤ 470 pièces PC, tout créé en un passage | q3-q4 : 250 + 220 ; q2 : 120 + 110 ; q1 : 90 + 90 ; rayon de lecture ≥ 180 studs partout ; création étalée de 12 à 32 par passage (0,5 s), plus proches d'abord |
| Canons à neige (particules) | ≤ 14 canons × 90 /s ≈ 2 600 particules vivantes au pire | ≤ 8 / 6 / 4 / 2 canons selon la qualité, total plafonné à 700 / 400 / 200 / 80 particules vivantes (tous les jets réduits proportionnellement) |
| Décor du village (serveur, `DecorSwap`) | ombres sur toutes les pièces | pas d'ombre sous 3 studs, `DoubleSided` faux ; collisions et fidélité de rendu inchangées |
| Images de présentation | 14 + 53 + 18 images préchargées d'un coup au démarrage de l'interface | images du kit tout de suite (déjà chargées par l'écran de chargement) ; visuels de présentation et icônes d'emplacements par lots de 6, toutes les 2 s, à partir de 30 s |
| Qualité | réglage fixe (défaut 3 PC / 2 tactile) | adaptation automatique (voir ci-dessous) |

Estimation calculée (`lune run tools/perf_forest_estimate.luau`, remplissage simulé sur la forêt réelle, triangles de `Config/PerfBudget.Tris`) : éléments / triangles de forêt vivants autour de 6 positions de caméra, moyenne.
| | Avant | q1 | q2 | q3 (défaut PC) | q4 |
|---|---|---|---|---|---|
| Triangles de forêt estimés | ≈ 895 k | ≈ 22 k | ≈ 93 k | ≈ 298 k | ≈ 606 k |
| Au village | 1 168 él. / 888 k | 21 él. / 10 k | 183 él. / 98 k | 627 él. / 356 k | 1 168 él. / 654 k |
| Au plus dense (Prairie) | 1 410 él. / 1 503 k | 63 / 42 k | 223 / 141 k | 671 / 420 k | 1 410 / 890 k |
Lecture : au défaut PC, forêt ≈ −67 % de triangles estimés. Ce chiffre estime la charge de rendu, pas les fps : seule la mesure Studio dira si p50 ≥ 30 est atteint.

### Adaptation automatique de la qualité (`StarterPlayerScripts/Perf/AutoQuality`, logique pure `Shared/PerfKit`)
- Échantillon de fps toutes les 0,5 s ; rien pendant les 15 premières secondes (chargement) ni fenêtre inactive ; images > 1 s ignorées.
- Baisse d'un cran (limite `Ski_AutoCap`) si le p10 des 10 dernières secondes < 24 fps ; plancher : qualité 1. Un message discret l'annonce (toast).
- Remontée d'un cran seulement après 60 s stables avec p10 ≥ 40 fps, et pas avant la fin du blocage : 60 s après la 1re baisse, puis 120, 240, 480, 600 s (doublé à chaque baisse, plafonné). Sur 1 h avec un cran « injouable », au plus 17 changements (≈ 8 remontées espacées de plus en plus), jamais d'oscillation rapide.
- La qualité effective (`Ski_Quality`) = min(réglage du joueur `Ski_QualityBase`, limite automatique) ; le réglage enregistré n'est jamais modifié ; si le joueur monte son réglage, la limite est levée.
- Aucun Remote : purement local.

### Diagnostic `[PerfSys]` (inactif par défaut)
Activer : Explorer > Workspace > Properties > Attributes > `PerfDebug` (bool) = true, en cours de partie. Toutes les 10 s : une ligne par système (`forest`, `poles`, `npc`, `pedestrians`, `avalanche`, `ambient`, `village`, `world`, `lights`, `particles`) :
`[PerfSys] t=125 sys=forest parts=1200 meshes=800 tris=456789 lights=0 emitters=0 particles=0 frameMs=1.23 created=40`
puis `[PerfSys] t=125 sys=_total luaMb=.. totalMb=.. gfxMeshMb=.. gfxTexMb=.. fps=.. p10=.. p50=.. p90=.. quality=.. cap=..`.
`parts` / `meshes` / `lights` / `emitters` sont comptés sur les instances vivantes ; `tris` est ESTIMÉ (table `PerfBudget.Tris`, pas une mesure du moteur) ; `frameMs` = temps moyen par image passé dans les boucles du système (`os.clock`) ; `created` = éléments créés depuis la ligne précédente ; `world` inclut le décor du village (pas de soustraction). Éteint, la sonde ne lit aucune horloge.

### Procédure de mesure en Studio (à faire, voir CHECKLIST-TEST-STUDIO §11)
1. Un seul joueur, test local, qualité par défaut (ne pas toucher au réglage), `PerfDebug` = true ; laisser tourner 3 min au village, puis 3 min en descente.
2. Relever dans Output : lignes `[PerfSys]` (fps p10 / p50 / p90, `totalMb` au début et à 3 min, `tris` et `frameMs` de `forest`, `poles`, `npc`).
3. Stats (Shift+F3) : FPS, `Render` et `Physics` ; Performance > Stats > Memory ; Developer Console (F9) > Memory : `GraphicsMeshParts`, `GraphicsTexture`, `Instances`.
4. MicroProfiler (Ctrl+F6) : cadre long (rouge) ; chercher `Heartbeat` > scripts clients et `Render` (`Prepare`, `Perform`, `Shadow`) ; 3 captures (village, mi-pente, descente rapide).
5. Comparer avec les chiffres propriétaires du 2026-12-18 (p50 13-14, mémoire +250 Mo en 3 min). Un gain de mémoire attendu aux premières minutes seulement (images tardives) ; une dérive qui continue est une fuite à signaler.

### Non fait / limites
- Les fps réels n'ont pas été mesurés : seuils visés p50 ≥ 30 (qualité par défaut, portable) et ≥ 45 (qualité basse).
- Terrain de la montagne, Atmosphere / Bloom / SunRays / nuages, traînées, traces de ski : non retouchés (déjà plafonnés par `Config/Ambiences`) ; à regarder dans le MicroProfiler si le p50 reste < 30 après ce lot.
- La mémoire qui monte (3,18 → 3,43 Go) a plusieurs causes possibles : charge progressive de la forêt et du terrain (streaming), images différées, fuite éventuelle. Le registre de blocs et les tests garantissent que les blocs détruits sont libérés côté script ; la mémoire graphique ne se vérifie qu'en Studio (ligne `_total`).
- Matériaux des modèles Blender non modifiés (SurfaceAppearance par matériau) : à évaluer après la mesure.

## Réalisme visuel (2026-12-23, branche claude/ski-realisme) — estimations, RIEN mesuré en Studio

Contrainte de départ : p50 de 13-14 images/s mesuré par le propriétaire. Aucun ajout de ce lot n'ajoute d'instance, de script par image
ni de triangle.

| Poste | Coût par image | Coût mémoire | Coût au chargement |
|---|---|---|---|
| 22 `MaterialVariant` (68 cartes 1024²) | 0 script ; shader PBR du moteur à la place de la texture d'origine (même classe de coût) | estimé 40-60 Mo de mémoire graphique en pleine résolution, moins sur mobile (le moteur réduit les mips) | 68 téléchargements d'images, en flux |
| Matériaux des 765 pièces de modèles | 0 (propriétés posées une fois par gabarit dans `DecorLoader`) | 0 | < 1 ms par modèle |
| Relief fin (`WorldField.Relief`) | 0 | 0 (même nombre de voxels écrits, à ±6 studs près en hauteur) | + 4 bruits par colonne de terrain libre à la génération serveur : estimé + 10 à 20 % du temps de `buildTerrain` |
| Règles de matériaux (`TerrainPlan.shade`) | 0 | 0 | négligeable |
| 4 teintes de forêt | 0 | × 4 au plus sur le cache de gabarits d'arbres clonés côté client (gabarits, pas d'instances visibles en plus) | négligeable |
| Ciel cubemap (6 faces par ambiance) | 0 | 6 faces 1024² chargées par ambiance active (~8 Mo) | 6 images au changement d'ambiance |
| Verre réfléchissant des fenêtres | réflexion d'environnement du moteur (déjà active en Future) | 0 | 0 |

Leviers si la mémoire ou le débit de remplissage posent problème, du moins coûteux visuellement au plus coûteux :
1. Régénérer en 512² les cartes des petits matériaux (peinture, caoutchouc, acier, béton, enduit) : − 75 % sur ces cartes.
2. Retirer une variante de `Config/Materials.luau` et relancer `gen_material_project.py` : la pièce retombe sur le matériau d'origine.
3. `WorldField.Relief.enabled = false` : terrain d'avant, aucune autre conséquence.
4. `Ambiences.SkyTextures = {}` : ciel par défaut.

Lot 3 (même date) : conifères v3 = 10 à 19 % de triangles EN MOINS par arbre et par LOD (`PerfBudget.Tris` à jour) ; neige des toits = + 530 à 592 triangles et + 1 pièce sur 12 bâtiments (environ + 7 000 triangles au total si tous sont visibles, soit moins de deux épicéas LOD0) ; patine = 0. Bilan estimé : triangles de la scène en baisse dès qu'une dizaine d'arbres LOD0 sont à l'écran. Non mesuré.

## Coût client sans perte visuelle (2026-12-28) — comptes CALCULÉS, RIEN mesuré en Studio

Constats de l'audit du 2026-12-28, comptés sur les plans du jeu et les FBX livrés. Les colonnes « avant / après » viennent de `lune run tests/perf_rendu.luau` (il imprime ces comptes) ; les pièces et triangles des modèles viennent de `tests/data/model_parts.luau` (généré par `python3 tools/gen_model_parts.py`). Aucune image par seconde n'a été mesurée. `Lighting.Technology = Future` est inchangé.

| Poste | Avant | Après |
|---|---|---|
| Tapis roulants (2) | 108 bandes de 30 studs posées tous les 10,5 studs, à plat : 648 MeshParts et 114 912 triangles déplacés à chaque image | 20 segments fixes bout à bout suivant la pente (120 MeshParts, 21 280 triangles) et 56 lattes mobiles de 12 triangles |
| Remontées vues du village (qualité 3) | 1 057 pièces déplacées par image, 171 236 triangles | environ 135 par image, 45 172 triangles |
| Remontées vues de la gare des Mélèzes | 610 pièces par image, 79 820 triangles | environ 179 par image, 43 252 triangles |
| Remontées vues de la Prairie | 563 pièces par image, 71 500 triangles | environ 174 par image, 40 092 triangles |
| Pylônes (45) | 765 MeshParts serveur, 232 000 à 273 000 triangles, `_LOD1` chargé mais jamais utilisé | 0 MeshPart serveur ; au village : 1 complet et 44 `_LOD1`, 369 MeshParts, environ 28 760 triangles |
| Ombres portées du village | 763 pièces, 113 746 triangles | 506 pièces, 71 370 triangles |
| Ombre d'un pylône complet | 12 pièces, 4 466 triangles | 5 pièces, 1 642 triangles |
| Traces de ski | 1 136 pièces serveur semi-transparentes | 0 serveur ; au plus 150 pièces opaques autour de la caméra |
| Plan d'un sous-bloc de forêt | calculé d'une traite : 11 à 56 ms dans une image | rendu de la main après chaque cellule (1,1 ms au pire sous Lune) ; 2 à 8 ms par image en jeu, 8 à 20 ms au premier remplissage |
| Calcul total du plan autour de 4 caméras (Lune) | 1 057 / 1 726 / 1 081 / 3 859 ms | 919 / 1 273 / 895 / 1 982 ms, éléments strictement identiques |
| `TrackKit.prepare` dans RaceScenery | 18 préparations toutes les 2 s | 0 (départs calculés une fois) |
| Préparations « ambiance » (piquets, PNJ, avalanche, dameuses, forêt, traces) | jusqu'à 6 par piste | 1 par piste, cache `Shared/TrackPrep` |
| Modèles chargés par `DecorLoader` | 90 | 81 (`DecorLoad.UNUSED` : posés nulle part, vérifié par test) |

### Règles
- **Porteurs** (`Lifts/LiftVisuals`, règles pures `Shared/LiftVisualKit`, seuils `PerfBudget.Lifts`). Qualité 3 : cabine `_LOD1` au-delà de 150 studs (retour au détail à 125), replacé à chaque image jusqu'à 200 studs, 1 image sur 2 jusqu'à 450, 1 sur 3 ensuite, rien au-delà de 1 100. La distance est la plus courte à la caméra OU au personnage : le siège du joueur est toujours replacé à chaque image. Un modèle arrivé en retard remplace le repère à la volée (avant : le repère restait jusqu'à ce que le joueur s'éloigne).
- **Lattes des tapis** : leurs abscisses sont exactement celles des porteurs de `LiftLogic` ; un passager est toujours debout sur une latte. Le dessus de la bande est au niveau des pieds (avant : les pieds étaient enfoncés de 0,7 stud). La seconde bande, à 8 studs, qui redescendait à vide n'existe plus.
- **Pylônes** (`Lifts/PylonVisuals`) : posés par le client sur le repère du serveur ; complet jusqu'à 200 studs, `_LOD1` au-delà (retour à 175). Le nouveau modèle entre avant que l'ancien sorte, dans la même image. Modèle absent : le repère gris reste.
- **Ombres** (`DecorFit.castsShadow`) : aucune pour les pièces de moins de 3 studs, les pièces dont la deuxième dimension fait moins de 1 stud, les vitrages et les détails plaqués (menuiseries, bouts de rondins, volets, brides). Murs, toits, charpentes et mâts la gardent.
- **Forêt** : mêmes arbres, mêmes positions. Le plan complet reste en cache, la densité est un filtre. Un changement de qualité refait les blocs un par un, l'ancien n'étant détruit qu'une fois le nouveau posé. Les arbres déjà posés changent de LOD, d'ombre ou de repère un par un quand le joueur avance (20 studs d'hystérésis). Le plafond de LOD0 ne compte plus les buissons et souches. Un plafond dépassé de moins de 10 % ne retire plus de bloc (avant : retrait puis pose en boucle possible).
- **Terrain** : `--!native` et `--!optimize 2` sur `TerrainPlan`, `TerrainWriter`, `WorldField` ; `Enum.Material` écrits directement, sans seconde passe sur les voxels.

### Adaptation automatique (remplace les règles du 2026-12-18)
- La mesure commence quand le terrain est prêt, l'écran de chargement fermé, tous les modèles traités (attribut `Loaded` de `ReplicatedStorage.DecorModels`) et 2 s sans nouveau modèle, ou au bout de 200 s (`PerfBudget.Auto.gate.maxWaitSec`) ; puis 15 s de plus. Avant : 15 s après le lancement, donc en plein chargement.
- Ordre des baisses (depuis le palier du 2026-12-29) : forêt allégée au même niveau (`Ski_DecorSoft`, `PerfBudget.ForestSoft`), puis décor (`Ski_DecorCap` : forêt, porteurs, pylônes, traces, canons) cran par cran jusqu'à 1, puis seulement la qualité générale (`Ski_AutoCap` : ombres du soleil, post-effets). Réglage 3 : 3/3, 3/3 allégé, 3/2, 3/1, 2/1, 1/1. La remontée repasse par le palier.
- Remontée à p10 ≥ 33 (avant 40), qualité générale d'abord. Le blocage (60 s) double quand une baisse annule une remontée.
- Le joueur change son réglage : limites levées ou abaissées tout de suite, puis aucune baisse automatique pendant 60 s.
- `UserInputService.WindowFocused` était lu comme une propriété alors que c'est un événement : la pause « fenêtre inactive » ne fonctionnait pas. Corrigé.
- `settings().Rendering.QualityLevel` (réservé aux plugins, sans effet en jeu) retiré.

### Mesure guidée (à copier depuis l'Output)
Même attribut que le journal : Workspace > Attributes > `PerfDebug` = true, en jeu, joueur immobile, fenêtre au premier plan. Après 60 s, cinq éléments sont coupés tour à tour 8 s puis remis en état (environ 70 s en tout) : `ombres`, `porteurs`, `foret`, `batiments`, `posteffets`.
`[PerfSys] essai=foret fpsAvant=20.0 fpsPendant=30.0 gain=+10.0 ms=+16.67`
puis une ligne de résumé triée du plus coûteux au moins coûteux. `ms` = temps d'image économisé (à préférer aux fps pour comparer). Limites : si les fps sont plafonnés à 60, le gain est nul ; `batiments` rend le village invisible sans retirer ses pièces. Pour recommencer : décocher puis recocher l'attribut. Le journal a trois lignes de plus (`lifts`, `pylons`, `marks`) et `world tris` compte maintenant chaque modèle par sa table de triangles (avant : 12 par pièce, maillages compris).

### Non fait / non vérifié
- Rien n'a été mesuré ni vu dans Studio : gain réel, aspect des échanges de LOD, raccord des segments de tapis, teinte opaque des traces, effet de l'ombre retirée.
- Le passage de la qualité 3 à la 2 retire environ deux tiers des arbres (densité 0,5 et rayon 450) : profil inchangé, mais ce n'est plus le premier cran (section suivante).
- `TrackKit.project` reste la fonction la plus appelée par le terrain et la forêt : `--!native` y serait utile (fichier non touché dans ce lot).

## Premier cran de baisse adouci (2026-12-29) — CALCULÉ, rien mesuré en Studio

`lune run tools/perf_forest_estimate.luau` et `tests/perf_palier.luau`, moyenne de six positions, rayon appliqué strictement (en jeu, les blocs déjà posés ne sont retirés qu'un bloc plus loin : la perte réelle d'arbres est plus faible).

| Qualité (PC) | Arbres | Éléments | Triangles |
|---|---|---|---|
| 3 (défaut) | 309 | 431 | 241 k |
| **3 allégé (nouveau premier cran)** | **248 (−20 %)** | 284 | **152 k (−37 %)** |
| 2 (premier cran avant, deuxième maintenant) | 92 (−70 %) | 130 | 74 k |
| 1 | 21 | 32 | 18 k |

- Ce que le palier économise : variantes `_LOD1` / `_LOD2` à 35 / 70 studs (80 / 130), 12 arbres complets au plus (50), aucune ombre d'arbre, sous-bois éclairci (`under`), rayon 530 (600). Mêmes arbres : la densité ne bouge pas.
- Qualité 4 : −19 % d'arbres, −31 % de triangles. Qualité 2 : −16 % et −28 %. Mobile : −16 % et −28 % en qualité 2 (défaut mobile).
- Qualités 1 et 2 : plafonds strictement inchangés. Contrepartie : 10 s de plus avant d'y arriver sur une machine très lente ; le deuxième cran (3 allégé → 2) retire encore 63 % des arbres restants.

## Conifères en alpha mapping (2026-12-29) — triangles comptés, rien mesuré à l'écran

| Modèle | Triangles avant → après (LOD0 / LOD1 / LOD2) | Pièces avant → après |
|---|---|---|
| Tree_Spruce_D | 5909 → 4187 / 1631 → 1484 / 823 → 278 | 6 → 3 / 2 / 2 |
| Tree_Spruce_E | 3479 → 3069 / 1163 → 1084 / 599 → 272 | 6 → 3 / 2 / 2 |
| Tree_Spruce_F | 7665 → 5415 / 2051 → 1692 / 883 → 294 | 6 → 3 / 2 / 2 |
| Tree_Fir_A | 4217 → 3931 / 1217 → 1196 / 589 → 286 | 6 → 3 / 2 / 2 |
| Tree_Pine_A | 1094 → 1065 / 270 → 236 / 270 → 124 | 4 → 3 / 2 / 2 |
| Sapling_Spruce | 1455 → 1384 / 555 → 528 / 495 → 290 | 6 → 3 / 2 / 2 |
| Tree_Spruce_A, _B (LOD0 / LOD1) | 2484 → 2409, 2984 → 2890 / 352 → 246, 444 → 282 | 4 → 3 / 2 |

Forêt estimée (`lune run tools/perf_forest_estimate.luau`, moyenne de 6 positions) : qualité 3 (défaut PC) 243 k → 157 k triangles, qualité 2 74 k → 47 k,
qualité 4 486 k → 310 k.

Lot 2 (LOD0 / LOD1) : Pin_Nain 664 → 292, Shrub_Snow_A et _B 480 → 324, Tree_Larch_A 2876 → 1648 / 430 → 360, Tree_Larch_B 2348 → 1688 / 464 → 360,
Tree_Spruce_C 2044 → 2036 / 432 → 226, Bosquet_A 5816 → 4764, _B 7162 → 6692, _C 4490 → 3940. Pièces : 3 → 2 (pin nain), 3 → 1 (buissons), 3 ou 4 → 2 (mélèzes),
4 → 3 / 2 (Spruce_C), 12 → 3 (bosquets).

Ce que ces chiffres ne disent pas : les cartes coûtent en pixels (transparence superposée), pas en triangles. Limites posées : intérieur opaque qui masque
l'arrière de l'arbre, une seule pièce transparente par arbre, un seul atlas 1024² pour toutes les espèces. À mesurer sur mobile avec `PerfDebug` (essai `forest`).

## Téléphone moyen à 30 images/s (2026-12-30) — CALCULÉ, NON MESURÉ

Objectif : alléger les qualités de décor 1 et 2 sans toucher à l'aspect des qualités 3 et 4. `lune run tools/perf_village_estimate.luau` (plans du jeu, triangles des FBX, rayon de 1 024 studs). « Décor fixe » = bâtiments, mobilier, sapins plantés du village et gares de remontées ; terrain, pylônes, porteurs, personnages et piquets ne sont pas dans ce compte.

| Position | Qualité | Décor fixe, triangles | Décor fixe, pièces | dont sapins plantés | Forêt (inchangée) | Total |
|---|---|---|---|---|---|---|
| Village (place) | 1 | 216 270 → 129 967 (−40 %) | 1 463 → 1 050 | 40 065 → 8 094 | 4 218 | 220 488 → 134 185 (−39 %) |
| Village (place) | 2 | 216 270 → 133 937 (−38 %) | 1 463 → 1 052 | 40 065 → 12 064 | 48 820 | 265 090 → 182 757 (−31 %) |
| Village (place) | 3 et 4 | 216 270, inchangé | 1 463, inchangé | 40 065 | 188 222 / 337 360 | inchangé |
| Mi-pente | 1 | 220 006 → 108 819 (−51 %) | 1 502 → 882 | 40 065 → 3 054 | 18 706 | 238 712 → 127 525 (−47 %) |
| Mi-pente | 2 | 220 006 → 108 819 (−51 %) | 1 502 → 882 | 40 065 → 3 054 | 60 726 | 280 732 → 169 545 (−40 %) |
| Mi-pente | 3 et 4 | 220 006, inchangé | 1 502, inchangé | 40 065 | 176 850 / 400 948 | inchangé |

### Règles
- **Sapins plantés** (`World/PlantingVisuals`, `PerfBudget.Plantings`) : le serveur ne garde que le tronc (collision) ; le client pose le modèle. Qualités 1 et 2 : `_LOD1` / `_LOD2` aux seuils de `PerfBudget.Forest` (`ForestSoft` si la forêt est allégée), sans ombre. Qualités 3 et 4 : modèle complet à toute distance. Branches en `RenderFidelity = Precise`, comme la forêt.
- **Détails et mobilier** (tag `DecorDetail` posé par `DecorSwap`, règle `DecorFit.isDetail`, `World/DetailClient`) : masqués par `LocalTransparencyModifier` au-delà de 120 studs du BORD du bâtiment, retour à 100, 2 fois par seconde. Façades et gares : pièces déjà sans ombre (menuiseries, volets, bouts de rondins, skis exposés…). Mobilier entier : bancs, bûches, bonshommes, râteliers, bannières. Jamais : vitrages, lueurs, neige, lampadaires, fontaine, dameuse, filets, panneaux, pièce solide ou interactive.
- **Équipement des autres joueurs** (`World/RemoteGearClient`) : masque, sac, bâtons, tour de cou, fixations masqués au-delà de 90 studs. Corps, casque, bottes, skis ou planche toujours affichés. 3 676 triangles par joueur en tenue complète (436 + 680 + 2 × 632 + 504 + 2 × 396). Joueur local jamais touché.
- **Appareil très lent** (`PerfBudget.Auto.direct`) : réglage du joueur à 1 ou 2 et médiane sous 16 images/s sur 10 s → décor 1 et qualité 1 d'un coup (avant : 3 crans, 30 s). Si la chute arrive en pleine partie, un cran ordinaire peut passer avant, le reste suit 10 s plus tard. Réglages 3 et 4 : crans inchangés.
- **Temps de forêt** (`PerfBudget.ForestTimeLow`) : construction 4 ms par image au plus (8), premier remplissage 10 ms (20). Descente à 100 studs/s simulée (`tools/lib/forest_descent.luau`, coût réel du plan chronométré sous Lune, appareil supposé 3 fois plus lent) : à 30 images/s le bloc d'arbres manquant le plus proche reste à 110 studs ou plus en qualité 1, 215 ou plus en qualité 2, contre 115 et 230 avant. **Limite** : à 15 images/s en qualité 1 sur la noire du Couloir, un bloc peut arriver sous les skis du joueur (60 à 80 studs avant) ; les arbres n'ont pas de collision, rien ne change au jeu.
- **Figurants** : toutes les pièces de tous les skieurs (et de tous les piétons) dans un seul `BulkMoveTo` par image ; `Transparency` écrite seulement pendant un fondu ; pose des poupées une image sur deux en qualité 1 et 2, la position avançant à chaque image.
- **Textes** : interface de bataille et de descente réécrites 10 fois par seconde et seulement si la valeur change ; flèche de dégâts, chiffres de dégâts et boussole à chaque image. Chrono de descente et compteur de départ : à chaque image en qualité 3 et 4, 10 fois par seconde en qualité 1 et 2. Panneaux de course non dessinés au-delà de 260 studs (toutes qualités).
- **Pièces de façade procédurales** (portes, fenêtres, enseignes) : détruites côté serveur après la pose réussie du modèle, 182 pièces (177 au village, 5 au refuge) invisibles en moins à répliquer. Corps, toit, cheminée (fumée) et pavés d'arène restent.

### Rapport de performance en ligne
`PerfReporter` envoie toutes les 30 s, une fois le chargement fini : fps moyen, p10, ping, mémoire, `Ski_Quality`, `Ski_DecorCap`, tactile oui/non. Aucun identifiant ni donnée personnelle ; bornes strictes dans `Remotes/Definitions`. La console serveur imprime une ligne par minute, groupée par tactile × qualité :
`[Perf] clients | tactile q2 : fps 27, p10 19 (pire 12), 1100 Mo, décor 1 (n=40) | pc q3 : …`
`[PerfSys]` ne compte plus les pièces masquées (ni pièces, ni triangles) et a une ligne `plantings`.

### Vérifié / non vérifié
- Exécuté : `tests/perf_mobile.luau`, `tests/perf_palier.luau`, campagne `mobile` de l'émulateur (vrais scripts, téléphone simulé et second joueur).
- Non mesuré : images par seconde, mémoire et aspect sur un téléphone. À relever : ligne `[Perf] clients`, groupes `tactile q1` et `tactile q2`, `p10` ≥ 25 visé.
