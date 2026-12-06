# Rodéo Stampede : progression savane (île 1) et monétisation Robux (reçu le 2026-12-05)

Statut : spec de l'utilisateur enregistrée telle quelle. RIEN n'est implémenté ni publié à partir de ce document tant que les points marqués « BLOQUANT » ne sont pas tranchés. Aucun produit Robux ne doit être créé ni publié sans ton accord explicite.

## PARTIE 1 : progression de la savane

### Règles générales (reprises de l'utilisateur)
- 5 niveaux par île. Objectifs permanents, cumulés entre les parties.
- Missions en partie : réalisées pendant UNE seule exploration.
- Variantes et skins ne comptent jamais comme espèces.
- Terminer les 5 niveaux débloque l'île suivante.
- Zoo indépendant de la progression des îles.
- Progression sauvegardée après déconnexion.

### Niveaux
- **Niveau 1 : Découverte.** 3 explorations ; 2 espèces différentes découvertes.
- **Niveau 2 : Exploration.** 4 espèces découvertes ; 5 explorations au total.
- **Niveau 3 : Aventurier.** 5 espèces découvertes ; 3 espèces capturées.
- **Niveau 4 : Expert.** Les 8 espèces de la savane découvertes ; 6 espèces capturées ; une exploration avec 4 animaux montés successivement.
- **Niveau 5 : Maître de la savane.** 10 explorations ; les 8 espèces capturées ; boss de la savane vaincu.

### Missions en partie (renouvelables, pièces + XP)
1. Survivant : survivre 60 s.
2. Cavalier : monter sur 5 animaux différents.
3. Explorateur : parcourir 1 000 m.
4. Collectionneur : découvrir 3 espèces pendant une partie.
5. Acrobate : 5 changements d'animaux sans mourir.
6. Chasseur de distance : parcourir 2 500 m.
7. Expert du lasso : capturer 5 animaux pendant une partie.
8. Sans peur : survivre 180 s.

### Boss : Lion ancestral
Apparaît après validation du niveau 5. Plusieurs phases, attaques spéciales, changement de comportement, maîtrise des changements de monture. Récompenses : animal exclusif, pièces, trophée. Sa défaite débloque définitivement la jungle.

### Points BLOQUANTS (progression savane)
- **B1. Catalogue de la savane.** La liste donnée (Girafe, Zèbre, Lion, Éléphant, Rhinocéros, Autruche, Gazelle, Hyène) n'est pas celle validée dans le catalogue V5 : V5 compte Buffle, Zèbre, Éléphant, Girafe, Lion, Autruche, Vautour, Léopard, Hyène, Guépard (10, Guépard gardé par décision). Écarts : Buffle, Vautour, Léopard, Guépard sont absents de la nouvelle liste ; Gazelle et Rhinocéros y figurent, alors que Rhinocéros est déjà dans la jungle et qu'une espèce ne peut appartenir qu'à une île. Quelle liste est définitive ?
- **B2. Seuil du niveau 1 → 2.** Cette spec demande 2 espèces découvertes en niveau 1 ; ta décision précédente pour l'île 1 était 4 (aussi cohérent avec la table de la jungle). Lequel garder ?
- **B3. Boss.** Cette spec fait apparaître le boss après le niveau 5. La règle précédente faisait apparaître le boss à 7 variétés d'une espèce. Les deux sont-elles cumulables, ou le boss de la savane suit-il désormais le niveau 5 ?
- **B4. XP.** Les missions et le pass parlent d'expérience, mais aucun système d'XP n'est défini pour Rodéo Stampede. À définir avant de l'implémenter (ou retirer XP des récompenses).
- **B5.** Le boss « Lion ancestral » est implémenté (3 phases, récompenses, jungle) : voir `Jeu-2-Rodeo-BOSS-LION.md`. L'animal exclusif existe dans le profil seulement (pas de modèle ni de monture jouable).

## PARTIE 2 : contenu payant (Robux)

Objectif : boutique complète d'avantages cosmétiques, sans pay-to-win. Tous les animaux et toutes les îles nécessaires à la progression restent gratuits.

### A. Game Pass permanents
| Nom | Prix | Contenu |
|---|---|---|
| VIP permanent | 399 R$ | badge VIP, zone VIP au zoo, tenues, effets, bonus modéré de pièces, animations exclusives |
| Double XP | 199 R$ | double XP en exploration |
| Double pièces du zoo | 249 R$ | double revenus éligibles du zoo |
| Emplacement de monture supplémentaire | 149 R$ | 1 emplacement de plus |
| Pack de personnalisation | 149 R$ | accessoires et cosmétiques |
| Bonus de récompenses quotidiennes | 99 R$ | bonus cosmétique et récompenses |

### B. Packs Robux
- Pack débutant (99 R$) : 2 500 pièces, tenue d'explorateur, effet de lasso exclusif.
- Pack explorateur (299 R$) : 10 000 pièces, 2 skins exclusifs, traînée, animation de capture.
- Pack zoo premium (499 R$) : décorations, enclos premium, effets, enseigne.

### C. Skins et animaux exclusifs
- Skin doré 99 R$ ; skin néon 149 R$ ; skin cristallin 199 R$ ; animal mythique exclusif 399 R$ ; pack de 3 skins 299 R$.
- Chaque skin : apparence propre, animations si besoin, effets de capture, sons, effets de déplacement.
- Les animaux premium ne sont jamais indispensables à la progression.

### D. Pass saisonnier (renouvelé environ tous les 30 jours)
- Gratuit : pièces, skins basiques, décorations, récompenses quotidiennes, objets de personnalisation.
- Premium 499 R$ : skins rares, animations, effets de lasso, décorations de zoo, titres, récompense finale.
- Paliers débloqués par l'XP gagnée en jouant (dépend de B4).

### E. Boutique quotidienne (renouvelée toutes les 24 h)
Skins d'animaux, effets de lasso, tenues, animations, décorations de zoo, objets saisonniers. Certains objets en pièces, d'autres en Robux.

### F. Autres achats
500 pièces 29 R$ ; 2 500 pièces 99 R$ ; 10 000 pièces 299 R$ ; 30 000 pièces 699 R$ ; personnalisation du personnage 79 R$ ; changement de nom du zoo 49 R$ ; pack d'animations 99 R$.

### Points BLOQUANTS (monétisation)
- **R1. Zoo en pause.** Plusieurs produits touchent au zoo : double pièces du zoo, zone VIP au zoo, pack zoo premium, décorations, enseigne, changement de nom du zoo. Ta règle précédente garde le zoo en pause. Ces produits attendent-ils la réactivation du zoo, ou sont-ils à retirer de la liste pour l'instant ?
- **R2. Double pièces du zoo et Bonus de pièces du VIP** : mêmes objections que R1 pour le zoo ; et le « bonus modéré de pièces » du VIP doit être défini en valeur.
- **R3. Publication.** Créer ou modifier un Game Pass ou un Developer Product rend le produit visible dans la boutique Roblox. Je ne crée rien en live. Je prépare les données en privé, et je n'applique les prix qu'après ton accord par produit. Confirme-le.
- **R4. Prix.** Les prix ci-dessus sont des indications. Les produits à plus de 300 R$ (VIP 399, animal mythique 399, pack zoo 499, pass premium 499, 30 000 pièces 699) demandent une confirmation explicite de ta part.
- **R5. Aléatoire payant.** Toute récompense aléatoire payante doit respecter les règles Roblox (pas de loot box payante non divulguée). À vérifier avant la publication.
- **R6. Interface boutique.** Aperçu 3D des animaux, catégories, historique des achats : design à faire par moi, sans valeurs de prix codées en dur.

## PARTIE 3 : interface boutique
Catégories : VIP, Game Pass, Packs, Animaux et skins, Pass saisonnier, Pièces, Objets cosmétiques. Affichage des prix en Robux, aperçu, description, bouton d'achat Roblox, confirmation et retour visuel, produits déjà possédés, rotation quotidienne.

## PARTIE 4 : règles techniques obligatoires
1. Game Pass pour les avantages permanents ; Developer Products pour les achats répétables (pièces).
2. Achats officiels Roblox uniquement.
3. Achats et récompenses enregistrés dans DataStore.
4. Vérification côté serveur ; ProcessReceipt pour les Developer Products.
5. Aucune double récompense ; restauration des avantages permanents après reconnexion.
6. Confirmation pour les achats importants.
7. Ne jamais donner un objet parce que le client affirme avoir payé.
8. Ne jamais bloquer la progression principale derrière un achat.

## PARTIE 5 : contenu à long terme
Sources de revenus : VIP, skins et animaux cosmétiques, pass saisonnier, packs de pièces, décorations, animations, personnalisation, événements. Nouveau contenu régulier. Les joueurs gratuits accèdent à tout le contenu principal.
