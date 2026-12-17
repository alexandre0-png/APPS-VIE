# Rodéo : caméra de course, retours v98 (S5) - 2026-12-14

Retour S5 : « angle de la caméra toujours pas bon, se recaler sur Rodeo Stampede d'origine ». Ce retour suit R10 (v95), qui avait passé l'élévation de 60° à 52° et le cavalier de 0,68 à 0,55 de la hauteur d'écran.
Branche `retours2-camera`, base 0e00634. Tests Lune seulement : **rien n'a été vu dans Studio**.

## 1. Ce qui n'allait pas (diagnostic)

- v95 s'appuyait sur une seule estimation « pitch ~45° ±8° » (audit-final/J §2) et l'a appliquée à l'**axe optique** avec un champ vertical de 55°. Or l'aplatissement mesuré sur les taches de sol correspond à l'angle **du rayon qui va vers le point mesuré**, pas à celui de l'axe.
- Résultat v95 en portrait 390x844 : le rayon vers le cavalier faisait **~57°** avec le sol. Autour du cavalier, la vue était donc nettement plus plongeante que la référence, qui est à ~42°. Le grand champ (55°, porté à 58-64° pendant les sauts) déformait aussi beaucoup le bas de l'écran : le rayon y atteignait ~80°, presque à la verticale.
- Le « 0,55 » de v95 mesurait le **torse et la tête** du cavalier. La caméra vise la **racine** (les hanches, ~7 studs au-dessus du sol), qui est à ~0,60 sur les images ; le sol sous la monture est à ~0,66.
- Le champ du client était `55 + clamp(vitesse × 0,3, 8, 22) × 0,4`, soit +3,2 à +8,8° pendant les sauts : un « zoom arrière » qui n'existe pas dans la référence.

## 2. Mesures sur les images de référence (`reference-rodeo/ref_t*.jpg`, `ref2_t*.jpg`, planches)

Captures d'iPhone en portrait (rapport 0,46), sans aucun horizon : le sol remplit tout l'écran.

| Mesure | Méthode | Valeur | Incertitude |
|---|---|---|---|
| Aplatissement des taches de sol (hauteur/largeur) | segmentation des taches vert foncé (script Python, filtre médian) sur 9 images, 10 taches retenues | haut d'écran (y 0,06-0,15) : **0,33-0,45** ; y 0,26-0,32 : **0,46-0,47** ; y 0,38-0,49 : **0,59-0,69** ; y 0,71 : **0,65** | les taches sont irrégulières, ±0,08 par tache |
| Anneau de cubes à l'atterrissage, au pied de la monture | boîte englobante (ref2_t10s : 165 × 110 px ; planches 242 m, 16 m) | **0,60-0,72**, soit un rayon à ~37-46° (milieu ~42°) | ±4° |
| Élévation du rayon e(y) = asin(aplatissement) | ajustement de e(y) = pitch + atan((2y-1)·tan(FOV/2)) | e(0,1) ≈ 23°, e(0,5) ≈ 37°, e(0,7) ≈ 41-43° : **axe ~37°, FOV vertical ~33°** | ±5° (axe), ±8° (champ) |
| Taille apparente des buffles selon la hauteur | largeur des cornes : ~50 px vers y 0,12, ~62-65 px vers y 0,5 (ref2_t7s) | rapport ~0,8, soit **axe ~39°, FOV ~25°** | ±0,1 sur le rapport (buffles de tailles diverses) |
| Racine (hanches) du cavalier | images ref2_t7s, t10s, planches | y ≈ **0,58-0,62** (tête ~0,52 ; sol sous la monture ~0,66) | ±0,03 |
| Cavalier en largeur | planches | x ≈ 0,32 (tiers gauche ; couloir en S) | non repris (voir §5) |
| Roulis | arêtes verticales des termitières et des arbres | **nul** (arêtes verticales à l'écran) | ±1° |

Synthèse : **axe ~37-40°, champ vertical étroit ~25-35°**. La perspective est faible : un objet en haut d'écran fait ~0,6 à 0,8 fois sa taille près du cavalier, ce qui donne l'aspect « isométrique » des fiches publiques. Le rayon vers le cavalier est à ~42°.

## 3. Recherche web (2026-12-14, aucun code ni asset copié)

- TouchArcade (test, 2016-06-27) : les animaux « stampede up the screen » : caméra derrière le cavalier, la course monte vers le haut de l'écran ; style voxel « reminiscent of Crossy Road ».
- Pocket Gamer (test) : animaux « sprinting through a valley », jeu au doigt (portrait).
- Fandom (Rodeo Stampedia) : jeu « mobile only », donc aucune référence en paysage.
- Crossy Road, même famille visuelle, éditeur Yodo1 sur Android, moteur Unity : « isometric perspective » (Pocket Gamer), « Diagonal-down » (MobyGames). Le making-of (PocketGamer.biz) rapporte que la caméra a été tournée parce que « voxels look better at an angle ». Ces sources confirment une vue en biais à perspective faible ; aucune ne chiffre l'angle.
- Rappel R10 : Gamepressure (« isometric projection »), Multiplayer.it (« visuale isometrica »).
- Limite : aucune valeur officielle de caméra n'est publiée. Les chiffres viennent des mesures du §2.

## 4. Valeurs appliquées : `CameraRig.Profile`, seul tableau à retoucher

| Grandeur (`CameraRig.Profile`) | Avant (v95) | Après (v98 S5) | Référence mesurée |
|---|---|---|---|
| `PitchDeg` (axe, portrait) | 52 | **40** | 37-40 (±5) |
| `Fov` (vertical, portrait) | 55 | **38** | 25-35 (±8) ; 38 garde une marge de confort |
| `LandscapePitchDeg` / `LandscapeFov` | 52 / 55 | **40 / 38** | (pas de référence en paysage) |
| `RiderScreenY` (racine du cavalier) | 0,55 | **0,60** | hanches 0,58-0,62 |
| Élan du champ pendant un saut (`LeapFovMin`/`Max`) | +3,2 à +8,8° | **+1 à +3°** | aucun zoom visible dans la référence |
| `RaceZoomOut` (recul R11) | ×1,12 | ×1,12 (inchangé) | règle R11 |
| `VisibleWidth` (largeur au niveau du cavalier, portrait) | 66 × 1,12 | inchangé | les deux pieds de falaise restent à l'écran |
| `MinSeeAhead` (sol visible devant, minimum) | (n'existait pas) | **120 studs** | saut courant (~85) + plongeon (16) + marge |
| `MaxDistance` | 160 × 1,12 | **230 × 1,12** | nécessaire avec un champ de 38° |
| Roulis | 0 | 0 | 0 |

Effet calculé (modèle de `CameraRig`, cible à 7 studs du sol) :

| Écran | Grandeur | Avant | Après | Référence |
|---|---|---|---|---|
| Portrait 390x844 | rayon vers le sol du cavalier | 56° | **45°** | ~42° (±4) |
| | caméra -> cavalier | 154 studs | **233 studs** (hauteur ~169) | - |
| | sol visible devant / derrière | 188 / 65 | **253 / 71** | ~140-190 / ~62 (échelle 1 m ≈ 3,1 studs, ±30 %) |
| | sol sous la monture à l'écran | 0,57 | **0,63** | ~0,66 |
| Paysage 1280x700, 1920x1080 | caméra -> cavalier | 54 studs | **138 studs** | - |
| | sol visible devant / derrière | **66** / 23 | **120** / 42 | - |
| | rayon vers le sol du cavalier | 59° | **46°** | - |
| | pieds de falaise à l'écran | x 0,23 / 0,77 | x 0,33 / 0,67 | - |

Le sol visible devant est plus grand que dans la référence parce que notre plaine est plus large : 74 studs doivent tenir à l'écran pour garder les falaises visibles (règle v80), contre ~52 dans la référence. Pour garder ces angles, la caméra doit donc reculer.

Stabilité inchangée : filtre `CameraStabilizer` (amorti critique, indépendant du dt), cap fixe, pas de tangage pendant les sauts, secousses volontaires inchangées.

## 5. Choix non retenus

- **Cavalier dans le tiers gauche (x ≈ 0,32) et lacet** : dans la référence, ils servent à garder la grande courbe en S du couloir dans le cadre. Notre couloir est droit, et les deux falaises doivent rester visibles (tests `vuev3` et `renderdiag`).
- **Champ de 25-30°** (valeur la plus probable de la mesure) : en portrait, la caméra devrait alors reculer à ~300 studs. Brume et niveau de détail deviendraient visibles. 38° est le compromis : il reste dans l'incertitude haute de la mesure. Pour s'approcher encore de la référence, essayer `Fov = 34` (la caméra passe à ~262 studs).

## 6. Diagnostic en jeu : `[RenderDiag]`

Le champ `rig=` imprime désormais tout le profil, et un champ `pitch=` donne l'élévation réelle lue sur la CFrame :

```
rig=d251.4/port/p40.0/f38.0/ry0.60/see253+71/v98-s5 ... pitch=40.0
```

Lecture des champs :
- `d` : distance du point visé à la caméra ;
- `port` / `land` : portrait ou paysage ;
- `p` : élévation de l'axe ;
- `f` : champ vertical ;
- `ry` : position verticale du cavalier à l'écran ;
- `see` : sol visible devant + derrière, en studs ;
- le dernier mot est le nom du profil.

**Si l'angle ne convient toujours pas** : envoyer une capture de course avec la ligne `[RenderDiag]`, et dire si la vue doit être « plus plate » (baisser `PitchDeg`) ou « moins zoomée » (monter `Fov`). On ne retouche alors que `CameraRig.Profile`.

## 7. Tests (rien d'affaibli sans explication ; plages recentrées et commentées dans les fichiers)

- `vuev3` :
  - élévation 40 ± 6 (avant 45 ± 8, issue d'une seule mesure) ;
  - nouveaux contrôles : champ entre 30 et 45° ; rayon vers le sol du cavalier entre 38 et 49° ; sol visible devant ≥ `MinSeeAhead` ; élan du saut ≤ 3° ; retouche à chaud de `Profile` prise en compte ;
  - cavalier attendu à 0,60 (avant 0,55).
- `renderdiag` :
  - distance caméra-cavalier < 260 (avant < 170 ; portrait ~233) ;
  - en paysage, l'ancien contrôle « distance = MinDistance » devient « sol visible devant = MinSeeAhead » et « caméra plus proche qu'en portrait » ;
  - nouveau format du champ `rig=` et nouveau champ `pitch=`.
- `difficulte` :
  - profondeur visible devant attendue entre 150 et 300 (avant entre 40 et 200). Le décor client est construit ≥ 300 studs devant (2 × 150) et le serveur ≥ 450 ;
  - la simulation du bot humain est inchangée : 5/12 graines mortes avant 5 000 m, moyenne 4 160 m.
- `depart` : la borne haute de distance passe de 160 à 230. Le contrôle « × 1,12 sur les deux bornes » est conservé.
- `runtime` :
  - élévation attendue entre 34 et 46° (avant > 48,6°) ;
  - champ de course 38 (avant 55) ;
  - le contrôle d'élan du saut porte sur un champ entre 38,05 et 41 (avant > 50,5, toujours vrai avec une base de 55).

## 8. Risques et points à juger dans Studio

- **Brume** : la caméra est à ~233 studs du cavalier en portrait (154 avant). L'Atmosphere de course est plafonnée (Density 0,06), mais le voile augmente avec la distance. Si la scène paraît laiteuse, la ligne `atm=` le dira : baisser `RunCaps.Density` (périmètre éclairage), ou monter `Fov` dans le profil.
- **Paysage (PC, Studio)** : le cavalier paraît plus petit qu'avant (caméra à 138 studs au lieu de 54), parce qu'on voit 120 studs devant au lieu de 66. Si c'est trop loin : baisser `MinSeeAhead` (par exemple à 90).
- **Faune d'ambiance** : `FaunaPlan.SpawnAhead` = 110 studs, désormais à l'intérieur du champ visible en portrait. Un oiseau peut apparaître d'un coup en haut de l'écran (cosmétique, hors périmètre caméra).
- **Ombres et niveau de détail** à ~250 studs : `camera.Focus` est posé sur le point visé, ce qui doit suffire. À vérifier.
- Mesures faites sur des captures vidéo compressées, avec des taches de sol irrégulières : ±5° sur l'axe, ±8° sur le champ.
- Rien n'a été vu dans Studio ni sur un vrai téléphone.

## Vérifications

- `tools/run_tests.sh` : rc=0, aucun « ECHEC » ;
- `stylua --check src` : propre ;
- `rojo build default.project.json` : OK.
