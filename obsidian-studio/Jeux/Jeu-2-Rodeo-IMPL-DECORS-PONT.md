# Jeu 2 Rodéo : décors gagnés visibles sur le pont du bateau

Branche `decors-pont` (base 2bd98c4). Demande : rendre **visibles sur le pont du hub** les décors que le joueur possède (inventaire du zoo, notamment ceux du calendrier de retour), qui restaient invisibles car la construction du zoo est masquée.

Rien n'a été vu dans Studio. Tout est vérifié par les tests Lune (`tests/decorspont.luau`, 619 vérifications).

## Ce que voit le joueur
- Chaque décoration **possédée** apparaît sur le pont, à une place réservée, sous la forme d'un modèle Blender déjà approuvé. À défaut, une forme procédurale simple la remplace.
- Une décoration **non possédée** n'apparaît jamais. Gagner un décor au calendrier le fait apparaître sur le pont tout de suite, sans reconstruire le bateau.
- Au plus **10 décors** sont visibles en même temps (`ZooDeck.DeckDecorMax`). Le budget est de **40 pièces** (`ZooDeck.DeckDecorBudget`).

## Places réservées (`ZooDeck.deckDecorSlots(rows)`)
Les coordonnées sont dans le repère de la coque (y = dessus du pont).
- **4 grandes places** (demi-emprise 3 × 3) sur les épaules de la proue, à x = ±11 et ±17,6, z = −12,6. Elles se trouvent :
  - entre la clôture arrière de la rangée 1 (z = −7,5) et la proue ;
  - hors de l'axe du canon (|x| ≥ 8) ;
  - loin du plateau du canon (r = 6,05), des boulets, du rouleau de corde et des lanternes de proue (±21,5) ;
  - à l'intérieur des rambardes de la proue procédurale (±21,3) et du contour de la coque V6.
- **Petites places** (demi-emprise 1 × 2,5) dans les allées de bord (x = ±26, entre les poteaux d'enclos et la rambarde) :
  - une le long de chaque rangée, au centre de la rangée, jamais au croisement d'une allée transversale ;
  - une de chaque côté dans l'allée avant (demi-emprise 1 × 1,5).
- **Jamais à la poupe** : la maison, les caisses, les tonneaux, le foin, les visiteurs, le mât et ses haubans, l'étal et la tour de guet restent dégagés. Jamais sur l'axe central.
- Toutes les places font face à la caméra (lacet π). Les clôtures et le banc de foin sont tournés d'un quart de tour, dans le sens de l'allée.

## Correspondance décoration → modèle (`DeckDecor.Map`)

| Décorations | Modèle approuvé | Place |
|---|---|---|
| Clôtures bois, vitre, bambou, dorée, cristal, glace | Props.fence (tournée) | petite |
| Clôture en pierre | Props.fence_corner | grande |
| Acacia / Palmier / Sapin givré / Arbre d'allée | Decor.acacia_a / palm / pine_snow / cherry | grande |
| Gros rocher | Decor.rock_a | grande |
| Abri, Toilettes | Buildings.shelter | grande |
| Boutique de snacks, Studio photo | Buildings.market_stall | grande |
| Boutique de souvenirs | Buildings.saloon (saloon V6 miniature, 12 pièces) | grande |
| Arche de glace | Buildings.ruin_arch | grande |
| Entrée dorée, Arche du grand rodéo (jour 30) | Props.finish_arch | grande |
| Sol de sable / herbeux / carrelé | Tiles.sand / grass / ice | grande |
| Orchidées géantes | Decor.bush | grande |
| Parterre de fleurs | Decor.bush (petit) | petite |
| Panneaux (nom, bois, doré, zoo) | Props.sign | petite |
| Lampadaires (simple, doré, cristal), Lanterne des neiges | Props.lantern | petite |
| Banc | Props.haybales (banc de foin, tourné) | petite |
| Poubelle | Props.barrel | petite |
| Allée pavée | Decor.pebbles | petite |
| Totem du premier rodéo | Props.flag | petite |
| Point d'eau, Fontaine, Statue de dragon, Arbre de cristal, Sol doré | aucun modèle adapté : forme procédurale (2 à 3 pièces) | grande |

- **Ignorées** : l'allée simple et l'entrée de base (illimitées, ce ne sont pas des gains), ainsi que tout id inconnu.
- **Repli procédural** (`DeckDecor.fallback`) : il est utilisé quand un modèle manque, ne charge pas ou déborde de sa place (boîte englobante réelle mesurée après la pose, marge 0,25). Il reste dans l'emprise du décor et n'a jamais plus de pièces que le modèle.
- Tout est décor : ni collision, ni requête, ni contact (`AssetLoader.asDecor`).

## Sélection (`DeckDecor.plan(state, rows)`, pur et déterministe)
- **Possédé** : inventaire + décor des habitats + objets posés (même total que la fusion de `ZooSave`). Les quantités nulles, négatives ou NaN sont ignorées.
- **Priorité** :
  1. la rareté : exclusif (4) > Robux (3) > prix ≥ 500 (2) > prix ≥ 150 (1) > le reste ;
  2. l'acquisition la plus récente : dernier jour du cycle de calendrier **en cours** où le décor a été réclamé ou acheté, et jour 30 pour l'Arche. La sauvegarde n'a pas de date d'acquisition, et aucun champ n'a été ajouté. Un décor gagné en boutique, dans un pack ou lors d'un cycle précédent compte comme « inconnu » ;
  3. l'ordre du catalogue.
- **Place** : chaque décor a une place d'origine fixe (hachage de son id parmi les places de sa taille). Si un décor plus prioritaire l'occupe déjà, il prend la suivante libre. Un décor trop grand pour une place n'y va jamais.
- **Bornes** : au plus `DeckDecorMax` décors. Chaque décor coûte le maximum entre les pièces du modèle et celles du repli, et la somme reste ≤ `DeckDecorBudget`. Le budget est revérifié à la pose, sur les pièces réelles.

## Mise à jour et réseau
- `BoatFactory.build(origin, tier, entries, zoo)` : le 4e argument est l'état du zoo (`ZooService.get`, lecture seule, côté serveur). Il crée le modèle `DeckDecor`.
- `BoatFactory.syncDeckDecor(model, zoo)` : mise à jour **incrémentale**.
  - Rien ne se passe si la signature du plan (ids@places) n'a pas changé.
  - Sinon, le nouveau `DeckDecor` remplace l'ancien, qui est détruit. Il n'y a jamais deux modèles ni de doublon.
  - Un jeton de génération écarte une mise à jour plus ancienne qui se terminerait après une plus récente.
  - `PartCount` est ajusté.
- Serveur :
  - toute action réussie du zoo hors construction (`returnClaim`, `calendarClaim`, `buy`…) appelle `markHubDirty(player, true)`, qui fait la mise à jour sur place, ou une nouvelle passe si le bateau est en construction ;
  - `refreshHub` resynchronise à chaque entrée au hub, ce qui couvre les achats et les packs livrés hors du zoo.
  - Aucune locale racine en plus, aucune remote, aucun champ de profil ou de DataStore.
  - Le seul coût réseau est la réplication des ≤ 40 pièces de décor, comme le reste du bateau.
- **Données pour l'interface**, en attributs du modèle du bateau (aucun module d'interface touché) :
  - `DeckDecorIds` : ids visibles, séparés par des virgules, dans l'ordre de priorité ;
  - `DeckDecorCount`, `DeckDecorParts`, `DeckDecorBudget`.
  - Le panneau du calendrier peut lire `DeckDecorIds` pour dire « visible sur le pont ».

## Budgets
- `ZooDeck.partBudget(24)` = 133 (bateau) + 45 (ciel) + 8 (canon) + 22 (décor de poupe) + 32 (arrière-plan) + **40 (décors gagnés)** + 24 × **38** (parcelles) = **1 192** ≤ 1 200.
- **Écart par rapport à la consigne** : PropsBudget (22) et BackdropBudget (32) restent **inchangés**, car ils valent exactement les manifestes. Les baisser aurait retiré la tour de guet sur tuile herbe (Jungle, Antique) ou le moulin de la savane. Les 40 pièces viennent de **PenBudget 40 → 38**, qui garde une marge :
  - l'enclos procédural le plus riche fait 37 pièces (niveau 9) ;
  - le diorama le plus lourd fait 30 pièces + 2 pour le panneau.
  - Les tests qui l'utilisent deviennent plus stricts, pas plus lâches.
- Pire cas réel, avec les modèles Blender (ciel 63, canon 12), 24 enclos procéduraux de 37 pièces et 40 de décors : 129 + 63 + 12 + 22 + 32 + 888 + 40 = 1 186.

## Fichiers
- Nouveaux :
  - `ReplicatedStorage/WildRush/DeckDecor.lua` : plan pur, correspondance, sélection, repli ;
  - `tests/decorspont.luau`.
- Modifiés :
  - `ZooDeck.lua` : `deckDecorSlots`, `DeckDecorBudget`, `DeckDecorMax`, `PenBudget` 38, `partBudget` ;
  - `BoatFactory.lua` : `makeDeckDecor`, `deckDecorModel`, `syncDeckDecor`, attributs, `DeckDecor` compté dans la scène ;
  - `WildRushServer.server.lua` : état du zoo passé au bateau, `markHubDirty(player, decorOnly)`, synchronisation dans `refreshHub`.
- Non touchés : CalendarUI, HubMenu, HudLayout, ZooUI, SpawnProgression, Progress, WildRushClient (travail parallèle), Assets.lua (lecture seule), scripts Blender.

## Tests
`tests/decorspont.luau` vérifie :
- la correspondance : ids approuvés et pièces conformes au manifeste, emprise réelle ≤ emprise déclarée ≤ place, repli ≤ pièces du modèle et dans son emprise, catalogue couvert ;
- les places, de 2 à 8 rangées : aucun chevauchement (entre elles ni avec les enclos, la maison, les caisses, les visiteurs, le décor de poupe, le canon, les boulets, la corde ou les lanternes), sur le pont (coque V6 et proue procédurale), hors circulation, rien à la poupe ;
- la sélection : ids inconnus, illimités et quantités hostiles ignorés, décors des habitats et de la grille comptés, plafond N (atteint avec des petits décors), budget, rareté puis récence, déterminisme, place fixe ;
- le faux serveur :
  - aucun décor sans possession ;
  - décors posés sans collision dans leur place ;
  - reconstruction idempotente, synchronisation sans changement qui ne fait rien, décor gagné ajouté de façon incrémentale (un seul `DeckDecor`, ancien détruit, `PartCount` ajusté) ;
  - repli quand un modèle manque ou quand rien ne charge ;
  - modèle trop large refusé ;
  - 24 parcelles pleines + tous les décors (modèles ou replis) : scène ≤ budget ;
- les sources.

Tests existants : aucun seuil relâché. `PenBudget` 38 rend plus stricts `zoodeck` (enclos le plus riche ≤ 38), `art_decor` (diorama ≤ 36) et `artwiring` (diorama + panneau ≤ 38).

## Risques / à vérifier dans Studio
- **Pivot des modèles approuvés** : la vérification d'emprise suppose un pivot centre-bas après le garde-fou, comme pour le décor de poupe. Un pivot décalé ferait refuser le modèle au profit du repli procédural : c'est sûr, mais moins joli.
- Lisibilité à la distance de la caméra du zoo : les petites places des allées de bord, les lanternes de 3,2 studs et les clôtures de 1,7 studs pourraient être peu visibles. Les grandes places de la proue pourraient être partiellement cachées par les arbres des enclos de la rangée 1.
- Plusieurs clôtures ou lanternes possédées donnent le même modèle répété : aucune teinte n'est appliquée aux modèles approuvés.
- La récence n'existe que pour le cycle de calendrier en cours (pas de date dans la sauvegarde).
- La synchronisation part de l'événement `ZooAction` (le serveur peut céder pendant le chargement d'un modèle). Le jeton de génération empêche tout doublon, sans effet sur le reste du bateau.
