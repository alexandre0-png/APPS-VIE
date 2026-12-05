# Rodéo / Wild Rush : spec animaux V5 (reçue le 2026-12-05)

Statut : SPEC BRUTE de l'utilisateur, enregistrée telle quelle. Rien n'est implémenté à partir de ce document tant que les conflits de la section « Conflits à trancher » ne sont pas réglés.

## A. Mécaniques données par l'utilisateur (non conflictuelles)

### A1. Amélioration des habitants (enclos)
- Chaque amélioration d'une espèce propose au joueur un CHOIX ENTRE 2 améliorations.
- Exemples : « +3 % de chance d'obtenir des créatures rares » ; « donne des pièces quand l'animal se met en colère ».

### A2. Missions
- Le jeu contient des missions qui donnent des pièces.
- Missions visibles dans le jeu, avec récompense en pièces.

### A3. Caisses (interprétation : « causes » = caisses, à confirmer)
- Des caisses sont posées sur le parcours. En passant dessus, une animation se joue et la caisse donne des pièces.

### A4. Système animalier (rappel de la liste utilisateur)
- Chaque animal : modèle 3D propre, animations propres, vitesse et endurance propres, comportement naturel, difficulté de capture, capacité spéciale, plusieurs variantes à collectionner, fiche Pokédex, place dans l'enclos du joueur.
- Les variantes doivent différer visuellement (pas seulement une couleur) : animations, accessoires.
- Raretés : Commun, Peu commun, Rare, Épique, Légendaire, Mythique, Boss, Secret, Événement, Exclusif.
- Apparences indépendantes de la rareté, cumulables avec elle : Albinos, Mélanistique, Doré, Cristallin, Enflammé, Glacé, Électrique, Fantôme, Préhistorique, Robotique.
- Variantes minimales par espèce (une espèce n'a pas forcément toutes les variantes) : normale, classique alternative, rare, épique, légendaire, albinos, dorée, spéciale île, secrète, événementielle.
- Caractéristiques par animal : vitesse, accélération, endurance, agilité, force, difficulté de capture, temps avant incontrôlable, capacité spéciale, distance de saut, résistance aux obstacles.
- Les variantes peuvent modifier certaines capacités SANS rendre les animaux rares systématiquement plus puissants.

### A5. Exemples de capacités (à implémenter plus tard, une par espèce)
Éléphant : puissant, détruit certains obstacles, charge. Zèbre : rapide, agile, repousse les animaux proches. Lion : attaque et mange certains animaux. Autruche : très rapide après une période de course. Girafe : atteint des zones élevées. Gorille : frappe les obstacles. Alligator : efficace dans l'eau. Tigre : saute et attaque. Lama : grands sauts. Aigle : plane au-dessus des obstacles. Kangourou : enchaîne les sauts. Ours : puissant et résistant. Dauphin : bonds au-dessus de l'eau. T-Rex : détruit presque tous les obstacles.

## B. Liste d'espèces par île (telle que donnée)

### Île 1 : Savane africaine (9 espèces)
Buffle (africain, bison, d'eau), Zèbre (des plaines, de montagne), Éléphant (africain, mammouth), Autruche, Girafe (réticulée, masaï), Vautour (africain, fauve), Lion (africain, blanc, à crinière noire), Hyène (tachetée, rayée), Léopard.
Spéciaux : Lion doré, Éléphant géant, Zèbre arc-en-ciel, Buffle de feu, Girafe cosmique, Guépard fantôme.

### Île 2 : Jungle tropicale (11 espèces)
Gorille (occidental, des montagnes), Sanglier (sauvage, indien), Alligator (américain, Nil), Hippopotame (commun, pygmée), Rhinocéros (indien), Tigre (Bengale, blanc, Sibérie), Toucan (toco, à carène), Perroquet (ara rouge, ara bleu, cacatoès), Jaguar (classique, noir), Singe (capucin, macaque, orang-outan), Panthère noire.
Spéciaux : Gorille volcanique, Tigre de cristal, Jaguar fantôme, Alligator robotique, Toucan arc-en-ciel, Anaconda géant.

### Île 3 : Montagnes glacées (9 espèces)
Chèvre (des montagnes, bouquetin), Lama (classique, alpaga), Ours (brun, noir), Loup (gris, arctique), Yak (domestique, sauvage), Aigle (royal, pygargue), Élan (européen, orignal), Renard (roux, polaire), Lynx boréal.
Spéciaux : Ours polaire géant, Loup de glace, Aigle royal doré, Chèvre électrique, Renard fantôme, Yéti.

### Île 4 : Outback australien (6 espèces)
Mouton (mérinos, noir), Kangourou (roux, gris), Koala (classique, rare), Wombat commun, Émeu commun, Chameau (dromadaire, de Bactriane).
Spéciaux : Kangourou boxeur, Koala vampire, Wombat explosif, Chameau doré, Émeu cybernétique, Dingo fantôme.

### Île 5 : Terrains polaires (11 espèces)
Ours polaire, Pingouin empereur, Manchot royal, Phoque, Morse, Renard arctique, Loup arctique, Lièvre arctique, Renne, Bœuf musqué, Harfang des neiges.
Spéciaux : Morse préhistorique, Narval arc-en-ciel, Ours polaire de cristal, Pingouin astronaute, Orque fantôme.

### Île 6 : Monde jurassique (15 espèces)
Tyrannosaure Rex, Vélociraptor, Tricératops, Stégosaure, Brachiosaure, Diplodocus, Ankylosaure, Spinosaure, Parasaurolophus, Ptéranodon, Dimorphodon, Pachycéphalosaure, Carnotaurus, Allosaure, Mosasaure.
Spéciaux : T-Rex squelette, Vélociraptor électrique, Tricératops de cristal, Dragon préhistorique, T-Rex doré.

### Île 7 : Royaume fantastique (15 espèces)
Licorne, Pégase, Dragon, Griffon, Phénix, Hippogriffe, Cerf magique, Loup céleste, Renard enchanté, Serpent ailé, Tortue volante, Papillon géant, Lapin lunaire, Cheval céleste, Kirin.
Spéciaux : Phénix de feu, Dragon de glace, Licorne arc-en-ciel, Griffon royal, Pégase doré, Dragon cosmique.

### Île 8 : Océan mystérieux (18 espèces)
Requin blanc, Requin-marteau, Requin-baleine, Dauphin, Orque, Baleine bleue, Béluga, Tortue marine, Raie manta, Espadon, Poulpe, Calmar géant, Hippocampe, Poisson-clown, Méduse, Crabe géant, Crocodile marin, Narval.
Spéciaux : Requin mécanique, Baleine céleste, Poulpe fantôme, Tortue de cristal, Dragon des mers.

Total annoncé : 9 + 11 + 9 + 6 + 11 + 15 + 15 + 18 = 94 espèces de base, plus 46 spéciaux.

## C. Conflits à trancher (NE PAS implémenter avant réponse)

1. **Nombre d'espèces par île.** La règle V4 (validée par l'utilisateur) dit 5 à 7 espèces par île. Cette liste en donne 6 à 18. Lecture à confirmer : (a) la règle V4 est remplacée par cette liste ; (b) la liste est le catalogue total, et seules 5 à 7 espèces par île sont jouables dans la progression.
2. **Zoo.** La spec précédente dit « zoo en pause ». Cette liste dit « une place dans le zoo du joueur ». Garder la pause ?
3. **Enclos.** Une espèce = un enclos (règle précédente), mais les 2 améliorations au choix changent aussi les enclos. Confirmer le modèle.
4. **Variantes.** Règle précédente : 7 à 11 variantes par espèce (base + skins). Cette liste demande 10 types, avec des variantes non systématiques. Confirmer le nombre cible par espèce.
5. **Raretés.** Cette liste ajoute Mythique, Secret, Événement, Exclusif. La spec précédente avait Commun, Différent, Rare, Très rare, Épique, Légendaire, Boss. Confirmer la liste finale.
6. **« Causes ».** Lu comme « caisses ». Confirmer.
7. **Espèces de l'île 2.** La liste ci-dessus remplace le Perroquet + les 4 espèces déjà connues (Gorille, Crocodile, Tigre, Rhinocéros).

## D. Ordre proposé (après réponse aux conflits)
1. Trancher C1 et C2 (ils déterminent la taille de chaque île).
2. Implémenter A1 (choix entre 2 améliorations) et A2/A3 (missions et caisses) : logique pure + tests.
3. Modèles 3D : à faire par l'agent Blender selon MODELES.md, espèce par espèce, uniquement pour les espèces retenues en C1.
4. Capacités par espèce : une par espèce, après validation de l'utilisateur.
