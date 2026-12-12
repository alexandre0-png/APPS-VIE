# Produits Robux — proposition (session Boutique)

**Statut : PROPOSITION. Rien n'est créé sur Roblox, rien n'est en vente** (`id = 0`, `onSale = false` dans `Config/Products`). Les ids sont à saisir après création par l'utilisateur. Tout prix > 300 R$ exige sa confirmation produit par produit.

Principes : aucun pay-to-win (aucun produit ne touche vitesse, puissance ni résultat de course), aucun hasard payant, aucun prix barré ni fausse rareté, aucun palier de saison achetable. Les objets vendus sont cosmétiques (`Config/Items`, la rareté est visuelle).

| # | Produit | Type | Prix R$ | Contenu | Confirmation | Remplace dans le CDC |
|---|---|---|---|---|---|---|
| 1 | Station VIP | Passe | 299 | 5 objets cosmétiques VIP, 6 emplacements de tenues (au lieu de 3), accès salon VIP, couleurs personnalisées | non (≤ 300) | VIP Station, VIP Premium, salon VIP, animations, slots équipement, personnalisation avancée (6 passes → 1) |
| 2 | Double progression | Passe | 299 | XP ×2 et pièces ×1,5 (bornés par `Economy.MaxMultiplier`, plafonds journaliers d'Economy inchangés) | non | Double XP + pièces +50 % (2 → 1) |
| 3 | Season Pass premium | Produit dév. | 399 | Piste premium de la saison courante (récompenses visibles avant achat, paliers déjà atteints récupérables) | **oui (> 300)** | identique |
| 4 | 5 000 pièces | Produit dév. | 79 | 5 000 pièces | non | pack 5 000 |
| 5 | 12 000 pièces | Produit dév. | 149 | 12 000 pièces | non | pack 12 000 |
| 6 | 30 000 pièces | Produit dév. | 299 | 30 000 pièces | non | pack 30 000 |
| 7 | Pack Départ | Produit dév. | 99 | 3 cosmétiques « Pathfinder » + 2 000 pièces | non | Starter |
| 8 | Pack Montagne | Produit dév. | 249 | 5 cosmétiques « Massif » + 8 000 pièces | non | Mountain |

**Retirés de la proposition** : pack 1 000 pièces (19 R$, trop petit), pack 75 000 pièces (599 R$, > 300, redondant), pack Ultimate (499 R$, recoupe VIP + Pack Montagne), abonnement Winter Club (à étudier plus tard, hors socle). 8 produits au lieu de 20.

**Honnêteté** : les packs de pièces ne donnent que des pièces ; les pièces n'achètent que des cosmétiques. Une saison sans date de fin (`endsAt = 0`) n'affiche aucun compte à rebours. Un produit déjà possédé (premium actif, pack cosmétique entièrement possédé sans pièces) n'ouvre pas la fenêtre d'achat.

**Procédure de création (par l'utilisateur, après confirmation)** : créer chaque passe/produit dans le Creator Hub, copier l'id dans `Config/Products`, passer `onSale = true` seulement sur ordre explicite, puis la phrase « publie en live » pour toute mise en vente publique.
