# Jeu 2 Rodéo : Calendrier de retour

Branche `calendrier` (base 0d383e9). Demande : « un mini calendrier avec des pièces ou des skins de bâtiments pour faire revenir les joueurs ». Décision : oui, en version simple, construite sur le calendrier de 30 jours qui existait déjà côté serveur (`ZooCalendar`, champ `calendar` de la sauvegarde du zoo). Son onglet dans le zoo restait masqué (`ZOO_TABS_ADVANCED = false`). Ce drapeau **n'est pas allumé** : construction, boutique et calendrier du zoo restent masqués. Le calendrier a maintenant son propre panneau et sa propre tuile sur le bateau.

Rien n'a été vu dans Studio. Tout est vérifié par les tests Lune.

## Ce que voit le joueur
- **Tuile « Calendrier »** : 6e tuile de la colonne du bateau (`HudLayout.HubButtons`), icône dessinée (feuille, bandeau rouge, case dorée). Elle a une **pastille rouge** quand un jour est à réclamer. Le serveur compte ces jours (`Progress.view().Calendar.Ready`, `MenuModel.hubBadges`).
  - Le tracker du bateau affiche « Ton cadeau du jour t'attend ! » (après zoo, missions et caisses).
  - Sur PC paysage, les tuiles rétrécissent un peu (jamais sous 60 px) pour que la colonne reste sur une seule ligne verticale. Sur téléphone, 2 colonnes de 3.
- **Panneau** (`CalendarUI`) posé par `HudLayout.panel` : zone sûre, une barre de titre, une croix d'au moins 48 px, style C2, ZStack. On y trouve :
  - un bandeau d'infos : la série, le prochain bonus, « Jour suivant dans 5 h 12 » et l'heure du serveur en UTC ;
  - une **grille des 30 jours** : 7 colonnes (une semaine par ligne) si la place le permet, sinon 6 ou 5. Elle défile si besoin et se place automatiquement sur aujourd'hui ;
  - un gros bouton « RÉCLAMER LE JOUR n : +40 pièces + Acacia ».
- **Les cases** :
  - aujourd'hui : bord doré épais, libellé « Auj. » ;
  - jours à réclamer : vert ;
  - jours déjà pris : gris avec une coche ;
  - jours futurs : sombres avec un cadenas ;
  - petite icône « pot de peinture » quand un décor est offert.
  - Les images UIImages servent si elles existent (pot_peinture, coche, cadenas, croix). Sinon, la case est dessinée.
- **Réclamer** : toucher une case la sélectionne, et un second toucher la réclame. On peut aussi utiliser le gros bouton.
  - Le message « +40 pièces (bonus de série !) » s'affiche en notification.
  - Les jours passés du cycle restent réclamables jusqu'à la fin du cycle (règle existante).
- **Tutoriel des menus** : nouvelle carte « Calendrier » : « Un cadeau gratuit chaque jour. Reviens souvent : ta série donne des bonus. » L'accueil passe de 7 à 8 cartes.

## Récompenses jour par jour (pièces de BASE × multiplicateur d'île du serveur)
Multiplicateur : Savane 1, Jungle 1,4, Montagne 1,9, Neige 2,5, Antique 3,2 (`MissionCycle.mult`, comme avant).

| Jour | Pièces | Décor offert | Bonus |
|---|---|---|---|
| 1 | 40 | Clôture en bois | |
| 2 | 40 | — | |
| 3 | 40 | — | |
| 4 | 40 | Acacia | |
| 5 | 40 | — | |
| 6 | 40 | — (Sol doré : offre Robux masquée) | |
| 7 | 120 | Sapin givré | |
| 8 | 40 | — | |
| 9 | 40 | — | |
| 10 | 40 | Point d'eau | |
| 11 | 40 | — | |
| 12 | 40 | — | |
| 13 | 40 | Lampadaire | |
| 14 | 120 | — | |
| 15 | 40 | — | |
| 16 | 40 | — (Entrée dorée : offre Robux masquée) | |
| 17 | 40 | — | |
| 18 | 40 | — | |
| 19 | 40 | Fontaine | |
| 20 | 40 | — | |
| 21 | 120 | — | |
| 22 | 40 | Poubelle | |
| 23 | 40 | — | |
| 24 | 40 | — | |
| 25 | 40 | Gros rocher | |
| 26 | 40 | — | |
| 27 | 40 | — | |
| 28 | 120 | Lampadaire | |
| 29 | 40 | — | |
| 30 | 200 | — | Arche du grand rodéo (décor exclusif, livré une seule fois) |

Les décors sont les décorations existantes de `ZooData` (aucune nouvelle ressource 3D). Les jours sans décor offert donnent seulement leurs pièces. Le calendrier de retour ne propose **aucun achat**, ni en pièces ni en Robux. L'achat en pièces du zoo (`calendarBuy`) reste dans l'onglet masqué.

**Série de connexion** : elle compte les jours de calendrier consécutifs où le joueur a réclamé quelque chose.
- Bonus : **+30** au 3e jour et **+100** au 7e jour, puis chaque semaine (10e +30, 14e +100…), toujours multipliés par l'île.
- Un rattrapage de plusieurs jours compte pour un seul jour : aujourd'hui.
- Un jour manqué fait repartir la série à 1. Rien de ce qui a été gagné n'est retiré, et la meilleure série est gardée.
- La série continue d'un cycle de 30 jours au suivant.

## Chiffres et plafonds (tests/calendrier.luau)
- Total d'un cycle : 1 680 pièces de base pour les jours. Avec la série, la borne haute est de 2 330 (5 bonus de chaque sorte sur 30 jours consécutifs). Plafond `ReturnCalendar.MAX_CYCLE_BASE` = 2 400.
- Une réclamation vaut au plus 220 (jour 7 + bonus 7 jours). Plafond `MAX_CLAIM_BASE` = 300, sous le garde-fou d'une course (2 000).
- Un jour normal (40) vaut moins qu'une course Savane de débutant (146, `tools/economy_sim.py`).
- Zones : un cycle complet au multiplicateur de l'île reste ≤ 60 % du prix de la zone suivante. Exemples :
  - Savane : 2 330 contre 4 000 pour la Jungle ;
  - Jungle : 3 262 contre 10 000 ;
  - Neige : 5 825 contre 24 000.
  - Les zones demandent aussi leurs 5 niveaux d'île. Le calendrier ne contourne donc jamais la progression.
- Simulation de 120 jours réclamés chaque jour : la pire fenêtre de 30 jours reste sous la borne.
- **Baisse des montants existants** : les montants du calendrier caché passent de 100 / 200 / 250 / 300 / 600 / 1 500 (6 500 par cycle, jusqu'à 20 800 en Antique) à 40 / 120 / 200. Garder les anciens montants aurait permis à un client modifié d'appeler `calendarReward` et d'encaisser 6 500 pièces de base par mois.

## Règles fermes appliquées
- **Aucune offre Robux** : `ZooData.CalendarRobuxSale = false`. Une entrée dont le décor est vendu en Robux a `Sale = false`, aucune `ProductKey`, et `Free = false`.
  - La vue l'expose avec `Robux = false, Locked = true`. Ce jour-là ne donne que ses pièces, jamais le Sol doré ou l'Entrée dorée.
  - Dans l'onglet masqué du zoo, le bouton affiche « BIENTÔT » au lieu de « PAYANT R$ ».
  - Aucun produit n'a été créé, aucun prix modifié, `CalendarUI` n'appelle jamais MarketplaceService.
  - Pour rouvrir les offres Robux plus tard : passer `CalendarRobuxSale` à true, seulement après « publie en live ».
- **Déterministe** : aucun tirage, ni dans `ReturnCalendar` ni dans le panneau.
- **Serveur seul juge** : le client envoie seulement `{ action = "returnClaim", day = n }` sur la remote `ZooAction`, qui existe déjà et est déjà validée et limitée en cadence. Le serveur procède ainsi :
  - il ignore tout montant envoyé par le client ;
  - il utilise sa propre horloge et son propre multiplicateur ;
  - il refuse une seconde réclamation (`already_claimed`) ;
  - il ajoute une cadence propre au calendrier : 0,5 s entre deux réclamations, et une seule à la fois pendant une écriture (`busy`) ;
  - il applique le verrou de session : `returnClaim` est dans `CREDIT_ACTIONS`, donc refusé tant que `DataService.canCredit` est faux ;
  - il écrit le zoo **avant** de créditer les pièces. Si l'écriture échoue, `ReturnCalendar.undo` annule exactement la réclamation (jour, décor, Arche, série).
- **Anti-recul d'horloge** : `calendar.lastAt` garde l'heure serveur de la dernière réclamation.
  - Si l'horloge est en arrière de cette heure, la réclamation est refusée (`clock_back`). Cela vaut pour `returnClaim` comme pour les anciennes actions `calendarClaim` et `calendarReward`.
  - Le panneau affiche alors « HORLOGE DU SERVEUR EN RETARD ».
  - Au chargement, un `lastAt` en avance est borné à maintenant + 1 jour.
- **Sauvegardes anciennes** : le champ `calendar` existant gagne `streak`, `lastDay`, `lastAt` et `best`. Une sauvegarde sans ces champs se charge avec 0.
  - Les valeurs hostiles sont assainies.
  - Lors d'une fusion, la série de la réclamation la plus récente l'emporte. `best` prend le maximum des deux. Les jours sont réunis comme avant.
  - Aucun nouveau DataStore.

## Fichiers
- Nouveaux :
  - `ReplicatedStorage/WildRush/ReturnCalendar.lua` : logique pure, vue, mise en page, textes ;
  - `StarterPlayerScripts/CalendarUI.lua` : panneau ;
  - `tests/calendrier.luau` : 156 vérifications.
- Modifiés :
  - `ZooData` : montants, `CalendarRobuxSale` ;
  - `ZooCalendar` : vue sans offre Robux ;
  - `ZooState` : champs de série ;
  - `ZooSave` : chargement et fusion ;
  - `ZooActions` : `returnClaim`, garde d'horloge, `view().Return` ;
  - `ZooUIModel` : « BIENTÔT » ;
  - `ZooService` : cadence, annulation, `calendarBadge` ;
  - `Progress` : `Calendar` dans la vue ;
  - `MenuModel` : pastille ;
  - `HubGuide` : carte et tracker ;
  - `HudLayout` : 6e tuile, colonne PC ;
  - `HubMenu` : couleur de la tuile ;
  - `UiKit` : icône ;
  - `WildRushClient` : branchements, avec 1 locale racine en plus.
- Non touchés : Controls, PadNav, DeviceProfile et les textes d'aide (travail parallèle sur l'adaptation par appareil). Le serveur principal n'est pas modifié (aucune locale racine en plus).

## Tests adaptés (expliqués dans les fichiers)
- `zoocalendar.luau` :
  - les montants attendus suivent les nouvelles valeurs (40, 120, 200 ; 56 = 40 × 1,4 ; 640 = 200 × 3,2 ; borne 400 = 40 × 10) ;
  - « offres Robux clairement indiquées » devient « offre Robux masquée » ;
  - deux appels de la vérification « jour à venir / hors bornes » utilisaient une heure **antérieure** à la dernière réclamation. Ils sont refusés désormais pour `clock_back`. Les heures sont décalées après la dernière réclamation, et la règle testée reste identique.
- `zoobonus.luau` : jour 30 = 200 pièces (et non plus 1 500), décor inchangé.
- `zoouimodel.luau` et `runtime.luau` : « PAYANT R$ » devient « BIENTÔT ». C'est plus strict, car on vérifie aussi l'absence de « PAYANT R$ ».
- `runtime.luau` : la récompense du jour 1 est attendue entre 40 et 128 (avant : entre 100 et 320). Le module `CalendarUI` est ajouté à la liste des modules du faux client. Nouveau bloc « calendrier ui » de 9 vérifications : tuile, pastille, panneau, 30 cases, demande `{action, day}` seule, double clic, aucune mention R$, croix.
- `hublisible.luau` : « 5 boutons-icônes » devient « 6 boutons-icônes », avec les mêmes exigences de taille et de colonne.
- `interface.luau` : l'accueil des menus passe de 7 à 8 cartes, la 7e est « Calendrier », et c'est la 8e qui dit « Compris ! ».
- Aucun autre seuil n'est relâché.

## Reste à faire hors Studio / dans Studio
- Les décors gagnés vont dans l'inventaire du zoo. Ils ne sont **visibles** que dans la construction du zoo, qui est masquée. Le panneau les nomme, mais le joueur ne peut pas encore les poser. Si l'on veut des « skins de bâtiments » visibles sur le bateau, il faudra brancher l'un des décors du pont déjà approuvés (`ZooDeck.deckProps`) sur un drapeau de l'inventaire : petit lot séparé, dans BoatFactory.
- Studio :
  - lisibilité de la grille sur téléphone (7, 6 ou 5 colonnes) ;
  - icône dessinée de la tuile (aucune image Blender « calendrier » approuvée ; on pourrait en rendre une) ;
  - défilement automatique sur aujourd'hui ;
  - message de notification après une réclamation ;
  - colonne PC à 6 tuiles (1366×768 : tuiles de 70 px).
- Vérifier la pastille rouge au retour de course : la vue Progress est poussée par le serveur.
- Offres Robux du calendrier : laissées fermées jusqu'à « publie en live ».
