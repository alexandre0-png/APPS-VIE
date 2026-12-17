# E. Produits Robux des protections de base (lot 22, 2026-12-11)

Décision utilisateur : les protections s'achètent **en pièces ET en Robux**, en quantité limitée, sans pay-to-win excessif. **Statut (2026-12-13) : les 7 produits sont CRÉÉS dans le Creator Hub** et leurs ids sont branchés dans `Config.PROTECTION_IDS` : ils sont dans `Config.PRODUCTS` (reçus `ProcessReceipt`), ont une fiche `ShopInfo` (catégorie `protections`) et sont rattachés au vendeur « Combat & vol » (`SellersData`). Historique : les 7 produits ci-dessous étaient **déjà définis** dans `Config.PROTECTION_PRODUCTS` (catégorie `protections`, clé `ProtXxx`, générés depuis `Config.PROTECTIONS.kinds`) avec **`id = 0`** (table `Config.PROTECTION_IDS`) ; un produit n'entre dans `Config.PRODUCTS` (reçus) qu'une fois son id renseigné : tant que l'id vaut 0, le bouton Robux affiche « Robux : bientôt » et le serveur refuse l'invite avec un message clair (rien n'est débité). Les achats en pièces fonctionnent déjà.

## Produits de développeur (créés le 2026-12-13)

Un produit = « +1 niveau » de la protection, **jusqu'au niveau 2** (le niveau 3 s'achète seulement en pièces), au plus **3 achats Robux de protection par jour UTC**, et toujours dans la limite du niveau de maison.

| Clé Config | Nom | Description | Prix | Id |
|---|---|---|---|---|
| `ProtFence` | Protection : Clôture (+1 niveau) | Une clôture en bois autour de ta base : le voleur met plus longtemps à prendre tes œufs. Ajoute 1 niveau (jusqu'au niveau 2). Ne rend jamais un vol impossible. | 19 R$ | 3745096270 |
| `ProtAlarm` | Protection : Alarme (+1 niveau) | Sonne à chaque tentative de vol et peut faire fuir le voleur. Ajoute 1 niveau (jusqu'au niveau 2). Ne rend jamais un vol impossible. | 25 R$ | 3745096405 |
| `ProtDoor` | Protection : Porte renforcée (+1 niveau) | Un portail renforcé à l'entrée de ta base : maintien du vol plus long. Ajoute 1 niveau (jusqu'au niveau 2). Ne rend jamais un vol impossible. | 29 R$ | 3745096408 |
| `ProtCamera` | Protection : Caméra (+1 niveau) | Te donne le nom du voleur et peut le décourager. Ajoute 1 niveau (jusqu'au niveau 2). Ne rend jamais un vol impossible. | 39 R$ | 3745096415 |
| `ProtLaser` | Protection : Portique laser (+1 niveau) | Des faisceaux devant ta base : maintien plus long et risque d'échec pour le voleur. Ajoute 1 niveau (jusqu'au niveau 2). Ne rend jamais un vol impossible. | 59 R$ | 3745096423 |
| `ProtGuard` | Protection : Poste de garde (+1 niveau) | Un garde posté chez toi : il repousse une partie des tentatives de vol. Ajoute 1 niveau (jusqu'au niveau 2). Ne rend jamais un vol impossible. | 99 R$ | 3745096425 |
| `ProtEFence` | Protection : Clôture électrique (+1 niveau) | Une décharge au passage : maintien plus long et risque d'échec pour le voleur. Ajoute 1 niveau (jusqu'au niveau 2). Ne rend jamais un vol impossible. | 129 R$ | 3745096431 |

Fait le 2026-12-13 : ids recopiés dans `Config.PROTECTION_IDS` ; fiches `ShopInfo`, vendeur (Combat & vol), catalogue documenté (`PUBLICATION.md`) et tests (`tests/protections.luau` : indisponibilité testée avec un id forcé à 0 dans une config patchée, puis invite et reçu avec les vrais ids) mis à jour.

## Pourquoi ces prix (équilibre pièces / Robux)

- Règle de design existante (lot 9) : ce qui s'achète aux deux est **plus cher et plus long en pièces**, 4 à 12 fois le « temps Robux » (`Config.timeRobux` : 12,1 s de revenu par R$, référence du Sac de pièces).
- Revenu médian au palier où le niveau 2 s'ouvre (simulation `tests/Economy.lua`, projection 10 raretés, 5 graines, 10 min après le palier) : maison 2-3 ≈ 10-120 /s, 4 ≈ 1 600 /s, 5 ≈ 10 600 /s, 6 ≈ 50 000 /s.
- Rapport niveau 2 en pièces / temps Robux : clôture 7,8 ; alarme 6,6 ; porte 4,7 ; caméra 5,3 ; laser 5,2 ; garde 6,3 ; clôture électrique 6,4 (test `tests/protections.luau` §1).
- Rentable pour le créateur : 19 à 129 R$, dans la gamme des autres produits (Éclosion instantanée 49, Corbeau 79, Potion 99) ; un joueur qui veut tout au niveau 2 en Robux dépense 399 R$ sur au moins 3 jours ; le niveau 3 (le plus fort) reste un objectif en pièces.

## Garde-fous (pas de pay-to-win excessif)

- Effet plafonné quel que soit l'achat : +2 s de maintien du bouton de vol au plus, 40 % de tentatives repoussées au plus, et **jamais deux échecs de suite** pour le même voleur dans la même base : un vol réussit toujours en 2 essais au plus.
- Quantité : somme des niveaux installés limitée par la maison (2, 5, 8, 11, 13, 15, 17, 18 pour les maisons 1 à 8 ; 21 niveaux existent : il faut choisir).
- Usure : 25 charges par niveau, une charge par tentative subie (au plus une par voleur toutes les 30 s) ; à 0, la protection agit à moitié jusqu'à l'entretien (10 % du prix en pièces du niveau, payé en pièces).
- Livraison sûre : invite ouverte seulement après validation serveur ; reçu livré une seule fois (`receipts`, même chemin que les autres produits) ; si le reçu arrive alors que la protection ne peut plus être livrée (course entre deux invites, limite du jour), il est **compensé en pièces** (formule de la boutique), jamais perdu ni livré en trop.
- Le corbeau chipeur (vol à distance) n'est pas concerné.
