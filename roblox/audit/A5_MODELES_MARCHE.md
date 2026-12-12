# A5 : modèles, pets, arbres, place du marché, maisons, eau (audit en lecture seule)

Branche claude/lucid-wozniak-o23lf0, tête 8249046. Aucun fichier de code modifié. Je n'ai vu AUCUN rendu : chaque constat est étiqueté **[CODE]** (établi par lecture, avec fichier:ligne) ou **[STUDIO]** (hypothèse à confirmer dans Studio). Les chemins sont relatifs à `roblox/src/`.

---------------------------------------------------------------------------
# DEMANDES BLENDER (à copier dans un message à la gestion)

## Règles communes (valables pour TOUS les modèles ci-dessous)
- 1 unité Blender = 1 stud. Appliquer rotation, échelle et position (Ctrl+A) avant export. Export FBX **Y up, -Z forward** : le modèle doit arriver droit dans Roblox, sans rotation résiduelle sur les pièces (le code ne corrige aucune rotation, voir A1/A2).
- **Pivot (origine) = centre du socle, au niveau du sol (y = 0)**, jamais au centre de la boîte ni sur une pièce détail. Tout le modèle au-dessus de y = 0 (rien en dessous, sauf racines/poteaux voulus, à signaler).
- **Face avant = -Z** (Roblox). Les yeux, la porte, le comptoir regardent -Z.
- 1 pièce = 1 objet nommé `Nom__RRGGBB` (couleur lue par le code, couleurs du FBX ignorées). Matière : plastique lisse partout ; Metal seulement pour les pièces `Anneau`, `Tige`, `Serrure`, `Poignee`, `Fer`, `Cercles`, `Pics`, `Lame`, `Herse` ; Neon seulement `Flamme`, `Aureole`, `Fissure`. Biseau 0,1 à 0,2 stud, pas de détail sous 0,3 stud.
- Pas de scripts, pas de sons, pas de Weld/Motor6D (supprimés au chargement). Respecter le plafond de Parts (au-delà : modèle refusé, repli procédural).
- Pour chaque livraison : donner l'identifiant, la clé de config, le nombre de Parts réel et les dimensions mesurées (X, Y, Z).

## B1. Pets : refonte du pivot et de l'orientation (tous les pets, en priorité les moutons)
| Élément | Valeur |
|---|---|
| Clés | `Config.Assets.pets[idx]` (18 espèces historiques) et `Config.Assets.petsNew[idx]` = `Bestiary.ASSET_IDS` (60 espèces ; mouton = indice 28, id 105709605466944, `Bestiary.lua:1008`) |
| Taille | Hauteur totale ~1 stud (le code ramène à 1,7 à 2,5 studs selon la rareté, `Config.petTargetHeight`) ; **corps (`Corps`) = au moins 55 % de la hauteur totale** (oreilles, cornes, ailes ne doivent pas dominer la mesure de hauteur) |
| Budget | 40 Parts maximum (`petsMaxPartsNew`, `combatMaxParts`) ; viser 20 à 30 |
| Pivot | Centre du **socle**, y = 0 sous les pattes (les 4 pattes ou pieds posent sur y = 0). Origine PAS sur une patte ni sur `Yeux` |
| Orientation | Museau et yeux vers -Z ; dos vers +Y ; **aucune rotation résiduelle** sur aucune pièce (une 1re pièce tournée de 90° suffit à faire regarder le pet vers le sol, voir A1) |
| Pièces nommées | `Corps`, `Tete`, `Yeux` (pièce UNIQUE par oeil ou paire, sombre `1A1A1E`, posée en surface de la tête, tournée vers -Z), `Nez`, `Oreilles`, `Queue`, `Pattes`, + selon l'espèce `Cornes`, `Ailes`, `Laine` |
| Couleurs | Une couleur dominante par espèce sur `Corps`/`Tete`/`Laine`/`Queue`/`Pattes`/`Oreilles` ; `Yeux`, `Nez`, `Bec`, `Dents`, `Sabots` dans leurs propres pièces (le code les exclura de la recoloration de mutation) |
| Matières | Plastique lisse, jamais Neon, jamais Metal (le code gère Neon des mutations) |
| Points d'ancrage | Aucun ; ajouter une pièce invisible-transparente `Etiquette` (0,2 stud) au-dessus de la tête n'est PAS nécessaire |

### B1a. Moutons (tous : Mouton indice 28 et toute variante de mouton)
- `Laine__FAFAFA` en pièces blocs arrondis (nuages) séparées de `Tete__3A3A42` (face sombre) et `Pattes__3A3A42` ; `Yeux__1A1A1E` ; `Oreilles__3A3A42` tombantes de chaque côté de la tête ; `Queue__FAFAFA` courte.
- **Doré** : le doré N'est PAS un modèle séparé : le code recolore le même modèle (voir A3). Donc `Laine` doit rester UNE pièce (ou un petit groupe) dont le nom commence par `Laine`, afin que le code puisse la teinter en or `FFD000`. Ne pas cuire de couleur ni de texture dans le mesh.
- Tête à ~35 % de la hauteur, museau vers -Z, regard horizontal (pas incliné vers le bas), pattes sur y = 0.
- Budget 30 Parts ; corps 60 % de la hauteur.

## B2. Arbres (6 clés `Config.Assets.models.trees`)
| Clé | Id actuel | Hauteur cible code | Parts max | Remarque |
|---|---|---|---|---|
| `trees.tree_oak_a` | 115675817596242 | 10 × classe 0,75/0,95/1,15/1,4 | 120 (viser 60) | chêne rond |
| `trees.tree_oak_b` | 139178488755477 | 10 | 120 (viser 60) | chêne large |
| `trees.tree_birch` | 86165293471213 | 10 | 120 (viser 50) | bouleau, tronc blanc `E8E4D8` |
| `trees.tree_pine` | 134548154871906 | 11 | 120 (viser 50) | sapin, 3 étages |
| `trees.tree_sakura` | 136998832791777 | 10 | 120 (viser 60) | feuillage rose `F5A9C0` |
| `trees.tree_round` | 128198214830836 | 8 | 120 (viser 40) | arbre rond bas |
- Pivot : **centre du pied du tronc, y = 0** ; la plus basse pièce = bas des racines à y = 0 (pas de disque de sol sous l'arbre, sinon il flotte).
- Pièces : `Tronc__6E4C2E`, `Feuillage__3E8E44` + `Feuillage2__5CB256` (au moins deux nuances), `Racines__6E4C2E` (facultatif). Feuillage en blocs/volumes arrondis, **aucune déformation** : mesh uniforme (le code ne met à l'échelle que de façon uniforme, voir B-arbres).
- Tronc en pièce séparée **cylindrique** de ~1,4 stud de diamètre (la collision sera posée par le code sur un cylindre invisible, voir B1 plus bas).
- Hauteur propre : feuillage inclus, la hauteur totale mesurée = hauteur cible (le code normalise sur la hauteur totale).

## B3. Kiosque central (`Config.Assets.models.hub.kiosk`, id actuel 90238570290603, `KioskData.lua:8`)
- Taille : 15,4 de large (X et Z, plan carré/rond), 12,75 de haut ; budget **220 Parts max** (viser 150).
- **Garder le toit tel quel** : `Toit`, `ToitHaut`, `Pointe`, `Pilier*` (mêmes formes, mêmes noms, mêmes couleurs) ; l'utilisateur le juge réussi.
- **Refaire la partie centrale** (aujourd'hui « inutile et peu esthétique », [STUDIO]) : un piédestal central rond (diamètre ~4, haut 2,2) portant un grand œuf doré en pièce `OeufCentre__FFCD46` (ovoïde, 3 de haut) avec un anneau de cercles `Anneau__C8CCD6` (Metal) ; `Lueur__FFE9A8` posée au-dessus de l'œuf (le code y attache la PointLight). Dégager le passage : le centre ne doit pas dépasser 5 de diamètre pour laisser les 4 panneaux accessibles.
- 4 panneaux **orientés vers l'extérieur**, chacun sur son comptoir arrondi (bois `96622C`, dessus `C4B494`), avec une face plane : pièces nommées exactement `PanneauBoutique`, `PanneauCalendrier`, `PanneauProba`, `PanneauClassement` (le code y accroche prompts et texte). `PanneauBoutique` à -Z du pivot (le code mesure sa position pour tourner le kiosque vers la halle).
- Pivot : centre du socle, y = 0 ; socle `Socle__B0A082` rond 15,4 de diamètre, 0,8 de haut.
- Facultatif : `PastilleCalendrier` (disque 0,9 rouge `C8323C`) sinon le code la crée.

## B4. Boutique d'œufs (nouveaux modèles ; clés à créer : `Config.Assets.models.hub.egg_shop`, `hub.egg_display`, `hub.price_sign`, `hub.egg_crate`)
Contexte : aujourd'hui une simple planche de bois 10 × 3,4 × 2,4 au centre de la halle (`Scenery.lua:558`).
| Clé | Modèle | Taille (studs) | Parts max | Contenu |
|---|---|---|---|---|
| `hub.egg_shop` | Comptoir de la boutique d'œufs | 12 large (X), 5 profond (Z), 7 haut avec auvent | 90 | Comptoir en U ouvert vers -Z : `Comptoir__96622C` (dessus `C4B494`, façade lambrissée à 2 nuances), `Etagere__6E4C2E` en fond avec 3 niveaux, `Auvent__C8323C`+`AuventBande__FFFFFF` (rayé), 2 poteaux `Poteau__6E4C2E`, `Caisse__C4B494` d'œufs sur le comptoir, `Balance__C8CCD6` (Metal) ; pièce plane `Planche__96622C` (30 × 5, face -Z) pour la SurfaceGui « Boutique d'œufs » ; pièce `Lueur__FFE9A8` sous l'auvent |
| `hub.egg_display` | Présentoir d'œuf (support + œuf) | 2 large, 3,2 haut | 14 | `Support__96622C` (coupelle), `Oeuf` (ovoïde 2,2 de haut, couleur remplacée par le code par la rareté ; ne PAS mettre de suffixe de couleur : « sans suffixe, la pièce garde son aspect » et le code la teinte), `Coussin__C8323C` |
| `hub.price_sign` | Panneau de prix | 2,2 large, 3 haut | 8 | `Poteau__6E4C2E`, `Planche__96622C` à face plane -Z (le texte est mis par code), `Cadre__FFCD46` |
| `hub.egg_crate` | Caisse d'œufs | 2,5 × 1,5 × 1,5 | 12 | `Caisse__C4B494`, 6 `Oeuf__FFF1D8` posés dans la paille `Paille__E8C860` |
- Tous : pivot au sol au centre, devant -Z, plastique lisse.

## B5. Étals de la place (3 étals, `Config.Map2.stalls`) : `hub.stall` (remplace les étals procéduraux)
- 10 large, 6 profond, 8 haut ; 70 Parts max. `Comptoir__96622C`, 2 `Poteau__6E4C2E` + 2 poteaux arrière, `Auvent__<couleur>` rayé (3 variantes de couleur : `E65050`, `5AAAF0`, `FFBE3C`), `Planche__96622C` plane pour l'enseigne, `Etagere`, 3 `Caisse`. Pivot sol, devant -Z.

## B6. Maisons
| Clé | Niveau | Emprise code (plus grande arête) | Parts max | Remarque |
|---|---|---|---|---|
| `house.l2` | Chalet du Couvoir | 52 (size 56 − 4) | 160 (viser 100) | façade -Z, bâtiment profond ≤ 26 |
| `house.l3` | Maison-Tour | 54 | 160 | |
| `house.l4` | Maison à l'auvent | 56 | 160 | **portail de garage manquant** (signalé `BLENDER_REQUESTS.md:82`) |
| `house.l5` | Maison au garage | 60 | 160 | **terrasse de référence manquante** (idem) |
| `house.l6` | Villa moderne | 62 | 160 | |
| `house.l7` | Grande villa | 64 | 160 | |
| `base.level1` | Enclos | 52 × 52 | 80 | emprise centrée, entrée -Z |
| `base.level8` | Château doré | 68 | 80 | emprise centrée, or `FFCD46` |
- Pivot : **centre de l'emprise au sol, y = 0** (le code place le fond du modèle contre le bord arrière de la dalle), façade/porte à -Z, aucune rotation résiduelle. Pièces : `Murs`, `Toit`, `Porte`, `Fenetres`, `Cheminee`, `Terrasse`.

## B7. Ce qui NE demande PAS de Blender (côté code, voir tableau de synthèse)
Mutation dorée/néon/alien (recoloration par code), collisions des arbres, normalisation du pivot des pets, repli de l'eau.

---------------------------------------------------------------------------
# ÉTAT DES LIEUX ET PROBLÈMES

## (a) PETS ET ANIMAUX

### Chaîne actuelle [CODE]
1. Choix du modèle : `Assets.clonePet(idx)` (`ReplicatedStorage/Assets.lua:564`) clone le modèle chargé `p:<idx>` (clé `Config.Assets.pets` prioritaire sur `petsNew`, `Assets.lua:539-546`). Plafond Parts 120 (`petsMaxParts`) ou 40 pour les 60 espèces du Bestiaire (`petsMaxPartsNew`, `Config.lua:905-908`). Sans modèle : pet procédural (`Builder.lua:465-636`).
2. Recoloration au chargement seulement : `A.colorize` (`Assets.lua:213-275`) lit le suffixe `__RRGGBB`, force SmoothPlastic (sauf `metalParts`/`neonParts`), met `Reflectance` à 0. Aucune recoloration à l'instanciation.
3. Échelle : `customPet` (`Builder.lua:400-436`) appelle `AssetsMod.fitHeight(clone, Config.petTargetHeight(tier, size.scale))` : hauteur 1,7 (tier 1) à 2,5 (tier 10) × `size.scale` (0,8 à 2,1), plafond 3,4 (`Config.lua:1057-1063`, `targetHeights` `Config.lua:849`). `Config.petHeight = 3` (`Config.lua:909`) n'est **référencé nulle part** (grep) : valeur morte dont le commentaire est trompeur.
4. Pivot et pose : `customPet` fixe `clone.PrimaryPart = clone.PrimaryPart or first` où `first` = première `BasePart` dans l'ordre de `GetDescendants` (`Builder.lua:414-425`), puis renvoie `lift = height / 2` (`:427`). L'appelant pose `model:PivotTo(pad.part.CFrame * CFrame.new(0, 0.2 + lift, 0))` (`Main.server.lua:832-833`). Suiveurs : `Builder.follower` réduit à 0,45 (`Builder.lua:3031-3035`) puis `m:PivotTo(root.CFrame * CFrame.new((n-2)*3, -2, 4))` (`Main.server.lua:949-950`).
5. Animation : `Client.client.lua:2782-2800` mémorise `m:GetPivot()` et applique `PivotTo(base * CFrame(0, pose.y, 0) * Angles(pose.pitch, pose.yaw, 0))` : tangage et lacet, y compris la « capacité » (saut en vrille, tiers élevés) tournent **autour du pivot**. Le clignement/regard (`PetFace`, `Animations.client.lua:268-330`) ne vise que les pets procéduraux (`Builder.lua:631` : tag posé seulement au repli).
6. Combat : `Builder.lightPetCopy` (`Builder.lua:1126-1152`) fixe `WorldPivot = CFrame.new(centre de la boîte) * rotation de la première pièce` ; `BattleScene.modelPuppet` (`BattleScene.lua:386-440`) clone, ScaleTo, pivote sur la scène ; la couleur = celle de la plus grosse pièce (`:429`).

### A1. Pivot = première pièce, pas centre/pied de la boîte englobante — P2
- Symptôme : pet décalé, qui « vole » ou s'enfonce, tourne de façon bancale pendant sa respiration/saut ; mouton compris.
- Preuve : `Builder.lua:414-427` (PrimaryPart = première pièce quelconque ; `lift = height/2` suppose pivot au centre de la boîte), `Main.server.lua:833`, `Client.client.lua:2786-2796`. Le commentaire `Builder.lua:1141-1143` admet déjà « orientation de la première pièce ».
- Cause probable : si la première pièce de l'import est un détail excentré (patte, oreille, queue), tout le modèle est décalé d'autant par rapport au calcul `height/2` ; la hauteur de pose dépend de l'ordre des pièces dans le FBX. Vérité Studio : [STUDIO] (imprimer `first.Name` et `first.Position - bbox.Position` pour le mouton).
- Correction minimale (côté code, ~8 lignes dans `customPet` après `fitHeight`) : `local box, ext = clone:GetBoundingBox(); clone.PrimaryPart = nil; clone.WorldPivot = CFrame.new(box.Position.X, box.Position.Y - ext.Y/2, box.Position.Z)` (pivot au **bas** de la boîte, orientation identité), retourner `lift = 0` + marge et `labelY = ext.Y + 1.2`. Garder `first` seulement comme PrimaryPart pour l'étiquette (`Main.server.lua:848` utilise `model.PrimaryPart`) : poser `PrimaryPart` sur la plus grosse pièce, avec `PivotOffset` neutralisé.
- Risque de régression : `Main.server.lua:848` (`Builder.sign(model.PrimaryPart...)`), `Client:2786` (`m.PrimaryPart` testé avant `GetPivot`), `Animations.client.lua:288` (`model.PrimaryPart`) : garder un PrimaryPart non nul. Le hauteur de levage change pour tous les pets Blender : à revérifier visuellement.
- Test possible : test Luau factice (`tests/`) : modèle à 3 pièces dont la première excentrée ; vérifier `GetBoundingBox` bas = y de la dalle +0,2. Complément [STUDIO] : poser 5 espèces différentes et regarder les pieds.

### A2. Orientation = celle de la première pièce, aucune orientation par espèce — P2
- Symptôme : « regarde vers le sol ».
- Preuve : `Builder.lua:425` + `PivotTo(cf)` utilise le repère de `PrimaryPart` ; `Builder.lua:1141` copie l'orientation de la première pièce ; aucun yaw/pitch par espèce dans `Config.Assets` (grep `petRot|petYaw` : néant).
- Cause probable (la plus plausible) : l'import FBX Blender Z-up → Roblox Y-up laisse parfois sur les MeshParts une rotation de ±90° autour de X ; si la première pièce la porte, le repère du pivot est couché et `PivotTo(pad * ...)` couche tout le pet (museau vers le sol). Confirmé seulement en Studio.
- Correction minimale : (1) pivot à orientation identité (voir A1) ; si le modèle lui-même est couché dans le monde, ajouter `Config.Assets.petOrient = { [28] = CFrame.Angles(-math.pi/2, 0, 0), ... }` par espèce appliqué avant la pose (une table vide par défaut) ; (2) à terme, exiger côté Blender « aucune rotation résiduelle » (B1).
- Risque : modifier l'orientation des pets sans table vide casserait ceux qui sont déjà bons ; d'où la table par exception.
- Test : [STUDIO] pour le mouton, un lion, un oiseau ; code : test sur un modèle factice dont la première pièce est tournée de 90°.

### A3. Les mutations (Doré, Néon, Arc-en-ciel, Alien, Céleste) ne s'appliquent PAS aux pets Blender — P2
- Symptôme : « le mouton doré n'est pas doré ».
- Preuve : `Builder.lua:459-464` : `if custom then ... return custom ... end` revient AVANT le code de mutation (`:469-477` couleur Neon, `:606-627` particules). `Config.MUTS` (`Config.lua:224-231`) : Doré = `(255,208,0)`. `colorize` ne connaît pas les mutations (`Assets.lua:213`). Aucun autre point d'application côté client (`Client.client.lua` n'utilise `MUTS[...].color` que pour un flash, `:529`).
- Cause : établie par le code, pas une hypothèse : les modèles Blender ne reçoivent ni teinte de mutation, ni particules, ni anneau Céleste.
- Correction minimale (côté code, ~25 lignes) : dans `Builder.pet`, après `customPet`, si `mut.color` : parcourir `custom:GetDescendants()`, pour chaque `BasePart` dont `Assets.baseName(Name)` n'est PAS dans `Config.Assets.mutKeep = { Yeux=true, Oeil=true, Nez=true, Bec=true, Dents=true, Sabots=true, Langue=true }` : `Color = mut.color`, `Material = Neon` (comme le repli, `:472-473`) ; Arc-en-ciel : teinte rose Neon `(255,120,220)` + les particules ; ajouter l'émetteur (copie de `:607-627`) sur la plus grosse pièce. Pour un rendu or plus fin : SmoothPlastic + `Reflectance` 0 mais `Color` or (le Neon blooms fort, à tester).
- Risque : Neon sur 60 pets au bloom/perf mobile ; pièces `Yeux` mal nommées teintées en or. Mitigation : `mutKeep` + limiter le Neon aux Parts du corps.
- Test : test Luau factice (modèle à `Corps`, `Yeux`) : après `Builder.pet(..., mutIdx=2)`, `Corps.Color == (255,208,0)` et `Yeux` inchangé ; [STUDIO] visuel du mouton doré.
- Complément (P3) : le combat ne reçoit pas non plus la mutation (`BattleScene.lua:429`, la couleur vient du modèle exporté sans mutation) ; idem le suiveur (`follower` réutilise `Builder.pet`, donc corrigé par la même correction).

### A4. Mouton refusé au chargement → repli procédural avec oreilles brunes — P3
- Preuve : plafond 40 Parts pour `petsNew` (`Config.lua:906`) ; un mouton à laine volumineuse peut dépasser 40 [STUDIO : lire le rapport F3, clé `p:28`] ; repli : oreilles `floppy` toujours brunes `(110,70,40)` (`Builder.lua:527-528`) même pour une espèce blanche/dorée.
- Correction minimale : colorer les oreilles floppy avec `def.accent or brun` ; ou faire livrer le mouton ≤ 40 Parts (B1a).
- Risque faible ; test : constat visuel.

### A5. Hauteur normalisée sur la boîte totale : oreilles/cornes/ailes écrasent le corps — P3
- Preuve : `Assets.fitHeight` mesure `GetExtentsSize().Y` du modèle entier (`Assets.lua:39-64`) ; `Assets.fitByPart` existe (`:89`) mais n'est pas utilisé pour les pets. `Config.PETS[i].scale` (`Bestiary` : 0,8, 0,9...) n'est lu que par le repli (`Builder.lua:465`).
- Correction minimale : utiliser `fitByPart(clone, "Corps", target * 0.8)` quand la pièce `Corps` existe ; appliquer `def.scale` aux modèles aussi (`height * def.scale`).
- Risque : change la taille de tous les pets (équilibrage visuel). Test : [STUDIO].

### A6. Pas de `Yeux` ni de clignement pour les modèles Blender — P4
- Preuve : le nom `Yeux` n'est référencé dans aucun script (grep) ; `BLENDER_REQUESTS.md:127` annonce « la lueur Neon est ajoutée par le code » : non implémenté ; `PetFace` seulement au repli (`Builder.lua:631`).
- Correction : après A1, ajouter pour les pièces `Yeux` un micro-balancement ou rien ; sinon retirer la promesse de la doc. Priorité basse.

### A7. Config morte `Config.petHeight` — P4
- Preuve : `Config.lua:909`, aucune lecture. Correction : supprimer ou commenter « inutilisé ». Risque nul (vérifier `tests/`).

## (b) ARBRES ET DÉCORS

### État [CODE]
- Six modèles `Config.Assets.models.trees` (`Config.lua:787`), plafond 120 Parts chacun (`:800`). Pose : `Builder.lua:2940-3025` (`put`), plan 18 arbres + 10 sapins (`propsPlan`, `Config.lua:857`), sélection par zone `Placement.treePool` (`Placement.lua:119-143` : sapin au nord/près des domaines, sakura/bouleau près lacs et place, chênes/bouleau/rond ailleurs), taille = `treeHeights` (8 à 11) × classe (0,75 à 1,4) × jitter ±4 % (`Config.lua:832`, `GRAPHICS.trees` `:2295-2302`). Procédural en forêt : `Scenery.lua:700-715` (Trunk + feuillage).
- Pose : `Assets.place` (`Assets.lua:759-807`) met à l'échelle sur la hauteur, place le BAS de la boîte englobante à `groundY` (centre `x,z`), rotation par `rotDeg`.

### B-a. Aucune collision sur les arbres/rochers/maisons/kiosque Blender — P3 (P2 si on veut qu'ils bloquent)
- Preuve : `Assets.lua:785-792` : `CanCollide = false, CanQuery = false, CanTouch = false` pour toute pièce posée ; `Builder.lua:1303-1307` (maisons) idem ; `Kiosk.lua:37` ancre seulement ; arbres procéduraux `Scenery.lua:706` (le Trunk du repli collisionne selon ses props, [STUDIO]).
- Symptôme : le joueur traverse troncs, rochers, kiosque, façades. L'utilisateur parle de « problèmes de collision ».
- Cause : choix volontaire (budget et sécurité de navigation) ; aucune pièce de collision dédiée n'existe.
- Correction minimale : après `place`, ajouter une Part invisible `Collider` (Transparency 1, CanCollide true, cylindre Ø 1,4 × hauteur 6 au pied de l'arbre ; boîte pour rocher/kiosque) dans le dossier de décor ; budget : 1 Part par arbre (≈ 50). Pour le kiosque : un cylindre de rayon 7 × 3.
- Risque : joueur coincé près des chemins/bases ; l'anti-coincement de spawn (`SpawnGuard.lua`) ne connaît pas ces colliders. Test : [STUDIO] marcher autour du kiosque et des arbres ; code : test d'emprise (rayon `r` du plan).
- Décision : GARDER le principe, AJOUTER des colliders par code (pas de Blender).

### B-b. Arbres « déformés » ou « flottants » — à confirmer [STUDIO]
- Preuve de ce que le code NE fait PAS : seul `ScaleTo` (uniforme) est utilisé (`Assets.lua:54`, `Builder.lua:699`) ; aucune échelle par axe. Donc une déformation visible vient du mesh Blender. Flottement : le bas de la boîte englobante est posé à `groundY` (`Assets.lua:783`) ; il flotte si le modèle contient une pièce basse transparente/débordante (disque de sol, racines) ou si `groundY` (`it.y` du plan) ne suit pas le relief [STUDIO].
- Correction minimale : côté code, enfoncer légèrement (−0,15 stud) la pose des arbres ; côté Blender : pas de pièce sous le tronc (B2). Priorité P3.

### B-c. Hauteurs et variété — P4
- 18 + 10 arbres Blender seulement sur toute la carte 700 × 500 (`propsPlan`) + 24 arbres `region` du lot 17 (`DecorData.lua:109-113`) ; compensés par les forêts procédurales. Risque de rupture de style Blender/procédural ; non tranché sans rendu.

### Autres décors (décision proposée, qualité non vue)
| Élément | Clé / source | Décision |
|---|---|---|
| Bancs | `props.bench` (`Builder.lua:935` fixe 4) + `bench_park` ×6 | GARDER ; ajouter le collider léger |
| Lampadaires | `props.lamp` ×4 + `lantern_post` ×6 | GARDER |
| Buissons | `props.bush` ×14, `bush_round` ×3 | GARDER |
| Rochers | `props.rock` ×14, `scn_rocher_a/b/c`, `boulder_cluster` ×5 | GARDER ; collider boîte |
| Panneaux | `sign_base` ×8 (livré sans lettrage, texte par Billboard, `BLENDER_REQUESTS.md:78`), `deco.sign_stars` | REMPLACER `sign_base` par une version à pièce `Planche` plane (SurfaceGui collée), P4 |
| Clôtures | `fence_corner/gate` ×12 | GARDER |

## (c) PLACE DU MARCHÉ ET BOUTIQUE D'ŒUFS

### État [CODE]
- Place : disque rayon 60 en (0, 0), pavé Cobblestone (`Scenery.lua:533-541`, `Config.Map2.plaza` `Config.lua:2182`).
- Halle (hub_dome) : centre (-40, 0), rayon 18 ; 8 piliers `HallPillar` 1,6 × 15, 3 gradins `HallDome` + `HallDomeTop` procéduraux (`Scenery.lua:544-557`). Le dôme Blender (`DecorData.lua:73`, id 106786001814640, 60 × 24,4 × 60 ramené à 38 de large, y0 = 15) masque ces 4 Parts (`hide`) ; le dôme livré fait ~15,5 de haut après réduction.
- **Boutique d'œufs = `EggCounter`** : une seule Part bois 10 × 3,4 × 2,4 en (-44, 1,7, 0) + un panneau flottant « 🥚 Boutique d'œufs » (`Scenery.lua:558-559`). Aucun ProximityPrompt rattaché dans le code (grep `EggCounter` : une seule occurrence) : c'est un objet purement décoratif ; l'achat d'œufs passe par le tapis et le vendeur Blender `vendor_eggs` (`SellersData.lua:51`, id 138633300069014).
- Étals : 3 étals procéduraux (`Config.Map2.stalls`, `Config.lua:2184` ; `Scenery.lua:569-579`) : comptoir 10 × 3 × 3, 2 poteaux 0,5 × 7, auvent 11 × 0,4 × 8,6 incliné ; + `stall_a`/`stall_b` Blender 1 exemplaire chacun (`DecorData.lua:86-87`) sur la couronne 30-53.
- Kiosque : `Kiosk.build` (`Kiosk.lua:391+`), centre (14, 22), face vers la halle ; modèle Blender `hub.kiosk` (15,4 × 12,75, ≤ 220 Parts, `KioskData.lua:8-12`), orientation calculée d'après la position de `PanneauBoutique` relative au pivot (`Kiosk.lua:424-433`) puis `PivotTo(CFrame(cx, 0,52, cz) * Angles(0, theta, 0))` (`:434`). **Repli procédural** (`Kiosk.lua:253-290`) : socle Ø 15,4, 4 piliers 0,9 × 8,6, toit disque Ø 14,4 + toit haut Ø 8,4 + pointe, `Lueur` boule Neon au centre à 6,2 de haut, et **4 « Comptoir_x »** planches de bois 8 × 2,6 × 1,6 avec un panneau noir 7 × 3,4 : c'est probablement l'impression « planche ».
- 8 vendeurs Blender en couronne autour du kiosque (rayons 16 à 42, face au centre, `SellersData.lua:18-23`).
- Décor de place : ≈ 40 petits objets sur un disque de 11 300 stud² (bancs 4, lampadaires 4+6, drapeaux 6, buissons 3, puits 1, parterres 6 sur chemins, caisses/tonneaux/foin en bordure d'étals, 8 vendeurs, fontaine (10, -38)). L'utilisateur dit « quasi vide » [STUDIO] : cohérent avec ces comptes (peu de volume au sol hors halle/kiosque/fontaine).

### C1. Boutique d'œufs identique à une planche, sans vitrine — P3
- Symptôme : ressemble à une planche ; rien n'indique des œufs.
- Preuve : `Scenery.lua:558` (une Part Wood 10 × 3,4 × 2,4, couleur `(150,104,62)`), `h.sign` seulement.
- Plan de refonte : comptoir détaillé (façade lambrissée, dessus, auvent rayé), 4 à 6 présentoirs d'œufs par rareté (`Config.TIERS`) avec l'œuf exposé teinté par la couleur de rareté, panneaux de prix lus dans `Config.PRICING`/`Offers`, caisse d'œufs, lueur chaude.
- **Procédural/repli (possible sans Blender)** : comptoir en 5 Parts (corps, dessus plus clair, 2 étagères, auvent à 2 couleurs), œufs = ovoïdes en Parts (`Builder.egg(tier)` existe : `Main.server.lua:803`, réutilisable à 0,6 d'échelle), panneaux = Parts + `SurfaceGui`. Budget ≈ 40 Parts.
- **Exige Blender** : le rendu final cohérent avec le reste (B4).
- Risque : surcharge de Parts de la halle (budget carte 7000, marge 2010 selon `DecorData.lua:22`) ; collision avec le kiosque (14, 22) = loin. Test : tests de budget `tests/decor.luau` ; [STUDIO] visuel.

### C2. Kiosque : toit à garder, centre à refaire — P3
- Symptôme : « partie centrale inutile et peu esthétique », toit réussi [STUDIO : je ne vois pas le modèle Blender 90238570290603].
- Preuve [CODE] : le code ne référence que `PanneauBoutique/Calendrier/Proba/Classement`, `Lueur`, `PastilleCalendrier` (`KioskData.lua:23-31`) : toute autre pièce (toit, centre) est libre côté code.
- Plan : demande B3 (nouveau centre piédestal/œuf doré, toit identique) ; côté code, aucun changement si les noms sont conservés. Repli procédural : remplacer la boule `Lueur` seule par un piédestal + œuf (≈ 6 Parts) : possible sans Blender.
- Risque : le repli procédural et le modèle ont des noms de panneaux identiques : ne pas les renommer. Test : `tests/kiosk.luau`.

### C3. Kiosque posé en supposant le pivot au sol, sans normalisation — P2
- Preuve : `Kiosk.lua:434` : `PivotTo(CFrame.new(cx, GROUND_Y, cz) * ...)` : si le pivot du modèle est au centre de la boîte, le kiosque est enfoncé de ~6,4 studs ; le commentaire `KioskData.lua:8` dit « pieds à 0 » (hypothèse sur la livraison). Aucun contrôle ni correction par `GetBoundingBox`.
- Correction minimale : après l'échelle, `local bbox, size = m:GetBoundingBox(); m:PivotTo(CFrame.new(cx, GROUND_Y + size.Y/2, cz) * Angles(0, theta, 0) * bbox:ToObjectSpace(m:GetPivot()))` comme `Assets.place`.
- Risque : décale un kiosque déjà bien pivoté si la boîte inclut une pièce basse (ex. lueur) ; test `tests/kiosk.luau` + [STUDIO].

### C4. Place peu fournie en volumes — P3 [STUDIO pour confirmer]
- Proposition : ajouter en bordure de halle/kiosque un cercle de massifs (`flowerbed`, déjà en stock), parterre autour de la fontaine, étals réellement garnis (B5), 2 arbres sakura décoratifs sur la place (`treePool` les propose déjà dans 50 studs de la place mais le plan ne les place qu'au hasard de la grille), pavage à motif (`ground.plaza` Blender dispo). Peu coûteux en code (familles `DecorData` : `count` des `flowerbed`, `lantern_post`, `bush_round`).
- Risque : budget Parts, obstacles de circulation ; `KioskData.overlap` fournit le contrôle. Priorité P3.

### C5. Étals de la place : structures basiques — P4
- Preuve : `Scenery.lua:569-579`. Garder ; remplacer par `hub.stall` (B5) quand livré.

## (d) MAISONS ET BÂTIMENTS [CODE]
- `Config.BASE_LEVELS2` (`Config.lua:2420-2429`) : 8 niveaux, `model` = level1, l2..l7, l8 ; tailles 52 à 72 ; pose `Builder.lua:1288-1334` : échelle uniforme pour que la plus grande arête = size − 4 (niveau 8 aussi), profondeur plafonnée à 26 pour les maisons, fond du modèle contre le bord arrière de la dalle (`cz = backZ - 1 - size2.Z/2`), pivot normalisé par boîte englobante (correct : pas de risque de pivot décalé), collision coupée (`:1303-1307`). Plafonds : 160 Parts (l2..l7), 80 (level1, level8) (`Config.lua:798-799`). Repli procédural si absent.
- D1 (P4) : maisons sans collision et sans porte praticable (décor) ; décision : GARDER, collider de façade par code si souhaité (B-a).
- D2 (P4) : portail de garage (l4) et terrasse (l5) manquants (`BLENDER_REQUESTS.md:82`) : demandés en B6.
- D3 (P4) : rotation : le modèle n'est pas tourné (face -Z supposée) : une maison livrée avec la porte à +Z ou -Y Blender non converti sera de dos ; contrôle [STUDIO] sur l3 et l7.

## (e) EAU [CODE]
- Aucun modèle Blender d'eau hors `terrain.waterfall` (id 129292144451409, `Config.lua:782`) : rivières, ruisseaux, lacs, douves, fontaine = Parts Glass bleu `(60,150,220)` Transparency 0,25 à 0,2, CanCollide false (`Scenery.lua:237, 254-257, 322, 339, 563`) ; chute procédurale `Waterfall` 8 × h × 0,6 (`Scenery.lua:336`) ; texture d'eau tuilable (`Config.textures.water`, `:818-819`) sur `RiverNorth`, `BrookMill`, `BrookWillow`, `LakeMill`, `LakeWillow`, `Fountain`, `CastleMoat`.
- E1 (P4) : aucune demande Blender ; l'eau est cohérente et légère. Piste hors-Blender : léger défilement de texture côté client (TextureOffset) : non demandé.
- Nénuphars/roseaux : déjà dans `DecorData` (`lily_pad` ×14, `reeds` ×14).

## Ce qui est établi par le code / à confirmer en Studio
- Établi par le code : A1 (pivot sur la première pièce), A3 (mutation ignorée pour les Blender : cause certaine du « mouton doré pas doré »), B-a (CanCollide false partout), C1 (comptoir = 1 planche, sans prompt), C3 (kiosque sans normalisation de pivot), `Config.petHeight` mort.
- À confirmer en Studio : la rotation réelle des pièces du mouton (A2), son nombre de Parts (A4), le décalage réel du pivot (A1), le rendu du centre du kiosque Blender, le flottement/déformation des arbres, le vide ressenti de la place.
- Non testé : rien n'a été lancé (analyse statique seulement) ; les outils `check.py`, `build_place.py`, Luau n'ont pas été exécutés (lecture seule).

---------------------------------------------------------------------------
# SYNTHÈSE (triée par priorité)

| # | Priorité | Problème | Fichiers à toucher | Blender ? |
|---|---|---|---|---|
| A1 | P2 | Pivot des pets Blender = 1re pièce, pose à `height/2` | `ServerScriptService/Builder.lua` (customPet), `Main.server.lua` (:832, :848) | Non (B1 renforce) |
| A2 | P2 | Orientation héritée de la 1re pièce (« regarde le sol ») | `Builder.lua`, `Config.lua` (table `petOrient`) | Oui si mesh couché (B1) |
| A3 | P2 | Mutations (Doré...) non appliquées aux modèles | `Builder.lua` (pet), `Config.lua` (`mutKeep`) | Non (nommer `Laine`, `Yeux`) |
| C3 | P2 | Kiosque posé sans normaliser le pivot | `ServerScriptService/Kiosk.lua` (:434) | Non (B3 pivot sol) |
| B-a | P3 | Aucune collision arbres/rochers/maisons/kiosque | `Assets.lua` (`place`), `Builder.lua`, `Kiosk.lua` | Non |
| B-b | P3 | Arbres flottants/déformés | `Assets.lua` (:783), modèles | Oui (B2) |
| C1 | P3 | Boutique d'œufs = planche | `Scenery.lua` (:558), nouveau module de vitrine | Oui (B4) + repli code |
| C2 | P3 | Centre du kiosque à refaire, toit à garder | `Kiosk.lua` (repli), modèle `hub.kiosk` | Oui (B3) |
| C4 | P3 | Place peu fournie | `DecorData.lua`, `Scenery.lua`, `Config.lua` (Map2) | Partiel |
| A4 | P3 | Mouton refusé (>40 Parts) / oreilles brunes du repli | `Builder.lua` (:527), modèle | Oui (B1a) |
| A5 | P3 | Hauteur calée sur boîte totale | `Builder.lua`, `Assets.lua` (`fitByPart`) | Non |
| C5 | P4 | Étals basiques | `Scenery.lua` (:569) | Oui (B5) |
| D1-D3 | P4 | Maisons : collision, garage/terrasse manquants, orientation à vérifier | `Builder.lua` (:1288+), modèles `house.l4/l5` | Oui (B6) |
| A6 | P4 | `Yeux` non utilisés, pas de clignement | `Animations.client.lua` | Non |
| A7 | P4 | `Config.petHeight` mort | `Config.lua` (:909) | Non |
| E1 | P4 | Eau en Glass, aucune demande | `Scenery.lua` | Non |
| (aucun) | P1 | Aucun problème bloquant relevé dans cette zone (le blocage « le jeu ne se lance pas » est clos selon l'utilisateur) | - | - |

Total : 0 P1, 4 P2, 7 P3, 6 P4 (hors sous-points).
