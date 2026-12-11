# Jeu 2 Rodeo : implémentation environnement et éclairage (V2)

Source : AUDIT-V2-ART-ANIMATION.md §3 (scénographie, éclairage), DA V2 (Stylized Low Poly, biomes riches, plans de profondeur, mobile).
État : code + tests Lune livrés. Rendu réel non vérifiable hors Studio (checklist plus bas). Aucun commit, aucune publication.

## Modules

| Fichier | Rôle |
|---|---|
| `src/ReplicatedStorage/WildRush/Scenery.lua` (nouveau, PUR) | biomes (sol, palette, listes de types par plan), 40 types d'objets en recettes de pièces, `segmentPlan`, `horizon`, budgets, zones |
| `src/ReplicatedStorage/WildRush/LightingProfiles.lua` (nouveau, PUR) | profils d'éclairage des 5 biomes + Hub de repli, mélange, pas de transition |
| `src/StarterPlayer/StarterPlayerScripts/SceneryClient.lua` (nouveau) | construit/défait le décor côté client (pool, file, culling, horizon, modèles approuvés) |
| `src/StarterPlayer/StarterPlayerScripts/BiomeLighting.lua` (nouveau) | applique le profil du biome sous le joueur (Lighting, Atmosphere, ColorCorrection, Bloom, Sky), transition 4 s, retour hub |
| `tests/environment.luau` (nouveau) | 616 contrôles purs |

## API

- `Scenery.segmentPlan(seed, index, cfg, { Quality = "High"|"Low", Zones = {...} })` -> objets `{ Kind, Plane, Zone, Side, X, Y, Z, Rot, Scale, Shade, Rx, Rz, ... }` (repère piste, Z négatif vers l'avant). Déterministe (même graine, même index, même qualité = même décor).
- `Scenery.parts(item)` -> pièces `{ Shape, Pos, Size, Rot, Yaw, Color }` ; `Scenery.partColor(zone, cle, nuance)` -> RGB.
- `Scenery.horizon(seed, quality)` -> anneau de 8 (PC) / 5 (mobile) montagnes qui suit le joueur.
- `Scenery.Budgets`, `segmentBudget`, `parseZones`, `zoneAtZ`, `liveRange`, `groundY`, `isMobile`, `qualityFor`.
- `LightingProfiles.forZone(zone)`, `forQuality(profil, mobile)`, `lerp`, `step(courant, cible, dt)`, `Hub`.
- `SceneryClient.start(player)`, `.setMode("run"|"hub")`, `.stats()` ; `BiomeLighting.start(player)`, `.setMode(...)`, `.zone()`, `.current()`.
- Attributs du joueur posés par le serveur (Track) : `RunSeed` (graine de la piste), `RunZones` (zones ouvertes, "Savanna,Jungle,..."), `TrackOriginX` (décalage de la piste). Le décor et l'éclairage en dérivent la zone avec `Segments.zoneAtIndex` : même logique que le serveur.

## Scénographie

- Client uniquement (non répliqué), `Anchored`, `CanCollide/CanQuery/CanTouch = false`. Fenêtre = segments `cur-1 .. cur+3` (comme `Track:Update`) ; construction étalée (25 pièces/image PC, 12 mobile), pièces rendues au pool (jamais `Destroy`).
- 4 plans + horizon : 0 sol (accotements en pente douce, chemin de terre qui serpente, patches de couleur, bords irréguliers) ; 1 bord (arête à 36-50 studs du centre) ; 2 milieu (50-90) ; 3 lointain (90-200 : collines, mesas, dunes, bosquets) ; 4 anneau de montagnes à ~300 studs qui suit le joueur (couleurs fondues sur 4 s au changement de zone).
- Couloir de jeu : sol = ±35. Aucun objet non plat à moins de 36 studs du centre (marge 1) ; seules les dalles plates du chemin/patches (<= 12 cm) entrent dans le couloir. Vérifié sur 25 graines x 60 segments x 2 qualités, et contre les obstacles/pièces/animaux de vrais segments générés par `Segments`.
- Emprise de chaque objet contenue dans son segment ; plans 1-2 sans chevauchement ; mélange de deux biomes sur 30 studs à la frontière de zone (probabilité décroissante).
- Variété : acacias A/B/petit, buissons, rochers (petit/grand), touffes, souches, os, point d'eau, rivière (jungle, savane rare), termitières, fougères, troncs, cactus, arche, cristaux, piliers, champignons géants, sapins, pointes de glace, congères, collines, mesas, dunes.
- Palettes : Savane olive/ocre + acacias ; Jungle verts denses (+ rivière) ; Désert brique/ocre ; Canyon violet lavande/améthyste (aucune couleur de décor proche de `GuidePurple`, testé) ; Neige blanc bleuté. Couleurs de sol = `GameConfig.ZoneColors` (inchangées).
- Sol (`Track.lua`) : couleur par biome + matériau par zone (`GameConfig.ZoneMaterials` : Ground, LeafyGrass, Sand, Slate, Snow), même hauteur de jeu (dessus à y=0). Le sol varié (chemin plus clair, bandes, patches, bords) est posé côté client en dalles de 0.3-0.5 d'épaisseur (dessus entre 0.04 et 0.12 dans le couloir). Corrige B9 de l'audit.
- Modèles approuvés : le serveur copie `Assets.Decor` dans `ReplicatedStorage.WildRushDecor` (préchargement non bloquant) ; le client les pose (acacia_a/b, rock_a/b, termite_mound) seulement en qualité PC, s'ils ont <= 8 pièces et que le budget le permet ; sinon formes procédurales. `grass_tuft` (12 pièces) et `water_hole` (18) ne sont jamais posés en masse (remplacés par du procédural léger). Absents ou erreur = repli silencieux.

## Budgets

| | PC | Mobile (tactile sans clavier) |
|---|---|---|
| Pièces vivantes (sol, accotements, horizon compris) | <= 400 (73 par segment + 32 d'horizon) | <= 180 (33 par segment + 15 d'horizon) |
| Triangles estimés | <= 60 000 (réel estimé ~12 000) | <= 25 000 (réel estimé ~6 000) |
| Pièces créées par image | 25 | 12 |
| Distance de culling | 520 studs | 330 studs |
| Horizon | 8 montagnes, 4 pièces | 5 montagnes, 3 pièces |

Moyennes mesurées : 59 pièces/segment (PC), 31 (mobile). Le plan écarte par priorité (accotements, chemin, lointain, milieu, bord, patches) ce qui dépasserait. Pas de Bloom, pas d'`Assets` sur mobile. Limites par type respectées : touffe 2 pièces, buissons 2, rochers <= 2, arbres <= 4, colline 1.

## Éclairage (valeurs de l'audit)

Savane 16.2 h doré ; Jungle 11.0 brume verte ; Désert 14.5 soleil rouge ; Canyon violet 18.8 crépuscule ; Neige 10.0 bleuté. Communs : `ShadowSoftness 0.4`, `EnvironmentDiffuseScale 0.7`, `EnvironmentSpecularScale 0.25`. Atmosphere, ColorCorrection, Bloom (désactivé sur mobile), Sky sans étoiles. Transition douce de 4 s entre biomes (lissage exponentiel, valeurs exactes à la fin) ; au hub, retour à l'éclairage d'origine du lieu (relevé au démarrage) avec profil `Hub` de repli. Les effets déjà présents dans le lieu sont réutilisés (`FindFirstChildOfClass`).

## Fichiers modifiés (hors nouveaux)

- `Services/Track.lua` : `require(Scenery)`, couleur/matériau de sol par biome, attributs `TrackOriginX`, `RunSeed`, `RunZones`.
- `GameConfig.lua` : `ZoneMaterials`.
- `WildRushServer.server.lua` : un bloc (préchargement `WildRushDecor`).
- `WildRushClient.client.lua` : chargement protégé des 2 modules (+ `setEnvironment` sur `Hub`/`RunStarted`).
- `tests/runtime.luau` : service `Lighting` factice, modules montés, scénario « ENVIRONNEMENT » (décor construit, budget, sans collision, éclairage, hub, redépart, aucune erreur).

## Tests

`tests/environment.luau` : 616 OK. `tests/runtime.luau` : tous les contrôles « environnement » passent. À la clôture, `tools/run_tests.sh` n'est pas entièrement vert à cause d'un travail EN COURS d'une autre session (tutoriel) : `WildRushClient` appelle `Guide.complete` / `Guide.nextStep` alors que `Guide.lua` a été réécrit (nouvelle API) ; erreurs `WildRushClient:1244/1619` et 7 échecs de runtime (« messages serveur rejoués », « arguments hostiles »...). Aucun lien avec l'environnement ; à relancer quand cette session a terminé.

## Non testable hors Studio : checklist visuelle

1. Lancer une course : décor présent des deux côtés, rien dans le couloir, accotement qui monte doucement sans trou de segment à segment.
2. Les formes low poly (acacias, mesas, montagnes en gradins) lisent-elles bien ? Ajuster tailles/couleurs dans `Scenery.Kinds` / `Biomes.Palette`.
3. Ellipsoïdes (collines, dunes, congères) : SpecialMesh sphère aplatie ; vérifier coût et aspect (estimation 600 tris).
4. Cylindres couchés/debout (souches, troncs, points d'eau) : orientation de l'axe X.
5. Accotement : fin à 230 studs (bord visible ? la brume et l'horizon doivent le masquer) ; collines au-delà de 230 sans sol dessous.
6. Transition de biome : mélange sur 30 studs, fondu de l'horizon, tween de lumière 4 s ; la distance de zone à 10 segments (1500 studs).
7. Éclairage : valeurs à régler à l'oeil (Bloom, Atmosphere), `Lighting.Technology` (Future/ShadowMap) à fixer dans le lieu, éclairage du hub = celui du lieu.
8. Modèles approuvés : chargement dans `WildRushDecor`, échelle (mise à la hauteur de la recette), pivot (boîte englobante), orientation, couleurs (suffixe `__RRGGBB` géré par l'autre session).
9. Plusieurs joueurs (pistes à 400 studs) : montagnes d'horizon et accotements visibles d'une piste voisine ?
10. Performance réelle mobile (ms/frame, mémoire) : budgets estimés, à mesurer. Particules d'ambiance (backlog 19) : non faites.
