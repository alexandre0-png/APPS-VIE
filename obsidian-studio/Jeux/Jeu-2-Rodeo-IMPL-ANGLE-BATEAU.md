# Jeu 2 Rodéo : angle du bateau (caméra du zoo / hub)

Retour de test v116 : « L'ANGLE À CHANGER DU BATEAU ». Branche `angle-bateau` (base 408642f).
**Rien n'a été vu dans Studio.** Tout est vérifié par des projections calculées sous Lune : mêmes conventions que `CameraRig.project`, vraies boîtes du plan `ZooDeck`, vraie mise en page `HudLayout.hub`.

## Avant / après

| | Avant (v116) | Après |
|---|---|---|
| Point de vue | Derrière la poupe (cap 0), presque d'en haut : élévation 45° (40-62° possibles) | Trois-quarts. Paysage / PC : flanc tribord, cap 60-66°, soit un lacet de 24 à 30° par rapport au flanc. Portrait : derrière la poupe, cap 12° |
| Élévation | 45° | Paysage 31-34°, portrait 40-44° |
| Cadrage | Centré sur l'écran entier, rayon `span × 0,42` (portrait `× 0,62`) | Enclos, proue et canon dans la **zone libre** de l'interface (`HudLayout.hubFree`). Coque à l'écran, jamais sous la colonne de tuiles |
| Lecture | Pont vu comme un plan, proue et poupe coupées, enclos de profil, interface par-dessus | Bateau en long : proue et canon à droite, maison de poupe à gauche. Façades des enclos (côté +Z) de trois-quarts, animaux de profil |
| Mouvement | Aucun | Roulis 1,2° (6 s), tangage 0,6° (7,4 s), rotation lente ±2,5° (portrait ±5°, 40 s), respiration du recul ±1 % (9 s) |
| Champ | 50 | 42 à 60 selon la classe |

## Tableau unique `HubCamera.Profile` (à retoucher dans Studio)

| Classe | Pitch | Yaw | Fov | Fill | Margin | Swing | Breath |
|---|---|---|---|---|---|---|---|
| PhonePortrait (petit côté < 600, portrait) | 44 | 12 | 60 | 0,94 | 0,02 | 5 | 0,012 |
| TabletPortrait | 40 | 30 | 52 | 0,94 | 0,02 | 4 | 0,012 |
| PhoneLandscape | 31 | 66 | 46 | 0,95 | 0,02 | 2,5 | 0,01 |
| Desktop | 32 | 60 | 42 | 0,94 | 0,02 | 2,5 | 0,01 |
| Console | 34 | 60 | 44 | 0,92 | **0,05** | 2,5 | 0,01 |

Ce que veut dire chaque colonne :
- **Yaw** est le cap de la caméra autour du bateau : 0 = derrière la poupe (+Z), 90 = plein flanc tribord (+X).
- **Fill** est la part de la zone libre occupée par les enclos, la proue et le canon.
- **Margin** est le bord d'écran que rien d'utile ne franchit.

Les autres réglages :
- Mouvement commun (`HubCamera.Motion`) : `Roll` 1,2 sur `RollPeriod` 6 s, `Tilt` 0,6 sur 7,4 s, `SwingPeriod` 40 s, `BreathPeriod` 9 s. Bornes testées : `MaxSway` 1,5° et `MaxSwing` 6°.
- `PitchRetry` = { 0, 4, 8 } : si une pièce bouche la vue, l'angle monte de 8° au plus. Sinon les pièces gênantes deviennent translucides, comme avant.
- `ZooMaxDistance` passe de 320 à **380**. Le maximum mesuré est 349, au téléphone 390 × 844 avec 24 enclos.

La classe d'écran vient de `DeviceProfile.fromServices().Class` (console = `IsTenFootInterface`). À défaut, elle se déduit de la taille d'écran (`HubCamera.screenClass`).

## Comment c'est calculé (`HubCamera.frameZoo`, pur)

1. Le nombre de rangées vient de `opts.Slots` : attribut `PenSlots` du bateau, lu par le client. Sinon il se déduit du `span` envoyé par le serveur (`rowsFromSpan`, inverse de `ZooDeck.frame`).
2. Points du pont (`HubCamera.deckPoints`) :
   - **Key** : 4 coins de chaque parcelle, bout de la proue, bouche du canon. Ces points doivent tenir dans la zone libre.
   - **Hull** : coins du pont à l'avant et à la poupe, toit de la maison. Ces points doivent rester à l'écran et à droite des tuiles.
3. `HubCamera.solve` garde l'élévation et le cap **exacts**. Il cherche le recul et un **décalage de la caméra dans son plan** (droite / haut). Les points Key remplissent `Fill` de la zone libre et sont centrés sur elle ; les points Hull restent dans l'écran. Le calcul est itératif et amorti (racine du facteur, pas de 0,8) et converge en moins de 160 pas.
4. Test d'occultation : comme avant, segment entre le centre des points utiles et la caméra.
5. Zone libre (`HudLayout.hubFree`) :
   - horizontalement : de la droite de la colonne de tuiles au bord droit de la zone sûre ;
   - verticalement : du dessous de la barre du haut (pièces, aide, coffre, pastille) jusqu'au haut de la pile JOUER (sélecteur, tracker, animal de la semaine).
   - Le message court (passager) et le logo décoratif ne sont pas exclus.
   - La zone est ramenée à la taille de la vue 3D si l'interface et la caméra diffèrent.

Client (`WildRushClient`, bloc caméra du zoo) :
- `frameZoo(..., { Slots, Free, Class })` est appelé toutes les 0,25 s ;
- puis, à chaque image, `HubCamera.animate(frame, HubCamera.motion(os.clock(), classe))` et `CFrame.lookAt(...) * CFrame.Angles(0, 0, Roll)`, avec le lissage d'avant (`Lerp dt × 6`) ;
- aucune locale racine n'est ajoutée : seulement `hubState.deviceClass`, `hubState.slots` et `hubState.camClass`.

### Choix assumés

- **Oscillation rendue par la caméra.** Le roulis, le tangage et la respiration bougent la caméra autour du bateau ; le modèle du bateau ne bouge pas. Déplacer environ 1 200 pièces et les animaux en promenade (HubZoo les pose en coordonnées monde) à chaque image coûterait cher sur mobile, et désaccorderait les animaux du pont. À ≤ 1,5°, l'effet à l'écran est le même : bateau et décor oscillent doucement ensemble. Un vrai roulis du modèle (`BulkMoveTo`) est à évaluer dans Studio si l'effet ne suffit pas.
- **Clics des enclos.** `PenSelect` lance son rayon depuis la caméra de l'image (`ScreenPointToRay`). Il suit donc le mouvement. Les zones de clic (boîtes des modèles `Pen`) ne bougent pas.
- **Portrait.** Toutes les parcelles restent à l'écran (exigence de cadrage complet). Il n'y a donc pas de cadrage « rangée active » avec défilement. La vie vient de la rotation lente (±5°, 40 s) et de la respiration.
- **Animaux articulés côté serveur.** `ZooHerd.cameraPoint` (animaux articulés = les plus proches de la caméra) suit le cap PC (`ZooHerd.CameraYawDeg` = 60 = `Profile.Desktop.Yaw`, vérifié par test). Le serveur ne connaît pas l'écran du joueur : en portrait, ce ne sont pas exactement les plus proches.
- **Séquence de départ.** `LaunchSeq` part de la caméra courante. Sans changement de code, elle part maintenant de la vue de trois-quarts. Le roulis (≤ 1,2°) est remis à zéro dès la première image de l'approche, car `LaunchCannon` utilise `CFrame.lookAt` sans roulis : petit raccord à vérifier dans Studio.

## [HubDiag]

Nouveaux champs de la ligne `[HubDiag]` :
- `camClass=<classe>` ;
- `profile=<pitch>/<yaw>/<fov>/<recul>` (cadrage retenu) ;
- `shift=<x>,<y>` (décalage dans le plan de la caméra).

La source est `HubZoo.setFrameSource`, branché par le client sur `hubState.frame`. Les seuils des verdicts ne changent pas : `BOAT_GIANT` > 400, `BOAT_HIDDEN`, `CAM_FAR` > 400. Le recul maximal de 380 reste sous `CAM_FAR`, et le test vérifie la distance au centre de la coque.

## Tests

**Nouveau : `tests/angleBateau.luau` (516 vérifications).**
- **Profil.** Plages d'élévation (paysage 30-35, portrait 38-45), lacet de 20 à 30° depuis le flanc en paysage, champ, marge console 5 %, roulis et tangage ≤ 1,5, rotation ≤ 6.
- **Écrans et tailles de zoo.** 360 × 640, 390 × 844, 844 × 390, 768 × 1024, 1920 × 1080, 1280 × 720 et console 1920 × 1080 (insets 5 %), avec 1, 6, 12, 18 et 24 enclos, sur les vraies boîtes du plan. Pour chacun :
  - centre du bateau projeté dans la zone libre ;
  - parcelles, proue et canon dans la zone libre ;
  - coque à l'écran, hors colonne ;
  - élévation égale au profil ;
  - vue dégagée (ou ≤ 2 pièces translucides) ;
  - recul ≤ 380 ;
  - HubDiag sans alerte ;
  - projection identique à `CameraRig.project`.
- **Zones de clic.** Le centre de chaque enclos projeté ne tombe sous aucun élément d'interface : tuiles, barre du haut, JOUER, sélecteur, boss, tracker, semaine.
- **Mouvement.** Sur 80 s :
  - tout reste à l'écran, avec un débord ≤ 3 % hors de la zone libre ;
  - bornes respectées ;
  - moins de 1 % du recul par 0,5 s ;
  - continu à 60 images/s (≤ 0,03° par image) ;
  - déterministe ; NaN tolérés.
- **Départ.** Canon visible dans la vue du zoo ; la séquence part de cette vue ; l'approche ne passe dans aucune pièce ; la bouche reste visible derrière le canon.
- **Branchements.** Appel client (zone libre, parcelles, mouvement, roulis, classe), HubDiag, HubZoo, ZooHerd.

**Tests existants adaptés (aucun seuil affaibli sans raison).**
- `tests/zoodeck.luau` : élévation [40, 62] → **[28, 53]**. L'ancienne plage imposait la vue presque du dessus que l'utilisateur refuse. La nouvelle = plages du profil (paysage 30-35, portrait 40-45) + 8 au plus (`PitchRetry`). Le nombre d'enclos à l'écran, la vue dégagée et le recul ne changent pas.
- `tests/hubzoo.luau` :
  - même changement de plage d'élévation (même raison) ;
  - la recherche textuelle de l'appel client suit le nouvel appel sur plusieurs lignes, avec le même centre `{ x = c.X, y = c.Y, z = c.Z }` ;
  - la garde NaN de `zooRadius`, fonction supprimée (cadrage centré remplacé), est remplacée par la même garde sur `rowsFromSpan` ;
  - « canon hors champ » est **gardé** : c'est pour lui que le portrait est passé à pitch 44 et fov 60.
- `tests/runtime.luau` (« hub lisible ») : l'élévation était mesurée de la caméra au centre du zoo (~45 ± 1, FOV 50). Elle se lit maintenant sur la direction du regard (`LookVector`), car la caméra est décalée dans son plan. Elle doit valoir `Profile.Desktop.Pitch` (écran 800 × 600) à ±1,6° près (tangage ≤ 0,6 du mouvement), ou jusqu'à +8 en cas d'occultation. Le FOV doit valoir `Profile.Desktop.Fov`.
- `tests/enclosgrands.luau`, `hublisible.luau` et `artwiring.luau` : aucun changement, ils passent tels quels. Le cadrage complet sur 4 écrans d'`enclosgrands` (tous les coins, la proue) tient toujours avec le nouveau calcul.

## À régler / vérifier dans Studio

1. Impression générale sur PC 1920 × 1080 et sur téléphone (émulateur : iPhone 390 × 844 et 844 × 390) :
   - bateau en long, proue et canon à droite ;
   - maison de poupe visible à gauche, sans passer sous les tuiles ;
   - ciel et îlots en fond.
   Retouches : `Pitch` / `Yaw` / `Fov` dans `HubCamera.Profile`.
2. Téléphone en paysage (844 × 390) : la zone libre ne fait que ~134 px de haut. Les enclos d'un zoo de 24 parcelles font ~17 px. Si c'est trop petit : alléger la pile JOUER en paysage (`HudLayout.hub`), ou autoriser les parcelles du fond à passer sous le message passager (`HudLayout.hubFree`).
3. Les dirigeables du flanc tribord (+X), au premier plan, peuvent couvrir le bord des enclos de la colonne x = +23,8. Si c'est gênant : `Yaw` 66-70 ou `Pitch` +2.
4. Mouvement : vérifier qu'il n'y a ni mal de mer ni tremblement (roulis 1,2° sur 6 s). Si c'est trop : `HubCamera.Motion.Roll` à 0,8.
5. Lire la ligne `[HubDiag]` : `camClass`, `profile`, `shift` et verdict `OK`.
6. Clic sur les enclos pendant le mouvement (PenSelect) ; séquence JOUER → canon (raccord du roulis à la première image).
