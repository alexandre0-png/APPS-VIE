# Audit D : robustesse du serveur (Jeu 2, WILD RUSH)

Audit en lecture seule de `jeu-2-rodeo` (branche `claude/jolly-cannon-w2wx5h`, après le commit 3477315 « Rater un animal fait perdre »).
Fichiers relus : `WildRushServer.server.lua`, `Services/{DataService,Progress,ZooService,Tutorial,Track,BoatFactory,AssetLoader,ModelFactory}`, et les modules partagés `Purchases`, `SaveMerge`, `Profile`, `Revive`, `StudioFallback`, `Rules`, `Flight`, `Segments`, `Spawner`, `Economy`, `TutorialCourse`, `Guide`, `Variants`, `HubScene`, `LionBoss`.
Rien n'a été exécuté : aucun runtime Lune disponible et aucun test Studio. Toutes les conclusions viennent de la relecture du code et de contrôles statiques par script (graphe des `require`, cibles des `WaitForChild`, noms des remotes, nombre de variantes).

## Contrôles passés (aucun défaut)

- Démarrage : aucun `require` circulaire (graphe calculé sur ReplicatedStorage/WildRush + Services). Toutes les cibles `WaitForChild("X")` existent. `Progress.init` / `ZooService.init` / `Tutorial.init` sont appelés avant la connexion des joueurs. `PlayerAdded` est connecté, puis une boucle `GetPlayers` rattrape les joueurs déjà présents.
- Remotes : les 18 remotes du serveur correspondent exactement à ceux du client (CrateUI utilise `OpenCrate`, le client ne fait qu'écouter `CrateResult`). Aucun nom n'a été cassé par le renommage. Contrôle de type partout. Cadence : `remoteAllowed` à 5/s (HubEnter, Album, Guide, OpenCrate, StartMount), 60/s pour Move et Tame, `Progress.throttled` à 0,25 s (ZooUpgrade, ZooCollect, MissionClaim, ProgressRequest, ZoneUnlock), 0,3 s pour EquipSkin, et `REQUEST_INTERVAL` de ZooService. Longueurs bornées : OpenCrate ≤ 24, StartMount ≤ 48. Album rejette un index non numérique ou absent.
- Sécurité :
  - `DataService.canCredit` gèle les gains hors course (missions, niveaux, caisses de niveau, zoo, boss avec mise en attente `BossPending`, reçus mis en attente puis rejoués à la reprise du verrou).
  - Les pièces de course (caisses d'argent, missions de partie, bonus d'habitat) restent créditées, comme documenté.
  - Le mode test Studio (`StudioFallback.shouldUse`) n'existe que si `RunService:IsStudio() == true`. `TestUnlockAll = false`, et il est de toute façon doublé d'un garde `IsStudio`.
  - `ProcessReceipt` refuse un profil `Ephemeral`, et `ZooService.grantPurchase` aussi.
- Sauvegarde :
  - Fusion par delta (`SaveMerge`) pour Coins, Revives, ZooNameCredits, BossPending et LevelCrates. Union pour les listes, maximum pour les compteurs, `WriteId` anti-rejeu.
  - Conversion des gemmes faite des deux côtés (base et stocké relu par `Profile.migrate`) : aucun double comptage, aucune perte.
  - Migration du tutoriel : `Profile.cleanTutorial` et `Guide.normalize` appliquent la même règle (étape > 3 ou absence du drapeau Mini = terminé). Îles converties par rang. `LevelRewards.migrate` est appelé après `ZooService.attach`.
  - Un profil de version future n'est jamais écrit.
- Départ pendant le chargement, l'attache du zoo ou la construction du bateau : les gardes `profiles[player] ~= profile`, `records[player] ~= rec` et `hubs[player] ~= hub` sont présents.
- Double `endRun` : impossible grâce au garde `run.Active`. La fin d'entraînement (`CourseFinished` puis listener) ne termine la course qu'une fois.
- Plusieurs joueurs : une piste par slot (`TrackSpacingX = 400`), un bateau par joueur à X = slot × 400, Z = +1500, Y = 160 (bateau ≤ 170 studs selon `HubScene.BoatGauge` : aucun chevauchement). Personnages ancrés en course et au hub. Slots libérés au départ.
- Calcul par image : aucune requête spatiale (`GetPartBoundsInBox`, `Raycast`) côté serveur. Les collisions passent par les tables. Pas de boucle O(n²). Au plus 40 animaux par joueur (`Spawner.MaxPerSegment = 8` × 5 segments vivants).
- Divisions sûres : `AngerTime > 0` (le bonus est additif), `Flight.airTime` ≥ AirBase, `Rules.smoothstep` et `HubScene` bornés ou filtrés (NaN, inf).

## Défauts

### 1. ÉLEVÉ : `endRun` n'est pas protégé ; une erreur après `run.Active = false` bloque l'écran ou fait sauter la sauvegarde finale
- Où :
  - `WildRushServer.server.lua:1331-1410` : `run.Active = false`, puis `grantPerkCoins`, `Progress.onRunEnd`, `Progress.addExploration`, `FireClient("RunEnded")`.
  - Appelants sans `pcall` : `:2053` (offre de revive expirée), `:2061` (`endRun(run, "Error")` après une erreur de course), `:2211` (DeclineRevive), `:2547` (PlayerRemoving).
- Scénario 1 :
  1. Une erreur survient dans `Progress.onRunEnd`, `LevelRewards.process` ou `IslandProgress.recordRunEnd` (donnée inattendue, régression future).
  2. `run.Active` vaut déjà false : le `endRun(run, "Error")` de rattrapage ressort aussitôt.
  3. `RunEnded` n'est jamais envoyé : le client reste sur le HUD de course, sans écran de fin.
- Scénario 2 :
  1. La même erreur survient dans PlayerRemoving.
  2. La suite n'est pas exécutée : `runs[player] = nil`, `disposeRun` (slot et piste jamais libérés), `ZooService.flush`, `DataService.flush`, `releaseLock`.
  3. Conséquences : jusqu'à 60 s de progression perdues, verrou de session tenu jusqu'à expiration (reconnexion refusée ou expulsion), piste fantôme.
- Correctif minimal :
  - Dans `endRun`, entourer le bloc « récompenses » (lignes 1338-1375) d'un `pcall` avec `warn`, puis envoyer `RunEnded` et lancer `DataService.save` quoi qu'il arrive.
  - Dans PlayerRemoving, appeler `pcall(endRun, run, "Left")` pour que le nettoyage et le flush s'exécutent toujours.

### 2. ÉLEVÉ (conditionnel) : échec de `newRun` = joueur bloqué pour toute la session
- Où : `WildRushServer.server.lua:2460-2467`.
- Scénario :
  1. `Track.new` lève une erreur (voir le défaut 11 : modèle importé non conforme dans `addAnimal`, qui pose toujours un animal au segment 0 avec `MinCount = 1`).
  2. Le serveur affiche un `warn` puis `return` : pas de `runs[player]`, pas de profil chargé, pas de `Loaded`, pas de hub.
  3. Le joueur reste indéfiniment sur le sol de secours.
- Correctif minimal : en cas d'échec, `player:Kick("Erreur de chargement, reconnecte-toi")`, ou relancer `newRun` une fois après `task.wait(1)`. Charger le profil dans tous les cas.

### 3. MOYEN : `enterHub` lève une erreur avant l'envoi de `Loaded`
- Où :
  - `WildRushServer.server.lua:965-968` : `refreshHub` relance l'erreur de `BoatFactory.build` (`error(model)`).
  - Appelée sans `pcall` en `:2513`, juste avant `Loaded` (`:2515`), et en `:2428`, avant `Loaded` (`:2432`).
- Scénario :
  1. Une erreur imprévue survient dans `BoatFactory.build` (par exemple un modèle d'enclos ou de visiteur atypique hors des `pcall` internes, ou une `Instance` détruite).
  2. Ni `Loaded`, ni `Progress.push`, ni `tutorialLaunch` ne partent : écran de chargement figé.
- Correctif minimal :
  - Envoyer `Loaded` avant `enterHub`, ou appeler `pcall(enterHub, player)` avec `warn`.
  - Dans `refreshHub`, en cas d'erreur, garder l'ancien bateau ou un bateau de repli (`BoatFactory.buildHull`) au lieu de relancer l'erreur.

### 4. MOYEN : saut possible pendant l'offre de seconde chance (course gelée)
- Où :
  - `WildRushServer.server.lua:1541-1547` : `tryLeap` ne vérifie pas `run.PendingRevive`.
  - Elle est appelée par `TameRemote` (`:1700-1704`) et `JumpRemote` (`:1730-1737`).
  - `offerRevive` (`:1257`) remet `run.Flight = nil` ; le délai `LastLand` est déjà écoulé.
- Scénario :
  1. Le joueur rate un animal (défaite « Missed »). L'offre s'affiche et la course est gelée (Heartbeat ne fait plus avancer `stepRun`).
  2. Le joueur appuie sur Espace ou sur le bouton lasso.
  3. `startLeap` :
     - crée un fantôme de monture ;
     - retire la monture de la scène (si l'offre suit un obstacle) ;
     - envoie `Leap` au client par-dessus l'offre ;
     - crédite `perkAction("Hop")`.
  4. Le vol reste figé jusqu'à l'achat ou l'expiration de l'offre (`reviveRun` ou `endRun` font alors `cancelFlight`).
  5. Résultat : état visuel incohérent, et pièces d'habitat gagnées pendant le gel.
- Correctif minimal :
  - `if run.PendingRevive then return false end` dans `tryLeap`.
  - Ignorer Move et Tame tant que `run.PendingRevive` existe.

### 5. MOYEN : cache d'animaux par segment sans limite (mémoire serveur qui grossit)
- Où : `Services/Track.lua:264-297` : clé `variant.Id .. ":" .. i`, modèle jamais détruit avant `Track:Destroy`.
- Scénario :
  1. Le joueur enchaîne les courses dans la même session ; la piste et les 6 slots sont réutilisés.
  2. Chaque nouvelle variante tirée à l'index i d'un slot crée un nouveau clone FBX gardé hors scène.
  3. Plafond théorique : 6 slots × 8 index × nombre de variantes apparaissant sur les îles du joueur, soit des milliers de modèles (et des centaines de milliers de pièces) par joueur sur une longue session. Les apparitions scriptées (tutoriel, renforts du boss) ajoutent des index au-delà de 8.
  4. Même principe, en plus petit, pour `run.Mounts` (`:481-510`).
- Correctif minimal :
  - Clé par index seulement (`i`), avec un modèle réutilisé si l'espèce est identique, sinon `Destroy` de l'ancien.
  - Ou un plafond par slot (par exemple 16 modèles) avec destruction du plus ancien.

### 6. MOYEN : collection plafonnée à 128 variantes pour 134 existantes (perte silencieuse)
- Où :
  - `ReplicatedStorage/WildRush/Variants.lua` : 134 variantes au total, d'après un comptage des lignes de DATA.
  - `Profile.lua:20` : `MAX_VARIANTS = 128`.
  - `Profile.sanitize:584` tronque la liste à 128 et y ajoute la variante de base de chaque espèce découverte.
  - `WildRushServer.server.lua:1453` : `#data.Variants < MAX_VARIANTS`.
- Scénario :
  1. Un joueur qui collectionne atteint 128 variantes.
  2. Chaque nouvelle capture affiche « Nouveau » (`isNew = true`), mais la variante n'est jamais enregistrée.
  3. Résultat : succès « toutes les variantes » impossible, et monture de départ non sélectionnable (`StartMount` exige la possession).
- Correctif minimal : `MAX_VARIANTS = 256`, valeur à reprendre aussi dans SaveMerge et dans les tests. Garder la marge au-dessus de `#Variants.ById`, avec un test qui le vérifie.

### 7. FAIBLE : `HubEnter` pendant une course incrémente `Visits` ; reconstructions répétées du bateau pendant sa construction
- Où : `WildRushServer.server.lua:1060-1070`. `addVisit` et `markHubDirty` s'exécutent avant que `enterHub` ressorte (`run.Active`). `run.InHub` n'est posé qu'après la construction (`:1033`).
- Scénario :
  1. Un client modifié envoie `HubEnter` 5 fois par seconde : pendant une course, Visits monte de 5 par seconde (statistique sauvegardée).
  2. Au retour au hub, chaque appel reçu pendant la construction relance un passage de `BoatFactory.build` (jusqu'à 4).
- Correctif minimal : sortir si `current.Active` ou `current.HubEntering`, et poser `run.HubEntering = true` avant `refreshHub`.

### 8. FAIBLE : course de démarrage contre `HubEnter` (piste invisible)
- Où : `WildRushServer.server.lua:2124`. `setTrackShown(true)` est appelé avant `Track:Reset` et `chooseStartMount`, qui peuvent attendre un `AssetLoader` (premier chargement d'un modèle si le préchargement n'a pas fini).
- Scénario :
  1. Le joueur appuie sur JOUER puis sur ZOO tout de suite.
  2. `enterHub` se termine pendant l'attente et cache la piste.
  3. `startRun` reprend, puis passe `Active = true` et `InHub = false` : le joueur court sur une piste dont le dossier n'est plus dans la scène.
- Correctif minimal : rappeler `setTrackShown(run, true)` juste avant `run.Active = true` (`:2157`), et refuser `enterHub` si `run.Starting`.

### 9. FAIBLE : reçus Robux accordés en mémoire à un profil « Failed » (serveur réel)
- Où :
  - `DataService.lua:342-344` : `canCredit` renvoie vrai si le profil est Failed.
  - `WildRushServer.server.lua:2590-2593` : ce garde n'exclut que `Ephemeral`.
- Scénario :
  1. La lecture du DataStore a échoué. Le joueur achète un revive pendant l'offre.
  2. `Purchases.apply` crédite `Revives + 1` en mémoire, puis la sauvegarde échoue (profil Failed) : `NotProcessedYet`, donc `settlePaidRevive` n'est pas appelé et le joueur n'est pas réanimé.
  3. Le crédit en mémoire sert à la course suivante, puis Roblox rejoue le reçu sur le serveur suivant : revive consommé deux fois. Même logique pour les pièces achetées, dépensables sans être sauvegardées.
- Correctif minimal : ajouter `and not DataService.get(p).Failed` au `canCredit` des reçus (le reçu passe alors en attente, comme pendant un gel).

### 10. FAIBLE : une attente dans `stepRun` fait avancer deux fois les autres courses
- Où : `WildRushServer.server.lua:2048-2063`. La boucle `pairs(runs)` du Heartbeat appelle `stepRun`, qui peut attendre (`AssetLoader.template` au premier chargement, via `Track:Update`, puis `addAnimal`).
- Scénario :
  1. Au premier chargement d'un modèle, le fil du Heartbeat est suspendu.
  2. Les Heartbeat suivants font avancer les autres courses normalement.
  3. À la reprise, le fil suspendu fait avancer les courses restantes une fois de plus dans la même image : saccade ponctuelle.
- Correctif minimal : lancer chaque course avec `task.spawn` (le garde `Stepping` existe déjà), ou précharger les modèles avant la première course.

### 11. FAIBLE : mise à l'échelle non protégée dans `Track` (`addAnimal`)
- Où :
  - `Services/Track.lua:274-277` : `approved:GetExtentsSize()` et `approved:ScaleTo()` sans `pcall`.
  - La monture, elle, est protégée (`WildRushServer.server.lua:452`).
  - `AssetLoader.template` peut renvoyer une `BasePart` si l'asset n'a pas de Model (`AssetLoader.lua:41`).
- Scénario : un asset animal publié sans Model racine fait échouer `addAnimal`.
  - À la connexion, dans `Track.new`, cela mène au défaut 2.
  - En course, chaque course se termine par « Error ».
- Correctif minimal : `pcall` autour du bloc de mise à l'échelle, avec repli sur `ModelFactory.buildAnimal`, comme pour `buildApprovedMount`.

### 12. FAIBLE : petites fuites et chemins sans cadence
- `Purchases.lua:189` et `:267` : `unsaved[PurchaseId]` n'est jamais vidé quand le joueur part. La fuite est petite et bornée par les échecs de sauvegarde.
  - Correctif : le vider dans `forgetDeferred`.
- `ZooService.lua:447-456` : pour un zoo Failed, le chemin passe avant le contrôle `REQUEST_INTERVAL`. Un spam de ZooAction déclenche alors un `push` complet ou un `notify` à chaque message.
  - Correctif : déplacer le contrôle de cadence avant ce bloc.

### 13. INFO : coût réseau en multijoueur et code mort
- `Track:Animate` (`Track.lua:477-514`) fait un `PivotTo` de chaque animal vivant à chaque image côté serveur, pour tous les joueurs. Toutes les pistes étant dans `workspace`, chaque client reçoit les mouvements des animaux de toutes les autres pistes (40 × N modèles).
  - À vérifier dans Studio avec 8 joueurs ou plus (bande passante, « Replication » dans les statistiques).
  - Piste d'amélioration : `StreamingEnabled`, ou animation côté client.
- `stepFall` (`WildRushServer.server.lua:1743`) est du code mort : `run.Fall` n'est jamais renseigné. Ce n'est pas un défaut, juste à nettoyer.

## Vérifications à faire dans Studio (non testées ici)

1. Pendant l'offre de revive, appuyer sur Espace (défaut 4).
2. Réinitialiser le personnage (Reset) en course, au hub et pendant l'offre : on doit obtenir « Respawn », puis le retour au bateau.
3. Quitter pendant l'offre de revive et pendant la construction du bateau : vérifier dans l'Output « verrou rendu » et l'absence d'erreur.
4. Lancer 2 joueurs en Studio (Test > Clients and Servers) : vérifier que pistes et bateaux sont séparés et qu'aucun personnage n'en percute un autre.
5. Faire 20 courses d'affilée en surveillant la mémoire serveur (Developer Console > Memory, Instances) pour le défaut 5.
