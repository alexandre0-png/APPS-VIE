# F. Vol, gardiens, salon du Château, cinématiques de zone : résultats (2026-12-11)

Mission issue de `C_EQUILIBRAGE_ACTIVITES.md` et des décisions `D_DECISIONS_UTILISATEUR.md` (2026-12-10) : vol plus dur, Légendaire par le vol en 1,5 à 2,5 h, Mythique en 5 à 8 h, économie inchangée ; gardiens qui poursuivent vraiment ; œufs rares seulement dans leur zone, impossibles au début.

**Rien de ceci n'a été joué dans Roblox Studio.** Tout est vérifié par analyse statique, tests purs et tests de bout en bout dans le runtime factice (`tests/FakeRuntime.lua`, Lua 5.x via lupa, pas Luau ni le moteur physique).

## 1. Ce qui a changé

| Sujet | Avant | Maintenant | Où |
|---|---|---|---|
| Zone sûre de l'entrée | 16 studs, on pouvait voler depuis l'abri | 8 studs, **aucun vol** dans la zone ; le porteur d'un œuf du territoire n'y est plus à l'abri des gardiens (place et base le restent) | `Config.GUARD.safeRadius`, `Heist.inSafeEntry`, `safeSpot` (Main) |
| Rareté des nids | tout œuf prenable dès le début | verrou : au plus 1 rareté publiée au-dessus du meilleur pet obtenu (aucun pet : Commun) ; refus clair « 🔒 Œuf trop précieux (maximum : X) » ; l'œuf intact depuis 150 s est retiré au sort (aucun nid bloqué) ; le client affiche le verrou sur l'invite | `Heist.decide/capFor`, slowTick, `Client.client.lua` |
| Délai par joueur | aucun | Mara 60 s, Zed 120 s, par joueur et par territoire, enregistré dans le profil (`heist.cd`, assaini, sans changement de version) | `Heist.CFG.cooldown`, `Data.lua` |
| Réapparition des nids | formule codée en dur (ignorait `TERR.respawn`) | `Config.TERR[terr].respawn` enfin lu : sauvage 20-30 s, Gus 20-32, Mara 40-70, Zed 60-100 | `Heist.respawn` |
| Revente d'un œuf volé | prix plein | min(25 % du prix, 3 min de revenu), plancher 1 | `Heist.sellValue`, champ `nst` de l'emplacement |
| Œuf Légendaire+ du coffre du Château | illimité (victoires rapides) | 3 par jour UTC, ensuite Épique | `Heist.castleEgg` |
| Poids des nids | Mara/Zed donnaient Légendaire/Mythique en minutes | Mara {0,20,45,33.2,1.8}, Zed {0,0,0,97.3,1.5,1.15,0.05} | `Config.TERR.mara/zed.weights` |
| Gardiens | patrouille sur l'axe X, angle mort au demi-tour, poursuite en ligne droite | machine à états patrol -> alert -> chase -> intercept -> lostChase (recherche 360°) -> return ; patrouille 2D (x et z) ; sens proche à 360° (6/9/11 studs) ; jusqu'à 2 gardiens du même territoire coupent la route (`Config.INTERCEPT`) ; vitesse adaptée au voleur plafonnée (Mara 26, Zed 34 ; Gus inchangé) ; laisse courte hors du disque ; recherche à chaque état sans cible (0,15 s en patrouille, 0,25 s sinon) ; alarme d'un piège = recherche (plus d'état aveugle) | `GuardAI.lua`, `guardsStep` (Main), `Config.INTERCEPT` |
| Château | la porte lançait directement les salles à pièges | la porte du donjon téléporte au **salon** (`castle_interior_r2`, id 110242432541818) posé hors carte (0, 300, 1200) sur une dalle de sécurité ; 9 SlotPet garnis des 9 espèces les plus rares ; invite « Porte de l'Arène » -> salles à pièges ; dalle « Sortir » -> devant la porte du donjon ; anti-coincé 4 fois/s ; porteur d'œufs refusé ; repli procédural si le modèle ne charge pas | `CastleHall.lua`, `Lot7.Hall` (Main) |
| Filet SpawnGuard | renvoyait à la base tout joueur hors de ±590 studs | option `exempt` : un joueur « au salon » est ignoré (bogue trouvé par le test de bout en bout : le salon était vidé en 0,5 s) | `SpawnGuard.lua`, Main |
| Cinématiques | aucune par zone | première entrée dans le salon, l'enclos sauvage, chez Gus, Mara, Zed, dans l'arène : 2 plans (≈ 6 s), caméra en code, bouton Passer, jamais si œuf porté / poursuivi / blessé / autre cinématique / moins de 25 s depuis la précédente ; mémorisée dans `cine` (ids `zone_*` ajoutés à la liste blanche, migration intacte) | `ZoneIntro.lua`, `Cinematics.client.lua`, `Data.lua` |
| Arène | sable nu | 4 bannières décoratives (8 Parts, sans collision). L'arche lisible existait déjà (modèle `arena_gate`, pancarte « ⚔️ ARÈNE ») : pas de doublon | `Scenery.arena` |
| Minimap | — | **aucun repère ajouté** (décision utilisateur) ; un test le vérifie | `tests/volgardes.luau` |

Niveaux 1 et 8 de la base : déjà branchés sur les modèles r2 texturés (`Config.Assets.models.base.level1 = 76774178435362`, `level8 = 126847345980038`, plafond 80 pièces chacun). Rien à changer ; seule la vérification visuelle en Studio reste à faire (A_FAIRE_UTILISATEUR §0quater).

## 2. Temps mesurés (simulation d'économie)

Commande : `python3 roblox/tools/sim_economy.py vol 240` (bestiaire Config seul) et `... vol 240 proj` (projection 10 raretés, plus proche du jeu réel où `Bestiary` publie les 10 raretés). 5 graines, 240 h simulées. Hypothèses du joueur simulé : vole chez Gus dès 1 min (un essai toutes les 35 s, 90 % de réussite), chez Mara dès 5 min (toutes les max(60 s, délai), 50 %), chez Zed après un pet Épique et 10 min (toutes les max(60 s, délai), 35 %) ; le verrou de rareté et la revente plafonnée sont appliqués ; les œufs volés éclosent (ligne « vol ») ou sont revendus (ligne « vend »).

| Mesure (médiane) | Cible | Config seul | Projection 10 raretés |
|---|---|---|---|
| 1er Légendaire **par le vol** | 1,5 – 2,5 h | **2,1 h** | 3,1 h |
| 1er Mythique **par le vol** | 5 – 8 h | 8,2 h | 10,9 h |
| Économie pure (sans vol) : pet r4 / r5 / r6 | inchangée | 12m43 / 1,3 h / 10,9 h | 1,2 h / 2,1 h / 10,8 h |
| Avec vol (éclos) : pet r5 / r6 | — | 1,2 h / 8,3 h | 1,4 h / 8,7 h |
| Maison 4 / 5 / 6 (sans vol -> avec vol) | inchangée | 30m -> 28m ; 2,0 -> 2,2 h ; 5,7 -> 5,4 h | 1,1 h -> 31m ; 1,7 -> 2,1 h ; 4,9 -> 5,6 h |

Dispersion par graine (Config seul) : 1er Légendaire volé de 55 min à 3,1 h ; 1er Mythique volé de 6,1 h à 18,1 h. Avant la mission (anciens poids, sans verrou) : Légendaire volé en ≈ 14 min, Mythique en ≈ 22 min.

**Écarts honnêtes** :
- Légendaire par le vol : dans la cible avec le bestiaire Config (2,1 h), un peu au-dessus en projection 10 raretés (3,1 h).
- Mythique par le vol : médiane 8,2 h (Config) et 10,9 h (projection), au-dessus de la cible 5-8 h ; la dispersion est forte (le poids Mythique de Zed est de 0,05 %). Réglage possible en une ligne : poids Mythique de Zed 0,05 -> 0,08 environ (non fait : chaque essai coûte une simulation longue, et l'économie pure ne doit pas bouger) ; à décider après un playtest, car la vraie difficulté dépend surtout des gardiens, que la simulation modélise par un simple taux de réussite.
- L'économie pure (sans vol) est inchangée (mêmes graines, même code).

## 3. Tests

- `tests/volgardes.luau` (aussi `python3 roblox/tests/run_volgardes.py`, branché dans `run.luau`) : 53 assertions, 0 échec. Purs : Heist (zone sûre, délais, verrou, réapparition, revente, Château, assainissement), GuardAI (enchaînement des états, interception, patrouille 2D qui couvre la profondeur, regard de recherche sans angle mort, aides), ZoneIntro, CastleHall. Bout en bout (vrai `Main.server.lua`) : œuf Rare refusé sans pet ; vol refusé dans la zone sûre ; vol réussi (délai 60 s, réapparition dans [40, 70] s) ; délai par joueur (A refusé, B vole) ; A revole après 61 s ; gardien de Mara qui repère un joueur décalé en z, poursuit hors de son axe puis revient patrouiller quand le joueur est sur la place ; salon : aller, refus du porteur d'œufs, anti-coincé (chute sous la dalle), sortie devant la porte, Porte de l'Arène -> salles à pièges.
- Tests existants mis à jour : `run.luau` (rayon d'entrée 8 à 12 studs au lieu de >= 12), `vague1.luau` (patrouille par `GuardAI.patrol2D`).
- Limites du runtime factice : pas de physique (le joueur ne marche pas, les positions sont posées par le test ; la copie CFrame -> Position est faite par le test après une téléportation du serveur), pas de collisions, pas de rendu, pas de client (les cinématiques et l'affichage du verrou sont vérifiés par lecture du source).

## 4. À voir en Studio (rien n'a été joué)

Voir `A_FAIRE_UTILISATEUR.md` §0quinquies : salon (placement du modèle, arrivée, porte, sortie), gardiens (sensation de poursuite, interception, équité sur téléphone), cinématiques (cadrage, bouton Passer), bannières de l'arène, temps de vol réels.
