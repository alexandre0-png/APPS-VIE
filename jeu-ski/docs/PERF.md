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
