# Jeu 2 Rodéo : équilibrage v112 (retours T2, T3, T5, T6, T7)

Source : `Jeu-2-Rodeo-RETOURS-TEST-V95.md`, « Troisième série » (test de la v112). Règles : `Jeu-2-Rodeo-REGLES-DE-BASE.md` (rater un animal = perdre ; trois causes de mort ; « 300 000 m ne doit pas être facile »). Branche `equilibrage` (base `336016b`). Tout est vérifié par des tests Lune (`tests/equilibrage.luau`, 61 contrôles, plus les tests adaptés). **Rien n'a été vu dans Roblox Studio.**

## 1. T5 : courbe de vitesse du joueur (lente longtemps, exponentielle à la fin)

Retour : « très lent au départ, déjà très rapide vers 1 300 m ; la vraie accélération doit venir vers la FIN, de façon exponentielle ».

Formule (`GameConfig.Difficulty.SpeedModel`, `Rules.speedFactor`) :

facteur(d) = 0,6 + 0,4 × smoothstep(d / 600) + 0,40 × (e^(d / 3 800) − 1), plafonné à 3,5 ; vitesse = vitesse montée de l'espèce × facteur, plafonnée à MaxSpeed 130.

| Distance | Avant (v103) | Après | Buffle (42) studs/s ≈ m/s |
|---|---|---|---|
| 0 m | ×0,60 | ×0,60 | 25 |
| 300 m | ×0,76 | ×0,83 | 35 |
| 450 m | ×0,88 | ×0,99 | 41 |
| 600 m | ×1,02 | ×1,07 | 45 |
| 1 000 m | ×1,40 | ×1,12 | 47 |
| 1 300 m | ×1,66 | ×1,16 | 49 |
| 1 500 m | ×1,83 | ×1,19 | 50 |
| 2 000 m | ×2,20 (plafond) | ×1,28 | 54 |
| 3 000 m | ×2,20 | ×1,48 | 62 |
| 4 000 m | ×2,20 | ×1,75 | 73 |
| 5 000 m | ×2,20 | ×2,09 | 88 |
| 6 000 m | ×2,20 | ×2,54 | 107 |
| 7 000 m | ×2,20 | ×3,12 | 130 (MaxSpeed) |
| ≥ 7 500 m | ×2,20 | ×3,5 (plafond) | 130 |

- Départ lent conservé (rampe d'environ 16 s jusqu'à la vitesse de base vers 450 m), puis un long milieu presque plat (×1,1 à ×1,3 entre 600 et 2 000 m), puis l'accélération exponentielle : l'accroissement par tranche de 500 m augmente sans cesse de 1 000 m au plafond (testé), et le gain de 5 000 à 7 000 m dépasse celui de 0 à 2 000 m.
- Plafond plus tardif : le buffle touche MaxSpeed (130, inchangé) vers 7 000 m ; le facteur plafonne vers 7 500 m.
- Lasso : 9 → 4,5 studs à 2 000 m (inchangé), puis il continue de rétrécir (`Flight.LateShrinkPerStud`) jusqu'au plancher 3,6 vers 8 000 m (avant : plancher 4 dès 2 222 m). Rangées d'obstacles : écart plancher 46 studs dès 2 100 m (plancher de sécurité) ; au-delà, le temps entre deux rangées continue de baisser avec la vitesse (≈ 0,85 s à 2 000 m, 0,35 s au plafond).
- Caméra : 253 studs visibles devant en portrait, ≥ 1,2 s de course à MaxSpeed (156) ; le saut adaptatif le plus long (218 studs) reste visible.
- Simulation (`difficulte.luau`, 200 graines, obstacles seuls) : bot parfait ≥ 5 000 m ; bot humain (réaction 0,35 s) mort avant 5 000 m sur 65/200 graines, avant 7 000 m sur 140/200, avant 12 000 m sur 200/200 ; survie extrapolée à 300 000 m ≈ 6e-11.
  - **Critère affaibli (dit dans le test)** : « ≥ 1/3 avant 5 000 m » devient « ≥ 30 % avant 5 000 m ». C'est la conséquence directe de la demande (milieu plus lent : avant, la vitesse plafonnait à 84 studs/s dès 2 000 m). En contrepartie, deux critères nouveaux et plus forts : ≥ 1/3 avant 7 000 m et ≥ 95 % avant 12 000 m (simulation menée réellement jusqu'à 12 000 m).
- Durée de jeu : la vitesse moyenne d'une course réelle change peu (course de 781 m : 31 → 36 studs/s ; 1 746 m : 42 → 42 ; 3 155 m : 54 → 48), donc le rythme en heures ne bouge pas ; `economy_sim` (modèle de durée indépendant de la courbe) donne toujours ≈ 75,5 h pour les 25 niveaux, dans la fourchette 70-90 h ; le bot Lune des 25 niveaux (`explorations.luau`) finit toujours.

## 2. T3 : vitesses par espèce

Retour : « le zèbre est trop rapide, le buffle trop lent ».

**Vitesse montée** (`Catalog`, c'est elle qui fixe la vitesse de course quand on chevauche l'espèce) : buffle 38 → **42**, zèbre 48 → **36** (le zèbre garde son atout : +10 % de vitesse latérale). Les autres espèces sont inchangées.

**Allure sauvage** (`WildMotion.SpeciesBand`, fraction de la vitesse du joueur ; enveloppe relevée de 20-45 % à **20-50 %**). Toutes les espèces de course ont maintenant une bande (avant : 12 sur 55) :

| Famille | Bande | Espèces |
|---|---|---|
| Lourds | 20-28 % | éléphant, hippopotame, rhinocéros, morse, tortue, yack, bison, bœuf musqué, panda, gorille, crocodile, anaconda |
| Zèbre (cas à part) | 22-28 % | zèbre (« lent » dans la référence, nettement sous le buffle) |
| Herbivores moyens et petits | 22-32 % | girafe, lama, chameau, chèvre, phoque, pingouins, singe, coq, pangolin, sanglier |
| Buffle (référence) | 30-40 % (avant 27-37) | buffle |
| Oiseaux en vol | 30-42 % | vautour, flamant, perroquet, toucan, aigle, harfang, grue |
| Fantastiques | 32-42 % | minotaure, hydre, dragon |
| Prédateurs et félins | 34-44 % | lion, léopard, tigre, jaguar, lynx, ours, ours polaire, hyène, loup, renards |
| Coureurs | 40-50 % | autruche, cheval, cerf, renne, élan, lièvre, kirin ; guépard 42-50 % |

Moyennes mesurées (400 graines, ≥ 400 m) : zèbre 0,25 ; éléphant 0,24 ; girafe 0,27 ; buffle 0,35 ; vautour 0,36 ; hyène 0,39 ; lion 0,39 ; autruche 0,45 ; guépard 0,46.

- Facteur de départ des sauvages adouci : ×1,4 → **×1,25**, retombe à ×1 à **400 m** (avant 500), car le joueur atteint sa vitesse de base plus tôt.
- Joueur toujours ≥ 1,25 × l'animal le plus rapide (`PlayerMinRatio`) ; pire cas mesuré 1,63 (canon, revive, vol à 75 %, 40/84/130 studs/s).

## 3. T6 : saut adaptatif

Retour : « sauts parfois trop longs, parfois trop courts ; adapter à la situation sans être trop gentil ».

- **Durée nominale** proportionnelle à la vitesse (0,84 + 0,0168 × v s), plafonnée à `AirNominalMax` **1,7 s** (avant 2,24 s : 235 studs à 130 studs/s, plusieurs animaux survolés d'office).
- **Saut adaptatif** (`Flight.aim`, appelé par `Flight.new` avec les animaux vivants que le serveur passe dans `opts.Specs`) : la cible est l'animal non pris le plus proche devant, dans l'axe atteignable (écart latéral ≤ zone d'accroche + 60 % du pilotage en l'air), dont la rencontre (avance du cavalier = avance de l'animal pendant le vol) tombe dans les bornes. La durée est alors celle qui pose le cavalier dessus ; sinon, durée nominale.
- **Bornes** (`Flight.airBounds`) : [max(0,45 s ; 0,4 × nominale) ; min(1,2 × nominale ; 2 s)], × avantage d'habitat « saut plus loin » (≤ ×1,5) pour la borne haute seulement.

| Distance | Vitesse buffle | Nominal | Bornes adaptatives |
|---|---|---|---|
| 0 m | 25 | 1,26 s, 27 studs | 0,51-1,52 s = 12-32 studs |
| 300 m | 35 | 1,43 s, 43 studs | 18-51 studs |
| 1 000 m | 47 | 1,63 s, 65 studs | 28-77 studs |
| 2 000 m | 54 | 1,70 s, 77 studs | 33-90 studs |
| 5 000 m | 88 | 1,70 s, 126 studs | 54-147 studs |
| ≥ 7 000 m | 130 | 1,70 s, 187 studs | 80-218 studs |

En « longueurs d'animal » (corps du buffle : 4 studs) : gain sur un animal qui court à 35 % de la vitesse du joueur ≈ 16 studs au départ (4 longueurs) ; au plafond, le saut nominal gagne ≈ 109 studs : une portée de 4-5 longueurs à 130 studs/s demanderait un vol de 0,2 s (illisible) ; c'est la borne basse (0,45-0,68 s) et le plongeon qui couvrent les animaux proches.

Ce qui ne change pas : rater = perdre (fin d'arc + grâce 0,2 s sans animal = défaite) ; vol borné (≤ AirMax × 1,5 + grâce) ; vitesse plancher 75 % en l'air ; parité des appareils (la durée adaptée ne dépend pas de l'appareil, seul le plongeon tactile ×1,15 varie) ; jamais d'adaptation pour une projection de colère (`NoAim`) ; l'adaptation ne déplace jamais le cavalier latéralement (viser reste au joueur).

Simulation (200 graines, 12 800 sauts : toutes les 1,5 s, le cavalier se met dans l'axe de l'animal le plus proche devant et saute) :

| Animal le plus proche | Part |
|---|---|
| atteignable par l'arc adaptatif | 32 % |
| atteignable par le plongeon seulement | 31 % |
| trop près (survolé) | 27 % |
| trop loin (attendre) | 9 % |

Le saut nominal se posait sur cet animal dans 11 % des cas, le saut adaptatif dans 32 %. Animaux de l'axe survolés « d'office » (ni l'arc ni le plongeon ne pouvaient les prendre) par saut visé : 0,36 en moyenne. Sauter n'importe quand rate encore l'animal le plus proche dans 36 % des cas. Bot « sauter et attendre » (`retours3course`) : mort avant 5 000 m sur 200/200 graines (118 m en moyenne) ; sauteur parfait ≥ 5 000 m sur les 200 graines.

## 4. T6 : tolérances (« pas trop gentil »)

| Tolérance | Valeur | Effet | Changement |
|---|---|---|---|
| Effleurement animal/animal (`Hitbox.AnimalInnerWidth`/`Length`) | 78 % × 80 % des corps, − 0,15 stud | chevauchement latéral toléré buffle/zèbre ≈ 0,7 stud (avant ≈ 0,9) ; un contact museau contre croupe à 3 studs reste un effleurement | **resserré** (72 → 78 %) |
| Obstacles (`Hitbox.Tolerance`) | boîte pleine − 0,15 stud | passer à 0,1 stud ne tue pas | inchangé |
| Plongeon (`DiveRange`) | 14 studs, rétrécit avec le lasso | aide en l'air vers un animal proche | **resserré** (16 → 14) |
| Vol plané au-dessus d'un animal (`BrakeMaxTime`) | 0,6 s cumulées, plancher 75 % | rester au-dessus d'un animal qui avance | **resserré** (0,9 → 0,6 s) |
| Zone d'accroche (`RangeMin`) | 9 → 4,5 (2 000 m) → 3,6 (8 000 m) | atterrissage automatique en fin d'arc | **resserré** au-delà de 2 000 m |
| Saut adaptatif | voir § 3 | se poser sur l'animal visé | **nouveau** (aide bornée) |
| Atterrissage automatique en fin d'arc | animal dans la zone d'accroche | aucun bouton à presser | inchangé (cœur du jeu) |
| Grâce après l'arc (`Grace`) | 0,2 s | le plongeon lancé aboutit | inchangé (0,15 s cassait le plongeon tardif) |
| Vitesse plancher en l'air | 75 % | pas d'arrêt exploitable | inchangé (demandé) |
| `TameTime` | difficulté + 1 s (3-6 s) | capture | inchangé |
| Protection de départ | 3 s | le premier saut ne tue pas | inchangé (R11) |
| Revive | 40 m derrière, 3 s de protection | | inchangé (R30) |
| `SafeCollision` (Autruche niv. 5) | marge latérale bornée à pleine vitesse | avantage d'habitat | inchangé |
| Atterrissage (`SwitchTime`) | 0,35 s | invincibilité à la pose | inchangé |

## 5. T7 : les sauvages ne traversent plus les obstacles

`WildMotion.step` :
- anticipation proportionnelle à la vitesse (24 studs + 0,9 s de course) ;
- cible latérale = position **libre** de tous les obstacles devant (et plus seulement le premier) ;
- garde-fou 1 : aucun pas latéral qui crée un contact ;
- garde-fou 2 : un animal coincé **s'arrête** à 0,3 stud de l'obstacle (exception à MinSpeed) au lieu de le traverser ; la séparation (`caps`) en tient compte pour les animaux derrière ;
- corps à l'échelle de l'espèce (`opts.Scale` = `Rules.bodyScale`) ;
- `Track` passe les obstacles des segments voisins jusqu'à la portée d'anticipation (avant : ±20 studs).

Simulation (200 graines × 3 niveaux : niveau 1 au départ, niveau 3 vers 1 200 m, niveau 5 vers 6 000 m) : 4,1 millions de pas d'animaux (14 461 membres de groupes), **0 intersection** animal/obstacle, 0 au départ, 0 hors piste ; 2,6 % des pas arrêtés devant un obstacle. Cas d'un mur sur toute la largeur : l'animal s'arrête devant.

Non couvert : les oiseaux en vol (au-dessus des obstacles), l'avantage « aimant » du buffle (`PerkRuntime.magnetX`, qui déplace les sauvages vers le cavalier en l'air) n'est pas soumis au garde-fou.

## 6. T2 : introduction plus lente des espèces et des variantes

Espèces de la Savane (`SpawnProgression`) :

| Espèce | Avant (niveau, distance) | Après |
|---|---|---|
| Buffle | 1, 0 m | 1, 0 m |
| Zèbre | 1, 250 m | 1, **300 m** |
| Éléphant | 2, 500 m | 2, **600 m** |
| Autruche | 2, 700 m | 2, **900 m** |
| Hyène | 3, 900 m | 3, **1 000 m** |
| Girafe | 3, 1 000 m | 3, **1 300 m** |
| Vautour | 4, 800 m | 4, **1 000 m** |
| Lion | 4, 1 000 m | 4, **1 300 m** |
| Flamant | 3, 1 200 m | **4**, **1 600 m** |
| Léopard | 5, 1 500 m | 5, **1 800 m** |
| Guépard | 5, 2 000 m | 5, **2 100 m** |

Dans un même niveau, deux espèces nouvelles sont toujours séparées d'au moins 300 m. Espèces disponibles par niveau : 2 / 4 / 6 / 9 / 11, pour des objectifs de 2 / 4 / 6 / 9 / 10 espèces : aucun blocage (`refonteb`, `explorations`). Les autres îles sont inchangées.

Variantes (`Variants.gateFor`, `Variants.gateAt`, `GameConfig.Variants`) :
- palier **« intro »** jusqu'à la fin du niveau 3 de la Savane : base + première variante Insolite de chaque espèce, et celle-ci seulement **600 m après** l'apparition de son espèce dans la course (gate « base » avant) ;
- palier **« mid »** ensuite : base + Insolites, aucune Rare, Épique ni Légendaire ;
- toutes les variantes une fois une île terminée (avant : dès 8 espèces possédées ou une île terminée).
- Nouveau joueur (niveau 1) : déblocages à 0 (buffle), 300 (zèbre), 600 (variante du buffle), 900 m (variante du zèbre). Mesure sur 200 courses : jamais plus de 2 nouveautés par tranche de 300 m, et 2 seulement dans 24/200 courses (une espèce tirée en retard tombe avec le déblocage suivant).
- Objectifs de variantes (Savane 4 : 1 variante, Savane 5 : 3) : atteignables avec les Insolites. Mission `d_variant` (Insolite ou mieux) : déjà réservée à partir de la Jungle.

## Tests

- **Nouveau** `tests/equilibrage.luau` (61 contrôles) : courbe (valeurs clés, convexité tardive, jamais décroissante, caméra), espèces (buffle > zèbre monté et sauvage, bandes de toutes les espèces, familles, ×1,25), saut adaptatif (bornes, monotonie, pose sur la cible, hors fenêtre = nominal, pas de visée latérale, parité, projection, chute, plancher, câblage serveur, distribution sur 200 graines), tolérances, T7 (200 graines × 3 niveaux, cas coincé), T2 (nouveautés par 300 m, paliers, délai de variante, espacement des espèces, câblage).
- Adaptés (chaque seuil expliqué dans le test) :
  - `difficulte` : courbe exponentielle, lasso 3,6, plongeon 14, critère du bot humain (30 % avant 5 000 m, **affaibli** ; ≥ 1/3 avant 7 000 m et ≥ 95 % avant 12 000 m, **nouveaux**) ;
  - `run` : plafond FactorMax puis MaxSpeed ;
  - `retours3course` : facteur de départ ×1,25 / 400 m, bandes v112, durée nominale 1,7 s (gain +30-50 % exigé jusqu'à 2 000 m, jamais sous la v103 au-delà), simulation avec le saut adaptatif ;
  - `flight` : durée nominale plafonnée à AirNominalMax ; plancher de la zone d'accroche ≥ 3,5 (plus strict) ;
  - `hitbox` : cœur 75-80 % (plus strict) ;
  - `appareils` : animal de test rapproché (plongeon 14) ;
  - `capacity` : vitesses montées buffle 42 / zèbre 36 ;
  - `refonteb`, `catalogue_autres`, `enclosclic` : nouvelles distances (zèbre 300, autruche 900, girafe 1 300) et flamant au niveau 4 ;
  - `refontebrun` : enveloppe 20-50 % ;
  - `courses` : paliers de variantes ;
  - `pausesolo` : banc à vitesse de milieu de courbe (sans cela, après 2 min de course non pilotée, la fenêtre « obstacle proche » couvre plusieurs rangées et la pause est toujours refusée, règle inchangée).
- Vérifications : `tools/run_tests.sh` rc=0 sans « ECHEC », `stylua --check src` propre, `rojo build default.project.json -o /tmp/x.rbxl` OK. Aucune locale racine ajoutée (client et serveur).

## Risques / à vérifier dans Studio

- **Ressenti du milieu lent** (600-2 000 m presque à vitesse constante) : si c'est monotone, monter `ExpScale` (0,40) ou baisser `ExpDist` (3 800).
- **Fin très rapide** : 130 studs/s vers 7 000 m pour le buffle ; la pause y est presque toujours refusée (« danger » : 0,8 s de course couvre plusieurs rangées).
- **Saut adaptatif** : un saut très court (0,45-0,7 s) à haute vitesse peut paraître sec ; la hauteur (`Peak`) ne change pas. Si l'aide paraît trop forte, resserrer `AdaptMin`/`AdaptMax` (0,4 / 1,2) ou `AimSteerShare` (0,6).
- **Buffle monté plus rapide** (42) : le départ est un peu plus vif (25 studs/s au lieu de 23) ; le zèbre monté devient la monture la plus lente du début.
- **Animaux arrêtés** devant un obstacle (2,6 % du temps) : vérifier que l'arrêt ne paraît pas figé (l'animation passe en marche sous 6 studs/s).
- Avantage « aimant » du buffle et oiseaux : pas soumis au garde-fou des obstacles.
