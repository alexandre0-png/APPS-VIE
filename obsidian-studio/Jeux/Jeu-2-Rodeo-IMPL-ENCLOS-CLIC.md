# Jeu 2 Rodéo : enclos cliquables et NOUVEAU sur les variantes (test v103)

Branche `enclos-clic` (base c95d5c9). Demandes :
- D1 « On pourrait cliquer sur les enclos pour voir ce que font les améliorations. »
- D2 « Il faut le NOUVEAU aussi sur les variantes des espèces et qu'on puisse les voir dans les enclos. »

Aucun produit, prix ni publication touché. Rien n'a été vu dans Studio : tout est vérifié par les tests Lune seulement.

## D1 : enclos cliquables

### Sélection
- **Une pièce de sélection par enclos**, invisible, créée **côté client**. Elle est rangée dans le dossier `WRPenPick`, sous la caméra.
  - Ce dossier est local : il n'est jamais répliqué et il est hors du modèle du bateau, donc hors des budgets de pièces du serveur (`PartCount`).
  - Réglages de la pièce : `Transparency 1`, `Anchored`, `CanCollide false`, `CanTouch false`, `CanQuery true`, `CastShadow false`.
  - Taille : la boîte du modèle `Pen`, avec au moins 6 studs de haut.
- **Rayon client** depuis le curseur : `Camera:ScreenPointToRay`, puis `workspace:Raycast` avec le filtre **Include** sur ce dossier. Seules les pièces de sélection sont testées, aucune autre pièce du jeu.
- On n'utilise ni ClickDetector ni ProximityPrompt.
- **Souris** :
  - survol : surbrillance légère ;
  - clic (appui puis relâche, moins de 14 px de déplacement, moins de 0,5 s) : ouverture.
- **Tactile** : un toucher bref ouvre l'enclos. Un glisser n'ouvre jamais rien. La caméra du zoo n'a pas de rotation au doigt, donc aucun conflit avec elle.
- **Manette** :
  - L1/L2 ou R1/R2, ou un cran du stick droit : enclos précédent ou suivant, dans l'ordre des `Slot` ;
  - A : ouvre l'enclos. Un bouton « A : voir l'enclos » est posé au-dessus de l'enclos et PadNav le sélectionne (nouveau contexte `pens`) ;
  - B : rend la main à JOUER ;
  - après 10 s sans geste, la sélection est retirée.
- **Interface prioritaire** :
  - aucun rayon n'est lancé si le point touche l'interface (`GetGuiObjectsAtPosition`, même règle que `Controls:OverGui`) ;
  - même chose si Roblox a déjà traité l'entrée (`processed`) ;
  - la scène n'est sélectionnable que quand JOUER est visible : pas de panneau ouvert, pas d'écran de fin, pas de tutoriel en attente, pas de course, pas de transition.
- **Un seul Highlight** (`WRPenHighlight`), jamais permanent :
  - il est posé sur l'enclos ouvert tant que son panneau est ouvert ;
  - sinon sur l'enclos choisi à la manette, sinon sur l'enclos survolé ;
  - il est retiré à la fermeture, en course et hors du bateau.

### Ce qui s'ouvre (ZooUI)
- `ZooUI:OpenPen(info)` réutilise `detail` / `detailMode`, l'API exposée par la refonte C2. Il ouvre l'écran « Habitat des X », qui contient :
  - le niveau et la barre de 9 segments ;
  - **« Prochaine amélioration (Lv n) : … »**, nouveau : texte de HabitatPerks ;
  - le bouton AMÉLIORER avec son coût, ou « Niveau max » ;
  - le bouton « Avantages », qui mène à l'écran Lv 9 → Lv 1 ;
  - **les variantes possédées**, nouveau : pastilles, avec NOUVEAU sur celles pas encore vues ;
  - les boutons Retour et Jouer.
- **Enclos « ??? »** : carte « ??? » avec « Débloque cette espèce : capture-la en course (île Savane, niveau d'exploration 3, après 1000 m). ».
  - La condition vient de `SpawnProgression.entry`, `IslandProgress.islandOfSpecies` et `Islands.name`.
  - La carte ne donne jamais le nom de l'espèce ni ses variantes.
- **Parcelle libre** : carte « Parcelle libre » avec « Capture une nouvelle espèce pour remplir cette parcelle. ».
- **Fermeture** : la croix, Échap et B ferment comme avant (contexte `zoo`). Le bouton OK ferme aussi la carte d'un enclos verrouillé ou libre.
- **Réseau** : aucun envoi au clic.
  - La vue du zoo déjà reçue est réutilisée, sans demande ni rafraîchissement périodique.
  - Si aucune vue n'a jamais été reçue, une seule demande `view` part.
  - AMÉLIORER envoie l'intention existante `{action = "upgrade", species}`, que le serveur valide comme avant.

## D2 : NOUVEAU sur les variantes

- **(a) En course** (`NewBadgeRules.textFor`, `NewBadge`) :
  - une espèce jamais capturée affiche « NOUVEAU » (inchangé) ;
  - une espèce capturée dont la variante ne l'a jamais été affiche « NOUVELLE VARIANTE », dans le même rouge ;
  - une variante déjà possédée n'affiche rien ;
  - une seule étiquette par animal, recréée si le texte change ;
  - ancienne sauvegarde (espèce sans variante listée) : la base compte comme possédée, comme pour l'enclos du zoo ;
  - pour retirer l'étiquette au moment de la capture, le serveur ajoute `VariantId` au message `Captured` (une ligne, aucune locale en plus).
- **(b) Enclos** : une étiquette rouge « NOUVEAU » (`WRPenNew`, BillboardGui locale) apparaît au-dessus de chaque animal dont la variante est possédée mais pas encore vue. Elle disparaît au clic sur l'enclos.
- **(c) Écran d'habitat et album** :
  - badge NOUVEAU sur les variantes pas encore vues ;
  - dans l'album : pastille sur la vignette et sur la pastille de variante de la fiche ;
  - ouvrir l'écran d'habitat ou la fiche d'album rend ces variantes « vues ».
- **(d)** :
  - aucune variante non possédée n'est jamais citée ;
  - l'enclos « ??? » ne montre rien de l'espèce ;
  - correction en plus dans l'album : une espèce non capturée ne montre plus la pastille de rareté de ses variantes, seulement la silhouette « ? ».
- **État « vu »** (`VariantSeen`, pur) : il est gardé **en mémoire de session**. La sauvegarde est impossible sans changer le profil :
  - `Tutorial.Flags` ne contient que 8 drapeaux booléens d'une liste blanche serveur, de 32 caractères au plus ;
  - un champ ou un DataStore en plus aurait été nécessaire.
- **Référence** : tout ce qui est possédé à la première vue Progress de la session compte comme vu, donc jamais de faux NOUVEAU au chargement. Une variante capturée ensuite reste NOUVEAU jusqu'à l'ouverture de son enclos, de son habitat ou de sa fiche.
- Limite connue : une variante capturée puis jamais regardée avant de quitter le jeu n'est plus marquée NOUVEAU à la session suivante.

## Fichiers
- Nouveaux :
  - `ReplicatedStorage/WildRush/PenPickRules.lua` (pur) ;
  - `ReplicatedStorage/WildRush/VariantSeen.lua` (pur, état de session partagé) ;
  - `StarterPlayerScripts/PenSelect.lua` (client, dépendances injectées).
- Modifiés :
  - `ZooUI.lua` : `OpenPen`, `RenderPenCard`, prochaine amélioration, variantes avec NOUVEAU ;
  - `ZooUIModel.lua` : `nextPerkText`, `variantChips` ;
  - `NewBadgeRules.lua` : `variantSet`, `addVariant`, `textFor` ;
  - `NewBadge.lua` : variantes, référence VariantSeen ;
  - `AlbumModel.lua` : `variantRows(entry, fresh)`, rareté masquée pour une espèce non capturée ;
  - `AlbumUI.lua` : badges NOUVEAU ;
  - `WildRushClient.client.lua` : bloc `hubState.pens`, contexte PadNav `pens`, deux appels NewBadge élargis. Aucune nouvelle locale racine ;
  - `WildRushServer.server.lua` : `VariantId` dans `Captured`.
- Non touchés : HudLayout, HubMenu, CalendarUI, HubGuide/HubGuideUI, Retention, WildMotion, Flight, Capture, TameRing, Track, Scenery, LightingProfiles, ProgressionTables, BoatFactory.

## Tests
- `tests/enclosclic.luau` (nouveau, 97 vérifications) couvre :
  - gestes : toucher, glisser, appui long ;
  - interface touchée : rien n'est transmis et aucun rayon n'est lancé ; entrée déjà traitée ignorée ;
  - enclos capturé, verrouillé (ni nom ni variante) et libre ;
  - cycle manette (L1, R1, R2, stick à un cran) ;
  - surbrillance unique ;
  - VariantSeen : référence, nouveauté, consommation ;
  - « NOUVELLE VARIANTE » en course, et aucune étiquette pour une variante possédée, l'ancienne sauvegarde ou la monture ;
  - pastilles d'habitat et album sans révélation ;
  - PenSelect sur de vrais Instances Lune avec un rayon factice : pièces invisibles hors du bateau, NOUVEAU dans l'enclos puis disparition au clic, un seul Highlight, survol, clic souris, toucher verrouillé ou libre, manette avec A et B, inactivité, hub masqué, retrait en course ;
  - branchements dans les sources.
- `tests/runtime.luau` : ajout de `PenSelect` à la liste des modules du client complet (nécessaire pour le charger) et d'un scénario « enclos-clic », 11 vérifications sur faux Instances :
  - OpenPen sans demande réseau ;
  - prochaine amélioration, AMÉLIORER et Avantages ;
  - NOUVEAU sur la seule nouvelle variante, aucune variante non possédée ;
  - AMÉLIORER envoie l'intention `upgrade` ;
  - fermeture propre ;
  - carte « ??? » et parcelle libre, OK, changement d'onglet ;
  - sans vue reçue : une seule demande `view`.
- `tests/retours2animaux.luau` : les deux recherches textuelles des appels `setOwned(data.Discovered)` / `markOwned(data.Animal)` deviennent `setOwned(data.Discovered, data.Variants)` / `markOwned(data.Animal, data.VariantId)`. La vérification est la même, avec l'argument en plus exigé : elle n'est pas affaiblie.
- Les autres tests (zoovariantes, hubzoo, artwiring, album, menus, padnav, clientlocals…) passent sans modification.

## À vérifier dans Studio
- Le rayon réel sur les pièces de selection sous la caméra : clic au PC, toucher sur téléphone.
- La position du bouton manette « A : voir l'enclos » (`WorldToViewportPoint` dans un ScreenGui `IgnoreGuiInset`) et sa sélection native par PadNav.
- Le rendu du Highlight léger, et sa cohabitation avec la limite de 31 surbrillances (`HighlightBudget`).
- La lisibilité des étiquettes NOUVEAU au-dessus des noms de variantes (`HerdLabel`), à la distance de la caméra du zoo.
- RenderDiag (diagnostic du hub) peut voir une pièce de sélection comme premier « obstacle » de son rayon caméra → cavalier. C'est cosmétique : diagnostic seulement.
