# Jeu 2 : Rodéo / WILD RUSH — Fluidité des courses (retours v114)

Branche `fluidite` (base `claude/jolly-cannon-w2wx5h`, 956a39f), un commit par volet (A, B, C). Retours de l'utilisateur : « rends le jeu plus FLUIDE lors des courses », « parfois TROP D'ESPÈCES À CÔTÉ », « enlève les sortes de TROUPEAUX NOIRS qui ne sont pas domptables ». **Rien n'a été vu dans Studio** : les mesures viennent de Lune (logique pure et vrai script serveur sur le faux runtime `tests/lib/fakeserver.luau`). Aucune règle de jeu modifiée (mort, vitesse, saut, capture) : `reglesmort`, `equilibrage`, `run`, `flight`… restent verts sans modification.

## A. Troupeaux noirs : supprimés
Ce que voyait le joueur : la **faune d'ambiance** `AmbientFauna` (client) : 2 à 4 buffles voxel gris sombre (86,90,98 / 62,64,72) qui couraient entre le terrain de jeu et les falaises (|x| 25-28), sans `AnimalName` (jamais domptables), plus des oiseaux posés sur les termitières. S'y ajoutait le décor `VultureMound` (vautour sombre perché sur une termitière, plans 2 et 3 de la Savane).

| Supprimé | Détail |
|---|---|
| `StarterPlayerScripts/AmbientFauna.lua`, `WildRush/FaunaPlan.lua` | modules retirés ; câblage client retiré (bloc « détails de la référence ») |
| Copie serveur `AmbientBird` (WildRushDecor) | retirée ; `Assets.Ambient.Bird` garde son id (retour arrière possible) |
| `Scenery.Kinds.VultureMound` + teintes `Vulture` / `VultureHead` | retirés ; poids reportés sur `TermiteMound` |
| Attribut `Perch` des obstacles (Track) | n'avait plus de lecteur |

Gardé : les 3 **oiseaux en vol** de SceneryClient (PC seulement, 2 ailes plates, 44-60 studs d'altitude, toujours au-dessus des falaises) : décor aérien, jamais au sol. Restent au sol : animaux du Spawner (tous atterrissables), monture, fantôme `Runaway` (ancienne monture, atterrissable) et ombres.
Repli procédural : si un modèle approuvé ne charge pas, la forme de repli prend la couleur de la variante ; les variantes très sombres (Manchots, Toucan, Tigre Noir…, 17 variantes de luminance < 70) sont éclaircies pour ce repli seulement (`Variants.readable`), donc plus de silhouette noire.

## B. Densité : moins d'animaux et d'espèces côte à côte (`Spawner`, `Segments`, `Track`)
| Réglage | Avant | Après |
|---|---|---|
| Densité attendue / 150 m | 6 → 7,5 | 4,5 → 5,5 |
| **Densité mesurée** (piste réelle, 200 graines, niveau 5) | 6,19 | **3,9 à 4,0** (-36 %) |
| Animaux max dans une tranche de ~60 m | 8 | **2** (`Window` 56, `WindowMax` 2, à cheval sur deux segments : `geom.Prev`) |
| Écart mini entre groupes différents | 7 studs | **13** (`InterSpacing`) et **16 m** en profondeur (`LongMin`, 24 en phase normale) |
| Groupes | seul 45 / paire 35 / trio 15 / 4 : 5 % | seul ~93 %, paire ~7 % (`HerdMax` 2, membres 4-7 studs en latéral, 8-13 en profondeur), plus de trio ni de groupe de 4 |
| Espèces nouvelles visibles | sans limite | **une seule à la fois** : deux espèces jamais capturées différentes sont séparées d'au moins 280 m (> 258 studs de sol visible) ; exception : raccord de deux îles |
| Budget serveur | 8 × 5 = 40 modèles | 6 × 5 = **30** |
| Premier animal | ≤ 35 m | ≤ 30 m (`StartReach`) |

La densité baisse plus que les -20/-30 % visés : la règle « 2 par 60 m » combinée aux rangées d'obstacles (±14 m sans animal) plafonne un segment à ~4 animaux. `Window` vaut 56 au lieu de 60 : à 60, la « portée utile » de `tests/equilibrage` (animal le plus proche atteignable ≥ 60 %) passait juste dessous (59,9 %) ; à 56 : 60 %, test inchangé.
Trous (Savane, 200 graines) : pire 92-95 studs (avant 59-62), 2-3 % d'écarts > 60 studs (avant ~0). Le cavalier est porté par sa monture jusqu'au suivant ; le risque concerne seulement les projections forcées (colère) : **à juger en jeu**.

Tests adaptés (expliqués dans chaque fichier) : `spawn` (densité de fin 3,3-5 au lieu de 4-8 ; dispersion « 2 couloirs OU étalés sur ≥ Window m »), `refonteb` (groupes : seuls 75-95 %, paires 5-25 %, aucun trio ; latéral 4-7 ; n1 < n5 au lieu de < 0,9 n5 car plafonné ; échantillon > 3 000), `auditv97` (pire trou < 100 au lieu de ≤ 62 ; < 5 % d'écarts > 60 au lieu de 1/1 000), `animlod` (budget 30), `runreveal` (le banc attend 50 s au lieu de 10 qu'une course finisse : moins de collisions), `runtime` (le banc de lissage remet la monture au galop calme : la course du bot pouvait finir en colère).

## C. Fluidité (performance)
### Mouvement des sauvages : simulation client (`WildSync`, `WildView`)
Cause principale des saccades : le serveur faisait `PivotTo` sur chaque animal **à chaque Heartbeat** ; Roblox réplique ces pièces ancrées à ~20 Hz sans interpolation, donc les animaux avançaient par bonds à côté d'un cavalier lissé (RideSmooth).
- Serveur (`Track:Animate`) : garde la simulation WildMotion et l'autorité (collisions, atterrissages et captures sur les données, jamais les pièces) ; ne déplace plus les modèles ; publie position + vitesse (attributs `WS` / `WV`, repère monde) à 10 Hz, plus tôt si la vitesse change de > 2,5 studs/s (contournement, arrêt), plafond 30 Hz. Vitesse du **pas** seul : un déplacement imposé (aimant, réapparition) fait sauter l'animal au lieu de lui donner une vitesse folle.
- Client (`WildView`, appelé depuis la boucle RenderStepped existante d'`AnimalAnimator`) : avance chaque animal à la vitesse de l'instantané, corrige en douceur (10/s), saut net au-delà de 12 studs, extrapolation bornée à 0,35 s, cap depuis la vitesse latérale, tangage des oiseaux depuis la vitesse verticale, ombre `WRShadow` posée au sol ; animaux à > 200 studs mis à jour 1 image sur 3 ; plus aucune écriture au repos (pause, hub).

| Mesure (faux runtime, 20 sauvages, 20 s de course en régime établi) | Avant | Après |
|---|---|---|
| `PivotTo` serveur d'animaux sauvages | 1 210 / s | **0** |
| Écritures répliquées pour les sauvages | 1 210 CFrame / s (plus, par pièce, pour un modèle non articulé) | 367 attributs / s |
| Débit estimé (30 o par CFrame, 20 o par attribut) | ~36 Ko/s | **~7 Ko/s** |
| Irrégularité du pas par image à l'écran (simulation pure, réseau 80 ± 25 ms) | 0,83 stud | **0,17 stud** |
| Créations d'instances / s | 11,5 | **6,2** (modèles d'espèces/variantes qui apparaissent pour la 1re fois) |
| Destructions / s | 0 | 0 |
| Paquets Hud | 8,5 / s, 5 champs | inchangé |

### Recyclage
- Cache des modèles d'animaux par **rang de variante** dans le segment (`Buffalo_Base:2`) au lieu de l'indice de l'animal : un nouvel ordre d'espèces ne reclone plus.
- Fantôme de monture (`Runaway`) : cloné une fois par modèle de monture (`run.Ghosts`, clés faibles) puis repris ; avant : `Clone` d'un modèle complet à chaque saut et `Destroy` à l'atterrissage.
- Décor (SceneryClient) : déjà en pool, aucune destruction en course (inchangé). Segments de piste : anneau de 5 emplacements, posés avant d'être visibles (inchangé).

### Animations (`AnimLod`, `AnimalAnimator`, `DeviceProfile`)
| | Avant | Après |
|---|---|---|
| Seuils 60 Hz / 20 Hz / 8 Hz sans ombre / figé | 90 / 120 / 160 studs | **70 / 100 / 120** (aucun rig animé au-delà de 120) |
| Rigs animés au plus | 30 | **20 PC, 10 mobile** |
| Rigs à 60 Hz | 16 PC, 8 mobile | **14 PC, 6 mobile** |
| Hors champ (derrière la caméra, hors écran + 25 % de marge) | animé | **figé** (la monture du joueur toujours animée) |

Budget attendu du lot « détail des animaux » (coordination) : **≤ 80 pièces et ≤ 3 500 triangles par modèle** (`AnimLod.ModelParts` / `ModelTris`), soit au plus 2 400 pièces d'animaux pour 30 sauvages ; rig lointain désactivé.

### Effets et décor
- Herbes animées (PC) : 40 → 30 touffes, 15 → 12 Hz, seulement dans le champ (160 devant, 60 derrière) ; toujours coupées sur mobile.
- Oiseaux en vol : couleur réécrite au changement de zone seulement (avant : 6 écritures de `Color` par image).
- Budgets de décor 600 / 180 et particules d'IslandFx (PC 14/s, mobile 5/s) : inchangés (déjà tenus).
- Boucles d'image client : 6 (aucune ajoutée : WildView et le compteur [Perf] utilisent la boucle d'AnimalAnimator).

### Mesures en jeu : ligne `[Perf]`
Avec `DIAGNOSTICS` (RenderDiag), une ligne toutes les 10 s pendant toute la course :
`[Perf] fps 59.6 (min 20.0) sur 5 s | sauvages 12 | rigs 9 (60 Hz 6) | pieces 410 | particules 30/s`
(fps moyen et pire image sur 5 s, sauvages animés par WildView, rigs animés et à 60 Hz, pièces de décor + horizon, particules émises par seconde). **À copier depuis l'Output et à renvoyer** (PC et téléphone).

### Non fait (volontairement)
- `StreamingEnabled` : non activé (le client lit modèles et attributs de la piste ; risque de régression sans test Studio). Le rayon par défaut (1 024) couvre l'anneau de 750 studs si l'option est déjà active dans le lieu.
- Simulation 100 % déterministe côté client (graine seule) : écartée, car WildMotion dépend de la vitesse du joueur et des autres animaux ; les instantanés à 10 Hz gardent l'autorité serveur avec un coût faible.
- Pool des étiquettes « NOUVEAU » (NewBadge : une BillboardGui par animal d'espèce nouvelle) : peu nombreuses depuis la règle « une espèce nouvelle à la fois ».

## Tests
`tests/fluidite.luau` (56 contrôles) : A (modules absents, aucun décor animal, repli lisible), B (2 par tranche, espacements, une espèce nouvelle visible, budget 30, densité), C1 (lissage pur : régularité, fidélité, réapparition, arrêt, tangage, plafond de cadence), C2 (vrai serveur : 0 PivotTo de sauvage, instantanés ≤ 2 × 12 Hz par animal, débit ÷ 3, créations, aucune destruction, Hud), C3 (AnimLod, boucles d'image, sources, herbes, oiseaux, budgets, [Perf]). `tests/lib/fakeserver.luau` compte les créations / destructions, `PivotTo`, attributs et CFrame (`world.counters`).

## À vérifier dans Studio / sur téléphone
- Les animaux glissent sans à-coups (PC et téléphone) ; pas de décalage visible entre l'animal affiché et l'atterrissage (l'affichage suit la pose serveur avec la latence, comme avant mais lissé).
- Oiseaux sauvages (vautour) : tangage et ombre au sol corrects.
- Densité : la piste n'est-elle pas trop vide ? Les trous de 90 studs gênent-ils après une colère d'éléphant/girafe ?
- Lignes `[Perf]` à relever (fps moyen/min) avant et après sur le même appareil.
