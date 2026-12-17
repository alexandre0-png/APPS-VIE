# Jeu 2 Rodéo : IMPL animaux v7, « Améliore le DÉTAIL des animaux » (test v114)

Écrit le 2026-12-17 (branche `animaux-v7`, base 956a39f). Règles suivies : `Jeu-2-Rodeo-ART-BIBLE-V3.md`.
Rien n'a été vérifié dans Roblox Studio : rendus Blender (Workbench) relus à deux distances, tests Lune, `rojo build`.

## Ce qui a changé

### Outils
- `jeu-2-rodeo/blender/v7_kit_animaux.py` (au-dessus de `v5_kit_animaux_base`) : yeux en 3 pièces FUSIONNÉES gauche+droite
  (`Oeil` = liseré clair, `Pupille`, `Reflet`) posés sur la surface de la tête par lancer de rayon (avant, certains yeux v6
  étaient enfoncés dans la tête : buffle, gorille), naseaux fusionnés (`Narine`), trait de bouche (`Levre_Trait`), sabots
  fendus (deux onglons, une pièce), mèches effilées (`lock`), oreilles à contour lisse (`ear_disc`, éléphant), oreilles en
  feuille creuses (`ear_leaf`, rhinocéros), plumes plates (`plumes`, autruche), pattes de félin articulées (`cat_legs` :
  coude reculé, poignet, jarret marqué, pied à trois doigts), corps de félin à nombre de côtés réglable (budget).
- `blender/v7_animaux_base.py`, `v7_animaux_felins.py`, `v7_animaux_autres.py` : modèles v7 ; les briques v6 sont importées
  sans reconstruire les modèles v6 (liste ONLY neutralisée le temps de l'import).
- `tools/blender/v7_planche.py` : planche avant (v6) / après (v7) + rangées « course » à 154 px (~12 % d'un écran de 1280,
  ~150 studs) et 100 px (~8 %, ~250 studs). `upload_animaux_base.py` : étiquette `_v7` (variable `V7=1`).

### Modèles (vu dans les rendus)
- **Buffle** : yeux enfin visibles (liseré clair), ventre plus sombre, pointes de cornes sombres, mufle à naseaux et bouche,
  oreilles creuses, sabots fendus, queue en mèches.
- **Zèbre** : 10 rayures du corps qui suivent la forme (verticales au flanc, obliques puis presque horizontales sur la
  croupe), crinière blanche rayée, chanfrein rayé dégagé autour de l'œil (liseré blanc), 4 bagues par patte, queue en mèches.
- **Éléphant** : oreilles à CONTOUR LISSE (forme d'Afrique, lobe pendant, creusées, intérieur rose) au lieu de disques
  polygonaux, plis sombres en relief (épaule, hanche, front), anneaux de trompe plus fins + bout à deux lèvres, ventre plus
  sombre.
- **Girafe** : taches réticulées (grands polygones serrés en quinconce) sur les flancs et le cou, ventre clair, oreilles
  creuses, yeux à liseré.
- **Lion** : crinière en MÈCHES ÉTAGÉES en flammes (collerette + 2 rangs de mèches vers l'arrière et le bas + bavette +
  toupet) au lieu de la « fleur » ; coussinets et menton clairs, nez, bouche, yeux ambrés, pattes articulées à doigts.
- **Rhinocéros** : plis obliques plus foncés (4E5158 au lieu de 6A6D74) et plus larges, oreilles en cornet creuses à
  intérieur rose (fini les « tubes »), cornes aplaties à pointe claire, lèvre supérieure pointue, trois doigts par pied.
- **Hippopotame** : bosses des yeux et des naseaux fusionnées, joues roses, commissure marquée, quatre doigts.
- **Autruche** : ailes et queue en LONGUES PLUMES PLATES qui retombent (fini les « perles »), collerette blanche à la base du
  cou, cils, ongle sombre.
- **Crocodile** : flancs plus clairs (3 tons dos / flancs / ventre), commissure sombre, dents en zigzag, yeux jaunes.
- **Gorille** : moins sombre (6A6A77 au lieu de 55555F), visage et poitrail plus clairs, selle argentée OVALE sur un dos
  arrondi, crête sagittale, bras lisses (plus de bosses), yeux visibles.
- **Tigre** : 11 rayures fines qui suivent le corps, rayures de tête, joues fusionnées, oreilles noires à tache blanche,
  pattes articulées baguées, queue annelée.
- **Léopard, hyène, guépard** : pattes ARTICULÉES (coude reculé, poignet, jarret), cou fondu dans le poitrail (plus de marche
  à la collerette), rosettes du léopard en anneaux ouverts à centre fauve, yeux fusionnés à liseré, bouche, doigts.
- **Loup** (selle dorsale sombre qui suit le dos, collerette, yeux ambrés, doigts), **ours** (bosse marquée, pattes plus
  foncées, doigts, museau), **panda** (masque en goutte inclinée, bouche, doigts), **chameau** (frange du cou, sourcils
  fusionnés, lèvre fendue), **bison** (mèches d'un brun plus CLAIR que la toison : visibles), **vautour** (corps et ailes
  plus épais, ventre clair, rémiges plus larges), **mouflon** (corps abaissé : pattes 17 % plus courtes), **jaguar**
  (rosettes en anneaux ouverts à point central au lieu des ronds).

## Ids (tous « Approved » par l'API Assets, userId 11905484366)

Branchés par trois boucles d'affectation dans `Assets.lua` (aucune table redéclarée) ; l'id v6 passe dans
`Assets.Legacy[espèce]` (retour arrière : recopier l'ancien id dans `Assets.Animals`).

| modèle | lot | id v7 | id v6 (Legacy) | pièces / tris v6 | pièces / tris v7 |
|---|---|---|---|---|---|
| buffalo | base | 76259417005771 | 128300570269810 | 27 / 3236 | 28 / 3432 |
| zebra | base | 83529952469704 | 119993705791746 | 32 / 3302 | 30 / 3468 |
| elephant | base | 130295186707657 | 110681304643512 | 24 / 3432 | 26 / 3408 |
| giraffe | base | 102441361851469 | 115178135464018 | 29 / 3225 | 30 / 3459 |
| lion | base | 101583413048971 | 117384907379267 | 25 / 3484 | 26 / 3468 |
| rhino | base | 98867024447884 | 87674748028322 | 27 / 2748 | 28 / 3424 |
| hippo | base | 113411630120775 | 91919659584350 | 29 / 3128 | 27 / 3172 |
| ostrich | base | 135366704704797 | 83114366851926 | 22 / 2328 | 24 / 2720 |
| crocodile | base | 86392885540746 | 71391932945250 | 26 / 3298 | 23 / 3354 |
| gorilla | base | 118986781590317 | 89965143783279 | 26 / 3096 | 23 / 2669 |
| tiger | base | 125240654103883 | 97887503865314 | 33 / 3377 | 30 / 3467 |
| leopard | felins | 118030494881564 | 131846042940164 | 30 / 3412 | 30 / 3306 |
| hyena | felins | 118131296355565 | 97319816571969 | 28 / 2924 | 27 / 2998 |
| cheetah | felins | 130309466927762 | 114972796944772 | 30 / 3292 | 30 / 3410 |
| wolf | autres | 77698757544031 | 111724198435501 | 26 / 1964 | 28 / 2498 |
| bear | autres | 77124195936106 | 120023067479164 | 22 / 1880 | 22 / 2106 |
| panda | autres | 86282749527983 | 90785007235188 | 22 / 1964 | 21 / 2246 |
| camel | autres | 91430814840238 | 106174831069175 | 24 / 1782 | 24 / 1952 |
| bison | autres | 124697376290766 | 126568530492427 | 26 / 2586 | 25 / 2670 |
| vulture | autres | 122982173714445 | 109695768602800 | 23 / 1708 | 22 / 1924 |
| mouflon | autres | 75878359781750 | 101043035814748 | 24 / 2056 | 23 / 2140 |
| jaguar | autres | 113222066974052 | 119670931235061 | 27 / 3100 | 27 / 3182 |

Budgets (perfs, en parallèle de l'atelier « fluidité ») : plafonds inchangés (≤ 80 pièces, ≤ 3 500 triangles, max v7
3 468) ; nombre de pièces ≤ v6 + 10 % pour chaque modèle (15 modèles en ont moins ou autant qu'en v6) ; total des 22 modèles :
582 → 574 pièces, 61 322 → 64 473 triangles (+5,1 %, surtout loup, rhinocéros, autruche). Aucune texture. Les ids
précédemment téléversés et remplacés dans la session (léopard 79063061613900, hyène 136133479767806, lion 77891511381036 :
liseré d'œil mal placé / une pièce de trop) ne sont pas branchés.

## Rig, gabarit, selle, variantes
- Noms de pièces classés par les mots-clés d'AnimGroups (Pupille, Reflet, Oeil, Narine, Levre, Joue, Corne_Pointes,
  Front_Rides → tête ; Ventre, Dos, Pli, Flanc, Tache, Rayure → corps ; Cou_Col, Cou_Fourrure, Rayure_Cou → cou ;
  Sabot_/Pied_/Patte_..._Pied → patte ; Queue_Touffe → queue ; Oreille_Dedans → oreille). Origines aux articulations.
- SeatPose remesuré (champ `back` des manifestes) : Lion 0,62 → 0,66 ; Éléphant 0,87 → 0,84 ; Rhinocéros 0,89 → 0,9 ;
  Léopard 0,75 → 0,76 (les autres inchangés, écart ≤ 0,02).
- Hauteurs de jeu ajustées pour garder la MÊME taille de corps qu'en v6 quand la boîte englobante change : Lion 6,4 → 6,0
  (crinière moins haute), Éléphant 6,8 → 7,1 (oreilles), Rhinocéros 5,9 → 6,0, Gorille 8,0 → 8,2 (crête), Ours 6,4 → 6,6.
- `ZooDeck.ZooRadius` recalé sur les manifestes (test enclosgrands) : Giraffe 2,95, Lion 5, Rhino 5, Crocodile 5,05,
  Gorilla 4,05, Ostrich 2,15, Hyena 3,25, Leopard 4,2, Mouflon 2,5, Panda 4, Vulture 5,6, Wolf 3,7.
- Palettes de variantes : rôles ajoutés pour les nouvelles couleurs (liseré, ventre, pointes) ; `VariantPalettes.lua`
  régénéré (`tools/blender/gen_variant_palettes.py`).

## Tests (aucun affaibli)
- `art_animaux_base`, `art_animaux_felins`, `art_animaux_autres` : nouveau contrôle « chaque variante recolore ≥ 1 pièce
  réelle du modèle » (couleur présente dans le manifeste).
- `animrig` : épingle des ids buffle / lion passée aux ids v7 (v6 dans Legacy). `art_animaux_felins` : l'ancien id attendu
  dans Legacy est l'id v6. `seatpose` : éléphant 0,84 (mesuré).

## Défauts restants (vus dans les rendus)
- Pas de contour sombre : impossible sans doubler la géométrie (coque inversée) ou sans Highlight (coûteux) ; la lisibilité
  vient du liseré des yeux, des 2-3 tons par zone et des marques contrastées.
- Mouflon : encore haut sur pattes dans le rendu normalisé (le corps est 17 % plus bas, l'animal paraît plus trapu en jeu).
- Rhinocéros : les plis lisent comme des traits fins à 8 % d'écran.
- Hippopotame : joues roses peu visibles de 3/4 ; plis du cou absents.
- Autruche : la queue en éventail reste un peu raide de profil.
- Lion : mèches encore un peu pointues vues de près.
- Lots non repris (ids v6 inchangés) : manchots, flamant, singe, aigle, perroquet, toucan, anaconda, renard, oryx,
  bouquetin, cervidés, yak, lynx, lama, sanglier, ours polaire.
- Non vérifié dans Studio : rendu réel des FBX, pivots heuristiques d'AnimPivots avec les nouvelles pattes de félins,
  recoloration des variantes en jeu.

## Rendus
`jeu-2-rodeo/art/out/preview/animaux_v7/lot1_planche.png` (buffle, zèbre, éléphant, girafe, lion, rhinocéros),
`lot2_planche.png` (hippopotame, autruche, crocodile, gorille, tigre), `felins_planche.png`, `autres_planche.png` :
avant (v6) / après (v7), puis tailles de course 12 % et 8 %.
