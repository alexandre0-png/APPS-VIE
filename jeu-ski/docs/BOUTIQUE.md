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

## Points à trancher par l'agent central (après fusion avec claude/ski-integration)
1. **Risque pay-to-win** : `Config/Prices.Tiers[*].power` (rang 0..4 « consommé par Glisse ») fait de l'équipement acheté en pièces un avantage de performance ; les packs de pièces Robux (`Products.DevProducts`) permettent alors d'acheter de la puissance, ce qui contredit « jamais de puissance payante ». Le catalogue Boutique n'expose aucune puissance (testé) ; décision attendue : `power = 0` partout, ou packs de pièces retirés, ou équipement à puissance non achetable en pièces.
2. Prix du catalogue : dérivés de `Prices.priceOf(palier, emplacement)` via `Boutique/ItemPricing` ; 7 emplacements absents de `Prices.SlotWeights` (bâtons, fixations, sac, accessoire, effet de glisse, emote ; pantalon rattaché à `jacket`) ont des poids locaux proposés dans `ItemPricing.ExtraWeights` : à valider ou déplacer dans `Config/Prices` (Économie).
3. `progression.outfits` / `progression.season` : sous-clés de la section partagée `progression` (Économie/Progression).
