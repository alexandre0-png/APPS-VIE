# Rodéo / Wild Rush : missions et progression V6 (reçue le 2026-12-05)

Statut : spec de l'utilisateur, enregistrée telle quelle. Les choix par défaut sont marqués (DÉFAUT) : ils sont appliqués en attendant la validation. Les points marqués (QUESTION) sont à trancher.

## 1. Missions en partie
Objectifs réalisables pendant une exploration, renouvelables, qui NE débloquent PAS le niveau suivant.

Exemples : monter sur 3 animaux différents ; parcourir 1 000 m ; capturer 2 animaux ; survivre 60 s sans perdre sa monture ; 5 changements de monture ; collecter 150 pièces ; découvrir une nouvelle espèce ; chevaucher un animal rare ; survivre à un obstacle particulier ; atteindre une zone précise de l'île.

Récompenses : pièces, bonus, récompenses quotidiennes, objets cosmétiques, progression de collection, récompenses spéciales selon la difficulté.

Chaque mission : objectif précis, jauge de progression, récompense, statut (non commencée, en cours, terminée). Indépendante des étapes de progression.

## 2bis. Mise à jour (2026-12-05)
L'Anaconda est la 10e espèce de la jungle (réponse de l'utilisateur, option a). Toutes les mentions « les 9 espèces de l'île » de la table Jungle deviennent « les 10 espèces de l'île ». Le Guépard (île 1) reste en attente de décision.

## 2. Étapes de progression (déblocage des niveaux)
Objectifs permanents, obligatoires, qui fonctionnent comme ceux de Rodeo Stampede. Chaque île a 5 niveaux. Le passage au niveau suivant exige que TOUS les objectifs obligatoires du niveau actuel soient validés.

### Île 2 : Jungle (table donnée par l'utilisateur)

Niveau 1 → 2 :
- 5 explorations terminées ; 4 espèces découvertes ; 3 espèces capturées ; chevaucher 4 animaux différents dans une même exploration ; 750 pièces accumulées.

Niveau 2 → 3 :
- 10 explorations ; 6 espèces découvertes ; 5 espèces capturées ; chevaucher 5 animaux différents dans une même exploration ; 2 000 pièces ; 2 explorations de 1 000 m minimum.

Niveau 3 → 4 :
- 15 explorations ; les 10 espèces de l'île découvertes ; 7 espèces capturées ; chevaucher 6 animaux différents dans une même exploration ; 4 000 pièces ; 3 explorations de 1 500 m minimum ; survivre 45 s consécutives sans perdre sa monture.

Niveau 4 → 5 :
- 25 explorations ; les 10 espèces capturées ; 5 explorations avec au moins 7 changements de monture ; chevaucher 7 animaux différents dans une même exploration ; 7 500 pièces ; 5 explorations de 2 000 m minimum ; 3 explorations terminées sans seconde chance ; au moins 3 variantes découvertes.

Niveau 5 → île suivante :
- 40 explorations ; les 10 espèces découvertes ; les 10 espèces capturées ; une exploration avec les 10 espèces différentes dans une même partie ; 12 000 pièces ; 5 explorations de 3 000 m minimum ; 3 explorations avec au moins 10 changements de monture ; 5 variantes découvertes ; boss final de l'île battu.

### Île 1 : Savane
Non donnée. Le gabarit de l'île 2 sert de modèle, mais les valeurs ne sont pas connues. Seul « 4 espèces pour 1 → 2 » est confirmé par l'utilisateur (cohérent avec la table de l'île 2).

## 3. Différence entre les deux systèmes
- Missions en partie : pendant les explorations, renouvelables, récompensent, facultatives, progression rapide, réussissables en une partie.
- Étapes de progression : permanentes, fixes par niveau, débloquent les niveaux, obligatoires, progression longue, plusieurs parties.

## 4. Règles de fonctionnement
- Les missions ne remplacent jamais les étapes. Réussir une mission ne débloque aucun niveau.
- Les objectifs de progression sont sauvegardés même si le joueur quitte le jeu.
- Les objectifs cumulés restent acquis entre les explorations.
- Les objectifs qui demandent plusieurs animaux différents doivent être réalisés dans UNE exploration quand c'est précisé.
- Une variante ne compte jamais comme une nouvelle espèce.
- Les pièces accumulées pour la progression ne diminuent jamais quand on dépense.
- Une exploration abandonnée ne compte pas comme terminée.
- Chaque niveau affiche ses objectifs et leur progression.
- Le passage se déclenche uniquement quand tous les objectifs obligatoires sont validés.

### Défauts appliqués (DÉFAUT)
- « Pièces accumulées » = total gagné depuis le début, pas le solde.
- « Espèces découvertes », « capturées », « variantes » : comptés par île (le niveau courant est celui de l'île).
- « Chevaucher un animal » = monter sur un animal, capturé ou non, dans l'exploration. (QUESTION : faut-il que l'animal soit capturé ?)
- « Changement de monture » = passer d'un animal à un autre dans la même exploration.
- Une exploration « de N mètres » compte la distance parcourue dans cette exploration.

## 5. Questions ouvertes (QUESTION)
1. Île 1 : donner les 5 niveaux (le gabarit de l'île 2 suffit-il ?).
2. Boss : le boss apparaît à 7 variétés d'une espèce (règle précédente) ET doit être battu pour débloquer l'île. Confirmer que ce sont deux conditions distinctes.
3. « Seconde chance » : la mécanique existe-t-elle dans le jeu ? Sinon, la définir.
4. Missions quotidiennes, hebdomadaires et spéciales : contenu et récompenses non donnés. Le pool de missions en partie ci-dessus peut servir de base, mais il faut ta validation.
5. Montants de récompense des missions : non donnés.

## 6. Interface (à tester en Studio plus tard)
Deux rubriques :
- MISSIONS : quotidiennes, hebdomadaires, spéciales, en partie, récompenses à récupérer.
- PROGRESSION : niveau actuel, objectifs obligatoires, progression de chaque objectif, récompenses de niveau, prochain niveau, progression vers le boss final, déblocage de l'île suivante.

Le joueur doit toujours distinguer récompenses d'exploration et avancement général.

## 7. Impact sur le code existant
Le module de niveaux actuel ne compte que les espèces découvertes (seuil unique). Il doit passer à une liste d'objectifs par niveau, lue depuis une table de données. Le seuil 1→2 = 4 espèces est déjà cohérent avec la table de l'île 2.
