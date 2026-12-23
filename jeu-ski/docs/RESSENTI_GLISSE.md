# Ressenti de glisse

État : **tout est simulé sous Lune (physique réelle, 18 pistes réelles, joueurs simulés). Rien n'a été joué dans Studio.**
Le banc dit si les chiffres sont cohérents ; il ne dit pas si la glisse est agréable. Le tableau « si tu ressens X » en bas sert à corriger vite après un vrai test.

## Lot 1 : banc de ressenti et réglage (2026-12-23)

### Outils
| Fichier | Rôle |
|---|---|
| `tools/lib/feel_bench.luau` | noyau : pilotes types, schuss, rayon de virage, réponse du braquage (à travers `GlisseInput`), arrêt, sauts, descentes sur `TrackKit`/`WorldField` |
| `tools/banc_ressenti.luau` | rapport complet origine + actuel (≈ 5 min), CSV/JSON dans `build/ressenti/` (non versionné) ; `--rapide` : 6 pistes, 2 graines |
| `tools/lib/feel_baseline.luau` | instantané figé des réglages d'origine (`claude/ski-jeu3` 529e593) pour la comparaison avant / après |
| `tools/plot_ressenti.py` | 19 courbes PNG avant / après dans `assets/apercu/ressenti/` (matplotlib) |
| `tests/glisse_ressenti.luau` | 27 règles (cibles, équité des aides, déterminisme) |

Pilotes : débutant (aide forte, retard 0,35 s, freine tard, sur-corrige), moyen (aide off et light, 0,2 s), expert (0,1 s, recherche de vitesse, regard lointain), tactile (joystick bruité, quantifié, relâchements, 0,25 s ; variante avec aide au virage). Graine fixe (Park-Miller), sorties identiques d'une exécution à l'autre.

**Limites du banc** : aucun arbre, rocher ni autre joueur (les chutes « obstacle » n'existent pas dans la simulation) ; neige = damée ou poudreuse des zones ; pilotes = lois de commande, pas des humains ; ni caméra ni son. Un taux de chute nul au banc veut dire « le relief de la piste ne fait pas tomber », rien de plus.

### Cibles et justification
Échelle : 1 stud ≈ 0,3 m ; « g de jeu » = 120 studs/s². Confiance : moyenne sur la physique réelle (formules), **faible** sur les références de jeux (ordres de grandeur de mémoire, aucune mesure instrumentée de Steep / Riders Republic / SSX / Grand Mountain Adventure).

| Indicateur | Cible | Raisonnement |
|---|---|---|
| 60 % de la vitesse max (75) en schuss | 4 à 6 s à 12°, 2 à 4 s à 18° | réel : a = g(sin θ − μ cos θ), μ ≈ 0,05 → 22 m/s en ≈ 8 s à 18° ; les jeux compressent le temps 1,5 à 2× ; les pistes font 20 à 40 s, une montée en vitesse de plus de 6 s mangerait la descente |
| 30 studs/s depuis l'arrêt | ≤ 2 s à 8° | le départ doit donner de la vitesse avant que le joueur doute de la commande |
| Arrêt depuis 60 studs/s, damée | 1,0 à 1,7 s, 30 à 60 studs, jusqu'à 20° de pente | dérapage réel ≈ 0,7 à 1 g → 18 m/s en 2 à 2,5 s ; jeux ≈ 1 à 1,5 s |
| Réponse du braquage clavier | 50 % du lacet ≤ 0,2 s, 10° de cap ≤ 0,3 s | au-delà de ≈ 150 à 200 ms la commande paraît molle ; en dessous de ≈ 50 ms le tapotement donne un virage à fond |
| Rayon mini à la vitesse de croisière | ≤ 60 % du rayon de courbure mini de la piste | marge pour le tactile imprécis ; accélération latérale 120 à 180 studs/s² (1 à 1,5 g de jeu, carving réel 1 à 1,5 g) |
| Chutes injustes (relief seul) | 0 sur verte et bleue, ≤ 1 par descente ailleurs | une chute sans faute du joueur est le premier motif d'abandon |
| Hors piste, joueur moyen au clavier | < 10 % du temps (verte, bleue, rouge) | tenir la piste doit être l'état normal |
| Écart expert / débutant (rapport des temps) | 0,55 à 0,75 | l'habileté compte, le débutant finit sans attendre 3× plus |
| Flottement des sauts (vol / vol sous gravité Roblox 196) | ≤ 1,7 | gravité 120 : sauts lisibles ; au-delà l'avatar plane |
| Expert sur rouge | pointe 70 à 115, < 40 % du temps au plafond | la vitesse ne doit pas plafonner tôt |
| Descentes terminées | 100 % pour chaque pilote sur les pistes de son niveau | |

### Mesures avant → après (ski, sauf mention)
| Indicateur | Origine | Après | Cible tenue |
|---|---|---|---|
| Arrêt frein tenu, 10° damée, depuis 60 | **ne s'arrête jamais** (dérive à 4 studs/s) | 1,0 s / 36 studs | oui |
| Arrêt 20° damée depuis 60 | ne s'arrête jamais (13 studs/s) | 1,7 s / 58 studs | oui |
| Arrêt snowboard 20° damée depuis 60 | 2,7 s / 71 studs | 1,3 s / 44 studs | oui |
| Arrêt 20° glacée depuis 30 / 60 | chute | pas de chute, pas d'arrêt complet | non (voulu : la glace à 20° ne tient pas) |
| Braquage clavier : 50 % du lacet / 10° de cap à 40 studs/s | 0,28 s / 0,25 s | 0,15 s / 0,20 s | oui |
| Inversion gauche → droite clavier (90 % opposé) | 0,57 s | 0,40 s | |
| Pivot maximal | 3,6 rad/s (206°/s) | 2,6 rad/s (150°/s) | |
| Rayon à fond à 60 / 100 studs/s | 18 / 49 studs | 23 / 61 studs | oui (≤ 60 % des rayons de piste) |
| 60 % vmax, recherche de vitesse, 12° / 18° | jamais / 3,0 s | 4,6 s / 2,5 s | oui |
| Vitesse à 20 s en schuss 18° (recherche de vitesse) | 94 | 123 | |
| Hors piste, moyen clavier : verte / bleue / rouge / noire | 9 / 36 / 14 / 17 % | 0 / 0 / 0 / 7 % | oui |
| Hors piste, expert : bleue / noire | 49 / 23 % | 2 / 12 % | |
| Vitesse de pointe expert : bleue / rouge / noire | 71 / 82 / 97 | 85 / 86 / 95 | oui |
| Temps débutant : bleue / rouge | 80 s / 70 s | 47 s / 41 s | |
| Rapport expert / débutant : verte / bleue / rouge / noire | 0,60 / 0,33 / 0,28 / 0,34 | 0,67 / 0,48 / 0,46 / 0,42 | **non** sur bleue, rouge, noire (cible 0,55) |
| Chutes par descente (toutes causes) | 0 sauf snowboard tactile freeride 0,1 | ≤ 0,17, seulement noire et freeride | oui |
| Descentes terminées | 100 % sauf snowboard débutant au snowpark 80 % | 100 % | oui |
| Ollie chargé : vol / hauteur / flottement | 0,51 s / 3,9 studs / ×1,61 | inchangé | oui |
| Temps de référence des pistes (`tests/track_times`) | | dans la tolérance, aucun fichier de piste modifié | |

Courbes : `assets/apercu/ressenti/` (`schuss_*`, `rayon_virage`, `arret_*`, `reponse_braquage_*`, `profil_<piste>_*`, `chutes`, `hors_piste`, `durees_*`).

### Ce qui a été changé et pourquoi
| Paramètre (`GlisseConfig`) | Avant → après | Mesure qui le motive |
|---|---|---|
| `disciplines.ski.skidDecel` / `snowboard` | 52 → 66 / 62 → 80 | arrêt trop long |
| `disciplines.*.brakeHoldSpeed`, `brakeHoldDecel` (nouveau, `GlissePhysics`) | 18 et 14 studs/s, 70 studs/s² | défaut de modèle : l'adhérence latérale exponentielle ne donne aucune tenue statique, le ski en chasse-neige dérivait sans fin ; arrêt tenu = décélération de Coulomb sous cette vitesse, frein > 0,5 |
| `disciplines.ski.maxYawRate` / `snowboard` | 3,6 → 2,6 / 2,8 → 2,2 | touche tenue = demi-tour, zigzags hors piste (36 % du temps sur bleue) |
| `disciplines.ski.maxLatAccel`, `carveLatAccelBonus` / `snowboard.maxLatAccel` | 150 → 125, 1,35 → 1,3 / 135 → 115 | virage trop nerveux à haute vitesse ; reste 1 à 1,35 g de jeu |
| `input.keyboardSteerRampUp`, `steerSmoothing` | 2,6 → 5,0, 14 → 20 | réponse clavier 0,28 s → 0,15 s |
| `disciplines.ski.tuckDrag` / `snowboard` | 0,58 → 0,34 / 0,8 → 0,55 | la recherche de vitesse ne rapportait presque rien, l'expert plafonnait tôt |
| `disciplines.snowboard.pushAccel`, `pushMaxSpeed` | 9 → 12, 12 → 14 | départ mou en planche sur le plat (verte_retour 34 s → 27 s) |
| `assist.byLevel.{off,light,strong}` (nouveau) | un jeu de paramètres explicite par niveau | lisible et réglable niveau par niveau ; `carveHelp` = 0 partout (c'était un gain de vitesse) ; nouveau `turnRateMult` 1 / 0,85 / 0,6 (pivot adouci) |
| Rendement de carving sous aide (`GlissePhysics`) | carre ramenée au même virage | à virage égal, l'aide conservait 0,4 stud/s de plus (test d'équité) |
| Plafond de vitesse (`GlissePhysics`) | marge 4e-7 | arrondi simple précision au-dessus du plafond |

Inchangés (lus par le serveur) : `world.maxSpeed`, `world.gravity`, `jumpMax`, `airSpinRate`, `airFlipRate`, `assist.speedCap`, `assist.airFlipAlign`. Bancs de triche et tests serveur relancés : verts.

### Écarts connus, non corrigés
1. Rapport expert / débutant sous la cible sur bleue, rouge, noire (0,42 à 0,48). Le débutant simulé freine jusqu'à l'arrêt dans les virages. Resserrer encore demanderait soit un plafond d'aide plus haut, soit un frein d'aide dosé : à décider après un test réel, le pilote simulé est peut-être plus maladroit qu'un vrai débutant.
2. Débutant hors piste 12 % du temps sur bleue (4 % avant) : il va plus vite qu'avant (47 s au lieu de 80 s) avec un pivot adouci.
3. Noire et freeride : chutes rares (≤ 0,17 par descente) apparues au tactile avec aide et au niveau moyen, causes réception / compression sur le relief.
4. Glace à 20° : aucun arrêt complet depuis 30 à 60 studs/s.

## Ce que seul Studio peut juger
1. Si 150°/s de pivot et 0,15 s de réponse sont agréables au clavier, et si le tactile réel ressemble au bruit simulé.
2. L'arrêt tenu : est-il lisible (gerbe, pose) ou ressemble-t-il à un mur invisible ?
3. La vitesse ressentie (dépend de la caméra, du FOV, du son : lots 2 et 3).
4. Les chutes contre les arbres et rochers, absents du banc.
5. Tout ce que listait l'auto-revue en annexe.

## Si tu ressens X, change Y
Tout est dans `src/ReplicatedStorage/Modules/Glisse/GlisseConfig.luau`. Après un changement : `lune run tests/glisse_ressenti.luau`, puis `lune run tools/banc_ressenti.luau actuel --rapide`.

| Ressenti | Clé | Sens | Pas conseillé |
|---|---|---|---|
| Le virage au clavier est mou | `input.keyboardSteerRampUp` | augmenter | +1 (5 → 6) |
| Un tapotement tourne trop | `input.keyboardSteerRampUp` | diminuer | −1 |
| La commande « flotte » (retard) | `input.steerSmoothing` | augmenter | +5 |
| Le skieur fait demi-tour sur une touche tenue | `disciplines.<d>.maxYawRate` | diminuer | −0,3 |
| Impossible de prendre une épingle à basse vitesse | `disciplines.<d>.maxYawRate` | augmenter | +0,3 |
| Virage trop large à haute vitesse | `disciplines.<d>.maxLatAccel` | augmenter | +10 |
| Virage trop nerveux à haute vitesse | `disciplines.<d>.maxLatAccel` | diminuer | −10 |
| Le frein est trop long | `disciplines.<d>.skidDecel` | augmenter | +8 |
| Le frein est brutal | `disciplines.<d>.skidDecel` | diminuer | −8 |
| Le skieur glisse encore, frein tenu dans la pente | `disciplines.<d>.brakeHoldDecel` | augmenter | +10 |
| L'arrêt final est un mur | `disciplines.<d>.brakeHoldSpeed` | diminuer | −4 |
| Départ mou | `disciplines.<d>.pushAccel` | augmenter | +4 |
| La vitesse plafonne trop tôt | `disciplines.<d>.tuckDrag` (et `dragK`) | diminuer | −0,05 |
| Trop rapide, incontrôlable | `disciplines.<d>.dragK` | augmenter | +0,0005 |
| Sauts qui planent | `world.gravity` (lu par le serveur : relancer `glisse_freestyle`, `qa_freestyle`) | augmenter | +10 |
| Chutes injustes à la réception | `disciplines.<d>.maxLandImpact`, `maxLandYaw` | augmenter | +6, +5° |
| Chutes injustes sur les bosses | `snowTypes.bosselee.stabilityLoss` | diminuer | −0,05 |
| L'aide légère change trop la conduite | `assist.byLevel.light.turnRateMult` | vers 1 | +0,05 |
| Le débutant zigzague encore | `assist.byLevel.strong.turnRateMult` | diminuer | −0,05 |
| Le débutant trouve le plafond frustrant | `assist.byLevel.<niveau>.speedCap` (≤ `assist.speedCap`) | augmenter les deux | +5 |

## Annexe : auto-revue du 2026-12-17 (avant le banc)

Mesuré sous Lune (bancs et tests), relu ; rien n'a été joué dans Studio. Les réglages cités sont dans `GlisseConfig`.

| Moment | Ce qui est en place | Mesure / garde-fou | À juger dans Studio |
|---|---|---|---|
| Démarrage | Glisse installée à l'apparition (hors village : à pied d'emblée), poussée des bâtons jusqu'à 24 studs/s (ski) / 12 (planche) | test de démarrage réel | la poussée au départ est-elle assez vive ? |
| Arrêt | frein = chasse-neige (ski, 22 studs/s²) ou dérapage (planche, 62) ; menu ouvert : freinage doux, jamais de chute | glisse_client (pentes 8-35°) | distance d'arrêt confortable, sensation de dérapage planche |
| Chute | réception dure / de travers / salto à l'envers ; combo perdu affiché (snowpark) ; caméra sans tourbillon | glisse_sensations | lisibilité de la cause de chute (message court) |
| Relevé | nouvel appui (saut ou n'importe quelle direction) dès 0,45 s, auto en 1,4 s ; garde la moitié de la vitesse | glisse_sensations, edges | le relevé en mouvement n'enchaîne-t-il pas une 2e chute ? (grâce 1,5 s) |
| Réception | gerbe selon impact et vitesse, flexion d'amorti, secousse caméra, son « réception » | banc_freestyle | dosage de la secousse, son assez sourd |
| Caméra | FOV + recul selon la vitesse, suit la trajectoire en l'air (pas le salto), vibration légère au-delà de 55 % de la vitesse max ; mode confort = rien de tout cela | glisse_sensations (vibration) | mal des transports, collision caméra dans les forêts |
| Sons | vent léger / fort en fondu, glisse, carre, dérapage, décollage, réception, chute, portes, pas, combo validé / perdu (`Config/Sounds`) | glisse_client (rôles résolus) | volumes relatifs (`vol` dans Config/Sounds), sons approuvés par la modération |
| Figures | vrilles, grabs, backflip / frontflip, combos ×1,25 par figure (max ×3), chiffres flottants en snowpark | banc : 36/36 sauts, 12/12 saltos | un salto en ~0,85 s est-il lisible et faisable au tactile ? |
| HUD | message sous y 150, panneau sous `Ski_TopRightInset`, score centré, boutons tactiles sans chevauchement | glisse_hud_layout (4 tailles) | taille des boutons tactiles réels, lisibilité des chiffres |

## Ce que seul Studio peut juger
1. Vitesse ressentie (FOV, vent, vibration) à 60, 90 et 125 studs/s ; envie d'aller vite sans perte de contrôle.
2. Salto au tactile : Figure + glisser vers le bas du joystick pendant ~0,85 s, sans lâcher par erreur.
3. Animation procédurale R15 (signes des articulations : `GlissePose.SIGNS`) ; salto vu par un autre joueur (pivot, pose groupée non répliquée).
4. Volumes et timbre des 15 sons de glisse (synthétiques, qualité prototype).
5. Collision caméra et lisibilité en forêt / nuit ; mal des transports avec et sans mode confort.
6. Placement réel des boutons Recommencer / À pied sous les boutons Menu / Quitter d'Interface sur téléphone.
