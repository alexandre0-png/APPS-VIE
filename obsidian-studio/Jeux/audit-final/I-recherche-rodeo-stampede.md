# Recherche : règles publiques de Rodeo Stampede (Featherweight Games / Yodo1)

Date de la recherche : 2026-12-12. Lecture seule : aucun téléchargement du jeu, aucun code ni asset consulté. Tout est résumé avec mes mots à partir de guides et wikis publics.

Légende de confiance : H = haute (2 sources ou source très détaillée), M = moyenne (1 bonne source), B = basse (indice indirect). « Non trouvé » = aucune source lue ne le dit.

Sources principales (abrégées S1 à S7) :
- S1 : GameSkinny, guide « Wield your lasso (and zoo) like a pro », 30 juin 2016. https://www.gameskinny.com/tips/rodeo-stampede-tips-wield-your-lasso-and-zoo-like-a-pro/
- S2 : GameSkinny, guide « All Savannah animals riding guide », 6 juil. 2016. https://www.gameskinny.com/tips/rodeo-stampede-all-savannah-animals-riding-guide/
- S3 : LevelWinner, guide de 11 conseils, 27 juin 2016. https://www.levelwinner.com/rodeo-stampede-tips-cheats-strategy-guide-11-hints-collecting-animals-managing-sky-zoo/
- S4 : PocketGamer, « How to unlock every animal in Rodeo Stampede », 2018. https://www.pocketgamer.com/rodeo-stampede/how-to-unlock-every-animal-in-rodeo-stampede
- S5 : Wiki Fandom « Rodeo Stampedia », pages Obstacles (https://rodeo-stampede.fandom.com/wiki/Obstacles), Savannah (https://rodeo-stampede.fandom.com/wiki/Savannah), Zoos (https://rodeo-stampede.fandom.com/wiki/Zoos), Habitats (https://rodeo-stampede.fandom.com/wiki/Habitats), Missions (https://rodeo-stampede.fandom.com/wiki/Missions), Class: Boss (https://rodeo-stampede.fandom.com/wiki/Class:_Boss), Zones and Animals (https://rodeo-stampede.fandom.com/wiki/Zones_and_Animals), page du jeu (https://rodeo-stampede.fandom.com/wiki/Rodeo_Stampede:_Sky_Zoo_Safari).
- S6 : Page Yodo1 du jeu, https://www.yodo1.com/rodeo-stampede (extrait de recherche seulement) ; EverybodyWiki https://en.everybodywiki.com/Rodeo_Stampede (extrait seulement).
- S7 : Pistes non lues (hors réseau autorisé ou extrait seul) : article Yodo1 https://www.yodo1.com/en/blog/how-rodeo-stampede-survived-the-wild-hypercasual-years, PocketGamer.biz https://www.pocketgamer.biz/how-rodeo-stampede-survived-hypercasual-wild-years/, présentation de Dan Graf (artiste) via https://rodeo-stampede.fandom.com/wiki/Dan_Graf.

Limites : WebFetch refusait les domaines (non autorisés), donc Firecrawl a servi pour lire les pages. Les fiches 148apps, Heavy, YouTube n'ont pas été lues. Aucun GDC/postmortem trouvé. Date de sortie : 22 juin 2016 selon le wiki (EverybodyWiki dit 22 juillet ; je retiens juin, sans importance pour le gameplay).

## 1. Cycle de base

- Jeu de type « endless runner » où la distance n'est pas l'objectif principal : on collectionne des animaux pour un zoo volant. Source S5 (page du jeu). Confiance H.
- On est en selle sur un animal qui court seul. On lance le lasso sur un autre animal visible pour sauter dessus. Toute bête à l'écran peut être lassoée et montée un temps limité avant qu'elle s'énerve. S5, S3. H.
- Technique conseillée : maintenir le toucher au moment où l'on saute (pas quand le cercle de visée apparaît) ; le cowboy se projette sur l'animal qui entre dans la portée. S3. M.
- Le « cercle » du lasso rétrécit à chaque atterrissage sur un nouvel animal ; la taille de départ est la plus grande et tombe vite à environ la moitié. Sauter souvent au début raccourcit donc la course. S1. H (S2 confirme).
- Rater : la course ne se termine pas toujours à pied. Si le saut ne mène à aucun animal, c'est la chute/fin de run ; on ne voit aucune phase « à pied » décrite. Non trouvé de façon explicite ; les guides parlent de « crash » = fin de course. M/B.
- Collisions : heurter un obstacle ou un animal (si la monture n'a pas la capacité de le traverser) provoque le crash et termine la course. S2, S5 (ex. « les volcaniques tuent », « tomber d'une falaise termine la course »). H.
- Murs : barrières sur les côtés, indestructibles ; « Central Rock » = très gros rocher central, indestructible ; falaises (sauf Savane et Jungle) = chute et fin de course. S5 Obstacles. H.
- Objets cassables : caisses (cassées pendant la course donnent environ 5 à 10 pièces chacune), arbres, buissons, rochers. S3, S5. M/H.
- Sources de ralentissement : eau ralentit la plupart des montures (certaines sont boostées) ; glace (Toundra) = contrôle glissant. S5. M.

## 2. Colère des montures

- Chaque monture a un minuteur de patience : monter trop longtemps la met en colère. Un point d'exclamation rouge clignote à côté d'elle pour avertir (non affiché pour l'éléphant et les très grosses bêtes, qui jettent le joueur tout de suite). S3. M.
- Durée par espèce : variable ; aucun chiffre absolu trouvé. On sait que les niveaux d'habitat ajoutent des secondes (ex. buffle +2 s au niveau 2 puis +1 s au niveau 6 ; zèbre +2 s ; éléphant +1 s deux fois ; autruche +2 s ; vautour +2 s au niveau 6). S2. M pour les deltas ; durées de base : non trouvé.
- Effet de la colère par espèce (Savane) : S1 et S2. H.
  - Buffle : se met à ruer, plus dur à contrôler mais facile ; dans S3 il désarçonne et part dans des directions aléatoires (S3 et S1/S2 divergent légèrement ; M).
  - Zèbre : rue aussi, plus dur à contrôler que le buffle.
  - Éléphant : projette tout de suite le joueur loin vers l'avant.
  - Autruche : accélère de plus en plus ; on peut la monter longtemps jusqu'à perdre le contrôle.
  - Girafe : s'arrête et lance le joueur vers l'avant, plus haut que l'éléphant.
  - Vautour : cesse de voler haut, se met à plonger/remonter (oscille) comme un coureur au sol.
  - Lion : ralentit nettement puis mange le joueur à la fin du minuteur.
- Que doit faire le joueur ? Aucune action « maintenir/glisser » n'est décrite pour calmer l'animal : la réponse est de sauter vers une autre bête avant ou pendant la colère. Le lion se « nourrit » en mangeant d'autres animaux (prolonge la patience). S2. H pour le principe, M pour l'absence d'autre geste.
- Récompense : à haut niveau d'habitat (niveau 7), monter un animal en colère ou accomplir son action signature donne des pièces bonus. S2, S5 Habitats. H.

## 3. Capacités et variantes par espèce

Savane (S2, source très détaillée ; H sauf mention) :
- Buffle : charge initiale à l'atterrissage (niveau 3) qui pousse les animaux et casse rochers/arbres ; la charge peut durer +1 s (niveau 5) ; peut aussi attirer le lasso vers lui (niveau 1).
- Zèbre : au niveau 3, le saut sur un zèbre ne rétrécit plus le lasso ; ses ruades repoussent les autres animaux (niveau 2).
- Éléphant : traverse les animaux par défaut, les rochers au niveau 3, les autres éléphants au niveau 5.
- Autruche : très rapide et de plus en plus en colère ; au niveau 5 elle projette le joueur en avant au crash (second chance) ; caisses x3 ; peut longer les murs sans crash (S5 Savannah).
- Girafe : lance le joueur plus loin et plus haut ; augmente temporairement le lasso de 20 % au saut (+20 % de plus au niveau 6) ; peut « trébucher » et continuer au lieu de crasher (niveau 3).
- Vautour : vole au-dessus des obstacles/animaux ; perche plus bas sur les rochers (plus facile à lasso) au niveau 2.
- Lion : mange les animaux ; mange d'autres lions (niveau 3) puis tout (niveau 5).
- Animaux non attrapables en l'air ? Non trouvé de règle « animal inattrapable » ; en revanche les « pièges » (animaux-obstacles) existent (ci-dessous) et les vautours volent.
- Animaux pièges (S5 Obstacles) : trois types, « attendeurs » (alligator en Jungle, drop bear en Outback), « surprenants » (morse en Toundra), « chasseurs » (T-Rex en Jurassic, araignée au Jardin). Absents de Savane, Montagnes, Olympe, Grande Muraille. H.
- Rares/variants : chaque espèce a plusieurs variantes cosmétiques et rares (buffle : Cape, Forêt, Bison, etc. ; liste longue pour toutes les espèces). Elles apparaissent plus ou moins rarement dans le troupeau. S2, S4. H.
- Probabilités chiffrées : non trouvé. Règles qualitatives : niveau 1 d'habitat ajoute des variantes ; niveau 8 double la fréquence des rares ; niveau 9 ajoute une rare supplémentaire (Sky Zoo). S4, S5 Habitats. H.
- Animaux « secrets » : conditions d'exploit (ex. monter un buffle 750 m = Diabuffalo ; sauter sur 7 espèces dans un run = Zèbre de Troie ; manger 30 animaux avec un lion = Le Ion Chef ; monter 2000 m puis sauter sur le vautour du grand rocher = Vulture-on). S4. H (liste complète pour 6 zones).
- Dorés/« Cash Cow » : « Cash Cow » est une variante de buffle liée à l'argent et un achat in-app qui double les revenus du zoo (S1, S2). Pas d'animal « doré » générique documenté. M.

## 4. Progression par zone et distance

- Zones : Sky Zoo = Savane, Jungle, Montagnes, Outback, Toundra ; Space Zoo = Jurassique, Olympe, Jardin, Grande Muraille ; Ocean Zoo = Océan. S5 Zones and Animals. H. (EverybodyWiki cite huit zones ; il manque les deux dernières ajoutées plus tard.)
- Début : seuls Buffle, Zèbre, Éléphant apparaissent. S4. H. Les autres espèces arrivent avec les sous-niveaux de zone et la distance.
- Tableau Savane (S5 Savannah) : Savane 1 débloque buffle, zèbre, éléphant (dès 0 m) ; Savane 2 autruche (dès 0 m) ; Savane 3 girafe (à partir de 1000 m) ; Savane 4 vautour (dès 0 m) ; Savane 5 lion (à partir de 1000 m). H.
- L'environnement s'assombrit légèrement à 1000 m puis 2000 m. À partir de 1000 m environ, les troupeaux sont beaucoup plus serrés ; au-delà de 2000 m il y a beaucoup d'animaux (le lion y est conseillé). S3, S5. M.
- Courbe de vitesse précise : non trouvé (seulement indices : les animaux rapides le sont, l'autruche accélère). Rétrécissement du lasso : voir §1.
- Difficulté par zone : Savane la plus facile (murs lisses, large). Le reste est plus complexe (obstacles propres à chaque zone : feu en Outback, glace en Toundra, pierres volcaniques après 1000 m en Jurassique, éclairs à l'Olympe, toiles au Jardin, flèches à la Grande Muraille). S5. H.
- Déblocage de zone : on paie des pièces via la carte (bouton « Explore + Expand ») après missions ; la Jungle demande d'avoir exploré toutes les sous-zones de la Savane. S3 et résultats de recherche (levelwinner/pocketgamer). M.

## 5. Apparition des animaux (spawn)

- Les animaux courent en troupeau dans un couloir ; ce ne sont pas des solitaires. S1, S3. M.
- Taille exacte des troupeaux, direction (vers le joueur ?) et fréquence des obstacles : non trouvé (indices : « troupeaux plus serrés après 1000 m », S3).
- Structure par blocs/chunks répétés : non documentée. Indices : rochers centraux isolés ou par paires, rivières horizontales (S5 Savannah). B.
- Obstacles types par zone : voir tableau §1 et S5 Obstacles (arbres, buissons, rochers, falaises, eau, glace, etc.). H.
- Possibilité utile (S1) : si on manque une espèce nouvelle, mourir volontairement puis accepter « continuer » replace derrière l'espèce nouvelle. M (astuce de joueur, non officielle).

## 6. Boss / missions « rodeo »

- Les « boss missions » (S5 Class: Boss) sont de petites quêtes pour apprivoiser des animaux boss : on les débloque en finissant un nombre croissant de missions du zoo ; ils sont accessibles à partir de Savane 4 (Bosstrich dès Savane 2). Ils sont ensuite présents durablement dans la course. Pas d'animal boss pour l'Océan. H.
- Mécanique de capture « barre/cercle qui se remplit » : non trouvé. Durée et récompense chiffrées : non trouvé (le wiki parle d'XP de récompense, sans valeur lue).

## 7. Seconde chance, boosts, vidéos

- Après un crash, on peut « continuer » (en regardant une pub) ; le joueur est replacé dans le troupeau. S1. M. Durée d'invincibilité, point de réapparition exact : non trouvé.
- Les pubs récompensées servent aussi à : doubler les pièces des visites du zoo et des missions, accélérer l'arrivée de nouvelles missions, remplacer une mission. S1, S5 Missions. H.
- Boosts de course : non trouvé. Bébés animaux et « Mission Mule » (missions illimitées) donnent des bonus. S5. M.

## 8. Zoo / sanctuaire

- 3 zoos : Sky, Space, Ocean ; chaque zoo est un vaisseau volant ; les habitats montent 9 fois (Level 0 à 9). S5 Zoos/Habitats. H.
- Revenus : chaque animal du zoo rapporte de l'argent de billets lors des « croisières » (ouverture au public) ; plus d'animaux = plus d'argent ; niveau 4 d'habitat = +50 % de billets (Sky) ; des pièces tombent dans les allées et se ramassent en touchant. S3, S5. H.
- Niveau 0 = habitat construit mais sans revenu ; niveau 1 = variantes en course ; niveau 7 = pièces bonus ; niveau 8 = rares x2 ; niveau 9 = une rare de plus. S5 Habitats. H.
- Space Zoo : un upgrade tous les 3 missions (3 choix aléatoires) ; Ocean Zoo : un upgrade à chaque palier de distance, +500 m à chaque fois. S5. H.
- Missions (Sky Zoo) : 1 à 3 étoiles, une nouvelle mission toutes les 6 heures environ ; récompense en pièces augmentant avec la zone atteinte (Savane 50/100/150, Jungle 200/400/600, Montagnes 600/1200/1800, Outback 2000/4000/6000, Toundra 5000/7500/10000). S5 Missions. H.
- Menus : carte des zones (Explore + Expand), zoo/habitats, missions, choix de la monture de départ parmi les animaux déjà montés. S3. M. Album « Safari »/photos : non trouvé.
- « Dompter X animaux » : plusieurs missions du type « monter N buffles », « parcourir une distance » (S3). M.

## 9. Départ de course

- Canon/dirigeable, animation d'ouverture, rampe d'accélération, caméra : non trouvé. Indice : on choisit la monture de départ dans l'enclos du zoo avant de partir (S3). Vitesse initiale : non trouvé.

## Ce qu'on peut reprendre comme règles dans notre jeu Roblox (sans copier code ni assets)

Idées génériques à confiance au moins moyenne, à réimplémenter avec notre propre code, nos noms et nos modèles :
1. Boucle de base : on chevauche un animal, on en vise un autre dans un cercle de visée, on saute dessus ; heurter un obstacle ou tomber d'une falaise termine la course. (H)
2. Le cercle de visée rétrécit à chaque saut réussi ; une espèce spéciale peut le préserver ou l'agrandir temporairement. (H)
3. Jauge de patience par monture : au bout d'un temps, elle s'énerve, avec un avertissement visuel ; le comportement de colère dépend de l'espèce (ruade, projection vers l'avant, accélération, plongeon, dévoration). (H)
4. Capacités par espèce : charge à l'atterrissage, traverser animaux/obstacles, manger pour prolonger, saut plus long, animal volant. Améliorations de ces capacités par niveau d'enclos. (H)
5. Progression en zones : seules 3 espèces au début, une nouvelle espèce par sous-zone ; certaines espèces seulement après 1000 m ; troupeaux plus serrés après 1000 m, et décor qui s'assombrit à 1000/2000 m. (M à H)
6. Obstacles propres à chaque zone (feu, glace, eau lente, projectiles avec marqueur d'avertissement) et animaux-pièges (attendeur, surprenant, chasseur). (H)
7. Variantes rares par espèce : niveau d'enclos bas ajoute des variantes, niveau 8 double leur fréquence, niveau 9 en ajoute une ; certaines variantes secrètes se débloquent par exploit (ex. monter N mètres sur un animal, manger N animaux). (H)
8. Méta-boucle : zoo avec enclos améliorables (9 niveaux), revenus passifs par animal, +50 % de revenu à un palier, pièces à ramasser ; missions à 1 à 3 étoiles qui paient de plus en plus par zone et débloquent des boss. (H)
9. Seconde chance après crash via une pub récompensée (ou monnaie dans Roblox : Robux/Developer Product) ; les pubs récompensées peuvent aussi doubler les gains. (M)
10. Missions de boss : petites quêtes pour attraper un animal spécial, débloquées après un nombre de missions. (M)

À ne pas reprendre faute de source : probabilités exactes, courbe de vitesse, taille des troupeaux, détails du départ, barre de capture de boss, durée d'invincibilité du revive. À définir/tester nous-mêmes.
