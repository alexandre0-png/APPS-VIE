# Jeu 2 Rodéo : application du verrou de session

Branche `claude/jeu2-session-lock`. Suite de la revue sécurité : le verrou MemoryStore (`SessionLock`) existait, mais rien ne l'appliquait. Si MemoryStore était indisponible, le jeu continuait sans verrou. Si le verrou était perdu, il n'y avait qu'un `warn`. Deux serveurs pouvaient alors payer chacun la même récompense : les pièces s'additionnent par delta et les drapeaux fusionnent en union.

## Comportement
- `LockGuard` (pur, `ReplicatedStorage/WildRush/LockGuard.lua`) suit un profil dans 4 états : `held`, `degraded`, `lost`, `kicked`. DataService l'appelle toutes les 5 s.
- `DataService.canCredit(player)` est vrai seulement si le verrou est détenu ET a été confirmé il y a moins de 30 s. Un profil en échec ou de test reste à vrai : il n'est jamais écrit, donc le comportement ne change pas.
- Points gelés quand `canCredit` est faux :
  - Progress : réclamation de mission, versement des niveaux (`checkLevels`), encaissement du zoo (ancien chemin) ;
  - ZooService : `collect`, `calendarClaim`, `calendarReward`, avec la raison `credits_paused`. Rien n'est consommé, tout reste réclamable ;
  - Purchases : reçu → `NotProcessedYet`, mis en file. Il est rejoué par le serveur à la reprise du verrou (`replayDeferred`), puis Roblox le rejoue et le chemin « déjà traité » le confirme sans second crédit. Un achat payé n'est donc jamais perdu.
- Verrou pris par un autre serveur (`lost`) : gel, reprise avec backoff de 2 s ×2 jusqu'à 30 s au maximum. Si le verrou n'est pas repris après 60 s : sauvegarde finale (`flush`, par delta), puis `Kick` avec un message clair.
- MemoryStore en erreur (`degraded`, au chargement ou parce que les rafraîchissements échouent depuis plus de 30 s) : gel et réessais avec backoff, journal limité à une ligne par minute. **Pas d'expulsion**. Si on découvre ensuite qu'un autre serveur détient le verrou, on passe en `lost` puis à l'expulsion.
- À la reprise du verrou (`recovered`) : rejeu des reçus en attente, versement des niveaux remplis pendant le gel, mise à jour de l'interface.
- Les sauvegardes continuent pendant le gel. Ce sont des deltas : les dépenses faites sur ce serveur sont conservées, et il n'y a pas de crédit à doubler.

## Constantes
- `LockGuard.CONFIRM_WINDOW` = 30 s. Elle doit rester inférieure à `SessionLock.TTL` (45 s) : un autre serveur ne peut pas prendre le verrou avant TTL.
- `CHECK_INTERVAL` = 5 s, `REFRESH_INTERVAL` = 15 s, `RETRY_BASE` = 2 s, `RETRY_MAX` = 30 s, `LOST_GRACE` = 60 s, `Purchases.MAX_DEFERRED` = 200.

## Non gelé (choix)
Pièces des caisses et missions en partie : ce gain est lié à une course jouée sur ce serveur. Il ne peut pas être doublé par un second serveur sans jouer deux fois.

## Risques et limites
- Vérifié uniquement par mocks (`tests/sessionguard.luau`, faux store et fausse horloge). Le vrai MemoryStore n'a pas été testé, ni les branchements dans DataService, Progress et ZooService (non testables avec Lune). **À tester dans Studio.**
- Si MemoryStore tombe en panne longtemps, toutes les récompenses sont gelées (jeu jouable, récompenses reportées).
- Horloges `os.time` différentes d'un serveur à l'autre : la marge est de 15 s.
- Le store du zoo (ZooSave) n'est pas verrouillé par ce mécanisme : un double serveur peut écraser l'état du zoo. C'est un risque antérieur, non traité ici.
- Le client affiche la raison brute `credits_paused` du zoo (WildRushClient n'a pas été modifié).
