# Animations (moteur AnimKit, clips procéduraux, pipeline Blender)

Statut : **moteur, clips et logique testés sous Lune ; RIEN n'a tourné dans Roblox Studio.** Voir la section « À vérifier dans Studio » en bas.
Aucune animation Roblox (`Animation` / `AnimationId`) n'est utilisée : Open Cloud ne crée pas d'assets Animation. Les clips sont des
données (pistes de quaternions par articulation R15) lues par un moteur Luau pur et écrites dans `Motor6D.Transform` côté client.
Cosmétique pur : aucune écriture dans la physique, la validation serveur ni l'économie.

## Architecture
| Couche | Fichier | Rôle |
|---|---|---|
| Moteur pur | `Shared/AnimKit` | compilation de clips, échantillonnage (slerp), mélange (`blend`), additif (`add`), masques (`Masks`), miroir, événements, contrôleur (états, fondus, arbre 1D, couches additives continues, surcouches), paramètres lissés |
| Rig pur | `Shared/AnimRig` | constantes R15 (C0/C1/tailles), cinématique directe `fk`, semelles, échelle des jambes |
| LOD / budget | `Shared/AnimLod` + `Config/AnimConfig` | niveaux 2/1/0 par distance, plafonds par qualité (`Ski_Quality`), mobile, budget temps |
| Graphes | `Config/AnimGraphs` | états `ski`, `board`, `foot`, grabs → clips ; `leanSign` |
| Décision | `Modules/Glisse/GlisseAnimGraph` | état physique → état d'animation + paramètres (pur, testé) |
| Adaptateur Roblox | `StarterPlayerScripts/Anim/AnimBinding` | lit les 15 Motor6D, écrit `Transform`, bibliothèque de clips à la demande |
| Poupée | `StarterPlayerScripts/Anim/AnimDoll` | 15 pièces ancrées (proportions R15) animées par AnimKit pour les figurants |
| Intégrations | `Glisse/GlisseAnimator`, `Emotes/EmoteController`, `Ambient/NpcSkiers`, `Ambient/Pedestrians` | voir ci-dessous |

### Format d'un clip (`Config/AnimClips/<nom>.luau`, généré)
```lua
return { name, dur (s, multiple de 1/30), loop, partial, additive,
  events = { { t = 0.48, n = "pole_release" }, ... },
  tracks = { R = { f = {0, 12, 30}, q = {x,y,z,w, x,y,z,w, ...} }, W = ..., LS = ... },   -- 15 articulations : R W N LS LE LW RS RE RW LH LK LA RH RK RA
  root = { f = {...}, p = {x,y,z, ...} } }                                          -- translation du Transform de Root (studs)
```
- Images à 30 Hz, clés réduites (Douglas-Peucker, tolérance 0,08° et 0,002 stud (`QTOL`, `PTOL` dans `author.py` ; ~19 900 clés, 1,1 Mo de clips)) ; interpolation sphérique entre clés.
- Quaternion (x,y,z,w) = `Motor6D.Transform` (rotation seule ; les C0/C1 R15 n'ont pas de rotation). Root porte aussi la translation.
- `partial` : seules les articulations présentes sont écrites (surcouches, grabs). `additive` : delta `D` appliqué `Transform' = D * Transform`.
- Miroir : échange gauche/droite et `(x,y,z,w) → (x,-y,-z,w)`, translation x inversée. Le virage à droite = miroir du virage à gauche (`mirrorNeg`).
- Index `Config/AnimClips/init.luau` (généré) : `Clips.meta`, `Clips.names`, `Clips.raw(nom)`, `Clips.register(nom, données)`.

### Contrôleur (`AnimKit.newController(graph, getClip)`)
États `{ clip | blend = {param, points} , add = { {clip, param, mirrorNeg, sync} } }`, fondus `fade["a>b"]`, `["*>b"]`, `default`, paramètres `{rate, min, max}`
(lissage exponentiel). `play`, `setParam`, `overlay(clip, {mask, mode, hold, fadeIn, fadeOut})`, `stopOverlay`, `update(dt, pose)` → événements.
`mirrorAll = true` met tout le contrôleur en miroir (planche goofy, `stanceSide < 0`).

## Pipeline Blender (`assets/animations/`)
1. Environnement (éphémère : conteneur) : `python3 -m venv .venv && .venv/bin/pip install bpy numpy pillow`.
   Rendu Workbench sans écran : `apt-get install -y libegl1 libgl1 libgl1-mesa-dri libglx-mesa0`.
2. `r15.py` : constantes R15 (source : MaximumADHD/Roblox-Client-Tracker, `UnificationScale.Target`, recoupé avec le gist « R15 Rig »). Terminologie : `Part1 = Part0 * C0 * Transform * C1⁻¹`.
   Repère : +X droite, +Y haut, +Z arrière, le personnage regarde −Z. Semelles à y = −3 (pose neutre), hauteur 5,1.
3. `author.py` : clips écrits en canaux d'artiste (euler en degrés pour R, bassin P, W, N ; pieds `LF/RF` = (x,y,z,pitch,yaw,roll) ; mains `LHand/RHand`
   = cibles de poignet). IK à deux segments exact pour les vrais C0/C1 (jambes : pôle = axe du pied, porté par la rotation du membre ; bras : pôle dans le repère du
   buste, poussée latérale quand la main croise l'épaule). Courbes Hermite/Catmull-Rom, `osc` (micro-oscillations), `follow` (suivi/chevauchement), `AdditiveClip`.
   Les durées sont ramenées à un multiple de 1/30 s.
4. `clips/*.py` : un module par famille (`ski`, `jump`, `board`, `fall`, `foot`, `lift`, `race`, `battle`, `emotes`).
5. `blender_rig.py` + `sheets.py` : armature Blender fidèle (os aux positions d'articulation, pièces en boîtes colorées, skis/bâtons/planche), planches de poses (côté + face).
   Contrôles visuels : `apercu/planche_<famille>.png` (9 planches de contact, ~0,9 Mo au total ; `build.py --contact` les régénère, les planches pleine taille d'un clip se rendent à la demande avec `--render`).
6. `build.py` : `.venv/bin/python build.py [--only a,b] [--render] [--contact] [--verify] [--golden] [--no-export]` exporte Luau + JSON (`export/`), formate avec stylua,
   `--verify` compare export → FK Python → armature Blender, `--golden` régénère `tests/data/anim_golden.luau`. `check_smooth.py [seuil]` mesure la continuité (° par 1/120 s).
7. Vérifications obtenues : armature Blender = FK Roblox à 1e-7 stud ; données exportées reconstruites = pose résolue à **0,0059 stud au pire** (cible < 0,01 stud atteinte ;
   test Lune avec tolérance 0,01 sur le jeu d'or). Continuité : limiteur de vitesse angulaire `_rate_limit` (45° par image 30 Hz, passes avant/arrière) ; `check_smooth.py 12` :
   **0 clip au-dessus de 12° par 1/120 s (8 ms)**, contre 29 clips au-dessus de 6° avant correction.
8. Relecture visuelle (10 clips les plus visibles : carve, tuck, saut, atterrissage, chute, relevé, idle, marche, remontée, podium) : `lift_sit` avait les jambes cachées par le bassin trop bas
   (corrigé), `podium_1` bras relevés plus haut, grabs : clés intermédiaires à 0,12 et 0,88 pour éviter le croisement des bras. Restent : bras de `foot_walk` devant les jambes au passage de pas ;
   les bâtons/accessoires des planches sont des hypothèses de visualisation, pas des données de jeu.

### Ajouter un clip
1. Écrire le clip dans `clips/<famille>.py` (`Clip(nom, durée, loop=…)`, `k(t, R=…, P=…, W=…, N=…, **feet(…), **hands(…))`, `event`, `osc`, `follow`).
2. `.venv/bin/python build.py --only <nom> --render --verify` ; regarder `apercu/<nom>.png` ; `check_smooth.py 18` ; `reach_errors()` (cibles hors de portée).
3. `build.py --golden` si le clip entre dans le jeu d'or (facultatif). Ajouter l'état dans `Config/AnimGraphs` ou un champ `clip` dans `Config/Emotes`.
4. `lune run tests/animkit` et `bash scripts/check-game.sh jeu-ski`.

## Intégration
- **Glisse** (`GlisseAnimator`) : joueur local et autres joueurs (états répliqués `GlisseDiscipline` / `GlisseState`). R15 : contrôleur par personnage (graphe `ski` ou `board`), paramètres
  `tuck`, `lean` (ou `toe`/`heel`), surcouche de grab. Repli R6 ou clips absents : ancien rendu procédural `GlissePose`. L'inclinaison (`bank`) passe par `AnimGraphs.leanSign`.
  `GlissePose.SIGNS.waist` corrigé (−1 : un X négatif sur `Waist` penche vers l'avant ; test FK `tests/animkit.luau`). Le signe de `bank` reste à valider (`leanSign`).
- **Emotes** (`EmoteController`) : validation, durée, arrêt sur mouvement, cooldown, serveur INCHANGÉS ; seul le rendu change (clip `def.clip` en R15 ; `kind` = repli R6). La tasse reste gérée par `EmoteRig`.
- **Figurants** : `NpcSkiers` et `Pedestrians` utilisent `AnimDoll` (poupée de 15 pièces) pour les plus proches, dans la limite de `AnimConfig.Npc[qualité].maxRigged` (2/3/6/10) et `riggedRadius` ;
  au-delà, anciennes silhouettes de 4-5 pièces.
- **LOD** (autres joueurs) : `AnimLod.plan` : pleine qualité sous `fullRadius`, demi-qualité (12-20 Hz) jusqu'à `halfRadius`, rien au-delà ; plafonds `maxFull` / `maxHalf` ; mobile ≤ 3 pleins.
- **À pied** (`Anim/FootAnim.client`, décision pure `Shared/FootLogic`, testée) : `foot_idle` / `foot_walk` / `foot_run` (cadence = vitesse réelle / 7 ou 15 studs/s, bornée 0,6-1,6,
  hystérésis marche/course), variantes `*_skis` quand la touche G a chaussé les skis sans glisser (zone piétonne), `lift_sit` quand `LiftStatus == "riding"` (LiftClient inchangé),
  `don_skis` / `doff_skis` au changement de `Ski_Want` (G). En l'air, assis sur un siège, mort, emote en cours ou à ski : aucun pilotage, `Animate` d'origine. `GlisseClient` écrit les
  attributs joueur `Ski_Want` / `Ski_Riding` (cosmétique, lus uniquement par FootAnim et AnimActor). G pour monter directement à ski : pas de clip de chaussage (aucun temps mort imposé).
- **Scènes** (`Anim/AnimActor.pin`) : `RaceScenery` épingle `race_ready` jusqu'au top (`goAt`), `race_go` 0,7 s, `finish_celebrate` 2,5 s à l'arrivée du joueur, `podium_<rang>` 8 s au podium.
  Même à ski : `EmoteState` fait céder GlisseAnimator pendant la scène, puis il reprend, avec un fondu (voir « Liaison avec la physique et fondus », `AnimHandoff`).
- **Bataille de boules** (`BattleClient`) : `snow_aim` pendant la charge, `snow_throw` au tir (l'événement `release` est à 0,36 s), `snow_hit` quand le joueur est touché ; repli = ancien tween d'épaule
  (R6, à ski, clips absents). Aucun effet sur le tir (origine, vitesse, dégâts restent serveur).
- **Aperçu boutique** (`ProductsScreen.buildViewport`) : le clone du ViewportFrame joue `ski_idle` via `AnimBinding` (jamais les Motor6D du vrai personnage). Rendu dans un ViewportFrame non vérifié.
- **Prise de contrôle d'`Animate`** (`Shared/AnimTakeover` pur + testé, `AnimBinding.acquire/release`) : comptage de références par personnage (glisse, emote, scène, à pied). Le premier `acquire`
  mémorise `Animate.Enabled` puis le coupe, arrête les pistes de l'Animator et ferme toute nouvelle piste (`AnimationPlayed`) ; le dernier `release` restaure exactement l'état d'origine (jamais
  d'activation d'un script qui était coupé). `Destroying` (respawn) nettoie sans restaurer. À ski, la restauration est sautée (GlisseClient rend `Animate` lui-même au retour à pied).
  Autres joueurs : `GlisseAnimator.updateOthers` relâche les personnages qui ne sont plus pilotés (parti, hors portée, plus à ski).
  Bug corrigé au passage : `rig.bind == false` (R6) provoquait un appel de méthode sur un booléen à chaque image.

## Liaison avec la physique et fondus (lot 3 du ressenti, 2026-12-23)
Logique pure, testée sous Lune ; la partie Roblox se limite à lire la CFrame de la racine et à lancer des rayons. Réglages : `Config/GlisseLink.luau` ; plafonds : `Config/PerfBudget.Glisse`.
- **`Shared/AnimHandoff`** (appelé par `AnimBinding:write`) : un seul système écrit les Motor6D d'un personnage par image, avec une priorité fixe emote > scène > glisse > à pied (`handoff.priority` : un système moins prioritaire est refusé dans l'image du propriétaire, et n'écrit que collé à sa dernière pose tant que celui-ci est actif) ; au changement de système (`foot`, `glisse`, `scene`, `emote`),
  la pose est fondue depuis la dernière pose écrite (0,18 à 0,3 s selon la paire, `handoff.pairs`). `AnimBinding.new(character, système)` ; sans système (aperçu boutique) : comportement d'avant.
  Limites : pas de fondu depuis ou vers le script `Animate` de Roblox ; `bind:release()` remet les Motor6D à l'identité, une image en pose neutre reste possible avant la première écriture du système suivant.
- **`Modules/Glisse/GlisseAnimLink`** (appelé par `GlisseAnimator` et `GlisseClient`) :
  `drive` lisse l'inclinaison du corps et la carre des skis à partir de l'état physique (carre, dérapage et son côté, chasse-neige, schuss), bornées et à vitesse bornée ; `GlisseClient` incline la racine avec
  cette valeur (au lieu de `s.bank`, qui saute quand le dérapage commence) et les clips reçoivent le même paramètre `lean` ;
  `findLip` + `compress` : flexion avant la lèvre d'un tremplin puis extension, réception proportionnelle à la vitesse verticale d'impact (ressort critique) ;
  `legs` : pieds et skis posés sur la neige (normale du sol, carre, lacet du chasse-neige) par cinématique inverse à 2 os (`Shared/AnimIK`, bornée aux longueurs du rig : jamais de jambe étirée ni retournée) ;
  `fall` : en chute, corps allongé dans le sens de la glissade et roulé-boulé proportionnel à la vitesse.
- `Modules/Glisse/GlisseRootPose.compose` : CFrame de la racine, sans filtre (normale exacte de la physique, inclinaison lissée, salto, lacet du corps, pose de chute) ; le lissage de la bascule est visuel seulement (`GlisseAnimLink.body` : rotation du Motor6D Root autour du point de contact, à ski, joueur local) ; même code dans `GlisseClient` et dans `tests/glisse_anim_validateur.luau`.
- Joueur local : 6 rayons par image pour les skis et 1 sous la racine en l'air, par `GlisseGround.newProbe` (hauteur et normale seulement, aucune table ; qualité 2 et plus ; qualité 1 et tout appareil tactile : plan du sol de la physique, 0 rayon), 16 rayons par recherche, 10 recherches par seconde pour la lèvre (annonce après deux recherches concordantes). Autres joueurs : aucun rayon (plan de leur racine).
  Snowboard : les pieds sont posés sur le dessus de la planche (soudée à la racine), la planche elle-même ne suit pas le terrain.
- **Vérification FK** : `lune run tools/banc_anim.luau [--rapide] [--csv] [--plan]` rejoue les 18 pistes (expert et débutant, ski et snowboard) et mesure, pose par pose, la pénétration et le flottement
  des skis (5 points par ski) ; tests `tests/glisse_anim_sol.luau`, `tests/glisse_anim_liaison.luau`, `tests/glisse_anim_edges.luau`, `tests/glisse_anim_validateur.luau`, `tests/anim_handoff.luau`, et le câblage par exécution dans `tests/glisse_client_start.luau`. Chiffres : `docs/RESSENTI_GLISSE.md`, lot 3.

## Clips (57)
| Clip | Durée | Type | Événements | Usage |
|---|---|---|---|---|
| `ski_idle` | 4.00 s | boucle | - | Immobile sur les skis (village, file d'attente, pause en piste) |
| `ski_glide` | 2.40 s | boucle | - | Glisse normale (base de l'arbre de mélange) |
| `ski_tuck` | 1.60 s | boucle | - | Position de vitesse (mélangée à la glisse selon la vitesse) |
| `ski_push` | 1.00 s | boucle | pole_plant, pole_release | Accélération au départ : double poussée des bâtons |
| `ski_plow` | 1.80 s | boucle | - | Freinage en chasse-neige (skis en V, pointes rapprochées) |
| `ski_skid` | 1.40 s | boucle | spray, spray | Arrêt / dérapage : skis de travers, genoux fléchis, gerbe de neige |
| `ski_carve` | 2.40 s | boucle, additif | - | Inclinaison de virage (additif, pondération continue selon le braquage ; miroir pour l'autre côté) |
| `jump_prep` | 0.47 s | unique | ready | Charge d'ollie : accroupi, bras en arrière (anticipation du saut) |
| `jump_takeoff` | 0.37 s | unique | leave | Impulsion : extension des jambes, bras qui montent, pieds qui quittent la neige |
| `jump_air` | 1.20 s | boucle | - | En l'air : posture détendue, légers mouvements des bras (équilibre) |
| `jump_land` | 0.70 s | unique | impact | Réception : amorti profond puis retour à la glisse |
| `jump_spin` | 0.60 s | boucle | - | Pendant une vrille : corps gainé, bras serrés sur la poitrine |
| `jump_flip_tuck` | 0.80 s | boucle | - | Pendant un salto : position groupée, mains aux tibias |
| `ski_grind` | 1.60 s | boucle | grind | Grind rail / boîte : équilibre, bras écartés, genoux souples |
| `board_idle` | 4.00 s | boucle | - | Immobile sur la planche |
| `board_glide` | 2.40 s | boucle | - | Glisse neutre en snowboard (base de l'arbre de mélange) |
| `board_carve_toe` | 2.40 s | boucle, additif | - | Inclinaison de carre d orteils (additif, pondération continue selon le braquage) |
| `board_carve_heel` | 2.40 s | boucle, additif | - | Inclinaison de carre de talons (additif, pondération continue selon le braquage) |
| `board_skid` | 1.40 s | boucle | spray, spray | Arrêt / dérapage de planche : planche en travers, carre de talons plantée, gerbe |
| `board_jump` | 0.70 s | unique | leave | Saut en snowboard : accroupi, détente, jambes qui quittent la neige |
| `board_air` | 1.20 s | boucle | - | En l'air en snowboard : genoux pliés, bras d'équilibre |
| `board_land` | 0.70 s | unique | impact | Réception snowboard : amorti, retour à la glisse |
| `board_grind` | 1.60 s | boucle | grind | Boardslide : planche en travers, équilibre bras écartés |
| `grab_mute` | 1.00 s | unique, partiel | grab, release | Mute : main avant sur le bord d'orteils, entre les pieds |
| `grab_indy` | 1.00 s | unique, partiel | grab, release | Indy : main arrière sur le bord d'orteils, entre les pieds |
| `grab_nose` | 1.00 s | unique, partiel | grab, release | Nose : main avant sur la pointe de la planche |
| `grab_tail` | 1.00 s | unique, partiel | grab, release | Tail : main arrière sur la queue de la planche |
| `grab_melon` | 1.00 s | unique, partiel | grab, release | Melon : main avant sur le bord de talons, entre les pieds |
| `fall_start` | 0.50 s | unique | slip | Perte d'équilibre : bras qui battent, buste vers l'arrière, pieds qui décrochent |
| `fall_tumble` | 0.80 s | boucle | - | Roulé-boulé : groupé, membres qui flottent (la rotation du corps vient de la physique) |
| `fall_slide` | 1.20 s | boucle | - | Glisse sur le dos après la chute : bras écartés, jambes tendues |
| `fall_getup` | 2.20 s | unique | stand, shake, ski_click | Se relever : appui sur les mains, redressement, secouer la neige, clic des skis |
| `foot_idle` | 5.00 s | boucle | - | Immobile à pied (village, attente) |
| `foot_walk` | 1.00 s | boucle | step_l, step_r | Marche à pied (vitesse de référence 7 studs/s) |
| `foot_run` | 0.63 s | boucle | step_l, step_r | Course à pied (vitesse de référence 15 studs/s) |
| `foot_walk_skis` | 1.00 s | boucle | step_l, step_r | Marche avec les skis sur l'épaule droite |
| `foot_run_skis` | 0.67 s | boucle | step_l, step_r | Course avec les skis sur l'épaule droite |
| `don_skis` | 1.60 s | unique | click_l, click_r | Mettre les skis : penché, clic de fixation, retour debout |
| `doff_skis` | 1.40 s | unique | release | Enlever les skis : appui, déclic, soulèvement |
| `lift_sit` | 6.00 s | boucle | - | Assis sur le télésiège : regarde autour, jambes qui se balancent, bâtons sur les genoux |
| `race_ready` | 1.60 s | boucle | - | Sur la ligne de départ : accroupi, bâtons plantés, respiration tendue |
| `race_go` | 0.70 s | unique | launch | Top départ : extension, bras qui tirent vers l'arrière, passage en poussée |
| `finish_celebrate` | 2.00 s | boucle | - | Franchissement de la ligne : bras levés, poing serré, tête haute |
| `podium_1` | 2.40 s | boucle | - | Podium, 1re place : bras en V, grand sourire |
| `podium_2` | 2.40 s | boucle | - | Podium, 2e place : un bras levé, l'autre salue |
| `podium_3` | 2.40 s | boucle | - | Podium, 3e place : poing sur la poitrine, fierté |
| `snow_aim` | 1.00 s | boucle | - | Viser : jambes fléchies, bras de lancer en arrière, bras libre pointé |
| `snow_throw` | 0.70 s | unique | release | Lancer : armer, torsion, bras fouetté, suivi du geste |
| `snow_hit` | 0.80 s | unique | impact | Touché par une boule : sursaut, recul, secoue la tête |
| `emote_wave` | 2.40 s | unique | - | Salut de la main |
| `emote_cheer` | 2.60 s | unique | - | Cri de joie : sautillements, bras en V |
| `emote_bow` | 2.20 s | unique | - | Révérence : buste incliné, bras devant |
| `emote_snowangel` | 4.00 s | unique | - | Ange de neige : bras et jambes balayent la neige |
| `emote_dance` | 4.20 s | unique | - | Danse : hanches et bras en rythme |
| `emote_flip` | 1.27 s | unique | leave, impact | Salto : impulsion, groupé, ouverture à la réception |
| `emote_s1_toast` | 3.00 s | unique | clink | Trinquer : tasse levée, tchin, une gorgée |
| `emote_vip` | 3.00 s | unique | nod | Geste VIP : tasse levée, hochement de tête, gorgée |

## Budget
Mesure Lune (hors Roblox, FK + échantillonnage d'un personnage) : ~0,006-0,009 ms. Budget visé 0,3 ms par personnage plein (`AnimConfig.Quality[*].budgetMs`) ; **temps réel Studio non mesuré**.
Plafonds : qualité 3 (défaut) ≤ 6 personnages pleins hors joueur local, qualités 1-2 et mobile ≤ 3.

## À vérifier dans Studio (voir aussi `CHECKLIST-TEST-STUDIO.md`, section Animations)
Signes d'axes (surtout le roulis de virage `bank` / `leanSign` ; `SIGNS.waist` corrigé par calcul et test FK, pas vu à l'écran), position des pieds par rapport aux skis,
glissement des pieds à pied (vitesses de référence 7 et 15 studs/s), saccade à la bascule d'état, prise des bâtons, absence de conflit avec `Animate`, pics de torsion IK (clips `grab_*` : jusqu'à ~24°
par 1/120 s mesurés).
