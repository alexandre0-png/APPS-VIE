# Jeu 2 : Rodéo : refonte C1 : scène du hub (zoo volant, enclos, canon de départ)

Branche `claude/jeu2-refonte-c1-hub` (base `claude/jolly-cannon-w2wx5h`). Retour v91 : « le bateau est moche ; pas de canon pour le départ ; pas d'enclos visibles ». Règles R12 et R40 de `Jeu-2-Rodeo-REGLES-DE-BASE.md`.

## Ce qui change
- **Zoo volant procédural** (`ZooDeck.lua`, plan pur ; `BoatFactory.lua` l'assemble) d'après `zoo_ref_titre.jpg` : coque voxel en gradins (bleu pastel), pont en bois clair, proue en pointe vers la piste (-Z), rambardes blanches, maison de poupe à toit sombre en gradins, fanions (un par zone ouverte), dirigeables crème à bandes brunes sur les flancs (hélices qui tournent, côté client), nuages voxel et dirigeables lointains autour. Aucun FBX : les anciens bateaux et enclos FBX (`blender/make_structures.py`) ne sont plus utilisés (jugés laids) ; aucun nouvel asset téléversé (Blender absent de l'environnement).
- **Enclos** : 3 colonnes × 2 à 8 rangées (24 parcelles max, `Hub.penOffset` = `ZooDeck.penCenter`). Une parcelle par habitat : sol coloré selon la zone, clôture bois (Lv1-3) puis blanche à deux lisses (Lv4+), arbre voxel (Lv1), mare (Lv2), 2ᵉ arbre (Lv3), abri à toit sombre (Lv4), foin, rocher, buisson et chapeaux dorés (Lv7), fanion (Lv9). Espèce non capturée : parcelle grise « ??? » ; rangée complétée par des parcelles « LIBRE ». Panneau au nom de l'animal et son niveau (étiquette en studs, pas au-dessus de tout).
- **Promenade bornée** : chaque animal capturé marche dans le rectangle intérieur de son enclos (`ZooDeck.wanderRect`, `HubScene.wanderIn`) : marge de 0,5 stud aux clôtures selon sa taille réelle, jamais dans l'abri.
- **Départ au canon** (`LaunchSeq.lua` pur + `LaunchCannon.lua` client) : clic JOUER (ou boss) au zoo → caméra derrière le canon de la proue (0,55 s), cavalier (copie locale de l'avatar, sinon cowboy voxel) qui saute dans le tube, mèche et étincelles, tir (recul, fumée de cubes, secousse, son), vol vers la plaine, fondu couleur ciel. Le départ est demandé au serveur par le remote `Run` habituel à 2,2 s ; le serveur lance la course exactement comme avant (aucune règle modifiée) ; `RunStarted` coupe l'animation. Sans réponse en 4 s : annulation, retour à la vue du zoo. Retour de course : fondu discret vers le zoo (inchangé, couleur ciel).
- **Ciel du hub** : profil `LightingProfiles.Hub` bleu pastel (brume légère qui fond les nuages lointains).
- **Caméra** : cadrage `ZooDeck.frame` (point visé 4 studs au-dessus du pont, profondeur ×1,3).
- **[HubDiag]** : `pens=n/places free= deckLen= scene=pièces/budget launchCannon=` ; codes `NO_LAUNCH_CANNON`, `PENS_MISSING`, `PARTS_OVER` ; taille du bateau mesurée sur la coque seule.

## Budgets
Enclos ≤ 40 pièces, bateau ≤ 150, ciel ≤ 45, canon ≤ 8 : au plus ~1 160 pièces pour 24 parcelles (hors animaux et visiteurs). Un bateau par joueur, répliqué à tous.

## Vérifié / non vérifié
- Vérifié par tests Lune (mocks) : `tests/zoodeck.luau` (grille, niveaux, budgets, promenade, caméra sur les boîtes du plan, séquence et poses), `hub`, `hubzoo`, `hublisible`, `runtime` (BoatFactory réel dans le faux moteur : parcelles complètes, budget tenu).
- **Jamais vu en rendu** : allure réelle du bateau, couleurs, lisibilité des panneaux, orientation des cylindres (dirigeables, tube), hélices, clone d'avatar dans le canon, caméra de départ, fondus. À regarder dans Studio en priorité (ligne `[HubDiag]`).

## Lot « bateau » V5 (Blender, branche `claude/jeu2-art5-bateau`)
- `jeu-2-rodeo/blender/v5_bateau.py` (+ `v5_kit_bateau.py`) : coque d'etape 2 / 5 / 8 rangees (6, 15, 24 parcelles) bâtie sur les constantes ZooDeck (pont bois clair, allees de liaison claires, bordage bleu nuit, lisere dore, coque pastel en gradins avec hublots, proue en gradins + etoile, plateau du canon, rambardes blanches crenelees, bouees, maison de poupe a toit sombre, mat + guirlandes de fanions, dirigeables creme avec `Helice_*` separees), canon (`Tube`, `Affut`, `Bague`, `Meche` separes), 4 nuages voxel, 3 dirigeables lointains. 1 m = 3,5 studs du plan.
- 11 modeles Approved (`art/out/bateau/ids_bateau.json`) branches : `Assets.Boat[1..3]` (Rows, Size, DeckUp, DeckZ), `Assets.Cannon` + `CannonInfo` (aussi le canon de la piste, Track), `Assets.Ambient`. Anciens ids : `Assets.Legacy`.
- `BoatFactory` : coque/canon/ciel Blender si chargement + AssetGauge (Structure, taille du plan +-3 %, avant `Assets.ModelFront`) OK, sinon version procedurale inchangee (attributs `BoatSource`, `Source`). Avec la coque d'etape, les rangees affichees = Rows de l'etape (places en plus = parcelles libres) ; cadrage serveur sur `PenSlots`.
- **Jamais vu dans Studio** : sens reel de la proue a l'import FBX (si a l'envers : `Assets.ModelFront = "+Z"`), axe local des helices (rotation autour de Z local), pivot reel des MeshParts.
