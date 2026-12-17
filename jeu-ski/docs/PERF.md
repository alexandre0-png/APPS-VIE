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

