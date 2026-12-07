# Rodéo : décisions en attente (après la version 65)

Ce document ne contient aucun code. Chaque décision est à trancher par l'utilisateur, directement dans la session Jeu 2.

## 1. « Animal mythique exclusif » (399 R$)
- État : en vente (ShopCatalog.lua), skin équipable sur toutes les espèces depuis la version 66 (teinte rose).
- Décision de l'utilisateur, tapée dans la session : « Garde l'animal ».
- Risque relevé par la revue sécurité : le produit ne livre qu'une teinte, pas un animal. Le nom peut prêter à confusion (remboursement, signalement pour description trompeuse).
- Options : (a) garder le nom ; (b) renommer en « Teinte mythique » (nom et description, ShopCatalog.lua:35, Skins.lua:15) ; (c) retirer de la vente.
- Recommandation : (b), qui garde le produit sans promesse trompeuse.

## 2. Écritures concurrentes entre serveurs (pièces, résurrections, crédits)
- Défaut moyen : SaveMerge.lua:84-85 et WildRushServer.server.lua:1434. La sauvegarde la plus récente peut écraser des pièces achetées ou des résurrections consommées.
- Options : (a) appliquer les gains en delta depuis le chargement ; (b) verrou de session (identifiant de serveur et expiration) ; (c) laisser tel quel, risque accepté.
- Coût : (a) modifie la fusion des sauvegardes ; (b) ajoute un verrou DataStore à gérer ; (c) aucun.
- Recommandation : (a) pour les pièces, les résurrections et les crédits. Bloquant pour une publication publique, pas pour une privée.

## 3. Renommage gratuit si l'écriture échoue
- Défaut moyen-faible : ZooService.lua:416-436 (produit à 49 R$). Le nom reste appliqué si l'écriture du zoo échoue, et le crédit revient au redémarrage.
- Options : (a) consommer et sauvegarder le crédit avant d'écrire le zoo, et le rendre seulement si l'écriture du zoo échoue ; (b) laisser tel quel.
- Recommandation : (a).

## 4. Boss rejouable rémunéré à chaque victoire
- Défaut d'équilibrage, pas d'exploit : LionBoss.lua:523-527 et BossDefs.lua:312.
- Options : (a) plafond journalier de gains sur les rejouées ; (b) gains seulement à la première victoire ; (c) laisser tel quel.
- Le montant du plafond est une décision de l'utilisateur.

## Point technique annexe : mode test en Studio
- DataService.lua:105-109 : le mode test est limité à Studio, mais si « Studio Access to API Services » est activé, il peut écrire dans le vrai DataStore.
- Recommandation : profile.NoSave = true, avec un test NoSave dans DataService.save.
