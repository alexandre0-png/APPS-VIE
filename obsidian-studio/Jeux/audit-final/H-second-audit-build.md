# H : second audit build / tests / docs (jeu-2-rodeo, HEAD 7df01f6, branche claude/jolly-cannon-w2wx5h)

Lecture seule : aucun fichier du jeu modifié, publish.sh non exécuté.

## 1. Chaîne complète
| Étape | Résultat | Temps |
|---|---|---|
| `tools/run_tests.sh` | 92 fichiers `tests/*.luau`, 0 échec, aucun mot « warn » / « avert » dans la sortie | 38 s |
| `stylua --check src` | propre, aucune sortie | 0,3 s |
| `rojo build default.project.json` | « Built project to audit.rbxlx », aucun avertissement (141 noms d'instances) | 0,02 s |

Remarques : `build/WildRush.rbxl` est versionné (dernier commit 8fd30d1) ; il est reconstruit par publish.sh, donc l'ancienneté n'est pas bloquante (la sortie rojo n'est de toute façon pas identique octet pour octet à chaque build).

## 2. Modules requis au runtime
Méthode : script d'extraction de tous les `require(...)` de `src/` et `tests/` (1 020 occurrences), chaque cible comparée à l'arborescence réelle (≈ 130 modules `.lua`). `default.project.json` expose `src/ReplicatedStorage/WildRush` (tous les modules partagés), `src/ServerScriptService` (WildRushServer + `Services/*`) et `src/StarterPlayer/StarterPlayerScripts` (client + modules UI) : tout fichier présent sur disque est donc dans le build.
- Aucune cible manquante parmi les requires statiques (`script.Parent:WaitForChild("X")`, `"./X"`, `"../src/.../X"`, `Services:WaitForChild("X")`, `Scripts:WaitForChild(name, 10)` côté client : la liste de noms du client correspond à des fichiers existants).
- Les seules sorties « inconnues » sont des faux positifs de mon analyseur : `Assets.Maps.island1_diamond` (donnée, pas un module), chemins `"../../ReplicatedStorage/WildRush/ErrorText"` de MapModel/MissionsModel (tests Lune uniquement, cibles existantes), `./lib/fakeserver` (existe), `IslandMap` / `WildRushLobby` (instances créées à l'exécution par le serveur, pas des modules).
- Modules supprimés : `Boss.lua` et `tests/boss.luau` (commit cb551a3). Aucune référence `require` / WaitForChild restante. Seules mentions : textes de doc (CHANGELOG, PROJECT_STATUS ligne 106 qui le dit explicitement) et chaînes « Boss » comme nom de message réseau / dossier (légitimes). `tools/check_art.sh` supprimé : aucune référence restante dans `tools/`.
- Chemins dynamiques : seul `Scripts:WaitForChild(name, 10)` dans WildRushClient (boucle sur une liste de modules UI : tous présents). Aucun `require` construit par concaténation.
- `Launch.lua` (drapeaux) : 24 appels `Launch.on(...)` ; tous les noms utilisés existent-ils ? `Launch.on` renvoie false pour un nom inconnu (pas d'erreur mais un drapeau mal orthographié resterait silencieusement éteint) : voir §3 la suggestion de test.

## 3. Tests qui passent « pour de mauvaises raisons »
Aucun `-- ignore`, `if false`, test désactivé ou `check(..., true)` trouvé. Points d'attention :
1. **`tests/runtime.luau` ~3610 : « defaite : pas de fin de course observee en 240 s : controle ignore »**. Si le joueur passif ne perd jamais, les 4 vérifications (raison = Obstacle, offre Revive ProductId 3740428299, attente de 10 s, annonce de 10 s) sont sautées et le test reste vert. Seul vrai contrôle « silencieusement sauté » du dépôt. Suggestion : transformer en `check("defaite observee", offerAt and endedAt)` ; si la piste est devenue trop clémente, c'est un vrai signal.
2. **runtime.luau:818** : libellé « (obstacle/chute) » ; la vérification accepte `Obstacle` ou `Missed`, donc un joueur passif qui ne saute pas peut finir sur un obstacle sans jamais tester `Missed` ici ; `Missed` est couvert par `flight.luau`, runtime scénario 6d et `robustesse.luau:165` (piste vide, saut libre) : couverture suffisante.
3. **`animrig.luau:336`** : si `tests/data/voxel_v1_parts.json` est illisible, simple `print` et le contrôle des noms de pièces est sauté sans échec (le fichier est présent aujourd'hui et couvert par `assetgauge.luau`).
4. `pcall` : tous légitimes. `hubzoo:358` et `zoohostile` vérifient `ok` (non avalés) ; `syntax.luau` compte les erreurs ; `runtime.luau:5090` vérifie `okBuild`. `finalfix`/`runtime`/`fakeserver` passent `pcall` dans l'environnement du mock, sans masquer d'erreur : le test final `#warnings == 0` (runtime:823) attrape les erreurs Heartbeat.
5. Mocks : `tests/lib/fakeserver.luau` (821 lignes, nouveau) et le faux client de `runtime.luau` émulent l'API Roblox ; pas de mock qui retourne systématiquement vrai. Limite générale connue : jamais testé dans un vrai Studio.

### Contrôles supprimés depuis d9dcb1d (477 commits, 41 fichiers de tests touchés ; +1 068 `check`/`assert` ajoutés, ~255 retirés)
- Fichiers supprimés : `tests/boss.luau` (Boss.lua mort, remplacé par LionBoss ; `lionboss.luau` contient 23 mentions d'esquive/dodge). **Perte : le test « esquive toujours possible » (120 graines × 8 vagues × 23 positions avec la vraie physique latérale `Rules.stepLateral`) n'a plus d'équivalent exact pour les charges du Lion** ; à vérifier que lionboss.luau couvre bien l'esquive avec marge de réaction (voir recommandation).
- Assertions retirées par fonctionnalité volontairement supprimée : lasso/apprivoisement (gestes appui long, TameTime, lassoCheck : ~35 contrôles), ancien tutoriel en 14 étapes (~60 contrôles, remplacés par `tutorialcourse.luau` / `guide.luau` à 3 étapes), pièces au sol, bonus de distance, `ZooBonus*`, `Reward` des animaux, revive 25 s → 10 s.
- **Couverture potentiellement perdue (non retrouvée dans un autre test) :**
  - « couloir de jeu = moitié du sol (35) », « zéro décor / pièce de décor dans le couloir de jeu (arêtes à 36+ studs) », « plans 1 et 2 : aucun chevauchement », « dalles de sol plates (≤ 12 cm) », `groundY` continu : supprimés avec le décor v3 (falaises) ; vérifier que `detailsref.luau` / `canyon.luau` couvrent le nouveau couloir de 6 voies × 8 studs (48) : à confirmer.
  - « la course se termine en moins de 120 s sans pilotage » : reste (runtime:818) mais élargi.
  - « fin : trois boutons REJOUER / HUB / MONTURE + ZOO » : MONTURE/ZOO masqués par `Launch.END_BUTTONS_EXTRA = false`, test remplacé par `hudsizes`/`clientlocals`. OK.
  - « savane = heure dorée (16.2), canyon violet = crépuscule, neige = 10.0 » : retiré de `environment.luau` ; l'éclairage change (RenderDiag, LightingProfiles) : couverture à vérifier.
  - Pas de test dédié vérifiant que **chaque nom de drapeau passé à `Launch.on(...)` existe dans `Launch.Flags`** (une faute de frappe éteint silencieusement la fonction). À ajouter (5 lignes) dans `clientlocals.luau`.
- Jugement : la perte est surtout du code mort assumé ; deux zones à confirmer (esquive du Lion, géométrie du couloir v3).

## 4. Cohérence des docs
`PROJECT_STATUS.md` (137 l.) : en-tête « mis à jour d'après claude/jeu2-lot6 », liste « 85 fichiers Lune » (réel : 92) ; **ne mentionne pas** : drapeaux `Launch` (13 drapeaux, DIAGNOSTICS = true), tutoriel minimal à 3 étapes (la section « Étape 1 ... fermeture » parle encore de « saut-lasso, canon de départ »), hub = zoo visible (section « Zoo-bateau » parle encore de « vue 3D ou du haut, départ depuis le bateau »), RenderDiag / HubDiag / AssetGauge, AnimLod, RideSmooth. Seule la règle « rater = perdre » est bien présente (ligne 94). La ligne « Reste à valider » cite encore « lasso ».
`SUIVI-GLOBAL.md` : « HEAD 342a65a », « versions privées jusqu'à la v90 », aucune mention des drapeaux Launch, du tutoriel minimal, du hub = zoo, de AssetGauge/diagnostics ni de « rater = perdre ». « Ressenti de course : lasso fiabilisé... » obsolète.
`A-TESTER-STUDIO.md` : point 1 « HUD (PIÈCES, SAISON) » faux (SEASON_COUNTER = false) ; point 3 « maintiens en l'air... haut = saut, maintenir = lasso » faux (Guide : « Espace : saute. En l'air, Espace : lasso » ; tactile glisser vers le haut puis touche) et « raté = chute puis écran de fin » (maintenant : défaite Missed + offre Continuer 10 s) ; deux points numérotés « 11 » ; point 10 dit « course d'environ 200 m » (OK, `TutorialCourse.LENGTH = 200`) mais « 3 bulles » (OK) ; aucun point sur hub/zoo visible ni sur les lignes de diagnostic.

### Corrections exactes proposées
**PROJECT_STATUS.md**
- Ligne 3 : remplacer « Mise à jour d'après le code de la branche `claude/jeu2-lot6` (base `claude/jolly-cannon-w2wx5h`). » par « Mise à jour d'après la branche `claude/jolly-cannon-w2wx5h` (HEAD 7df01f6). »
- Ligne « Tests » : « 85 fichiers Lune » → « 92 fichiers Lune ».
- Ajouter dans « État actuel » : « **Interface de sortie (nettoyage client)** : `Launch.lua` regroupe 12 drapeaux d'interface à `false` (PHOTO, ANGER_BAR, SEASON_COUNTER, NO_TARGET_BANNER, DISCOVERY_ZOOM, ZOO_TABS_ADVANCED, MISSIONS_WEEKLY, ACHIEVEMENTS, END_BUTTONS_EXTRA, BOSS_LINE_PERMANENT, SOON_ITEMS, PURCHASE_BANNERS_IN_MISSIONS) et `DIAGNOSTICS = true` (lignes `[RenderDiag]`, `[HubDiag]`, `[AssetGauge]` dans Output ; à passer à false pour la version finale). Masquage côté client seulement. »
- Ajouter : « **Tutoriel minimal** : 3 étapes (esquiver, sauter puis lasso en l'air, course de 200 m), départ direct en course sur le buffle, bulle unique, PASSER, anciens états migrés comme terminés (`Guide.lua`, `TutorialCourse.lua`). »
- Ajouter : « **Hub = zoo visible** : au retour de course, bateau et enclos à l'échelle, piste, canon et cavalier masqués (`HubZoo`, `HubDiag` signale TRACK_VISIBLE / CANNON_VISIBLE / RIDER_VISIBLE). **Modèles importés** : garde-fou unique `AssetGauge` (taille, facteur d'échelle, pivot, face avant ; refus = forme procédurale, une ligne `[AssetGauge]` par id) ; animaux animés par `AnimLod` (30 rigs max, seuils 90/120/160). »
- Section « Étape 1 ... fermeture » : remplacer « saut-lasso (trajectoire, ciblage, maintien, grâce, chute), canon de départ » par « saut libre et plongeon-lasso en vol (`Flight.lua`) ».
- Section « Zoo-bateau (hub) » : remplacer « vue 3D ou du haut, départ de course depuis le bateau » par « zoo visible au hub, départ de course par JOUER ».

**SUIVI-GLOBAL.md**
- Ligne 3 : « HEAD 342a65a + peaufinage » → « HEAD 7df01f6 » ; « versions privées jusqu'à la v90 » → « (numéro de version publiée : vérifier avant d'écrire) ».
- Ajouter au tableau §1 les lignes : « Nettoyage client | Drapeaux `Launch` (HUD minimal, onglets avancés masqués) ; DIAGNOSTICS = true pour la phase de test », « Tutoriel | minimal à 3 étapes, départ en course », « Hub | zoo visible, RenderDiag/HubDiag », « Modèles | AssetGauge, AnimLod », « Règle de jeu | rater un animal = perdre (offre Continuer 10 s), saut libre ».
- §3 : l'ordre cité (« course, caisses, lasso... ») doit suivre la nouvelle checklist ci-dessous.

**A-TESTER-STUDIO.md** : remplacer par la checklist du §5.

## 5. Checklist Studio ordonnée (à copier dans A-TESTER-STUDIO.md)
Avant : publier en privé, puis ouvrir le jeu dans Studio (ou le client Roblox) avec la fenêtre Output visible. Noter le numéro de version publiée (il apparaît dans les lignes `pv=` du `[HubDiag]`).

1. **Bonne version** : au lancement, cherche dans Output la ligne `WILD RUSH CLIENT READY` puis la première ligne `[HubDiag]` ; note `pv=...`. Si `pv` ne correspond pas à la version que tu viens de publier, tu testes une vieille version : arrête-toi.
2. **Rien en rouge** : toute ligne rouge dans Output (hors `StudioAccessToApisNotAllowed`, normal) est un échec : copie-la.
3. **Hub = zoo** : tu vois le bateau et les enclos à bonne taille, caméra dégagée, pas de piste, canon ni cavalier. Copie les lignes `[HubDiag]` (une toutes les 5 s pendant 20 s). Elles doivent finir par « OK » ou sans code `NO_BOAT`, `BOAT_GIANT`, `BOAT_HIDDEN`, `TRACK_VISIBLE`, `CANNON_VISIBLE`, `RIDER_VISIBLE`.
4. **Tutoriel (profil neuf)** : départ direct en course sur le buffle, une seule bulle courte à la fois ; PASSER en haut à droite termine tout de suite ; au retour le tutoriel ne revient pas.
5. **Course** : le départ est net (pas d'écran beige ou flou), caméra stable, HUD simple (pièces, pas de barre de colère ni compteur de saison). Copie les lignes `[RenderDiag]` du début de course (une à 0,5 s puis toutes les 5 s pendant 30 s) ; si le verdict n'est pas « OK », garde le code tel quel.
6. **Sauter et lasso** : saute (Espace / glisser vers le haut / A), puis en l'air relance la même commande pour viser un animal : ça marche si un cercle jaune puis une corde apparaissent et que « capturé » s'affiche.
7. **Règle « rater = perdre »** : saute sans animal à portée : tu perds (offre « Continuer ? » 10 s). Une capture ne fait jamais perdre.
8. **Modèles importés** : au premier affichage de chaque animal / boss / bateau, copie les lignes `[AssetGauge]` (taille, `fit=`, pivot, `front=`). Un modèle trop gros, qui regarde ailleurs ou « refusé -> forme procédurale » est à signaler avec son id.
9. **Animaux et selle** : le cavalier est assis sur le dos de la monture, les animaux lointains restent animés, pas de saccade.
10. **Zoo et boutique** : CONSTRUIRE un enclos, ENCAISSER ; la boutique s'ouvre avec ses aperçus 3D ; n'achète rien en vrai.
11. **Carte, boss et missions** : la carte se lit, un boss (niveau 3 à 5) donne sa récompense une seule fois.
12. **Comment savoir si ça marche** : tout est bon si, en une partie complète, tu n'as ni ligne rouge, ni code d'alerte dans `[RenderDiag]` / `[HubDiag]`, ni « refusé » dans `[AssetGauge]`. Sinon colle-moi les lignes concernées avec la version publiée.

À faire avant la version finale (pas pour ce test) : passer `Launch.Flags.DIAGNOSTICS` à `false`.

## Recommandations avant publication privée
1. Rendre le contrôle « defaite observee en 240 s » strict (runtime.luau ~3610) ou le laisser en connaissance de cause.
2. Ajouter un test de couverture des noms de drapeaux `Launch.on(...)`.
3. Vérifier la couverture de l'esquive du Lion (lionboss.luau) et du couloir v3 (detailsref/canyon).
4. Mettre à jour les 3 docs avec les textes ci-dessus.
5. Rien ne bloque la publication privée : tests, stylua, rojo verts ; publish.sh reconstruit le build et refuse un univers non privé.
