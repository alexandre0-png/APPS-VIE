# Jeu 2 Rodéo : saut libre, plongeon, densité d'animaux (retour Studio v87)

Branche `claude/jeu2-gameplay-saut` (base `claude/jolly-cannon-w2wx5h`). Rien de publié.

## Retour utilisateur traité
Pas assez d'animaux, parfois tous groupés ; zone de saut trop grande ; on ne pouvait pas sauter sans cible ; pas de touche pour atterrir sur un autre animal en l'air ; ralentissement près d'une caisse ; il faut ralentir au-dessus d'un animal pour se poser dessus.

## Ce qui change
- **Animaux** (`Spawner`) : densité de 2,5 à 6,5 par segment de 150 studs (mesuré sur 50 graines : 2,9 / 4,3 / 5,6 contre 0,8 / 1,5 / 2,2 avant). Petits troupeaux de 2 à 4 (40 %), jamais tout le segment. Échantillonnage stratifié sur l'espace libre du segment (une tranche par groupe), groupes à 22 studs l'un de l'autre, 7 studs minimum entre deux animaux, couloir différent d'un groupe à l'autre. Budget : 8 par segment, soit 40 modèles au plus.
- **Saut libre** : Espace, glisser vers le haut, R2/A, ou le bouton lasso en selle (E, X, appui long, clic maintenu) font **toujours** sauter. Le client ne vérifie plus de cible (`TouchGesture.hasTarget` supprimé). Le serveur vérifie seulement le délai `Flight.Cooldown`.
- **Plongeon en l'air** : le bouton lasso (E, X, clic ou toucher bref, et aussi Espace/A en l'air) vise l'animal le plus proche **devant ou en dessous** à 16 studs au plus (`Flight.DiveRange`, `DiveBehind` 4). Corde de 0,1 s, puis traction de 0,18 à 0,3 s. La cible est choisie par le serveur (événement `Target` avec `Pos`) et surlignée par le Highlight jaune unique. Hors de portée : rien ne se passe et la trajectoire continue.
- **Zone d'accroche** : cercle de 9 studs (`Flight.CatchRadius`, plancher 8) au lieu d'environ 21,7. `LassoRange` (lasso hors selle) passe à 10.
- **Freinage au-dessus d'un animal** : dans la zone d'accroche, la vitesse horizontale est multipliée par 0,35 toutes les 0,2 s, sans descendre sous 6 %, pendant 0,9 s au plus par saut. Rien au-dessus d'un obstacle ou du vide. À la fin de l'arc, si un animal est sous le cavalier, il s'y pose sans rien presser.
- **Retombée sans animal** : plus de défaite. Le cavalier retombe en selle de sa monture (événement `Remount`). Les obstacles restent mortels, en vol comme au sol.
- **Caisses** : la caisse n'a jamais ralenti la monture (`CanCollide=false`, la vitesse serveur ne dépend pas des caisses). Le ralentissement venait des **plafonds d'allure du tutoriel** : la monture freine sur 22 m avant 60 m (étape esquive) et avant 170 m (étape lasso), et deux caisses étaient posées à 62 m et 170 m. Elles sont déplacées à 100 m et 185 m, et un test interdit toute caisse dans une zone de ralentissement.
- **Tutoriel (bulle 2)** : « Espace pour sauter, E pour le lasso » / « Glisse vers le haut, puis touche : lasso » / « A pour sauter, X pour le lasso ».

## Vérifié (Lune) / non vérifié
- Exécuté : `tools/run_tests.sh` (rc=0). Nouveaux tests : `spawn` (densité, dispersion sur 50 graines, budget, animal de départ), `flight` (zone 8-10, freinage, pose sans maintien, plongeon 0,25-0,4 s, hors portée = retombe, diveTarget), `ridefeel` (saut sans cible, toucher bref en l'air), `tutorialcourse` (aucune caisse dans une zone de ralentissement), `runtime` (vrai serveur sur faux DataModel : saut libre et retour en selle, vitesse constante à travers 120 caisses, surlignage seulement sur la cible du serveur).
- **Non vérifié, seulement par mocks** : le ressenti (vitesse du plongeon, force du freinage, lisibilité du Highlight et du cercle de 9 studs), le retour de la monture sous le cavalier (interpolation `Switch` depuis le fantôme), le toucher bref sur mobile, les performances avec 40 animaux animés. À tester dans Studio.
