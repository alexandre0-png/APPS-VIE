# Produits Robux (session Boutique)

**Statut (2026-12-16) : les 5 produits sont EN VENTE** sur l'ordre explicite de l'utilisateur (« publie en live »), avec les ids réels de `Config/Products` (`onSale = true` ; le repasser à `false` coupe l'achat côté serveur). Le tableau ci-dessous décrit leur contenu ; l'expérience reste privée tant que sa visibilité n'est pas changée.

Principes : aucun pay-to-win (aucun produit ne touche vitesse, puissance ni résultat de course), aucun hasard payant, aucun prix barré ni fausse rareté, aucun palier de saison achetable. Les objets vendus sont cosmétiques (`Config/Items`, la rareté est visuelle).

| # | Produit | Type | Prix R$ | Contenu | Confirmation | Remplace dans le CDC |
|---|---|---|---|---|---|---|
| 1 | Station VIP | Passe | 299 | 5 objets cosmétiques VIP et 6 emplacements de tenues (au lieu de 3). **Annoncé uniquement ce qui est livré** : couleurs personnalisées (palette de 8 teintes, serveur prêt, sélecteur et rendu à venir) et salon VIP (Montagne, API `Boutique.hasVip`) seront réaffichés quand ils seront livrés | à confirmer (proposition) | VIP Station, VIP Premium, salon VIP, animations, slots équipement, personnalisation avancée (6 passes → 1) |
| 2 | Double progression | Passe | 299 | XP ×2 et pièces ×1,5 **uniquement en roam** (descente libre et exploration) ; jamais sur les classements, records, courses, slaloms, freestyle, batailles ni missions (test `tests/shop.luau`) ; bornés par `Economy.MaxMultiplier` et les plafonds journaliers | à confirmer | Double XP + pièces +50 % (2 → 1) |
| 3 | Season Pass premium | Produit dév. | 399 | Piste premium de la saison courante (récompenses visibles avant achat, paliers déjà atteints récupérables) | à confirmer | identique |
| 4 | Pack Départ | Produit dév. | 99 | **Cosmétiques seulement, aucune pièce** : veste, casque et masque « Pathfinder » (rareté rare, visuelle) | à confirmer | Starter |
| 5 | Pack Montagne | Produit dév. | 249 | **Cosmétiques seulement, aucune pièce** : skis, snowboard, sac, effet de glisse et badge « Massif » (rareté épique/rare, visuelle ; mêmes performances que les objets de départ) | à confirmer | Mountain |

Statut des prix : TOUS sont des propositions. Aucun n'est créé ni validé ; l'utilisateur confirme chaque produit avant toute création, la limite de 300 R$ est supprimée (instruction de l'utilisateur, 2026-12-16).

**Retirés (décision centrale 2026-12-14)** : tous les packs de pièces (1 000 / 5 000 / 12 000 / 30 000 / 75 000) et les pièces incluses dans les packs : les pièces ne servent qu'au cosmétique et au confort, et aucune vente de pièces n'est proposée pour l'instant. Retirés aussi : pack Ultimate (499 R$, redondant), abonnement Winter Club (à étudier plus tard). 5 produits au lieu de 20.

**Zéro pay-to-win** : aucun achat Robux ni en pièces ne donne de vitesse, d'adhérence, de stabilité ni d'avantage de course ou de bataille. `Prices.Tiers[*].power` a été supprimé ; le prix d'un équipement ne conditionne aucune performance. Le seul levier économique vendu est la passe « Double progression » (XP et pièces plus rapides en roam seulement, plafonnés par jour) ; si l'utilisateur la juge trop proche d'un avantage, elle est retirée.

**Honnêteté** : les packs de pièces ne donnent que des pièces ; les pièces n'achètent que des cosmétiques. Une saison sans date de fin (`endsAt = 0`) n'affiche aucun compte à rebours. Un produit déjà possédé (premium actif, pack cosmétique entièrement possédé sans pièces) n'ouvre pas la fenêtre d'achat.

**Procédure de création (par l'utilisateur, après confirmation)** : créer chaque passe/produit dans le Creator Hub, copier l'id dans `Config/Products`, passer `onSale = true` seulement sur ordre explicite, puis la phrase « publie en live » pour toute mise en vente publique.

## EN VENTE depuis le 2026-12-16 (univers 10785783231) — ordre « publie en live » de l'utilisateur
Tous créés par Open Cloud, icônes 512×512 téléversées (`assets/icones/`, script `assets/src/gen_icones_produits.py`), `isForSale = true` côté Roblox (vérifié par lecture de l'API) et `onSale = true` dans `Config/Products`.
| Produit | Type | id | Prix R$ |
|---|---|---|---|
| Station VIP | Passe | 2124996002 | 299 |
| Double progression | Passe | 2123943525 | 299 |
| Season Pass Premium | Produit développeur | 3746939835 | 399 |
| Pack Départ | Produit développeur | 3746939836 | 99 |
| Pack Montagne | Produit développeur | 3746939837 | 249 |
**Retrait de la vente** : `isForSale = false` côté Roblox (PATCH) et `onSale = false` dans `Config/Products`. **Visibilité** : l'expérience reste privée tant que l'utilisateur ne la rend pas publique dans le Creator Hub (l'API ne le fait pas) : tant qu'elle est privée, personne d'autre ne peut acheter. Le fichier de place n'a pas été republié par cette étape.
