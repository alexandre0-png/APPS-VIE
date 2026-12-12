# Jeu 2 (WILD RUSH) : robustesse du serveur (audit final D)

Branche `claude/jeu2-robustesse-serveur`. Source : `audit-final/D-robustesse-serveur.md`. Périmètre : serveur et modules partagés, aucun fichier client. Aucune règle de jeu changée.

## Corrigé (un test par point, dans `jeu-2-rodeo/tests/robustesse.luau`)

| Audit | Correctif | Test |
|---|---|---|
| D1 (élevé) | `endRun` : seconde chance, arrêt, récompenses et écran de fin sous `pcall`. `RunEnded` part toujours, avec des valeurs de repli (`Degraded = true`), et la sauvegarde est toujours lancée. `PlayerRemoving` : chaque étape est protégée (slot, piste, écriture, verrou, zoo, bateau). | 1a à 1c : erreur injectée dans `Progress.onRunEnd`, puis dans `Track.Update` (cas « Error »). Couvre la réapparition, l'erreur de course et le départ. |
| D2 (élevé) | Échec de `newRun` : seconde tentative après 1 s, puis `Kick` avec un message clair. `Track.new` et `newRun` détruisent la piste partielle. | 2a : échec une fois puis réussite. 2b : échec permanent, expulsion, aucune piste. |
| D3 | `refreshHub` ne relance plus l'erreur. Il garde l'ancien bateau ou pose la coque de secours `BoatFactory.buildFallback`. Les appels d'`enterHub` passent par `safeEnterHub` : `Loaded` part toujours. | 3 : `BoatFactory.build` en panne. |
| D4 | `tryLeap`, `Jump`, `Tame` et `Move` sont ignorés tant que `PendingRevive` existe. | 4 : offre ouverte, Espace et lasso sans effet, saut rétabli après la seconde chance. |
| D5 | `Services/ModelCache` (LRU) : 16 animaux par slot de piste et 8 montures par joueur. En fin de course, purge des modèles hors scène et des montures autres que la courante. | 5 : tests unitaires du LRU, 40 courses simulées (borne par slot), purge en fin de course. |
| D6 | `Profile.MAX_VARIANTS` passe de 128 à 256 (le catalogue compte 134 variantes). | 6 : `sanitize` et `SaveMerge` gardent toutes les variantes, liste bornée. |
| D7 | `HubEnter` ne fait rien pendant une course, un démarrage ou une construction du bateau. | 7a : visites inchangées, une seule construction. |
| D8 | `startRun` : état `Starting` (entrée au hub refusée) et `setTrackShown(true)` juste avant `Active`. | 7b : JOUER puis ZOO pendant un chargement lent. |
| D9 | Reçus Robux : un profil `Failed` ou `NoSave` met le reçu en attente (`NotProcessedYet`), rien n'est accordé en mémoire. | 7d : profil en échec, `ProcessReceipt`. |
| D11 | `addAnimal` : mise à l'échelle sous `pcall`, repli sur la forme procédurale. | 11 : asset animal réduit à une `BasePart`. |
| D12 | `Purchases.forgetDeferred` vide aussi les accords non confirmés (`unsavedCount`). | 7c |
| D13 | `stepFall` (code mort) supprimé. Les `run.Fall = nil` restants sont inoffensifs. | 7e |

## Non fait

- D10 (double avance des courses lors d'une attente dans `stepRun`).
- D12 (cadence de ZooService sur un zoo en échec).
- D13 (coût réseau multijoueur, à mesurer dans Studio).

## Vérifié seulement par mocks

Tout est vérifié sur le faux runtime `tests/lib/fakeserver.luau` : une copie en fabrique du banc de `runtime.luau`, avec en plus `Kick`, `MarketplaceService` et `GetPlayerByUserId`. Les pannes sont injectées par patch de modules.

Rien de tout cela n'est vérifié dans Studio :
- vrai `Kick` ;
- vrai `ProcessReceipt` ;
- mémoire réelle (Developer Console) ;
- yields réels d'`AssetLoader`.

À contrôler en jeu : la liste « Vérifications à faire dans Studio » de l'audit D.
