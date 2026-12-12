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

Signature mesurée au banc (`lune run tools/banc_glisse.luau`) :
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

## EN PAUSE (2026-12-12, décision de l'utilisateur) : à faire à la reprise
Dernier état : branche `claude/ski-glisse`, socle `1acb797` fusionné, check-game vert. Revue QA interrompue (limite d'API, aucun fichier produit) ; revue sécurité faite (statique), défauts NON corrigés :
1. Fusionner `claude/ski-integration` (≥ `acaefaf`) et déplacer les fichiers : `src/modules`→`src/ReplicatedStorage/Modules`, `src/server`→`src/ServerScriptService`, `src/client`→`src/StarterPlayer/StarterPlayerScripts`, `src/config`/`src/remotes`→`src/ReplicatedStorage/…` ; corriger les chemins des tests et du banc.
2. Retirer mon changement `Limits.Movement.MaxHorizontalSpeed = 130` (Technique dérive la limite de `GlisseConfig.world.maxSpeed`).
3. Appliquer la remote s2c `PositionCorrected(cframe, reason)` côté client : nouvel état physique à cette position, vitesse nulle.
4. CRITIQUE — `GlisseRestart` : appeler toutes les 1,4 s prolonge sans fin `AntiExploit.allowMovement` (anti-triche de mouvement neutralisé). Correctif : destination imposée par le serveur (CFrame de GlisseStart envoyé dans `GlisseRestartOk`), pas de prolongation, cooldown serveur, refus si mort / discipline « none », fenêtre ancrée (≈1 s, rayon ≈15 studs) à faire ajouter dans AntiExploit par Technique ; `RequestStreamAroundAsync` avant l'accusé.
5. ÉLEVÉ — groupe `GlisseRider` : invisible aux raycasts/overlaps par défaut (futur Snow Battle) et Touched probablement inopérants. Créer un groupe de requête documenté dans INTERFACES, ou n'activer GlisseRider que pendant la glisse.
6. ÉLEVÉ — réapparition en mode marche : le serveur impose « ski » + GlisseRider, le client ne renvoie pas « none » → chute à travers le sol. Démarrer en groupe Default côté serveur ; client : toujours renvoyer la discipline courante au spawn.
7. MOYEN — speedhack non détecté hors glisse (seuil global) et noclip invisible : seuil par contexte (réglé par Technique), raycast serveur contre les pièces taguées barrière.
8. FAIBLE — connexions DescendantAdded par personnage, `setGroup("Default")` écrase d'autres groupes, course onCharacter / SetDiscipline.
9. Vérifier les conventions de la piste de Montagne (attribut SnowType, portes ChronoStart/ChronoFinish, GlisseStart) et relancer la revue QA, puis la checklist Studio ci-dessus.
