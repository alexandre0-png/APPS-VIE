# F - Audit controles et camera (jeu-2-rodeo, lecture seule)

Fichiers : `src/StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua` (WRC), `TutorialUI.lua`, `ReplicatedStorage/WildRush/{TouchGesture,Guide,CameraRig,CameraStabilizer}.lua`. Rien n'a ete execute (analyse statique, non teste dans Studio).

## Bilan
Les entrees sont fonctionnelles mais trop nombreuses : 3 chemins pour sauter, 2 pour plonger, et un texte d'aide qui decrit mal ce qui se passe. La camera est saine : ordre RenderStep correct, lissage exact, aucune lecture de la molette.

Ordre de rendu : RideFX Camera-2, Details Camera-1, PlayerModule 200, WildRushCamera Camera+1. La camera ecrase donc le script par defaut chaque image.

## Defauts (S1 = bloquant, S2 = gene reelle, S3 = mineur)

### S1-1 Controles Roblox par defaut parfois jamais coupes (tutoriel mobile)
- `WRC:1866-1886` charge PlayerModule en `task.spawn` (jusqu'a 10 s). `setDefaultControls(false)` est un no-op tant que `defaultControls == nil` (`WRC:1876-1881`).
- Le tutoriel demarre en course des la connexion (`WRC:2775`). Si RunStarted arrive avant le chargement, le joystick et le bouton de saut Roblox restent a l'ecran toute la course. La demande n'est jamais rejouee.
- Scenario : premier lancement sur telephone. Le joystick Roblox se superpose au geste de glissement, et Espace saute le personnage invisible.
- Correctif : stocker `wantDefaultControls` ; une fois `defaultControls` obtenu, appliquer `setDefaultControls(wantDefaultControls)`.

### S1-2 Aide texte fausse ou trompeuse : « lasso » alors que E, clic maintenu et appui long font SAUTER en selle
- `WRC:2806-2808` affiche « E OU CLIC MAINTENU (0,4 s) SUR UNE CIBLE = LASSO » et « APPUI LONG SUR UNE CIBLE = LASSO ».
- En selle, E, le clic maintenu et l'appui long envoient `Tame(true)`, c'est-a-dire un saut (`WRC:2007-2010, 2088-2092`, serveur `1684-1706`). Le plongeon n'existe qu'en l'air, et le serveur choisit la cible : on ne vise rien.
- Consequence : le joueur ne comprend pas que le lasso demande saut puis plongeon.
- Le meme message ne mentionne ni les fleches ni la manette. Il affiche le texte PC sur manette ou ecran tactile hybride.
- Correctif : un texte unique par plateforme, par exemple « A/D : esquiver · ESPACE : sauter · ESPACE en l'air : lasso ». Tactile : « Glisse : esquiver · Haut : sauter · Touche en l'air : lasso ». Manette : « Stick : esquiver · A : sauter · A en l'air : lasso ».

### S2-1 Detection de plateforme incoherente et figee
- `TutorialUI.device()` (`TutorialUI:45-56`) : Touch seulement si `not KeyboardEnabled`. Le message de course (`WRC:2806`) teste `TouchEnabled` seul.
- Portable tactile : la bulle dit « A / D », le bandeau dit « Glisse ».
- PC avec manette : la bulle affiche « Touches A / D » alors que le joueur utilise la manette. Les textes « Stick gauche / droite » et « A pour sauter, X pour le lasso » ne s'affichent que sur console ou appareil sans clavier.
- Rien n'ecoute `UserInputService.LastInputTypeChanged`. Changement de plateforme en cours de partie : le texte reste faux.
- Correctif : une fonction `inputKind()` partagee, basee sur `GetLastInputType()`, rappelee sur `LastInputTypeChanged` avec `tutorialUI:Refresh()`.

### S2-2 Texte du tutoriel etape 2 : « E pour le lasso » inexact
- `Guide.lua:67-69` : « Espace pour sauter, E pour le lasso ». E saute aussi en selle (`WRC:2088-2092`), et Espace plonge en l'air (`WRC:2081-2085`).
- Un joueur qui appuie sur E au sol saute sans lancer de lasso, puis croit que le jeu est casse.
- L'etape ne valide que l'evenement `RopeThrown`, qui exige saut puis plongeon.
- Correctif : « Espace : sauter. Re-Espace en l'air : lasso ». Tactile : « Glisse vers le haut, puis touche en l'air ». Manette : « A : sauter, A en l'air : lasso ». Supprimer E et X de l'aide, et les garder comme alias silencieux.

### S2-3 Touches coincees apres perte de focus
- Aucun handler `WindowFocusReleased`, `MenuOpened` ou `TextBoxFocused`.
- Scenario : A ou D maintenu, Alt-Tab, relache hors fenetre. `keyLeft` ou `keyRight` reste vrai (le `InputEnded` n'est pas livre) et le cavalier derive seul jusqu'a la prochaine pression.
- Meme cas pour un doigt qui reste enregistre.
- `WRC:2111-2137` n'a pas non plus de garde sur `processed`, ce qui est correct ici.
- Correctif : sur `UserInputService.WindowFocusReleased`, remettre `keyLeft`, `keyRight`, `touchLeft`, `touchRight` a false, `touch` et `mouseGesture` a nil, appeler `setHold(false)` puis `sendDirection()`.

### S2-4 `touch` jamais remis a nil en fin de course
- `onRunEnded` (`WRC:2542-2570`) remet `touchLeft/touchRight` mais pas `touch` ni `mouseGesture`.
- `TouchStarted` (`WRC:2017`) ignore tout nouveau doigt si `touch ~= nil`. Si le `TouchEnded` est perdu (changement d'app, rotation, doigt sur un bouton Roblox), les gestes sont morts jusqu'au `TouchEnded` du doigt fantome.
- Correctif : dans `onRunEnded` et au debut de RunStarted, mettre `touch = nil` et `mouseGesture = nil`. Ajouter un garde-fou : si `touch.Input.UserInputState == End`, le liberer.

### S2-5 Stick manette ecrase le clavier
- `WRC:2140-2146` : `keyLeft = x < -0.35` et `keyRight = x > 0.35`, sans condition. Stick au centre, `keyLeft` repasse a false meme si A est maintenue.
- Le meme bloc n'est pas filtre par `active` : en hub, le stick envoie `Move`, ignore par le serveur mais inutile.
- Il n'y a pas non plus de croix directionnelle (DPadLeft/DPadRight).
- Correctif : variables separees `padLeft/padRight`, combinees dans `sendDirection`. Ajouter `DPadLeft` et `DPadRight`.

### S2-6 Gestes tactiles : vraie entree double
- Un glissement vers le haut fait sauter via `Jump` (`WRC:2051`), mais s'il part en diagonale (>22 px lateral), le meme geste change aussi de voie (`WRC:2049-2050`).
- Seuils : `SwipeX = 22 px` pour la direction, `DeadZone = 14 px` pour l'appui long, `HoldTouch = 0.5 s`. 22 px (environ 6 % d'un ecran portrait) est tres sensible. Un pouce pose qui tremble change de voie, et un appui long de 0,5 s tombe mal sur un telephone.
- Apres un saut au glisse, le doigt est toujours pose et `touch.Gesture.Moved` est vrai. Pour plonger, il faut lever le doigt puis retoucher, en quelques dixiemes de seconde de vol.
- Correctif minimal : `SwipeX = 36`, `HoldTouch = 0.35` ; en l'air, accepter un second doigt, ou un tap meme sans lever le premier. Ou supprimer l'appui long en selle (saut = glisse haut uniquement).

### S3-1 Clic souris sur le HUD
- `WRC:2097-2102` : seul `processed` filtre. Un clic sur un TextLabel du HUD (`Active=false`) ou sur une zone vide declenche le geste. Le clic maintenu 0,4 s fait sauter, ce qui est voulu, mais aussi apres un clic de menu qui s'est ferme (panneau ferme pendant le maintien).
- Le geste n'est pas reinitialise au demarrage de course (`mouseGesture` cree au hub, declenche des RunStarted). Correctif : annuler `mouseGesture` dans RunStarted et onRunEnded.

### S3-2 Controles par defaut actifs au hub
- `setDefaultControls(hubMode)` (`WRC:2730`). Le personnage est ancre avec `WalkSpeed` et `JumpPower` a 0 (`WildRushServer:676-681, 1039-1043`), donc joystick et bouton de saut Roblox s'affichent au hub sur mobile sans rien faire, et s'ajoutent aux boutons du HUD.
- Correctif : `setDefaultControls(false)` aussi au hub.

### S3-3 Aucune aide permanente, aucun rappel
- `Help` n'est declenche que par `GuideRemote` serveur ; aucun bouton « ? » ni rappel des touches dans le hub, la pause ou la fin de course.
- Hors tutoriel, le seul rappel est le bandeau du debut de course (`messageLabel`), efface par les messages suivants.
- Correctif : une ligne discrete en bas pendant les 10 premieres secondes de chaque course, par plateforme, et un « ? » dans la pause.

### S3-4 Bulle non remise en forme a la rotation
- `Layout()` n'est appelee que par `Refresh()`. `layoutHud` est branchee sur `AbsoluteSize` (`WRC:933`) et appelle `tutorialUI:SetHud(L)` (`WRC:929`), donc la bulle est bien repositionnee. Rotation : la camera de course recalcule sa distance via la cle `vw*10007+vh` (`WRC:2306-2309`), ce qui est correct. Pas de defaut ici.

## Camera
- **Ordre de rendu** : correct (voir en tete). RideFX ecrit la racine a Camera-2, la camera lit `rideFX.Focus` (pose lissee sans cosmetique) a Camera+1. Si RideFX plante, `rideFX = nil` et la camera retombe sur la racine (`WRC:2315-2317`).
- **Tremblement** : pas de source. Filtre critiquement amorti independant de dt (`CameraStabilizer`), anticipation plafonnee a 14 studs, secousse volontaire seulement apres canon et colere (`WRC:2821, 2826`). `SnapDist` 40 studs recale sur une teleportation.
- **FOV** : cible 55 en course, +3 a +9 en vol (`WRC:2839`), lerp `dt*6` apres le recalage (`WRC:2353`). Au hub, `camera.FieldOfView` est affecte brut (`WRC:2291`), ce qui est correct puisque `cameraSnap` recale le FOV au retour en course (`WRC:2340-2342`).
- **Molette et zoom joueur** : sans effet, `CameraType = Scriptable` force a chaque image (`WRC:2260`). `CameraMaxZoomDistance` et `MouseBehavior` ne sont pas modifies ; sans risque.
- **CameraType non restaure** : jamais remis a Custom, hub compris (`Scriptable` partout). C'est coherent avec le jeu, pas un defaut.
- **Respawn** : la camera ne fait rien tant que `HumanoidRootPart` manque (`WRC:2256-2258`). Pendant ces images, PlayerModule reprend la main (Custom au respawn) puis `Scriptable` est restitue. Un court flash est possible, S3. Correctif : si pas de racine, garder `CameraType = Scriptable` sans toucher a la CFrame.
- **Fondu de transition hub, course** : `cameraSnap = true` aux actions `Hub` et `RunStarted`, fondu `HubZoo.transition`. Pas de defaut visible.
- **Decouverte (ralenti)** : `Lerp(desired, dt*8)` depuis la CFrame du frame precedent, secousse comprise (`WRC:2344-2352`). Cumul de la secousse dans le lissage, imperceptible.

## Textes du tutoriel contre entrees reelles
| Plateforme | Bulle etape 1 | Reel | Bulle etape 2 | Reel |
|---|---|---|---|---|
| PC | A / D pour esquiver | A, D et fleches : OK | Espace saut, E lasso | E = saut en selle, plongeon en l'air. Espace en l'air = aussi plongeon. Trompeur |
| Tactile | Glisse gauche / droite | OK (seuil 22 px) | Glisse haut puis touche | OK mais doigt a lever |
| Manette | Stick gauche / droite | OK (seuil 0,35) | A saut, X lasso | R2 aussi saute ; A en l'air plonge aussi |
- La bulle des appareils hybrides (clavier + tactile, clavier + manette) donne les touches clavier.
- Etape 3 sans texte : l'etape se termine seule a l'arrivee, c'est correct.

## Priorites
1. S1-1 (controles Roblox encore visibles), S1-2 (bandeau faux), S2-2 (bulle E/lasso).
2. S2-3, S2-4 (entrees coincees : le joueur dit « ca bug »).
3. S2-1, S2-5, S2-6, puis S3.
