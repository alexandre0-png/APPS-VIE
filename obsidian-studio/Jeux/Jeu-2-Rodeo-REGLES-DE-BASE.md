# Jeu 2 : Rodéo Stampede — RÈGLES DE BASE (source de vérité)

Écrit le 2026-12-12 à partir du retour de test de l'utilisateur (v91). **Ces règles priment sur tout autre document** (économie, cahier des charges, audits). Une règle marquée (?) est mon interprétation : à corriger si fausse. Sources externes (recherche web, mesures de vidéos) : `audit-final/I-*.md` et `J-*.md` ; elles complètent, elles ne remplacent jamais cette liste.

## A. Principe du jeu
Course sans fin en vue de dessus. On saute d'animal en animal. On meurt dans trois cas, et seulement ceux-là :
1. **Rater un animal** : on saute et on ne retombe sur aucun animal.
2. **Percuter un autre animal** (sans le chevaucher).
3. **Percuter un obstacle** (rocher, arbre, mur de falaise).
Tout le reste est du confort. Les animaux **avancent en continu** : ils ne nous esquivent pas.

## B. Règles de course
- R1 **Animaux débloqués par la progression d'exploration** : au début, seulement buffles et zèbres ; les autres espèces s'ajoutent avec l'avancement (îles/niveaux d'exploration).
- R2 **Les animaux sauvages courent en continu** (mouvement permanent dans la plaine), ils n'esquivent jamais le joueur.
- R3 **Les oiseaux (vautour) volent** : en l'air, pas au sol.
- R4 **Spawn naturel** : animaux surtout solitaires, répartis irrégulièrement ; pas de groupes systématiques de 2, 3 ou 4. Les petits troupeaux restent possibles mais rares, et **on doit toujours pouvoir atterrir sur chaque animal d'un troupeau** (bug actuel : on peut ne pas atterrir sur certains).
- R5 **Rien ne bloque l'atterrissage** sur un animal : pas de zone morte, pas d'animal intouchable par erreur d'accroche.
- R6 **Quand on saute, la monture s'arrête** (le joueur ne continue pas d'être propulsé par l'ancienne animation) ; plus d'animaux autour du joueur pour pouvoir se poser ; la direction du joueur en l'air reste cohérente.
- R7 **Certains animaux ne peuvent pas être attrapés en vol** (rapides, volants, boss) (?) : la liste exacte vient de la recherche I ; DÉCISION 2026-12-13 : aucune espèce n'est exclue ; tout animal du troupeau est atterrissable, vautour en vol compris (le boss se capture comme les autres, avec son cercle de 10 s).
- R8 **Obstacles naturels**, pas seulement une ligne d'esquive : rochers, arbres, termitières répartis irrégulièrement sur la largeur ; plus de motif aligné.
- R9 **Pas de marqueurs rouges « ! » ni « ? »** près des obstacles : supprimés.
- R10 **Difficulté croissante** : la vitesse augmente avec la distance et **le lasso (zone d'accroche) rétrécit**. Faire 300 000 m ne doit pas être facile.
- R11 **Départ lent** : le début de course doit laisser le temps de se déplacer (rampe d'accélération douce), pas un départ trop rapide ni « trop tôt dans le jeu » (?) ; caméra légèrement plus reculée/en arrière.
- R12 **Départ au canon** : animation de départ avec le canon (le bateau/zoo → canon → tir), puis course.
- R13 **Zones d'apparition en blocs qui bouclent** (modèles/blocs répétés en boucle, pas de piste unique) ; on ne doit jamais voir un arbre ou un animal « dans un mur » de falaise.
- R14 **Hitbox honnête** : on ne meurt pas sans toucher le mur ou l'obstacle.

## C. Montures, colère, capture
- R20 **Chaque animal a ses caractéristiques de colère** (durée avant colère, comportement) ; la colère **n'est pas une défaite** : l'animal se secoue (ruade), et **débloque quelque chose** propre à l'espèce (capacité spéciale : charge, etc.) ; la course est donc différente selon l'animal monté.
- R21 **Capturer = rester assez longtemps sur l'animal** : un **cercle qui se charge** autour de l'animal indique le temps restant ; seul un animal gardé jusqu'au bout est capturé et ajouté au zoo. Ce n'est pas instantané.
- R22 **Boss** : jamais en 2 secondes. Rencontre tardive, conditionnée à la progression ; capture du boss avec le même cercle de chargement bien visible ; on doit voir quand il est capturé.
- R23 **Variantes d'animaux visibles** (couleurs, motifs, dorés) : le buffle doré doit avoir une différence visible et un avantage (rareté plus élevée plus loin).
- R24 **Raretés avec la distance** : plus on avance, plus les animaux rares apparaissent ; boosts Robux (démarrer à 1 000 m...) possibles, jamais de hasard payant.

## D. Défaite et revive
- R30 **Revive** : réapparition **loin de l'obstacle mortel**, avec **3 secondes de protection** (invincibilité + temps de repartir) ; jamais respawn sur l'obstacle ; jamais mort immédiate après.
- R31 Les deux boutons de revive (Robux 45 R$, seconde chance en pièces) restent ; test Robux à vérifier.
- R32 Pas d'écran noir inutile après la défaite ; « Rejouer » et « Retour au zoo ».

## E. Zoo, hub et menus
- R40 **Le zoo est la scène du hub** (bateau/enclos visibles tout le temps hors course) ; **le bateau doit être beau** (actuellement « moche ») ; des **enclos** visibles avec les animaux capturés.
- R41 **Menus soignés** d'après les références (barre du haut, boutons latéraux, panneaux d'habitat à onglets, liste d'avantages Lv 1-9) : le style actuel est jugé laid.
- R42 **Album** : soit un vrai album avec photos des animaux découverts (liste visible, vignettes), soit pas d'album du tout. Un album vide n'est pas acceptable.
- R43 **Carte** : visuelle et lisible (îles, progression, niveau, boss) ; plus de page de texte.
- R44 Pas d'espèces « compliquées » inventées en trop ; garder un contenu simple (?).

## F. Graphismes
- R50 Modèles d'animaux à améliorer (qualité jugée insuffisante).
- R51 Pas d'arbres ni d'animaux coincés dans les falaises.

## G. Ce que le code actuel (v91) viole, à corriger par lots
Voir `Jeu-2-Rodeo-PLAN-REFONTE.md` (lots numérotés, dépendances, ordre).

## H. Points à confirmer avec l'utilisateur (non bloquants : je prends l'interprétation (?) ci-dessus)
1. « Certains animaux qu'on ne peut pas attraper en vol » : quelles espèces ? (décidé : aucune exclusion, voir R7).
2. « Le départ est trop tôt dans le jeu » : le départ de course arrive trop vite après le clic sur Jouer, ou le jeu commence trop vite ? (par défaut : rampe d'accélération + délai du canon).
3. « Espèce compliquée n'existe pas » : quelle espèce/fonction est visée ? (par défaut : retirer les espèces fantaisie des îles tardives qui ne sont pas dans la liste de base).

## Décisions prises par l'assistant (mandat « prends les décisions », 2026-12-17)
- Cercle de capture : dessiné pour une NOUVELLE ESPÈCE ou une NOUVELLE VARIANTE (une variante compte comme une espèce à part, décision de l'utilisateur du 2026-12-17) et pour le boss. Animal dont l'espèce ET la variante sont déjà capturées : aucun cercle, minuterie serveur silencieuse (missions « Capturer N » inchangées), pas d'annonce « CAPTURÉ ! ».
- Atterrissage : aucune espèce exclue (R7), vautour en vol compris.
- Explorations : on garde 1 298 (≈ 70 h) et on AJOUTE les objectifs d'habitats du wiki ; on ne réduit pas à 670.
- « Y aller » de la carte : seulement pour l'île en cours (le serveur lance la course sans choix d'île).
- « Voie de disparition » : terme absent du code ; aucune modification tant que l'utilisateur n'a pas indiqué l'écran (les vitrines de raretés/variantes d'îles verrouillées restent en silhouette « ? »).
- DIAGNOSTICS : reste à true pendant les tests privés ; passage à false au moment de la mise en vente (« publie en live »), pas avant.
- Aucune mise en vente, aucun produit/prix Robux modifié sans la phrase « publie en live ».
