# Jeu 2 Rodéo : décor v3 « plaine à falaises » (branche claude/jeu2-decor-v3)

Suite au retour sur la v76 (« il faut des murs sur les côtés, là c'est juste un chemin »). Référence : `Jeux/reference-rodeo/` (planche + images isolées).

## Ce qui change
- **Plaine (valeurs FINALES, harmonisées avec la caméra, voir IMPL-VUE-V3)** : 6 couloirs de 8 studs (48), `FieldHalf` 23, `GroundWidth` 80. Vitesse latérale 24, accélération 240, pilotage en vol 14, `CrateRadius` 3 (même temps de changement de couloir qu'avant). Obstacles ramenés à W = 6 (≤ LaneWidth − 2, pas de faille entre voisins). Bornes des animaux (`Behaviour`) ±20 (marge 4), animal du tutoriel ±12. (Première version : 6 × 14 = 84, FieldHalf 41, falaises 47-64 : abandonnée, hors champ caméra.)
- **Falaises latérales** (`Canyon.lua`, pur) : bord intérieur sinueux = fonction continue de la distance (graine + côté, gauche ≠ droite), dans [29, 32] (WallMin 29 = FieldHalf + 6 ; Mid 30,5, A1 1, A2 0,5) ; 3 strates en gradins (2 sur mobile) + terrasse d'herbe au sommet, décalage voxel par tranche ; 6 tranches par segment et par côté (3 sur mobile).
- **Collision** : les murs restent au-delà de `FieldHalf + PlayerRadius` (25) et des bornes des animaux : la borne latérale du serveur arrête le cavalier et les animaux avant le pied. Les pièces de décor restent sans collision (client).
- **Sol** : savane beige-olive (200,194,136), matériau lisse ; taches d'herbe pixelisées (croix de dalles) et fissures (traits fins), <= 12 cm.
- **Décor voxel** : acacias à houppier plat, baobabs, termitières en escalier, rochers, touffes en croix, cailloux rouges ; plan 2 entre la borne du joueur et la falaise, plan 3 sur la terrasse du sommet, détails minuscules dans les couloirs. Obstacle « Rock » de la savane affiché en termitière voxel (collision inchangée).
- **Îles** : Savane rouge-brun + herbe ; Jungle parois vertes + lianes + arbres denses ; Glacier roche gris-bleu + sommet neigeux ; Polar banquise blanc/bleu (matériau Glacier) + congères ; Olympe marbre beige + colonnes ; Grande Muraille pierre claire + herbe jade.
- **Éclairage** : contraste et saturation réduits, brume légère (densité <= 0,34), ombres plus douces ; Savane à 14 h (ombres courtes).
- **Tutoriel** : même plaine, fermée par un mur transversal à 450 m (attribut `RunCourseEnd`, posé par `Track:Reset`).
- **Budget** : 400 / 180 pièces conservés ; fenêtre du décor ramenée à 1 segment derrière + 2 devant (`Scenery.Behind/Ahead`), indépendante de la fenêtre serveur.

## Vérifié
Tests Lune (`tests/canyon.luau`, `environment.luau` réécrit, runtime) : murs des deux côtés, continuité, déterminisme, aucune pièce solide à portée du cavalier, budget, mur du tutoriel. `rojo build` OK.

## À voir dans Studio (jamais vu rendu)
Lisibilité réelle des falaises avec la caméra actuelle (la plaine plus large peut sortir du cadre portrait), aspect des strates sur mobile (tranches de 50 studs), ombres des falaises sur la plaine, matériau Glacier/Snow, termitière voxel de l'obstacle, sensation de la vitesse latérale 42.

- **Bande de décor étroite** : `Scenery.Field` = 26, pied des falaises 29-32 : les décors de plan 2 s'adossent au pied (`Scenery.FootOverlap` = 6 : emprise mordant dans la première strate), toujours hors de |x| < 26.
