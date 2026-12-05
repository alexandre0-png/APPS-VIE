# Rodéo : décisions de conception du zoo évolutif (2026-12-05)

Le zoo est réactivé par l'utilisateur. Cette note liste les choix pris sans bloquer (aucune question posée). Tout choix peut être inversé en changeant les données de `ZooData.lua`.

## Lot 1 : habitats
- Les 75 espèces du catalogue V5 sont dans `ZooData.lua` (ids anglais ASCII, noms français). Le `Catalog.lua` n'est pas modifié : pour les 9 espèces qu'il contient, la classe d'habitat = sa rareté (vérifié par test).
- Classe d'habitat des 66 autres espèces (Commun à Légendaire) : choix de conception (grands prédateurs et créatures mythiques plus hauts). Ce n'est pas une rareté de catalogue.
- 10 groupes (Herbivore, BigCat, Predator, Flying, Aquatic, Reptile, Primate, Marsupial, Dinosaur, Fantasy). Le bonus de rareté d'un habitat ne s'applique qu'aux espèces Rare et plus du même groupe, +1 % à +5 % selon le niveau, plafonné à 15 % par groupe. C'est un multiplicateur de poids, jamais une garantie.
- Réponse à H1 (buffle) : le buffle est dans le catalogue savane validé, l'exemple de la spec s'applique tel quel.
- Revenu et coût = classe × multiplicateur d'île (1,0 à 6,0 pour le revenu, 1,0 à 12,0 pour le coût) × table par niveau 1 à 5.
- `Zoo.lua` (ancien zoo, 9 espèces, 3 niveaux, revenu passif) reste en place et testé. Le nouveau système le remplace pour la logique ; l'ancien état est migré à la lecture (voir lot sauvegarde).
