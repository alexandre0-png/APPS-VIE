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
