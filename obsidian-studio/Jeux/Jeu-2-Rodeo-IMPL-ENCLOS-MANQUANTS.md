# Jeu 2 Rodéo : enclos manquants (retour v116)

Retour (test v116, mode test Studio) : « Le jeu bloque à 3 enclos selon les espèces : j'en ai 4 et l'autruche n'apparaît pas. »
Branche `enclos-manquants` (base 408642f). Rien n'a été vu dans Studio : tout est vérifié par les tests Lune.

## Cause (deux défauts cumulés)

1. **`Hub.penEntries` ne parcourait que l'échantillon `Hub.Zones[].Species`** (4 espèces par zone : Savane = Buffle, Zèbre, Éléphant, Girafe), et seulement pour les zones achetées. L'Autruche n'est pas dans cet échantillon. Elle n'avait donc **jamais** d'enclos, à aucun niveau. La Hyène, le Lion, le Flamant, le Vautour, le Léopard et le Guépard non plus, ni la moitié des espèces des autres îles.
2. **`Progress.hubLayout` coupait la liste à `Levels.penSlots(niveau)`** en Savane : 3 / 5 / 7 / 9 / 11 enclos. Au niveau 1, un joueur qui avait 4 espèces n'en voyait que 3.

## Règle

- **Chaque espèce capturée a son enclos**, sans exception :
  - à tous les niveaux d'île ;
  - que sa zone soit achetée ou non (une sauvegarde ancienne avec un Gorille garde son enclos) ;
  - qu'elle figure ou non dans l'échantillon.

  Une espèce compte si elle a un habitat et existe dans le Dex. Un identifiant inconnu est ignoré.
- Les **enclos « ??? »** viennent en plus, au plus `max(0, places − espèces capturées)`. Les places valent `Levels.penSlots` en Savane, 24 ensuite. Ils ne concernent que les espèces des zones ouvertes qui peuvent apparaître maintenant (`discoverable`, v95 R6), dans l'ordre d'apparition en course. Un « ??? » ne prend jamais la place d'une espèce capturée.
- **L'ordre d'affichage est stable.** On trie par île (ordre des zones), puis par ordre d'apparition en course (`SpawnProgression` : niveau, puis distance), puis par ordre du Dex. Un « ??? » qui vient d'être capturé garde sa place. Les espèces en sommeil et les îles futures passent à la fin. `Hub.islandSpecies(île)` donne la liste de chaque île : Antique = Olympe + Grande Muraille.
- Les **parcelles libres** ne sont que le reliquat : fin de la dernière rangée, plus les rangées en trop de la coque d'étape.
- **Au-delà de 24 enclos** (jusqu'à 54 espèces capturables : 11 + 10 + 10 + 10 + 13), on passe à des **ponts successifs**, gérés par `Hub.deckPage` :
  - un pont montre 23 enclos plus une parcelle « PONT p/n · TOUCHE : SUITE », qui a l'aspect d'une parcelle libre avec un panneau bleu ;
  - la toucher (PenSelect, `Kind = "page"`) envoie `HubEnter(page suivante)`. Le serveur borne la page, puis reconstruit le bateau. Le cadrage est renvoyé par le chemin existant ;
  - un bateau n'a jamais plus de 24 parcelles et la coque reste à 3 étapes au plus. Le budget de pièces `partBudget(24)` = 1 200 ne change pas ;
  - le pont affiché vit dans la session (`hub.Page`), il n'est pas sauvegardé. Le pont 1 est affiché par défaut ;
  - jusqu'à 24 enclos, il n'y a qu'un seul pont, sans parcelle de navigation.
- Le panneau Zoo (ZooUI, liste des habitats) lisait déjà tous les habitats du zoo. Il n'a pas changé.

## Chiffres

| Profil | Avant | Après |
|---|---|---|
| 4 espèces (Buffle, Zèbre, Éléphant, Autruche), Savane niveau 1 | 3 enclos, Autruche absente | 4 enclos, 0 « ??? », 6 parcelles (2 libres), coque étape 1 |
| idem, Savane niveau 3 (7 places) | Buffle, Zèbre, Éléphant + Girafe « ??? », Autruche absente | 4 enclos + Hyène et Girafe « ??? » |
| Autruche seule, 3 places | aucun enclos d'Autruche | Autruche + 2 « ??? » |
| 6 / 11 / 15 / 24 espèces, après la Savane | espèces hors échantillon absentes | n enclos + (24 − n) « ??? » |
| n espèces, Savane niveau 5 | coupé à 11 | max(n, 11) enclos, toutes les espèces capturées présentes |
| 25 / 30 / 47 / 54 espèces | coupé à 24 (au mieux) | 2 / 2 / 3 / 3 ponts, chaque espèce sur exactement un pont |

Pour les coques d'étape (Rows 2 / 5 / 8, soit 6 / 15 / 24 parcelles), `Assets.boatStageForRows(ZooDeck.rows(n))` suffit pour tout n de 1 à 24 : c'est vérifié.

## HubDiag

La ligne `[HubDiag]` gagne `species=k` (enclos d'espèces capturées sur ce pont, attribut `CapturedPens`) et `deck=p/n` (attributs `DeckPage` / `DeckPages`). `pens=n/m` et `free=k` sont inchangés. `FreePens` ne compte pas la parcelle de navigation.

## Fichiers

- `Hub.lua` : `penEntries(hubZones, habitats, discoverable, slots)`, `islandSpecies`, `zoneOfSpecies`, `deckPage`, `PagePens` = 23.
- `Progress.hubLayout(player, page)` : `slots` est passé à `penEntries`, la coupe est supprimée. La fonction renvoie aussi `Page`, `Pages` et `Total`.
- `BoatFactory` :
  - parcelle « page » (panneau, attributs `Page` / `Pages` / `PageNext`) ;
  - attributs `CapturedPens` / `DeckPage` / `DeckPages` ;
  - `syncPenLevels` reconnaît la parcelle « page ».
- `WildRushServer` :
  - `HubEnter(page)` ;
  - `refreshHub` et `markHubDirty` utilisent `hub.Page`.
- `PenPickRules.info` (`Kind = "page"`), `PenSelect` (`deps.page`), `WildRushClient` (`page = HubEnterRemote:FireServer(info.Next)`). Aucun local racine n'est ajouté.
- `RenderDiag` : `species=` et `deck=`.
- `Levels.lua` : commentaire seulement (`penSlots` ne borne plus que les « ??? »).

## Tests

- `tests/enclosmanquants.luau` (nouveau, 68 vérifications). Il échoue sur 408642f.
- `tests/hub.luau` : « sans filtre, les 4 espèces de la zone » devient **11** (les « ??? » viennent de toutes les espèces de l'île, plus de l'échantillon de 4).
- `tests/runtime.luau` : « niveau 1 = 3 enclos seulement, 3 libres » devient **4 enclos, 2 libres**. Le profil du test a déjà joué : ses 4 habitats d'office (Buffle, Zèbre, Éléphant, Girafe) sont 4 espèces capturées. Avant, la liste était coupée à 3, ce qui était précisément le défaut.

## Risques (non vus dans Studio)

- La parcelle « PONT p/n » n'a été vue qu'en faux moteur : rendu du panneau, toucher réel, reconstruction et recadrage à chaud.
- Au changement de pont, le bateau est reconstruit en entier : il y a un court instant de reconstruction.
- Avec beaucoup d'espèces, le joueur voit plus d'enclos plus tôt. La caméra cadre déjà jusqu'à 24 parcelles.
