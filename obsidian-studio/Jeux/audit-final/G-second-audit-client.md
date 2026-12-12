# G : second audit client et intégration (jeu-2-rodeo, HEAD 7df01f6, branche claude/jolly-cannon-w2wx5h)

Audit en lecture seule : aucun fichier du jeu n'a été modifié. Tout ce qui suit a été vérifié dans le code actuel. Rien n'a été testé dans Studio.
Outils lancés : `tools/run_tests.sh` (92 fichiers, 0 échec), `stylua --check src` (propre), `rojo build` (OK), `tests/clientlocals.luau` (89 locales racine dans le client).

## Synthèse
- Aucun plantage au démarrage trouvé : chaque `require` et chaque `WaitForChild` du client et du serveur pointe vers un fichier existant. Chaque Remote attendu par le client est créé par le serveur. Chaque méthode appelée sur les modules d'écran existe, de même que chaque champ de HudLayout lu par le client.
- Le principal défaut restant : la boutique vend encore, en Robux, des avantages que les drapeaux Launch rendent invisibles ou inutilisables.
- La manette ne permet toujours pas de naviguer dans l'interface.
- Il reste plusieurs fuites de fonctions masquées (DÉCORER, CALENDRIER, CONSTRUIRE) et deux messages qui n'apparaissent jamais pendant le tutoriel.

## Défauts

### Bloquants
**G1. Achats Robux d'avantages masqués** (`src/ReplicatedStorage/WildRush/ShopCatalog.lua`)
Ces produits sont en vente : `ShopCatalog.ForSale = true`, pas de `Sale = false`, et `ShopModel.cards` ne filtre aucun drapeau.
- `DoubleXP` « Double Saison » (l.26, 199 R$) : les points de saison ne sont visibles nulle part, car `SEASON_COUNTER = false` masque le compteur et la ligne de l'écran de fin.
- `ZooPack` « Pack zoo premium » (l.126, 499 R$) : les objets vont dans l'inventaire du zoo. On ne peut les poser que dans CONSTRUIRE, masqué par `ZOO_TABS_ADVANCED = false`. Le zoo visible au hub (BoatFactory) n'affiche que les enclos d'espèces.
- `ZooRename` (l.215, 49 R$) : la ligne de renommage n'existe que dans la partie avancée de `ZooUI:RenderMenu` (`ZooUI.lua:501`, `if not advanced then return end`).
- `FirstRodeoPack` (l.240-247) : il annonce « décoration exclusive du zoo », jamais visible en mode basique.

Scénario : un joueur achète « Double Saison » ou le pack zoo et ne voit aucun effet, ce qui risque d'entraîner des signalements et des remboursements.
Correctif minimal : mettre `Sale = false` sur `DoubleXP`, `ZooPack` et `ZooRename`, et retirer la ligne « décoration » des `Perks` de `FirstRodeoPack`. Variante plus propre : une table clé → drapeau Launch dans `ShopModel.state`, qui passe la carte en `off_sale` quand le drapeau est éteint.

**G2. Manette : aucune navigation de l'interface** (aucun `GuiService.SelectedObject` dans `src/StarterPlayer`)
Ce point est ouvert depuis B 3.6. À la manette, au hub, sur l'écran de fin et sur « Continuer ? », aucun bouton n'est sélectionné et B ne ferme rien. Sans connaître la touche Select de Roblox, on ne peut ni lancer JOUER, ni REJOUER, ni utiliser la seconde chance.
Correctif minimal : dans `hubState.sync()` (`WildRushClient.client.lua:711`), si le dernier type d'entrée est une manette et qu'aucun objet n'est sélectionné, faire `GuiService.SelectedObject = playButton` au hub, `endScreenUI.retry` sur l'écran de fin et le bouton pièces de ReviveUI pendant l'offre. Ajouter aussi ButtonB → `hubState.closePanels()` dans `Controls.lua` (InputBegan, hors course).

### Gênants
**G3. DÉCORER reste visible en mode basique** (`src/StarterPlayer/StarterPlayerScripts/ZooUI.lua:796`)
Dans l'écran « Habitat des X », toujours accessible, la bascule NIVEAUX / DÉCORER n'est pas soumise au drapeau. Elle ouvre `RenderDecor` (fonction avancée), qui affiche « va à la BOUTIQUE ou au CALENDRIER » (l.925), deux écrans masqués.
Correctif : n'afficher le bouton DÉCORER que si `Launch.on("ZOO_TABS_ADVANCED")`, comme en l.665-675.

**G4. Le bouton pause « II » ne met pas en pause** (`WildRushClient.client.lua:392-410`)
Il ouvre le menu Roblox, mais la course continue côté serveur. Scénario : le joueur appuie sur pause, lit le menu, puis revient sur un écran « Continuer ? » ou de défaite.
Correctif minimal : masquer le bouton (nouveau drapeau Launch, `false`) tant que le serveur n'a pas de gel de course. Autre option : un gel côté serveur sur le modèle de `PendingRevive`.

**G5. Messages perdus pendant le tutoriel** (`WildRushClient.client.lua:386-389`, `1229`, `1412` ; `Services/Tutorial.lua:126`)
- À l'arrivée de la course d'entraînement, `ensureGrant` envoie « BONUS DE DÉPART ». À ce moment, `toast.HiddenByTutorial` est vrai, donc le texte reste invisible. `SetMessageVisible(true)` remet ensuite `Visible = visible and toast.Label.Visible`, qui vaut toujours false. Enfin, `onRunEnded` appelle `toast.Clear()`. Le joueur ne voit jamais le bonus.
- Le toast « RATÉ : DE RETOUR EN SELLE » (l.1412), seul retour visuel d'un plongeon raté dans le tutoriel, est lui aussi toujours masqué.
- Le texte de remplacement est faux : `ErrorText.lua` REWRITE donne « ta première amélioration est payée ! », alors que le serveur crédite seulement des pièces.

Correctif : dans `SetMessageVisible`, écrire `toast.Label.Visible = visible and toast.Label.Text ~= ""`. Dans `onRunEnded`, ne pas vider le toast dans la branche `TutorialDone`, ou réafficher le bonus après le « Bravo ! ». Remplacer le texte par « Bonus de départ : de quoi payer ta 1re amélioration ! ».

**G6. Le hub apparaît brièvement à la première connexion** (`WildRushServer.server.lua` : `safeEnterHub` dans `onPlayerAdded` vers l.2544, puis `tutorialLaunch` avec `task.delay(0.6)` vers l.2357)
Avant la course d'entraînement, le hub s'affiche environ 0,6 s avec ZOO, MISSIONS, JOUER et PASSER cliquables. Le pire cas est un clic sur ZOO ou PASSER à ce moment-là.
Correctif minimal côté client, dans `hubState.sync` : exiger aussi `not (tutorialUI.state and not tutorialUI.state.Finished)` pour afficher les contrôles du hub.

**G7. La règle « rater = perdre » n'est jamais annoncée** (`src/StarterPlayer/StarterPlayerScripts/Controls.lua:31-35`, `Guide.lua:55-62`)
Le tutoriel pardonne le raté, en silence (voir G5). Ensuite, l'aide de la première course dit « Espace : sauter ». À la première course normale, un saut libre fait perdre.
Correctif : le texte d'aide devient « A / D : esquiver · Espace : sauter SUR un animal · raté = chute », avec les mêmes variantes pour le tactile et la manette.

### Cosmétiques
- **G8. Vocabulaire incohérent.**
  - Aide : « plonger » (`Controls.HELP`) ; bulle du tutoriel : « lasso ».
  - Bouton de fin « HUB » (`EndScreenUI.lua:86`), alors que le voile dit « RETOUR AU ZOO… » (client l.374) et que le commentaire de Launch dit « BATEAU ».
  - Proposition : « ZOO » partout et « lasso » partout.
- **G9. Textes qui renvoient à CONSTRUIRE (masqué).** `ZooUIModel.lua:343-345` affiche « Enclos non posé : les visiteurs ne le voient pas » et « relie-le à l'entrée par une allée ». Ce cas arrive quand `Layout.autoPlacePen` renvoie `no_space`. Correctif : masquer ces avertissements quand le drapeau est éteint.
- **G10. Points de saison sur la carte.** `MapModel.lua:96` affiche « +N points de saison » dans la récompense de repli (`Progress.levelReward`, `Progress.lua:843`, quand `LevelRewards` ne donne rien). Correctif : ne garder que les pièces si `SEASON_COUNTER` est éteint.
- **G11. Nom de drapeau inversé.** `Launch.lua:12` : `NO_TARGET_BANNER = false` masque le bandeau, et le passer à true l'affiche. Le nom dit le contraire. Le renommer `TARGET_BANNER`.
- **G12. Code mort.** `hubState.syncEndScreen` et `tutorialEndLayout` (client l.1182-1187), ainsi que `EndScreenUI:Layout(tutorialH)`, lisent `st.Place == "Hub"`, mais `Guide.view` n'envoie plus de champ `Place`. La condition est toujours fausse.
- **G13. Diagnostics encore allumés.** `Launch.Flags.DIAGNOSTICS = true` (RenderDiag, HubDiag, « WILD RUSH CLIENT READY ») : à couper pour la version finale.
- **G14. Checklist H contradictoire.** Le point 10 de la checklist Studio du rapport H demande « CONSTRUIRE un enclos », impossible avec `ZOO_TABS_ADVANCED = false`. À remplacer par « AMÉLIORER un habitat, ENCAISSER ».

## Vérifié sans défaut
- **Démarrage.**
  - Requires du client : tous présents. Modules facultatifs sous pcall : SceneryClient, BiomeLighting, RenderDiag, HubZoo, RideFX, AnimalAnimator, DangerFX, RiderGear, AmbientFauna.
  - Remotes `WaitForChild` du client ⊂ `createRemote` du serveur (comparaison faite par script).
  - Un `require` non protégé d'un écran (ZooUI, ShopUI…) qui lèverait arrêterait tout le client ; aucun ne lève sous Lune.
- **Drapeaux Launch.** Les 13 noms utilisés existent. Aucun drapeau à false ne casse un autre écran : onglets du zoo recalculés à chaque rendu, onglet missions par défaut « daily », cartes de boutique filtrées, boutons MONTURE et ZOO de fin masqués, PHOTO coupé à la source dans `RaceFX`, zoom découverte sans effet caméra (`CameraFocus` renvoie nil).
- **Tutoriel.**
  - L'animal est posé au plus à plafond + 12 studs (`CAP_REACH`), dans la portée du plongeon (`DiveRange = 16`). Il est replacé s'il est dépassé.
  - Une retombée sans animal appelle `remountAfterMiss` (jamais de défaite). Un choc appelle `tutorialRetry` (jamais d'offre payante).
  - Le double `endRun("TutorialDone")` (écouteur + ligne d'arrivée) est sans effet grâce au garde `if not run.Active`.
  - PASSER pendant la course mène au « Bravo ! » puis à `HubEnter`.
  - Les 3 bulles font 8 mots au plus et correspondent aux entrées réelles de `Controls` (Espace, glisser vers le haut puis toucher, A et X).
- **HubZoo, BoatFactory et AssetGauge.** Les attributs `HubPen`, `HubSeed` et `HubWanderHalf` sont posés sur les enfants directs de `Boat<UserId>`, lus par `scanAnimals`. Toutes les fonctions d'AssetGauge appelées existent (`FACE_PLAYER_YAW`, `shapeFor`, `bossTarget`, `guard`, `check`). `SeatY` est toujours posé avant `addSaddle`.
- **Cache de modèles.** `ModelCache.trim` garde la nouvelle monture et la monture courante. Le fantôme du saut est un clone hors cache. `AnimalAnimator` retire les modèles dont `Parent == nil` et suit les tags ajoutés et retirés.
- **Verrou de session (LockGuard) et seconde chance.** Un reçu Robux pendant le gel renvoie `NotProcessedYet`, puis `replayDeferred` et `settlePaidRevive` le traitent à la reprise. La seconde chance en pièces est un débit, permis pendant le gel, remboursé si la réapparition échoue.
- **ErrorText.** Chaque message serveur (`Message`) passe par `serverMessage`, avec les préfixes SKIN, ALBUM, Seconde chance, Amélioration et Mission convertis. Les raisons de `Revive` sont toutes dans `REASONS`.
- **Limites Roblox.**
  - Locales racine : client 89 sur 170 ; serveur 158 sur 200. Le serveur n'est pas couvert par `clientlocals.luau` : il serait utile de l'y ajouter.
  - Upvalues, estimées par script : 48 au plus pour le gestionnaire `UpdateRemote` du client, 31 pour `stepRun` côté serveur.
  - Tailles : serveur 104 Ko, client 52 Ko.
  - Une erreur dans le gestionnaire `OnClientEvent` ne tue que l'événement concerné.

## Ordre de correction conseillé
1. G1 (retirer de la vente).
2. G3 (DÉCORER).
3. G5 et G7 (messages et règle).
4. G4 (pause).
5. G2 (manette).
6. G6.
7. Les cosmétiques.
