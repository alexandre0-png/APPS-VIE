# Jeu 2 Rodéo : carte visuelle des îles (2026-12-16)

Retour de l'utilisateur sur la capture du panneau « Carte des îles » : « Pas assez visuel ». En haut, un énorme bandeau jaune « RÉCOMPENSES ». Dessous, une petite ligne de texte « 7 explorations · 4/11 rencontrées · 3/11 capturées », puis une seule grande carte d'île (Savane). Il fallait faire défiler pour voir les autres îles.

Règles appliquées : R43 « carte visuelle et lisible », R41 « menus soignés ». Branche `carte-visuelle` (base c95d5c9). Aucune ressource 3D nouvelle, aucun produit ni prix, aucune publication.

## Ce qui change à l'écran
- **Barre de titre** : « Carte des îles », un **bouton coffre compact** (image `coffre_ferme`, sinon un coffre dessiné, avec une pastille rouge qui affiche le nombre de caisses à ouvrir), puis la croix ≥ 48 px. Le grand bandeau RÉCOMPENSES disparaît. Le bouton reste celui de `CrateUI` (même nom, même écran des caisses). Son texte « RÉCOMPENSES (n) » est gardé, mais rendu transparent.
- **Bandeau fin** : 3 compteurs avec icônes (`carte`, `patte`, `coche`) pour les explorations, les espèces rencontrées et les espèces capturées de l'île en cours. Ce sont les mêmes nombres que l'ancienne ligne (`IslandStats` du serveur). Le libellé n'apparaît que si la case est assez large, sinon le nombre est seul.
- **La carte** : une mer en dégradé (UIGradient) avec des vagues légères, à positions fixes. Les **5 îles sont visibles ensemble** :
  - téléphone ou tablette en portrait : zigzag vertical, île 1 en haut, voisines sur des côtés opposés ;
  - téléphone en paysage : rangée horizontale, hauteur alternée ;
  - PC : deux rangées en quinconce, avec de grandes îles.

  Aucun défilement sur les 5 écrans testés. Si la place manque (écran inhabituel), le défilement est très court et la carte se place sur l'île en cours.
- **Formes par biome** (Frame, UICorner, rotation) : chaque île a un rivage clair et une ombre sur la mer.
  - Savane : île ovale de sable et d'herbe, deux acacias, une dune, un rocher rouge.
  - Jungle : trèfle de 3 lobes verts, une rivière, des arbres ronds, une fleur.
  - Montagnes : bloc rocheux, 3 sommets enneigés, un lac gelé.
  - Polaire : plaques de banquise, des icebergs, un igloo, de la neige.
  - Antique : plateau, un temple à colonnes, une muraille crénelée.
- **Chemin** en pointillés entre les îles, dans l'ordre de progression. Il est jaune jusqu'aux îles ouvertes et gris vers les îles verrouillées.
- **Île actuelle** : halo doré, drapeau rouge planté, petit bateau sur la mer à côté, pulsation brève à l'ouverture (2 battements, UIScale ; l'échelle finale est forcée à 1).
- **Sur chaque île** :
  - le nom court sur une plaque (verte si l'île est terminée, dorée si c'est l'île actuelle) ;
  - la couronne du boss final (dorée s'il est vaincu, grise sinon) ;
  - un anneau « n/5 » : un médaillon et 5 segments, le nombre de niveaux validés ;
  - les pastilles d'espèces : image `UIImages.Species` si elle existe, sinon la couleur de base de l'espèce ; une silhouette « ? » pour une espèce jamais rencontrée ; un contour vert et une coche pour une espèce capturée ;
  - une pastille rouge pour les caisses prêtes de cette île.
- **Îles futures** : grisées, avec un cadenas (image `cadenas` ou cadenas dessiné) et la condition en une ligne (« Finis Jungle »).
- **Fiche détaillée** : elle s'ouvre quand on touche ou clique une île, ou avec A à la manette. Elle couvre la carte, et la barre de titre reste visible. Elle contient, dans l'ordre :
  - l'illustration du biome (`MapModel.Biomes`) avec l'état ;
  - les 5 niveaux en pastilles reliées ;
  - le boss avec sa couronne ;
  - « Prochain arrêt » et les objectifs du niveau, chacun avec sa barre de progression et une coche ;
  - les animaux de l'île (statut, silhouettes) ;
  - les récompenses : la ligne de récompense du niveau, et un bouton « Ouvrir n caisses » qui ouvre l'écran des caisses ;
  - le bouton **« Y aller »** ;
  - sa propre croix pour fermer.

## Règles respectées
- Île verrouillée : toutes ses espèces sont en silhouette « ? », sans image ni couleur, **même une espèce déjà vue**. Aucun nom de boss (« Boss : ? »), aucune caisse (même forgée dans la vue), aucun objectif. La récompense est remplacée par « à découvrir ».
- Aucune variante (rare, dorée, épique) n'est montrée sur la carte : seulement la couleur de base de l'espèce, sans badge ni rareté.
- « Y aller » n'apparaît que pour **l'île en cours** (ouverte). Le serveur lance la course sans choix d'île (`RunRemote` sans argument). Une île terminée affiche donc « Les courses partent de l'île en cours » au lieu d'un bouton qui mentirait.
- Zone sûre : `HudLayout.panel` reçoit tous les insets réels (`UiKit.insets()` : barre Roblox, encoches, marge TV de `DeviceProfile`). Le texte minimal de l'appareil est respecté (18 px sur TV). La barre Roblox n'est jamais recouverte.
- ZIndex (ScreenGui en Global) : chaque zone a sa base (mer, chemin, îles ≤ 19, bateau). L'attribut `ZLift` pose la scène sur la terre et les étiquettes sur la scène. L'écran des caisses (20 à 22) passe au-dessus des îles, et la fiche au-dessus de tout. Ouvrir les caisses ferme la fiche.

## Manette, clavier
- `MapUI:PadContext()` renvoie « map » ou « mapsheet ». `MapUI:PadTarget()` désigne l'île actuelle sur la carte, et « Y aller » (sinon la croix) dans la fiche.
- Les îles sont reliées en cycle par `NextSelectionUp/Down/Left/Right` (suivante, précédente, en boucle).
- La fiche est modale : les îles ne sont plus sélectionnables tant qu'elle est ouverte.
- B et Échap ferment d'abord la fiche, puis la carte. PadNav mémorise l'île choisie et y revient.

## Code
- Nouveau `ReplicatedStorage/WildRush/MapAtlas.lua` (pur), qui contient :
  - `layout` et `atlas` (mise en page) ;
  - `islandParts`, `speciesGrid`, `ringDots`, `pathDashes`, `waves`, `boat`, `padNeighbors` ;
  - `Art` (formes par biome) et `grey` ;
  - `islands` (règles), `counters`, `countersWide`, `sheet`, `objectiveFrac`, `nodesFor`.
- `MapUI.lua` réécrit (dessin seulement). Son API est gardée : `new`, `Render`, `Hide`, `IsOpen`, `screen`, `close`, `rewards`. Nouvelles fonctions : `OpenSheet`, `CloseSheet`, `SheetOpen`, `PadContext`, `PadTarget`.
- `MapModel` est inchangé : `islandRows`, `Biomes`, `rewardLine` et `nextStopTitle` sont réutilisés. `MapModel.layout` n'est plus utilisé par MapUI ; il est gardé pour les tests existants.
- `WildRushClient` : 3 retouches dans des fonctions existantes (PadNav `resolve` et `onBack`, Échap). Aucune nouvelle locale racine.
- HudLayout, UiKit, CrateUI : non modifiés.

## Tests
- Nouveau `tests/cartevisuelle.luau` (223 vérifications). Il porte sur 5 écrans × 3 à 4 jeux d'insets (barre de 58 ou 36 px, encoches ou barre d'accueil, marge TV). Il vérifie :
  - le panneau sous la barre et dans la zone sûre ;
  - le titre, le coffre et la croix, sans chevauchement, ≥ 48 px ;
  - le bandeau et les 3 compteurs, la carte et la fiche ;
  - verticale en portrait, horizontale en paysage ;
  - les 5 îles dans la toile, sans chevauchement, dans l'ordre ;
  - un défilement ≤ 1/3 (en pratique 0 px) et un chemin visible ;
  - le contenu de chaque île en place, ainsi que le bateau ;
  - les biomes distincts, l'anneau, les vagues fixes ;
  - les états ouverte / verrouillée / terminée et les règles (silhouettes, une espèce vue sur une île verrouillée, aucune variante, une caisse forgée) ;
  - les compteurs (mêmes nombres que l'ancienne ligne) ;
  - les fiches des îles actuelle, terminée et verrouillée ;
  - le cycle manette ;
  - les sources.
- `runtime.luau` (client complet, faux Instances) :
  - la carte s'ouvre avec 5 îles (Savane ouverte, Jungle verrouillée), les compteurs, le coffre et la croix, et la fiche fermée ;
  - **les anciennes vérifications** (prochain arrêt, récompense, checklist « (Terminé) », 3 étapes et 2 traits, JOUER et RETOUR, récompense du niveau de caisse) **passent maintenant après le toucher de l'île**, puisque le détail est dans la fiche. Elles sont inchangées ;
  - nouveau : un rendu réel sur 360x640, 390x844, 844x390, 768x1024 et 1920x1080 (panneau dans l'écran et sous la barre, toile, 5 îles sans chevauchement).
- Adaptations expliquées (pas d'affaiblissement) :
  - `menus.luau` cherche `lockOverlay(art, false` au lieu de `lockOverlay(art)`, à cause de la nouvelle signature.
  - `retours2menus.luau` : « Carte : inset réel » cherche `MapAtlas.layout(size.X, size.Y, UiKit.insets()`, qui passe tous les insets et non plus seulement `.top`. S'y ajoute une vérification « carte visuelle sous la barre Roblox » sur les 8 écrans × 2 insets.
- Fin : `tools/run_tests.sh` rc=0 sans ECHEC, `stylua --check src` propre, `rojo build` OK.

## À vérifier dans Studio (rien n'a été vu en vrai)
- Le rendu réel des formes : les losanges des montagnes, les lobes de la jungle, le dégradé de la mer, les pastilles d'espèces de 10 à 32 px et leurs images.
- L'ordre d'affichage en ZIndex Global (scène sur la terre, étiquettes, cadenas). L'écran des caisses doit passer devant la carte.
- La pulsation (UIScale centré grâce à `AnchorPoint` 0,5) et le défilement automatique vers l'île actuelle (cas rare).
- La manette : le cycle des îles, A ouvre la fiche, B la ferme, la sélection revient sur l'île.
- La lisibilité de la fiche sur un téléphone de 360 px : noms d'espèces tronqués à 64 px de vignette.
