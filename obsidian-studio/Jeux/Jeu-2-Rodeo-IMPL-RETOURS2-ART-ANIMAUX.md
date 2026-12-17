# Jeu 2 Rodéo : IMPL retours de test 2, S8 « meilleur graphisme des animaux »

Écrit le 2026-12-14 (branche `retours2-animaux-art`, base 0e00634). Règles suivies : `Jeu-2-Rodeo-ART-BIBLE-V3.md`.
Rien n'a été vérifié dans Roblox Studio : rendus Blender (Workbench) relus, tests Lune, `rojo build`.

## Ce qui a changé

### Boîte à outils (`jeu-2-rodeo/blender/v5_kit_animaux_base.py`)
- `loft` : volume organique par sections superellipses le long d'une ligne (Catmull-Rom, repères par transport parallèle,
  bouts en dôme). Remplace les blocs biseautés pour le corps, le cou, la tête, le museau : croupes et épaules arrondies,
  cou raccordé au poitrail, tête d'un seul tenant.
- `limb`, `hoof_leg` (ongulés : épaule/avant-bras musclés → genou → canon fin → boulet → sabot évasé ; jarret vers l'arrière
  pour les pattes arrière), `paw_leg` (carnivores : épaule/cuisse ronde qui s'effile → poignet → pied ovale).
- `join` : mise à jour de la scène avant fusion (les matrices des pièces fraîchement créées étaient périmées).
- Yeux 8×5 segments (budget de triangles), champ `back` (haut de la pièce Corps / hauteur) dans le manifeste.

### Lot « animaux de base » refait (`blender/v5_animaux_base.py`)
Buffle (garrot bossu, tête basse d'un seul volume, cornes en crochet), zèbre (cou en loft + crinière dressée, rayures en
chevrons sur la croupe, pattes articulées baguées), girafe (dos en pente, genoux marqués, taches irrégulières à 7 côtés au lieu
d'hexagones, tête agrandie), éléphant (tonneau voûté, tête en dôme, trompe annelée « Trompe_Plis », pattes en colonnes
évasées), lion (corps félin poitrail/taille/croupe, crinière en touffes : collerette + 2 couronnes de mèches en goutte +
bavette), tigre (même corps, cou raccordé, joues en collerette, tête plus haute), rhinocéros (garrot bossu, plis de peau en
RELIEF « Pli » derrière l'épaule, devant la cuisse et au cou, « Pli_Joue », cornes plus grandes), hippopotame (tête + mufle
en UN volume bombé, mâchoire claire, bosses des yeux et des narines, pattes trapues), autruche (corps en œuf, plumes
regroupées, jambes à talon marqué), crocodile (silhouette effilée : corps aplati plus large au milieu, queue qui s'affine en
ondulant, museau fin à bout renflé, pattes coudées vers l'extérieur ; plus rectangulaire), gorille (couleurs éclaircies
55555F/3A3A42, torse en V, bras coudés à avant-bras épais, visage plus grand, jambes fléchies).

### Lots « autres » et « félins » retouchés
- `v5_kit_autres.leg` (19 quadrupèdes du lot autres) : épaule/cuisse renflée qui se fond dans le corps, coude/grasset,
  jarret marqué, canon fin, boulet. Fini les pattes « poteaux » et la jonction épaule-patte en marche d'escalier.
- Vautour plus trapu (corps, collerette, tête, ailes) et `Assets.AnimalHeight.Vulture` 3,0 → 3,4 (test : ≤ 3,5).
- Bison : toison à garrot pointu qui retombe + mèches hirsutes (« Toison_Meches ») au lieu d'une boule.
- Mouflon : corps et pattes plus fins, museau clair, cornes plus grosses, SANS les taches blanches de flanc qui faisaient
  « vache ».
- Élan : vrai bois palmé (plaque en cuillère) avec 6 andouillers sur le bord + brin d'œil.
- Jaguar : rosettes (anneau sombre, centre fauve « TachesCentre », point « TachesPoint ») au lieu de taches pleines.
- Lynx : favoris fournis qui descendent en deux pointes sous la mâchoire.
- Léopard, hyène, guépard : taches/rosettes à 7 côtés (plus d'hexagones), genoux arrière plus marqués, épaules plus pleines.
- Non modifiés (géométrie identique, ids inchangés) : manchots, flamant, singe, aigle, perroquet, toucan, anaconda, oiseau
  d'ambiance.

## Ids (tous « Approved » par l'API Assets, userId 11905484366)

Branchés dans `Assets.Animals` par deux boucles d'affectation (pas de table redéclarée) ; l'id précédent passe dans
`Assets.Legacy[espèce]` (retour arrière : recopier l'ancien id).

| modèle | lot | nouvel id | ancien id (Legacy) | pièces / triangles |
|---|---|---|---|---|
| buffalo | base | 128300570269810 | 107430572957931 | 27 / 3236 |
| crocodile | base | 71391932945250 | 117556655556882 | 26 / 3298 |
| elephant | base | 110681304643512 | 108746094882280 | 24 / 3432 |
| giraffe | base | 115178135464018 | 85669288184605 | 29 / 3225 |
| gorilla | base | 89965143783279 | 124925721339745 | 26 / 3096 |
| hippo | base | 91919659584350 | 112674560670293 | 29 / 3128 |
| lion | base | 117384907379267 | 82063978318038 | 25 / 3484 |
| ostrich | base | 83114366851926 | 115897946343576 | 22 / 2328 |
| rhino | base | 87674748028322 | 78583234349177 | 27 / 2748 |
| tiger | base | 97887503865314 | 71627154889007 | 33 / 3377 |
| zebra | base | 119993705791746 | 104706111714056 | 32 / 3302 |
| bear | autres | 120023067479164 | 115620741427419 | 22 / 1880 |
| bison | autres | 126568530492427 | 132524050493759 | 26 / 2586 |
| boar | autres | 82387212683811 | 107171467932816 | 27 / 1766 |
| camel | autres | 106174831069175 | 134722669298983 | 24 / 1782 |
| deer | autres | 77173652414192 | 132458737275943 | 23 / 1956 |
| fox | autres | 131643992799109 | 72036459698942 | 26 / 1964 |
| goat | autres | 81241344661525 | 82210319896853 | 24 / 2082 |
| jaguar | autres | 119670931235061 | 110358400185684 | 27 / 3100 |
| llama | autres | 112530221086737 | 120022014131987 | 26 / 1892 |
| lynx | autres | 89749743072346 | 121441429738263 | 29 / 2860 |
| moose | autres | 82675125803285 | 92434204696358 | 25 / 2302 |
| mouflon | autres | 101043035814748 | 94538461769127 | 24 / 2056 |
| oryx | autres | 115130952476887 | 116567511504793 | 30 / 2210 |
| panda | autres | 90785007235188 | 111272485260249 | 22 / 1964 |
| polarbear | autres | 81746348451351 | 87438869857446 | 22 / 1880 |
| reindeer | autres | 139601558283828 | 91430491329670 | 24 / 2088 |
| vulture | autres | 109695768602800 | 88156276967391 | 23 / 1708 |
| wolf | autres | 111724198435501 | 137265013703023 | 26 / 1964 |
| yak | autres | 120062896148999 | 72335586456639 | 23 / 1740 |
| cheetah | felins | 114972796944772 | 123225015882002 | 30 / 3292 |
| hyena | felins | 97319816571969 | 126269467252322 | 28 / 2924 |
| leopard | felins | 131846042940164 | 126838574805561 | 30 / 3412 |

## Rig, gabarit, selle
- Noms de pièces inchangés pour AnimGroups (Corps, Tete, Cou, Queue, Patte_AvG…, Sabot_/Pied_/Ongle_, Oreille, Corne,
  Criniere, Trompe, Machoire, Bras, Jambe, Aile) ; nouvelles pièces classées par mots-clés existants (Pli → corps,
  Pli_Joue / Menton / Joue_Touffe / Crete / Bosse_Narine → tête, Trompe_Plis → trompe, Criniere_Touffes → tête du lion).
  Origines aux articulations (haut des pattes, base du cou, arrière de la tête).
- Limites AssetGauge tenues (≤ 33 pièces, ≤ 3 484 triangles) ; longueurs ≤ 11,5 studs à la hauteur de jeu (crocodile
  raccourci : 2,92 / 0,72 × 2,8 = 11,4).
- SeatPose recalé sur le dos mesuré (champ `back`) : girafe 0,57, zèbre 0,62, lion 0,62, rhinocéros 0,89, autruche 0,62,
  buffle 0,9 (mesuré 0,93, plafonné), crocodile 0,9 (0,92), hippopotame 0,9 (0,93), éléphant 0,87, gorille 0,8, tigre 0,75.
  Nouveau test : SeatPose suit `back` à 0,05 près pour tout le lot de base.
- Palettes de variantes régénérées (`tools/blender/gen_variant_palettes.py`) ; gorille « Mousse » un peu plus vert pour rester
  distinct de la nouvelle base plus claire.

## Tests mis à jour (aucun affaibli)
- `tests/art_animaux_base.luau` : + dos mesuré présent et cohérent avec SeatPose (11 espèces).
- `tests/animrig.luau` : épingle des ids buffle/lion passée aux ids v6 (Legacy = v5).
- `tests/seatpose.luau` : valeurs épinglées zèbre 0,62, girafe 0,57, autruche 0,62.
- `tests/art_animaux_felins.luau` : l'ancien id attendu dans Legacy est maintenant l'id v5 (les v4 restent notés).

## Défauts restants (vus dans les rendus)
- Rhinocéros : plis en relief mais peu contrastés (gris foncé sur gris) ; oreilles en tubes.
- Éléphant : bords d'oreilles polygonaux ; anneaux de trompe grossiers.
- Autruche : plumes de queue/ailes encore en « perles ».
- Lion : couronne de mèches un peu « fleur » ; sourcils supprimés (yeux plus lisibles).
- Gorille : reste sombre (couleur d'espèce), bosses des bras encore visibles, dos argenté en plaque.
- Félins du lot félins (léopard, guépard) : marche au raccord cou-corps (collerette) ; pattes encore droites à 12 % d'écran.
- Mouflon : encore haut sur pattes ; bison : mèches peu visibles (même couleur que la toison, choisi pour éviter l'effet
  « haricots »).
- Non vérifié dans Studio : pivots heuristiques d'AnimPivots (centre haut de la boîte du groupe) avec les nouvelles pattes à
  jarret, rendu réel des FBX, recoloration des variantes en jeu.

## Rendus
`jeu-2-rodeo/art/out/preview/animaux_base/animaux_base_planche.png` (avec rangée « taille de jeu ~12 % »),
`art/out/preview/animaux_autres/animaux_autres_planche.png`, `art/out/preview/animaux_felins/animaux_felins_planche.png`.
