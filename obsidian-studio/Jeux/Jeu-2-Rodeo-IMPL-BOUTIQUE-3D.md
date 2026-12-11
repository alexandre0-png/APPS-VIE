# Rodéo : boutique 3D (implémentation)

Branche `claude/jeu2-boutique-3d`. Aucun produit, prix ni mise en vente ajouté : `Sale=false` et `ForSale` inchangés.

## Fichiers
- `ReplicatedStorage/WildRush/ShopModel.lua` (pur, testé Lune) : onglets (Skins, Passes, Packs, Pièces, Objets), tri déterministe (achetable, possédé, reste ; prix croissant ; ordre du catalogue), états (`available`, `owned`, `locked` par île via `Access.isOpen`, `soon`, `off_sale`, `unavailable`), prix Robux (« R$ 99 ») distincts des pièces, grille adaptative (marge 16 px, 1 à 4 colonnes), pagination (2 rangées).
- `ReplicatedStorage/WildRush/ShopPreview.lua` (pur) : description de l'aperçu 3D par article (couleur du skin, espèce, formes de repli).
- `StarterPlayerScripts/ShopUI.lua` : interface. Un `ViewportFrame` par carte de la page courante seulement (au plus 8), rotation lente via une seule boucle Heartbeat, tout détruit à la fermeture. Confirmation avant tout achat, puis invite Roblox ; rien n'est accordé côté client (le serveur accorde sur reçu, `Purchases`).
- `WildRushClient.client.lua` : branchement minimal (require + bouton BOUTIQUE ouvre `ShopUI`). L'ancien panneau reste pour l'équipement des skins (bouton « Équiper mes skins »).
- Test : `tests/shopmodel.luau` ; `tests/runtime.luau` : `ShopUI` ajouté à la liste des modules client mockés.

## Choix
- Plus de « offres du jour » ni de compte à rebours (ShopRotation n'est plus utilisé par l'UI, fichier conservé).
- Aucun produit n'est lié à une île aujourd'hui : `ShopModel.IslandRequirement` est vide, le mécanisme est testé avec une table injectée.
- Modèles réels : `AssetLoader` et `ModelFactory` sont côté serveur (InsertService, ServerScriptService), inaccessibles au client. `ShopUI` lit `ReplicatedStorage.WildRushShopPreview/<clé produit ou espèce>` ; si absent, forme de repli procédurale teintée. À faire (hors périmètre) : le serveur y dépose des clones (ModelFactory.buildAnimal, modèles approuvés).

## Non vérifié
Rendu des ViewportFrame, mise en page réelle (mobile/PC), rotation et performance : jamais vus, seulement syntaxe + logique pure par Lune.
