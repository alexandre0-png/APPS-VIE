# Rodéo / Wild Rush : catalogue V5 (règles définitives de l'utilisateur, 2026-12-05)

Statut : PROPOSITION À VALIDER. Aucun code d'animal ne démarre tant que ce catalogue et la structure des variantes ne sont pas validés par l'utilisateur (règle 9).

Règles appliquées : 7 à 10 espèces de base par île ; une espèce = un animal différent (modèle, silhouette, animations, stats, capacité, entrée Pokédex) ; une variante = même espèce, apparence seule ; 7 à 11 variantes par espèce (objectif 9) ; raretés finales Commun, Différent, Rare, Très rare, Épique, Légendaire, Mythique ; Boss, Secret, Événement, Exclusif = statuts d'obtention, pas des raretés ; zoo en pause ; une espèce = un enclos.

## 1. Catalogue des espèces de base (8 îles, 74 espèces)

Les animaux listés au-delà de 10 par île sont en « réserve » (hors catalogue, réutilisables plus tard).

### Île 1 : Savane africaine (9)
1. Buffle
2. Zèbre
3. Éléphant
4. Girafe
5. Lion
6. Autruche
7. Vautour
8. Léopard
9. Hyène

Note : Buffle, Zèbre, Éléphant, Girafe, Lion sont les espèces de base déjà prévues. Le reste est à créer.

### Île 2 : Jungle tropicale (9)
1. Gorille
2. Sanglier
3. Alligator
4. Hippopotame
5. Rhinocéros
6. Tigre
7. Toucan
8. Perroquet
9. Jaguar

Réserve : Singe, Panthère (noire, à réintégrer si l'utilisateur les veut).

### Île 3 : Montagnes glacées (9)
1. Chèvre
2. Lama
3. Ours
4. Loup
5. Yak
6. Aigle
7. Élan
8. Renard
9. Lynx

### Île 4 : Outback australien (7)
1. Mouton
2. Kangourou
3. Koala
4. Wombat
5. Émeu
6. Chameau
7. Dingo (proposé, voir question Q4)

### Île 5 : Terrains polaires (10)
1. Ours polaire
2. Pingouin empereur
3. Manchot royal
4. Phoque
5. Morse
6. Renard arctique
7. Loup arctique
8. Renne
9. Bœuf musqué
10. Harfang des neiges

Réserve : Lièvre arctique.

### Île 6 : Monde jurassique (10)
1. Tyrannosaure Rex
2. Vélociraptor
3. Tricératops
4. Stégosaure
5. Brachiosaure
6. Diplodocus
7. Ankylosaure
8. Spinosaure
9. Parasaurolophus
10. Ptéranodon

Réserve : Dimorphodon, Pachycéphalosaure, Carnotaurus, Allosaure, Mosasaure.

### Île 7 : Royaume fantastique (10)
1. Licorne
2. Pégase
3. Dragon
4. Griffon
5. Phénix
6. Hippogriffe
7. Cerf magique
8. Loup céleste
9. Renard enchanté
10. Serpent ailé

Réserve : Tortue volante, Papillon géant, Lapin lunaire, Cheval céleste, Kirin.

### Île 8 : Océan mystérieux (10)
1. Requin blanc
2. Requin-marteau
3. Dauphin
4. Orque
5. Baleine bleue
6. Tortue marine
7. Raie manta
8. Poulpe
9. Calmar géant
10. Crabe géant

Réserve : Requin-baleine, Béluga, Espadon, Hippocampe, Poisson-clown, Méduse, Crocodile marin, Narval.

**Total : 9 + 9 + 9 + 7 + 10 + 10 + 10 + 10 = 74 espèces** (dans la fourchette 56 à 80).

## 2. Questions à trancher (bloquantes pour la validation)

- **Q1. Espèces présentes sur plusieurs îles.** Ours (île 3 et 5), Loup (3, 5, 7), Renard (3, 5, 7), Dragon (7 et les spéciaux 6 et 8), Orque (8 et spécial). Règle « catalogue propre à chaque île » : ce sont des espèces distinctes (Loup arctique ≠ Loup gris), donc 74 espèces comptées. Ma recommandation : les traiter comme des espèces distinctes, parce que chaque île a son catalogue. Alternative : même espèce, variante par île, ce qui réduit le total.
- **Q2. Crocodile ou Alligator.** Le code actuel a « Crocodile » (et « Crocodile marin » en réserve). Ta liste met le crocodile du Nil comme variante de l'alligator. Ma recommandation : Alligator comme espèce, Crocodile renommé en variante.
- **Q3. Spéciaux qui nomment un animal absent des listes de base** : Guépard fantôme, Anaconda géant, Dingo fantôme, Yéti. Ils ne sont pas des espèces automatiquement (règle « spéciaux »). Ma recommandation : Dingo = espèce île 4 (voir Q4) ; Guépard, Anaconda, Yéti = non retenus tant que tu ne les ajoutes pas.
- **Q4. Île 4 à 6 espèces.** Il en faut au minimum 7. Je propose Dingo (7e espèce). Pour 8 (objectif recommandé), il faut une 8e espèce de ton choix.
- **Q5. Île 2.** Je garde les 9 espèces que tu as listées comme « à conserver ». Singe et Panthère sont en réserve. Confirme.

## 3. Structure de données (règle 8)

**NIVEAU 1 : Espèce**
- `id` (unique), `nom`, `ile`, `modele_base` (référence d'asset), `animations`, `stats` (vitesse, accélération, endurance, agilité, force, difficulté de capture, temps avant incontrôlable, distance de saut, résistance aux obstacles), `capacite`, `rarete_base`.

**NIVEAU 2 : Variante (skin)**
- `id`, `espece_id`, `nom_skin`, `texture`, `couleurs`, `effets_visuels`, `accessoires`, `conditions_obtention`, `rarete` (parmi les 7 raretés), `statut` (Normal, Boss, Secret, Événement, Exclusif, ou aucun).
- Une variante ne modifie jamais l'identité de l'espèce : elle est toujours comptée sous son `espece_id`.

**NIVEAU 3 : Collection du joueur**
- `especes_decouvertes` (ensemble d'`espece_id`), `variantes_obtenues` (ensemble d'`id` de variante), `variantes_equipees`, `animaux_debloques`, `progression` (dérivée).
- Règle de comptage : obtenir un lion doré ajoute la variante `lion_doré` à la collection et n'augmente PAS le nombre d'espèces découvertes.

## 4. Ordre de la suite

1. Validation du catalogue (ce document) et réponses Q1 à Q5 par l'utilisateur.
2. Caractéristiques par espèce (74 lignes), après validation.
3. Système de variantes (structure ci-dessus), tests Lune.
4. Système de rareté, puis Pokédex, capture, collection.
5. Enclos : données seulement (zoo en pause).
6. Tests complets avant d'ajouter une espèce.
