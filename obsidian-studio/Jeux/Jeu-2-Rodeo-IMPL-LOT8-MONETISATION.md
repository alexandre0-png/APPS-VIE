# Rodéo : lot 8, monétisation et monnaie unique

Branche `claude/jeu2-lot8`. Décisions appliquées : D4 (validée, prime sur le doc V2), D5, D6. Rien n'a été créé ni modifié sur Roblox (aucun produit, prix ou état de vente) ; tout reste dans le code, `Sale=false` inchangé.

## Fait
- **Monnaie unique (D5)** : `Economy` n'a plus de gemmes (`addGems`, `Prices`, `spend`, `canAfford` supprimés ; `gemsToCoins`, `GEM_TO_COINS = 100`). `Profile.sanitize` convertit tout solde de gemmes en pièces à chaque lecture (idempotent, `Gems` toujours 0, `GemsConverted = true`), donc aussi une écriture tardive d'un ancien serveur. `SaveMerge` ne suit plus `Gems` : base et stocké relu portent la même conversion, pas de recomptage. Récompenses de mission en gemmes (`Missions.lua`, non touché : lot 7) converties à l'encaissement (`Economy.applyMissionReward`).
- **XP → points de saison** : le champ `XP` du profil (nom gardé pour les sauvegardes) est lu par `SeasonPass.points`, envoyé au client en `SeasonPoints` (libellé « SAISON : n »), jamais dépensé. Double XP annonce « points de saison x2 ».
- **Pack Premier Rodéo (D6)** : 10 000 pièces + 7 jours de Mule, contenu listé. La décoration exclusive n'existe pas encore : ni promise ni livrée.
- **Revive Robux (D4)** : inchangé, 45 R$, produit développeur en vente, 3 par course.
- **Seconde chance en pièces (D4)** : `Revive.coinCost/canBuyWithCoins/buyWithCoins` (pur) ; serveur `buyCoinRevive` (message client `ReviveCoins`). Le client ne fait que demander ; le serveur contrôle offre en cours et délai, limite de 3 (crédits Robux + pièces), 1 seule par course, solde. Le débit (`data.Coins`, donc delta `SaveMerge`) et la réapparition ont lieu dans le même pas ; l'offre est consommée avant (double message ignoré). L'offre affiche le prix en pièces avant confirmation ; elle apparaît aussi si le produit Robux est hors vente.
- **Coûts recalibrés** (`python3 tools/economy_sim.py --section secondchance`) : **1 000 / 3 000 / 6 000 / 12 000 / 20 000** (Savane, Jungle, Montagne, Neige, Antique). La proposition 1 000 / 3 000 / 8 000 / 20 000 / 50 000 donnait 7 à 27 courses ; 50 000 en Antique = 4 h de zoo, hors échelle. Retenu : 6 à 11 courses du profil de l'île, 100 à 150 min de zoo.
- **4 passes sans effet** (MountSlot, DailyBonus, CustomPack, SeasonPremium) : recommandation dans le doc V2 §15 (retirer les 3 premiers ou définir l'effet, SeasonPremium reste hors vente jusqu'à la piste cosmétique). Un test garde les 4 hors vente.

## Tests
`tests/monetisation.luau` (45 contrôles : coûts, solde insuffisant, limite de 3, une par course, aucun refus ne débite, double reçu, delta SaveMerge, conversion des gemmes, pack, passes hors vente, aucun contenu aléatoire) ; scénario runtime de fin de fichier dans `tests/runtime.luau` (offre, débit unique, double message, limite). `economy`, `profile`, `d2merge`, `d2repeat`, `shop`, `runtime` mis à jour.

## Vérifié seulement par les mocks (rien testé en Studio)
Faux runtime serveur : offre, message client, réapparition. Non vérifié : boutons du panneau de revive (placement, lisibilité), texte « SAISON », rendu d'une conversion de gemmes sur un vrai profil DataStore, ProcessReceipt réel.

## Risques et suite
- `MissionsModel` (client, lot 7) affiche encore « + N gemme » depuis `Missions.lua` alors que le joueur reçoit 100 pièces par gemme : à convertir au lot 7.
- Décoration exclusive du Pack Premier Rodéo et packs Débutant / Explorateur enrichis : lot décor.
- `SeasonPass.FREE_COINS/PREMIUM_COINS` donnent encore des pièces (D5 : cosmétique seulement) ; non câblé, à corriger avec la piste de saison.
- `TestUnlock` donne toujours 10 revives en mode test.
