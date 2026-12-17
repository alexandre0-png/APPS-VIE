# Refonte v3 : carte compacte (audit chiffré et plan cible)

Mission MONDE (2026-12-13). Référence : `audit/REFONTE_V3_REFERENCES.md` §5 (hub ≤ 300 × 300, place 60-80 studs au centre dégagé, 3 à 5 pôles,
≤ 10 s de marche, un seul matériau de chemin, dalles affleurantes, aucun décor à moins de 5 studs d'un chemin). Marche de référence : 16 studs/s.
Mesures faites AVANT tout changement : `Config.Map2`, `Config.TERR`, et démarrage réel du serveur dans le runtime factice des tests
(`tests/FakeRuntime.lua`, comptage des BasePart par dossier de `World`). Rien n'a été vu dans Studio.

## 1. Audit de la carte actuelle (avant)

### 1.1 Dimensions
- Zone jouable 700 × 500 studs (`Map2.bounds` x -350..350, z -250..250), sol d'herbe 900 × 700, diagonale 860 studs (54 s de marche).
- Place du marché : disque r = 60 (120 de diamètre), plus la couronne de décor jusqu'à 57 studs du centre.
- 5 bases à 140-221 studs du centre (`Map2.bases`), 4 territoires gardés + enclos sauvage, château sur plateau 130 × 115 en (215..345, -250..-135),
  arène r 42 en (-265, 165), 2 lacs, 3 cours d'eau, 3 ponts, 4 collines, 4 bandes de forêt, 4 bosquets.

### 1.2 Distances (ligne droite, studs / secondes à 16 studs/s)
| depuis | place | boutique (halle) | carrousel | kiosque | arène (entrée) | enclos | Gus NO | Gus SO | Mara | cour Zed | porte château |
|---|---|---|---|---|---|---|---|---|---|---|---|
| spawn B1 (0,-120) | 120 / 7,5 | 126 / 7,9 | 120 / 7,5 | 143 / 8,9 | 347 / 21,7 | 76 / 4,8 | 103 / 6,4 | 229 / 14,3 | 217 / 13,6 | 270 / 16,9 | 307 / 19,2 |
| spawn B2 (-185,-41) | 190 / 11,9 | 151 / 9,4 | 200 / 12,5 | 209 / 13,1 | 183 / 11,4 | 268 / 16,8 | 99 / 6,2 | 133 / 8,3 | 296 / 18,5 | 469 / 29,3 | 506 / 31,7 |
| spawn B3 (180,-41) | 185 / 11,6 | 224 / 14,0 | 175 / 11,0 | 178 / 11,1 | 451 / 28,2 | 124 / 7,7 | 278 / 17,4 | 322 / 20,1 | 154 / 9,6 | 155 / 9,7 | 187 / 11,7 |
| spawn B4 (-26,145) | 148 / 9,2 | 146 / 9,1 | 150 / 9,4 | 130 / 8,1 | 209 / 13,1 | 270 / 16,9 | 236 / 14,7 | 117 / 7,3 | 129 / 8,1 | 429 / 26,8 | 464 / 29,0 |
| spawn B5 (159,123) | 201 / 12,6 | 234 / 14,6 | 193 / 12,1 | 177 / 11,0 | 394 / 24,6 | 243 / 15,2 | 325 / 20,3 | 283 / 17,7 | 86 / 5,4 | 311 / 19,5 | 338 / 21,2 |
| centre de la place | 0 | 40 / 2,5 | 10 / 0,6 | 26 / 1,6 | 271 / 16,9 | 129 / 8,1 | 124 / 7,8 | 142 / 8,8 | 117 / 7,3 | 315 / 19,7 | 352 / 22,0 |

Par les routes (test lot 2) : place → bases 8,8 à 15 s, place → arène ≈ 18 s, place → cour de Zed ≈ 22 s. Base → base voisine 7 à 15 s.
Écarts à la référence : spawn → boutique jusqu'à 14,6 s (cible ≤ 3 s), place → zone la plus loin 22 s (cible ≤ 10 s), diagonale 54 s (cible ≤ 22 s).

### 1.3 Pièces (BasePart) au démarrage (runtime factice, 31 s, modèles factices)
Total `World` : **4 419**. Le sol et les chemins à eux seuls : **1 673** (38 %).
| dossier | Parts | rôle |
|---|---|---|
| BlenderPaths | 900 | tuiles de chemin sinueuses + bordures de pierres, posées PAR-DESSUS les dalles procédurales |
| BlenderDecor | 498 | décor Blender (DecorData : couronne de la place, bords de chemins, régions, lacs, ancres) |
| GraphicsGround | 413 | dalles de « variation » sur les chemins (Slate/Cobblestone/Pebble/Ground/Mud), taches d'herbe en travers des bords, touffes |
| Plot1..5 | 385 | 5 bases (77 chacune) |
| BlenderGround | 360 | tuiles de sol « path » tous les 12 studs sur les routes + pelouses devant les bases |
| BlenderDeco | 270 | fleurs, touffes, pierres et 12 LANTERNES le long des chemins (à 3,5 studs du bord) |
| BlenderRelief | 223 | falaises et cascade |
| BlenderProps | 156 | arbres, rochers, buissons, cabanes, barrières, ponts de bois |
| Rival_Mara / Gus / Gus_gusSW / Zed / WildPen | 79 / 58 / 57 / 51 / 29 | territoires (disque, torches, poteau-panneau + drapeau, panneau de difficulté, nids, décor) |
| BlenderVillage | 63 | maisons à colombages, tour-clocher, puits, pins, rochers |
| FastTravel | 53 | 4 portails + 4 tapis de retour + 5 arches « Retour à la base » |
| HubShop / Sellers / Kiosk / EggCarousel | 48 / 40 / 9 / 13 | boutique d'œufs de la halle, 8 vendeurs, kiosque, carrousel |
| château (murs, tours, torches, chevaliers, pièges) | ≈ 250 | plateau, cour, donjon, salle de départ |

### 1.4 Objets posés sur la place du marché (r 60)
Halle à dôme (8 piliers de 15 studs, 3 gradins de dôme, sommet à 30 studs, comptoir « Boutique d'œufs » + modèle HubShop, présentoirs, 2 caisses),
fontaine (bassin, colonne, jet, particules), 3 étals procéduraux SANS fonction (« Améliorations », « Pets / vente », « Boutique ») + leurs modèles Blender,
kiosque, 8 vendeurs (posés jusqu'à 42 studs du kiosque faute de place), carrousel (centre décalé en x = 10), rose de 4 portails, 5 arches
« Retour à la base », point d'arrivée des tapis, calendrier mural, emplacement de décor d'événement, piste d'entraînement au bord (-60, -45).
Décor : 4 bancs + **4 lampadaires** (Builder.dressArena, positions fixes), **6 lanternes sur poteau** et **6 bannières-drapeaux** (DecorData
`lantern_post`, `flag_banner`, couronne 30-57), 2 étals décoratifs, 1 puits, 3 buissons, 4 piles de caisses, 3 paires de tonneaux, 4 bottes de foin
(« satellites » des étals), 8 panneaux en bout de chemin. Soit une vingtaine d'objets décoratifs sans rôle sur la seule place.

### 1.5 Chemins et sol : cause du « beige sous les dalles »
- Quatre couches superposées sur un même chemin : dalle procédurale `PathStone` **beige (196, 180, 150)** en Cobblestone + décal de texture `path`,
  ou `DirtPath` **marron (150, 118, 80)** en Ground (chemins de terre) ; tuiles Blender sinueuses (décalage latéral ± 5 studs, `pathWind`) posées
  0,2 au-dessus, avec bordure de pierres ; tuiles Blender de sol « path » ; dalles de variation (5 matières, 7 teintes). Les tuiles grises
  serpentent sur une dalle beige plus large : **le beige déborde et se voit sous et autour des pierres** (c'est le « beige dessous »).
- La place elle-même est un disque beige (206, 192, 162) entouré d'un liseré (150, 136, 110) ; sable de l'arène et rives de sable des lacs.
- Hauteurs : dalles à 0,18-0,40 au-dessus du sol (jusqu'à 0,4 : marche visible) ; terre à 0,04-0,16.
- Terrain (voxels) : **aucun** (`workspace.Terrain` n'est utilisé que comme parent d'une Attachment d'ambiance) ; rien à unifier de ce côté.

### 1.6 Protections
Les 5 postes d'achat (Alarme, Caméra, Lasers, Garde, Clôture électrique : `Builder.security`, tag `SecBuy`) sont plantés devant la maison de chaque base.
Demande du propriétaire : les acheter au marché, ne garder à la maison que le panneau d'état (`ProtSign`) et les appareils installés.

## 2. Plan cible

Principes : place compacte (r 38, 76 de diamètre) avec UN point focal bas au centre (le carrousel d'œufs) ; chaque pôle a un rôle et une seule
entrée par un chemin ; les bases en arc au sud ; les zones avancées (Mara, chapitre 3 ; château de Zed, chapitre 6) regroupées derrière la rivière
du Nord. Toutes les positions sont DÉRIVÉES de la config (anneau des bases, ancre du château, centres des pôles) : aucune coordonnée dupliquée.

```
 z
-300 +-------------------------------------------------------------+
     |  lac  [cabane]   ( MARA r42 )        [ PLATEAU CHÂTEAU ]    |   zones avancées (chapitres 3 et 6)
-205 |   ~~      ponton       ↑ pont bois      [donjon]  (cour Zed) |
-190 |~~~~~~~~~~~~~~~~~~ rivière du Nord ~~~~~~~~~~~~[pont de pierre]|
     |      ( GUS A r30 )        ↑         ( GUS B r30 )           |   zones sauvages gardées (chapitre 0)
-138 |             \          [enclos]          /                  |
     |   [ MARCHÉ r30 ]      ( GRAND ŒUF )      ( ARÈNE r42 )      |   achats / quête / combat
     | kiosque, 8 vendeurs,      ↑                                 |
     | boutique d'œufs, Sécurité |   rose des 4 portails           |
   0 |       \______________( PLACE r38 : carrousel )_____________/|
     |  B5 (202°)       /      /    |    \      \       B1 (22°)   |
     |           B4 (157°)  B3 (112°)  B2 (67°)                    |   bases des joueurs (anneau r 124)
 165 +-------------------------------------------------------------+
     x = -170                       0                          +170
```

| pôle | rôle | centre (dérivé) | depuis le bord de la place |
|---|---|---|---|
| Place + carrousel | point focal, achat d'œufs en pièces, portails | (0, 0) r 38 | 0 |
| Marché | kiosque, 8 vendeurs, boutique d'œufs (halle basse), **pupitre Sécurité** (protections) | NO, r 30 | ≈ 2 s |
| Grand Œuf | quête de la Mère Poule (runes), entrée des zones sauvages | N | ≈ 2 s |
| Arène | combat | NE, r 42 | ≈ 3 s |
| Bases | 5 bases sur un arc de 180° (anneau r 124, écart 45°) | sud | ≈ 5,5 s |
| Zones sauvages | enclos, Gus A, Gus B (r 30) | N | ≤ 8 s |
| Zones avancées | Mara, château (au-delà de la rivière) | N lointain | ≤ 16 s |

Chemins : UN langage. Dalles de pierre claire (Cobblestone, une teinte, même couleur sur toutes les faces), 10 studs (principaux) / 6 studs
(secondaires), dessus à 0,15 au-dessus de l'herbe ; la place et le marché sont dallés de la même pierre ; plus de tuiles Blender, de tuiles de sol, de
dalles de variation, de taches d'herbe en travers des bords ni de texture beige. Un chemin relie la place à chaque pôle, chaque base et chaque zone.
Décor : plus rien sur la place (lampadaires, drapeaux, étals sans fonction, satellites, puits, buissons retirés) ; arbres et bosquets en lisière ;
rien à moins de 5 studs du bord d'un chemin ; un panneau par zone, à son entrée.

Cibles chiffrées vérifiées par les tests : place → chaque pôle du jeu de base ≤ 10 s par le chemin, place → zones avancées ≤ 20 s, base → base voisine
≤ 8 s, zone jouable (zones avancées comprises) au plus la moitié de l'ancienne surface 700 × 500, un seul matériau de chemin, aucun décor à moins de 5 studs d'un chemin, chaque pôle relié.
Le résultat mesuré après la refonte est ajouté en §3.

## 3. Résultat mesuré (après)

Mesures du runtime factice et de `MapGeo.route` (temps par le réseau de chemins depuis le centre de la place, 16 studs/s ; aucun playtest Studio :
voir `A_FAIRE_UTILISATEUR.md`).

| mesure | avant | après |
|---|---|---|
| zone jouable | 700 × 500 (350 000 studs²) | 344 × 490 (168 560 studs², − 52 %) ; sol d'herbe 900 → 660 |
| place centrale | r 60, fontaine, halle, 3 étals, 8 bancs/lampadaires, 12 lanternes/drapeaux | r 38, vide sauf le carrousel (point focal bas) et la rose de 4 portails |
| place → bases (par le chemin) | 8,8 à 15 s | 7,8 s chacune |
| place → marché (boutique) / Grand Œuf / piste / arène | boutique 2,5 s (ligne droite), arène ≈ 18 s (route) | 3,8 / 5,7 / 4,4 / 7,2 s (route) |
| place → enclos, Gus NO, Gus SO | 8,1 / 7,8 / 8,8 s en ligne droite (plus par la route) | 9,7 / 9,1 / 9,8 s par la route (jeu de base ≤ 10 s) |
| place → Mara, cour de Zed (zones avancées) | 7,3 s (ligne droite) / ≈ 22 s (route) | 16,8 / 16,7 s (route) |
| base → base voisine | 7 à 15 s | 5,9 s |
| Parts de `World` au démarrage | 4 419 | 2 484 (− 44 %) |
| sol et chemins (dalles, tuiles, patchs) | 1 673 | 262 (19 dalles + 3 disques + 240 touffes d'herbe) |
| matériaux de chemin | 4 couches (Cobblestone beige + texture, terre, tuiles Blender, patchs 5 matières) | 1 : Cobblestone (178, 172, 160), mêmes faces partout, aucune texture |
| décor à moins de 5 studs d'un chemin | lanternes à 3,5, bancs, massifs, tournesols | 0 (MapGeo.PATH_CLEAR = 5, vérifié par 2 contrôles indépendants) |
| panneaux | 8 en bout de chemin, poteau + drapeau par territoire | 1 (embranchement du château) ; bases, arène, territoires gardent leur tableau |
| achat des protections | 5 postes devant chaque maison | comptoir « Sécurité » unique au marché ; la maison garde le panneau d'état |

Causes corrigées :
- « beige sous les dalles » : dalle procédurale beige plus large que les tuiles grises sinueuses posées dessus. Les tuiles, patchs et textures
  sont retirés (`PATH_STYLE.blenderTiles = false`, `pathPatchCap = 0`, texture `path` hors de `textureOrder`) ; une seule dalle par tronçon,
  même couleur sur toutes les faces, dessus à 0,14 (sentiers aux jonctions : 0,08 ; places : 0,20). Aucun chevauchement coplanaire (test z-fighting).
- « truc blanc au milieu de nulle part » : candidats retirés de la carte (fontaine de marbre, îlot de sakura, puits et maisons de village semés au
  hasard, liseré de la place) ; à confirmer à l'œil dans Studio.
- Jonctions : une extrémité posée sur le milieu d'un autre chemin commence à son bord ; un embranchement en Y reçoit un disque de jonction.

Tests de cohérence ajoutés : distance maximale par la route (zones du jeu de base ≤ 10 s, avancées ≤ 20 s, raccordement ≤ 15 studs du réseau),
langage de sol unique (1 matériau, 1 couleur, 0 texture, 0 pièce étrangère), aucun objet planifié ni décor Blender à moins de 5 studs d'un chemin,
chaque zone reliée au réseau, place sans décor (bancs, lampadaires, îlot), protections achetées au comptoir du marché (distance contrôlée par le serveur).

## 4. Passe 2 (retour de test Studio du 14 déc., note 6,5/10) : relief, eau, haies, halle, vérificateur

Analyse statique et tests factices uniquement : rien n'a été vu dans Studio.

| Point | Avant | Après |
|---|---|---|
| « Grosse pierre » | 7 sphères de fond (`Backdrop`) de 120 à 180 studs de diamètre, jusqu'à 85 studs de haut, dont 4 en ardoise grise ; crête Blender de falaises au nord | 0 sphère, 0 ardoise ; lisière de ~31 calottes vertes basses (`Ridge`, 12 à 16 studs, sans collision) hors des bornes, coupée là où la rivière sort ; `Assets.reliefRow = false` |
| Eau qui s'arrête | rivière du Nord limitée aux bornes (x ±172) sur un sol de 520 ; douve rectangulaire du château coupée net | rivière d'un bord du sol à l'autre (x ±260) ; douve remplacée par un bassin rond (r 5) au pied de la cascade et un ruisseau (`FallBrook`, 5 de large) jusqu'à la rivière |
| Eau bizarre | dessus à 0,95 au-dessus de l'herbe (plaque qui flotte), transparence 0,25, aucune berge | dessus à 0,2, verre bleu-vert (84,150,158), transparence 0,3 ; lit sombre, berges de galets (3 studs), rive de gravier des lacs : 4 couches à ≥ 0,05 d'écart, berges interrompues sous les ponts et sous les chemins ; pont du Nord 28 -> 30 ; pontons sur pilotis |
| Murs rouges | cylindre néon (255,70,90) de ~86 studs de diamètre et 12 de haut autour de Mara et Zed ; disque teinté orange/rouge sous chaque domaine | haie basse (Gus 3,5, Mara 4,5 studs) ouverte à l'entrée et aux chemins ; portail de bois (poteaux, linteau, battant qui s'efface au chapitre réussi) ; barrière de collision invisible et fixe (gris pierre, 0,85, pour Zed qui n'a pas de haie) ; 0 disque |
| Halle du marché | piliers seuls, sol d'herbe | sol `HallFloor` (matériau et couleur des chemins, dessus 0,26) ; cloisons en planches : fond pleine hauteur (3 travées), côtés à 3,2 (2 travées), façade vers le marché ouverte |
| Décor sans rôle | 12 barrières dans les domaines ; puits, gros rochers, arbres morts, souches, troncs, champignons semés au hasard ; arbres complétés sur toute la carte ; bosquet de sakura rose | 0 barrière (les haies les remplacent) ; 7 familles retirées (`DecorData.retired`, raison écrite) ; arbres et sapins seulement en lisière (forêts) et en bosquets ; fleurs blanches → jaune pâle |
| Parts procédurales de la carte | 1 106 | 1 183 (budget 1 200 : marge faible, à surveiller) |

Vérificateur permanent `roblox/tests/carte.luau` (branché dans `run.luau`, lançable seul : `python3 roblox/tests/run_carte.py`), 24 contrôles sur
338 objets inventoriés (plan, forêts, village, décor fin, modèles Decor, thèmes des domaines, secrets, cabane) : décor à moins de 5 studs d'un chemin,
emprises qui se chevauchent, objets enterrés ou flottants (Y contre `MapGeo.groundY`), objets dans l'eau, chemins qui se croisent sans jonction,
chemins vers nulle part, eau (hauteur, continuité, berges, ponts qui franchissent eau et berges), relief (aucune sphère grise, ≤ 40 studs),
haies (≤ 6 studs, pas de rouge, pas sur un chemin, rien de coupé), halle (sol, cloisons, vendeurs et comptoir Sécurité accessibles).
Défauts trouvés par ce script puis corrigés : barrières contre meules et tombes, nénuphars et roseaux flottants, sentiers `Court` et `MillLake`
qui finissaient dans l'herbe (cabane déplacée au bout du sentier, porte face à lui), grange de Gus coupée par la haie, champignon dans une tombe,
touffes sous des rochers, rocher du village sur une touffe, grappe de fleurs à 4,8 studs d'un chemin, cœur de lave enterré dans le plateau.

## 5. Passe 3 (2026-12-16) : hub, budget, contour du plateau, « truc blanc »

Analyse statique et runtime factice uniquement : rien n'a été vu dans Studio.

| Point | Avant | Après |
|---|---|---|
| Hub : emprise | disque de 420, murs à ±212, arbres jusqu'à 190 du centre, décor catalogue jusqu'à 175 | sol carré 300 x 300, murs et plafond dans l'emprise, tout dedans (décor catalogue ramené par `HubWorld.fitSpot`) |
| Hub : relief | 12 sphères vertes de 120 à 200 studs (jusqu'à 48 de haut) | 15 calottes basses (6 à 9 studs), verts de la lisière de la carte, `HubWorld.hillPlan` |
| Hub : chemins | place en pavés, anneau en ardoise, pas japonais flottants (0,35 à 0,5) et cachés sous la place | un seul matériau (`PATH_STYLE`), pas japonais au sol, aucun sous la place, aucun recouvrement |
| Hub : défauts | anneaux de portail flottants (0,2), arrivée dans le plan de la place, mare flottante, panneau Château en l'air, panneau contre un banc | tous corrigés ; contrôles coplanaires et « Part flottante » sur toutes les Parts du hub |
| Parts de la carte | 1 135 mesurées (la note 1 183 n'était plus à jour) | 1 042 : 100 dalles de piédestal enfouies retirées, +7 pour le muret et l'avancée |
| Plateau de Zed | falaise nue ; sentier `Court` qui débordait de 3 studs dans le vide ; barrière grise qui sortait de 4 studs de la falaise | muret de 1,6 sur les 4 côtés, ouvert aux accès ; avancée de falaise sous le sentier ; barrière bornée au plateau |
| Hors carte | salles à pièges du Château dans le vide à x = 470, salon à 300 studs en l'air, visibles de loin | dossier `CastleRun` + `Culling.offMapZones` : masqués localement au-delà de 170 studs (aucun point de la zone jouable n'est assez proche) |

`tests/carte.luau` : 47 contrôles (24 -> 47), dont un démarrage réel du serveur dans le runtime factice.

## 6. Passe 4 (2026-12-16) : ponts propres, identité de chaque zone (directives `audit/DIRECTIVES_DECOR_V4.md`)

Analyse statique, tests purs et runtime factice uniquement : rien n'a été vu dans Studio.

| Point | Avant | Après |
|---|---|---|
| Pont du Nord | modèle Blender `props.bridge_rail` mis à l'échelle par-dessus le pont procédural (lisses croisées et qui dépassent, rails au sol à travers les planches), planches procédurales qui se recouvrent de 0,1, largeur 6 | `Shared/BridgeKit` : planches jointives (jeu 0,1) de la largeur du tablier, 2 garde-corps parallèles à 5 poteaux par côté, lisses finies dans les poteaux, culées sur les berges, pieux ; largeur 10, passage libre 8,8 ; plus de modèle Blender |
| Ponton du lac | planches et pieux libres | même kit : garde-corps à une lisse, culée côté rive, ouvert au bout |
| Hub | modèle `scn_pont_pierre` de 40 studs sur une mare de 18 | pont de bois procédural 26 x 10 (`Config.HubBridge`) ; z-fighting poteaux / lisses détecté par le test du hub puis corrigé |
| Arène | sable uni | motif (anneaux, emblème) + 4 braseros devant le mur |
| Marché | stands, kiosque, halle | + arche « Marché », fontaine, 4 jardinières, caisses |
| Bases | plateformes nues côté place | portail, clôtures basses, potagers, couleur d'accent par base (hors emprise des agrandissements) |
| Forêt | arbres seuls | ruines, tour de guet, souches, tronc, champignons |
| Zed (Feu) | plateau d'herbe verte, falaise grise | cendre et basalte, braseros, fissures de lave, cristaux braise, basalte (et au pied du pont de pierre), volcan en fond |
| Gus (Glace) | fermes vertes | neige, mare gelée, cristaux de glace, sapins enneigés en lisière, toit enneigé, haies givrées |
| Mara (Nature) | troncs morts, tombes, champignons | + grand arbre à racines et lianes, champignons luminescents, cristaux verts, brume verte |
| Parts | Builder.build 1 042 | Builder.build 1 086 (≤ 1 100) + identité des zones 329 (budget séparé 380) ; pic du test bout en bout 2 366 -> 2 685 (plafond 7 000) |

Placement : chaque kit est validé avant la pose (chemins à 5 studs sauf poteaux d'arche hors chemin, eau, zones de jeu, nids, postes, pièges, entrées, haies et murs, bord de falaise, décor existant, autres kits, budget). Le serveur pose exactement le plan pur vérifié par les tests (mêmes évitements). `tests/carte.luau` : 65 contrôles (47 -> 65).
