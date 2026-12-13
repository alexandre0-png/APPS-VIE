# Jeu 2 : Rodéo — implémentation des retours de test v95

Source : `Jeu-2-Rodeo-RETOURS-TEST-V95.md` (retours utilisateur du 2026-12-13). Règles : `Jeu-2-Rodeo-REGLES-DE-BASE.md` (prime). Branche `retours-course` (base f36955f).

## Course (R1, R2, R7, R8, R10 caméra)

### R1 : animaux sauvages plus rapides
- `WildMotion.CONFIG.FracMin/FracMax` : 0,10/0,30 → **0,20/0,45** de la vitesse du joueur. La dérive naturelle (sinusoïde 1,2-3,5 studs, 3,5-7 s), la séparation et le contournement des obstacles ne changent pas.
- Référence : `audit-final/J-mesures-videos-reference.md` §3.3 : 10-30 % mesurés de façon indirecte, ±50 % relatif (buffle ~6 m/s, éléphant ~9 m/s pour un cavalier à 16-34 m/s) ; 20-45 % reste dans la fourchette haute.
- Conséquence : les animaux sont rattrapés moins vite (le cavalier gagne 55-80 % de sa vitesse sur eux, au lieu de 70-90 %). Le bot du banc `runtime.luau` saute maintenant à moins de 26 studs de l'animal (avant 30). C'est un réglage du bot : ses assertions ne changent pas.

### R2 : le saut n'arrête plus le joueur
| Réglage (`GameConfig.Flight`) | Avant | Après |
|---|---|---|
| Décroissance en l'air | ×0,75/s sans plancher | ×0,75/s jusqu'à **80 %** (`AirFloor`) |
| Plancher absolu en l'air, freinage compris | aucun | **75 %** de la vitesse d'avant-saut (`AirMinFrac`) |
| Freinage au-dessus d'un animal | ×0,35 toutes les 0,2 s, jusqu'à 6 % (presque l'arrêt) | ×0,85 toutes les 0,2 s, jusqu'à **75 %** |
- Cause de l'arrêt et de l'exploit « je saute, j'attends » : au-dessus d'un animal (ou de plusieurs côte à côte), le freinage ramenait le cavalier à 6 % de sa vitesse, et les sauvages, réglés sur la vitesse du joueur, ralentissaient avec lui. Toute la scène s'arrêtait donc pendant le vol.
- Le vol reste borné : `Duration` ≤ AirMax × 1,5 + Grace. Après ce délai, on tombe (« Missed » = défaite, règle de l'utilisateur), sauf pendant la protection de départ ou de revive (3 s), dans le tutoriel, et lors d'une projection par la colère. Dans ces trois cas, le joueur est remis en selle à au moins 75 % de sa vitesse.
- La monture quittée s'arrête toujours (règle de base R6). C'est un simple visuel (fantôme), elle ne bloque rien.
- Vitesse nulle exploitable, cas par cas : Taming (aucun effet sur la vitesse) ; ProtectRamp (35 % → 100 % en 3 s) ; pause solo (gel volontaire, 3 par course, reprise automatique après 120 s, refusée en vol). Seul le tutoriel ralentit volontairement la monture à son plafond d'étape.
- Tests : `tests/sautattente.luau`, vrai serveur sur faux runtime :
  - sauter et attendre sur une piste vide finit par une défaite (Missed), même en commençant pendant la protection ;
  - une rangée de 5 animaux côte à côte sous l'arc ne fait jamais descendre la vitesse sous 75 %, et le cavalier avance à chaque image (sur la base f36955f, le minimum mesuré était 6 %) ;
  - un bot qui ne fait que sauter et attendre au milieu des animaux finit par perdre.
- `flight.luau` et `saut.luau` sont adaptés à la nouvelle règle : les anciennes assertions « presque l'arrêt » et « vitesse finale < 80 % » sont remplacées par « ≥ 75 % ».

### R7 : cercle de capture pour une espèce déjà possédée
- Aucune condition « nouvelle espèce » dans le code :
  - côté serveur, `finishCapture` lance toujours `Capture.start` et envoie `Mounted` avec `TameTime` ;
  - côté client, `Mounted` lance toujours `TameRing:Start`.
  
  Vérifié sur le vrai serveur (`tests/captureconnue.luau`) : un buffle de base déjà possédé donne le même `Mounted`, le même cercle (3 s) et un `Captured` avec New = false.
- Cause probable de l'impression : rien ne se voyait à la fin d'une capture déjà possédée. L'annonce 3D était réservée aux variantes Rare et plus, et le toast « NOUVELLE ESPÈCE » aux nouveautés. De plus, la piste du cercle était gris foncé, fine et presque au ras du sol.
- Correctifs :
  - annonce « CAPTURÉ ! » à **chaque** capture (`RaceFX.announceText` ; la rareté s'affiche à partir de Rare) ;
  - cercle plus épais (0,6 stud, boss 0,8), posé à 0,3 stud du sol, avec une piste claire (235, 235, 225) visible dès l'atterrissage.
- La récompense de collection (Dex, variante, XP) reste réservée aux nouveautés, comme avant.
- Studio requis : vérifier que le cercle se voit bien sur chaque biome.

### R8 : zone grise en rejouant vite
- Cause **non établie sans Studio**. Ce qui est vérifié (`tests/runreveal.luau`, vrai serveur) : au moment où `RunStarted` part, la nouvelle piste est déjà dans la scène (dossier parenté, sol sous le cavalier, monture). C'est vrai après un REJOUER immédiat comme après « zoo → JOUER » rapide. Le serveur n'envoie donc pas le départ avant la piste.
- Hypothèses côté client :
  - la piste réapparaît d'un coup (dossier re-parenté au départ) et met du temps à être répliquée, pendant que la caméra est déjà placée ;
  - un voile de transition (couleur ciel grisée) est resté posé.
- Correctifs de robustesse :
  - `RunReveal` (pur) avec `HubZoo.revealRun` : au `RunStarted`, le voile reste posé jusqu'à ce que le client voie le sol de la nouvelle piste sous le cavalier **et** la monture, avec un minimum de 0,1 s et un maximum de **1,5 s**, puis il s'efface en 0,45 s ;
  - chien de garde : aucun voile plein écran ne survit à son échéance (voile du canon : 5 s). Un retrait forcé est journalisé `[RenderDiag] voile retire de force : phase=… tenu=…`.
  - `RenderDiag` :
    - nouvelle ligne précoce à 0,12 s après le départ ;
    - champ `lookhit=` : pièce visée par l'axe de la caméra, ou `sky` ;
    - verdict `GREY:NO_GROUND` (la caméra ne vise que le ciel ou le brouillard) et `GREY:NO_TRACK` (aucune pièce de piste près de la caméra) ;
    - les verdicts existants `OCCLUDED_BY:<nom>` et `UI_OVERLAY:<nom>` donnent toujours le nom de la pièce ou du cadre en cause.
- À faire dans Studio : rejouer vite trois fois, puis relever les lignes `[RenderDiag]`. Si le gris persiste : `t=0` avec `GREY:NO_TRACK` indique une piste en transit ; `UI_OVERLAY:` indique un cadre (son nom est donné) ; une ligne « voile retire de force » indique un voile oublié.

### R10 : caméra de course
- Sources consultées (recherche web 2026-12-13, aucun code ni asset copié) :
  - fiche Gamepressure : « action presented in isometric projection » ;
  - test Multiplayer.it : « visuale isometrica » ;
  - fiche growa-garden.io : « viewed from an isometric angle… a slightly raised angle » ;
  - test TouchArcade : les animaux « stampede up the screen », donc caméra derrière le cavalier, la course monte vers le haut de l'écran ;
  - impressions 0 % Imagination : « always viewing it from an angle » ;
  - mesures de deux vidéos de référence (`audit-final/J` §2) : pitch ~45° ±8°, cavalier à ~0,55 de la hauteur d'écran, ~45-60 m visibles devant et ~20 m derrière, environ 15 largeurs de cavalier en largeur, perspective modérée, caméra sans tangage pendant les sauts.
  - Le wiki fandom n'était pas joignable depuis la session (domaine non autorisé).
- Valeurs (`CameraRig`) :

| Grandeur | Avant | Après | Référence |
|---|---|---|---|
| Élévation (`PitchDeg`) | 60° | **52°** | ~45° ±8° |
| Cavalier à l'écran (`RiderScreenY`) | 0,68 | **0,55** | 0,50-0,62 |
| FOV vertical | 55 | 55 (inchangé) | perspective modérée |
| Recul de course (`RaceZoomOut`) | ×1,12 | ×1,12 (inchangé) | règle R11 |
| Visible devant / derrière (portrait 390×844) | ~179 / ~45 studs | **~188 / ~64 studs** | ~140-190 / ~62 (1 m ≈ 3,1 studs) |

- Stabilité inchangée : filtre `CameraStabilizer`, cap fixe, pas de tangage pendant les sauts, distance recalculée selon l'écran (portrait : largeur visible ; paysage : `MinDistance`).
- Tests mis à jour :
  - `vuev3` : élévation dans la plage 45 ± 8, cavalier à 0,55 ;
  - `renderdiag` : cavalier « mi-hauteur ou dessous » au lieu de « tiers inférieur ».
  - `difficulte` reste vert : la profondeur visible passe de 179 à 188 studs (borne du test : 200). La simulation du bot humain est inchangée (5/12 morts avant 5 000 m).
- Non repris : le décalage latéral de la référence (cavalier dans le tiers gauche pour garder une courbe dans le cadre), car notre couloir est droit.
- Risques :
  - avec une caméra plus basse, un grand arbre juste derrière le cavalier peut le masquer en partie (`OCCLUDED_BY` le signalera) ;
  - à juger sur un vrai téléphone.

### Vérifications
`tools/run_tests.sh` rc=0 (aucun « ECHEC »), `stylua --check src` propre, `rojo build default.project.json` OK. Rien n'a été vu dans Studio.
