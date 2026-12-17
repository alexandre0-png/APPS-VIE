# Rodéo : implémentation des retours de test v95

Source : `Jeu-2-Rodeo-RETOURS-TEST-V95.md`. Règles : `Jeu-2-Rodeo-REGLES-DE-BASE.md`. Chaque agent complète sa section.

## Progression (R3, R6, R9 fréquence, R11, R12, enclos « ??? »)

Branche `retours-progression` (base `f36955f`). Tout vérifié par tests Lune et simulation (`tools/economy_sim.py`), rien vu dans Studio.

### R3 : monture de départ = animaux capturés seulement
- **Cause trouvée** : le tutoriel faisait lasser une espèce NOUVELLE (`Guide.LESSON_SPECIES` = Autruche, Hyène…). La capture de l'Autruche (animal scripté du tutoriel) l'ajoutait à `Variants` : le sélecteur (qui liste bien les variantes possédées) proposait donc l'Autruche dès la fin du tutoriel. Ni le profil de départ (`Profile.default` : Buffle seul), ni `ProgressionTables`, ni un sélecteur listant le catalogue n'étaient en cause. Le profil « Mode test Studio » (`StudioFallback`) est un profil neuf normal (`TestUnlockAll = false`).
- **Correction à la source** : `Guide.LESSON_SPECIES = { "Buffalo" }` ; `Guide.lessonSpecies` rend toujours le Buffle ; `Guide.validLesson` : un tutoriel en cours qui avait mémorisé une autre espèce repasse au Buffle (`Tutorial.lesson`). Le tutoriel apprend la capture sur un buffle (déjà possédé) et ne débloque aucune espèce.
- Serveur : `chooseStartMount` refuse une monture non possédée (départ sur le buffle, choix invalide effacé) ; `StartMount` (remote) vérifiait déjà la possession.
- Client : un choix absent de la liste retombe sur le Buffle (et non sur la première espèce par ordre alphabétique).

### R6 : apparition par la progression, début léger
- `SpawnProgression` : Savane niveau 1 = Buffle + Zèbre seulement (l'Éléphant passe au niveau 2) ; niveau 2 : Éléphant (300 m), Autruche (500 m), Hyène (700 m) ; niveau 3 : Girafe (1 000 m), Vautour, Flamant ; niveau 4 : Lion, Léopard ; niveau 5 : Guépard. Les niveaux se gagnent par les objectifs : une espèce apparaît par la progression (objectifs passés), plus seulement par la distance. Une île fermée ne génère jamais ses zones (`Access.config`, inchangé).
- Densité : `SpawnProgression.EarlyDensity` = ×0,8 au niveau 1, ×0,9 au niveau 2 (6 → 4,8 animaux par segment de 150 m au départ). Sans table de niveaux (outils, tests) : inchangé.
- Zoo : `Hub.penEntries` (pur, testé) : un enclos « ??? » n'est affiché que pour une espèce débloquable au niveau d'exploration actuel de son île (`SpawnProgression.discoverable`) ; les autres sont cachées. Nouveau joueur : Buffle + Zèbre « ??? » (au lieu de Buffle + Zèbre + Éléphant + Girafe). ZooDeck/BoatFactory inchangés (budgets, parcelles libres).

### R9 : fréquence des variantes (le rendu appartient à l'agent C)
- `Variants.earlyScale` : poids des variantes non communes × (0,12 + 0,88 × progression^1,5) (`GameConfig.Variants.StartScale/StartCurve`). Buffle au départ : base **86 %** (42 % avant), Insolite 8 %, Rare 5 %, Précieuse 1 %, Mythique 0,1 %. À 3 000 m : base 55 % (35 % avant). À progression pleine (6 000 m) : inchangé (base 30 %, Mythique 0,9 %).
- Niveau : `Variants.progress(..., level)` ajoute 0,03 de progression par niveau d'exploration au-delà du 1er (borne 4 niveaux).
- Introduction (complément utilisateur) : `Variants.gateFor` : tant qu'aucune île n'est terminée ET moins de 8 espèces possédées (`FullUnlockSpecies`), seules la base et la PREMIÈRE variante Insolite de chaque espèce peuvent apparaître (base 95 % au départ, aucune Rare ni mieux). Branché par `Progress.variantGate` → `Track:SetContext`.
- Première variante capturée : message unique « VARIANTE ! MÊME ESPÈCE, AUTRE PELAGE : CHAQUE VARIANTE S'AJOUTE À TA COLLECTION » (drapeau `GuideDone` « VariantIntro », `Progress.onCapture`). À la capture, pas à la rencontre (la rencontre est dans le code de capture de l'agent A).

### R11 : prix en pièces
- **Constat** : aucun achat d'ANIMAL en pièces n'existe dans le code. La boutique (`ShopUI`, onglet « Skins » = catégorie « Animaux et skins ») ne vend que des produits Robux (skins, teintes, boss) ; dans Studio, les achats Robux sont simulés et gratuits, d'où l'impression de « tout débloquer ». Produits et prix Robux : **non touchés**.
- Ce qui se débloque en pièces : les zones du bateau (`Hub.Zones`, enclos d'une nouvelle île). Coûts : Jungle 400 → **4 000**, Glacier 1 200 → **10 000**, Polaire 1 900 → **16 000**, Antique 2 400 → **24 000** (zones « bientôt » 30 000 / 70 000). En courses (gain moyen, simulation) : Jungle = ~10 courses Savane intermédiaire (398) / ~27 de débutant (146) ; Glacier = ~16 courses Montagne (630) ; Polaire = ~21 courses Neige (774) ; Antique = ~26 courses Antique (921). La zone exige toujours les 5 niveaux de son île : la capture et les objectifs restent la voie normale.

### R12 : niveaux et îles (intro raide, suite longue)
Recherche (aucun code ni asset copié) : dans Rodeo Stampede, chaque niveau du zoo demande 3 missions de course (« monter N animaux », « courir X m », « capturer »…), qui débloquent l'amélioration suivante ; 5 niveaux par île, puis le boss ; les habitats s'améliorent en pièces jusqu'au niveau 9 et font apparaître des variantes. Jeux idle/tycoon : coûts exponentiels, récompenses linéaires, premières étapes très courtes puis ralentissement (sources ci-dessous).

Choix : objectifs de la Savane 1 à 3 COURTS et clairs (capturer un buffle et un zèbre, courir 300 m, puis 500 m, puis 1 000 m), puis nettement plus longs ; toutes les îles suivantes ~×3,4 en explorations, ×3 en pièces, ×2 en explorations longues. Nouveaux seuils `Profile.RUN_DISTANCES` 300 et 500 m (compteurs additifs, anciennes sauvegardes complétées depuis le meilleur résultat).

| Île | Explorations moyennes (simulation, avant → après) | Détail après |
|---|---|---|
| Savane | 28 → **97** | niv. 1 : 2 ; niv. 2 : 3 ; niv. 3 : 7 ; niv. 4 : 23 ; niv. 5 : 60 |
| Jungle | 54 → **162** | 18 / 40 / 70 / 105 / 160 explorations cumulées |
| Montagnes glacées | 49 → **162** | 18 / 40 / 70 / 110 / 160 |
| Terrains polaires | 57 → **191** | 20 / 50 / 85 / 130 / 190 |
| Antique | 67 → **221** | 22 / 55 / 100 / 150 / 220 |

Total : ~254 → ~830 explorations (≈ 13 h → 42 h de jeu actif, 3 min par exploration). Bloc V2 de `ProgressionTables.lua` régénéré par `python3 tools/economy_sim.py --section luasync --write` (vérifié `luasync : OK`).

Sauvegardes : un niveau déjà validé (`LevelClaimed`) reste acquis (`Progress.forcedDone`) ; une île terminée reste terminée ; aucune donnée retirée. Seul un niveau en cours suit les nouveaux objectifs.

### Tests adaptés (règle changée, expliqué dans chaque test)
`guide` (leçon = Buffle), `runtime` (tutoriel sans nouvelle espèce ; profils « niveau 5 rempli » aux nouveaux chiffres ; zone Jungle 4 000), `refonteb` (Éléphant au niveau 2, Lion au niveau 4, densité de début), `courses` (tableau des variantes au départ ; l'ancien plafond « Mythique < 3× sa chance de départ » remplacé par la borne absolue < 1 % et des tests de gate), `levelsv2` / `migratedlevels` (nouveaux objectifs), `hub` / `raceislands` (coûts des zones, `Hub.penEntries`).

### Risques / à vérifier dans Studio
- Densité ×0,8 au niveau 1 : vérifier qu'on trouve toujours un animal où atterrir.
- Durée réelle des niveaux 4-5 de la Savane (60 explorations pour le 5) pour un vrai débutant qui progresse.
- `VAR` (variantes à posséder) sous le gate d'introduction : atteignable (première Insolite de chaque espèce) mais rare au départ.

### Sources
- [Rodeo Stampedia : Missions](https://rodeo-stampede.fandom.com/wiki/Missions), [Habitats](https://rodeo-stampede.fandom.com/wiki/Habitats), [Zoo Coin](https://rodeo-stampede.fandom.com/wiki/Zoo_Coin)
- [148apps : guide du zoo](https://148apps.com/news/rodeo-stampede-guide-to-running-your-zoo), [Pocket Gamer : débloquer les animaux](https://www.pocketgamer.com/rodeo-stampede/how-to-unlock-every-animal-in-rodeo-stampede)
- [The Math of Idle Games (Game Developer)](https://gamedeveloper.com/design/the-math-of-idle-games-part-i), [Idle Idol : balancing](https://gamedeveloper.com/design/balancing-tips-how-we-managed-math-on-idle-idol), [Idle Game Design Principles](https://ericguan.substack.com/p/idle-game-design-principles)
- [Pet Simulator 99 : zones payantes (bloxodes)](https://bloxodes.com/wiki/pet-simulator-99/areas) : zones achetées en pièces à coût croissant, porte de progression.

Retours sources : `Jeu-2-Rodeo-RETOURS-TEST-V95.md`. Chaque atelier complète sa section.

## Graphismes

Retour R10 (hors caméra) : « la qualité graphique des courses est moyenne ». Cible : planche `reference-rodeo/art_planche_style_cible.jpg` (style chaud et brillant, couleurs saturées douces, ombres claires, ciel bleu pâle). Aucune règle de jeu changée. **Rien n'a été vu dans Studio** : valeurs de départ à régler à l'œil.

### Rappel de la caméra de course actuelle
Pitch 60°, FOV 55, distance 50 (paysage) à 160 (portrait) : la vue est presque plongeante. On voit surtout le sol de la plaine (±40 studs), le pied et les strates des falaises, les terrasses. Le ciel, les nuages et le lointain ne se voient presque pas avec ce cadrage ; ils serviront si la caméra est abaissée (atelier caméra, R10).

### 1. Éclairage par île (`LightingProfiles.lua`, appliqué par `BiomeLighting.lua`)
Heures inchangées (figées par `tests/environment.luau`). Nouveaux champs : `ColorShiftTop` / `ColorShiftBottom` (Lighting.ColorShift_*), `Exposure` (ExposureCompensation), `SunRays { Intensity, Spread }`, `Clouds { Cover, Density, Color }` (Terrain.Clouds).

| Île | Heure | Brightness (avant) | Ambient / OutdoorAmbient | ColorShiftTop | Expo | Saturation / Contraste | SunRays | Nuages (Cover / Density) |
|---|---|---|---|---|---|---|---|---|
| Savane | 14,0 | 2,9 (2,5) | 140,126,102 / 186,170,142 | 255,232,190 (or) | 0,12 | 0,15 / 0,05 | 0,04 | 0,50 / 0,40 |
| Jungle | 11,0 | 2,6 (2,2) | 72,104,76 / 118,146,108 | 230,250,200 | 0,08 | 0,18 / 0,05 | 0,05 | 0,62 / 0,50 |
| Montagnes glacées | 9,0 | 3,0 (3,0) | 112,126,152 / 156,170,200 | 236,244,255 | 0,05 | 0,10 / 0,05 | 0,05 | 0,55 / 0,45 |
| Terrains polaires | 8,0 | 2,8 (2,7) | 132,144,172 / 176,188,214 | 255,226,214 (aube rosée) | 0,05 | 0,08 / 0,04 | 0,06 | 0,45 / 0,35 |
| Olympe | 13,0 | 3,1 (3,1) | 132,120,100 / 180,168,142 | 255,240,212 | 0,08 | 0,14 / 0,05 | 0,04 | 0,38 / 0,30 |
| Grande Muraille | 17,0 | 2,7 (2,4) | 110,108,92 / 156,150,128 | 255,210,160 (ambre) | 0,10 | 0,14 / 0,05 | 0,06 | 0,50 / 0,40 |

Ombres douces inchangées (ShadowSoftness 0,65). Hub et régions en sommeil : champs v95 neutres (aucun effet) ; au démarrage, le hub relève les valeurs du lieu (ColorShift, exposition, nuages existants) pour y revenir.

**En course** (`LightingProfiles.forRun`, plafonds `RunCaps`) : brume Density ≤ 0,06 (avant 0,04), Haze ≤ 0,2 (avant 0), toujours sous les seuils de RenderDiag (0,1 / 0,5) ; **Bloom toujours coupé** (retour v80 « c'est flou ») ; exposition ≤ 0,25 ; SunRays ≤ 0,08. Correction jamais négative ni éclaircissante.

**Repli mobile** (`forQuality(p, true)`) : ni Bloom, ni SunRays, ni nuages (l'effet SunRays et l'objet Clouds ne sont même pas créés sur mobile) ; la lumière (Brightness, teinte, exposition, saturation) reste identique au PC. RenderDiag ne signale pas les rayons discrets du jeu (`WildRushSunRays`, intensité ≤ 0,1).

### 2. Sol, falaises, lointain (`Scenery.lua`, `SceneryClient.lua`)
- **Bordures herbeuses** (`Verge`) au pied de chaque tranche de falaise (3,2 studs de large, dessus à 6 cm, toujours devant le mur : vérifié géométriquement), couleur `Ground.Verge` de l'île (savane : vert herbe 150,168,82).
- **Traces de galop** (`Trail`) : deux bandes de terre tassée (couleur `Dark` du sol) au ras du sol (2,5 cm), 2 par segment sur PC.
- Taches d'herbe 3 → 4 par segment, détails minuscules (cailloux, touffes) 4-6 → 8-12 (PC).
- **Lointain** (`Scenery.farLands`) : plaine basse au-delà des falaises (|x| ≥ 148, dessus à y = 9, sous le sommet le plus bas des falaises), dalles de 190 studs (jamais « géantes » pour RenderDiag), 4 par côté (PC) / 3 (mobile), et 8 collines (PC seulement). Objets ancrés dans le monde et recyclés (`Scenery.wrapZ`) : déplacés seulement quand ils sortent de la fenêtre, donc aucun coût par image. Couleurs mêlées à 25 % à la teinte des montagnes de l'île (perspective atmosphérique sans brume).

### 3. Densité et variété (modèles Blender approuvés)
- Plaine hors couloirs 2-3 → 3-4 objets par côté (PC) ; terrasses 0-1 → 1-2 objets par côté. Mesure (6 îles × 6 graines × 25 segments) : plaine 4,9 → 6,8 objets/segment, sommets 0,9 → 3,0, détails 5,0 → 10,0.
- Nouveaux emplois de modèles approuvés : savane (buissons `bush`, acacias sur les terrasses, plus d'herbes `grass_tuft`), jungle (herbes `grass_tuft`, palmiers `palm` sur les terrasses), Olympe (maquis `bush`, cyprès `pine`), Grande Muraille (buissons `bush` sur les terrasses). Garde-fous inchangés : rien dans un mur, rien dans la zone de jeu, aucune collision, `AssetGauge.guard` à la pose.
- **Plafond d'accents** (`Scenery.MaxAccents = 5`) : props, tuiles, termitières et cerisiers isolés restent ≤ 5 par segment (la plaine plus dense reste sobre ; `tests/art_pose.luau` inchangé).

### 4. FX de course (`IslandFx.lua`)
- Poussière de galop (traînée de cubes de `FlightFX`) teintée selon l'île : sable doré, terre de jungle, neige, marbre, pierre. Réserve inchangée (24 cubes).
- Météo d'ambiance : **un seul** émetteur de particules (textures fournies par Roblox) sur une plaque invisible au-dessus et devant le cavalier, coupé hors course : pollen (savane), feuilles (jungle), neige (glacier, polaire), pétales (Olympe, Grande Muraille).

| Île | Type | Débit PC / mobile (/s) | Particules vivantes max PC / mobile |
|---|---|---|---|
| Savane | pollen | 4 / 1,6 | 24 / 10 |
| Jungle | feuilles | 6 / 2,4 | 36 / 15 |
| Montagnes glacées | neige | 10 / 4 | 60 / 24 |
| Terrains polaires | neige | 13 / 5 | 78 / 30 |
| Olympe | pétales | 3 / 1,2 | 18 / 8 |
| Grande Muraille | pétales | 5 / 2 | 30 / 12 |

Budgets : PC ≤ 14 particules/s, mobile ≤ 5/s (×0,4), vie ≤ 6 s.

### 5. Budgets de pièces
| | PC (High) | Mobile (Low) |
|---|---|---|
| Budget total | **600** (avant 400) | 180 (inchangé) |
| Horizon + lointain | 32 + 24 = 56 | 15 + 6 = 21 |
| Pièces par segment (moyenne mesurée) | 122 (avant 86) | 38,5 (avant 35) |
| Pire fenêtre (4 segments) + horizon | 544 + 56 = 600 | 156 + 21 = 177 |

Débits de construction inchangés (25 / 12 pièces par image). Sur mobile, les bordures prennent une partie du budget des cailloux (détails 2,5 → 1,2 par segment).

### Tests
`tests/graphismes.luau` (235 contrôles) : bornes d'éclairage par île, plafonds de course sous les seuils de RenderDiag (verdict simulé), repli mobile, FX (débits, particules vivantes, textures), budgets de pièces, bordures et traces (plates, hors des murs), lointain (hors falaises, sous leur sommet, non géant, continu, ancré), plafond d'accents, variété de modèles, branchements dans les sources client. Valeurs épinglées mises à jour (et dites) : `tests/environment.luau` budget PC 400 → 600 ; `tests/runtime.luau` Brightness savane 2,5 → 2,9.

### Contrôle visuel hors Roblox
Rendu Blender (EEVEE, boîtes du plan pur `Scenery.segmentPlan` + `farLands`, caméra pitch 60° / 50 studs et 35° / 90 studs) : bordures vertes nettes au pied des falaises, traces et fissures lisibles, lointain blanc/olive qui ferme le vide derrière les terrasses quand la caméra est basse. Ce rendu n'a ni l'éclairage Roblox, ni les modèles approuvés, ni les particules : il ne remplace pas Studio.

### Risques / à vérifier dans Studio
- Rien n'a été vu en jeu : exposition + teinte + saturation peuvent sur-éclairer le sable de la savane ; baisser `Exposure` en premier.
- Particules : taille et lisibilité depuis la caméra plongeante (0,6 à 1 stud), texture `smoke_main.dds` pour feuilles et pétales (taches douces, pas de vraies feuilles).
- Nuages et lointain invisibles avec le cadrage actuel (pitch 60°) ; utiles seulement si la caméra s'abaisse.
- Les modèles approuvés coûtent leur vrai nombre de pièces côté client (≤ 8) : le budget réel peut couper quelques détails de plus que l'estimation.

# Jeu 2 Rodéo : implémentation des retours de test v95

Source : `Jeu-2-Rodeo-RETOURS-TEST-V95.md`. Plusieurs agents travaillent en parallèle ; chaque lot complète sa section.

## Interface (R4, R9 visibilité, R11, guidage)

Branche `retours-interface` (base f36955f). Aucun produit, prix ou publication touché.

### R11 : croix de la boutique (cause trouvée)
- Le ScreenGui `WildRushUI` est créé par `Instance.new`, donc en **ZIndexBehavior Global**. Le panneau de la boutique est à ZIndex 21 ; sa croix, son titre et les boutons du pied restaient à ZIndex 1 et étaient **dessinés derrière le panneau**. Même défaut dans `HubPanel` (panneau à 8, croix à 1).
- Nouveau module `ZStack` (pur) : chaque descendant reçoit un ZIndex >= parent + 1 (les valeurs plus hautes, comme la fenêtre de confirmation, sont gardées) ; passe immédiate et suivi `DescendantAdded`. Branché sur ShopUI, HubPanel, MissionsUI, CrateUI et les cartes du guide.
- Boutique : croix « Close » de 52 px (image `croix` UIImageKit, sinon « X »), ferme via `hubState.closePanels()` (contrôles du bateau resynchronisés).
- Caisses (CrateUI) : croix en haut à droite en plus de FERMER. Carte (MapUI) : image `croix` si approuvée, sinon les deux barres. Zoo, Album, Missions : croix déjà présentes, vérifiées.
- Échap (clavier) ferme le panneau ouvert ; B de manette déjà géré par PadNav ; Échap / B passent aussi une carte du guide. Roblox peut ouvrir son propre menu sur Échap : le panneau est fermé dans tous les cas.

### R9 : variantes visibles
Chaîne vérifiée : `Variants.pick` → `spec.Variant` → recoloration serveur → réplication de `Part.Color`. Aucun script client ne réécrit les couleurs (ni AnimalAnimator, ni RideFX, ni AssetLoader/PartColor côté client) ; la logique pure des palettes était correcte et testée. Causes réelles ou probables corrigées :
1. **Zoo** : les enclos montraient toujours l'espèce de base (`BoatFactory.zooAnimal` sans variante). Désormais la variante la plus rare possédée (`Variants.bestOwned`), recolorée comme en course.
2. **Album** : l'aperçu mélangeait 50 % de la couleur principale (peu lisible) et utilisait l'image plate de l'espèce (base) même pour une variante. Désormais `VariantPalette.recolor` (couleurs exactes) et aperçu 3D dès qu'une variante non Base est possédée.
3. **« Tournent sur elles-mêmes »** : (a) les vignettes de l'album tournaient toutes en continu (0,5 rad/s) ; désormais immobiles, seule la fiche tourne lentement (0,25 rad/s) autour du centre de la boîte ; (b) au zoo, le cap était dérivé d'un déplacement minuscule dans un petit enclos (tours complets sur place) ; nouveau `HubScene.wanderStep` : cap seulement si l'animal avance vraiment, rotation ≤ 2,2 rad/s, immobile dans un enclos trop petit.
4. **Robustesse course / monture** : point d'entrée unique `AssetLoader.applyVariant` → `VariantPalette.recolor` : palette V5 par pièce ; si aucune pièce ne correspond, reconnaissance par la **couleur** (nom sans « __RRGGBB » après import) ; sinon recoloration générique ou teinte de repli. Texture importée (TextureID, SurfaceAppearance) retirée sur une variante non Base (elle masquerait `Color`). Attribut `VariantParts` et ligne `[Variant] id pieces=n mode=…` sous DIAGNOSTICS pour vérifier en Studio.
- Album : toutes les espèces (silhouette « ? » si non découverte) ; fiche avec **toutes les variantes** de l'espèce (pastilles de couleur, silhouette « ? » sinon, clic = aperçu), un seul compteur « Variantes n/m », badge simple Rare / Épique / Légendaire et légende courte.
- Sélecteur de monture : variante en simple pastille de couleur à côté du nom.
- Première variante capturée : carte d'explication une seule fois par profil (drapeau `VariantIntro`).
- Note : « trop de variantes dès le début » relève des poids d'apparition (lot progression), non modifiés ici.

### R4 : interface allégée et guidage
- `HudLayout.hub` : mode **compact** si le petit côté ≤ 500 px : tuiles 44 à 54 px (au lieu de 72), logo masqué ; cibles ≥ 44 px, aucun chevauchement (tests). Panneaux : déjà un seul à la fois (`openPanel` ferme les autres).
- **Tracker d'objectif** toujours visible (bateau et course), une ligne courte : « Objectif : Capture 1 animal 0/1 ! » ; priorité recette du zoo > mission à réclamer > caisse > objectif de niveau > « fais une course ». Le bouton utile **pulse** (contour jaune) : JOUER au début, ZOO quand la recette attend, etc. Place : au-dessus du sélecteur (portrait), à côté de JOUER (paysage), ou partagé avec la ligne de message sur petit paysage tactile ; en course, la ligne libre sous la distance.
- **Accueil des menus** (`HubGuide` pur + `HubGuideUI`) : 7 cartes courtes (Jouer, Zoo, Carte, Missions, Boutique, Album, Pièces / « + »), une à la fois, Suivant / Passer, anneau sur le bouton expliqué, carte jamais sur la cible. Proposé après le tutoriel de course, au bateau, sans panneau ouvert. **Une seule fois par profil** : drapeau `MenuIntro` dans `profil.Tutorial.Flags` (champ et sauvegarde existants, aucun nouveau DataStore) ; remote `Guide` : `Flags` (lecture) et `Seen` + nom autorisé (`MenuIntro`, `VariantIntro` seulement ; aucune récompense, aucune étape). Bouton « ? Aide » en haut à droite du bateau pour les revoir. Tutoriel de course (3 bulles) inchangé.
- Inspiration (recherche web, rien copié) : dans les runners à zoo du genre, l'écran du zoo est l'accueil, un seul gros bouton de course, réglages et missions regroupés, une information à la fois.

### Tests
- `tests/interface.luau` (≈15 300 vérifications) : chaque variante non Base de chaque espèce des manifests V5 (base + félins) recolore ≥ 1 pièce (palette V5 utilisée), y compris noms sans suffixe ; repli générique ; bestOwned ; album (toutes espèces, toutes variantes, badge, compteur) ; cap lisse du zoo ; ZStack ; croix de chaque panneau ; Échap ; bateau compact sur 8 écrans × tactile ; tracker et cartes sans chevauchement ; drapeaux d'interface.
- `runtime.luau` : drapeaux serveur (Flags / Seen, nom non autorisé ignoré, sauvegarde dans Tutorial.Flags) ; client : tracker, « ? Aide », accueil montré puis Passer → `Seen MenuIntro`.
- Tests adaptés (pas affaiblis) : `art_animaux_base` (branchement via `applyVariant`), `zoodeck` (wanderStep → wanderIn), `assetgauge` (zooAnimal avec variante), `runtime` album (buffle doré = aperçu 3D recoloré ; image plate vérifiée sur le zèbre de base), `artwiring` (logo masqué en mode compact : seuil 8 → 6 écrans, la pile commence au tracker).

### À vérifier dans Studio
Rendu réel des couleurs de variante (lire `[Variant] … pieces=n` : n = 0 signalerait un import sans noms ni couleurs reconnues), croix de la boutique visible, lisibilité du tracker et des cartes sur téléphone, Échap face au menu Roblox.

# Jeu 2 : Rodéo — implémentation des retours de test v95

Source : `Jeu-2-Rodeo-RETOURS-TEST-V95.md` (retours utilisateur du 2026-12-13). Règles : `Jeu-2-Rodeo-REGLES-DE-BASE.md` (prime). Branche `retours-course` (base f36955f).

## Course (R1, R2, R7, R8, R10 caméra)

### R1 : animaux sauvages plus rapides
- `WildMotion.CONFIG.FracMin/FracMax` : 0,10/0,30 → **0,20/0,45** de la vitesse du joueur. La dérive naturelle (sinusoïde 1,2-3,5 studs, 3,5-7 s), la séparation et le contournement des obstacles ne changent pas.
- Référence : `audit-final/J-mesures-videos-reference.md` §3.3 : 10-30 % mesurés de façon indirecte, ±50 % relatif (buffle ~6 m/s, éléphant ~9 m/s pour un cavalier à 16-34 m/s) ; 20-45 % reste dans la fourchette haute.
- Conséquence : les animaux sont rattrapés moins vite (le cavalier gagne 55-80 % de sa vitesse sur eux, au lieu de 70-90 %). Le bot du banc `runtime.luau` saute maintenant à moins de 26 studs de l'animal (avant 30). C'est un réglage du bot : ses assertions ne changent pas.

### R2 : le saut n'arrête plus le joueur
| Réglage (`GameConfig.Flight`) | Avant | Après |
|---|---|---|
| Décroissance en l'air | ×0,75/s sans plancher | ×0,75/s jusqu'à **80 %** (`AirFloor`) |
| Plancher absolu en l'air, freinage compris | aucun | **75 %** de la vitesse d'avant-saut (`AirMinFrac`) |
| Freinage au-dessus d'un animal | ×0,35 toutes les 0,2 s, jusqu'à 6 % (presque l'arrêt) | ×0,85 toutes les 0,2 s, jusqu'à **75 %** |
- Cause de l'arrêt et de l'exploit « je saute, j'attends » : au-dessus d'un animal (ou de plusieurs côte à côte), le freinage ramenait le cavalier à 6 % de sa vitesse, et les sauvages, réglés sur la vitesse du joueur, ralentissaient avec lui. Toute la scène s'arrêtait donc pendant le vol.
- Le vol reste borné : `Duration` ≤ AirMax × 1,5 + Grace. Après ce délai, on tombe (« Missed » = défaite, règle de l'utilisateur), sauf pendant la protection de départ ou de revive (3 s), dans le tutoriel, et lors d'une projection par la colère. Dans ces trois cas, le joueur est remis en selle à au moins 75 % de sa vitesse.
- La monture quittée s'arrête toujours (règle de base R6). C'est un simple visuel (fantôme), elle ne bloque rien.
- Vitesse nulle exploitable, cas par cas : Taming (aucun effet sur la vitesse) ; ProtectRamp (35 % → 100 % en 3 s) ; pause solo (gel volontaire, 3 par course, reprise automatique après 120 s, refusée en vol). Seul le tutoriel ralentit volontairement la monture à son plafond d'étape.
- Tests : `tests/sautattente.luau`, vrai serveur sur faux runtime :
  - sauter et attendre sur une piste vide finit par une défaite (Missed), même en commençant pendant la protection ;
  - une rangée de 5 animaux côte à côte sous l'arc ne fait jamais descendre la vitesse sous 75 %, et le cavalier avance à chaque image (sur la base f36955f, le minimum mesuré était 6 %) ;
  - un bot qui ne fait que sauter et attendre au milieu des animaux finit par perdre.
- `flight.luau` et `saut.luau` sont adaptés à la nouvelle règle : les anciennes assertions « presque l'arrêt » et « vitesse finale < 80 % » sont remplacées par « ≥ 75 % ».

### R7 : cercle de capture pour une espèce déjà possédée
- Aucune condition « nouvelle espèce » dans le code :
  - côté serveur, `finishCapture` lance toujours `Capture.start` et envoie `Mounted` avec `TameTime` ;
  - côté client, `Mounted` lance toujours `TameRing:Start`.
  
  Vérifié sur le vrai serveur (`tests/captureconnue.luau`) : un buffle de base déjà possédé donne le même `Mounted`, le même cercle (3 s) et un `Captured` avec New = false.
- Cause probable de l'impression : rien ne se voyait à la fin d'une capture déjà possédée. L'annonce 3D était réservée aux variantes Rare et plus, et le toast « NOUVELLE ESPÈCE » aux nouveautés. De plus, la piste du cercle était gris foncé, fine et presque au ras du sol.
- Correctifs :
  - annonce « CAPTURÉ ! » à **chaque** capture (`RaceFX.announceText` ; la rareté s'affiche à partir de Rare) ;
  - cercle plus épais (0,6 stud, boss 0,8), posé à 0,3 stud du sol, avec une piste claire (235, 235, 225) visible dès l'atterrissage.
- La récompense de collection (Dex, variante, XP) reste réservée aux nouveautés, comme avant.
- Studio requis : vérifier que le cercle se voit bien sur chaque biome.

### R8 : zone grise en rejouant vite
- Cause **non établie sans Studio**. Ce qui est vérifié (`tests/runreveal.luau`, vrai serveur) : au moment où `RunStarted` part, la nouvelle piste est déjà dans la scène (dossier parenté, sol sous le cavalier, monture). C'est vrai après un REJOUER immédiat comme après « zoo → JOUER » rapide. Le serveur n'envoie donc pas le départ avant la piste.
- Hypothèses côté client :
  - la piste réapparaît d'un coup (dossier re-parenté au départ) et met du temps à être répliquée, pendant que la caméra est déjà placée ;
  - un voile de transition (couleur ciel grisée) est resté posé.
- Correctifs de robustesse :
  - `RunReveal` (pur) avec `HubZoo.revealRun` : au `RunStarted`, le voile reste posé jusqu'à ce que le client voie le sol de la nouvelle piste sous le cavalier **et** la monture, avec un minimum de 0,1 s et un maximum de **1,5 s**, puis il s'efface en 0,45 s ;
  - chien de garde : aucun voile plein écran ne survit à son échéance (voile du canon : 5 s). Un retrait forcé est journalisé `[RenderDiag] voile retire de force : phase=… tenu=…`.
  - `RenderDiag` :
    - nouvelle ligne précoce à 0,12 s après le départ ;
    - champ `lookhit=` : pièce visée par l'axe de la caméra, ou `sky` ;
    - verdict `GREY:NO_GROUND` (la caméra ne vise que le ciel ou le brouillard) et `GREY:NO_TRACK` (aucune pièce de piste près de la caméra) ;
    - les verdicts existants `OCCLUDED_BY:<nom>` et `UI_OVERLAY:<nom>` donnent toujours le nom de la pièce ou du cadre en cause.
- À faire dans Studio : rejouer vite trois fois, puis relever les lignes `[RenderDiag]`. Si le gris persiste : `t=0` avec `GREY:NO_TRACK` indique une piste en transit ; `UI_OVERLAY:` indique un cadre (son nom est donné) ; une ligne « voile retire de force » indique un voile oublié.

### R10 : caméra de course
- Sources consultées (recherche web 2026-12-13, aucun code ni asset copié) :
  - fiche Gamepressure : « action presented in isometric projection » ;
  - test Multiplayer.it : « visuale isometrica » ;
  - fiche growa-garden.io : « viewed from an isometric angle… a slightly raised angle » ;
  - test TouchArcade : les animaux « stampede up the screen », donc caméra derrière le cavalier, la course monte vers le haut de l'écran ;
  - impressions 0 % Imagination : « always viewing it from an angle » ;
  - mesures de deux vidéos de référence (`audit-final/J` §2) : pitch ~45° ±8°, cavalier à ~0,55 de la hauteur d'écran, ~45-60 m visibles devant et ~20 m derrière, environ 15 largeurs de cavalier en largeur, perspective modérée, caméra sans tangage pendant les sauts.
  - Le wiki fandom n'était pas joignable depuis la session (domaine non autorisé).
- Valeurs (`CameraRig`) :

| Grandeur | Avant | Après | Référence |
|---|---|---|---|
| Élévation (`PitchDeg`) | 60° | **52°** | ~45° ±8° |
| Cavalier à l'écran (`RiderScreenY`) | 0,68 | **0,55** | 0,50-0,62 |
| FOV vertical | 55 | 55 (inchangé) | perspective modérée |
| Recul de course (`RaceZoomOut`) | ×1,12 | ×1,12 (inchangé) | règle R11 |
| Visible devant / derrière (portrait 390×844) | ~179 / ~45 studs | **~188 / ~64 studs** | ~140-190 / ~62 (1 m ≈ 3,1 studs) |

- Stabilité inchangée : filtre `CameraStabilizer`, cap fixe, pas de tangage pendant les sauts, distance recalculée selon l'écran (portrait : largeur visible ; paysage : `MinDistance`).
- Tests mis à jour :
  - `vuev3` : élévation dans la plage 45 ± 8, cavalier à 0,55 ;
  - `renderdiag` : cavalier « mi-hauteur ou dessous » au lieu de « tiers inférieur ».
  - `difficulte` reste vert : la profondeur visible passe de 179 à 188 studs (borne du test : 200). La simulation du bot humain est inchangée (5/12 morts avant 5 000 m).
- Non repris : le décalage latéral de la référence (cavalier dans le tiers gauche pour garder une courbe dans le cadre), car notre couloir est droit.
- Risques :
  - avec une caméra plus basse, un grand arbre juste derrière le cavalier peut le masquer en partie (`OCCLUDED_BY` le signalera) ;
  - à juger sur un vrai téléphone.

### Vérifications
`tools/run_tests.sh` rc=0 (aucun « ECHEC »), `stylua --check src` propre, `rojo build default.project.json` OK. Rien n'a été vu dans Studio.

## Audit d'intégration v97 (branche audit-v97, base da29fe7)

Tests Lune seulement (`tests/auditv97.luau`), rien vu dans Studio.
- **Trous entre animaux** (200 graines, piste réelle avec obstacles) : avant, Savane niveau 1 : 11 % des écarts > 60 studs, pire 192 (même au niveau 5 : pire 160). `Spawner` ajoute après le placement normal un animal solitaire au milieu de tout trou > `MaxGap` = 55 (au plus 4 par segment, budget `MaxPerSegment` 8 respecté, animaux déjà planifiés inchangés). Après : pire 56-58 studs aux niveaux 1, 2, 5 ; premier animal ≤ 28 studs. Coût : ~+20 % d'animaux au niveau 1 (4,8 → ~5,8 par segment, toujours moins qu'au niveau 5). Îles tardives à 8 animaux par segment : quelques trous restent (pire ~96, < 0,1 %).
- **Variante d'introduction** : la carte « première variante » (HubGuideUI) ne s'affichait jamais (captures reçues en course, comparaison faite seulement au bateau) ; elle est maintenant proposée au bateau (`guideSync`). Le doublon serveur (message en course + écriture dans l'ancien champ `GuideDone`) est retiré : seule écriture, `Tutorial.Flags`.
- La carte du guide (voile plein écran Active, ZIndex 70) est fermée au départ d'une course.
- `Variants.pick` : sans aucun poids, renvoie la base (avant : la dernière variante, la plus rare).
- Sauvegardes v93 : compteurs de distance monotones (300 m / 500 m hérités du compteur 1 000 m au lieu de 1).
- Requires morts retirés (`Hub` au serveur, `ZooData` et `ShopCatalog` en double dans ZooService). Serveur : 166 locales racine.
- Non corrigé (préexistant, sans effet) : évènements `Brake` et `TrackZone` envoyés sans gestionnaire client.
