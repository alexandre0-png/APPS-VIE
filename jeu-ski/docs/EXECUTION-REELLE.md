# Exécution réelle : vérifier le jeu comme Roblox l'exécuterait, sans Roblox

Tout le jeu a été écrit et testé sous Lune avec des faux moteurs permissifs. Le premier test Studio a montré des erreurs que ces
faux moteurs ne pouvaient pas voir. Ce document décrit les deux outils qui cherchent ces erreurs avant un test Studio, ce qu'ils
ont trouvé, et ce qu'ils ne peuvent pas voir.

**Depuis le 2026-12-29, une partie du jeu est exécutée sur de vrais serveurs Roblox** (section 0). Ni l'image, ni la fluidité, ni
la physique n'y sont visibles : elles restent à juger en Studio. L'émulateur reproduit des règles documentées de Roblox ; il se trompe
là où ces règles sont mal connues ou non modélisées (section « Limites »).

## 0. Vrai serveur Roblox : `tools/roblox_reel.py` (2026-12-29)

Open Cloud « Luau Execution » lance un script Luau sur un serveur Roblox, dans une version ENREGISTRÉE de la place (non publiée : la
version en ligne ne change pas). Les scripts du jeu n'y démarrent pas seuls : `--@inclure` les exécute tels quels. L'outil refuse tout
script qui touche aux DataStores, aux achats, aux messages ou à la téléportation.

```
tools/reel/enregistrer.sh                                        # enregistre la place, affiche le numéro de version
REEL_VERSION=<n°> python3 tools/roblox_reel.py tools/reel/monde.luau 290
```

| Script (`tools/reel/`) | Ce qu'il mesure | Résultat du 2026-12-29 |
|---|---|---|
| `modeles`, `calage`, `pieces` | les modèles Blender téléversés, pièce par pièce | 90 chargés sur 90 ; pièces à moins de 0,16 stud de leur place dans le FBX |
| `branches` | SurfaceAppearance des branches : identifiants dans la place, clonage par `DecorLoader`, teinte | 29 modèles posés sur 29, une surface chacun, carte identique à celle de la place |
| `pieces_lot` | les 6 modèles ajoutés ensuite (boutiques, garderie, remisage, peau du salon VIP, gare des remontées) | 6 sur 6 ; pièces à moins de 0,01 stud de leur place dans le FBX |
| `gares_remontees` | relief sous l'emprise 18 × 22 de `Gare_Remontee`, 10 gares | de -3,0 studs (aval des télésièges, en haut) à +3,3 (amont des tapis, en haut) : socles prolongés de 3 studs sous terre |
| `gare_murs` | halle haute de la télécabine et murs de neige de l'arène, posés par les scripts du jeu (version 44, enregistrée, non publiée) | halle posée, centre à 3,99 studs de la montée, base à -10,00 pour un relief de -10,5 au plus bas à 2 studs au-delà du bord ; 12 murs sur 12 habillés, dissymétrie 0,000, sommet +0,26 au plus, congère 0,58 ; pavés (rendus opaques depuis, pour la caméra) seuls solides, seules cibles |
| `voxels` | où se trouve la surface du terrain selon l'occupation écrite | une demi-cellule (2,00 studs) au-dessus |
| `monde` | monde entier construit par les scripts du jeu : durées, relief des 18 pistes, assise des modèles et des gares | écart moyen piste / neige 0,05 stud ; 12 gares au niveau ; 167 modèles posés, 1 seul à plus de 1,5 stud du sol (mazot contre un talus) |
| `chemins` | trajets à pied (PathfindingService du moteur) | village → tapis, téléski, télécabine, télésiège du park : trouvés ; haut de chaque remontée → départs desservis : 21 sur 21 |
| `congeres` | congères du village (`Shared/SnowPiles`, `Terrain:FillBall`) et neige au travers des pavés | 114 congères de 0,5 à 2,6 studs ; 0 point sur 6 104 au travers (786 au premier réglage, vert dans l'émulateur). `FillBall` : sommet à 0 → +0,7 stud, à 0,5 → +1,8, à 1 → +2,3 ; portée 5 à 7 studs |
| `pieds` | écart entre le bas du mobilier et ce qui le porte | 0,5 stud de vide sous les lampadaires, bonshommes de neige et râteliers posés sur la neige ; corrigé, plus aucun objet au-dessus du sol |
| `bosses` | champs de bosses du Mur des Bosses : creux au sommet réels | 2,1 et 2,4 studs pour 2,8 demandés ; le moteur garde 55 % de l'amplitude (longueur d'onde 26 × 16 studs), corrélation 0,93-0,95. `TrackKit.MOGUL.engine` porte ce facteur pour la simulation |
| `rochers` | rochers des deux zones `rocks` du freeride (`Shared/RockPlan`) | 13 rochers, modèle posé et solide, base sous la neige sur tout le tour. Avant : panneaux et filets sans aucun rocher, filets posés en travers de la pente |
| `lac` | lac gelé d'altitude (`World.plains`, champ `lake`) : ce qui est visible d'en haut | glace d'un seul tenant, rive irrégulière, aucun bord de plaque visible ; accessible à pied sans saut |
| `modules` | chargement des modules partagés et serveur | 334 sur 334 sans erreur |
| `rig`, `rig2`, `rig3` | squelette des avatars actuels | R15 : `AnimationConstraint` ; R6 : `Motor6D` |

Assets : 141 images et 90 modèles « Approved » et actifs (API des assets), 35 sons chargés sur 35.

### Défauts que seul le vrai moteur pouvait montrer (corrigés)

1. **Aucun modèle Blender ne s'affichait.** L'import Open Cloud livre les modèles en centimètres (×100, plafonné à 2048 studs par
   pièce). La garde de taille refusait donc les 61 modèles contrôlés et la forêt refusait ses arbres : le jeu montrait partout ses formes
   de secours. `DecorLoader.toStuds` ramène chaque modèle à sa taille Blender exacte (`Config/DecorSizes`), refuse un modèle déformé.
2. **La neige était 2 studs trop haute partout** : bâtiments, gares, panneaux et piquets enfoncés d'autant. `TerrainPlan.SURFACE_LIFT`.
3. **Aucune animation de ski, d'emote ou de lancer ne pouvait bouger un avatar R15.** Roblox a remplacé leurs `Motor6D` par des
   `AnimationConstraint` (obligatoire au 18 février 2027) ; le jeu ne cherchait que des `Motor6D`. `AnimRig.isJoint`.
4. L'avatar par défaut a des jambes 10 % plus longues que la référence du jeu : `AnimRig.avatarScale` met la pose à sa hauteur réelle.
5. **Construction du terrain : 68 s → 11 à 14 s** (attente du premier joueur de chaque serveur). Projection sur l'axe des pistes accélérée,
   résultat identique (`tests/project_rapide.luau`).
6. Gare de télécabine du village montée à l'envers (roue côté amont, enseigne dos à la place) : lacet corrigé d'après les axes réels de
   l'import, `(x, y, z) Blender → (−x, z, y) Roblox`. Le premier modèle de gare haute (`Gondola_StationTop`) reste inutilisé : relief trop incliné (`tools/reel/gares.luau`) ; remplacé par `Gare_Telecabine_Haute`.
7. Snowpark : un rail ou une boîte pris depuis la neige, accepté par le client, était refusé et compté suspect par le serveur ; les tremplins
   2 et 3 sont relevés de 0,5 stud, leur vol tombait pile sur le seuil de notation (0,68 s).
8. Piquets, dameuses et canons posés avant l'arrivée des modèles gardaient leur forme de secours ; objets du village enterrés dans un talus.

L'émulateur reproduit maintenant ces trois lois (modèles réels en centimètres, surface à +2 studs, squelette R15 actuel).

Non mesurable par ce moyen : la physique n'y avance pas (aucun `PreSimulation`), il n'y a ni client ni rendu.

### Voir le monde réel sans Studio

`export_monde` relève sur le serveur Roblox toutes les pièces du monde construit ; Blender en rend ensuite une image. C'est un contrôle
de forme, d'échelle et de placement. La lumière, le post-traitement et les textures du moteur n'y sont pas.

1. `REEL_VERSION=<n°> REEL_MAX=<caractères> python3 tools/roblox_reel.py tools/reel/export_monde.luau` → export texte.
2. `lune run tools/monde_terrain.luau -- <x> <z> <rayon> <pas> <sortie>` → relief autour d'un point.
3. `lune run tools/reel/aspects.luau -- aspects.json` → couleurs et matières des modèles.
4. `python tools/reel/rendre_monde.py` (module `bpy`) → image.

## 1. Sémantiques Roblox où le code peut se tromper

| Sémantique | Risque | Couvert par |
|---|---|---|
| Membre, enum, classe, service inexistant ou mal orthographié | erreur à l'exécution (« X is not a valid member of Y ») | analyse statique + émulateur (instances strictes) |
| Type de valeur écrit dans une propriété (`Color = nil`, enum d'un autre type) | erreur « invalid argument #3 » ; les faux moteurs acceptaient tout | émulateur (contrôle de type par le dump) |
| Service ou méthode réservés à un côté (DataStore, `FireClient`, `RenderStepped`, `LocalPlayer`) | erreur ou nil | analyse statique (contexte du script) + émulateur |
| Propriété en lecture seule, sécurité (RobloxScriptSecurity…) | erreur | les deux |
| Ordre et délai de réplication (ReplicatedFirst, ReplicatedStorage, PlayerScripts copié enfant par enfant, PlayerGui) | accès direct à un enfant pas encore arrivé | émulateur (réplication FIFO différée, ordre hostile des scripts) |
| `WaitForChild` sans délai sur un objet qui n'arrive jamais | attente infinie silencieuse | émulateur (liste des attentes bloquées, alerte « Infinite yield possible ») |
| StreamingEnabled : instances et terrain absents hors rayon côté client | nil côté client, raycasts dans le vide | émulateur (grille de streaming, modèles atomiques / persistants, terrain borné au rayon) |
| `CharacterAutoLoads = false`, `LoadCharacter` sans SpawnLocation | apparition à (0, 100, 0), chute dans le vide | émulateur (note + physique de chute) |
| RemoteEvent tiré avant la connexion du récepteur | file d'attente, perte au-delà | émulateur (file avant connexion, sérialisation des arguments) |
| Erreur dans `task.spawn` / signal | ne remonte pas, le reste continue | émulateur (toutes les erreurs comptées avec script et pile) |
| `Terrain:WriteVoxels` : résolution 4, alignement, 4 194 304 voxels max | erreur | émulateur |
| `InsertService:LoadAsset` : yield, droits, échec | modèles absents | émulateur (réussite et modèles réels par défaut ; `--loadasset-fail` = pire cas) |
| DataStore : yield, API désactivée, place non publiée | erreur à l'appel | émulateur (modes ok / apiDisabled / unpublished) |
| Valeurs par défaut (Anchored = false, CanCollide = true, Visible = true…) | pièces qui tombent, interfaces invisibles | émulateur (défauts du dump, complétés par la base de réflexion de Lune ; inventaire des pièces non ancrées) |
| Attributs (types autorisés, nom), tags CollectionService (seulement dans le DataModel) | erreur ou tag invisible | émulateur |
| Temps : `task.wait`, Heartbeat, `os.clock` pendant un calcul long | délais d'attente dépassés pendant la construction | émulateur (temps virtuel + temps de calcul réel ajouté à `os.clock`) |
| Arité entre modules (argument manquant → nil) | valeur nil propagée | analyse statique (règle `arite`) |

## 2. Analyse statique : `tools/api_check.py`

- Source : `Full-API-Dump.json` officiel, version 0.751.0.7511598, pris sur le miroir public
  `MaximumADHD/Roblox-Client-Tracker` (branche `roblox`). `setup.rbxcdn.com` est refusé par le proxy de cet environnement (403).
  `tools/api/build_api_db.py` le compacte en `tools/api/roblox-api.json` (983 classes, 682 enums).
- Extrait de `src/` : enums, `Instance.new`, noms de classe (`IsA`, `FindFirstChildOfClass`…), `GetService`, appels de méthode,
  accès aux membres des variables dont le type est connu.
- Règles en erreur (échec de `check-game`) : `enum`, `classe`, `service`, `contexte`, `methode`, `securite`, `membre`,
  `lectureSeule`, `arite`, `autoReference`. En alerte : `deprecie`.
- Exceptions justifiées : `tools/api/allow.txt` (3 : API du PlayerModule de Roblox, absent du dump, `Glisse/PlayerControls.luau`).
- Test : `tests/api_static.luau` (dont un fichier volontairement faux, pour prouver que l'outil détecte).
- Limite : sans inférence de types complète, un membre lu sur une variable non typée n'est validé que par son nom.

## 3. Émulateur : `tools/emu/`

| Fichier | Rôle |
|---|---|
| `engine.luau` | instances strictes pilotées par le dump (membre inexistant, type, lecture seule, sécurité), ordonnanceur en temps virtuel, signaux, `require` par côté |
| `services.luau` | globales Roblox, méthodes d'Instance, RunService, TweenService, Humanoid, GUI, UserInputService, etc. |
| `terrain.luau` | `WriteVoxels` / `ReadVoxels` avec leurs limites, hauteur de terrain, raycast (pièces orientées + terrain), requêtes spatiales |
| `net.luau` | deux DataModels (serveur + un par client), réplication différée, streaming, Players / personnage R15, Remotes, DataStore, Marketplace, InsertService |
| `world.luau` | arbre construit depuis `default.project.json` (identique à `rojo sourcemap` : 442 nœuds), démarrage, physique minimale, aides de scénario |
| `scenario.luau` | le scénario et le rapport |

Commandes :

```
export PATH="$HOME/.roblox-tools/bin:$PATH"
lune run tools/run_emu.luau                      # scénario complet, 2 à 3 minutes, code de sortie 1 s'il reste un problème
lune run tools/run_emu.luau -- --verbose         # avec piles d'erreur et détail des étapes
lune run tools/run_emu.luau -- --loadasset-fail    # InsertService:LoadAsset échoue (repli procédural)
lune run tools/run_emu.luau -- --deferred        # SignalBehavior = Deferred
bash tools/emu_replay.sh <révision git>          # même scénario sur une autre révision du jeu
lune run tests/execution_reelle.luau             # le test intégré à check-game
```

Scénario : serveur vide ; un joueur rejoint à t = 0 (cas « Jouer » de Studio) ; 90 s simulées ; contrôles du monde (rapport
`[Monde]` serveur et client, SpawnLocation, joueur au village et posé au sol, village / remontées / forêt / piquets visibles du
client, terrain sous le joueur, interface construite, aucune attente bloquée, aucune pièce libre) ; marche au village ; remontée
(placement par `AntiExploit.reposition`, marche jusqu'au socle, invite « Monter », trajet piloté par `LiftClient`, arrivée
validée par le serveur) ; descente (`RequestGoToStart` par la vraie remote, sortie à pied de l'aire de départ, touche « avancer »
tenue : c'est la physique de `GlisseClient` qui descend) ; ouverture des 10 écrans du menu avec clic sur chaque bouton ; départ
du joueur et `BindToClose`.

### Campagnes (scénarios étendus, `tools/emu/campaigns/`)

`bash tools/emu_long.sh` lance les 20 campagnes en parallèle (25 à 30 minutes sur 4 cœurs) et affiche une ligne OK / KO par
scénario. Hors de `check-game.sh` (trop long) : à lancer avant une publication. Une seule : `lune run tools/run_campaign.luau -- <id>
--verbose`. `EMU_SECTIONS=a,b` ne garde que ces scénarios (campagnes qui utilisent `J.section`).

| Campagne | Ce qui est joué par les vrais scripts |
|---|---|
| `multi`, `decor`, `endurance` | 2 puis 4 joueurs, modèles arrivant en cours de partie, 12 minutes simulées avec recherche de fuites |
| `mobile` | allègement des téléphones (docs/PERF.md) : sapins plantés, détails et équipement masqués au loin, figurants, rapport groupé |
| `pistes_1` à `pistes_3` | les 18 pistes descendues au clavier, chrono serveur, récompense, secours, départ du jeu en descente |
| `remontees` | les 6 remontées, licence refusée, annulation, deux passagers, mort et déconnexion en trajet |
| `course`, `course_abus` | courses à 2 et 4, slalom, faux départ, téléportation, abandon |
| `bataille`, `bataille_suite` | file, tirs validés, éliminations, départs en pleine manche, deux manches d'affilée |
| `bataille_hud` | interface de bataille chez le client : file et match quittés par le bouton, bandeau « Partez ! », scores des camps et alliés, tirs des pieds à la tête (R6, R15), bouton tactile, fermeture en fin de match |
| `freestyle` | sauts, saisies, demi-tour, score serveur, récompense, triche |
| `boutique`, `saison`, `saison_bascule`, `sauvegarde` | reçus rejoués, pannes DataStore, remboursement, minuit, fin de saison, deux serveurs concurrents |
| `vie`, `r6`, `ressenti` | emotes, mort, réapparition, retour ; avatars R6 et sans `Root` ; un seul écrivain par articulation |
| `debut` | première session complète : tutoriel, repère suivi du village au tapis « Le Petit Pas », première descente, récapitulatif, prime, écran Jouer |
| `premiers_pas` | première descente guidée au clavier, téléphone couché et debout, manette : chaque leçon (tourner, freiner, finir) visible au moins 2,5 s et validée par un geste tenu, descente finie sans aucun geste, contre-la-montre de l'étape 10 |
| `peripheriques` | clavier, téléphone portrait et paysage, manette : 10 écrans audités, descente avec leurs commandes |

## 4. Résultats

### Défauts trouvés par les campagnes et corrigés (2026-12-26)

| Gravité | Défaut | Correctif |
|---|---|---|
| Bloquant | Télécabine du village impossible à prendre : gare = bloc plein de 70 × 24 × 40 autour de l'invite (portée 10), jamais remplacé par le modèle | gare construite par `LiftService` : halle ouverte, puis modèle Blender |
| Élevé | Season Pass payé perdu si le reçu était traité par un serveur resté sur l'ancienne saison | achat non confirmé sur un serveur périmé (`SeasonCore.isClosed`) ; saison sautée soldée |
| Élevé | Skieur appuyé sur un talus raide lu « en vol » par le serveur : figure refusée et alerte anti-triche sur un joueur honnête | appui relu dans l'axe du corps (`Validator.bodySupport`) |
| Élevé | Faux départ infligé pour l'ancienne position encore en route au moment du placement | fenêtre de 1,5 s, fermée après une correction anti-triche |
| Moyen | Saisie pressée dès l'envol, ou tenue jusqu'au sol, affichée mais jamais comptée | annonce en vol, tolérance serveur de 0,15 s |
| Moyen | « Retour au Village » barrée par le talus de « Sous-Bois » (13 studs) ; tapis « Flocon » enterré de 2,7 studs | priorités de terrain dans `WorldField` |
| Moyen | Téléphone en paysage : « Recommencer » et « Chausser » sous le bouton Saut, cibles de 34 px | `GlisseHudLayout`, disposition basse, cibles de 44 px |
| Moyen | Descente finie dans le village payée sans preuve de parcours | dernier point mesuré exigé à moins de 80 studs et 1 s |
| Faible | Avatars R6 : tête couchée et corps raide en glisse, tête restée tournée à pied chez les autres joueurs | posture R6 complète (`GlissePose.toR6`) : buste penché aux hanches, jambes d'aplomb, bras ; mesurée par la campagne `r6` |

Connus et gardés : berme de 6,7 studs au bord gauche de « Retour au Village » (hors axe).


### Cause du monde presque vide (premier test Studio)

Rejouée par l'émulateur sur la révision testée ce jour-là (`bash tools/emu_replay.sh 60c36ff^`) :

1. En Studio, `allowDev = RunService:IsStudio()` construisait la piste d'essai des développeurs, placée autour de l'origine du
   monde (0, 0), avec son terrain.
2. Aucune SpawnLocation n'existe pendant la construction ; au bout des 60 s de `READY_TIMEOUT`, `LoadCharacter` fait apparaître
   le joueur en (0, 100, 0) : il tombe sur la piste d'essai. Émulateur : joueur en (0, 404, 30) à la fin.
3. Le village est en (3200, 124, 3650), à environ 4 800 studs. Rayon de streaming : 1 024 studs. Côté client : 3 pièces du
   village sur 396, 0 repère, 0 panneau « Départs », 0 piquet.
4. Sur toutes les pistes, `SignBuilder.makeTrail` était appelé avec 9 arguments au lieu de 10 : `board.Color = nil`, erreur
   « Color3 expected, got nil », piste abandonnée après ses portiques. 18 pistes sur 18 en échec : aucun panneau.

Ce que montre la vidéo (neige, montagnes lointaines, quelques piquets, un portique, ni village ni remontées ni panneaux) est la
piste d'essai vue depuis l'origine. Corrections : `60c36ff` (plus de contenu de développement automatique en Studio), `a09ee99`
(étapes isolées, placement garanti au village), `039a117` (argument manquant de `makeTrail`). Preuve : le test
`tests/execution_reelle.luau` échoue sur `60c36ff^` (joueur à 4 800 studs du village, village invisible) et passe sur la
révision courante (joueur à moins de 150 studs de la SpawnLocation, 396 pièces du village visibles, 348 panneaux sur 348).

Confiance : élevée sur le mécanisme (chaque maillon est reproduit) ; la confirmation finale reste la ligne `[Monde] COMPLET` ou
`INCOMPLET : aucun élément bloquant` dans la Sortie de Studio.

### Erreurs certaines corrigées

| # | Gravité | Fichier | Défaut | Preuve |
|---|---|---|---|---|
| 1 | Bloquant | `Tracks/SignBuilder.luau` | `makeTrail` : 9 arguments au lieu de 10 → `Color = nil` → 18 pistes sans panneaux, marques, filets, lampes, snowpark | `tests/api_static.luau` (règle `arite`), émulateur : 348 panneaux / 348 |
| 2 | Élevé | `Forest/ForestClient.client.luau` | `Planned` comptait les arbres écartés volontairement (niveau de détail, plafond de triangles) : le rapport client annonçait toujours « INCOMPLET : forêt locale » (666 / 675) | émulateur : étape `[Monde] client` |
| 3 | Moyen | `UIController/Screens/MapScreen.luau` | `backBtn` lu dans son propre initialiseur : global nil au clic « retour » | `tests/api_static.luau` (règle `autoReference`) |
| 5 | Moyen | `CharacterSpawn/init.luau` | `READY_TIMEOUT` de 60 s inférieur ou égal à la durée de construction : apparition en (0, 100, 0) dans le vide avant replacement ; passé à 180 s | émulateur : plus de note « LoadCharacter sans aucune SpawnLocation » |
| 4 | Faible | `Glisse/GlisseServer.server.luau` | `RequestGoToStart` passait des Vector3 à un module qui lit `.x .y .z` ; ne fonctionnait que par les alias minuscules du moteur | émulateur : étape `RequestGoToStart traité sans erreur` |

### Mesure à connaître

La construction du monde consomme environ 55 s de calcul Luau dans l'émulateur (355 blocs de terrain, 7,2 millions de voxels,
puis environ 2 700 pièces). `CharacterSpawn.READY_TIMEOUT` valait 60 s : le joueur qui rejoint à t = 0 apparaissait avant la fin,
en (0, 100, 0), sans sol, puis était replacé au village. Le délai passe à 180 s (correction 5) : le joueur attend le monde et
apparaît directement au village. La durée réelle dans Roblox reste inconnue (« À vérifier en Studio »).

### Talus de bord de piste : levé
Le premier scénario montrait un skieur passant sous la neige sur un talus à 63° de « Sous-Bois ». `tests/glisse_talus.luau` rejoue la physique
de glisse sur les 18 pistes (2 endroits, 2 côtés, 60 et 115 studs/s, 20 images/s) : 0 passage sur 144, enfoncement maximal 2 studs pour 3 de
marge. Le défaut venait du terrain approché de l'émulateur.

## 5. Limites de l'émulation

- Vitesse : le temps de calcul mesuré est celui de Lune, pas celui de Roblox. Les seuils en secondes ne sont pas transposables.
- Physique : chute verticale et contact au sol seulement. Pas de collisions latérales, pas de contraintes, pas de sièges.
  Le personnage en glisse est piloté par `GlisseClient` (fidèle), la marche est imposée par le scénario (non fidèle).
- Rendu, mémoire, images par seconde : non mesurables. Les 14 fps et 3,2 Go observés en Studio ne sont pas vérifiés ici.
- Animations : `Animator` et `AnimationTrack` sont des coquilles (aucune pose calculée).
- Interface : mise en page minimale (listes, grilles, contraintes) ; elle trouve les boutons injoignables, pas les textes coupés.
- Marketplace : prix fictif de 99 R$ pour tout produit → alertes « prix réel <> configuré : vente bloquée » attendues ici.
- `InsertService:LoadAsset` échoue par défaut (pire cas) : les 61 modèles de décor sont remplacés par le repli procédural.
- `Vector3.x / .y / .z` en minuscules existent dans Roblox, pas dans Lune : un tel accès vaut nil dans l'émulateur.
- Tout membre du dump appelé sans émulation est compté dans « API appelée mais non émulée » : jamais silencieux.
- Jusqu'à 4 joueurs et 2 serveurs. Pas de téléportation entre places, pas de MessagingService réel.

## 6. À vérifier en Studio

Voir `docs/CHECKLIST-TEST-STUDIO.md`, section « Exécution réelle ». Chaque point y donne la ligne de Sortie attendue.
