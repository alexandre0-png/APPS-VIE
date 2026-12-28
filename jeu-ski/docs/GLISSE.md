# Glisse : prototype ski et snowboard

Branche `claude/ski-glisse`. État : **code écrit, tests Lune verts, rien de testé dans Studio.** Les sensations (« agréable », « fluide ») restent à valider en jeu ; les chiffres ci-dessous viennent du banc de simulation, pas d'un playtest.

## Fichiers
| Rôle | Fichier | Pur (Lune) |
|---|---|---|
| Réglages (toutes les valeurs) | `src/modules/Glisse/GlisseConfig.luau` (ReplicatedStorage.Modules.Glisse) | oui |
| Moteur de glisse | `GlissePhysics.lua` | oui |
| Commandes (rampes clavier, zone morte, courbe, tactile) | `GlisseInput.lua` | oui |
| Caméra (calcul) | `GlisseCameraMath.lua` | oui |
| Chrono local, portes | `GlisseChrono.lua` | oui |
| Animation procédurale (angles R15) | `GlissePose.lua` | oui |
| Raycast sol / obstacles, neige d'une pièce | `GlisseGround.lua` | non |
| Boucle client | `src/client/Glisse/GlisseClient.client.luau` (StarterPlayerScripts.Glisse) | non |
| Ski / Snowboard (corps, projections, aide) | `SkiController.lua`, `SnowboardController.lua` | non |
| Périphériques | `Controls.lua` | non |
| Caméra (application) | `CameraSystem.lua` | non |
| Motor6D (local + autres joueurs) | `GlisseAnimator.lua` | non |
| HUD prototype | `GlisseHud.lua` | non |
| Projections de neige | `GlisseEffects.lua` | non |
| API pour TrickSystem | `GlisseRuntime.lua` | non |
| Serveur (handlers RemoteRouter, équipement, collisions) | `src/server/Glisse/GlisseServer.server.luau` | non |
| Équipement provisoire | `GlisseEquipment.lua` | non |
| Piste d'essai | `DevTrack.lua` | non |

## Modèle physique (résumé)
Contrôleur cinématique : le client calcule la trajectoire (raycasts), la HumanoidRootPart (PlatformStand, force anti-gravité, groupe de collision neutre) reçoit CFrame et vitesse à chaque PreSimulation. Même code que les tests Lune.
- Au sol, la vitesse est décomposée dans le repère de l'équipement. Gravité tangentielle, poussée, frottement de neige, enfoncement (neige molle), traînée k·v² (réduite en recherche de vitesse), chasse-neige.
- Adhérence latérale exponentielle (carre) ou de Coulomb (dérapage). L'énergie latérale perdue est reconvertie en vitesse selon un rendement : **carving = vitesse conservée, dérapage = vitesse détruite**.
- Lacet borné par le pivot max et l'accélération latérale max (rayon mini ∝ v²). Virages d'intensité continue (stick analogique, rampe clavier).
- Décollage : test balistique devant le skieur (crête, tremplin), indépendant du pas de temps ; ollie chargé.
- En l'air : gravité, traînée, lacet limité, petite dérive latérale, réalignement passif ; entrée `spin` réservée aux figures.
- Réception : impact normal et désalignement comparés aux tolérances (discipline × neige × assistance × protection après relèvement). Au-delà : chute.
- Stabilité 0..1 : impacts, glace en carre à haute vitesse, bosses ; à 0, chute. Relèvement : touche saut après 0,6 s, ou automatique.
- Marche / pas de canard (touche avant, pente ≤ 16° ski / 12° planche) pour ne jamais rester bloqué.
- dt tronqué à 0,1 s puis découpé en sous-pas ≤ 1/120 s ; plafond de vitesse ; assainissement des entrées ; restauration en cas de NaN.

## Ce qui distingue les deux disciplines (paramètres `GlisseConfig.disciplines`)
Ski : carre presque immédiate, rendement de carving 0,97, pivot rapide, poussée de bâtons, chasse-neige lent, traînée faible en recherche de vitesse, pas de réception switch.
Snowboard : transition de carre lente avec adhérence réduite pendant le passage (flottement), planche à plat glissante, frontside plus serré que backside (regular/goofy), dérapage latéral à toute vitesse, portance en poudreuse (enfoncement ×0,55), ollie plus haut, rotation aérienne plus rapide, réception switch, poussée faible.

Signature mesurée au banc (`lune run tools/banc_glisse.luau`), **valeurs d'avant le réglage du 2026-12-23** ; mesures à jour et réglages : `docs/RESSENTI_GLISSE.md` :
| mesure | ski | snowboard |
|---|---|---|
| schuss 22° damée, vitesse à 12 s (studs/s) | 105 | 85 |
| virage 0,7 s : vitesse conservée / angle | 0,96 / 109° | 0,95 / 81° |
| freinage depuis 50 : distance d'arrêt (studs) | 23 | 21 |
| inversion de virage : lacet en 0,25 s | 47° | 35° |
| neige profonde 16°, vitesse à 6 s | 31 | 51 |
| ollie chargé : temps de vol | 0,51 s | 0,61 s |
Descente complète du tracé d'essai (1 500 studs, pilote automatique) : ski 34 s, snowboard 63 s (perte sur le plat et la remontée, voulue), 0 chute, 0 NaN.

## Types de neige (`GlisseConfig.snowTypes`)
damée (référence), poudreuse (enfoncement, adhérence et sauts réduits, réceptions douces), glacée (frottement minimal, adhérence faible, freinage faible, instabilité en carre à haute vitesse, réceptions dures), profonde (enfoncement fort, virages lents), bosselée (traînée, instabilité, compressions visuelles), fraîche (un peu lente, bonne accroche, réceptions douces), artificielle (rapide, accrocheuse, un peu instable). Ordre de vitesse vérifié par test : glacée > artificielle > damée > fraîche > poudreuse > profonde, et damée > bosselée.

## Commandes
Clavier : Q/A/← et D/→ virer (tapoter = léger, maintenir = appuyé), Z/W/↑ recherche de vitesse (poussée ou marche à l'arrêt), S/↓ frein, Espace saut (maintenir = charger) et se relever, R recommencer, 1/2 ski/snowboard, B assistance, C caméra confort, G déchausser/rechausser, clic droit + souris = orbite caméra.
Manette : stick gauche, R2 vitesse, L2 frein, A saut, stick droit caméra, Y discipline, X recommencer.
Tactile : joystick dynamique à gauche (haut = vitesse, bas = frein), bouton Saut, glisser à droite = caméra, boutons de réglage en haut à droite.
Assistance débutant (facultative, bouton) : vitesse plafonnée à 70, stabilité qui revient 2× plus vite, tolérances de chute ×1,5, réalignement aérien, virages clavier plus progressifs, carving facilité.
Caméra confort : pas de roulis, pas d'effet de FOV, pas de secousses, poursuite plus douce.

## Réglage
Toute valeur se change dans `GlisseConfig`. Après chaque changement : `scripts/check-game.sh jeu-ski`, puis `lune run tools/banc_glisse.luau` pour comparer les métriques. Trace CSV : `lune run tools/banc_glisse.luau sortie.csv`.

## Tests exécutés (2026-12-12)
`scripts/check-game.sh jeu-ski` (après fusion du socle Technique) : stylua OK, selene OK (std hors-ligne `roblox_offline.yml` du socle : ne vérifie pas les membres des classes Roblox), rojo build OK, `glisse_physique` 95/95, `glisse_modules` 59/59 (dont cohérence avec `Config.Limits` et `Remotes.Definitions`), `glisse_arbre` 126/126 (require résolus dans l'arbre Rojo, classes, enums et propriétés vérifiés contre la base de réflexion de Lune ; méthodes et événements non couverts), et les suites du socle toujours vertes (static, remotes, config, economy, playerdata, qa_extra, anti_exploit, perf).

## Reste à tester dans Studio (checklist)
Rien de ce qui suit n'a été exécuté. Lancer la place (`rojo build -o ski.rbxl default.project.json` ou `rojo serve`), Play. StreamingEnabled est actif (socle) : vérifier aussi que le sol est chargé au spawn et que les portes lointaines finissent par être détectées.
**Démarrage et serveur**
- [ ] La piste d'essai apparaît (Workspace.Tracks.DevTrack), spawn en haut, aucune erreur dans la sortie (serveur et client).
- [ ] Skis rouges visibles sous les pieds au spawn ; touche 2 : planche bleue, corps de profil, pied gauche devant.
- [ ] Le personnage ne tombe pas à travers la piste et ne flotte pas (pieds au ras de la neige, debout puis accroupi).
**Glisse PC (clavier/souris)**
- [ ] Accélération progressive dans la pente ; vitesse affichée cohérente ; recherche de vitesse (Z) plus rapide.
- [ ] Tapoter Q/D = petit virage, maintenir = virage serré ; carving sans perte de vitesse visible ; « carving » au HUD.
- [ ] Frein (S) : ski lent = chasse-neige, ski rapide = dérapage-arrêt ; snowboard = dérapage latéral, planche en travers.
- [ ] Snowboard : enchaîner gauche/droite donne un temps de transition perceptible mais pas pénible ; frontside plus serré.
- [ ] Zones de neige : glace plus rapide et glissante, poudreuse/profonde ralentissent (planche nettement moins), bosses secouent.
- [ ] Tremplin (zone artificielle) : décollage net à vitesse, réception dans la pente sans chute ; décollage absent sur les petits raccords.
- [ ] Ollie : maintenir puis relâcher Espace ; chargé = plus haut.
- [ ] Chute : réception à plat de haut, percuter un obstacle de la zone fraîche ou une barrière vite ; relèvement par Espace après ~0,6 s, sinon automatique.
- [ ] Remontée (-6°) : perte de vitesse ; marche avec Z si arrêté, aucun blocage.
- [ ] Chrono : départ à la porte verte, arrivée à la porte rouge, meilleur temps local ; R remet au départ et annule, sans recalage par l'anti-triche (console serveur : pas de « movement »).
- [ ] Descente rapide (glace, 100+ studs/s) : aucun recalage de position par l'anti-triche.
- [ ] Caméra : recul et FOV avec la vitesse, roulis léger en virage, recul en l'air ; C (confort) supprime roulis, FOV et secousses ; orbite clic droit puis recentrage ; pas de traversée du décor.
- [ ] G : déchausser (marche normale, caméra Roblox) puis rechausser.
**Animation (signes des articulations à confirmer)**
- [ ] Genoux qui plient vers l'avant (et non à l'envers), buste penché en avant ; sinon corriger `GlissePose.SIGNS`.
- [ ] Inclinaison dans le bon sens en virage (corps vers l'intérieur) ; chute : personnage couché.
**Mobile (téléphone réel ou émulateur Studio)**
- [ ] Joystick à gauche (haut vitesse, bas frein, côtés virage), bouton Saut (maintenir = charger), glisser à droite = caméra ; les boutons de réglage restent cliquables.
- [ ] Lisibilité du HUD, pas de chevauchement avec les commandes ; 30 FPS minimum sur la piste d'essai.
**Manette**
- [ ] Stick gauche analogique : petits angles = petits virages ; R2/L2 ; A saut ; Y discipline ; X recommencer ; stick droit caméra.
**Multijoueur (Test > Serveur local, 2-3 joueurs)**
- [ ] Les autres skieurs glissent sans saccade (réplication de la position), équipement visible, poses animées, chute visible.
- [ ] Aucune collision physique parasite entre skieurs ; pas d'erreur de débit sur les remotes.
**Durée**
- [ ] 10 minutes de descentes répétées : mémoire client stable (Developer Console), pas d'erreur accumulée.

## Intégration au socle Technique (fait sur cette branche, à valider par la session Technique)
- Remotes déclarées dans `src/remotes/Definitions.luau` (bloc « Glisse », ajout en fin de liste) : `GlisseSetDiscipline`, `GlisseSetState`, `GlisseRestart` (c2s), `GlisseRestartOk` (s2c). Gestionnaires enregistrés par `GlisseServer` via `RemoteRouter.on`.
- `src/config/Limits.luau` : `Movement.MaxHorizontalSpeed` 75 -> 130 (la glisse atteint 105-125 studs/s ; à 75 × 1,25 l'anti-triche aurait recalé les skieurs honnêtes). Test de cohérence dans `glisse_modules`.
- Retour au départ : `GlisseRestart` -> `AntiExploit.allowMovement(player, 3 s)` -> `GlisseRestartOk` -> le client se replace.
- `Shared.Signal` réutilisé pour `GlisseRuntime.events` (API `connect` / `fire`).
- Piste d'essai générée dans le dossier `Workspace.Tracks` du projet s'il est vide.
- Limite connue : la correction de position d'AntiExploit (`root.CFrame = dernière position valide`) est réécrite à l'image suivante par le contrôleur client, qui possède la position. Pour qu'elle s'applique, prévoir une remote s2c de recalage que `GlisseClient` appliquera à son état (proposition à la session Technique).

## Points d'accroche pour le lot suivant
- TrickSystem : `GlisseRuntime.events` (takeoff/land avec airYaw, switch, quality), `setSpin`, `setGrab` ; paramètre `airSpinRate`.
- Compétitions : portes de chrono et événements `chrono_*` côté client à titre indicatif ; temps officiel à mesurer côté serveur.
- PlayerData : sauvegarder discipline, assistance, caméra confort, stance (regular/goofy).
- Boutique : remplacer `GlisseEquipment` par les modèles (aucun effet sur la physique : jamais de vitesse payante).
- Qualité graphique en 4 niveaux : `GlisseEffects.quality`.

## Reprise du 2026-12-14 : correctifs de sécurité
Fusion de `claude/ski-integration` (acaefaf) : fichiers déplacés dans `src/ReplicatedStorage/Modules/Glisse`, `src/ServerScriptService/Glisse`, `src/StarterPlayer/StarterPlayerScripts/Glisse` ; mon changement de `Limits` retiré (limite dérivée de `GlisseConfig.world.maxSpeed` par Technique).
Règles serveur en logique pure : `ServerScriptService/Glisse/GlissePolicy.luau`, tests `tests/glisse_securite.luau` (73 cas ; mutation vérifiée : retirer un correctif fait échouer 7 cas).
- C1 corrigé : `GlisseRestart` refusé si mort, à pied, sans départ, fenêtre déjà ouverte (aucune prolongation) ou avant `net.restartCooldown` (5 s). Destination choisie par le serveur (`GlisseZones.restartOrder` : descente en cours, sinon dernière descente si le joueur y est encore ou à moins de `net.restartArrivalRadius` de son arrivée, sinon piste sous lui, sinon départ le plus proche ; toujours `canEnterTrack` ; `TrackSpawn` Montagne orientée vers sa porte de départ, sinon `GlisseStart`), zone chargée (`RequestStreamAroundAsync`) avant d'ouvrir la fenêtre AntiExploit (2 s), puis `GlisseRestartOk(startCFrame)` ; le client ne se déplace qu'à réception. Fin de fenêtre sans arrivée (< 20 studs) : `AntiExploit.flag` + `PositionCorrected(départ)`. Risque résiduel : 2 s de déplacement libre toutes les 5 s, signalées ; la correction complète demande une fenêtre ANCRÉE dans AntiExploit (référence = point de départ), à faire par Technique.
- E1 corrigé : `GlisseRider` collidable avec `Default` (visible des raycasts/overlaps/Touched par défaut, ne traverse pas le décor), non collidable avec lui-même.
- E2 corrigé : spawn à pied (`none`, groupe Default) ; le client confirme son état (`none` s'il est à pied, sinon la discipline via `enterRide`).
- `PositionCorrected(cframe)` appliqué par le client : nouvel état physique à cette position, vitesse nulle.
- Conventions Montagne : le chrono local lit aussi les portes taguées `TrackGate` (`Kind` start/checkpoint/finish) ; la piste d'essai Glisse n'est générée que si `Workspace.Tracks` est vide (la piste test Montagne la remplace en Studio).
- Reste ouvert (non bloquant, hors périmètre de ce lot) : lecture des zones `deepSnow` de `Config/Tracks` (intensité de neige profonde) ; M1/M2 de la revue (speedhack hors glisse, noclip) relèvent d'AntiExploit (Technique) ; checklist Studio ci-dessus.

### Tour 1 de revue (QA + sécurité, 2026-12-14) : corrections
- Sécurité H1/H2 : à l'arrivée au départ, le serveur ferme la fenêtre AntiExploit ; départ manqué -> le serveur replace lui-même la HumanoidRootPart au départ (orientation du corps via `GlissePolicy.bodyYaw`), référence AntiExploit = départ, signalement, `PositionCorrected`. Nécessite `AntiExploit.closeWindow(player, refCFrame)` (**demandé à Technique** ; appelé seulement s'il existe — sans lui, la fenêtre de 2 s court jusqu'au bout).
- M1 : réservation (jeton) puis `armRestart` APRÈS le chargement de zone : revérifie personnage, vie, discipline, jeton ; l'échéance part de l'armement. Demande jamais armée abandonnée après `restartArmTimeout`.
- M3 (collisions physiques actives) : gardées volontairement (désactiver CanCollide rouvrirait la chute à travers le sol en cas de désynchronisation) ; à vérifier en priorité dans Studio (tremblements en carving, pose de chute).
- M4 : le client compare toutes les 2 s l'attribut `GlisseDiscipline` à son état et renvoie la valeur si besoin. F4 : rayons sol/obstacles en groupe `GlisseRider` (ignorent les skieurs), liste d'exclusion rafraîchie à chaque apparition.
- F1/F2/F3 : recalage à pied appliqué tel quel ; la mort annule la demande ; départ = `TrackSpawn` le plus proche.
- QA D1 : pendant une chute, collision avec les parois et plafond de vitesse appliqués. D2 : un mur devant n'est plus pris pour du vide (rayon relancé de plus haut), sol relu après une collision, réception de travers tolérée sous `world.landMisalignMinSpeed` (15). C2 : remotes du socle récupérées indépendamment (retour au départ serveur seulement si demande ET accusé existent). Faibles : personnage mort non piloté, `spinAxis` consommée, double `onCharacter` ignoré, chrono et politique robustes aux temps non finis.
- Tests : `glisse_qa.luau` (121, strict par défaut), `glisse_securite.luau` (90). Banc inchangé (ski 34 s, snowboard 63 s, 0 chute, 0 NaN).

### Tour 2 de revue (2026-12-14) : corrections
- Sécurité : si `AntiExploit.closeWindow(player, refCFrame)` existe, le retour au départ se fait SANS fenêtre libre (le serveur téléporte la HumanoidRootPart, référence AntiExploit = départ, puis `GlisseRestartOk`). Sinon mode dégradé (fenêtre 2 s + contrôle d'arrivée, avertissement au démarrage, pas de replacement serveur qui serait défait). **Prérequis de fusion : Technique ajoute `closeWindow` (allowUntil = 0 ; last = {pos = ref.Position, t = os.clock(), cframe = ref} ; suspicious = 0).** Signalement « restart_missed » seulement si l'écart est franc (> 3 × rayon) ; délai d'armement appliqué ; contrôle d'arrivée lié au jeton.
- QA : L1 (objet au-dessus d'une lèvre de tremplin) : la relance du rayon n'accepte qu'un relief montant atteignable (`world.liftRiseSlope`). M1 (rafale décollage/réception à une lèvre au-dessus d'un vide) : `world.minAirTime` / `minAirPenetration`. L2 : événement `land.misalignIgnored` sous `landMisalignMinSpeed` (le TrickSystem ne note pas ces réceptions). `setSpin` : à appeler à chaque image (documenté).
- À vérifier dans Studio (en plus de la checklist) : skieur à 125 studs/s percutant un joueur à pied (collisions GlisseRider/Default actives : si projection, créer un groupe « Walker » non collidable avec GlisseRider), tremplin sous une arche/banderole, mur percuté de biais.
- Tests : glisse_qa 158, glisse_securite 96, glisse_physique 95, glisse_modules 61, glisse_arbre 127 ; banc : ski 34 s, snowboard 63 s, 1 décollage (tremplin), 0 chute, 0 NaN.

### Conventions de piste Montagne (2026-12-14)
Noms centralisés dans `GlisseConfig.tracks` (tags `TrackGate`/`TrackSpawn`, attributs `Kind`/`TrackId`, valeurs start/checkpoint/finish, noms de la piste d'essai), plus aucun en dur dans le code de glisse. `GlisseChrono.kindFromTrackGate`, `kindFromDevName`, `gateFromPart` (purs). Test `tests/glisse_pistes.luau` (21) : noms identiques à `TrackBuilder`, portes réelles de `piste_test` (construites comme TrackBuilder) franchies dans l'ordre le long de l'axe, aucune à contresens. Non couvert : lecture des zones `deepSnow` de `Config/Tracks`.

### Zones de neige de Montagne (2026-12-14)
`Modules/Glisse/GlisseZones.luau` (pur) lit les `zones` de `Config/Tracks` (même règle de chargement que TrackBootstrap : pistes dev en Studio ou attribut `DevTracks`). `deepSnow` -> `profonde` si intensité ≥ 0,5, sinon `poudreuse` (`GlisseConfig.trackZones`, extensible à d'autres types de zone). Priorité dans `GlisseGround` : attribut `SnowType` > zone > matériau. Coût : rejet par boîte englobante (0,05 µs hors zone), projection exacte dans la zone (~20 µs, Lune). Test `tests/glisse_zones.luau` (20) : zone réelle `powder1` de piste_test, limites, robustesse, ralentissement mesuré (ski ralenti, planche moins). Non testé dans Studio.
AntiExploit.closeWindow fourni par Technique (255fe0c) : le retour au départ sans fenêtre est actif.

### Revue d'intégration (Technique, 2026-12-14)
Retour au départ refusé (et revérifié à l'armement) si : assis (`SeatPart`, remontée), attribut serveur `OnLift` (personnage ou joueur — **à poser par LiftService, demandé à Montagne/Technique** : aujourd'hui l'état de remontée n'est visible qu'au client), `InMatch`, zone `NoGlide`, ou hors piste (`GlisseZones.onTrack` : largeur jouable d'une piste Config/Tracks et ≤ 15 studs de la neige, ou boîte de la piste d'essai). Mode dégradé : `closeWindow` aussi à l'arrivée. Tests glisse_securite 115.

## Freestyle, effets, commandes de figures (2e vague, 2026-12-16)
- **Figures et combos** : `Modules/Glisse/GlisseTricks.luau` (pur, partagé). Rotation landée (multiples de 180°, tolérance 40°, max 1080), grabs (mute, indy, nose, tail, method ; maintien ≥ 0,25 s), temps de vol, bonus switch, réception limite = moitié. Combos : fenêtre 2,5 s au sol, multiplicateur 1 + 0,25/figure plafonné à ×3 (8 figures), chute = combo perdu, plafond 3000/figure et 20000/session. Réglages : `GlisseConfig.tricks`. Rotation de figure relevée (ski 7,2 rad/s, planche 8,4) pour qu'un 360 tienne sur un tremplin moyen (~0,9 s de vol).
- **Score validé serveur** : `ServerScriptService/Glisse/FreestyleValidator.luau` (pur) + `FreestyleService.server.luau`. Dans une zone taguée `FreestyleZone` (`GlisseConfig.freestyle.zoneTag`), le serveur échantillonne la HumanoidRootPart à 30 Hz (sol par raycast serveur, lacet corrigé de la posture), détecte les phases en l'air et les valide : parabole ajustée (accélération = −gravité de glisse ± 35 %, résidu ≤ 1,5 stud), vitesse de rotation ≤ (airSpinRate + airYawRate) × 1,25, durée ≤ 4 s ; phase sous-échantillonnée = pas de figure sans sanction. Le client n'envoie QUE l'annonce d'un grab (`GlisseTrickGrab(grab, maintien)`), acceptée seulement pendant une phase en l'air vue par le serveur, une fois par saut, maintien borné par la durée observée. Rejets suspects -> `AntiExploit.flag`.
- **Contrat Compétitions / Économie** : fin de session (sortie de zone 3 s, 180 s max, changement de discipline, mort) -> plan `{ rewardKey = "freestyle", quality = score / 6000 borné, result = "finish", txId = "freestyle:<guid>:<userId>" }` -> `Progression.reportPlan` (anti-répétition, montants `Config/Rewards.freestyle`, mission `freestyle_scored`) ; chaque figure validée -> `Missions.report("trick_landed")`. Pas de récompense sous 10 s ou 300 points. Résultat validé renvoyé au client : `FreestyleResult({score, tricks, combos, bestCombo, rewarded})`. Remotes ajoutées à `Remotes/Definitions` (bloc Glisse) : **à valider par Technique**.
- **Client** : `TrickSystem.luau` (score indicatif, mêmes règles) ; commandes : Maj gauche / R1 / bouton tactile « Figure » = le virage devient rotation en l'air ; F / B / bouton « Grab » = grab selon la direction (avant nose, arrière tail, gauche mute, droite indy, neutre method). Caméra : en l'air, suit la trajectoire, pas la rotation. Physique : événement `land.alignQuality` (alignement seul, même définition que le serveur).
- **Effets** (`GlisseEffects`, locaux) : nuage de poudreuse selon la neige (poudreuse, profonde, fraîche), traces au sol (Trail, transparence selon la neige), gerbe de réception renforcée en poudreuse. Réglages `GlisseConfig.effects`. Piste d'essai : zone `FreestyleZone` autour du tremplin.
- **Tests** : `tests/glisse_freestyle.luau` (54) : figures, combos, vraie physique ski/planche (client = serveur), triches (vol stationnaire, rotation impossible, téléportation, vol trop long), grabs, plan, contrat remote/Progression, caméra. Banc `tools/banc_freestyle.luau` : accord client/serveur 36/36 (±15 %), 0 faux rejet sur sauts honnêtes à 20-30 Hz, triches aléatoires rejetées à 100 % (score 0).
- Descente libre : `DescentApi` = mesure seule (2026-12-16) ; le versement est fait par le service Descent de la session Économie.
- **Limites** : les grabs ne sont pas vérifiables par le serveur (pose non répliquée) ; leur valeur est bornée (≤ 140 points, un par saut). Le client possède sa position : une trajectoire falsifiée mais physiquement cohérente (vraie parabole, rotation dans les bornes) passe ; son score reste plafonné et dans les règles. À tester dans Studio : fréquence réelle de réplication de la racine (30 Hz supposés), seuil `airHeight` sur la vraie neige du snowpark, lisibilité des boutons Figure/Grab, coût des Trail à 40 joueurs.
