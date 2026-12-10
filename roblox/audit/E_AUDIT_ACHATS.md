# E. Audit des achats Robux (lot 18 « monétisation transparente », 2026-12-10)

Décision de l'utilisateur (`D_DECISIONS_UTILISATEUR.md` §2) : plus AUCUN hasard payant. Tout achat en Robux doit avoir un contenu connu avant paiement
(principe du commerce sans incertitude, gharar). Les mécaniques gratuites (vol, éclosion des œufs gagnés en jouant, récompenses, événements, missions,
quotidien) restent aléatoires, avec les mêmes probabilités.

Sources lues : `Config.PRODUCTS` / `Config.PASSES` / `Config.SHOP` (ids, prix, drapeaux), `ShopData.ENTRIES`, `Shop.EFFECTS` et `Shop.grant`,
`ShopInfo` (fiches), `OffersData` / `Offers` (offres contextuelles), `SellersData` (vendeurs), `KioskData`, `SeasonData` (passe de combat),
`Calendar` (calendrier), `BattleRewards` (cartes de victoire), `Main.server.lua` (`actions.shopBuy`, `L16.grant`, `Lot7.grant`, `ProcessReceipt`,
`PromptGamePassPurchaseFinished`, `luckPoints`, `rollPet`, `hatch`, `Lot7.privStep`).

Légende du verdict :
- **OUI** : hasard payant direct (le contenu acheté est tiré au sort, ou l'achat modifie une probabilité).
- **INDIRECT** : l'achat lui-même est exact, mais il ouvre l'accès à un contenu tiré au sort (récompense, œuf d'une piste).
- **NON** : contenu exact et déterminé.

## 1. Produits développeur (Developer Products)

| Clé Config | id | Prix | Contenu réel (avant lot 18) | Effet | Hasard payant ? |
|---|---|---|---|---|---|
| EggR2 | 3736703563 | 15 | 1 œuf Peu commun, rareté fixe | espèce, taille, mutation tirées à l'éclosion | **OUI** |
| EggR3 | 3736703571 | 25 | 1 œuf Rare, rareté fixe | idem | **OUI** |
| EggR4 | 3736703588 | 49 | 1 œuf Épique, rareté fixe | idem | **OUI** |
| EggR5 | 3736703667 | 99 | 1 œuf Légendaire, rareté fixe | idem | **OUI** |
| ExclusiveEgg (« Œuf Mythique ») | 3734229320 | 249 | 1 œuf Mythique, rareté fixe | idem | **OUI** |
| EggR7 | 3736703695 | 799 | 1 œuf Ultra Rare, rareté fixe | idem | **OUI** |
| EggSecret | 3736452048 | 1 499 | 1 œuf Secret, rareté fixe | idem | **OUI** |
| EggExclusive | 3736452061 | 3 499 | 1 œuf Exclusif (fenêtre d'événement / saison) | idem, espèce parmi la fenêtre | **OUI** |
| EggDivine | 3736452072 | 6 999 | 1 œuf Divin, rareté fixe | idem | **OUI** |
| LuckPotionMini (« Potion express ») | 3736703579 | 29 | +25 points de chance d'amélioration, 5 min | change la probabilité d'amélioration d'un cran | **OUI** |
| LuckPotion (« Potion de chance ») | 3734229337 | 99 | +25 points de chance d'amélioration, 15 min | idem | **OUI** |
| DoubleLuck (« Double chance ») | 3736703673 | 149 | points de chance x2 (70 max), 30 min | idem | **OUI** |
| ServerLuck (« Pluie de chance pour tous ») | 3736121217 | 129 | +5 points de chance pour tout le serveur, 10 min | idem, pour tous | **OUI** |
| GoldenBelt (« Tapis doré ») | 3736121227 | 99 | 10 min : tapis du marché toutes les 4 s au lieu de 5 ET table de raretés « dorée » | la table dorée change les probabilités des raretés du tapis | **OUI** (la partie « table dorée ») |
| InstantHatch | 3734229329 | 49 | fait éclore tout de suite les œufs en incubation | gain de temps ; ce qui sort dépend de l'œuf déjà possédé (gratuit : tiré ; acheté : garanti après lot 18) | NON (n'achète aucun contenu) |
| Revive | 3734229323 | 49 | relance au Château ; si l'offre a expiré : une Potion de chance à la place | le repli donne une potion de chance (probabilité) | **OUI** (repli seulement) |
| RemoteSteal | 3736121232 | 79 | 1 jeton de corbeau | tentative de vol d'un œuf CHOISI par le joueur (cible affichée) ; la victime peut chasser le corbeau ; jeton rendu en cas d'échec | NON (aucun tirage : l'issue dépend de la réaction d'un autre joueur ; échec = jeton rendu) ; texte « chance » à retirer |
| RemoteStealPack | 3736121238 | 199 | 3 jetons de corbeau | idem | NON (idem) |
| CalendarCatchup | 3736695392 | 29 | 1 jeton de rattrapage d'un jour manqué | la récompense du jour choisi est affichée ; les jours « tirage » (`r.draw`) tirent une rareté d'œuf | **INDIRECT** (jours à tirage ; œufs) |
| StreakRestore | 3736703610 | 29 | sauve la série en danger | la récompense de série du jour est exacte (pièces / œuf de rareté fixe) | **INDIRECT** (l'œuf de série éclot au hasard) |
| CoinPack | 3734229339 | 99 | 20 min de revenus (au moins 5 000 pièces) | pièces | NON (formule exacte affichée) |
| CoinPackS | 3736703557 | 19 | 5 min de revenus (au moins 1 000) | pièces | NON |
| ArenaTickets | 3736703606 | 19 | 5 combats de tour récompensés en plus (jour UTC) | une victoire propose 3 cartes tirées par le jeu, le joueur en choisit une | **INDIRECT** (cartes tirées après une victoire, comme les combats gratuits) |
| SeasonPremium | 3736703683 | 399 | piste premium de la saison | œufs de raretés fixes (Rare à Mythique), cosmétiques, espèce Exclusif fixe au palier 30 | **INDIRECT** (espèces des œufs de la piste premium) |
| SeasonPremiumPlus | 3736703689 | 799 | premium + 10 paliers | idem | **INDIRECT** |
| SeasonUpgradePlus | 3736704000 | 400 | 10 paliers (premium déjà possédé) | idem | **INDIRECT** |
| StarterPack | 3734229313 | 99 | 20 000 pièces, 3 œufs Rares, 1 Potion de chance (une fois) | œufs tirés à l'éclosion + potion de chance | **OUI** |
| BundleLegend (« Pack Légende ») | 3736703706 | 999 | 1 œuf Ultra Rare, 3 œufs Légendaires, 60 min de Double chance | œufs tirés + probabilité | **OUI** |
| BundleRoyal (« Coffre royal ») | 3736703714 | 1 499 | 2 œufs Ultra Rares, 3 œufs Mythiques, passe premium | œufs tirés | **OUI** |
| BundleRoyalNoPass | 3736704205 | 1 100 | 2 œufs Ultra Rares, 3 œufs Mythiques | œufs tirés | **OUI** |
| EmoteVictory1..6 | 3736703619, 3736703629, 3736703634, 3736703641, 3736703649, 3736703657 | 39 chacune | une pose de victoire précise (🎉 ✌️ 💃 🏆 ⭐ 🔥) | cosmétique | NON |

## 2. Game Passes

| Clé Config | id | Prix | Contenu réel | Hasard payant ? |
|---|---|---|---|---|
| Lucky (« Chance +10 % ») | 2093447290 | 149 | +10 points de chance d'amélioration, à vie | **OUI** |
| Lucky2 (« Chance +10 % II ») | 2102045961 | 349 | +10 points de chance en plus, à vie | **OUI** |
| PrivateBelt (« Tapis privé ») | 2098265697 | 299 | un œuf gratuit toutes les 3 min ; rareté tirée avec la table du tapis | **OUI** (contenu des œufs livrés par un passe payant) |
| Fast | 2097173053 | 149 | éclosion 25 % plus rapide | NON |
| Speed | 2092253306 | 149 | vitesse +20 % | NON |
| Coins2x | 2093291260 | 199 | revenus x2 | NON |
| VipBase | 2094209172 | 399 | boucliers x2, bonus quotidien x2 | NON |
| ExtraSlots | 2098181699 | 249 | +4 emplacements | NON |
| EggBagPlus | 2099454839 | 149 | sac d'œufs 20 places | NON |
| Collector | 2099556764 | 249 | 4 pets suiveurs, indices de silhouette | NON |

## 3. Achats indirects et points d'entrée

| Point d'entrée | Ce qu'il vend | Verdict |
|---|---|---|
| Offres contextuelles (`OffersData.LIST`) | ExtraSlots, **DoubleLuck** (« firstLegend »), StreakRestore, ArenaTickets, **StarterPack** ; offre d'œuf adaptée (EggR2..EggR4, « espèce et taille tirées au sort ») | **OUI** pour DoubleLuck, StarterPack et l'offre d'œuf |
| Vendeurs du hub (`SellersData`, 8 vendeurs) | les mêmes clés que les onglets de la boutique (vendeur « Chance & boosts » : LuckPotionMini, LuckPotion, GoldenBelt, ServerLuck, DoubleLuck, Lucky, Lucky2, PrivateBelt...) | **OUI** (mêmes produits) |
| Kiosque (`KioskData`) | ouvre les fiches de la boutique | même verdict que la fiche |
| Boutique d'œufs du hub (`HubShop`) | ouvre l'onglet Œufs | même verdict que les œufs |
| Calendrier (`CalendarCatchup`) | jeton de rattrapage | **INDIRECT** (voir §1) |
| Saison (`SeasonPremium*`, BundleRoyal) | piste premium | **INDIRECT** (œufs de la piste) |
| Événements serveur (`ServerLuck`, `GoldenBelt`) | bonus de chance / table dorée pour tous | **OUI** |
| `Config.UPGRADE` | règle d'amélioration d'un cran à l'éclosion : `pass = 10` (points du passe Chance) | **OUI** côté achat (le passe ajoute des points) ; les points GRATUITS (Trèfle, événement « Pluie de chance », week-end chanceux, carte « Chance +10 ») restent |

## 4. Conclusion de l'audit et plan (lot 18)

1. **Œufs payants (9 produits)** : deviennent des PALIERS DE PRIX (même id, même prix). Système A (créature précise choisie dans la liste de la rareté)
   et système B (trois créatures du jour au choix, rotation déterministe par date UTC). Sélection validée et stockée par le serveur AVANT l'invite,
   livraison EXACTE de l'espèce choisie (taille Normale, sans mutation), un crédit par reçu.
2. **Chances payantes** : LuckPotionMini, LuckPotion, DoubleLuck, ServerLuck, Lucky, Lucky2, GoldenBelt (table dorée), repli de Revive -> avantages FIXES
   (pièces, temps d'éclosion, vitesse du tapis), sans toucher une probabilité. Les propriétaires des passes gardent leur passe avec le nouvel avantage.
3. **Packs** : StarterPack, BundleLegend, BundleRoyal, BundleRoyalNoPass -> créatures PRÉCISES + avantages fixes.
4. **Tapis privé** : œuf de rareté fixe dont la créature est annoncée (créature du jour), plus de tirage de rareté.
5. **Indirects** :
   - passe de combat premium : les œufs de la piste premium livrent une créature PRÉCISE (affichée sur le palier) ;
   - rattrapage du calendrier : un jour « tirage » rattrapé avec le jeton payant donne la rareté fixe la plus basse de la table de tirage, affichée ;
   - ArenaTickets, StreakRestore, InstantHatch, RemoteSteal : l'achat est exact (combats, série, temps, jeton) ; ce qui suit relève du jeu gratuit
     (cartes de victoire au choix, œuf de série, contenu d'œufs déjà possédés, réaction de la victime). Écart documenté, décision à confirmer par
     l'utilisateur (voir §6).

## 5. Ce qui manque dans le jeu pour des packs « cosmétiques »

Le jeu n'a pas encore de skins de pets, de décorations de base achetables ni d'effets d'éclosion personnalisables. Cosmétiques existants : poses de
victoire (EmoteVictory1..6), cosmétiques de saison (bannière, traînée, titre, auras « Saison N », gagnés sur la piste), titres du calendrier. Les packs du
lot 18 contiennent donc des créatures précises, des pièces fixes et des boosts fixes ; à créer plus tard (demandes à la gestion) : skins de pets,
décorations de base, effets d'éclosion, cadres de bestiaire.

## 6. Écarts et décisions de la gestion (lot 18)

- **ArenaTickets** : le ticket vend 5 combats (exact). Après une victoire, le jeu propose 3 cartes tirées au sort, comme pour les combats gratuits. Gardé
  tel quel : la récompense est GAGNÉE par une victoire, le joueur choisit sa carte ; à revoir si l'utilisateur veut aussi des cartes fixes pour ces
  combats.
- **RemoteSteal / RemoteStealPack** : aucun tirage (cible choisie, issue dépendant de la réaction de la victime, jeton rendu si échec). Texte de fiche
  réécrit sans « chance ».
- **StreakRestore** : la récompense de série est exacte (pièces, œuf de rareté fixe) ; l'œuf éclot comme un œuf gagné (gratuit). Gardé.
- **InstantHatch** : n'achète que du temps. Gardé.
- **Packs (étape 4)** : contenu exact. Pack de départ = 🐱 Chat, 🐶 Chien, 🦊 Renard (Rares) + 20 000 pièces + 15 min de Double pièces ;
  Pack Légende = 🐉 Wyrm astral (Ultra Rare) + 🦁 Lion, 🐯 Tigre, 🦄 Licorne (Légendaires) + 60 min de Double pièces ; Coffre royal (avec ou sans
  passe) = 👽 Alien, 🦑 Calmar stellaire (Ultra Rares) + 🐲 Dragon, 🦖 T-Rex, 🐙 Kraken (Mythiques) (+ passe premium). Taille Normale, sans
  mutation, niveau 1. Aucun cosmétique ajouté aux packs : voir §5 (rien d'achetable n'existe encore).
- **Piste premium du passe de combat** (achat indirect) : chaque œuf de la piste premium contient une créature précise, calculée sans hasard
  (saison, palier) et affichée sur le palier avant l'achat. La piste gratuite est inchangée (œufs gagnés).
- **Catégories de la boutique** : « Créatures garanties », « Confort & boosts », « Pièces », « Base & personnalisation », « Combat & vol »,
  « Passe de combat », « Packs », « Apparences » (clés internes inchangées : aucune sauvegarde touchée). Les passes restent rangés par usage.
