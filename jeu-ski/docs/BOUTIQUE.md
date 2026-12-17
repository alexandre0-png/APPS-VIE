# Boutique, inventaire, achats — notes de conception (session Boutique)

## Aperçu 3D sur le personnage (spécification du contrôleur client, non implémenté)
`ShopPreviewController` (StarterPlayerScripts), réglages dans `Config/Shop.Preview`. Purement client, aucune écriture, aucun achat.
- Entrée : liste d'`itemId` à essayer (≤ `maxPreviewItems`) ; refuse tout id absent de `Config/Items`.
- Sur un clone du personnage local placé dans un `ViewportFrame` (ou une zone de la boutique) : appliquer l'équipement actuel (`equipped` du snapshot) puis remplacer par les objets essayés, par emplacement (`Items.slotOfKey`). Compatibilité : n'afficher un objet de ski que dans le profil ski, planche dans le profil snowboard (même règle que `InventoryService.loadout`).
- Caméra : orbite autour du clone, rotation automatique `turntableDegPerSecond`, glisser pour tourner, molette/pincement dans `zoomRange`, distance/hauteur/FOV de `Config/Shop`.
- Fin d'aperçu : destruction du clone et des connexions (pas de fuite) ; boutons Acheter (`ShopBuyItem`) / Équiper (`EquipItem`) appelant le serveur.
- Les modèles 3D des objets sont à fournir (Blender) : tant qu'ils manquent, l'aperçu affiche un repère de couleur par rareté.

## Données (PlayerData, aucune nouvelle sauvegarde)
`inventory[itemId]=true`, `equipped[clé]=itemId`, `receipts[purchaseId]={state,kind,key,robux,at}`, `progression.outfits["1".."N"]`, `progression.season={id,points,premium,claimedFree,claimedPremium,day,dayPoints}`. Aucune section ajoutée au Schema ; `progression.outfits` et `progression.season` sont des sous-clés réservées à la Boutique dans la section partagée `progression` (à signaler à Économie/Progression).

## Checklist Studio (non exécutée : aucun accès Studio)
1. Lancer avec DataStore actif : profil chargé, objets de départ possédés et équipés, aucun avertissement `[Main] ÉCHEC init Boutique`.
2. `ShopBuyItem("ski_allmountain")` avec 0 pièce : refus `insufficient_funds` ; avec pièces (`Economy.grant admin_test`) : débit 900, objet possédé, `InventoryChanged` reçu ; 2e achat : `already_owned`.
3. Équiper un objet non possédé, un objet de ski sur `bindings_board`, un emote sur `emote5` : tous refusés. Quitter/rejoindre : équipement conservé.
4. Tenues : enregistrer 1, changer, appliquer 1 ; l'index 4 est refusé sans VIP.
5. Season : `Boutique.Season.onActivity(player,"race")` répété jusqu'au plafond journalier (300) ; `SeasonClaim` free palier 1 : +100 pièces une seule fois ; premium refusé.
6. Achats Robux (sur une place PRIVÉE de test, produits de test créés par l'utilisateur, ids saisis localement) : achat réussi, achat annulé, quitter pendant la fenêtre puis rejoindre (ProcessReceipt rappelé : pas de 2e versement), couper le DataStore pendant l'achat (NotProcessedYet puis reprise), même produit acheté deux fois (deux versements), passe : acheté puis rejoindre.
7. `PromptPurchase` avec un produit `onSale=false` : refus + notification, aucune fenêtre.

## Décisions centrales du 2026-12-14 (appliquées)
1. `Prices.Tiers[*].power` supprimé (Prices, tests/economy.test, docs/ECONOMIE.md) ; un test vérifie qu'aucun palier ne porte de puissance. Aucun achat ne donne de vitesse, adhérence, stabilité ni avantage de course/bataille.
2. Packs de pièces retirés : `Products.DevProducts = {}`, plus de pièces dans les packs cosmétiques. Le chemin de versement de pièces de `DeveloperProductService` a été retiré (ménage 2026-12-17) ; `ReceiptCore` reste générique (attribution injectée) et ses tests utilisent un produit de test local.
3. Plus de plafond de prix ni de confirmation obligatoire au-delà de 300 R$ (instruction de l'utilisateur, 2026-12-16). Les prix de `PRODUITS-ROBUX.md` restent des propositions.
4. Ids à 0, `onSale = false`, aucun produit Roblox créé, aucune mise en vente. Pas de test Studio avant la version finale.

## Points encore ouverts (Économie)
- Prix du catalogue : `Prices.priceOf(palier, groupe)` via `Shared/ItemPricing` (ReplicatedStorage, module pur ; le serveur reste seul juge à l'achat), sans poids propre à la Boutique. Règle (décision centrale 2026-12-14) : un emplacement absent de `Prices.SlotWeights` prend le poids de la catégorie équivalente : véhicule = skis, snowboard, effet de glisse ; boots = chaussures et fixations ; jacket = veste, pantalon, sac ; gloves = gants et bâtons ; helmet = casque, accessoire, emote ; goggles = masque. La rareté ne modifie pas le prix.
- `progression.outfits` / `progression.season` : sous-clés de la section partagée `progression`.
- Double progression : `appliesTo = { descent, exploration }` (roam seulement) ; `GamePassService.multiplier(player, monnaie, activité)` renvoie 1 pour toute autre activité, y compris sans activité. Les autres sessions DOIVENT passer l'activité. Test : `tests/shop.luau` (« Double progression »).

## Revues QA et sécurité (2026-12-16) : traitées et restantes
Corrigés (tests dans `tests/shop.luau`, `tests/qa_boutique.luau`) : reçu orphelin si `apply` lève (ReceiptCore, élevé) ; achat bloqué ou débit sans objet si exception (ShopCore : pcall, `busy` libéré, remboursement seulement si l'objet n'est pas possédé, remboursement échoué journalisé) ; cooldown après refus de fonds ; fuite du cache des passes pour un joueur parti ; quota d'API des passes (`forceMinAge` 10 s, erreur API mémorisée 15 s) ; emote dupliqué par `applyOutfit`.
Acceptés / non traités : `unsaved[purchaseId]` jamais purgé si le joueur ne revient pas (borné par la vie du serveur) ; un client modifié peut ouvrir une fenêtre d'achat Roblox pour un produit déjà possédé (sans effet côté serveur : attribution idempotente) ; un `ProductId` inconnu reste « pas encore traité » à chaque connexion (journalisé) ; un remboursement échoué (rare) est journalisé sans file de rattrapage ; un objet de départ vidé est rééquipé à la connexion (voulu).
Non exécutable sous Lune : `MarketplaceService`, vrai `ProcessReceipt`, vrai DataStore (checklist Studio).

## Achats de passes : vérification (2026-12-16)
`PromptGamePassPurchaseFinished` marque le passe « possédé en attente » ; `GamePassCore:confirm` revérifie `UserOwnsGamePassAsync` à 0/10/20/40/60/90 s et les objets du passe ne sont accordés qu'une fois la possession confirmée. Une réponse « non » calculée avant l'achat n'écrase pas l'achat annoncé ; une possession confirmée n'est jamais écrasée ; un seul appel API en vol par joueur et passe ; une erreur API est mémorisée 15 s. À mesurer en Studio : le délai réel de propagation de `UserOwnsGamePassAsync` après un achat.
Acceptés : les objets VIP déjà accordés ne sont pas retirés après un remboursement (cosmétiques) ; l'historique d'achat de passe est écrit à l'annonce de l'achat.

## Écran des produits Robux : contrat Boutique ↔ Interface (2026-12-17)
Fait côté Boutique (testé sous Lune, `tests/boutique_ui.luau`) : `Shared/UI/ProductsModel` (5 lignes, prix `R$ <exact>` lu dans `Config/Products`, machine d'états du bouton : idle → loading → confirming → success → owned ; cancel → idle ; timeout/failed → « Réessayer » ; double clic ignoré ; possédé/indisponible inertes ; libellés), `Shared/UI/PreviewModel` (essayer avant d'acheter : équipement réel + objets essayés, compatibilité ski/snowboard, bornes `Config/Shop.Preview`), textes des 5 produits et des états en 6 langues (`product.<clé>.name|desc`, `shop.robux.*`), métadonnées d'affichage dans `Config/Products` (`nameKey`, `descKey`, `iconFile`, `iconAsset`).
Serveur : remote s2c `PurchaseResult(kind, clé, statut, objets)` avec statut `busy` (un achat de ce produit est déjà en attente : le client reste en confirmation) ou `cancelled` (fenêtre fermée) / `pending` (payé, confirmation en cours) / `granted` (accordé et sauvegardé ; `objets` = cosmétiques immédiatement équipables) / `failed` ; remote c2s `ProductsState()` → `{ owned = { [clé] = true } }`. `ProcessReceipt` « pas encore traité » reste annoncé `pending` (Roblox rappelle).
À faire côté Interface (écran, viewport, animations ; non fait par Boutique) : afficher les 5 lignes via `ProductsModel.rows`, bouton piloté par `ProductsModel.step/button` (envoi `PromptPurchase(kind, clé)` seulement sur l'action `prompt`), délai d'attente de 90 s → événement `timeout`, effet de célébration court sur l'état `success` puis `settle`, bouton « Équiper maintenant » (`EquipItem`) après `granted`, bouton « Essayer » → `PreviewModel.compose` dans le viewport du personnage.
Icônes : téléversées et approuvées (2026-12-17), `iconAsset = "rbxassetid://<id>"` dans `Config/Products` (source : `assets/icones/ids.json`) ; `ProductsModel.rows` renvoie `iconAsset = nil` si l'id est absent ou mal formé : l'interface affiche alors un repère de couleur.
Non applicable : « rafraîchissement du portefeuille animé » (aucune pièce n'est vendue) ; achat pendant une épreuve : sans effet sur l'épreuve (cosmétiques, confort et progression hors compétition ; attribution côté serveur), la fenêtre d'achat Roblox se superpose seulement à l'écran.
Revue : double clic (cooldown serveur 1,5 s + clic ignoré par la machine d'états), déconnexion pendant l'achat (reçu rejoué à la reconnexion, une seule attribution), `ProcessReceipt` idempotent, zéro puissance vendue : tests existants (`receipts`, `shop`, `qa_boutique`, `boutique_ui`).
Non testé : Studio, aucun achat réel.

## Formes exactes des retours (tenues, historique) — réponse à Interface, 2026-12-17
Toute remote de fonction Boutique renvoie `{ ok = true, ... }` ou `{ ok = false, err = <clé de Locale complète> }` (« shop.err.x » ou « season.err.x », toujours traduite en 6 langues ; `ShopModel.errorKey` la passe telle quelle).
- `SaveOutfit(index)` : `{ ok = true, outfits = { ["1".."N"] = { [clé d'emplacement] = itemId } }, slots = N }`. Erreurs : `shop.err.outfit_slot` (index hors 1..slots, 3 par défaut, 6 avec Station VIP), `shop.err.not_loaded`, `shop.err.unavailable`. Sauvegarde l'équipement ACTUEL ; aucun nom libre (pas de texte à filtrer).
- `ApplyOutfit(index)` : `{ ok = true, skipped = { itemId... }, slots = N }` ; `skipped` = objets de la tenue ignorés (non possédés ou retirés du catalogue), l'emplacement concerné reste inchangé ; les emplacements absents de la tenue sont vidés. Erreurs : `shop.err.outfit_slot` (index invalide ou tenue vide), `shop.err.not_loaded`. L'équipement à jour arrive par l'événement `InventoryChanged(inventory, equipped)`.
- `OutfitsState()` (nouvelle remote c2s) : `{ outfits = {...}, slots = N }` pour afficher les emplacements (vides ou remplis) à l'ouverture de l'écran.
- `PurchaseHistory()` : liste (≤ 50, plus récent d'abord) de `{ id : string, kind : "gamepass" | "coins" | "bundle", key : string (clé de Config/Products), robux : number, at : number (os.time UTC) }`. Les anciennes entrées purement numériques sont ignorées. Aucune erreur renvoyée (liste vide si profil non chargé).

## Garde-fous d'achat (audit Technique, 2026-12-17)
- Double paiement : `PurchaseGuards.PromptGuard` : un seul achat en attente par joueur et par produit (de l'ouverture de la fenêtre jusqu'au reçu traité, 180 s max) ; un 2e `PromptPurchase` reçoit `PurchaseResult "failed"` + `shop.err.busy`. Limite connue : un client modifié qui appelle `PromptProductPurchase` directement ne passe pas par le serveur ; le reçu en double est confirmé sans nouvel effet (impossible à bloquer côté serveur ; le joueur a agi lui-même).
- Prix réel : au démarrage, `GetProductInfo` compare `PriceInRobux` au prix de `Config/Products` ; un écart bloque la vente du produit (`warn`, clé dans `ProductsState.blocked`), l'historique enregistre les Robux réellement dépensés (`CurrencySpent`, repli sur le prix configuré).
- Season Pass : `Config/Season.Current.noSaleDays` (3) : plus vendu dans les derniers jours d'une saison dont `endsAt` est annoncé (`shop.err.season_ending`) ; `ProductsState.season = { id, nameKey, endsAt, saleOpen }` pour afficher le nom et la fin. `endsAt = 0` : aucune fin annoncée, aucun compte à rebours ; AVANT de changer `Season.Current.id`, fixer `endsAt` à l'avance (la piste premium repart à zéro).
- Historique des passes enregistré APRÈS la confirmation par l'API ; `ProductsState` lit le cache des passes seul (jamais d'attente).
- `ProductsModel.rows(products, items, owned, blocked, season)` : `blocked` et `season` viennent de `ProductsState`.
