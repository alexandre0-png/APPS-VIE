# Réalisme visuel (branche `claude/ski-realisme`)

État : code écrit, tests Lune verts, textures et ciels téléversés. **Rien n'a tourné dans Studio.** Les rendus cités sont des rendus
hors moteur (numpy, Blender) ; ils ne prouvent pas l'aspect en jeu.

## 0. Les 12 techniques demandées et leur équivalent Roblox (2026-12-29)

| # | Technique | Dans le jeu | État |
|---|---|---|---|
| 1 | Matériaux PBR | 23 `MaterialVariant` (albédo, normale, rugosité, métal), modèles, terrain et pièces simples (`Config/Terrain.PartVariants`) | fait |
| 2 | Normal mapping | carte normale de chaque variante ; rameaux des sapins | fait |
| 3 | Alpha mapping | rameaux de sapins découpés par la transparence de leur texture (`SurfaceAppearance`) | fait (22 conifères, § 8ter) ; mélèzes, pins nains et buissons au lot 2 |
| 4 | Shadow mapping | éclairage Future, ombre portée par une seule pièce par modèle | fait |
| 5 | Éclairage par image | ciels cubemap par ambiance, reflets d'environnement du moteur (`EnvironmentSpecularScale`) | fait |
| 6 | Matériaux émissifs | fenêtres, lampadaires, guirlandes allumés la nuit seulement | fait |
| 7 | Réflexions planaires | **aucun équivalent connu dans Roblox** : la glace, la patinoire et les vitres reflètent le ciel (`Reflectance`), pas les bâtiments | limite du moteur |
| 8 | Particules | neige, fumée, gerbes de ski, avalanche, feu (textures dédiées) | fait |
| 9 | Vernis | coque laquée des skis, planches et casques, carrosseries (`Ski_Peinture` + `Reflectance`) | approché : pas de couche de vernis séparée dans Roblox |
| 10 | Lumière volumétrique | `SunRays` + `Atmosphere` (brume, halo) par ambiance | approché : pas de vrai volume |
| 11 | Textures photoréalistes | cartes 1024², tuiles calées en studs | fait |
| 12 | Effets sonores | 35 sons (glisse, vent, remontées, village, bataille) | fait |

« Fait » = présent dans le jeu et contrôlé hors Studio. L'image rendue par Roblox n'a pas été vue.

## 1. Diagnostic : ce qui faisait « jouet »

| # | Cause | Mesure | Poids visuel |
|---|---|---|---|
| 1 | Aucune texture nulle part : 765 pièces de modèles en aplat `Plastic` teinté par le suffixe `__RRGGBB` | 0 carte PBR en jeu | très fort |
| 2 | Terrain : 3 matériaux (Snow, Glacier, Rock) aux textures d'origine, pistes en zébrures neige / glace craquelée | 0 `MaterialVariant`, 0 `SetMaterialColor` hors neige | très fort |
| 3 | Relief lisse hors piste : champ de hauteur à grande échelle seulement | aucun détail sous ~100 studs | fort |
| 4 | Ciel par défaut de Roblox, aucun massif lointain | `SkyTextures = {}` | fort |
| 5 | Arbres : plaques empilées, une seule teinte par essence | Tree_Spruce_D : 6 872 triangles, 1 vert | fort |
| 6 | Fenêtres orange vif en plein jour (couleur de nuit visible le jour) | toutes les pièces `Fenetres__*` | moyen |
| 7 | Roche répartie par la seule pente, identique sur toutes les faces | seuil unique 38° | moyen |
| 8 | Neige d'un blanc uniforme, sans grain ni reflet | 1 couleur | moyen |

La lumière (6 ambiances, Future, Atmosphere, post-traitements) était déjà réglée par ambiance : elle n'est pas la cause principale.

## 2. Plan, par impact décroissant

1. **Matériaux PBR partout** (terrain et modèles) : lot 1 (terrain) et lot 2 (modèles). Fait.
2. **Terrain** : mélange par pente, exposition au vent et altitude ; relief fin hors des zones jouables ; damage visible. Fait.
3. **Ciel** : cubemap par ambiance avec massifs lointains. Fait (alignement à confirmer en Studio).
4. **Végétation** : nouveaux conifères, variation de teinte. Teinte faite ; modèles : lot 3.
5. **Détails** (neige sur les toits, fumées, givre, traces) : lot 3, selon le budget.

## 3. Comment les textures arrivent en jeu

Un script de jeu ne peut pas écrire les cartes d'une `MaterialVariant` ni d'une `SurfaceAppearance` (sécurité Plugin). Seul le fichier de
place le peut. Chaîne retenue :

1. `assets/src/make_materials_pbr.py` génère 22 jeux de cartes (23 variantes : la roche sert deux tuiles) 1024² tuilables (albédo, normale OpenGL, rugosité, métal pour 2), déterministes.
2. `assets/src/pbr_upload_ski.py` les téléverse (images privées, propriétaire 11905484366) et écrit `assets/textures_pbr/ids.json`.
3. `assets/src/gen_material_project.py` écrit `default.project.json > MaterialService` à partir de `Config/Materials.luau` et des ids
   (`--check` vérifie que le projet est à jour ; `tests/decor_materials.luau` le vérifie aussi).
4. En jeu : `MountainBuilder.applyVariants()` pose `MaterialService:SetBaseMaterialOverride` pour le terrain (attribut
   `Workspace.TerrainVariants` = nombre posé) ; `DecorLoader.dress` pose `Material` + `MaterialVariant` sur chaque pièce de modèle.

Les variantes se projettent en studs (`StudsPerTile`) : aucun UV n'est requis sur les modèles. Les albédos sont clairs et peu saturés,
la couleur vient de `Part.Color` et de `Terrain:SetMaterialColor` : une seule texture sert toutes les teintes.

Repli : variante absente ou échec → le matériau de base de Roblox reste, avec la teinte ; nom de pièce hors convention ou clé inconnue
→ pièce inchangée (aplat d'avant).

Effet de bord voulu : l'override de base touche aussi les pièces sans variante du même matériau (neige des toits = `Ski_Poudreuse`,
patinoire = `Ski_Glace`, allées du village en `Slate` = `Ski_Schiste`).

## 4. Terrain

Tout est dans `Config/Terrain.luau`.

| Matériau | Variante | Usage | Couleur |
|---|---|---|---|
| Snow | Ski_Poudreuse | hors-piste, toits | 236, 241, 248 |
| Limestone | Ski_Damee | passe de dameuse A (velours côtelé, stries le long de Z) | 231, 237, 246 |
| Glacier | Ski_DameeDure | passe de dameuse B (damé dur, plaques) | 214, 228, 243 |
| Ice | Ski_Glace | glace vive au-dessus de 560 studs, sur pente raide | 168, 205, 230 |
| Rock | Ski_Roche | gneiss fracturé, pentes > 38° | 104, 100, 96 |
| Slate | Ski_Schiste | parois > 62° | 66, 68, 74 |
| Ground | Ski_Eboulis | éboulis sous 330 studs, sur pente raide | 96, 84, 70 |

- **Physique de glisse inchangée** : `GlisseConfig.materialSnow.Limestone = "damee"` (même neige que l'ancienne bande Snow), Glacier inchangé.
- **Exposition** (`Shade.windDeg = 290`, `windShift = 6`) : face au vent, la roche perce dès 32-34° ; sous le vent, la neige tient jusqu'à 44°.
  Plancher `minBare = 34°` : jamais de sol nu sur une pente skiable (maximum 31°). Appliqué seulement en terrain libre (`free ≥ 0,5`).
- **Relief fin** (`WorldField.Relief`) : congères alignées sur le vent (±2,4), bosses (±1,1), combes (±6) et arêtes (±3,5) loin des pistes.
  Nul à moins de 12 studs de toute zone jouable (pistes, plateaux, village, sentiers, couloirs de remontée), raccord sur 36 studs.
  `tests/terrain_realism.luau` vérifie sur plus de 800 points que les hauteurs jouables sont identiques au bit près avec et sans relief.
- **Stries de damage** : 17 pistes sur 18 descendent vers +Z (±11°), la texture est donc alignée sur Z monde. Si les stries apparaissent
  en travers en Studio : `Terrain.Variants.Limestone = "Ski_Damee_T"` (même texture tournée de 90°, déjà téléversée et déclarée).

## 5. Matériaux des modèles

`Shared/DecorMaterials.resolve(modèle, pièce)` : règle sur la clé du nom `Clé__RRGGBB`. 763 pièces sur 765 habillées (les 2 autres : `Lueur`,
laissées à NightLights).

| Clé | Rendu |
|---|---|
| Murs de teinte bois | `Ski_Rondins` (Chalet_, Mazot_, Ecole_) ou `Ski_Bardage` |
| Murs gris | `Ski_Crepi` |
| Soubassement, cheminée, marches | `Ski_Pierre` |
| Toit brun / gris / gare | `Ski_Bardeaux` / `Ski_Lauze` / `Ski_Tole` |
| Volets, balcons, portes, chevrons | `Ski_BoisVieux` |
| Pylônes, câbles, rails | `Ski_Acier` ; béton `Ski_Beton` ; galets `Ski_Caoutchouc` |
| Carrosseries, balises, bandes | `Ski_Peinture` |
| Troncs / feuillage | `Ski_Ecorce` / `Ski_Aiguilles` |
| `Fenetres` | verre sombre (46, 58, 76), réflectance 0,4 : fin de l'aplat orange de jour ; la nuit, NightLights repasse en Neon chaud |
| `Vitre` (cabines) | verre, transparence 0,35 |

Forêt : 4 teintes par essence (`Materials.ForestTint`, ±14 % de clarté, dérive chaude 5 %), tirage uniforme par hachage de position, sans instance de plus.

Fenêtres la nuit : `AmbienceCore.windowWarmth` rend la teinte chaude dès le coucher (niveau 0,6 → 90 % de chaud) ; la réflectance est coupée pendant l'allumage puis restaurée.

Coupe-circuit : `Terrain.UseVariants = false` (terrain et pièces sans variante retrouvent l'aspect d'origine) ; `Ambiences.SkyTextures = {}` après le bloc généré (ciel par défaut).

## 5bis. Retouches après lecture des planches Blender

- Noms de pièces : suffixe de matière facultatif accepté (`Murs__D2B48C__rondins`, nom d'objet réel des FBX) et tirets admis (`Garde-corps`), dans `DecorMaterials.parse` et `DecorLoad.parseColor`. Le nom exact des MeshPart après import Roblox n'a pas pu être vérifié : les deux formes sont gérées.
- Tuiles : rondins 6 → 10 studs (rangs calés sur les bouts de rondins en volume), acier 6 → 3, laque 6 → 12, aiguilles 5 → 2,5 ; rochers : variante `Ski_RocheBloc` (tuile 9, la roche du terrain reste à 24).
- Vitrages : baies des gares traitées comme les fenêtres (verre sombre) ; vitres de cabine en verre fumé, transparence 0,6.
- Restent « jouet » d'après les planches : dalle de neige uniforme qui masque les toits (géométrie des modèles), rouges très saturés des pylônes et cabines (couleur du FBX), arbres (lot 3).

## 6. Ciel

Six cubemaps (36 faces JPEG 1024², `assets/sky/`, source `assets/src/make_sky.py`), une par ambiance, avec chaîne de sommets enneigés
à l'horizon. Ids dans `Config/Ambiences.SkyTextures`.

Rendu : une image équirectangulaire par ambiance, projetée sur les 6 faces (coutures exactes par construction). Convention des faces
(vues de l'intérieur, non miroir, repère Roblox) : Ft regarde −Z (droite = +X), Bk +Z (droite = −X), Rt +X (droite = +Z), Lf −X
(droite = −Z), Up +Y (bas de l'image contre Ft), Dn −Y (haut de l'image contre Ft). Les sources publiques se contredisent sur cette
convention : elle est vérifiée par calcul (appariement des 12 arêtes), pas dans le moteur. Halo du couchant peint vers −X (face Lf).
Le soleil et la lune du moteur sont conservés (aucun disque peint). Le haut du ciel est symétrique en azimut, donc les faces Up et Dn
restent justes quelle que soit leur rotation. `Ambiences.SkyYawDegrees` tourne le ciel (lacet) pour aligner le halo du couchant sur le
soleil du moteur : **à régler en Studio**.

**Ciels v2 (2026-12-29)** : la première chaîne lointaine avait des sommets coupés à plat (deux plafonnements dans `make_sky.py`) et, au couchant, une brume jaune unie. Refaite : arêtes et pics inégaux, plus de neige, brume du couchant sobre. 36 faces téléversées ; les anciens identifiants restent dans `assets/sky/ids_v1.json`.

**Visuels de l'interface v3** : chargement, accueil, bannières et icône rendus depuis le monde réel du jeu avec les modèles actuels (`assets/src/art_pack3.py`, `tools/reel/rendre_monde.py` avec `SCENE`). Anciens identifiants : `assets/art/ids_v2.json`.

## 7. Planches

- `assets/apercu/realisme/materiaux.jpg` : aplat d'origine / cartes éclairées (rendu numpy).
- `assets/apercu/realisme/batiments.jpg`, `remontees_arbres.jpg` : avant / après sous Blender (Cycles), 7 modèles, règles lues depuis le vrai `DecorMaterials.resolve` (`assets/src/apercu_realisme.py`). Rendus faits AVANT les retouches du § 5bis (tuiles, vitrages).
- `assets/sky/apercu_ciels.jpg` : les six ciels dépliés.

## 8. Ce qui reste à voir en Studio

Voir `CHECKLIST-TEST-STUDIO.md` § 18. Incertitudes principales :

| Point | Confiance | Ce qui la ferait changer |
|---|---|---|
| Les `MaterialVariant` du projet s'affichent (ids privés du propriétaire, place du même propriétaire) | 85 % | texture grise ou absente → droits d'asset à accorder à l'expérience |
| La teinte multiplie l'albédo (terrain et pièces) | 75 % | neige grise ou roche blanche → ajuster `Terrain.Colors` |
| Stries de damage dans le sens de la pente | 60 % | en travers → `Ski_Damee_T` |
| Faces du ciel sans couture ni face retournée | 65 % | couture visible → permuter dans `sky_upload_ski.py` / `Ambiences.SkyTextures` |
| Coût nul par image | 80 % | chute de fps → voir PERF.md, retirer les variantes les moins visibles |

## 8bis. Lot 3 : végétation, toits, patine

- **Conifères v3** (`assets/src/make_trees_v3.py`, `assets/fbx_v3/`, planche `arbres.jpg`) : Spruce_D/E/F, Fir_A, Sapling_Spruce × 3 LOD. Rameaux retombants à ramilles, coussins de neige sur le dessus, tronc à empattement. Mêmes noms, mêmes dimensions, 10 à 19 % de triangles en moins. Reste stylisé de près (ramilles en triangles, pas d'alpha possible) ; LOD2 grossier, prévu pour le lointain.
- **Neige des toits** (`assets/src/retouche_neige_toits.py`, `assets/fbx_v4/`, planche `toits.jpg`) : 15 bâtiments (Shop_Rental, Office_Pistes, Ecole_Ski, Chalet_A/B/C, Hotel_A/B, Restaurant_Terrasse, Gondola_StationBottom/Top, Lodge_VIP, Refuge_Sommet, Mazot_A/B). La dalle est remplacée par des plaques irrégulières (toit à nu 50 à 53 %, versant chargé / versant soufflé, faîtage et tour de cheminée dégagés, corniches à l'égout) et des stalactites (`Glace__CFE3F2`, 8 à 14 par modèle). Les autres pièces sont identiques au sommet près. + 530 à 592 triangles par bâtiment ; boîte englobante à ±0,25 stud. La source des bâtiments (`lib_ski.py`) est absente du dépôt : le script retouche les FBX, il ne les régénère pas.
- **Patine** (`DecorMaterials.Patina`) : laques très saturées des pylônes, cabines, sièges, dameuse ramenées de 30 % vers leur gris et assombries de 10 %. Piquets, balises et panneaux intacts. Numéros de pylônes : plaques jaunes posées par `LiftService` (1 en bas).
- **Repli** : `assets/models/ids.json` garde l'ancien id de chaque modèle refait (`prev`) ; pour revenir en arrière, remettre `prev` dans `id` et relancer `gen_decor_assets.py`.

## 8ter. Conifères v5 : branches en alpha mapping (2026-12-29)

Remplace les conifères pleins (v3 et v1) : Tree_Spruce_A/B/D/E/F, Tree_Fir_A, Tree_Pine_A, Sapling_Spruce et leurs LOD, 22 modèles, mêmes noms,
mêmes boîtes (seuls Tree_Pine_A_LOD1/_LOD2 changent : ils prennent enfin la taille du LOD0). Planche : `assets/apercu/realisme/arbres_alpha.jpg`.

- **Atlas unique** `assets/textures_pbr/rameaux_{albedo,normal,roughness}.png` (1024²), fabriqué par `assets/src/make_branches_alpha.py` : rameaux
  modélisés aiguille par aiguille dans Blender, neige comprise, rendus de face en couleur, normale et alpha. Huit cellules : 2 palmes enneigées,
  2 rideaux de ramilles, dessous nu, touffe de pin, flèche, intérieur sombre.
- **Modèles** `assets/fbx_v5/` par `assets/src/make_trees_v5.py` : cartes courbées pliées en toit, normales gonflées vers l'extérieur du houppier.
  Endroit et envers sont deux faces distinctes (dessus enneigé, dessous nu), sans `DoubleSided`. 3 pièces en LOD0 (Tronc, Rameaux, Neige), 2 en LOD1 et LOD2.
- **Lot 2** (planche `arbres_alpha_lot2.jpg`), 12 modèles : Pin_Nain, Shrub_Snow_A/B, Tree_Larch_A/B (+ LOD1), Tree_Spruce_C (+ LOD1), Bosquet_A/B/C (ces quatre
  derniers ne sont posés nulle part, `DecorLoad.UNUSED`). Mélèzes nus d'hiver : pièce `Ramilles`, atlas dédié 512² `rameaux_nus_*`, surface `Ski_Rameaux_Nus` ;
  Tree_Larch_A perd ses aiguilles dorées d'automne.
- **Dans la place** : `ReplicatedStorage.TreeSurfaces.Ski_Rameaux` (SurfaceAppearance, `AlphaMode = Transparency`), écrit dans `default.project.json` par
  `gen_material_project.py` depuis `Config/Materials.Surfaces`. `DecorLoader` en clone une dans chaque pièce `Rameaux__RRGGBB` ; `ForestClient` la teinte par
  `SurfaceAppearance.Color` et force `RenderFidelity = Precise` (les cartes ne supportent pas la simplification du moteur).
- **Repli** : sans la SurfaceAppearance, la pièce garde son vert et la variante `Ski_Aiguilles` (cartes pleines). Retour aux anciens arbres : dans
  `assets/models/ids.json`, remettre `prev` dans `id` pour les entrées `src = fbx_v5`, déplacer `assets/fbx_v5/`, relancer `gen_decor_assets.py`,
  `gen_model_parts.py` et `gen_decor_real.py`, reporter les triangles dans `Config/PerfBudget.Tris`.
- **Non vu dans Roblox** : bord des aiguilles (découpe franche ou fondue), tenue de l'alpha dans les mipmaps au loin, coût réel des pixels transparents sur mobile.

## 8quater. Neige travaillée par l'homme (2026-12-30)
- **Congères** (`Shared/SnowPiles`) : 114 bourrelets de déneigement sculptés dans le terrain, 0,5 à 2,6 studs, jamais devant une porte. Aucun triangle de décor.
- **Champ de bosses** (`TrackKit.mogulOffset`) : bosses en quinconce, 26 × 16 studs, 2,1 à 2,4 studs du creux au sommet sur le vrai terrain.
- **Patinoire** (`VillageKit.rink`) : bandes de bois, main courante, plinthe, montants d'acier.
- **Mobilier** : posé sur ce qui le porte vraiment ; 0,5 stud de vide auparavant sur la neige.
- **Panneaux de limite** : un tous les 300 studs en alternance ; les piquets marquent déjà le bord.

## 9. Limites connues

- Murs de neige de l'arène : le pavé de collision reste OPAQUE à l'intérieur des segments, qui l'enveloppent. La caméra par défaut de Roblox ignore les pièces
  transparentes ou non solides : avec un pavé invisible, elle serait passée derrière le mur. Un liseré du pavé (0,025 stud) peut affleurer en crête, de la même neige.
- Hors-piste au-delà de 12 studs du bord : bosses jusqu'à 30° locaux. Terrain atteignable à ski, non validé en jeu (chutes, décollages).
- Glace vive (au-dessus de 560 studs, pente > 34°, terrain libre) : glisse « glacée » là où il y avait de la roche. Zone marginale.
- Les textures privées doivent être autorisées pour l'expérience ; aucun moyen de le détecter par script.

## Équipement du joueur (2026-12-29)

Skis, planche, bâtons, casque, masque, sac, tour de cou, plaques de fixation et bottes R6 : modèles Blender `Equip_*`
(`assets/src/make_equipement.py`, `assets/fbx_equip/`), 1 à 4 pièces, 396 à 1 732 triangles. Posés par `Glisse/EquipmentModels` à la place
exacte du pavé d'origine, qui reste affiché tant que le modèle n'est pas chargé ou s'il échoue (`Config/Equipment`).

- Le pivot d'un modèle importé est son **origine Blender** (relevé réel) : semelle du ski, centre de la tête, pointe du bâton. Ce n'est le
  centre de la base que pour les modèles de décor, dont l'origine y est placée.
- Seule la pièce `Coque` prend la couleur de l'objet équipé (attribut `EquipTeinte`). Vernis : `SmoothPlastic` + `Ski_Peinture` +
  `Reflectance` 0,12 ; carres `Metal` + `Ski_Acier` ; écran du masque `Glass` à 0,45.
- Mesure sur un vrai serveur : `tools/reel/equipement.py`. Repli et arrivée tardive : campagne `equipement`. Rendus :
  `assets/apercu/equipement/` (Blender, pas des captures du jeu).

Poses avec le matériel (2026-12-29) : planche rendue dans `assets/apercu/equipement/planche_poses.jpg`, contrôle `tests/equipement_pose.luau`.

- **Planche** : la racine est déjà de profil (`bodyYaw`) ; les clips `board_*` et `grab_*` sont donc écrits dans CE repère (pointe = -X, orteils
  = -Z, pieds à x = ±0,85). Quand l'autre bout mène (switch, goofy), `GlisseAnimLink.leadSide` met le contrôleur en miroir, en fondu.
- **Bâtons** : `Shared/PoleGrip` oriente chaque bâton d'après le corps, pas l'avant-bras ; `Boutique/PoleGrip.client` écrit le `C0` d'une
  soudure locale avant chaque image, pour tous les skieurs à moins de 200 studs. Sans ce script : tenue fixe posée par le serveur.
