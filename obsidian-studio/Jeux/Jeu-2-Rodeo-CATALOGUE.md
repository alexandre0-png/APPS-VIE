# Rodéo Stampede : catalogue des espèces (proposition de la gestion, 2026-12-05)

À valider par l'utilisateur. Les valeurs sont centralisées dans UNE configuration (AnimalConfig), jamais dupliquées ailleurs.
Champs : nom ; île ; rareté ; capacité ; valeur de capacité ; vitesse (studs/s) ; difficulté de capture (1 à 5) ; valeur économique du zoo (pièces/min) ; colère (secondes avant éjection).

## Île 1 : Savane
| Espèce | Rareté | Capacité | Valeur | Vitesse | Capture (1-5) | Zoo (pièces/min) | Colère (s) |
|---|---|---|---|---|---|---|---|
| Buffle africain | Commun | +pièces d'or pendant l'exploration | +3 % | 38 | 2 | 2 | 12 |
| Zèbre | Commun | vitesse latérale | +10 % | 48 | 2 | 2 | 9 |
| Girafe | Peu commun | saut amélioré | hauteur ×1,3 | 40 | 3 | 4 | 13 |
| Éléphant | Rare | résistance (casse les obstacles en bois) | 1 obstacle sur 2 | 30 | 4 | 8 | 16 |
| Lion | Épique | accélération au départ | +25 % pendant 4 s | 52 | 5 | 14 | 10 |

## Île 2 : Jungle (rappel, à compléter après validation de l'île 1)
| Espèce | Rareté | Capacité | Valeur | Vitesse | Capture | Zoo | Colère |
|---|---|---|---|---|---|---|---|
| Gorille | Commun | force (casse les obstacles) | 1 obstacle sur 2 | 38 | 2 | 3 | 14 |
| Crocodile | Commun | maîtrise de l'eau (traverse les rivières) | sans chute | 36 | 2 | 3 | 13 |
| Tigre | Rare | bond et sprint | +30 % pendant 3 s | 55 | 4 | 9 | 10 |
| Rhinocéros | Rare | charge (casse les obstacles) | 1 obstacle sur 2 | 42 | 4 | 9 | 15 |

## Raretés indicatives (répartition des apparitions)
Commun 60 % ; Peu commun 25 % ; Rare 10 % ; Épique 4 % ; Légendaire 1 %.

## Règles de cohérence
- Une espèce rare ou épique est plus difficile à capturer (capture 4 ou 5) et rapporte plus au zoo.
- Les espèces de la même île ont des capacités différentes.
- Les valeurs doivent être lues depuis AnimalConfig uniquement.

## RÈGLE V3 (décision de l'utilisateur, 2026-12-05) : espèces, skins et enclos
- Chaque espèce a une RARETÉ DE BASE « Commun ».
- Chaque espèce peut apparaître sous plusieurs SKINS (variantes visuelles et de rareté) : Différent, Rare, Très rare, Épique, Légendaire, Boss. Un skin Boss n'existe que pour le boss de l'île.
- Une île compte 7 à 11 espèces. Île 1 : 7 espèces (les 5 actuelles + 2 à ajouter).
- LES MÊMES ESPÈCES SONT DANS LE MÊME ENCLOS : un enclos = une espèce, qui regroupe tous ses skins.
- Hypothèse de la gestion à valider : 7 espèces par île et 6 skins + le commun par espèce. Le rôle exact de la capacité et des stats par skin reste à définir dans la liste de l'utilisateur.
- Les 2 espèces à ajouter à l'île 1 (proposition à valider) : Hippopotame (capacité : résistance dans l'eau) et Autruche (capacité : vitesse de course +15 %).

## RÈGLE V4 (décision de l'utilisateur, 2026-12-05) : nombre d'espèces, déblocage, changement d'île
- Chaque espèce a 7 à 11 skins différents (9 aujourd'hui, inchangé).
- Chaque île compte 5 à 7 espèces. Île 1 : 5 espèces (Buffle au départ, puis Zèbre, Girafe, Éléphant, Lion).
- À chaque passage de niveau, UNE nouvelle espèce de l'île est débloquée.
- Quand toutes les espèces de l'île sont débloquées ET que les conditions de l'île sont remplies, on passe à l'île suivante, avec ses nouvelles espèces. Les anciennes îles restent accessibles.
- Île 1 : Buffle (départ), niveau 1 → Zèbre, niveau 2 → Girafe, niveau 3 → Éléphant, niveau 4 → Lion, niveau 5 → boss de la Savane.
- Île 2 : 4 espèces aujourd'hui (Gorille, Crocodile, Tigre, Rhinocéros). Il en faut 5 à 7 : 1 à 3 espèces à ajouter (à proposer et valider).
- Conséquence : les quotas « découvrir N espèces » de la V2 dépassent le nombre d'espèces de l'île 1 (5). Ils sont remplacés par le déblocage d'une espèce par niveau. À valider par l'utilisateur si les quotas doivent être cumulés sur plusieurs îles.
