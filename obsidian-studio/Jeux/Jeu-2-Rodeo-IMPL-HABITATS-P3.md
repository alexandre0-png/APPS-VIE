# Rodéo : habitats P3 (jeton gratuit, décor de fin d'île, stades d'enclos)

Branche `habitats-p3` (base `9efaded`). Plan P3 de `Jeu-2-Rodeo-RECHERCHE-HABITATS-NIVEAUX.md` : comme dans le jeu d'origine, l'enclos change à chaque palier d'habitat, et les passages de niveau donnent des récompenses gratuites. **Rien n'a été vu dans Studio** : tout est vérifié par les tests Lune.

Règles tenues :
- aucun produit ni prix Robux ;
- aucun contenu payant aléatoire, aucun tirage ;
- les anciennes sauvegardes se chargent ;
- aucune nouvelle locale racine (client ni serveur) ;
- aucune table existante redéclarée.

## 1. Jeton d'amélioration gratuit (niveaux 2 et 4 de chaque île)

- **Attribution** : `LevelRewards.reward` porte maintenant `Token = true` aux niveaux 2 et 4. Les pièces et les caisses ne changent pas.
  - `LevelRewards.zooGrants(data)` liste les jetons et décors dus, d'après les drapeaux `LevelClaimed`. Les niveaux migrés comptent aussi (rattrapage).
  - `ZooService.syncLevelRewards` livre ces récompenses dans le zoo. Il est appelé par `Progress.checkLevels`, donc après chaque événement et à la connexion.
  - La livraison est idempotente : une clé `"Ile@niveau"` par jeton.
  - Rien n'est livré pendant un gel du verrou de session (`canCredit`).
- **Utilisation** : action `useToken` sur la remote `ZooAction` existante, sans nouvelle remote. Le client n'envoie que l'espèce.
  - `ZooState.useToken` vérifie trois choses :
    - l'espèce est connue et son habitat est débloqué ;
    - un jeton de **la même île** est disponible ;
    - l'habitat est **sous le niveau 4**.
  - Effet : +1 niveau, 0 pièce. Le jeton ne sert jamais pour passer au niveau 5 ou au-delà.
  - Côté serveur (`ZooService.handle`) :
    - `useToken` fait partie de `CREDIT_ACTIONS` : refus `credits_paused` pendant un gel ;
    - cadence propre d'1 s, et une seule utilisation à la fois (`Collecting`) : sinon `busy` ;
    - la sauvegarde du zoo est **écrite avant** la confirmation. Si l'écriture échoue, `ZooState.undoToken` annule exactement : le jeton est rendu et le niveau d'avant est remis.
  - Ensuite (`WildRushServer`, même branche que `upgrade`) : mission « Améliorer un habitat », `Progress.checkLevels` (un objectif d'habitat rempli valide l'île tout de suite) et mise à jour des enclos sur place.
- **État** : dans `ZooState` et `ZooSave`.
  - `tokenGrants[clé]` et `tokenUsed[clé]` : deux ensembles qui ne font que grandir.
  - `UpgradeTokens` : champ plat, nombre de jetons disponibles, **toujours recalculé** (livrés − utilisés).
  - **Écart avec la consigne (« fusion : max »)** :
    - un simple compteur fusionné par maximum rendrait un jeton déjà dépensé (sauvegarde stockée à 1, session à 0) ;
    - la fusion `ZooSave.merge` fait donc l'**union** des deux ensembles. C'est le maximum, élément par élément, et c'est monotone ;
    - le zoo vit dans son propre store (`ZooSave.merge`) : `SaveMerge` (profil) n'est pas touché.
  - Ancienne sauvegarde : 0 jeton.
  - Compteur ou clés modifiés à la main : recalculé, clés invalides retirées.
- **Interface** (`ZooUI`, style MenuKit, ajouts minimaux) :
  - bandeau `TokenBand` (icône billet, « 2 jetons d'amélioration (jusqu'au niveau 4) ») en tête des onglets Zoo et Habitats, seulement s'il y a des jetons ;
  - bouton bleu « Utiliser un jeton (niveau n+1) » sur l'écran Habitat, seulement si le serveur marque l'habitat `TokenOk` ;
  - textes ajoutés : `ZooUIModel.tokenBand`, `habitatDetail.TokenOk / TokenText`, message de réussite, refus `no_token` / `token_max_level` (`ErrorText`).
  - **Écart** : la ligne de titre du panneau (titre + solde + croix) est déjà pleine à 360 px. Le compteur est donc un bandeau en haut du contenu plutôt que dans la barre de titre.

## 2. Décor exclusif de fin d'île (niveau 5)

- Il y a 5 nouveaux décors exclusifs dans `ZooData` (prix 0, attractivité 0, jamais vendus). Chacun est livré par une clé `ZooData.BonusDecor["IslandDone_<île>"]`, via le drapeau plat existant `bonusGrants`. Ce drapeau est fusionné par union : jamais deux exemplaires.

| Île | Décor | Modèle approuvé sur le pont (DeckDecor) |
|---|---|---|
| Savane | Baobab du roi de la Savane | Decor.baobab (grande place) |
| Jungle | Pyramide de la Jungle | Buildings.pyramid (grande) |
| Montagnes glacées | Moulin des cimes glacées | Buildings.windmill miniature (petite place) |
| Terrains polaires | Phare polaire | Buildings.lighthouse miniature (petite) |
| Antique | Temple antique | Buildings.temple (grande) |

- Les 7 exclusifs (ces 5, le Totem et l'Arche) tiennent ensemble sur le pont : 4 grandes places et des petites, dans `DeckDecorBudget` (test). Les deux miniatures évitent qu'un décor gagné soit caché faute de grande place.
- **Ancien profil** : un joueur qui avait déjà validé le niveau 5 reçoit le décor (et ses jetons des niveaux 2 et 4) à la connexion suivante, une seule fois. C'est testé sur le faux serveur, avec déconnexion et reconnexions.
- Le pont se met à jour à l'entrée au hub (`refreshHub` → `syncDeckDecor`, déjà en place).

## 3. Stades visuels d'enclos (niveaux 1, 4, 7, 9)

`ZooDeck.penStage` : stade 1 (niveaux 1-3), 2 (4-6), 3 (7-8), 4 (9). Un stade **remplace** le précédent, pour tenir dans le budget. L'apparence du diorama change déjà aux niveaux 4 et 7.

| Stade | Ajout | Modèles (repli procédural) |
|---|---|---|
| 1 | rien | – |
| 2 | petite pancarte + 2 touffes d'herbe | Props.sign, Decor.grass_tuft (7 pièces) |
| 3 | jeune sapin + rocher | Decor.pine, Decor.rock_b (5) |
| 4 | lanterne + fleurs | Props.lantern + fleurs procédurales (6) |

- **Place** : bande arrière de l'enclos, côté proue, derrière l'animal vu de la caméra, adossée à la clôture.
  - Diorama : la position se calcule avec l'échelle réelle (±3 %), sur le sol du diorama.
  - Enclos procédural : entre l'abri et l'arbre.
  - Ces positions restent hors du centre libre (rayon 2,6 m) et dans la clôture.
- **Zone des animaux** : dès le stade 2, `ZooDeck.penArtRegion` retire une bande de 0,7 stud à la zone du troupeau d'un diorama. Pour l'enclos procédural, `wanderRect` l'exclut déjà depuis le niveau 4.
  - **Priorité aux animaux** : si cette bande faisait perdre un animal (très grande espèce avec 3 variantes ou plus), l'enclos garde toute sa surface (attribut `StageBandShared`). Le décor reste adossé à la clôture.
- **Budgets** : `PenBudget` reste à 38 et `partBudget(24)` à 1 192 (≤ 1 200). Aucun budget n'a été déplacé.
  - Diorama le plus lourd de chaque apparence (20, 26, 30) + panneau (2) + stade : 22 / 35 / 37 / 38.
  - Enclos procédural : `penPlan(entry, true)` retire le foin, le rocher, le buisson (niveau 7) et le fanion (niveau 9), que les stades remplacent. Pire cas : 38.
  - `penPlan(entry)` sans argument est inchangé (tests existants).
- **Mise à jour incrémentale** :
  - `BoatFactory.syncPenLevels(bateau, Progress.hubLayout)`, appelée par `markHubDirty(player, "levels")` après une amélioration ou un jeton ;
  - elle met à jour le panneau « Nv. n », l'attribut `Level` et le modèle `Stage` (un seul, l'ancien est détruit, `PartCount` ajusté) ;
  - si une reconstruction est nécessaire, elle ne modifie rien et le bateau est marqué à refaire, comme avant. C'est le cas quand l'apparence du diorama change (niveaux 4 et 7), quand le plan procédural change, ou quand les parcelles changent ;
  - en pratique : sur place aux niveaux 2, 3, 5, 6, 8 et 9 pour un diorama.

## Fichiers
- **Modifiés (dans le périmètre)** : `ZooState`, `ZooActions`, `LevelRewards`, `BoatFactory`, `ZooUI`.
- **Modifiés aussi** (ajouts courts) :
  - `ZooSave` (sérialisation, fusion) ;
  - `ZooData` (5 décors) ;
  - `DeckDecor` (5 correspondances) ;
  - `ZooDeck` (stades, `penPlan(entry, staged)`, `penArtRegion`) ;
  - `ZooUIModel` ;
  - `ErrorText` (2 refus) ;
  - `ZooService` (`useToken`, `syncLevelRewards`) ;
  - `Progress` (un appel et le texte du message de niveau) ;
  - `WildRushServer` (branche amélioration/jeton, mode `"levels"` de `markHubDirty`, sans nouvelle locale).
- **Non touchés** : HubZoo, ShopCatalog, SaveMerge, produits.

## Tests
- **Nouveau** `tests/habitatsp3.luau` (109 vérifications), dans cet ordre :
  - attribution aux niveaux 2 et 4, rattrapage des niveaux migrés ;
  - île du jeton, plafond au niveau 4 (même avec 10 jetons), une seule utilisation ;
  - annulation exacte, horloge invalide ;
  - vue et modèle ;
  - sauvegarde : ancienne, modifiée, fusion sans résurrection ;
  - décors : données, pont, livraison unique ;
  - **faux serveur réel** : livraison par `checkLevels`, gel du verrou, cadence (`busy`), écriture vérifiée dans le store, échec d'écriture suivi d'une annulation, refus au niveau 4, décor livré une fois, ancien profil rattrapé à la reconnexion ;
  - stades : modèles conformes au manifeste, repli, budgets, placement (3 échelles), cellules du troupeau ;
  - BoatFactory : pose, idempotence, synchronisations (sur place, refus, pas de fuite) ;
  - sources.
- **Adaptés** (aucun contrôle affaibli) :
  - `menusinterieur` : le zoo audité a 2 jetons de la Savane. Le bandeau et le bouton sont audités sur les 6 tailles (dont 360x640, 390x844, 844x390, 768x1024), avec des contrôles ajoutés : bandeau, bouton actif, intention `useToken` avec l'espèce seule ;
  - `hubzoo` : la recherche textuelle `ZooDeck.penPlan(entry)` devient `ZooDeck.penPlan(entry` (l'appel prend maintenant `, true`). Le même appel reste exigé.

## Risques / à vérifier dans Studio
- Les stades sont adossés à la clôture arrière du diorama : ils peuvent croiser le décor propre du diorama, dont la position exacte est inconnue. Ils peuvent aussi être peu visibles (touffes de 0,9 stud, sapin de 1,3 stud).
- La pancarte, la lanterne et les touffes ne sont pas teintées. La « lanterne dorée » n'est dorée que dans le repli.
- Le phare et le moulin miniatures sur les petites places du pont peuvent être peu lisibles.
- Pour un très grand animal avec 3 variantes ou plus, la bande du stade est partagée avec le troupeau (priorité aux animaux).
- La synchronisation incrémentale s'appuie sur les attributs des enclos (`Center`, `PenScale`, `Slot`). Si un attribut manque, le bateau est reconstruit, ce qui est sûr.
- Le jeton compte comme une amélioration pour la mission « Améliorer un habitat ».
