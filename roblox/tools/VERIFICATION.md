# Vérifications : ce qui est exécuté, relu ou à tester

À lancer depuis la racine du dépôt. Colonne « Statut » = état lors de la dernière passe (2026-11-12).

| Outil | Commande | Statut |
|---|---|---|
| Contrôle automatique du projet (syntaxe Luau via le compilateur officiel, classes / enums / membres Roblox contre le dump de l'API, cohérence des Remotes, variables inutilisées, place à jour) | `python3 roblox/tools/check.py` | **Exécuté, 0 problème.** Testé en injectant 6 erreurs volontaires : toutes détectées. |
| Détection des API dépréciées (classes, membres du dump officiel, appels globaux `wait` / `spawn` / `delay` / `LoadCharacter`) | `python3 roblox/tools/check.py` (inclus) | **Exécuté.** A détecté `Player:LoadCharacter` (corrigé). Testé en injectant des usages dépréciés : détectés. |
| Construction de la place `.rbxlx` | `python3 roblox/tools/build_place.py` | **Exécuté.** XML valide, sources identiques aux fichiers. Non ouverte dans Studio. |
| Formatage stylua (`stylua.toml`) | `stylua roblox/src roblox/tests` | **Non exécuté** : binaire téléchargé mais son exécution est refusée par le contrôle d'autorisation de la session (nouvel essai le 2026-11-12 après consigne de l'utilisateur : refus identique). Le code n'est donc pas passé par stylua. |
| Lint selene (`selene.toml`) | `selene generate-roblox-std` puis `selene roblox/src` | **Non exécuté** (même raison). |
| Build Rojo | `rojo build roblox/default.project.json -o roblox/build/ChipeOeufs.rbxl` | **Non exécuté** (même raison). `default.project.json` n'a donc pas été validé par Rojo. |
| Tests de logique pure (`roblox/tests/run.luau` : `Config` et `Rules`) **avec Lua 5.x via `lupa`** (Lune non disponible ici) | `python3 roblox/tools/run_tests.py` (aussi lancé par `check.py`) | **Exécuté (2026-11-26, lot 10 intégré) : 2712 réussis, 0 échoué** (1104 plus tôt, 454 avant l'ajout des énigmes et des succès, total identique à l'exécution Lune rapportée par l'autre environnement à ce moment-là). Le runner détecte bien un échec (testé en cassant 2 valeurs : 2 échecs signalés, code de sortie 1). Différences avec Lune : Lua 5.x et non Luau, `+=` converti, `luau.load` simulé. |
| Les mêmes tests avec Lune | `lune run roblox/tests/run.luau` | Exécuté par l'autre environnement (454 réussis à l'époque, selon son rapport ; non relancé avec les nouveaux tests) ; non exécutable ici. |
| Playtest Roblox Studio (2 joueurs) | voir `publication/LISTING.md` §5 | **Non fait.** Tout ce qui touche au rendu, au réseau, aux DataStore et aux achats n'a été que relu. |

## Passe « retours 6 : monnaies sans usage retirées » (2026-12-17)

Exécuté (commande lancée, résultat observé) :
- grep du serveur : `scrolls`, `plumes` (calendrier), `fightTokens` uniquement crédités et affichés, jamais dépensés (base de la décision).
- `python3 roblox/tests/run_monnaies_mortes.py` : 21 réussis, 0 échoué. Mutation (appel `LegacyCurrency.migrate` retiré de Data.lua, copie de travail) : 1 échec observé sur le test de bout en bout.
- Suites seules (lupa) : activities 111 / 0, season 102 / 0, calendrier_visuel 52 / 0, rebirth 7 / 0, lot15 250 / 0.
- Premier `check.py` : 1 problème (2 tests de `run_tests.py` lisaient encore `d.plumes` : jour 3 du calendrier dans `run.luau`, migration v11 -> v12 dans `lot15_e2e.luau`). Corrigés.
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : « ✅ Aucun problème détecté » (tests lupa compris, `monnaies_mortes` branché dans `run.luau`).
- `python3 roblox/tools/sim_economy.py` modes jeu, rythme, fin, prix, vol, bonus : sorties **identiques** (diff vide) à celles du tag `backup/jeu3-retours6-2026-12-17` (worktree détaché).
- `stylua --check` (2.7.0) : `LegacyCurrency.lua` et `tests/monnaies_mortes.luau` conformes ; fichiers existants touchés : pas de nouvel écart (sortie de `--check` égale ou plus courte qu'avant).
- `rojo build default.project.json` (7.7.1) : OK.

Non exécuté : selene (« failed to collect roblox standard library », comme les passes précédentes) ; Lune non relancé. Aucun playtest Studio (`A_FAIRE_UTILISATEUR.md`, §0quinvicies).

## Passe « enclos sauvage retiré » (2026-12-17)

Exécuté (commande lancée, résultat observé) :
- `python3 roblox/tools/sim_economy.py` modes rythme, jeu, fin, prix, vol, bonus : sorties **identiques** (diff vide) à celles du tag `backup/jeu3-sans-enclos-2026-12-17` (lancées dans un worktree détaché de ce tag).
- Suites seules (lupa) : volgardes 53 / 0, tour 60 / 0, onboarding 77 / 0, carte 71 / 0, monde 60 / 0, eggaura 33 / 0.
- Premier `check.py` : 1 problème (`run.luau`, suite « Refonte lot 1 », lisait encore `Config.ONBOARD2` supprimé : erreur d'exécution). Corrigé ; `run_tests.py` : 7053 réussis, 1 échoué (`eggaura` exigeait un nid NON gardé, c'était l'enclos : la règle devient « tous les nids gardés »). Corrigé, suite relancée (33 / 0).
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : « ✅ Aucun problème détecté » (tests lupa compris).
- `rojo build default.project.json` (7.7.1) : OK.
- `stylua --check` (2.7.0) sur les fichiers touchés : aucun nouvel écart dans le code du jeu (Builder, Config, Onboarding : moins d'écarts qu'avant, par suppression) ; les nouveaux tests suivent le style long des fichiers de tests existants (écarts de format du même type que ceux déjà présents, fichiers non reformatés en entier).

Non exécuté : selene (std Roblox non téléchargeable, voir passes précédentes) ; Lune (`run.luau` échoue déjà avant cette passe, voir « nettoyage passe 2 ») ; aucun playtest Studio (`A_FAIRE_UTILISATEUR.md`, section 0quatervicies).
## Passe « retours Studio 5 : pets -25 %, carrousel agrandi » (2026-12-17)

Exécuté (commande lancée, résultat observé) :
- `python3 roblox/tests/run_garde_echelle.py` : 75 / 0 (nouveaux plafonds) ; `python3 roblox/tests/run_lotb.py` : 44 / 0.
- `python3 roblox/tests/run_carte.py` : 71 / 0 (test du carrousel inversé : emprise >= origine, <= place - 20, aucune Part étrangère sur l'emprise). Un premier essai saturait la mémoire : la remontée des parents du nouveau test ne s'arrêtait pas au Workspace dans le runtime factice ; corrigé (arrêt au Workspace, comme `footprint`).
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : premier passage, 1 échec (`run.luau`, « Échelle : œufs affichés <= 2,9 studs » : les œufs du carrousel x 1,2 font 3,48) ; test adapté (les œufs du carrousel sont ramenés à l'échelle commune avant comparaison), relancé : « ✅ Aucun problème détecté » (tests lupa compris).

Non fait : mutation volontaire du test « aucune Part sur l'emprise » (il n'a pas été vu échouer) ; stylua, selene, rojo, Lune non relancés. Aucun playtest Studio.

## Passe « retours Studio 4 : monde » (2026-12-17)

Exécuté (commande lancée, résultat observé) :
- `python3 roblox/tests/run_carte.py` : 71 assertions, 0 échec (nouvelle suite « couloirs de circulation libres », carrousel, nids, œufs de nid). Chaque nouveau test a d'abord échoué sur l'état fautif (poteaux du portail des bases sur les routes, torches de Gus ouest dans le sentier, vantail de Mara solide, œuf de nid à 3,2 du sol) avant correction.
- `python3 roblox/tests/run_garde_echelle.py` : 75 / 0 ; `run_lotb.py` : 44 / 0 ; `run_monde.py` : 60 / 0 ; `run_modeles.py` : 139 / 0.
- Premier `check.py` complet : 3 échecs (tests anciens lisant les valeurs changées : chaîne des nids, plafond par espèce, chaîne du pet Blender) : tests adaptés, relancé (résultat ci-dessous).
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : « ✅ Aucun problème détecté » (tests lupa compris ; le premier passage en avait compté 6957 réussis, 3 échoués).

Non exécuté : stylua, selene, rojo, Lune (non relancés dans cette passe). Aucun playtest Studio : rendu, collisions réelles et tailles vues à l'écran restent à confirmer (`A_FAIRE_UTILISATEUR.md`, section 0trevicies).

## Passe « nettoyage du code mort, passe 2 » (2026-12-16)

Exécuté (commande lancée, résultat observé) :
- Après CHACUN des 4 lots de suppression : `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : « Aucun problème détecté », tests lupa compris. Une seule erreur en cours de route (lot 2 : `run.luau` ligne 8557 lisait encore `Config.INTRUDER.dogMul`) : test adapté, contrôle relancé, OK.
- `python3 roblox/tests/run_lot13.py` : 135 réussies, 0 échec (après le retrait de `run_lot13.luau`).
- `python3 roblox/tools/sim_economy.py` (rythme), `jeu`, `fin`, `prix` : sorties **identiques** avant / après (diff vide).
- `stylua --check` (2.7.0, `~/.roblox-tools/bin`) sur les 9 fichiers Luau touchés : autant d'écarts de format qu'avant (aucun nouvel écart ; fichiers non reformatés en entier, comme demandé).
- `rojo build default.project.json` (7.7.1) : OK.
- `lune run roblox/tests/run.luau` (0.11.2) : **échec**, 9 échecs au bloc « Démarrage RÉEL de la partie » puis `attempt to index nil with 'OnServerEvent'` (FakeRuntime ligne 352). **Identique au tag `backup/jeu3-nettoyage-2026-12-16`** (relancé dans un worktree temporaire : même sortie hormis les temps) : préexistant, non corrigé ici.

Non exécuté : selene (« failed to collect roblox standard library », dump de l'API non téléchargeable ici). Aucun playtest Studio.

## Passe « menus v4 : vitesse retirée, écusson de monnaie, menus stylisés, bugs du retour Studio » (2026-12-16)

Exécuté (commande lancée, résultat observé) :
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : premier passage : 2 problèmes (« CurrencyBadge.lua / UiGuard.client.lua absent de ChipeOeufs.rbxlx ») : les deux nouveaux scripts n'étaient pas déclarés dans `build_place.py` (Client aurait attendu CurrencyBadge sans fin). Ajoutés, test permanent ajouté (chaque script client doit être déclaré), reconstruit, relancé : « ✅ Aucun problème détecté » (7 min 51 s, tests compris).
- Suites lancées seules (lupa) après les changements : menus_v4 (30, nouveau), uistyle (45), ui_adaptatif (47), retour_studio (37), sellers (71), refonte_ui (56), lot26 (73), tour (60), lot16 (64), lot18 (49), lot19 (57), lot20 (73), lot27 (26), garde_echelle (75), calendrier_visuel (52), carte (47), evolveui (90), onboarding (75), protections (58), retention (39), agenda (43), battlelayout (151), battlestates (101), bestiaire_v2 (35), mobs (72), modeles (139), vague1 (46) : 0 échec. Avant correction : 2 échecs ui_adaptatif (objectif sur la colonne de l'œuf porté et notifications vers le centre sur téléphone en paysage), 1 retour_studio (ancienne pièce), 1 sellers (4 -> 3 lignes) : corrigés.
- Mutants faits à la main sur `menus_v4` : ancien préfixe d'infobulle « pieces », « +N/s » qui recouvre la valeur de 2 px, objectif remonté de 20 px, CurrencyBadge retiré de `build_place.py` : 1 échec signalé chacun, fichiers restaurés.
- `stylua --check` (2.7.0) : OK sur `CurrencyBadge.lua`, `UiGuard.client.lua`, `tests/menus_v4.luau` (formatés). Les fichiers existants touchés (Client, UiStyle, Layout…) avaient déjà des écarts de format : pas reformatés en entier (diff ciblé, autres agents en parallèle).
- `rojo build default.project.json` : OK.

Non exécuté : selene (« failed to collect roblox standard library: error when getting API dump », réseau) ; Lune (les tests passent par lupa) ; rendu réel des dégradés, des hexagones tournés, des infobulles et des panneaux 3D (Studio requis).

À tester dans Studio : voir `A_FAIRE_UTILISATEUR.md`, section « 0duovicies ».
## Passe « audit des animations de combat » (2026-12-16)

Exécuté (commande lancée, résultat observé) :
- `python3 roblox/tests/run_combat_anim.py` : 57 réussies, 0 échec (chronologie sur 40 vrais combats du moteur, retours de jeu, placement des étiquettes sur 17 écrans, narration 30 / 60 FPS, BattleScene / BattleUi / TypeFx dans le runtime factice). Mutant fait à la main (bug FX.hits réintroduit) : 3 échecs signalés.
- `run_battlestates.py` 101/0, `run_battlelayout.py` 151/0, `run_refonte_ui.py` 56/0, `run_lot10.py` 113/0.
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : « Aucun problème détecté », tests compris (run_tests.py : 6906 réussis, 0 échoué). Avant la correction finale : 1 problème (la fonction locale `delay(` de TypeFx était prise pour l'API dépréciée `delay` ; renommée `later`), puis tout relancé.
- `stylua --check` (2.7.0) : `tests/combat_anim.luau` formaté et OK. BattleLayout, BattleScene, BattleUi, TypeFx avaient déjà des écarts de format avant cette passe : pas reformatés en entier (diff ciblé).
- `rojo build default.project.json` : OK.

Non exécuté : selene (std Roblox non téléchargeable, voir passes précédentes) ; Lune.

À tester dans Studio : `audit/COMBAT_ANIMATIONS.md` §6 et `A_FAIRE_UTILISATEUR.md`.

## Passe « rétention : Divins d'événement, défi du jour, ouverture d'œuf, mesures » (2026-12-16)

Exécuté (commande lancée, résultat observé) :
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : « Aucun problème détecté ». Avant la correction finale : 1 échec (`bestiaire_v2` attendait 6 Divins hors événement ; c'est 4 maintenant que 75 et 76 sont des espèces d'événement). Test adapté (4 hors fenêtre, 5 avec le printemps, 76 absent hors été), puis tout relancé.
- `python3 roblox/tests/run_retention.py` : 39 réussies, 0 échec (DailyDex, Telemetry rétention, ReturnNotice, CalendarOpenFx.plan / dayClaimed). Mutants faits à la main (garantie, rareté cible) : 2 échecs signalés chacun.
- Suites ciblées : lot11 (88), economie_fin (28), calendrier_visuel (52), agenda (43), showcase (85), volgardes (52), lot18 (49), bestiaire_v2 (35) : 0 échec.
- `python3 roblox/tools/sim_economy.py jeu 300 10` avant / après : jalons de rareté et de maison identiques (Divin compris). `fin 25 5` : 24m02 / 8,1 h / 4,0 j / 14,0 j (86 espèces), dans les bandes.
- `stylua --check` (2.7.0) : OK sur DailyDex, ReturnNotice, CalendarOpenFx, CalendarUi, retention.luau. Telemetry.lua et Agenda.lua avaient déjà des écarts de format avant cette passe : pas reformatés en entier, pour garder un diff ciblé.
- `rojo build` sur default.project.json et hub.project.json : OK.

Non exécuté : selene (le std Roblox ne se télécharge pas : « error when getting API dump ») ; Lune (pas de runner autonome pour ces tests) ; AnalyticsService réel (coupé en Studio et en tests, par construction).

À tester dans Studio : voir `A_FAIRE_UTILISATEUR.md`, section « 0unvicies ».

## Passe « éclosion 3D + animations » (2026-12-11, branche claude/jeu1-eclosion-3d)

Outils installés par `scripts/setup-roblox-toolchain.sh` (branche main) dans `~/.roblox-tools/bin`, réellement lancés :
- `lune run tests/hatch3d.luau` (depuis roblox/) : 134 réussis, 0 échoué (plancher d'animation inclus) ; `python3 roblox/tests/run_hatch3d.py` (lupa) : idem.
- `lune run roblox/tests/run.luau` (depuis la racine) et `python3 roblox/tools/run_tests.py` : 5532 réussis, 3 échoués (une passe lupa sur trois a touché le garde-fou « 20 s de temps réel » du scénario territoires, lot 4, relancée sans erreur : lenteur machine), tous antérieurs et hors thème (Relance ×2, Alarme du nid).
- `python3 roblox/tools/check.py` : 9 problèmes, tous antérieurs : 4 modules (CastleHall, GuardAI, Heist, ZoneIntro) absents du manifeste de `build_place.py` (× 2 places) et le test Alarme du nid.
- `rojo build default.project.json` : OK. `stylua --check` : OK sur les fichiers nouveaux ; écarts antérieurs dans des dizaines de fichiers du dépôt (non reformatés pour ne pas noyer le diff). `selene` : non exécutable (std roblox : API dump non téléchargeable ici).

## Passe « lot 25 ENV : environnement vivant » (2026-12-12)

Réellement lancés (lupa installé dans la session ; stylua, selene, rojo, Lune absents : **non exécutés**) :
- `python3 roblox/tests/run_envanim.py` : 58 réussis, 0 échec. `python3 roblox/tests/run_envanim.py --mutants` : 6 mutants sur 6 tués (remise en place, plafonds objets / anneaux / émetteurs, drapeau `enabled`, pause `EnvAnimOff`).
- `python3 roblox/tools/run_tests.py` (suite complète, 5 min 8 s) : 6149 réussis, 0 échoué.
- `python3 roblox/tools/check.py` et `python3 roblox/tools/build_place.py` : voir le rapport de la mission (relancés après la dernière modification).
- Non testé : rendu et fluidité dans Studio, sens réel du défilement de la Texture d'eau (hypothèse U = X local, V = Z local).

## Passe « lot 26 : regard des pets, cibles tactiles, infobulles » (2026-12-12)

Réellement lancés (lupa ; stylua, selene, rojo, Lune absents : **non exécutés**) :
- `python3 roblox/tests/run_lot26.py` : 73 réussis, 0 échec. Mutants faits à la main (copie de travail) : remise exacte (EPS = 0), plafond retiré, flag coupé ignoré, premier appui de « Passer » ignoré : tous détectés.
- `python3 roblox/tools/run_tests.py` (suite complète, 269 s) : 6279 réussis, 0 échoué (un premier passage avait trouvé une régression `BattleUi` / lot12b, corrigée puis tout relancé).
- `python3 roblox/tools/check.py` : aucun problème ; `python3 roblox/tools/build_place.py` relancé après la dernière modification de code.
- Non testé : rendu dans Studio (rotation des pets, sens du lacet sur les modèles Blender, taille réelle des boutons au doigt, infobulles à l'écran).

## Relu seulement (à confirmer dans Studio)
- Lot graphismes (lumière unifiée, sol, arbres, LOD) : `python3 roblox/tests/run_graphics.py` (54 assertions : palettes, styles d'arbres, plan du sol, budgets, bout en bout dans le vrai Main) **exécuté avec lupa** ; aucun rendu vu. Le LOD client (`LightLod.client.lua`) n'est pas exécuté par le runtime factice.


- Révélation, carrousel, style glossy, icônes de richesse, bannières : exécutés de bout en bout (client et serveur) dans le runtime factice et comptés (objets créés = coût annoncé), mais l'aspect réel, les tailles à l'écran et la fluidité sur téléphone ne sont pas vus.

- Démarrage hub et partie : exécutés dans un runtime factice (`tests/FakeRuntime.lua`), pas dans Roblox : proxies universels, pas de physique ni de rendu ; les vrais services (DataStore, MemoryStore, TeleportService, Players) ne sont que simulés.

- Hub et parties : la logique (`Party`) est testée avec un faux TeleportService ; `Hub.server`, `HubWorld`, `HubClient` (zones, MemoryStore, GetFriendsAsync, TeleportAsync réels) ne sont que relus. `ReserveServerAsync` et `TeleportOptions.ReservedServerAccessCode` sont dépréciés dans le dump de l'API et limités à une expérience : voir CHANGELOG.
- Interface : `Layout` testé sur 10 écrans, mais l'affichage réel (UIScale, insets de sécurité, boutons) n'est pas vu.
- Carte : le décor est exécuté avec un Roblox factice (pas d'erreur d'exécution, compte de Parts exact), pas rendu. StreamingEnabled non éprouvé avec les scripts clients.

- Mode « Studio sans accès API » : la reconnaissance du message est testée (`Diag`) ; le basculement en mode mémoire dans `Data` n'est que relu.
- Apparences d'œufs du code (`EggFx`) : données testées (distinctes, plafonds) ; le rendu (anneau, coque scintillante, particules, performance à 10 joueurs) est à voir dans Studio.
- Carte d'objectif (HUD) : le texte et la progression (`Config.objective`) sont testés ; la mise en page (téléphone, chevauchement avec la bannière d'événement) est à voir dans Studio.
- Économie : la simulation est un modèle (joueur-robot sans vol, quêtes, événements ni renaissance), pas un test de jeu réel.

- Modèles d'œufs : le chargement réel (`InsertService:LoadAsset`), la disponibilité et l'autorisation des 5 IDs, l'aspect et l'échelle des modèles, le comportement avec les animations de saut/tremblement ; seuls le module `Assets` (chargeur factice) et la configuration sont testés. `dressEgg` (Builder) n'est que relu et vérifié contre le dump de l'API.

- Cinématiques : application des plans à la caméra, interface (barres, légende, boutons), restitution de la caméra en conditions réelles (mort, attaque, déconnexion), position des ancres dans le vrai monde ; seules la logique (`Cinema`), les définitions et la configuration sont testées.
- Animations : application aux objets Roblox (œufs, visages des pets, barrières, confettis, FOV, menus) ; seules les courbes, le garde-fou et la configuration sont testées.
- Énigme des runes : prompts, symboles locaux, panneau d'énoncé, validation et récompense (la logique de génération de l'énigme est testée, pas le câblage Roblox).
- Rendu : éclairage, bloom, couleurs, matériaux, SurfaceGui des panneaux, Fire des torches, placement des modèles sur les pads.
- Animations locales : pop-in des pets (`ScaleTo`), onde de choc, œuf volant, rayures du tapis, œuf qui blanchit.
- Sauvegarde : verrou de session, migration de version, nouvelles tentatives, libération du verrou à la sortie.
- Anti-triche : `PromptButtonHoldBegan` côté serveur, contrôle de vitesse.

## Passe « suivis : LogLine, client hors Studio, robot sans boucle » (2026-12-12, branche claude/followups-3e0d3f)

- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : ✅ aucun problème (code de sortie 0).
- `python3 roblox/tools/run_tests.py` : 6276 réussis, 0 échoué (280 s ; base 6261 + 15).
- `python3 roblox/tests/run_debuglog.py` : 29 réussis ; `python3 roblox/tools/sim_economy.py rythme 480 15` et `proj 48 10` lancés (mesures dans CHANGELOG).
- stylua, selene, rojo, Lune : non lancés dans cette passe.
- Non vu dans Studio : warn `[Module]` et anti-répétition dans la Sortie, absence de l'étiquette chez un vrai joueur.

## Passe « sortie allégée (DebugLog) + catalogue unique ShopData » (2026-12-12)

Réellement lancés (lupa ; stylua, selene, rojo, Lune non lancés dans cette passe) :
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : ✅ aucun problème (tests inclus, code de sortie 0).
- `python3 roblox/tools/run_tests.py` : 6335 réussis, 0 échoué (349 s ; base 6319 + 14 DebugLog + 2 ShopData).
- `python3 roblox/tests/run_debuglog.py` : 14 réussis ; `run_shop.py` : 120 réussis ; `run_lot16.py` : 62 réussis.
- Non testé dans Studio : affichage réel de la Sortie en Studio (journal actif) et sur un serveur en ligne (journal muet).

## Passe « polish diagnostic » (2026-12-12, branche claude/polish-debug-k7q3)

- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : ✅ aucun problème (code de sortie 0).
- `python3 roblox/tools/run_tests.py` (copie figée des sources) : 6260 réussis, 0 échoué (306 s).
- Non vu dans Studio : étiquette « Blender N/M » absente en ligne, présente en Studio ; format des warn `[Module] message` et anti-répétition.

## Passe « fiabilité serveur » (2026-12-12, branche claude/server-reliab-k7q2)

Réellement lancés (lupa ; stylua, selene, rojo, Lune absents : `scripts/setup-roblox-toolchain.sh` compile depuis les sources, interrompu après 110 s : **non exécutés**) :
- `python3 roblox/tests/run_fiabilite_serveur.py` : 23 réussis, 0 échec ; contre l'ancien Main/Data (copie c101e4c) : 15 échecs sur 23 (les tests détectent les défauts).
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : ✅ aucun problème.
- `python3 roblox/tools/run_tests.py` (suite complète, ≈ 5 min) : 6347 réussis, 0 échoué.

## Passe « suites perf et rythme » (2026-12-13, branche claude/followups2-k7q2)

Réellement lancés (lupa ; stylua, selene, rojo, Lune, luau-analyze absents de la session : **non exécutés**) :
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : ✅ aucun problème (après la dernière modification).
- `python3 roblox/tools/run_tests.py` sur une copie figée des sources (≈ 5 min 20 s) : 6361 réussis, 0 échoué (base 6347 : +14 vérifications LOD, EggTimer, e2e eggaura). Un passage intermédiaire avait 1 échec (règle « ancien robot plus lent sur chaque graine » : égalité sur la graine 7), règle reformulée (jamais plus rapide, médiane plus lente) puis tout relancé.
- `python3 roblox/tests/run_eggaura.py` : 32 réussis ; dans le vrai Main (runtime factice), le texte du compte à rebours d'un œuf posé est écrit une fois en 6 s (« 🥚 20s  🛡 ») au lieu de 6.
- Non testé : rendu dans Studio (texte client du compte à rebours, rotation des halos à distance, halo d'un œuf porté).

## Correctifs audit 2, défauts mineurs (2026-12-13, branche `claude/audit2-fix-k7q3`)
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : ✅ aucun problème détecté.
- `python3 roblox/tools/run_tests.py` : 6375 réussis, 0 échoué (base 6361 + 14). Lancés aussi seuls : run_lot14, run_trade, run_housedecor, run_season (0 échec). Le test saveFail (trade) échoue bien avec l'ancien code (vérifié).
- Rien n'a été lancé dans Roblox Studio.

## Suites perf et rythme 3 (2026-12-13, branche `claude/followups3-k7q2`)
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : ✅ aucun problème détecté (après la dernière modification de code).
- `python3 roblox/tools/run_tests.py` sur une copie figée des sources (370 s) : 6386 réussis, 0 échoué (base 6375 + 11 : incText / incKey, e2e couveuse, e2e étiquette dès la pose, rythme avec activités sur 20 graines). Un passage intermédiaire de `run_activities.py` avait 1 échec (test incKey mal posé : 120 et 119 s sont dans la même minute), test corrigé (61 -> 60 s) puis tout relancé.
- `python3 roblox/tests/run_activities.py` : 93 réussis ; `python3 roblox/tests/run_eggaura.py` : 33 réussis.
- stylua, selene, rojo, Lune, luau-analyze : absents de la session, **non exécutés**. Rien n'a été lancé dans Roblox Studio.

## Lot 27 : retour de test Studio (2026-12-13, branche `worktree-agent-af9e9fc74735c1e7d`)
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : ✅ aucun problème détecté (après la dernière modification de code).
- `python3 roblox/tools/run_tests.py` (313 s) : 6421 réussis, 0 échoué (dont `tests/lot27.luau` : 26 assertions ; `run_lot27.py`, `run_volgardes.py` : 0 échec).
- stylua, selene, rojo, Lune : absents de la session, **non exécutés**. Rien n'a été lancé dans Roblox Studio.
## Passe « refonte v3 de l'interface » (2026-12-13, branche worktree-agent-af749b5d4701904ae)

Réellement lancés (lupa ; stylua, selene, rojo, Lune non exécutés dans cette passe) :
- `python3 roblox/tests/run_refonte_ui.py` : règles pures de l'interface (plafonds de texte, bandeau, file de notifications, rail, étiquettes 3D, calendrier 7 cases, missions) : 0 échec.
- `python3 roblox/tools/run_tests.py` (suite complète) : 6453 réussis, 0 échoué.
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : voir le rapport de la mission.
- Non testé : rendu réel dans Studio (tailles d'écran, étiquettes 3D, bandeau, rail) ; voir `A_FAIRE_UTILISATEUR.md` §0octodecies.

## Retour Studio « interface 6,5/10 » (2026-12-14, branche worktree-agent-a196bb9c659f9d643)
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : ✅ aucun problème détecté (après la dernière modification de code).
- `python3 roblox/tools/run_tests.py` (355 s) : 6586 réussis, 0 échoué (dont `tests/retour_studio.luau` via `run_retour_studio.py` : 37 assertions, 0 échec).
- L'étiquette « Blender N/M » n'existe plus, ni en ligne ni en Studio (remplace la remarque de la passe DebugLog ci-dessus).
- stylua, selene, rojo, Lune : non exécutés. Rien n'a été lancé dans Roblox Studio (voir `A_FAIRE_UTILISATEUR.md` §0novodecies).

## UI adaptative par appareil et sobriété au départ (2026-12-14, branche worktree-agent-a447f65e003bdbc89)
- Tag de sauvegarde : `backup/jeu3-ui-adaptatif-2026-12-14`.
- `python3 roblox/tests/run_ui_adaptatif.py` : 30 assertions, 0 échec ; affiche l'audit chiffré avant / après sur 8 écrans (360x640, 640x360, 667x375, 844x390 à encoche, 1024x768, 1366x768, 1920x1080, console 1920x1080), zone sûre comprise (barre Roblox 58 px, encoche 47 px, barre d'accueil 21 px). Branché dans `tests/run.luau` (donc lancé par `check.py`).
- Également relancés seuls : `run_refonte_ui.py` (56/0), `run_retour_studio.py` (37/0), `run_lot26.py` (73/0), `run_uistyle.py` (45/0), `run_onboarding.py` (75/0), `run_tour.py` (60/0).
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` (367 s, tests compris) après la dernière modification : ✅ « Aucun problème détecté ».
- Chaîne d'outils installée (`scripts/setup-roblox-toolchain.sh` : stylua, selene, lune, rojo dans ~/.roblox-tools) : `rojo build default.project.json` et `rojo build hub.project.json` : construits sans erreur ; `stylua --check` sur les fichiers touchés : seules restent les différences déjà présentes avant la mission (fichiers non reformatés exprès pour éviter les conflits avec les autres agents) ; `selene` : non exécuté, il n'a pas pu télécharger le dump de l'API Roblox (réseau) ; Lune installé mais suite non relancée avec lui (lupa utilisé).
- Non vérifiable hors Studio : tailles réelles des coins du joystick et du saut (estimées 150 x 150 / 180 x 220 px), valeurs exactes de `gui.AbsoluteSize` avec CoreUISafeInsets sur chaque appareil, rendu des polices, UIGridLayout du rail en barre horizontale, rotation à chaud, manette sur console. Voir `A_FAIRE_UTILISATEUR.md` §0vicies.
## Passe « économie et finalité » (2026-12-16)

Réellement lancés :
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : « Aucun problème détecté » (135 fichiers, 532 chemins require ; avertissements de locaux inutilisés antérieurs : dexTop, padCFrame), tests de logique inclus et réussis.
- `python3 roblox/tests/run_economie_fin.py` : 28 réussis, 0 échec ; murs par graine x2,8 à x3,5.
- `python3 roblox/tools/sim_economy.py jeu` et `fin 25 5` (avant sur le tag `backup/jeu3-eco-2026-12-14`, puis après) : chiffres dans `audit/ECONOMIE_FINALITE.md`.
- `rojo build` de `default`, `game` et `hub.project.json` : OK.
- `stylua --check` sur les 6 fichiers touchés : des écarts, mais ils existaient déjà avant la passe (fichiers jamais formatés) ; non reformatés.
- `selene` : non exécutable (dump de l'API Roblox non téléchargeable).
- `lune run tests/economie_fin.luau` : ne produit aucune sortie (le test attend l'environnement `script`/`require` fourni par le runner lupa). Ce n'est donc pas une validation : le runner lupa fait foi.
- Non fait : playtest Studio (œuf Rare puis Épique offert, Grand Index, Blason).
## Calendrier visuel (2026-12-14, branche worktree-agent-acb2f29cf3fef552e)
- Tag de sauvegarde avant intervention : `backup/jeu3-calendrier-2026-12-14`.
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : ✅ aucun problème détecté (relancés après la dernière modification de code ; les « ! » listés sont antérieurs : actions de combat appelées par BattleUi, `dexTop`, `padCFrame`).
- `python3 roblox/tests/run_calendrier_visuel.py` : 51 réussis, 0 échec (modèle pur + rendu factice à 532 / 487 px, avec et sans icônes, 16 cas). Mutant fait à la main (pastille d'état remontée de 10 px) : chevauchement détecté.
- `run_refonte_ui.py` (56), `run_retour_studio.py` (37), `run_vague1.py` (46), `run_agenda.py` (43) : 0 échec.
- `stylua` 2.7.0 (installé par `scripts/setup-roblox-toolchain.sh` dans `~/.roblox-tools/bin`) : **exécuté** sur les 3 fichiers nouveaux (`CalendarView.lua`, `CalendarUi.lua`, `tests/calendrier_visuel.luau`), formatés puis `stylua --check` OK. Les autres fichiers ne sont pas reformatés (diff limité).
- `selene` 0.33.0 : **lancé, échec** « failed to collect roblox standard library: error when getting API dump » (dump de l'API non téléchargeable ici). Rojo, Lune : non installés (script d'installation interrompu à 300 s), **non exécutés**.
- Non testé : rendu réel dans Studio (polices, images d'œufs et de pets, pulsation, tailles au doigt) : voir `A_FAIRE_UTILISATEUR.md` §0vicies.

## Passe « UI adaptative 2 : rail lisible, commandes tactiles réelles, écrans plein écran » (2026-12-16, branche worktree-agent-a67b43b477d74a479)
- Tag de sauvegarde avant intervention : `backup/jeu3-ui2-20261216`.
- `python3 roblox/tests/run_ui_adaptatif.py` : **47 réussis, 0 échec** (30 avant). Mutants faits à la main dans une copie de travail (fenêtre téléphone 80 % x 85 %, inventaire d'échange qui recouvre la consigne, nom de l'éclosion à 24 px + bouton déplacé, étiquette du rail centrée sur le premier bouton, joystick dynamique traité comme mesuré) : **5 sur 5 détectés**.
- `run_uistyle.py` (45, deux contrôles mis à jour : onglets à 12 px ; BattleUi reçoit UiStyle injecté sans le requérir), `run_battlelayout.py` (151), `run_trade.py` (108), `run_hatch3d.py` (137), `run_refonte_ui.py` (56), `run_vague1.py` (46), `run_retour_studio.py` (37), `run_lot26.py` (73) : 0 échec.
- `python3 roblox/tools/run_tests.py` (suite complète, 400 s) : **6783 réussis, 0 échoué**.
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : relancés après la dernière modification de code : **« Aucun problème détecté »** (les « ! » listés sont antérieurs : API de téléportation, actions envoyées via `fire` de BattleUi).
- `rojo build default.project.json` (rojo de `~/.roblox-tools/bin`) : **exécuté, OK**.
- `stylua --check` : exécuté sur les 6 fichiers touchés ; écarts surtout ANTÉRIEURS (lignes longues et tables sur une ligne, style du dépôt), et quelques lignes longues du nouveau code alignées sur ce style ; non reformaté (consigne : pas de reformatage de fichier entier). Hatch3D.lua : conforme.
- `selene` : lancé, échec « failed to collect roblox standard library » (dump de l'API non téléchargeable ici) : non exécuté.
- Non testé : rendu réel dans Studio et au doigt (étiquette au toucher long, ordre réel InputEnded / Activated, position réelle du TouchGui sur appareil, défilement imbriqué de l'arène et de l'échange, légende d'éclosion sous l'encoche) : voir `A_FAIRE_UTILISATEUR.md` §0unvicies.

## Passe « monde 3 : hub, budget de Parts, muret du plateau, zones hors carte » (2026-12-16)

| Commande | Résultat |
|---|---|
| `git tag backup/jeu3-monde3-2026-12-16` | Exécuté avant les modifications. |
| `python3 roblox/tests/run_carte.py` | **Exécuté : 47 réussis, 0 échec** (24 avant la passe). Test de mutation : piédestaux réactivés, dossier CastleRun retiré, pas japonais remontés à 0,5, poteaux du panneau retirés, ouverture de la cascade fermée : 5 contrôles échouent comme prévu. |
| `python3 roblox/tools/run_tests.py` | **Exécuté : 6789 réussis, 0 échec.** Une première exécution avait trouvé 2 échecs (masquage des domaines : la caméra lue à chaque tour faisait échouer le tour) ; corrigé (caméra lue seulement en mode Scriptable), puis relancé. |
| `python3 roblox/tools/build_place.py` | Exécuté après la dernière modification de code (ChipeOeufs.rbxlx, Hub.rbxlx). |
| `python3 roblox/tools/check.py` | **Exécuté après la correction : « Aucun problème détecté ».** (La première exécution signalait 1 problème : les 2 tests en échec ci-dessus.) |
| stylua, selene, rojo, Lune, luau-analyze | **Non exécutés** : absents de l'environnement (`which` ne trouve aucun d'eux). |
| Playtest Studio | **Non fait** : rendu du hub, muret, masquage des salles du Château et cinématique sont seulement relus (scénarios dans `A_FAIRE_UTILISATEUR.md`). |

## Passe « décor 4 : ponts propres, identité de chaque zone » (2026-12-16)

| Commande | Résultat |
|---|---|
| `git tag backup/jeu3-decor4-2026-12-16` | Exécuté avant les modifications. |
| `python3 roblox/tests/run_carte.py` | **Exécuté : 65 réussis, 0 échec** (47 avant la passe). Mutation faite à la main (planches à jeu négatif, lisses au ras des poteaux) : 3 contrôles échouent comme prévu (ponts de la carte, pont du hub, z-fighting du hub), puis fichier restauré. |
| `run_decor.py`, `run_graphics.py`, `run_monde.py`, `run_envanim.py`, `run_modeles.py`, `run_textures.py`, `run_garde_echelle.py` | **Exécutés : 0 échec** (90, 54, 60, 58, 139, 33, 75 réussis). Pic de Parts du test bout en bout : 2 685 avec 5 joueurs (2 366 avant), plafond 7 000. |
| `python3 roblox/tools/build_place.py` | Exécuté après la dernière modification de code (ChipeOeufs.rbxlx, Hub.rbxlx ; BridgeKit et ZoneDecor ajoutés à la liste SHARED). |
| `python3 roblox/tools/check.py` | **Exécuté : « Aucun problème détecté »** (7 min 38 s, suite complète comprise). |
| stylua, selene, rojo, Lune, luau-analyze | **Non exécutés** : absents de l'environnement (`which` ne trouve aucun d'eux). |
| Playtest Studio | **Non fait** : rendu des ponts et des zones seulement relu et mesuré sur les plans (scénarios dans `A_FAIRE_UTILISATEUR.md`). |

## Passe « retours Studio 4 : interface (icônes dessinées, améliorations, pets, œufs de boutique, unités) » (2026-12-17)

Exécuté (commande lancée, résultat observé) :
- `python3 roblox/tests/run_retours4_ui.py` (nouveau, 42 assertions) : premier passage 8 échecs (forme « stop » et « user » hors du cadre, test trop large sur les signes de texte, recherche d'enfant du test, retour d'achat jamais affiché parce que l'état précédent du runtime factice est la même table que le nouveau : le niveau est maintenant figé au clic, notification prioritaire) ; corrigés : 42 réussies, 0 échec.
- Mutants à la main : `buyUp` envoyé avec une mauvaise clé -> 4 échecs (achat, toast, refus, source) ; `unitWords` débranché de `safeText` -> 3 échecs. Fichiers restaurés (comparaison octet par octet).
- Suites seules après les changements : menus_v4 (30), retour_studio (37), evolveui (90), protections (58), lot26 (73), ui_adaptatif (47), refonte_ui (56), lot20 (73), lot18 (49), agenda (43) : 0 échec. Avant correction : menus_v4 (UiKit absent de `build_place.py`), lot20 (nouvelles fonctions placées dans le bloc vérifié du classement des pets), agenda (libellé « 📆 Agenda » attendu) : corrigés.
- `python3 roblox/tools/build_place.py` puis `python3 roblox/tools/check.py` : 1er passage 1 échec (le test agenda ci-dessus) ; après correction : « ✅ Aucun problème détecté » (6 min 27 s, tests lupa compris).
- `stylua` (2.7.0) appliqué aux 4 nouveaux fichiers (`UiKit.lua`, `UiIcons.lua`, `PetCards.lua`, `tests/retours4_ui.luau`) : `--check` OK. Fichiers existants touchés : même nombre de blocs d'écart qu'au commit précédent (pas reformatés en entier).
- `rojo build default.project.json` (7.7.1) : OK.

Non exécuté : selene (« failed to collect roblox standard library », dump de l'API non téléchargeable) ; Lune (tests par lupa) ; rendu réel des icônes dessinées, du ViewportFrame des œufs, des cartes sur téléphone (Studio requis).
## Passe « retours Studio 4 : choix du combat, animations non bloquantes, arène, récompenses, IA, éclosion » (2026-12-17)

| Commande | Résultat |
|---|---|
| `git tag backup/jeu3-retours4-combat-2026-12-17` | Exécuté avant les modifications. |
| `python3 roblox/tests/run_ia_combat.py` | **Exécuté : 19 réussis, 0 échec** (équité, déterminisme, actions jamais absurdes, difficulté miroir, paliers de la tour comparés à l'IA historique, contre un joueur simulé « humain » à 30 % d'écarts). |
| `python3 roblox/tests/run_retours4.py` | **Exécuté : 32 réussis, 0 échec** (règle des récompenses, menu des combats et disposition téléphone, bouton Attaque actif à chaque appui pendant les animations via FakeRuntime, budget d'instances de l'arène, révélation d'éclosion, gardes). |
| `run_battlelayout`, `run_lot10`, `run_lot13`, `run_combat_anim`, `run_mobs` | **Exécutés : 0 échec** (152, 113, 135, 57, 72 réussis ; 3 attentes mises à jour : Passer dès le 1er combat, tap d'intro ignoré avant 0,3 s, saisons PvP en minutes de revenu). |
| `python3 roblox/tools/sim_economy.py jeu 300 10` et `fin 25 5` | **Exécutés : sorties identiques à la référence** (1er Épique 6 min 06, Index 24 min 02 / 8,1 h / 4,0 j / 14,0 j). Courbe figée respectée. |
| `python3 roblox/tools/build_place.py` | Exécuté après la dernière modification de code. |
| `python3 roblox/tools/check.py` | **Exécuté : « Aucun problème détecté »** (6 min 44 s, suite complète comprise). |
| `rojo build default.project.json` | **Exécuté : construit sans erreur** (rojo de `~/.roblox-tools/bin`). |
| `stylua --check` | **Exécuté** : les fichiers touchés avaient déjà des écarts de format avant la passe ; ils en gagnent 1 à 4 lignes (lignes longues de tables), aucun fichier reformaté en masse pour ne pas gêner les autres agents. |
| `selene src` | **Échec de l'outil** : « Could not collect standard library … API dump » (réseau), comme aux passes précédentes. |
| Lune, luau-analyze | Non exécutés (Lune : échec préexistant de la suite sous Lune ; luau-analyze absent). |
| Playtest Studio | **Non fait** : menu, arène, IA ressentie, éclosion et gardes seulement testés en logique et relus (scénarios dans `A_FAIRE_UTILISATEUR.md`, section 0tervicies). |

## 2026-12-17 : publication privée (commit ef76a03)
- `check.py` vert ; `run_tests.py` (lupa) vert, 7075 réussis, 0 échoué ; rojo 7.8.0 : game et hub construits.
- `lune run roblox/tests/run.luau` : échec, identique à la note du 16/12 (faux runtime, `OnServerEvent` nil, ligne 352). Préexistant, non corrigé.
- `stylua --check` : 153 fichiers avec écarts (base historique), non bloquant.
- Publié EN PRIVÉ via Open Cloud : partie 87012762353093 -> v73, hub 115261336085924 -> v92. Univers relu : PRIVATE. Aucun passe, produit ni mise en vente touché.
- Tag local `backup/jeu1-20261217`.

## 2026-12-17 : publication privée des identités de menu (commit 9934e1b)
- check.py vert ; run_tests.py 7106 réussis, 0 échoué ; tests identités 31/31 ; QA et sécurité : zéro défaut critique/élevé après correctif d'applyIdentity.
- Publié EN PRIVÉ : partie 87012762353093 -> v74, hub 115261336085924 -> v93. Univers relu : PRIVATE avant et après. Tag backup/jeu1-menus-publie-20261217.
- Lune (`lune run roblox/tests/run.luau`) : toujours en échec préexistant (démarrage réel, faux runtime). Rien vu en Studio.
