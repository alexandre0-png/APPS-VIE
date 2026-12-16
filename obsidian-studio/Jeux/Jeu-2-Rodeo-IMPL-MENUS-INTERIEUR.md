# Jeu 2 Rodéo : refonte de l'intérieur des menus (2026-12-16)

Retour de l'utilisateur : « Refonte aussi l'INTÉRIEUR des menus, qui ne sont pas très beaux ». Il juge le contenu des panneaux (listes, lignes de texte, boutons) trop plat et trop administratif. La carte, déjà refaite (IMPL-CARTE-VISUELLE), sert de référence de qualité visuelle.

Règles appliquées : R41 (menus soignés), R42 (album). Branche `menus-interieur` (base e231146).

Ce qui n'a pas été touché :
- aucun produit, prix ni offre Robux ;
- aucun module serveur ;
- les fichiers de rendu des courses (Scenery, Lighting, Track, effets), sur lesquels travaille un autre agent ;
- aucune publication.

**Rien n'a été vu dans Studio** : tout est vérifié par les tests Lune, sur de faux Instances.

## Briques communes (nouvelles)

- `ReplicatedStorage/WildRush/MenuStyle.lua` contient les règles pures. Il fixe :
  - les tailles de police par rôle (Titre, Valeur, Corps, Petit, Bouton), jamais sous 16 px, ou 18 px sur console (`DeviceProfile`) ;
  - les barres n/N en segments (10 au plus, avec un segment partiel) ;
  - les étoiles de difficulté ;
  - les pastilles d'état (NOUVEAU, PRÊT, POSSIBLE, VERROUILLÉ avec cadenas, FAIT, MAX, POSSÉDÉ, BIENTÔT) ;
  - l'icône de chaque type de mission ;
  - les états vides (« Rien pour le moment » et une ligne propre au panneau) ;
  - les consignes selon l'appareil (souris, toucher, manette) ;
  - `rowRects`, les rectangles d'une ligne de liste : icône, titre, étoiles, barre, récompense et bouton. Sur un écran large, ils sont sur une ligne. Sur un écran étroit, ils passent sur trois étages, sans chevauchement de 240 à 900 px de large.
- `ReplicatedStorage/WildRush/MenuKit.lua` pose les Instances, dans le style de la carte refaite :
  - cartes à relief (face, bord sombre, lèvre) ;
  - icônes `UIImages`, avec une pastille colorée et une lettre en repli ;
  - portraits d'espèces (`UIImages.Species`, sinon la couleur de base et l'initiale ; « ? » si verrouillé) ;
  - barres de segments avec une icône de récompense, étoiles, pastilles, cadenas dessiné et ligne de condition ;
  - valeur en pièces avec son icône, état vide illustré, en-tête de section, gros bouton à relief ;
  - `fitText` et `popIn` : ouverture courte, avec l'échelle finale forcée à la fin du tween **et** par un filet après 0,26 s.

  Le module est placé dans `ReplicatedStorage`, comme `UIImageKit`. ZooUI, MissionsUI et ShopUI, que certains tests chargent seuls, en ont donc besoin.
- `UiKit.minText()` : `UiKit.text`, `bigButton` et `limitText` appliquent maintenant le minimum de l'appareil, soit 18 px sur console. Il n'y a aucun changement sur PC ni sur téléphone.

## Par panneau

### Zoo (ZooUI)
- **Avant** :
  - recette dans une carte sombre ;
  - cartes d'habitat en texte (nom, « Niveau n », segments, revenu) ;
  - écran d'habitat en blocs de texte ;
  - zones en lignes de texte ;
  - enclos verrouillé en texte seul.
- **Après** :
  - **Recette** : grande pièce, « Recette du zoo » en petit, montant en grand, gros ENCAISSER avec la pastille PRÊT. Sur téléphone, le bouton passe sous le montant.
  - **Carte d'habitat** :
    - portrait de l'espèce et nom ;
    - « Niveau n » et 9 segments ;
    - gain par minute avec l'icône de pièce ;
    - pastille « POSSIBLE » sous le portrait quand l'amélioration est payable ;
    - AMÉLIORER avec son coût à droite (onglet Habitats), ou une flèche (onglet Zoo) ;
    - avertissement en une ligne ;
    - zone tactile au-dessus du portrait.
  - **Écran Habitat des X** :
    - titre avec le portrait et ◀ ▶ ;
    - **bandeau « Objectif : … » avec une barre n/N et un trophée**, tiré de `ZooUIModel.habitatGoalInfo` (même choix que `habitatGoal`, déjà testé) à partir des objectifs du niveau d'île (`opts.getLevel`, ajouté au client sans nouvelle locale racine) ;
    - domptés (patte) et revenu (pièce) ;
    - variantes ;
    - Niveau n et 9 segments ;
    - prochaine amélioration (étoile) ;
    - AMÉLIORER avec la pastille POSSIBLE, ou « Il manque » ;
    - Avantages, Retour et Jouer.
  - **Avantages** : médaillon « Lv n », coche (niveau atteint), cadenas (niveau futur), contour doré (niveau actuel), AMÉLIORER sur le niveau suivant.
  - **Zones** : carte avec une icône. Selon l'état : pastille OUVERTE, OUVRIR avec son coût, ou cadenas et condition en une ligne.
  - **Enclos verrouillé ou parcelle libre** : médaillon (cadenas ou maison), titre en grand, condition, OK. Aucune espèce n'est révélée.
  - **Habitats vides** : état vide illustré.
  - Consigne selon l'appareil sous la liste (« Touche une carte pour voir son habitat », « A : ouvrir… »).
  - Solde avec l'icône de pièce. Ouverture animée.
- **Ce qui reste** : la partie avancée (drapeau `ZOO_TABS_ADVANCED` : renommage, statistiques, décor, construire) garde ses lignes d'origine.

### Missions (MissionsUI)
- **Avant** : texte « label », « n/N · récompense », une barre fine et un bouton gris ou vert.
- **Après** : chaque ligne contient :
  - l'icône du type dans un médaillon (`MenuStyle.missionIcon` : capture, pièces, caisses, distance, explorations…) ;
  - un titre court ;
  - les **étoiles de difficulté** (champ `stars`) ;
  - une **barre n/N en segments** ;
  - la récompense avec l'icône de pièce ;
  - RÉCLAMER en gros bouton vert, seul bouton actif. Une mission en cours ou faite affiche une pastille (EN COURS, FAIT) et non un bouton mort.

  Autres changements :
  - la carte d'une mission prête est teintée en vert ;
  - le compte à rebours est dans une carte avec une icône ;
  - la liste vide est illustrée ;
  - le solde a son icône ;
  - l'ouverture est animée ;
  - sur téléphone, les lignes passent sur trois étages.
- **Ce qui reste** : les bannières d'achat (drapeau éteint) gardent leur forme d'origine, à la police près.

### Album (AlbumUI)
- **Avant** : compteur en petit texte, filtres en gros boutons, vignettes à bord uniforme, fiche en lignes de texte, « Aucun animal » en texte seul.
- **Après** :
  - compteur « n/54 découvertes » en haut avec l'icône de l'album et une barre ;
  - **filtres par île en puces** arrondies (dorée pour l'île choisie) ;
  - vignettes avec un **cadre de rareté** : couleur de la rareté possédée la plus haute, vert si l'espèce est capturée sans rareté, sombre sinon, avec une coche « capturé » ;
  - **fiche** dans une zone défilante :
    - photo avec un cadre de rareté, titre en grand, pastille de rareté ;
    - lignes avec icônes (île, variantes, habitat) ;
    - bande des variantes ;
    - les puces sont cachées sous la fiche ;
  - état vide illustré : un bandeau, ou dans la ligne des pages sur un écran bas ;
  - écran bas (téléphone en paysage) : le compteur passe dans la ligne du titre et les vignettes rapetissent (`AlbumUI.fitGrid`), pour ne jamais déborder.
- **Règles** : une espèce d'île fermée reste en silhouette « ? », sans nom ni cadre coloré. Aucune variante non possédée n'est montrée (inchangé).

### Boutique (ShopUI)
- **Avant** : le contenu des cartes était en **9 à 13 px**, le bouton faisait 32 px, les onglets étaient fixes.
- **Après** :
  - onglets en puces ;
  - cartes avec un contour doré quand l'article est achetable ;
  - pastille d'état sur l'aperçu (POSSÉDÉ, VERROUILLÉ avec cadenas, BIENTÔT) ;
  - nom sur une ligne ;
  - prix en évidence (icône de pièce, ou « R$ » vert) ;
  - contenu sur une ou deux lignes à 16 px ou plus, seulement s'il y a la place (le détail complet est dans la confirmation) ;
  - bouton de 44 px ;
  - une seule rangée si deux ne tiennent pas ;
  - état vide illustré ;
  - consigne selon l'appareil ;
  - texte de confirmation à 16 px ou plus.

  **Aucun prix, produit ni flux d'achat n'a changé.**

### Calendrier (CalendarUI)
- **Après** :
  - série avec une icône étoile et une **barre vers le prochain bonus** (icône de pièce) ;
  - horloge du serveur en texte secondaire (textes plus courts sur téléphone) ;
  - cases à relief ;
  - attente illustrée tant que la vue du serveur n'est pas reçue.
- **Inchangé** : la logique (RÉCLAMER toujours actif, messages de refus, défilement).

### Caisses / Récompenses (CrateUI)
- **Avant** : tout en proportions de l'écran, et des lignes de texte.
- **Après** : mise en page en pixels (`CrateUI:Layout`) :
  - en-tête (coffre, « RÉCOMPENSES », croix) ;
  - ligne de résultat ;
  - scène d'ouverture dans une carte ;
  - **cartes de caisses** (icône de coffre, texte complet de la caisse, OUVRIR) ;
  - **cartes de niveaux validés** (trophée) ;
  - états vides (« Rien pour le moment / Aucune caisse en attente. ») ;
  - deux colonnes sur grand écran, une colonne sur téléphone ;
  - ouverture animée.

  Le bouton d'accès (coffre de la carte) et les textes sont inchangés.

### Fin de course (EndScreenUI)
- **Après** :
  - **carte vedette** : distance en grand, flèche, ou **trophée** en cas de record ;
  - gain de pièces avec son icône ;
  - lignes du résumé en bandes arrondies avec une icône (distance, caisses, missions, habitats, total, captures) ;
  - mise en page en pixels.
- **Inchangé** : boutons REJOUER et RETOUR AU ZOO, tableau des objectifs.

### « Continuer ? » (ReviveUI)
- La légende passe à la police de l'appareil, sur deux lignes possibles. La croix a une taille minimale.
- Le reste est volontairement inchangé : c'est un flux Robux.

### Paramètres / aide (HubPanel « skins »)
- Le jeu n'a pas de panneau de paramètres. L'aide est la carte du guide (HubGuideUI, non modifiée : déjà réglée par IMPL-RETOURS2/3).
- La liste des skins a maintenant des cartes à relief : île (icône carte), animal (**portrait**), skins (pot de peinture), et un état vide illustré. Ouverture animée.

## Tests

- **Nouveau `tests/menusinterieur.luau`** (1 784 vérifications). Les vrais modules sont chargés sur de faux Instances dont `AbsoluteSize` et `AbsolutePosition` sont **calculés** : UDim2, ancrage, UIListLayout, UIGridLayout, UIPadding, SizeConstraint, découpe des listes défilantes.
- Écrans testés : 360x640, 390x844, 844x390, 768x1024 et 1920x1080 (tactile pour les quatre premiers), plus console (1920x1080, téléviseur, manette).
- Panneaux testés : Zoo (5 écrans et le chargement), Missions (pleine et vide), Album (grille, fiche, fiche verrouillée, vide), Boutique (deux onglets), Calendrier (attente et vue), Caisses (pleine, après ouverture, vide), fin de course, « Continuer ? », skins.
- Vérifications faites sur chaque écran :
  - rien ne sort de l'écran ni du panneau (en largeur seulement dans une liste défilante) ;
  - aucun texte ne sort de son cadre ;
  - les textes tiennent : estimation à 0,52 em par caractère, à la police minimale si le texte est mis à l'échelle ;
  - polices de 16 px ou plus (18 px en console) ;
  - boutons cliquables de 44 px ou plus ;
  - aucun chevauchement de boutons ;
  - **aucun bouton sous un fond** : ZIndex d'un parent, ou forme pleine dessinée par-dessus ;
  - **un seul gestionnaire d'activation par bouton**, et aucun bouton actif sans gestionnaire ;
  - **états vides illustrés**.
- Vérifications pures sur `MenuStyle` : tailles, segments, étoiles, icônes, consignes, et `rowRects` sur toutes les largeurs.
- Contrôle : ce test a bien attrapé des défauts réels pendant la refonte, puis corrigés :
  - une zone tactile d'habitat couverte par le portrait ;
  - un texte « Recette du zoo » sur deux lignes à 360 px ;
  - les puces de l'album sous la fiche ;
  - une grille de l'album hors du panneau en 844x390 ;
  - les onglets de la boutique à 38 px, sous la croix ;
  - des titres de missions sur trois lignes ;
  - la légende de « Continuer ? » à 16 px en console.
- **Tests existants** : aucun seuil n'a été modifié ni affaibli. Les noms d'instances et les textes sur lesquels ils s'appuient sont gardés : `Cash`, `CashAmount`, `Collect`, `Habitat_*`, `Open_*`, `Upgrade`, `HabitatTitle`, `Tamed`, `IncomeText`, `LevelText`, `NextPerk`, `UpgradeTop`, `Perk_Lv*`, `Pen*`, `Zone_*`, boutons « RÉCLAMER », `Counter`, `Filter_*`, `Cell_*`, `Detail`, `Card_*`, `Action`, `Crate*`, `Open_<clé>`, `ResultLine`, `Gain`, `Lid`, `EndScreen.Distance` / `Coins` / `Stats` / `QuestBoard`, `EndRetry` / `EndHub`, etc.
- `tools/run_tests.sh` : rc=0 sans « ECHEC ». `stylua --check src` est propre. `rojo build` passe.
- Locales racine : client 0 en plus (`getLevel` est dans la table d'options de ZooUI), serveur non touché.

## À vérifier dans Studio
- Le rendu réel des cartes à relief (lèvre sous le contenu), des portraits ronds (images d'espèces dans un cercle) et des puces arrondies (rayon 22).
- La largeur réelle des polices : l'estimation est de 0,52 em ; un texte pourrait être coupé plus tôt que prévu.
- L'ordre de dessin en ZIndex Global :
  - zones tactiles des habitats et des vignettes au-dessus des portraits ;
  - pastilles sur les aperçus 3D de la boutique ;
  - icônes des lignes de fin de course.
- L'ouverture animée (échelle 0,94 vers 1) sur les panneaux du zoo, des missions, de la boutique, des caisses et des skins.
- Le bandeau d'objectif de l'habitat avec un vrai objectif « habitat au niveau N » du serveur.
- La boutique avec des articles achetables (`ForSale`) : la confirmation n'a été rendue qu'en lecture de code, car aucun article n'est achetable dans les tests.
