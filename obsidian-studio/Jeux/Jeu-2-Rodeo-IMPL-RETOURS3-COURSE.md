# Jeu 2 Rodéo : retours v103, lot « course » (vitesse des animaux, saut, cercle de capture)

Retours de l'utilisateur après le test de la v103 :
- « Les animaux sont trop lents. » Il a précisé ensuite : « juste un peu trop lents **au départ**, sinon ça va ».
- « Saut trop court. »
- Le cercle de capture ne doit plus se dessiner pour une espèce déjà capturée.

Règles appliquées (`Jeu-2-Rodeo-REGLES-DE-BASE.md`) : rater un animal fait perdre, et il n'y a que trois causes de mort. Branche `retours3-course`, base `c95d5c9`. Tout est vérifié par des tests Lune. **Rien n'a été vu dans Roblox Studio.**

## 1. Animaux sauvages plus vifs au départ seulement

Le problème : au départ, la vitesse du joueur est lente (courbe de difficulté : 0,6 de la vitesse de base à 0 m, 0,88 à 450 m). Les sauvages courent à 20-45 % de cette vitesse, donc ils paraissaient presque immobiles. Plus loin, leur allure convient à l'utilisateur.

Ce qui change : `WildMotion.earlyBoost(distance)` multiplie la fraction de chaque animal par un **facteur de départ**.
- Ce facteur vaut **×1,4 à 0 m** et retombe en douceur (courbe smoothstep) à **×1 à 500 m**.
- Au-delà de 500 m, les bandes `SpeciesBand` (20-45 %) sont **inchangées**.
- Le facteur est le même pour toutes les espèces : l'ordre des allures ne change jamais (zèbre < buffle < autruche).
- Câblage : la piste reçoit la distance du cavalier (`Track:Animate(..., run.Distance)`), puis la passe à `WildMotion.step` et `WildMotion.caps`.

Allure moyenne en fraction de la vitesse du joueur (400 graines) :

| Espèce | Avant (toutes distances) | Après, 0 m | Après, 250 m | Après, ≥ 500 m |
|---|---|---|---|---|
| Buffle | 0,319 | **0,447** | 0,383 | 0,319 |
| Zèbre | 0,239 | **0,335** | 0,287 | 0,239 |
| Autruche (dès 700 m) | 0,404 | (0,566) | (0,485) | 0,404 |
| Éléphant (dès 500 m) | 0,229 | (0,321) | (0,275) | 0,229 |
| Guépard (dès 2 000 m) | 0,414 | (0,580) | (0,497) | 0,414 |

Entre parenthèses : valeurs théoriques. Ces espèces arrivent après 500 m (SpawnProgression), donc elles ne courent jamais avec le facteur de départ.

Vitesse absolue d'un buffle sauvage au tir du canon : ~3,7 → ~5,1 studs/s. À la vitesse de départ normale (23 studs/s) : ~7,3 → ~10,3 studs/s.

**Plancher de rattrapage** (`WildMotion.CONFIG.PlayerMinRatio = 1,25`) : la vitesse d'un sauvage est désormais plafonnée à vitesse du joueur / 1,25.
- En pratique, ce plafond ne joue jamais : la fraction la plus haute possible est 0,45 × 1,4 = 0,63, soit un rapport joueur/animal de 1,59 au minimum.
- Vérifié sur toutes les espèces de course, de 0 à 2 000 m, et pour toutes les vitesses de joueur réalistes : tir du canon en vol (75 %), revive (35 %), 40, 84 et 130 studs/s.
- Exception, inchangée : quand le joueur roule à moins de 3,75 studs/s (arrêt du tutoriel), les sauvages gardent `MinSpeed` 3 studs/s. La règle R2 dit qu'ils ne sont jamais immobiles.
- Pause solo : l'horloge des sauvages est gelée (code existant). Après un revive, la vitesse repart à 35 % et la fraction suit la vitesse du joueur.

Conséquences vérifiées :
- La densité et les trous du Spawner ne changent pas : la génération ne dépend pas de l'allure. Les tests sur 200 graines sont inchangés et verts.
- Sensation visuelle : au départ, le cavalier rattrape un buffle à ~55 % de sa vitesse, au lieu de ~68 %. L'animal paraît donc courir devant le cavalier et se laisser rattraper plus lentement.
- Capture : la monture capturée prend la vitesse de monte du joueur (`Rules.speed`). L'allure sauvage ne compte plus une fois l'animal monté (code inchangé).

## 2. Saut plus long (+36 à +38 %)

`GameConfig.Flight` : la durée de l'arc est multipliée par 1,4. La vitesse et la hauteur ne changent pas.

| Réglage | Avant | Après |
|---|---|---|
| `AirBase` | 0,6 s | **0,84 s** |
| `AirPerSpeed` | 0,012 s par stud/s | **0,0168** |
| `AirMax` | 1,6 s | **2,24 s** |
| `PeakBase` / `PeakPerSpeed` / `PeakMax` | 4 / 0,1 / 11 | inchangés (les obstacles en vol restent aussi dangereux) |
| `AirDrag` / `AirFloor` / `AirMinFrac` | 0,75 / 80 % / 75 % | inchangés |
| `CatchRadius`, `RangeShrinkPerStud`, `DiveRange` | 9 / 0,00225 / 16 | inchangés (le lasso rétrécit toujours avec la distance) |
| `DistanceMult` / `RangeMult` (habitats, plafond ×1,5) | — | inchangés ; ils s'appliquent à l'arc allongé |

Portée du saut sur un buffle (`Flight.distance`) :

| Distance | Avant | Après |
|---|---|---|
| 0 m | 17,6 studs | **24,0** (+36 %) |
| 300 m | 24,0 | **32,8** (+36 %) |
| 700 m | 41,0 | **56,1** (+37 %) |
| 1 000 m | 56,7 | **77,8** (+37 %) |
| ≥ 2 000 m (plafond) | 113 | **156** (+38 %) |

Pour comparaison, le jeu d'origine (`audit-final/J` §5-7) : sauts de 0,6 à 1,4 s, portée de 50 à 115 studs. Notre saut du début reste plus court que la référence, parce que notre départ est volontairement lent (règle R11).

Ce qui ne change pas :
- **Rater = perdre** : à la fin de l'arc plus le délai de grâce (0,2 s), sans animal sous le cavalier, c'est la défaite. Il y a toujours trois exceptions : protection, tutoriel et projection par la colère.
- **Plancher de 75 %** en l'air sur tout l'arc allongé.
- **Vol borné** (exploit « sauter et attendre ») : durée au plus 2,24 s, ou 3,36 s avec l'avantage d'habitat maximal, plus 0,2 s de grâce. Ensuite, chute.
- **Fenêtre d'atterrissage et de plongeon** : elle s'ouvre après `LassoDelay` (0,12 s) et dure jusqu'à la fin de l'arc. Elle est donc plus longue, ce qui est voulu.
- **Parité des appareils** : durée, hauteur et zone d'atterrissage sont identiques partout. Seule la portée du plongeon tactile (×1,15) varie (contrôlé).
- **Caméra** : 253 studs sont visibles devant le cavalier en portrait (au moins 188 exigés). Saut du buffle au plafond plus plongeon : 172 studs. Saut le plus long sans avantage (espèce la plus rapide, 128 studs/s) : 238 studs, donc visible.
- **Protection de départ (3 s)** : au départ, le saut dure ~1,2 s. Il se termine donc toujours pendant la protection, comme avant.

## 3. Cercle de capture masqué pour un animal déjà possédé

Décision de l'utilisateur. Elle remplace, pour l'**affichage** seulement, la règle R7 de la v95 (cercle à chaque atterrissage).
- Le serveur ajoute `New` (variante jamais capturée) et `NewSpecies` au message `Mounted`.
- Le client décide avec `Capture.showRing` (fonction pure) :
  - nouveauté (nouvelle espèce ou nouvelle variante) ou boss : cercle dessiné ;
  - `New = false` : rien n'est dessiné ;
  - si `New` est absent : repli sur la collection déjà reçue (`NewBadge.owned()`).
- `TameRing` garde l'état de la capture en silence. Les fonctions `Hold` et `Sync` de la pause solo marchent toujours, et la capture se termine sans éclat ni annonce (déjà le cas pour l'annonce).
- La règle serveur est **inchangée** : même minuterie `TameTime`, même annulation au saut, mêmes missions « Capturer N » et même compteur de captures.
- Choix : une **nouvelle variante** d'une espèce déjà possédée (par exemple un buffle doré jamais capturé) garde son cercle. C'est la même condition que l'annonce « CAPTURÉ ! » : chaque variante est un animal distinct dans la référence.
- L'avertissement de colère (anneau rouge clignotant) reste visible dans tous les cas.

## Tests

- **Nouveau** `tests/retours3course.luau` (25 contrôles) :
  - facteur de départ (bornes, courbe décroissante) ;
  - bandes inchangées ;
  - zèbre plus lent que le buffle à toute distance ;
  - plancher de rattrapage ×1,25 sur toutes les espèces ;
  - câblage de la piste et du serveur ;
  - portée +30 à +50 % à toutes les distances ;
  - vol borné ;
  - plancher de 75 % ;
  - parité des appareils ;
  - caméra ;
  - **simulation sur 200 graines**. Elle utilise le vrai générateur de piste (Segments et Spawner), WildMotion avec le facteur de départ et la séparation, et le vrai Flight. Les obstacles n'y sont pas, ils sont testés dans `difficulte`. Résultats :
    - un sauteur **parfait** (il ne saute que si son vol prédit se termine sur un animal) passe 5 000 m sur les 200 graines, sans aucun saut raté. Il se pose 57,6 fois par course en moyenne, et l'écart le plus long entre deux poses est de 5,9 s (borne : 8 s) ;
    - un bot « **sauter et attendre** » (il saute dès que possible, sans viser) meurt avant 5 000 m sur **200/200** graines, à 118 m en moyenne : sauter n'est jamais trivial.
- `difficulte.luau` : simulation **renforcée de 12 à 200 graines**, avec les mêmes seuils. Le bot parfait passe toujours 5 000 m. Le bot humain meurt avant 5 000 m sur **92/200** graines (46 %, il en faut au moins 1/3). Survie extrapolée à 300 000 m : 9e-17. Cette simulation porte sur l'esquive au sol : le saut n'y entre pas.
- `flight`, `saut`, `hitbox`, `sautattente` : aucun seuil n'a été modifié, et tous restent verts avec l'arc allongé. Leurs bornes sont relatives à `AirMax` et `Grace`, au plancher de 75 % et à `Duration`. Aucun test n'a été affaibli.
- `captureconnue.luau` :
  - `Mounted` d'un animal possédé : `New = false`, donc aucun cercle ;
  - espèce nouvelle : `New = true`, donc cercle ;
  - cas purs de `Capture.showRing` : boss, nouvelle variante, repli sur la collection, absence d'information.
  - La minuterie serveur, les missions et le compteur sont vérifiés inchangés.
- `runtime.luau` (vrai client) : l'ancien contrôle « R7 : cercle dessiné à chaque atterrissage » est **remplacé**, sur décision de l'utilisateur, par trois contrôles :
  - cercle de 28 segments pour une espèce nouvelle ;
  - aucun segment pour une espèce possédée ;
  - aucun éclat à la capture d'un animal possédé.

Vérifications : `tools/run_tests.sh` rc=0 sans « ECHEC », `stylua --check src` propre, `rojo build default.project.json -o /tmp/x.rbxl` OK. Aucune locale ajoutée à la racine du client ni du serveur : le repli `NewBadge` passe par un `require` dans le gestionnaire `Mounted`.

## Risques / à vérifier dans Studio

- **Saut plus « flottant »** : l'arc est 1,4 fois plus long pour la même hauteur. Si la sensation est molle, on peut monter `PeakPerSpeed` (×1,2 par exemple). Attention : un saut plus haut franchit plus d'obstacles, ce qui rend la course plus facile.
- **Avantage d'habitat « saut plus loin » ×1,5** : le vol monte à 3,36 s, soit ~360 studs à 130 studs/s. C'est plus que la vue (c'était déjà le cas avant, ~259 studs). Le plongeon ne vise que les animaux proches : à surveiller sur les espèces les plus rapides.
- **Allure de départ** : ×1,4 est une valeur de départ. Si c'est encore lent ou devenu trop vif, il suffit de régler `WildMotion.CONFIG.EarlyBoost` (et `EarlyFadeEnd`).
- **Cercle masqué** : un joueur qui rejoue le tutoriel avec des espèces déjà possédées ne verra pas de cercle. Le tutoriel ne se joue qu'à la première connexion.
