# Jeu 2 Rodeo : zoo visible hors course (retour v87)

Branche `claude/jeu2-hub-zoo-visible` (base `claude/jolly-cannon-w2wx5h`). Rien n'a été publié.

## Retour utilisateur (Studio v87)
« Le bateau n'apparaît pas. Sans JOUER, on est bloqué près d'un canon sur une grande ligne droite. On doit voir notre zoo tout le temps, sauf en course. »

## Cause (confiance élevée, jamais vue en rendu)
1. Les FBX de `blender/make_structures.py` (bateau ×3, enclos ×3, canon) ont `UnitScaleFactor = 1` (centimètres) : Roblox les importe environ 100 fois trop grands. Le canon avait déjà été corrigé, mais pas le bateau ni les enclos (bateau d'environ 3 800 à 7 600 studs, enclos d'environ 1 000 studs).
2. Le hub était posé 160 studs **au-dessus de la piste**, avec le joueur libre (non ancré) à `Origin + 7`, c'est-à-dire dans la coque géante. Il traversait le maillage et tombait sur le sol de la piste (Y = 0), juste à côté du canon. Le filet anti-vide ne réagit que sous Y = -40. La caméra du hub suivait le joueur, donc on voyait le canon et la ligne droite.

## Changements
- `HubScene.lua` (nouveau, pur) : `fitLongest`, `ellipseCover` (la coque couvre les 4×3 enclos), gabarits (enclos 8-16 studs, bateau 60-170 studs, sinon forme procédurale), `footprint`, `visibility`, `wander`.
- `AssetLoader` : `fitLongest`, `bounds`, `placeBottomAt`, `asDecor` (décor ancré, sans collision ni requête ni contact).
- `BoatFactory` : bateau importé tourné (longueur selon X), mis à l'échelle et posé (pont à `Origin.Y + 4`). Les gabarits « Emplacement » sont cachés. Enclos ramenés à 11 studs et posés sur le pont (avant : 0,5 stud dans le pont). Visiteurs ramenés à environ 5 studs de haut. Si un modèle reste hors gabarit, on repasse en forme procédurale. Les animaux sont marqués `HubPen`/`HubSeed`.
- Serveur : hub déplacé 1 500 studs derrière la piste (Z), joueur figé (ancré) sur le pont. La piste (segments, canon, monture) est retirée de la scène au hub et remise au départ de course (`setTrackShown`). Le message `Hub` envoie le centre des enclos et `Span`.
- Client : `HubCamera.frameZoo` (vue à environ 45° centrée sur les enclos, recul calculé). `HubZoo.lua` (nouveau) : cavalier caché au zoo, animaux qui se promènent dans leur enclos, fondu blanc court au départ et au retour.
- `RenderDiag` : ligne `[HubDiag]` 1 s après l'arrivée au zoo, puis toutes les 5 s pendant 20 s. Elle donne pv, caméra, pitch/yaw, source et taille du bateau et d'un enclos, camDist, pièces visibles, piste/canon, cavalier, et un verdict (BOAT_GIANT, PEN_GIANT, TRACK_VISIBLE…).

## Vérifié / non vérifié
- Tests Lune verts (nouveau `tests/hubzoo.luau`, et `runtime.luau` mis à jour : joueur ancré au hub, piste retirée puis remise). `stylua --check` propre, `rojo build` OK.
- **Vérifié seulement par mocks** (aucun rendu) : la mise à l'échelle utilise des boîtes factices qui imitent un import à 100× ; le cadrage est calculé (projection), pas vu. Le faux runtime ne charge aucun asset : le chemin « asset » de BoatFactory n'y tourne pas, seul le repli procédural y est exécuté.
- À faire dans Studio : lire les lignes `[HubDiag]`. On attend `boat=asset`, `boatSize` d'environ 100-115 de long, `penSize` d'environ 11, `track=0 cannon=0 rider=0 verdict=OK`.
