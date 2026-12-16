# Nettoyage du code : inventaire du code mort (2026-12-16)

Demande du propriétaire : « Vérifie tout le code et supprime ce qui est inutile », sans changer le comportement du jeu.
Sauvegarde : tag `backup/jeu3-nettoyage-2026-12-16` (état avant toute suppression). Rien n'a été vu dans Studio.

## Méthode

1. **Modules** : chaque fichier de `src/` recherché par son nom (require statique, `WaitForChild("Nom")`, `FindFirstChild`, clé `["Nom"]`) dans `src/`, `tests/`, `tools/build_place.py` et `default.project.json`.
2. **Fonctions publiques** (`function M.f(` / `M.f = function`) : nombre d'occurrences de `.f`, `:f`, `"f"` et `["f"]` dans tout `src/` (script dans le bloc-notes, pas versionné). Résultat : 4 fonctions sans aucun appel, 54 appelées seulement par les tests.
3. **Config** : chaque `Config.CLE =` de premier niveau recherché par mot entier dans `src/`, `tests/` et `tools/`. Accès dynamiques vérifiés : aucun `Config[nom]` construit dans `src/` (seuls `Showcase.lua` copie des réglages par `cfg[k]` et `IconKeys.NPC[...]`, sans rapport avec les clés retirées).
4. **Variables locales** : signalées par `check.py` (étape 4).
5. **Actions réseau** : `check.py` liste les actions serveur jamais appelées par `FireServer("nom")`. Chacune a été recherchée sous la forme `fire("nom")` / `o.fire("nom")` (aides de BattleUi et BattleScene).
6. **Branches retirées** (tapis, voyages rapides et portails, mini-carte, musique, boucles d'ambiance, zones d'événement) : recherche de `belt`, `tapis`, `portal`, `portail`, `TRAVEL2`, `MINIMAP`, `Music`, `ambienceKey`, `belt_loop`, `retired`, `TODO`, `FIXME`.
7. **Tests et outils** : chaque `tests/run_*.py` pointe vers un fichier existant ; chaque fichier de `tests/` est chargé par `run.luau`, un lanceur ou un autre test.

Chaque lot a été suivi de `build_place.py` puis `check.py` (tests compris). Aucun lot n'a été annulé ; le lot 2 a d'abord échoué (un test lisait encore `Config.INTRUDER.dogMul`, ligne 8557 de `run.luau`), le test a été adapté, puis tout est repassé.

## Supprimé

| Élément | Fichier | Preuve | Lignes |
|---|---|---|---|
| `Easing.lerp` | `ReplicatedStorage/Easing.lua` | aucune occurrence de `.lerp` / `:lerp` hors définition (EggAura a sa propre `lerp` locale) | 4 |
| `PetAnim:Reset` | `ReplicatedStorage/PetAnim.lua` | aucun `:Reset(` / `.Reset` dans `src/` ni `tests/` | 22 |
| `ShopView.gridTexts` | `ReplicatedStorage/ShopView.lua` | aucune référence | 11 |
| `L10.calIcon` | `StarterPlayerScripts/Client.client.lua` | aucune référence (les icônes du calendrier viennent de `CalendarView`) | 18 |
| `padCFrame` (locale) | `StarterPlayerScripts/Client.client.lua` | signalée par `check.py`, aucune référence | 10 |
| `dexTop` (locale) | `ServerScriptService/Activities.lua` | signalée par `check.py` ; `Config.dexTopTier` est pur, l'appel retiré n'avait aucun effet | 1 |
| `Config.ZONE_BANNER_SECONDS` | `Config.lua` | lu seulement par un test ; la durée réelle est `UiStyle.bannerDuration()` | 1 |
| `Config.INTRUDER` | `Config.lua` | `{ margin = 1 }` jamais lu ; reste du chien de garde retiré ; 2 tests vérifiaient seulement l'absence de `dogMul` | 1 |
| `Config.LOT20.unused` | `Config.lua` | jamais lu ; les 3 ids sont archivés dans `blender/uploaded_ids_final_blender.json` | 1 |
| `actions.onbSeen` + entrée `Lot7.PASSIVE` | `ServerScriptService/Main.server.lua` | aucun client ne l'envoie (un test le vérifie) et `Onboarding.SEEN` est vide : point d'entrée réseau sans effet. Le routeur ignore une action inconnue (`actions[action] == nil`), ce que `onboarding.luau` vérifie toujours | 7 |
| `tests/run_lot13.luau` | `tests/` | lanceur Lune redondant (`run.luau` lance lot13 + lot13_e2e ; `run_lot13.py` sous lupa), qui ne passait même plus `newRuntime` | 21 |

Commentaires corrigés : docstring périmée de `tests/run_lot13.py` ; commentaires mal placés de `tools/build_place.py` (ArenaGate, EggTimer, CalendarUi, mention « lot 9 » en double sur ReturnNotice), sans effet sur la place générée (fichiers `.rbxlx` identiques) ; affirmation fausse du CHANGELOG sur `GuideBeam`.

**Taille de `src/`** : 3 347 823 -> 3 345 961 octets (-1 862), 75 799 -> 75 726 lignes Lua (-73). Sur tout le diff (src, tests, outils) : 105 lignes retirées hors places régénérées. Le gain est faible parce qu'un premier nettoyage (2026-12-12 : mini-carte, musique, boucles d'ambiance, une dizaine de fonctions) avait déjà retiré l'essentiel.

## Conservé, avec la raison

| Élément | Raison |
|---|---|
| `GuideBeam` / `setGuide` (Client) | **Pas du code mort** : appelé à chaque tour de la boucle de guidage (`pcall(setGuide, target)`). Le CHANGELOG le disait « jamais appelé » : corrigé. |
| `ShopData.lua` | Jamais requis par le jeu, mais utilisé par 3 suites (`run.luau`, `lot16.luau`, `shop.luau`, 25 références) qui vérifient que `ShopData.merge` reste idempotent sur le catalogue. Le retirer oblige à réécrire ces tests : à décider (voir plus bas). |
| `ReturnNotice.lua` | Non branché **volontairement** (notification de retour préparée le 2026-12-16, en attente des notifications d'expérience Roblox). Testé par `retention.luau`. Décision du propriétaire. |
| 54 fonctions publiques appelées seulement par les tests (`Config.zoneLine`, `UiStyle.buttonState`, `Castle.insertScore`...) | Ce sont des aides pures testées (mesures, contrôles de cohérence, règles prêtes à brancher). Les retirer supprime de la couverture de test sans alléger le jeu. |
| `Config.INCOME_RANGE`, `INCOME_GROWTH_MIN` | Cibles de la règle de design (1), lues par les tests et la simulation (`tests/Economy.lua`) : la courbe d'économie figée en dépend. |
| `Config.CINE_ANCHORS` | Contrat vérifié par un test (chaque prise vise une ancre connue). |
| Produits retirés `GoldenBelt`, `PrivateBelt` (Config, Shop, ShopInfo, ShopView, SellersData, Main) | Des reçus Roblox tardifs ou rejoués doivent encore être honorés (`ProcessReceipt`) : les retirer ferait échouer un achat déjà payé. |
| `Config.Map2.belt`, `DecorData.plaza.beltPad` | Emprise centrale du carrousel d'œufs (obstacle du décor, vendeurs, kiosque) : toujours lue par Decor, Sellers et Kiosk. Seul le nom est historique. |
| `DecorData.retired` (`arena_gate`) | L'index de la famille sert de graine aux familles suivantes ; la retirer déplacerait tout le décor procédural. |
| `Config.SOUNDS.ambCastle`, `ambMeadow` | Sons approuvés gardés exprès (commentaire du fichier), plus joués depuis la coupure des ambiances. Aucun code du jeu ne les lit par leur nom ; 3 boucles de tests parcourent `Config.SOUNDS` (ids, volumes). Les retirer ne change rien au jeu : à décider (voir plus bas). |
| `Onboarding.SEEN` et l'événement pur « seen » | Mécanisme pur et testé ; seule l'action réseau a été retirée. Le rebrancher = une fonction de 5 lignes dans Main. |
| Actions `duelAnswer`, `towerStart`, `pvpStart`, `liveCancel`, `battleQuit`, `pvpDefense`, `liveQueue`, `battlePick`, `setTeam`, `battleAct` | Signalées « jamais appelées » par `check.py`, mais envoyées par `fire(...)` / `o.fire(...)` dans BattleUi et BattleScene (faux positif de l'outil). |
| Gardes de non-régression (`TRAVEL2 == nil`, `MiniMapToggle == nil`, `belt_loop` absent...) | Tests qui empêchent un retour accidentel des systèmes retirés. |
| `DebugTaille.server.lua` | Diagnostic Studio seulement, documenté. |
| `tools/make_mockup.py`, `tools/make_art.py` | Outils de publication (maquette, images) ; pas lancés depuis novembre, mais pas du code du jeu. |

## À décider par le propriétaire

1. **`ShopData.lua`** : le supprimer (et réécrire 3 tests sur `Config.SHOP` directement) ou le garder comme vue testée du catalogue. Gain : ~50 lignes.
2. **`ReturnNotice.lua`** : le garder pour les notifications de retour, ou le retirer si elles ne seront jamais activées.
3. **Sons `ambCastle` / `ambMeadow`** : les retirer de `Config.SOUNDS` si les ambiances ne reviendront pas (2 lignes ; relancer les tests qui parcourent la table).
4. **Notes Markdown à la racine de `roblox/`** (~35 fichiers `LOT*_SECURITE.md`, `*_NOTES.md`, `*_ECARTS.md`) : documentation historique, pas du code ; on peut les ranger dans `roblox/audit/archives/`.

## Risques restants

- Aucun playtest Studio : le nettoyage n'a été vérifié que par l'analyse statique, les tests lupa et la simulation.
- `onbSeen` : un client modifié qui l'envoie reçoit maintenant « action inconnue » (ignorée) au lieu d'un gestionnaire sans effet : même résultat pour le joueur.
- **Lune** (`lune run roblox/tests/run.luau`) s'arrête au bloc « Démarrage RÉEL de la partie » (9 échecs puis `attempt to index nil with 'OnServerEvent'`). **Déjà le cas avant le nettoyage** : même sortie au tag de sauvegarde (seuls les temps changent). Cause non corrigée ici (hors mission) ; la même suite passe sous lupa.
- La recherche textuelle ne prouve rien pour un accès construit à l'exécution. Rien de ce qui a été retiré ne passe par un tel accès (vérifié plus haut), mais c'est la raison pour laquelle les fonctions « tests seulement » n'ont pas été touchées.
