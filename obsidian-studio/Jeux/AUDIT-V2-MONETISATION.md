---
type: audit
jeu: jeu-2-rodeo
date: 2026-12-11
statut: lecture seule (aucun fichier source modifié, aucun appel Roblox)
---

# Audit V2 : monétisation (Rodéo Stampede)

Périmètre : `jeu-2-rodeo/src/` (ReplicatedStorage/WildRush, ServerScriptService, StarterPlayerScripts) et les notes `obsidian-studio/Jeux/`. Référence : cahier V2 §11 (« boutique secondaire ; jeu jouable sans Robux ; cosmétiques, apparences, décorations, packs de confort, premium identifié ; aucun animal indispensable payant ; rien qui déséquilibre les courses ») et la règle de l'utilisateur (aucun contenu aléatoire à l'achat, uniquement du déterministe visible).

**Avertissement de méthode.** Trois fichiers (`Revive.lua`, `WildRushServer.server.lua`, `WildRushClient.client.lua`) ont été modifiés à 13:09:32 UTC pendant l'audit. Le rapport décrit l'état **après** cette modification (limite de Revive à 3 par course). Les autres fichiers lus n'ont pas changé.

**Documents non fiables pour cet audit.**
- `obsidian-studio/Jeux/ACHATS_DEFINITIONS.md` décrit **Chipe-Œufs**, un autre jeu (en-tête « Chipe-Œufs : définitions de tous les achats »), avec des œufs à tirage aléatoire. Il n'a pas servi à l'inventaire. Il ne doit pas être utilisé comme référence pour Rodéo.
- `Jeu-2-Rodeo-PRODUITS-ROBUX.md` n'est pas à jour : il indique « non en vente » alors que le code a `ShopCatalog.ForSale = true`, il ne cite ni la Mule ni le Pack Premier Rodéo, et il liste 3 produits qui n'existent pas dans le code (voir inventaire).

---

## Synthèse (3 constats clés)

1. **Quatre Game Passes sur sept ne livrent rien et sont en vente dans le code** (MountSlot 149, DailyBonus 99, CustomPack 149, SeasonPremium 499 : 896 R$). VIP (399) ne livre que +5 % de pièces : ses autres avantages annoncés n'ont aucun code. Les quatre skins de boss (1 096 R$) sont octroyés mais aucun code ne lit leur apparence. Cela contredit la règle « tout élément doit avoir un fonctionnement réel » du cahier Animations/Zoo.
2. **Des achats d'avantage de course et de progression existent.** Le Revive (49 R$, 3 par course) fait continuer une course. Les pièces achetées montent les habitats, et les niveaux d'habitat donnent en course la fréquence d'apparition, les variantes rares et la portée du lasso (`ZooService.runPerks` → `PerkRuntime`). Le Pack Premier Rodéo donne 100 000 pièces pour 349 R$, soit 6,7 fois le meilleur taux des packs standard.
3. **Le Pack Premier Rodéo peut faire perdre de l'argent au joueur.** La boutique affiche « ACHETER » sans contrôler l'éligibilité. Un achat inéligible est accepté par `ProcessReceipt`, mais ne livre rien, sans remboursement. Aucun achat aléatoire n'a été trouvé. Les grants sont fixes, et aucun animal n'est vendu.

---

## Inventaire

Colonnes : clé, nom, id Roblox, prix en R$ (`PriceHint`), ce que l'achat donne **dans le code**, classe (COSMÉTIQUE / CONFORT / AVANTAGE DE JEU / AVANTAGE DE PROGRESSION / AVANTAGE ÉCONOMIE), statut.

### Game Passes (7)

| Clé | Nom | Id Roblox | R$ | Ce que l'achat donne (code réel) | Classe | Statut |
|---|---|---|---|---|---|---|
| VIP | VIP permanent | 2108156743 | 399 | +5 % de pièces de course (`Entitlements.CoinsMult`, `Progress.lua`). Badge, zone VIP, tenues, effets, animations : **aucun code** | Économie (mineur) + promesses non tenues | Partiel |
| DoubleXP | Double XP | 2111070690 | 199 | XP x2 en exploration (`Progress.lua`, `XPMult`) | Progression | Branché |
| DoubleZoo | Double pièces du zoo | 2108198771 | 249 | Encaissement du zoo x2 (`ZooService.lua`, `collectMultiplier`) | Économie (zoo) | Branché |
| MountSlot | Emplacement de monture supplémentaire | 2111012680 | 149 | `ExtraMounts = 1` calculé, **jamais lu** | Avantage de jeu si branché | Inerte |
| CustomPack | Pack de personnalisation | 2109445720 | 149 | Rien : aucun code d'apparence du personnage | Cosmétique (intention) | Inerte |
| DailyBonus | Bonus de récompenses quotidiennes | 2109943625 | 99 | `DailyMult = 1.10` calculé, **jamais lu** | Progression (intention) | Inerte |
| SeasonPremium | Pass saisonnier premium | 2110436759 | 499 | `Season = true` jamais lu ; `SeasonPass.lua` **jamais appelé** ; piste premium = 150 pièces par palier | Cosmétique + pièces (intention) | Inerte |

### Produits développeur (20 en code)

| Clé | Nom | Id Roblox | R$ | Ce que l'achat donne | Classe | Statut |
|---|---|---|---|---|---|---|
| CoinsStarter | Pack débutant | 3740428272 | 99 | 2 500 pièces (doublon de Coins2500 au même prix) | Progression | Branché |
| CoinsExplorer | Pack explorateur | 3740428274 | 299 | 10 000 pièces (doublon de Coins10000 au même prix) | Progression | Branché |
| Coins500 | 500 pièces | 3740428281 | 29 | 500 pièces | Progression | Branché |
| Coins2500 | 2 500 pièces | 3740428286 | 99 | 2 500 pièces | Progression | Branché |
| Coins10000 | 10 000 pièces | 3740428289 | 299 | 10 000 pièces | Progression | Branché |
| Coins30000 | 30 000 pièces | 3740428295 | 699 | 30 000 pièces | Progression | Branché |
| ZooPack | Pack zoo premium | 3740428277 | 499 | 7 objets de zoo (`ZooData.Products.zoo_pack`) | Cosmétique + revenus zoo (`Attract`) | Branché |
| Revive | Revive | 3740428299 | 49 | +1 crédit de revive, offre après défaite, **3 maximum par course** (version actuelle) | AVANTAGE DE JEU (course) | Branché, limité |
| SkinGold | Skin doré | 3740428317 | 99 | Teinte de monture (`Skins.lua`) | Cosmétique | Branché |
| SkinNeon | Skin néon | 3740428326 | 149 | Teinte de monture | Cosmétique | Branché |
| SkinCrystal | Skin cristallin | 3740428331 | 199 | Teinte de monture | Cosmétique | Branché |
| MythicAnimal | Teinte mythique | 3740428333 | 399 | Teinte toutes espèces. La spec disait « animal mythique exclusif », le code fait une teinte | Cosmétique | Branché (nom à aligner) |
| SkinPack3 | Pack de 3 skins | 3740428340 | 299 | Les 3 teintes ci-dessus | Cosmétique | Branché |
| BossClassique | Skin de boss classique | 3740428343 | 99 | Droit `boss_classique` | Cosmétique | **Octroyé, aucun effet visuel trouvé** |
| BossRare | Skin de boss rare | 3740428345 | 199 | Droit `boss_rare` | Cosmétique | **Idem** |
| BossEpique | Skin de boss épique | 3740428351 | 299 | Droit `boss_epique` | Cosmétique | **Idem** |
| BossLegendaire | Skin de boss légendaire | 3740428357 | 499 | Droit `boss_legendaire` | Cosmétique | **Idem** |
| ZooRename | Changement de nom du zoo | 3740428310 | 49 | 1 crédit de renommage | CONFORT | Branché |
| MissionMule | Mule de mission | 3741273028 | 799 | Mule permanente : missions sans délai de renouvellement, pièces de mission x2 (plafond 5 000 par réclamation, `MissionBoard.lua`) | Progression (économie) | Branché ; **absent de PRODUITS-ROBUX.md** |
| FirstRodeoPack | Pack Premier Rodéo | 3741273029 | 349 | 100 000 pièces + 7 jours de Mule ; une fois par joueur ; 7 jours après la première connexion | Progression (très fort) | Branché ; **éligibilité non contrôlée en boutique** ; absent de PRODUITS-ROBUX.md |

### Hors code

| Élément | Id / prix | Constat |
|---|---|---|
| Personnalisation du personnage | 3740428306 / 79 R$ | Existe sur Roblox (PRODUITS-ROBUX.md), **aucun code**. Orphelin |
| Pack d'animations | 3740428312 / 99 R$ | Existe sur Roblox, **aucun code**. Orphelin |
| Skin de boss mythique | 3740741896 / 399 R$ | Présent seulement dans `BossSkins.lua` (dont le code n'est pas appelé), absent de `Skins.lua` et de `ShopCatalog`. Orphelin |
| Décoration de zoo « Sol doré » (`deco_floor_gold`) | pas d'id / 0 (Robux) | Sans produit : affichée « pas encore disponible » |
| Décoration de zoo « Entrée dorée » (`deco_gate_gold`) | pas d'id / 0 (Robux) | Idem |

Bilan : le code compte 27 produits. Roblox en a 28 (25 communs avec le code, 3 orphelins). Les produits Mule et Premier Rodéo ne sont pas notés dans la fiche Robux.

### Écarts de prix sur les packs de pièces

| Produit | Pièces par R$ |
|---|---|
| Coins500 (29 R$) | 17,2 |
| Coins2500 (99 R$) | 25,3 |
| Coins10000 (299 R$) | 33,4 |
| Coins30000 (699 R$) | 42,9 |
| **Pack Premier Rodéo (349 R$)** | **286,5** (6,7 fois le meilleur taux standard, 16,7 fois le plus petit pack) |

---

## Éléments aléatoires ou à risque

| # | Élément | Nature du risque | Preuve (code) | Gravité |
|---|---|---|---|---|
| R1 | Achat aléatoire | **Aucun trouvé.** Tous les grants sont des tables fixes (`ShopCatalog.Products.Grant`, repris tel quel par `Purchases.decide`). Les tirages existent en course (variantes, apparitions) mais ne sont pas vendus | `Purchases.lua`, `Variants.pick` | OK |
| R2 | Chance indirecte via habitats | Les niveaux d'habitat, achetés en pièces, augmentent `RareMult` (max 2), `ExtraRareVariants` (1) et `SpawnMult` (max 3) : le tirage de variante rare change. Bornés, mais réels : pièces payées → probabilités en course | `Variants.lua` ~270-273, `HabitatPerks.LIMITS`, `ZooService.spawnWeights` | Moyen |
| R3 | Revive (49 R$) | Fait continuer une course après défaite. Avantage de course direct, contraire à « rien qui déséquilibre les courses ». Limite actuelle 3 par course (au lieu de illimitée à l'audit initial), soit 147 R$ au maximum par course. Pas d'offre après défaite contre le boss | `Revive.lua` l.5, `WildRushServer.server.lua` `offerRevive` | Élevé |
| R4 | Pièces → habitats → course | Un habitat de niveau 9 coûte 150 × Σ(facteurs 2 à 9) = **144 375 pièces** pour une espèce commune de l'île 1 (coût ×1,0) ; 900 × 962,5 = 866 250 pour une espèce épique. Chaque niveau donne des effets de course. Les pièces achetées accélèrent ce chemin | `Habitats.lua` (`BaseUpgrade`, `UpgradeFactor`), `ZooService.runPerks`, `PerkRuntime` | Élevé |
| R5 | Pack Premier Rodéo : 100 000 pièces | Vaut 69 % d'un habitat commun niveau 9 (île 1) et l'équivalent de 200 courses pleines (plafond 500 pièces par course, `Economy.lua`). Taux 6,7 fois celui du plus gros pack standard | `ShopCatalog.lua` `FirstRodeoPack.Grant.Coins` | Élevé |
| R6 | Pack Premier Rodéo inéligible | **Achat accepté sans livraison, sans remboursement.** `Purchases.decide` renvoie `Granted` sans `Grant` si `Eligible` est faux (`Ineligible = true`), et `apply` n'écrit que le reçu. La boutique (`WildRushClient.client.lua`, rendu de la catégorie « Packs », l. ~945-991) n'appelle jamais `Purchases.eligible`, contrairement au panneau Missions (`MissionsModel.lua` l. ~116) | `Purchases.lua`, `WildRushClient.client.lua` | **Critique** |
| R7 | Game Passes inertes | 4 passes sur 7 vendus sans effet, VIP partiel. Vente de promesses non tenues | voir inventaire | **Critique** |
| R8 | Skins de boss | Octroi fonctionnel, mais l'apparence n'est pas lue : `equippedSkin` ignore un skin sans `Color`, et le Highlight `BossSkin` est fixe (rouge) dans le serveur. Effet visuel à confirmer en Studio | `WildRushServer.server.lua` ~366-392, ~548, ~566, ~647 | Élevé |
| R9 | Mule (799 R$) | Économie des missions : pièces x2 sans délai. Avantage de progression, pas de course | `MissionBoard.lua` (`MULE_MULT`, `MAX_CLAIM_COINS`) | Moyen |
| R10 | Décorations de zoo et `Attract` | `Attract` alimente l'attractivité et la satisfaction, donc les visiteurs et les revenus du zoo. Les objets payants influencent donc l'économie, pas seulement l'esthétique | `Habitats.decorAttract`, `Satisfaction.lua` l. 46, `Visitors.lua` l. 44 | Moyen |
| R11 | Rotation quotidienne | **Déterministe** : graine = jour UTC (`ShopRotation.pick`, LCG), identique pour tous, renouvellement toutes les 24 h. **Affiche-t-elle tout à l'avance ? Non** : seulement les 3 offres du jour, mises en avant. Toute la liste reste visible, donc rien n'est caché. Limite : les « offres du jour » ne filtrent ni la possession ni l'éligibilité (le Pack Premier peut être proposé à un joueur inéligible) | `ShopRotation.lua`, client ~l. 934-941 | Faible |
| R12 | Animal indispensable payant | **Aucun.** Aucun animal n'est vendu. Le Lion ancestral s'obtient en battant le boss (`LionBoss.lua`, `ExclusiveAnimals`). Les skins de boss sont cosmétiques | `LionBoss.lua` | OK |
| R13 | Gemmes (monnaie) | Monnaie sans source d'achat ni dépense branchée : `Economy.spend` et `Economy.canAfford` ne sont appelés nulle part ; `skin_saddle_red` et `boost_revive` ne sont jamais achetés. Code mort. Source « purchase » déclarée mais jamais utilisée | `Economy.lua` | Faible |
| R14 | Ordre des achats | `ForSale` est un interrupteur global. Le code est en vente, mais la fiche Robux dit « non en vente » : statut réel à confirmer sur Roblox | `ShopCatalog.lua` l. ~258 | Élevé (à confirmer) |

---

## Catalogue cible déterministe proposé

Règle : chaque achat donne un objet précis, visible avant paiement, sans tirage. Fourchette : 49 (accessoire, titre, pose), 79-99 (effet, teinte simple), 149-199 (tenue, traînée, lot d'enclos), 249-299 (lot, pack), 399-499 (teinte mythique, pass, grand lot de zoo). Les prix existants sont conservés.

| Catégorie | Exemples (3 à 5) | R$ | État |
|---|---|---|---|
| **Skins de monture (teinte)** | Aurore (rose-violet) | 99 | Mécanisme existant, à ajouter |
| | Braise (orange) | 149 | Idem |
| | Nuit étoilée (bleu nuit) | 99 | Idem |
| | Doré / Néon / Cristallin / Mythique (existent) | 99 / 149 / 199 / 399 | Existe |
| **Skins de boss (Lion)** | Classique / rare / épique / légendaire (existent) + mythique (orphelin à brancher) | 99 / 199 / 299 / 499 / 399 | Existe, apparence à corriger |
| **Effets de lasso (joueur)** | Étincelles | 99 | À créer |
| | Arc-en-ciel | 149 | À créer |
| | Flammes | 199 | À créer |
| **Traînées de monture** | Poussière dorée | 99 | À créer |
| | Brume glacée | 149 | À créer |
| | Sillage d'éclairs | 199 | À créer |
| **Tenues de cavalier** | Tenue d'explorateur | 99 | À créer (prévue au Pack débutant de la spec) |
| | Tenue de safari doré | 149 | À créer |
| | Tenue de chef de troupe | 199 | À créer |
| | Tenue des neiges | 149 | À créer |
| **Accessoires** | Chapeau de ranger | 49 | À créer |
| | Foulard écarlate | 49 | À créer |
| | Lunettes d'aviateur | 79 | À créer |
| **Lots de style d'enclos** | Pack enclos tropical | 149 | Mécanisme existant (`ZooData.Products`), lots à créer |
| | Pack enclos hivernal | 149 | Idem |
| | Pack enclos luxe doré | 249 | Idem |
| | Pack enclos fantastique | 249 | Idem |
| | Pack zoo premium (existe) | 499 | Existe |
| **Décorations de zoo à l'unité (Robux)** | Sol doré | 49 | Existe en données, produit à créer (accord requis) |
| | Entrée dorée | 79 | Idem |
| **Titres** | Dompteur | 49 | À créer |
| | Cavalier d'or | 79 | À créer |
| | Roi de la savane (lié au Lion) | 99 | À créer |
| **Poses de victoire** | Pose de victoire (une) | 49 | À créer (animations à fournir) |
| | Pack de 2 poses (remplace le « Pack d'animations » orphelin) | 99 | Idem |
| **Packs de personnalisation** | Pack tenue + lasso + traînée (remplace CustomPack) | 199 | Réaffecter, à créer |
| **Confort** | Changement de nom du zoo (existe) | 49 | Existe |
| **Pass saisonnier premium** | Pistes premium : skins rares, effets de lasso, décors, titres, **sans pièces** | 499 | Existe mais inerte ; `SeasonPass.lua` à câbler |
| **VIP (recentré cosmétique)** | Badge VIP, tenue VIP, titre VIP ; **retirer** le +5 % de pièces | 399 | À réécrire (ou baisser le prix si le VIP reste cosmétique) |

**À retirer de la vente** : MountSlot (avantage de course), DailyBonus (sans effet et à double sens avec les missions), Pack de personnalisation actuel (inerte).

---

## Points techniques d'extension

### Possession, équipement, application (code actuel)

1. **Achat → possession.** `WildRushServer.server.lua` `ProcessReceipt` (~l. 2034) → `Purchases.process` → `Purchases.decide` (lit `product.Grant`) → `Purchases.apply` → `Skins.grant(data.Skins, Grant.Skins)` (idempotent, plafond `Skins.MAX_OWNED = 32`) → sauvegarde → `Progress.push`. L'annulation (`undo`) restaure `data.Skins`.
2. **Équipement.** Client `WildRushClient.client.lua` (~l. 1019-1030) → `EquipSkinRemote:FireServer(espèce, id | nil)` → `Progress.equipSkin` (`Progress.lua` ~l. 404-425) : contrôle de l'espèce (`Variants.Species`), délai de 0,3 s, `Skins.clean`, `Skins.cleanEquipped`, `Skins.equip` (`canEquip` : possession, espèce ou `"*"`, plafond `MAX_EQUIPPED = 16`).
3. **Application visuelle (monture).** `WildRushServer.server.lua` `equippedSkin` → `Skins.equippedFor` → `getMount` : le modèle est construit par `ModelFactory.buildAnimal(name, data, variant)`, puis un `Highlight` nommé `SkinTint` est ajouté (`FillColor = skin.Color`, transparence 0,55) et l'attribut `SkinId` est posé. Le cache est indexé par `variant.Id|skin.Id`. **Limite : teinte seulement** (pas de modèle, pas d'animation).
4. **Skins de boss.** Un skin de boss n'a pas de `Color` : `equippedSkin` renvoie `nil`. Le boss reçoit un `Highlight` `BossSkin` fixe (rouge, `FillTransparency = 0,6`) dans la construction du boss (~l. 548, 566, 647). Correctif : ajouter une table de couleurs par skin de boss, puis la lire à la construction du boss.
5. **Lasso.** `setLassoPose` (~l. 492) ne lève que le bras droit (R15). Aucun effet visuel de lasso n'existe. Un effet devra être attaché à l'outil ou à la corde, piloté par le skin équipé.
6. **Personnage.** Aucun code d'apparence du personnage (`HumanoidDescription`, `Accessory`, `ApplyDescription`) : tenues et accessoires sont à créer.
7. **Styles d'enclos.** `Habitats.styles` et `Habitats.setStyle` (`Habitats.lua` ~l. 276-320) : un style s'obtient en possédant une décoration de ce style. Le rendu 3D n'est pas dans `src/` (à vérifier dans Studio).
8. **Lots de zoo.** Une entrée `ZooData.Products[clé] = { Items = { id = n } }` + un produit `ShopCatalog` avec `Grant = { Zoo = clé }` suffit : `Purchases.processOnce` → `ZooService.grantPurchase` → `ZooShop.grantPurchase` (idempotent par reçu). **Manque** : `ShopCatalog.validate` ne vérifie pas que la clé `Zoo` existe.
9. **Boutique.** `ShopCatalog.ForSale` est global. Il faut un drapeau `Sale` par produit (vérifié côté client l. ~991 et côté serveur `offerRevive` ~l. 970 et `ZooService` ~l. 516).

### Extension recommandée

- **Skin de monture (teinte)** : données seules. Ajouter une entrée à `Skins.List` (avec `Color`), un produit à `ShopCatalog.Products` (avec `Grant.Skins`), une catégorie dans `CATEGORY`. Taille S.
- **Skin de boss** : ajouter `Color` ou une table de couleurs, la lire dans la construction du boss, unifier `BossSkins.lua` (ids différents : `classique` vs `boss_classique`, `BossSkins.lua` non appelé) avec `Skins.lua`. Taille S à M.
- **Lots de zoo** : `ZooData.Products` + produits `ShopCatalog`. Taille S à M.
- **Nouveau type « skin de joueur »** (tenues, effets de lasso, traînées, titres) : créer `PlayerSkins.lua` en miroir de `Skins.lua`, avec un champ `Kind` (`outfit`, `lassoFx`, `trail`, `title`) et un emplacement (`Slot`). Ne pas réutiliser `Skins.canEquip`, qui indexe par espèce. Ajouter les champs à la liste blanche de `Profile.lua` (~l. 30-53), à `SaveMerge.lua` (union, ~l. 149-152) et à `Progress.view` (~l. 177). Ajouter une remote d'équipement dédiée. Taille L.
- **Titres** : champ `Titles` dans `Profile`, affichage dans `Progress.view` et le HUD. Taille M.
- **Nettoyage** : supprimer `Economy.Prices`, `spend`, `canAfford`, la source de gemmes « purchase », et `BossSkins.lua` si unifié. Taille S.
- **Validation** : étendre `ShopCatalog.validate` (clé `Zoo` existante, drapeau `Sale`, cohérence `Kind`). Taille S.

---

## Backlog priorisé

Modèles : Haiku pour les tâches de données et documentation ; Sonnet pour la logique et l'intégration ; Opus pour les décisions d'équilibrage et l'architecture.

| # | Tâche | Taille | Fichiers | Modèle |
|---|---|---|---|---|
| 1 | Ajouter un drapeau `Sale` par produit. Retirer de la vente MountSlot, DailyBonus, CustomPack, SeasonPremium et VIP tant qu'ils ne livrent rien (décision Q1) | S | `ShopCatalog.lua`, `WildRushClient.client.lua` (~l. 945-991), `WildRushServer.server.lua` (`offerRevive`), `Services/ZooService.lua` (~l. 516) | Haiku |
| 2 | Contrôle d'éligibilité du Pack Premier Rodéo dans la boutique (`Purchases.eligible` au rendu et avant l'invite d'achat) | S | `WildRushClient.client.lua`, `Services/Progress.lua` (`packOffers`) | Sonnet |
| 3 | Appliquer l'apparence des skins de boss (ou retirer les 4 produits). Unifier `BossSkins.lua` et `Skins.lua` | M | `WildRushServer.server.lua` (~l. 366-392, 540-570, 647), `Skins.lua`, `BossSkins.lua` | Sonnet |
| 4 | Décider le sort du Revive (Q2), puis appliquer | S à M | `Revive.lua`, `WildRushServer.server.lua` (`offerRevive`, `endRun`), `WildRushClient.client.lua` (~l. 217-290) | Opus (décision), Sonnet (code) |
| 5 | Découpler les pièces payantes des effets de course (ou plafonner l'effet des niveaux d'habitat achetés) | L | `Services/ZooService.lua` (`runPerks`), `PerkRuntime.lua`, `HabitatPerks.lua`, `Habitats.lua` | Opus |
| 6 | Ramener le Pack Premier Rodéo à un volume aligné sur les autres packs (décision Q3) | S | `ShopCatalog.lua` (`FirstRodeoPack.Grant.Coins`) | Haiku |
| 7 | Mettre à jour `Jeu-2-Rodeo-PRODUITS-ROBUX.md` : statut réel, Mule, Premier Rodéo, 3 orphelins, lien vers le code | S | `obsidian-studio/Jeux/Jeu-2-Rodeo-PRODUITS-ROBUX.md` | Haiku |
| 8 | Archiver ou brancher les orphelins Roblox (Personnalisation 3740428306, Pack d'animations 3740428312, Skin de boss mythique 3740741896). Action manuelle sur Roblox, accord requis | S | Roblox (action utilisateur), `BossSkins.lua` | Haiku |
| 9 | Supprimer les doublons de packs de pièces (CoinsStarter = Coins2500, CoinsExplorer = Coins10000 au même prix) | S | `ShopCatalog.lua` | Haiku |
| 10 | Câbler `SeasonPass` (XP de saison, réclamations, interface) et retirer les 150 pièces par palier de la piste premium | L | `SeasonPass.lua`, `Services/Progress.lua`, `WildRushServer.server.lua`, `WildRushClient.client.lua` | Sonnet |
| 11 | Ajouter trois teintes de monture (Aurore, Braise, Nuit étoilée) | S | `Skins.lua`, `ShopCatalog.lua` (Products, `CATEGORY`) | Haiku |
| 12 | Lots d'enclos (4) et décorations de zoo à l'unité : entrées `ZooData.Products`, produits `ShopCatalog`, produits Roblox (accord requis) | M | `ZooData.lua`, `ShopCatalog.lua` | Sonnet |
| 13 | Système `PlayerSkins` (tenues, effets de lasso, traînées, titres) : module, persistance, équipement, application (personnage, `setLassoPose`, `getMount`) | L | `PlayerSkins.lua` (nouveau), `Profile.lua`, `SaveMerge.lua`, `Services/Progress.lua`, `WildRushServer.server.lua`, `WildRushClient.client.lua` | Opus (architecture), puis Sonnet |
| 14 | Titres (profil et zoo) | M | `Profile.lua`, `SaveMerge.lua`, `Services/Progress.lua`, `WildRushClient.client.lua` | Sonnet |
| 15 | Poses de victoire (animations, à fournir) | M à L | `WildRushServer.server.lua`, `WildRushClient.client.lua`, assets | Sonnet |
| 16 | Nettoyage de l'économie morte (`Economy.Prices`, `spend`, gemmes sans source d'achat) | S | `Economy.lua` | Haiku |
| 17 | Rotation : n'afficher que les offres en vente, éligibles et non possédées | S | `WildRushClient.client.lua` (~l. 934-941) | Haiku |
| 18 | Étendre `ShopCatalog.validate` (clés `Zoo`, drapeau `Sale`, cohérence `Kind`) | S | `ShopCatalog.lua` | Haiku |

---

## Questions à poser à l'utilisateur

1. **Statut de vente réel.** Le code a `ForSale = true` (commentaire « publie en live » du 2026-12-07), mais `Jeu-2-Rodeo-PRODUITS-ROBUX.md` indique « non en vente ». Quels produits sont réellement en vente sur Roblox aujourd'hui ? Si les passes inertes (MountSlot, DailyBonus, CustomPack, SeasonPremium, VIP) sont en vente, il faut les retirer en priorité (tâche 1).
2. **Avantages de course.** Acceptez-vous que le Revive (49 R$, 3 par course) et les pièces achetées (qui montent les habitats, donc fréquence, variantes rares et portée du lasso en course) soient des avantages de course ? Le cahier §11 l'interdit. Recommandation : supprimer le Revive ou le remplacer par un bonus cosmétique, et ne vendre que des pièces utilisables au zoo.
3. **Pack Premier Rodéo et Mule.** Le Pack Premier Rodéo (100 000 pièces pour 349 R$, taux 6,7 fois le meilleur) et la Mule (799 R$) sont-ils voulus tels quels ? Recommandation : ramener le pack à un volume aligné sur les autres packs, et retirer les pièces de la piste premium du pass saisonnier.

---

## Non vérifié (à faire hors audit)

- Apparence réelle des skins de boss, et rendu 3D des styles et décorations de zoo : à vérifier dans Studio.
- Statut de vente réel sur Roblox : aucun appel API (consigne de lecture seule).
- Tests unitaires du dossier `tests/` : non exécutés.
