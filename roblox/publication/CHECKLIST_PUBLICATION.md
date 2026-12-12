# Chipe-Œufs : checklist de mise en ligne

Mise à jour : 2026-12-11. Code de référence : branche `claude/lucid-wozniak-o23lf0`, commit `d691d33` (message : « Fusion WIP vol/gardes/château (non vérifié : ne pas publier) »).

**Rien n'est publié. Rien n'a jamais été ouvert ni joué dans Roblox Studio.** Toute la vérification existante est statique (compilateur Luau, dump de l'API, tests de logique avec Lua/lupa et un runtime factice). Je n'ai aucun accès au compte Roblox : les étapes « utilisateur » ne peuvent être faites que par toi ; les étapes « agent » sont celles que je peux faire dans le dépôt.

Légende : **Qui** = Utilisateur (U) ou Agent (A). Risque : faible / moyen / élevé.

## A. Bloquants avant publication (honnêtes, lus dans le code et la doc)

Chaque ligne = quelque chose qui peut casser le lancement ou tromper les joueurs. Ne passe pas en public tant que les lignes « élevé » ne sont pas levées.

| # | Bloquant | Source | Gravité |
|---|---|---|---|
| B1 | **Jamais testé dans Studio** : rendu, réseau, DataStore, achats, UI mobile, performances à plusieurs joueurs. Tout est relu ou simulé. | `tools/VERIFICATION.md` (dernier statut daté 2026-11-12, périmé : il ne couvre pas les lots 13 à 18) | élevé |
| B2 | Le dernier commit de code est une **fusion WIP « non vérifié : ne pas publier »** (vol, gardiens, château). **`python3 roblox/tools/check.py` lancé le 2026-12-11 sur ce commit : ÉCHEC, 11 problèmes** (la validation statique des chemins passe ; l'étape 6/6 « tests de logique pure » échoue : notamment le test « Alarme du nid (e2e) » et le garde-fou de 20 s du runtime factice ; la liste complète des 11 n'a pas été relevée). Le jeu n'est donc pas publiable en l'état : correction par l'agent de code avant l'étape 5. | `git log`, exécution du 2026-12-11 | élevé |
| B3 | **Vol / gardiens / salon du Château / cinématiques de zone** : jamais joués ; le point d'arrivée du salon est calculé depuis la boîte du modèle et peut tomber dans un mur. | `A_FAIRE_UTILISATEUR.md` §0quinquies, `audit/F_VOL_GARDES_RESULTATS.md` | élevé |
| B4 | **Aucun test d'achat** (test purchase Studio) pour les 46 achats ; `ProcessReceipt` n'a été exercé qu'en simulation. Les noms Roblox doivent être renommés (voir `LISTING.md` §4) sinon la vitrine contredit le jeu. | `audit/E_AUDIT_ACHATS.md`, `audit/E_PRODUITS_A_RENOMMER.md` | élevé |
| B5 | **Deux icônes obsolètes** (trèfle « +10% », fiole « CHANCE ») encore dans `publication/art/` : à ne pas téléverser pour « Revenus +10 % » et « Potion de pièces ». | `LISTING.md` §3 | moyen |
| B6 | **Modèles v2 des pets désactivés** (`Config.Assets.petsV2Enabled = false`) : le jeu affiche les pets procéduraux / anciens ; les 13 espèces ajoutées (79 à 91) n'ont que leur modèle v2, jamais vu. Activer seulement après un contrôle visuel. | `BESTIAIRE_V2_NOTES.md`, `Config.lua` ligne 918 | moyen |
| B7 | **Éclosion 3D en cours** : ne pas l'annoncer ni la mettre en miniature ; vérifier qu'une éclosion à moitié intégrée ne bloque pas la révélation. | demande utilisateur | moyen |
| B8 | **Musique absente** : `Config.MUSIC.tracks = { hub = "", arena = "", castle = "" }`, donc silence. Les sons intégrés (37 ids) ne sont pas non plus vérifiés en jeu. | `Config.lua` ligne ~2977 | faible (pas bloquant, mais jeu muet) |
| B9 | **Fonctions désactivées volontairement** (à garder éteintes au lancement) : `Config.PVP_LIVE.enabled = false` (classé en direct, test 2 comptes requis), `Config.EVOLUTION.enabled = false`, `Config.SHOWCASE.enabled = false`, `Config.PITY_ENABLED = false`, `Config.Streaming.Enabled = false`. | `Config.lua` | faible |
| B10 | **Écarts demande / code** : le tapis (marché, piste, Tapis privé, Tapis doré) et la mini-carte (`Config.MINIMAP.enabled = true`) existent toujours dans le code. Si tu veux les retirer, c'est une modification de `src/` (hors de ce kit) puis du renommage / retrait de 2 achats. | `LISTING.md` §6 | moyen (décision) |
| B11 | **Poids du tapis non recalibré** : décision utilisateur en attente (progression plus rapide ou lot d'équilibrage dédié). | `A_FAIRE_UTILISATEUR.md` §0quinquies | moyen |
| B12 | **Console / manette jamais testée** : ne coche pas Console à la publication. | `LISTING.md` | faible |
| B13 | **Modèles et textures en `rbxassetid` non vérifiés par la place** : écran de chargement (decal 140180423430231), 22 textures, modèles (château intérieur `110242432541818`, PNJ v2, maisons) : un ID refusé ou non chargeable donne un repli, parfois sans erreur visible. À lire dans la sortie serveur (`[Assets]`, `[Textures]`). | `A_FAIRE_UTILISATEUR.md` §0, §0quater | moyen |
| B14 | **Sauvegarde** : verrou de session, migration de profil, nouvelles tentatives jamais éprouvés sur un vrai DataStore ; risque de perte de progression à la première publication. | `VERIFICATION.md` | élevé |
| B15 | **`Config.BUILD`** à incrémenter à chaque publication (valeur actuelle `1.16.0`). | `Config.lua` | faible |
| B16 | Questionnaire de maturité, vérification d'identité éventuelle : seul le créateur. | `LISTING.md` §2 | moyen |

## B. Étapes ordonnées

| # | Étape | Qui | Critère de réussite | Risque |
|---|---|---|---|---|
| 1 | Relancer `python3 roblox/tools/check.py` (puis `run_tests.py`) sur le commit à publier ; corriger toute erreur et relancer tout. | A | 0 problème, tests verts, « place à jour ». Consigner le résultat dans `VERIFICATION.md`. | moyen : un contrôle vert ne prouve rien du rendu |
| 2 | `python3 roblox/tools/build_place.py` pour régénérer `roblox/build/ChipeOeufs.rbxlx`. | A | XML valide, sources identiques. | faible |
| 3 | Vérifier la monétisation par énumération : relancer `tests/lot18.luau` (ou `run_tests.py`) ; grep des 46 produits pour `random = false` et `contents` renseigné. | A | aucune exception ; liste = les 46 de `audit/E_PRODUITS_A_RENOMMER.md`. | faible |
| 4 | Décider du tapis, de la mini-carte et du poids du tapis (B10, B11). Si retrait : mission code séparée, puis retour à l'étape 1. | U puis A | décision écrite dans `A_FAIRE_UTILISATEUR.md`. | moyen |
| 5 | Studio : **File > Open from File** `roblox/build/ChipeOeufs.rbxlx`. | U | ouverture sans erreur, scripts présents (ServerScriptService, ReplicatedStorage, StarterPlayerScripts). | faible |
| 6 | **Expérience et lieux** : `Config.Game.Places` contient déjà un lieu hub (`115261336085924`) et un lieu de partie (`87012762353093`) dans l'expérience « Jeu des oeufs » (univers `10776613087`, d'après le commentaire de `Config.lua`). Vérifier qu'ils existent encore et t'appartiennent ; sinon créer l'expérience (*File > Publish to Roblox As…*) et les deux lieux. Dans **Game Settings** : titre, description FR/EN, genre, appareils (sans Console), Max Players = 5 pour la partie, plus élevé pour le hub. Textes : `LISTING.md`. | U | l'expérience est en **privé** avec 2 lieux ; chaque lieu reçoit sa version (hub = `hub.project.json`, partie = `game.project.json`). | élevé : un mauvais lieu = joueurs téléportés nulle part |
| 7 | Si les Place ID ont changé : les reporter dans `Config.Game.Places`, relancer étapes 1 et 2. | U puis A | téléportation hub <-> partie fonctionnelle (jamais testée). | élevé |
| 8 | **Game Settings > Security** : activer *Enable Studio Access to API Services* (DataStore). Pas besoin d'« Allow HTTP Requests » : le code n'utilise `HttpService` que pour générer un GUID. **Avatar** R15. | U | Studio n'affiche plus « mode mémoire » (`Diag`). | moyen |
| 9 | **Monétisation** : pour les 46 achats existants, ouvrir chaque passe / produit et coller le **nom et la description exacts** de `LISTING.md` §4 ; vérifier que chaque ID de la page = celui de `Config.PASSES` / `Config.PRODUCTS` ; téléverser les icônes (`PROMPTS_IMAGES.md`). Si un achat manque ou est supprimé : le recréer, reporter son nouvel ID dans `Config.lua` (champ `id`), relancer étapes 1 et 2. | U (ID) puis A (Config) | 46 noms conformes, aucune mention « chance » ; **un ID à 0 = « Bientôt » dans le jeu**. | élevé : un ID faux vend le mauvais objet |
| 10 | Studio : **Test > Clients and Servers** (2 joueurs). Passer la liste de `A_FAIRE_UTILISATEUR.md` (§0 à §0quinquies) puis la liste de test de l'ancien `LISTING.md` : spawn, éclosion, vol, gardiens, Château, histoire, missions, sauvegarde (arrêt puis relance avec API activée), sons. Sortie (View > Output) : aucune erreur rouge pendant 10 minutes. | U | chaque case cochée ; tout échec noté avec l'endroit exact. | élevé |
| 11 | **Test purchase** de Studio pour chaque famille d'achat (au moins 1 passe, 1 produit de chaque catégorie, un œuf à créature choisie, un pack, un doublon de reçu). Vérifier : créature livrée = créature choisie, crédit unique, coffre de débordement si base et sac pleins. | U | livraison correcte, aucun double crédit, aucun message d'erreur. | élevé |
| 12 | Corrections issues de l'étape 10 / 11 (tout ce qui est noté). | A | chaque anomalie corrigée, `check.py` à nouveau vert, place régénérée. Retour à l'étape 5. | moyen |
| 13 | Décision `petsV2Enabled` : activer dans Studio, regarder pets (base, suiveurs, combat), lire les `[Assets] ÉCHEC pv:`. Ne le laisser à `true` que si tout est bon. | U puis A | rapport de l'utilisateur ; sinon le laisser à `false`. | moyen |
| 14 | **File > Publish to Roblox** (hub et partie). Incrémenter `Config.BUILD` avant. | U | version publiée ; le fichier Studio et la place Roblox sont identiques. | moyen |
| 15 | **Questionnaire de maturité** (Settings > Maturity & compliance) avec les réponses de `LISTING.md` §2 ; vérification d'identité / email si demandée. | U | classification obtenue, sans avertissement bloquant. | moyen |
| 16 | Téléverser icône, miniatures, captures réelles (`PROMPTS_IMAGES.md` §5). | U | images **approuvées** (statut modération). | faible |
| 17 | Test en **privé** avec la version publiée (pas Studio) : 2 comptes (ami ou compte secondaire), du début à une sauvegarde puis reconnexion. | U | progression conservée, vol entre joueurs, téléportation hub <-> partie. | élevé |
| 18 | Test **mobile** : téléphone réel (iOS ou Android) ; émulateur Studio (Test > Device) ne suffit pas. Vérifier UI à l'écran, boutons tactiles, latence d'éclosion, chauffe. Test **console** seulement si tu coches Console. | U | UI utilisable, 30 FPS stables à 5 joueurs. | élevé : jamais éprouvé |
| 19 | **Access > Public** (Creator Hub > Settings > Access). Choisir le moment (éviter de lancer le vendredi soir sans pouvoir corriger). | U | la page publique s'affiche ; le jeu se lance depuis la page. | moyen |
| 20 | Surveiller les 48 premières heures : Creator Hub > Analytics (plantages, rétention), Output serveur (Developer Console), retours des joueurs ; préparer le correctif de la semaine 1 (`PLAN_MISES_A_JOUR.md`). | U et A | aucun plantage répété ; liste de correctifs écrite. | moyen |

## C. Après le lancement

- À chaque mise à jour : `check.py`, `build_place.py`, tests Studio ciblés, `Config.BUILD` +1, publication, puis (importante) *Shut down servers*.
- Tout nouveau produit : créer l'ID côté Creator Hub, le reporter dans `Config`, ajouter nom et description dans `LISTING.md` **sans hasard payant**.
- Garde `roblox/A_FAIRE_UTILISATEUR.md` à jour : ajoute ce qui est nouveau et réservé à l'utilisateur, coche le résolu.
