# Jeu 2 Rodéo : menus à pictogrammes (2026-12-17)

Retours de test (troisième série, RETOURS-TEST-V95) :
- **T9** « Améliorer le menu habitat et les autres : plus clair, plus synthétique, pas que du texte, des images. »
- **T10** « La première partie du menu des îles doit être beaucoup plus claire : on ne comprend pas comment on passe d'une île à une autre, ni les points de couleur. »
- **T11** « Dans les menus, des designs trop carrés / ronds, sans que ce soit clair. »

Branche `menus-pictos` (base a3776fe, lot pictos : 55 images dans `UIImages.Icons`, voir IMPL-PICTOS). Aucun produit, aucun prix, aucune publication. Fichiers de course et d'enclos (WildMotion, Flight, Difficulty, Spawner, Variants.pick, BoatFactory, ZooDeck, HubZoo, NewBadge, VariantSeen) **non touchés** ; l'étiquette « NOUVEAU » de ZooUI n'est pas modifiée.

**Rien n'a été vu dans Studio** : tout est vérifié par les tests Lune sur de faux Instances à géométrie calculée.

## Règles communes

- **Icône d'abord**, mot à côté quand la place le permet ; un picto dont le sens n'est pas évident a un libellé ou une infobulle.
- Pictos **≥ 28 px** (32 px le plus souvent). Seuls les signes d'appoint posés en coin d'un picto (coche d'une marche faite, cadenas de l'île suivante, « récompense prête » en coin d'une mission, cadre de rareté) sont plus petits ; ils portent l'attribut `PictoBadge`.
- **Repli dessiné** partout : si l'image manque, une pastille colorée **avec une lettre** (jamais une pastille muette). `MapUI` (fonction locale `picto`) et `MenuKit.picto` marquent chaque picto de l'attribut `Picto = <clé>` (et `PictoFallback` en repli) : le test vérifie la clé.
- Couleurs : `Theme.UI` / `Theme.Palette` uniquement.
- Un seul gestionnaire `Activated` par bouton (ButtonGuard inchangé) ; aucun bouton sous un fond (audit).

## Briques ajoutées

- `MenuStyle` (pur) :
  - `STATUS[*].Image` : `ready` = `etat_pret`, `locked` = `etat_bloque`, `done` / `owned` = `etat_termine`, `can` = `amelioration_possible`, `max` = `niveau_max`, `soon` / `progress` (nouveau, « EN COURS ») = `objectif_en_cours`, `today` = `calendrier` ;
  - icônes de mission par type (lot pictos) : `capture` → `especes_capturees`, `species` / `discover` → `especes_rencontrees`, `distance` → `obj_courir`, `swaps` / `jumps` → `obj_sauter`, `explore` → `explorations`, `upgrade` → `niveau_habitat`, `variant` / `rare` → `obj_variantes`, `crate` → `caisse`, `boss` → `boss_crane`, `dailies` → `succes` ;
  - `RARITY` (gemme `rarete_*` et cadre `cadre_*` par rareté ; Uncommon = commun), `FRAME_SCALE = 1.4` ;
  - `perkIcon(entrée HabitatPerks)` : `perk_eclair`, `perk_aimant`, `perk_lasso_grand`, `perk_saut`, `perk_bouclier`, `perk_sac_pieces`, `coffre_ferme`, `billet_zoo`, `obj_variantes`, `objectif_en_cours` (colère), `especes_rencontrees` (apparitions) ;
  - états vides : calendrier → `calendrier`, caisses → `caisse`.
- `MenuKit` : `picto`, `gem`, `rarityFrame` (cadre posé à 1,4 × le portrait, centré, au-dessus) ; `pill` pose le picto d'état (≥ 28 px) devant le mot, ou **le picto seul** si le mot ne tient pas.
- `MapAtlas` (pur) : `goal`, `goalLayout`, `legend`, `STATUS`, `islandStatus`, `lockedMessage`, `article`, `BIOME_ICON`, `OBJECTIVE_ICONS` / `objectiveIcon`, `COUNTER_ICONS`, `compact`, `pathArrow`, `linesFor`, `MIN_PORTRAIT`.

## Par menu

### 1. Carte des îles (MapUI / MapAtlas), T10

**Avant** : barre de titre, bandeau de 3 compteurs (carte, patte, coche), puis la carte. Sur chaque île : plaque de couleur (verte, dorée, grise), anneau « n/5 » à 5 **points de couleur**, pastilles d'espèces (souvent des points de 8 à 15 px sur téléphone), **pastille rouge** des caisses, couronne grise du boss. Rien ne disait comment passer à l'île suivante.

**Après** :
- **Bandeau « Prochaine étape : <île> »** (`NextGoal`), au-dessus de la carte en portrait, en colonne à gauche en paysage et sur PC :
  - tête : vignette du biome en cours (`biome_*`) et « Prochaine étape : Montagnes » ;
  - **5 marches** `niveau_1` … `niveau_5` (`Stair_1..5`) : faites (coche `objectif_termine` en coin), **en cours en surbrillance dorée**, à venir estompées ; puis `fleche_droite` et la **vignette de l'île suivante** (`biome_*`, cadenas en coin si fermée) et son nom ;
  - **message d'état** à picto : « Niveau 3/5 : valide les 5 niveaux pour ouvrir les Montagnes. » (`objectif_en_cours`), « Termine ces objectifs pour ouvrir la Jungle. » au niveau 5, « Île terminée ! Direction la Jungle. » (`etat_termine`) ;
  - **jusqu'à 4 objectifs** du niveau en cours (ceux à faire d'abord) : picto du type (`explorations`, `especes_capturees`, `especes_rencontrees`, `niveau_habitat`, `obj_courir`, `obj_sauter`, `obj_variantes`, `piece`, `boss_crane` puis `couronne` une fois vaincu…), compte `n/N` compact (« 1,5 k/3 k »), barre ; ce sont des boutons : **infobulle** avec le texte complet au toucher ou à la sélection manette.
- **Légende repliable** : bouton « ? » (`LegendButton`, picto `question`) au bout du bandeau des compteurs ; 4 entrées picto + mot : `ile_actuelle` « Tu es ici », `ile_terminee` « Terminée », `cadenas` « Verrouillée », `recompense_prete` « Caisses à ouvrir ». Elle s'ouvre sous la tête du bandeau (en colonne, le bandeau défile jusqu'à elle).
- **Compteurs** : pictos `explorations`, `especes_rencontrees`, `especes_capturees` (28 à 32 px) ; ce sont des boutons à **infobulle** (« Espèces rencontrées sur cette île : 4 sur 11 »). Infobulle `Tooltip` en haut de la carte, cachée après 3 s.
- **Îles** : vignette Blender du biome (`biome_savane`, `biome_jungle`, `biome_montagne`, `biome_banquise`, `biome_ruines`), grisée si fermée (les formes dessinées restent le repli) ; **statut en picto** (`ile_actuelle`, `ile_terminee` ; `cadenas` sur une île fermée) ; **numéro d'ordre 1 à 5** devant le nom ; niveau atteint en `niveau_n` (au lieu des 5 points) ; boss `boss_crane` / `couronne` ; caisses prêtes `recompense_prete` + nombre (au lieu de la pastille rouge) ; espèces : portraits seulement s'ils font ≥ 16 px, sinon picto `especes_capturees` + « 3/11 » (plus aucun point de couleur illisible) ; espèce inconnue : picto `question`.
- **Chemin** : flèches `fleche_droite` orientées entre deux îles (sens 1 → 5), sous les îles.
- **Fiche d'île** : ligne d'état à picto (« Verrouillée : finis d'abord la Jungle » avec `etat_bloque`, « Île terminée ! » avec `etat_termine`) ; objectifs avec picto du type et état `objectif_termine` / `objectif_en_cours` (avant : un rond de couleur) ; niveaux en `niveau_n` ; boss en `boss_crane`.
- **Manette** : depuis la 1re île, « haut » monte au bandeau ; compteurs, légende et objectifs reliés gauche / droite ; « bas » revient sur l'île en cours ; la sélection d'un compteur ou d'un objectif montre son infobulle. Le cycle des îles est inchangé.
- Mise en page : zigzag vertical dès que **l'écran** est en portrait (le bandeau rend la zone de carte plus large que haute sur 360x640 et 768x1024) ; pas vertical réduit à 0,52 (au lieu de 0,62) si la carte est basse (les voisines sont sur des colonnes disjointes, aucune île ne se chevauche) ; en paysage, îles de 108 px au moins (défilement court sur téléphone en paysage) ; le bateau est posé sous les îles.

### 2. Zoo et habitats (ZooUI), T9

**Avant** : portraits ronds à bord uni, « Niveau n » en texte, pastilles « POSSIBLE » / « MAX » en texte, « Lv n » en médaillon texte, icônes génériques (patte, pièce, trophée, étoile).

**Après** :
- **Cartes d'habitat** : portrait dans son **cadre de rareté** (`cadre_*`, 1,4 × le portrait, centre transparent) ; `niveau_habitat` + « Niv. n » + 9 segments ; `pieces_minute` + « +N pièces/min » ; « POSSIBLE » devient le picto `amelioration_possible` (seul, sous le portrait) ; « Niveau max » = `niveau_max`.
- **Habitat des X** : portrait encadré dans le titre ; bandeau d'objectif d'habitat (`habitatGoal`) avec le picto `niveau_habitat` ; domptés = `especes_capturees`, revenu = `pieces_minute` ; **niveau actuel → suivant** en pictos (`niveau_habitat`, « Niveau n », `niveau_n`, `fleche_droite`, `niveau_n+1` ; `niveau_max` au bout) au-dessus des 9 segments ; prochaine amélioration précédée du **picto de son avantage** (`perk_*`) ; **variantes en vignettes colorées** (couleur principale de la variante) avec la **gemme** de leur rareté (`rarete_*`) ; bouton jeton avec `jeton_amelioration` ; bandeau des jetons (`jeton_amelioration`).
- **Avantages** : `niveau_n` dans le médaillon, picto de l'avantage (`perk_eclair`, `perk_aimant`, `perk_lasso_grand`, `perk_saut`, `perk_bouclier`, `perk_sac_pieces`, `coffre_ferme`…) en coin du médaillon (le texte garde sa largeur), atteint = `etat_termine`, futur = `etat_bloque`.

### 3. Autres menus, T11

- **Missions** : type en picto du lot (`especes_capturees`, `obj_courir`, `obj_sauter`, `caisse`, `explorations`, `niveau_habitat`, `obj_variantes`, `boss_crane`…) ≥ 28 px ; mission prête : `recompense_prete` en coin du médaillon ; « EN COURS » = `objectif_en_cours`, « FAIT » = `etat_termine` ; en-tête du compte à rebours et onglets : `mission_journaliere`, `mission_hebdo`, `succes`.
- **Album** : rareté en **gemme** `rarete_*` (le mot à côté si la vignette est large) ; capturé = `especes_capturees` ; fiche : photo dans son **cadre de rareté**, rareté = gemme + mot (avant : pastille « MAX » dorée), lignes à picto (gemme, vignette du biome, `obj_variantes`, maison) ; variantes : gemme au lieu du point de couleur.
- **Calendrier** : série = `calendrier` ; jour prêt `etat_pret`, fait `etat_termine`, futur `etat_bloque` (trois silhouettes) ; attente illustrée = `calendrier`.
- **Caisses** : cartes de caisse en `caisse` ; état vide en `caisse`.
- **Boutique** : pastilles d'état (POSSÉDÉ, VERROUILLÉ, BIENTÔT) avec leur picto via `MenuKit.pill` ; **aucun prix ni produit changé**.
- **Fin de course** : distance = `distance`, missions = `mission_journaliere`, captures = `especes_capturees` (pictos 28 px).

## Tests

- **Nouveau `tests/menuspictos.luau`** (≈ 1 400 vérifications ; infrastructure copiée de `menusinterieur.luau` : faux Instances à géométrie calculée et même audit : débordements, polices ≥ 16 / 18 px console, boutons ≥ 44 px, aucun chevauchement de boutons, aucun bouton sous un fond, un seul gestionnaire par bouton). Écrans 360x640, 390x844, 844x390, 768x1024, 1920x1080, console. En plus :
  - chaque élément `Picto` : la clé existe dans `UIImages` et l'image est posée, ou son repli dessiné (lettre) est là ; taille ≥ 28 px hors `PictoBadge` ;
  - **carte** : aucune pastille de couleur muette (rond plein sans image ni texte) ; pictos des compteurs, des îles (5 biomes, statuts, `niveau_n`, `boss_crane` / `couronne`, `recompense_prete`) ; flèches du chemin et numéros 1 à 5 ; bandeau (titre, 5 marches avec la 3e en surbrillance, île suivante, message, 4 objectifs à picto) ; infobulles (compteur, objectif, disparition après 3 s) ; manette ; légende ouverte (4 entrées visibles) puis repliée ; fiches (île en cours, île verrouillée « Verrouillée : finis d'abord la Jungle ») ; **carte sans aucune image** : chaque picto a sa lettre de repli ;
  - règles pures du bandeau (titre, marches, 4 objectifs, nombres compacts, messages des niveaux 3 et 5, île terminée), légende, et `goalLayout` sans débordement de 236 à 1 400 px (colonne ou non, légende ouverte) ;
  - **habitats** : chaque avantage de chaque espèce a un picto existant (aucun repli « étoile »), les 6 `perk_*` servent ; gemmes et cadres des 5 raretés ; pictos des pastilles et des missions ; cartes (cadre 1,4 × le portrait et centré), habitat (niveau_1 → niveau_2, avantage suivant, vignettes de variantes à gemme, objectif, jeton), avantages (9 lignes `perk_*` + `niveau_n`, `etat_termine` / `etat_bloque`) ;
  - missions, album (grille, fiche avec cadre), calendrier, caisses, boutique, fin de course : audit + pictos + clés attendues.
- **Tests existants adaptés (aucun seuil affaibli)** :
  - `cartevisuelle.luau` : « carte verticale en portrait » compare maintenant `A.Vertical` à l'**écran** (`h > w`) et non plus à la forme de la zone de carte, que le bandeau rend plus large que haute sur 360x640 et 768x1024. Même intention (portrait = zigzag vertical), toutes les autres vérifications (îles disjointes, défilement ≤ 1/3, contenu des îles) inchangées et vertes.
  - `menusinterieur.luau` : icônes de mission attendues `especes_capturees` (capture, avant `patte`) et `obj_variantes` (variante, avant `etoile`) ; même exigence (une image par type).
- `tools/run_tests.sh` rc=0 sans « ECHEC », `stylua --check src` propre, `rojo build` OK. Locales racine : WildRushClient et serveur non touchés.

## Ce qui reste / à vérifier dans Studio

- Rendu réel des images (ScaleType Fit) et netteté à 28-32 px, surtout `niveau_habitat`, `perk_sac_pieces`, `caisse` contre `coffre_ferme` (défauts signalés par IMPL-PICTOS).
- `biome_banquise` (clair) sur la mer : la vignette est posée sans fond ; à juger.
- Cadres de rareté : centrage réel du trou (60 %) sur les portraits ronds ; le cadre est dessiné au-dessus du portrait (ZIndex), les zones tactiles restent au-dessus.
- Pastilles d'état : le picto déborde de 2 à 3 px d'une pastille basse (22-24 px) ; sur les pastilles étroites (« POSSIBLE » sous le portrait, « Niveau max » sur téléphone), seul le picto reste.
- Infobulle : position en haut de la carte (pas collée à l'élément touché) ; durée 3 s.
- Manette : vérifier que « haut » depuis la 1re île atteint bien le bandeau (NextSelectionUp) et que la sélection montre l'infobulle (SelectionGained).
- Non fait : ruban « NOUVEAU » (laissé à l'autre agent), `ile_a_venir` (la légende montre `cadenas` pour toute île fermée, conformément aux 4 entrées demandées), boutique au-delà des pastilles (aucun prix touché), HubPanel (skins) et « Continuer ? » (flux Robux) inchangés.
