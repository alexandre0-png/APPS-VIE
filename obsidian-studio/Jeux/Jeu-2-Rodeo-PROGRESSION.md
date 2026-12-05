# Rodéo Stampede : cahier de PROGRESSION (fourni par l'utilisateur, 2026-12-05)

Source : cahier de l'utilisateur. Les valeurs sont une configuration initiale modifiable.

## 1. Objectifs des 5 niveaux de l'île 1 (Savane)
- Niveau 1 : 3 explorations ; capturer 2 espèces différentes.
- Niveau 2 : découvrir 4 espèces différentes.
- Niveau 3 : 5 explorations ; capturer 5 espèces différentes.
- Niveau 4 : découvrir 8 espèces ; chevaucher 4 animaux différents pendant une exploration.
- Niveau 5 : découvrir 10 espèces ; réussir le défi du boss de la Savane.
Chaque niveau : barre de progression visible, objectifs précis, récompense à récupérer.

## 2. Validation
- Seules les EXPLORATIONS (courses) comptent pour les objectifs de progression.
- Les animaux capturés complètent le catalogue ; les nouvelles espèces débloquent les objectifs.
- Le zoo sert à gagner et dépenser des pièces. Les améliorations du zoo ne sont pas obligatoires pour finir un niveau.

## 3. Gains et économie
A. Explorations : pièces pendant la course ; bonus pour nouvelles espèces ; bonus de distance ; récompenses de missions.
B. Zoo : revenus automatiques grâce aux visiteurs ; revenus même hors ligne ; amélioration des enclos pour augmenter les revenus ; récupération des gains au retour.
Hors ligne : revenus automatiques, plafonnés à 4 heures, montant affiché à la reconnexion.

## 4. Animaux, raretés, capacités
Chaque animal : nom, île d'origine, rareté, capacité spéciale, valeur de capacité, vitesse, difficulté de capture, valeur économique pour le zoo.
Raretés indicatives : Commun 60 % ; Peu commun 25 % ; Rare 10 % ; Épique 4 % ; Légendaire 1 %.
Exemples savane : Zèbre (commun, vitesse élevée) ; Girafe (peu commun, saut amélioré) ; Éléphant (rare, résistance élevée) ; Lion (épique, accélération élevée).
Un catalogue COMPLET de toutes les espèces, avec valeurs numériques, dans UNE configuration modifiable. Aucune statistique dupliquée dans plusieurs scripts.

## 5. Îles et progression
Ordre : 1 Savane ; 2 Jungle ; 3 Montagne ; 4 Neige ; 5 Antique.
- Chaque île : 5 niveaux. Terminer les 5 niveaux débloque l'île suivante.
- Le boss apparaît au niveau 5 de chaque île.
- Les anciennes îles restent accessibles.
- Chaque île : ses propres animaux, espèces rares et légendaires, environnement, obstacles, défis.

## 6. Boss
Un boss final par île (niveau 5) : comportement spécifique ; plus difficile à capturer que les animaux classiques ; apparence unique ; défi particulier ; sa réussite débloque l'île suivante.

## 7. Conservation et mises en pause
CONSERVER : saut entre animaux ; lasso ; animaux qui se déplacent naturellement ; collisions ; capture ; changement d'animal ; sauvegarde ; progression et données.
METTRE EN PAUSE : zoo-bateau (logique de visites et zones payantes) ; cinq zones payantes ; système de visites ; revenus liés aux visiteurs ; améliorations économiques du zoo. Réintégration plus tard.
Note gestion : les MODÈLES du bateau, des enclos, du canon, des visiteurs et du décor restent (ils sont des assets, pas la logique).

## 8. Ordre de développement
1. Finaliser course et lasso. 2. Saut entre animaux. 3. Animaux et comportements. 4. Catalogue complet des espèces. 5. Cinq îles. 6. Cinq niveaux par île. 7. Boss. 8. Progression et sauvegarde. 9. Réintégration du zoo et économie. 10. Social et achats.

## 9. Consignes techniques
Style Roblox ; s'inspirer des mécaniques sans reproduire de ressources protégées ; scripts propres et réutilisables, sans doublon ; statistiques et objectifs centralisés ; sauvegarde automatique ; vérifier chaque script après chaque modification ; vérifier que les anciennes fonctionnalités marchent toujours ; architecture évolutive (îles, espèces, missions).


## V2 (2026-12-05) : difficulté relevée, île 1 ≈ 1 heure
Demande de l'utilisateur : plus de difficulté par niveau, et l'île 1 doit durer environ 1 heure au total.
Hypothèse de temps : une exploration ≈ 3 minutes. Environ 20 explorations pour l'île 1, réparties sur les 5 niveaux.
- Niveau 1 : 4 explorations ; capturer 3 espèces différentes.
- Niveau 2 : découvrir 6 espèces différentes.
- Niveau 3 : 6 explorations ; capturer 6 espèces différentes.
- Niveau 4 : découvrir 9 espèces ; chevaucher 5 animaux différents pendant une même exploration.
- Niveau 5 : découvrir 12 espèces ; réussir le défi du boss de la Savane.
Ces valeurs remplacent la V1 pour l'île 1. À réajuster après les premières mesures réelles de durée d'exploration (si une exploration dure 2 min ou 5 min, les quotas se recalculent).
