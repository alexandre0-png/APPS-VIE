# Rodéo : retours de l'utilisateur après test Studio de la v95 (2026-12-13)

Capture : hub avec bateau (Blender), enclos, îlots de fond, sélecteur de monture « AUTRUCHE < > » + JOUER, colonne gauche Zoo/Carte/Mission/Boutique/Album, bandeau « Mode test Studio », RenderDiag verdict=OK, boat=blender, boatParts=369/370. Les enclos « ??? » sont très nombreux.

Retours, dans l'ordre (verbatim résumé, à traiter tous) :
R1. Les animaux sauvages sont un peu trop lents.
R2. Quand on saute, on doit continuer d'avancer, moins s'arrêter. Quand plusieurs animaux sont côte à côte et qu'on saute, le perso s'arrête alors qu'il doit continuer à avancer (en ralentissant juste un peu). Exploit actuel : « je saute, j'attends, et je ne meurs jamais ».
R3. Le sélecteur de monture propose l'AUTRUCHE (non capturée) au lancement : illogique. On lance avec le buffle (premier animal capturé). Seuls les animaux déjà capturés sont jouables au départ. Le tutoriel ne doit pas offrir l'autruche.
R4. Interface trop chargée sur téléphone. Ajouter une explication du fonctionnement des menus, un petit tutoriel au départ.
R5. « Je crois qu'il y a une maison au fond du bateau. Il faut faire aussi en sorte que... » : phrase interrompue, à clarifier avec l'utilisateur.
R6. Trop d'animaux au début qu'on ne peut pas débloquer : ils se débloquent à force de missions/exploration. Les animaux ne doivent apparaître qu'en fonction de la progression (mission passée, avancée dans le jeu), pas seulement de la distance. Trop d'animaux au départ en course.
R7. Si on possède déjà l'animal, il n'y a pas d'animation/zone de capture : il faut le cercle de capture même pour une espèce déjà possédée.
R8. Il y a toujours une zone grise quand on veut rejouer rapidement (rejouer juste après une course).
R9. Trop de variantes dès le début ; on ne voit pas les variantes (on ne voit que les buffles de base) ; les variantes capturées « tournent sur elles-mêmes » (aperçu). Il faut voir apparaître toutes les espèces et les variantes.
R10. Qualité graphique des courses moyenne. Caméra : même angle que Rodeo Stampede de base (se repérer au wiki et à internet ; ne rien copier de code/assets).
R11. Menu boutique des animaux : pas mal, mais pas de croix pour le quitter. Il débloque trop facilement les animaux : prix en pièces nettement plus élevés (on n'est pas censé tout débloquer en achetant). Ne touche pas aux produits Robux ni à leurs prix.
R12. Défis de passage de niveau en niveau trop faciles (niveau 1 → 2 trop vite) ; on va trop vite d'île en île : durcir les objectifs.
R13. S'inspirer du jeu de base via wiki/internet pour ces points (progression, camera, boutique).
Le mécanisme du jeu « marche globalement bien ».

---
# Deuxième série de retours (test de la v98, 2026-12-14, 3 captures)

Captures : (1) tutoriel des menus, carte « Carte 3/7 » : l'anneau jaune de mise en évidence est posé sur le compteur de pièces au lieu du bouton Carte (DÉCALAGE vertical/horizontal de l'anneau) ; (2) panneau Missions : se superpose à la barre Roblox du haut, un rectangle gris flou en haut, texte lisible mais mise en page brouillonne, objectifs triviaux (« Capturer 1 animal de l'île 1/1 », « Capturer 6 animaux », « Parcourir 3000 m ») ; (3) écran de fin « CHOC CONTRE UN ANIMAL ! » : le panneau est bleu-gris translucide/fantomatique, texte quasi illisible, le compteur de distance « 486 m » chevauche le compteur de pièces ; piste de falaises orange.

Retours (à traiter tous) :
S1. Décalage : l'anneau du tutoriel des menus (et tout élément positionné par AbsolutePosition) est décalé ; vérifier l'inset GUI (IgnoreGuiInset, barre Roblox) et le calcul de position pour tous les écrans (PC, téléphone).
S2. Refonte des menus (disposition, hiérarchie visuelle, lisibilité, aucun recouvrement de la barre Roblox, plus aucun rectangle gris parasite).
S3. Zone grise avant de relancer : l'écran de fin / rejeu reste gris-translucide ; corriger (le panneau de fin doit être net et opaque, le voile ne reste pas).
S4. Objectif trop simple : missions et objectifs trop faciles (quotidiennes, niveaux).
S5. Angle de la caméra toujours pas bon : se recaler sur Rodeo Stampede d'origine (analyser les images de référence du dossier reference-rodeo et le wiki/internet).
S6. Quand deux animaux s'effleurent on meurt : il faut une zone d'acceptabilité (tolérance de contact, hitbox intérieure plus petite que le modèle, effleurer ne tue pas).
S7. Les nouveaux animaux arrivent plus tard dans le jeu (décaler encore l'introduction des espèces).
S8. Meilleur graphisme des animaux (pattes en poteaux, croupes carrées, têtes en blocs : à retravailler).
S9. Au-dessus des animaux nouveaux (espèces non encore capturées) écrire « NOUVEAU » en rouge.
S10. Le zèbre va trop vite.
S11. Un animal déjà capturé : ne pas réécrire « capturé » (une espèce ne se capture qu'une fois), mais ces espèces peuvent apparaître quand même et se poser dessus reste possible (cercle de capture sans annonce ni récompense).
S12. Se servir du wiki et d'internet pour comprendre le jeu et ses comportements, et tout ré-analyser/adapter.
S13. Mauvais énervement (colère) des animaux : à refaire d'après le comportement du jeu d'origine.
S14. Améliorer le graphisme des éléments et du bateau.

---
# Troisième série de retours (test de la v112, 2026-12-17)

T1. Graphismes : améliorer encore un peu (l'utilisateur enverra des captures ; ne rien faire de gros sans elles).
T2. Moins d'espèces ET de variantes trop directement au début : « pas trop en mettre d'un coup », la progression ne doit pas être trop rapide.
T3. Vitesses par espèce : le ZÈBRE est trop rapide, le BUFFLE trop lent : réadapter la vitesse de chaque espèce.
T4. Dans l'enclos, plus besoin de l'étiquette « NOUVEAU » (visible de loin) : seulement en course sur les animaux sauvages.
T5. Vitesse de course : le jeu est très lent au départ et atteint une trop grande vitesse trop tôt (ex. déjà très rapide vers 1 300 m). La vraie accélération doit venir vers la FIN, de façon EXPONENTIELLE ; début et milieu plus lents.
T6. Sauts : parfois trop longs, parfois trop courts : adapter la portée à la situation (vitesse, animal visé), mais sans que ce soit trop facile pour le joueur. Ne pas être « trop gentil » avec le joueur (tolérances, vitesse plancher, effleurements : à rééquilibrer).
T7. Les animaux sauvages ne doivent pas traverser les obstacles (quand le joueur n'est pas dessus).
T8. Enclos saturés quand toutes les variantes y sont : soit réduire la taille des animaux, soit agrandir les enclos (les faire tous un peu plus grands, en fonction de la taille des espèces).
T9. Menu habitat (et les autres menus) : plus clair, plus synthétique, plus d'images et de pictogrammes parlants, pas que du texte.
T10. Menu des îles : la première partie doit être beaucoup plus claire : on ne comprend pas comment on passe d'une île à l'autre, ni ce que veulent dire les points de couleur.
T11. Dans les menus : pas de simples carrés et ronds peu clairs comme « designs » : utiliser des pictogrammes/illustrations qui disent ce qu'ils représentent.
