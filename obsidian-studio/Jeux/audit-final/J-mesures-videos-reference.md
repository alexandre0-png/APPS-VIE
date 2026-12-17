# J - Mesures sur les deux vidéos de référence (Rodeo Stampede, capture iPhone)

Lecture seule : aucun fichier de jeu modifié. Images extraites dans `/tmp/claude-0/s/308825940193/scratchpad/vidmes/` (planches `sheet_a_*.png`, `sheet_b_*.png` à 4 i/s ; recadrages du compteur `cs_a_*.png`, `cs_b_*.png` à 8 i/s ; `xs_a.png`, `xs_b.png`, `ys_b.png`, `es_a.png`, `es_b.png` pour les événements fins).

- **Vidéo A** = `b0a16849…02-26-07` (13,0 s). Le compteur démarre à 76 m (la capture commence en cours de course), le cavalier est à pied puis enchaîne buffle, éléphant, buffle, buffle. Fin de course à 447 m (t = 10,9 s).
- **Vidéo B** = `402d7465…14-11-03` (13,6 s). Départ à 0 m (fondu blanc à t = 0), le cavalier est déjà sur une monture spéciale (rouge/noire à motifs, plus lente) et ne change JAMAIS de monture. Fin de course à 259 m (t = 11,1 s).
- Le « m » est le compteur du jeu, pas un mètre réel. Lecture visuelle du compteur à 8 i/s (± 1 m sur chaque lecture, quelques chiffres ambigus : A idx 13 = 133/134 ; temps ± 0,06 s).

## 1. Courbe de vitesse

### 1.1 Distance lue (extraits, t en s)

| t (s) | A : d (m) | B : d (m) |
|---|---|---|
| 0,0 | 76 | ~11 (démarrage, fondu blanc) |
| 0,5 | 92 | 20 |
| 1,0 | 111 | 30 |
| 2,0 | 150 | 51 |
| 3,0 | 181 | 72 |
| 4,0 | 208 | 92 |
| 5,0 | 253 | 110 |
| 6,0 | 293 | 132 |
| 7,0 | 332 | 157 |
| 8,0 | 368 | 182 |
| 9,0 | 391 | 207 |
| 10,0 | 426 | 231 |
| 10,9 | 447 (arrêt) | 256 |
| 11,1 | - | 259 (arrêt) |

### 1.2 Vitesse moyenne par seconde (m/s, ± 2 m/s à cause de la quantification du compteur)

| Fenêtre | A | B |
|---|---|---|
| 0-1 s | 35 (à pied) | ~18 (démarrage) |
| 1-2 s | 39 | 21 |
| 2-3 s | 31 | 21 |
| 3-4 s | 27 (saut) | 20 |
| 4-5 s | 45 (éléphant) | 18 |
| 5-6 s | 40 (éléphant) | 22 |
| 6-7 s | 39 | 25 |
| 7-8 s | 36 | 25 |
| 8-9 s | 23 (saut) | 25 |
| 9-10 s | 35 | 24 |
| 10-11 s | (chute) | 25 |
| **Moyenne** | **34** | **22** |

### 1.3 Vitesse par état (vidéo A, très marqué)

| État | Vitesse compteur |
|---|---|
| À pied (départ, 76-130 m) | 35-36 m/s |
| Sur buffle | 31-37 m/s |
| Sur éléphant | ~41 m/s (pointes 45) |
| **En l'air (saut entre animaux)** | **24-25 m/s, constant sur 3 sauts** (25 / 25 / 25) |
| Atterrissage sur un animal | « claquage » instantané : +14 m (213 -> 227 en 0,125 s) et +9 m (391 -> 400) en une image de compteur |

La vitesse dépend donc de la monture (éléphant > buffle > pied > air). En B la monture spéciale donne 20-25 m/s.

### 1.4 Vitesse aux jalons

| Jalon | A (t ; v locale ±0,5 s) | B (t ; v locale ±0,5 s) |
|---|---|---|
| Départ | n/a (déjà lancé ; 35 m/s à 76 m) | 16 m/s (2 m par 0,125 s) |
| 100 m | 0,75 s ; 37 m/s | 4,5 s ; 18 m/s |
| 200 m | 3,75 s ; 25 m/s (en vol) | 8,75 s ; 26 m/s |
| 300 m | 6,25 s ; 41 m/s (éléphant) | non atteint |
| 400 m | 9,1 s ; 34 m/s | non atteint |

### 1.5 Accélération

- B (seul départ à 0 m exploitable) : 16 m/s à t = 0,2 s, ~22 m/s à t = 1 s, soit ~5-6 m/s² pendant 1 s (incertitude +/- 2). Ensuite quasi plateau : 20-21 m/s jusqu'à 100 m, puis creux 18 m/s, puis +5 m/s sur ~150 m (~3 m/s par 100 m) jusqu'à 25 m/s vers 150-260 m.
- A : pas de départ visible ; la variabilité (23 à 45 m/s) vient du changement de monture, pas d'une rampe. Pas de décélération visible avant la chute.
- Le compteur est strictement monotone et ne recule jamais ; il s'arrête net à la chute.
- Les deux vidéos ne concordent pas sur le niveau absolu (A ~34, B ~22 m/s à distance égale 76-260 m). Cause non tranchée avec 2 échantillons : monture (la plus probable) ou paramètre de course différent. Les deux restent des bornes valides.

## 2. Cadrage de caméra (écran 1206 x 2622)

| Mesure | Valeur | Incertitude |
|---|---|---|
| Largeur du cavalier (torse + bras, vu de dessus/arrière) | ~80 px = 6,6 % de la largeur ; torse seul ~45 px (3,7 %) | +/- 10 % |
| Largeur visible au niveau du cavalier | **~15 largeurs de cavalier** (bras) = ~26 largeurs de torse | +/- 15 % |
| Hauteur du cavalier à pied (chapeau-pieds) | ~300-330 px = ~12 % de la hauteur d'écran | +/- 15 % |
| Monture (buffle) | ~120-140 px de large ; éléphant ~300 px | +/- 20 % |
| Position du cavalier à l'écran | **x = 0,28-0,38 L** (moyenne ~0,32), y = 0,50-0,62 H (moyenne ~0,55) | +/- 0,05 |
| Début de A (à pied) | x = 0,48 -> 0,37 en ~1,2 s (glissement progressif vers la gauche) | |
| Pitch estimé | **~45° de vue par rapport au sol (+/- 8°)** : les taches de sol circulaires sont aplaties à 0,55-0,65 de leur largeur (sin 35-40°) ; vue plongeante en perspective modérée, léger grand-angle | |
| Profondeur visible | ~45-60 m devant le cavalier (haut d'écran), ~20 m derrière ; total ~70-80 m compteur | +/- 25 % |
| Suivi latéral | PAS centré sur le cavalier : le cavalier reste dans le tiers gauche, la caméra se décale pour garder le couloir (falaise rouge à droite, ou grande courbe en S) dans le cadre ; transitions douces, aucun à-coup observé | |
| Suivi vertical | Cavalier à ~55 % de la hauteur ; la caméra ne bouge pas en tangage pendant les sauts (le cavalier reste à la même hauteur d'écran en vol) | |

Échelle compteur -> studs (à confirmer) : vitesse du sol mesurée au niveau du cavalier ~16 px/m (axe de profondeur, largeur 400 px) -> par la perspective ~24 px/m en horizontal (largeur 400 px) = ~72 px/m en pleine résolution. Avec un torse de cavalier = 2 studs = 45 px, 1 stud ~ 23 px, soit **1 m compteur ~ 3,1 studs (plage 2,3-4,2)**. L'hypothèse 1 m = 3,5 studs est donc compatible, légèrement haute. Elle revient à dire : **1 m ~ 0,9 largeur de cavalier (bras)**.

## 3. Animaux sauvages

### 3.1 Nombre visible à la fois (hors monture, hors vautour perché)

| Vidéo | Min | Médiane | Max | Remarque |
|---|---|---|---|---|
| A | 1 | 3 | 5 | 4-5 au début (76-210 m) ; 1-3 entre 270 et 450 m |
| B | 2 | 4 | 5 | 3 au départ, 4-5 de 5 s à 10 s |

Comptage échantillonné toutes les 0,25 s sur les planches (précision +/- 1). Densité typique : **~3-4 animaux en champ visible** (~75 m de profondeur), soit **~4-5 animaux par 100 m de piste**.

### 3.2 Groupes et espacements

- Peu de solitaires. Les buffles sont en **paires** (très fréquent : deux buffles côte à côte à ~2-4 largeurs de cavalier de distance latérale) et en **trios en file décalée** (B de 5 s à 10 s : trois buffles étagés en diagonale, pas de 6-10 m en profondeur et 2-6 m latéralement).
- Espacement voisin dans un groupe : **~3-6 m (3-6 largeurs de cavalier)** latéral, **~6-12 m** en profondeur. Entre groupes : **~15-30 m**.
- Éléphants : toujours **solitaires** (2 distincts dans A : un à gauche au départ, 78-103 m, qui est dépassé ; un à droite à 141-204 m qui sera lassoé à 210 m ; un 3e est l'éléphant quitté à 317 m).
- Le groupe de buffles est en pointillé de cubes de poussière (3-6 cubes beiges derrière chaque animal en mouvement).

### 3.3 Direction et vitesse relative

- **Tous les animaux sauvages courent dans le même sens que le joueur** (vers le haut de l'écran, de dos), en parallèle, sans latéral notable, aucun à contresens, aucun sur place franc, aucun ne fonce vers le joueur.
- Vitesse propre estimée (comparaison du défilement avec le décor fixe) : **~4-10 m/s pour les buffles, ~8-10 m/s pour les éléphants**, soit **10-30 % de la vitesse du cavalier** (+/- 50 % relatif : mesure indirecte). Le cavalier les rattrape donc à ~15-30 m/s.
- Les animaux qui sont rattrapés défilent vers le bas de l'écran en ~3-4 s depuis l'apparition en haut jusqu'au niveau du cavalier.

### 3.4 Espèces et animaux perchés

- Buffle du Cap (gris foncé, cornes blanches) : ~85 % des animaux. Éléphant gris : rare. Vautour/oiseau noir à tête rose **perché sur le sommet de termitières à gradins** (une fois dans A : 334-376 m ; une fois dans B : 93-145 m) : immobile, ~1 largeur de cavalier, ne s'envole pas pendant le passage.
- Pas d'autre espèce vue.

## 4. Obstacles et décor

| Élément | Fréquence mesurée | Répartition |
|---|---|---|
| Arbres voxel (acacia/baobab, 1-3 largeurs de cavalier de haut) | A : ~9/100 m sur 76-210 m, ~0,5/100 m ensuite ; B : ~6/100 m | **Disposition naturelle, non alignée** ; centre et bords, souvent par 2-3 en grappes lâches |
| Termitières / rochers (flèches de 2-3 largeurs, ou gradins) | A : ~1,5/100 m (76-210 m) puis ~3,4/100 m ; B : ~2,3/100 m | Surtout en bordure du couloir et autour de la ligne de course ; quelques-unes sur le trajet |
| Arbustes / touffes vertes (petits cubes verts) | ~5-8/100 m à partir de 330 m (A) | Dispersés, non bloquants |
| Total obstacles (arbres + termitières) | **5-8 par 100 m** (moyenne ~6) | |

- **Falaises** : strates orange/rouge voxel en escalier, côté gauche en haut de l'image et côté droit en bas, en grande courbe en S sur toute la course ; sur le dessus, plateaux d'herbe verte à gradins. Le couloir jouable est large (~15 largeurs de cavalier visibles) et change de largeur. Les bords sont infranchissables (on ne les touche pas dans les vidéos).
- **Herbe / sol** : sol beige craquelé, taches vert foncé en cercles pixelisés (décor pur, ~1 par 40 m), cailloux brun-rouge minuscules (décor).
- **Traînées de cubes** : cubes beige clair semi-transparents lâchés derrière chaque pied d'animal en course (3-6 cubes espacés d'~1/3 de largeur de cavalier, durée de vie ~1 s) ; anneau de cubes (rayon ~3 largeurs) + gerbe de 20-30 cubes à l'atterrissage sur un animal ; cubes dorés à pièces ($1) en petits groupes de 2-3.

## 5. Événements

### 5.1 Séquence lasso / saut / atterrissage (vidéo A, 4 sauts)

| Saut | Départ -> atterrissage | Durée en l'air | Résultat |
|---|---|---|---|
| 1 (à pied -> buffle) | 1,0 s -> 1,6 s | 0,6 s | monté (anneau de cubes + explosion) |
| 2 (buffle -> éléphant) | 3,4 s -> 4,3 s | 0,8-0,9 s | monté |
| 3 (éléphant -> buffle) | 6,4 s -> 7,2 s | 0,8 s | monté |
| 4 (buffle -> buffle) | 7,65 s -> 9,0 s | 1,3 s | monté |
| 5 (buffle -> ?) | 9,4 s -> 10,85 s | 1,4 s | **raté : retombe au sol, fin de course** |

- Durée du saut 0,6-1,4 s selon la distance ; plafond observé ~1,4 s. Vitesse horizontale en l'air 24-25 m/s (constante).
- Pendant le saut, un **anneau jaune en tirets** (~3 largeurs de diamètre) se dessine autour du cavalier (zone de portée du lasso). L'animal visé est surligné en **jaune uni** au moment de l'accroche (A à 1,5 s, 4,0 s, 7,0 s).
- **L'animal ne s'arrête pas** : l'ancienne monture continue sa course (elle dérive vers le bas de l'écran en ~1 s car le cavalier va plus vite en vol) ; la cible continue aussi à courir devant, à vitesse constante. Pas d'effet « temps figé ».
- Atterrissage : décalage instantané de +9 à +14 m sur le compteur (le cavalier « claque » sur l'animal), anneau de cubes qui s'élargit puis gerbe de cubes ; cavalier assis face vers l'avant.
- Texte tuto « Maintiens appuyé » dans un cercle en tirets à 4,0 s dans A (aide à tenir pour armer le lasso).

### 5.2 Marqueurs « ! » rouges (uniquement vidéo B, de 7,5 s à 9,4 s)

- Un « ! » rouge + une flèche rouge pointant vers la droite apparaissent à côté du cavalier, **clignotent à ~3 Hz** (7 clignotements en ~2 s) et la monture **flashe en rouge** en même temps.
- Condition d'apparition : **un groupe de 2-3 buffles sauvages court juste à côté/à droite du cavalier à 1-3 largeurs de distance** (7,5-9,4 s). La flèche pointe vers eux. Disparition quand ils s'éloignent (> 9,5 s). Aucun « ! » dans B de 0 à 7,4 s (pas d'animal proche), ni dans A (animaux jamais à moins de ~3 largeurs hors lasso).
- Interprétation : avertissement de **proximité / collision latérale** avec un autre animal (alerte de danger du côté signalé). Aucun contact réel n'est observé (pas de perte). Confiance moyenne (une seule séquence).

### 5.3 Explosions de cubes
- À chaque atterrissage sur un animal (anneau + gerbe). À la chute : gerbe blanche (flash ~0,2 s) + explosion de cubes beiges sous le cavalier éjecté.

### 5.4 Compteur de pièces (B uniquement)
- Apparaît en haut à droite seulement quand on ramasse des pièces : « 122 252 (+3) » à 10,2 s, « (+6) » à 10,5-10,9 s, « (+9) » à 11,1 s. 3 ramassages groupés (cubes dorés « $1 ») en 0,9 s ; total de partie « 122 258 » affiché ensuite. Absent dans A (aucune pièce prise).

### 5.5 Écran « Continuer ? »
- Apparaît 0,2-0,3 s après l'arrêt du compteur (A : arrêt 10,9 s, écran à 11,15 s ; B : arrêt 11,1 s, flash de chute 11,15-11,35, écran à 11,40 s).
- Compte à rebours **7, 6, ...**, **~1 s par chiffre** (B : « 7 » 11,40-11,50 puis « 6 » de 11,53 à ≥ 12,4 s ; A : « 7 » de 11,15 à ≥ 11,9 s). Valeur de départ probable 7 (donc ~7 s de décision).
- Contenu : bouton vidéo (pub) violet, bouton 900 pièces bleu, croix de fermeture rouge en haut à droite, bandeau « Gagnez plus de pièces au cours du tour / Animaux rares supplémentaires ». Fond de partie figé et teinté violet.

### 5.6 Causes de défaite
- **A** : saut raté (aucun animal à portée) -> le cavalier retombe au sol à 447 m, 10,9 s. Pas d'obstacle impliqué.
- **B** : la monture entre en **collision avec un arbre voxel** (acacia) à 10,9-11,1 s (259 m), juste après le ramassage de pièces ; le cavalier est éjecté (flash blanc + explosion). Aucun « ! » n'a précédé cette collision : l'avertissement ne couvre pas les arbres.

## 6. Rythme de jeu

| | A | B |
|---|---|---|
| Montures successives (instant d'accroche) | 1,6 s ; 4,3 s ; 7,2 s ; 9,0 s | 1 seule (de 0 à 11,1 s) |
| Intervalle entre deux animaux montés | **2,6 ; 2,9 ; 1,8 s (moyenne ~2,4 s)** | n/a |
| Durée sur un même animal | buffle 1,7 s ; éléphant 2,1 s ; buffle 0,45 s ; buffle 0,45 s | **11 s** (monture spéciale) |
| Durée en vol entre deux animaux | 0,6-1,4 s | n/a |
| Distance parcourue entre deux accroches | ~60-95 m | n/a |
| Durée totale des courses | 13 s de vidéo / ~10,9 s de jeu pour 371 m | 11,1 s pour 259 m |

Rythme visé par le jeu de référence : un animal en ~2-3 s, séquence « court-saute-monte » quasi continue, avec des bouts de monte très courts (0,45 s) quand l'animal suivant est déjà à portée.

## 7. VALEURS CIBLES proposées pour notre jeu

Hypothèses : 1 m compteur ~ 3,1-3,5 studs (cavalier à 2 studs de torse). Incertitude globale +/- 30 % sur les valeurs en studs (+/- 15 % sur les m/s).

| Paramètre | Valeur cible | Plage | Incertitude |
|---|---|---|---|
| Équivalence | 1 m = **3,3 studs** | 2,3-4,2 | +/- 30 % |
| Vitesse initiale | **16 m/s (~53 studs/s)** | 14-20 | +/- 20 % |
| Rampe de départ | 16 -> 22 m/s en 1 s (~5 m/s²) | | +/- 40 % |
| Vitesse à 100 m | **22 m/s (~73 studs/s)** | 18-37 | A et B divergent |
| Vitesse à 200 m | **26 m/s (~86 studs/s)** | 25-26 | +/- 15 % |
| Vitesse à 300 m | **31 m/s (~100 studs/s)** | 25-41 | donnée B absente, A seul |
| Vitesse à 400 m | **34 m/s (~112 studs/s)** | 30-38 | A seul |
| Plafond conseillé | 40 m/s (~130 studs/s) | | extrapolé |
| Vitesse par monture (facteur) | pied 1,0 ; buffle 0,95 ; éléphant 1,15 ; **en vol 0,70 (~24 m/s)** ; monture lente de départ 0,65 | | A seul |
| Vitesse propre des animaux sauvages | buffle 6 m/s (~20 studs/s), éléphant 9 m/s (~30 studs/s), tous dans le sens du joueur | 4-10 | +/- 50 % |
| Animaux visibles simultanément | **3-4 (min 1, max 5)** | | +/- 1 |
| Densité d'animaux | **~4-5 par 100 m** de piste (~14-16 par 1000 studs) | 3-6 | +/- 30 % |
| Taille des groupes | **paires 50 %, trios 35 %, solitaires 15 %** (éléphants toujours seuls) | | indicatif |
| Espacement dans un groupe | 3-6 m latéral (10-20 studs), 6-12 m en profondeur (20-40 studs) | | +/- 30 % |
| Espacement entre groupes | 15-30 m (50-100 studs) | | +/- 40 % |
| Portée de saut | durée 0,6-1,4 s, vitesse en vol 24 m/s -> **portée 15-35 m (50-115 studs)**, plafond 1,4 s | | +/- 25 % |
| Obstacles | **5-8 par 100 m** (arbres 3-6, termitières 2-3), disposition naturelle non alignée | | +/- 30 % |
| Cadrage | cavalier à x = 0,32 L, y = 0,55 H ; ~15 largeurs de cavalier visibles (~52 studs si torse 2 studs et 1 stud = 23 px) ; pitch ~45° | | |
| Compte à rebours « Continuer ? » | 7 s, 1 s par chiffre, apparition 0,25 s après la chute | | +/- 0,1 s |
| Avertissement « ! » | clignote ~3 Hz quand un animal passe à moins de ~3 largeurs de cavalier côté signalé | | confiance moyenne |

### Réserves
- Deux vidéos seulement, A sans départ, B sans milieu/fin de course : la courbe à 300-400 m repose sur A seule.
- Les écarts de vitesse A/B (x1,5) restent inexpliqués (monture vs réglage) : une courbe prudente est la valeur B, une courbe nerveuse la valeur A.
- Les vitesses propres des animaux et le pitch viennent de mesures indirectes (défilement relatif et aplatissement des taches de sol) : à valider par un essai de réglage visuel côte à côte.
