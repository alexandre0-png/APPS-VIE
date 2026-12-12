# Rodéo : suivi global, mis à jour le 2026-12-12

Branche d'intégration : `claude/jolly-cannon-w2wx5h` (jeu-2-rodeo/, HEAD 342a65a + peaufinage). Univers PRIVÉ (vérifié à chaque publication ; versions privées jusqu'à la v90). Aucune publication publique. Tout est vérifié par les tests Lune (simulation, faux serveur et faux client) ; RIEN n'est encore testé dans Studio. Source détaillée : `jeu-2-rodeo/PROJECT_STATUS.md`. Checklist manuelle : `Jeu-2-Rodeo-A-TESTER-STUDIO.md`.

## 1. Fait et intégré
| Thème | État réel |
|---|---|
| Lots 1 à 8 | Lot 1 zoo (formule, hors ligne 50 % plafonné 4 h, coffre par île) ; lot 2 progression ; lot 3 îles (Savane, Jungle, Montagnes glacées, Terrains polaires, Antique ; anciennes sauvegardes converties par rang) ; lot 4 : 25 niveaux, récompenses de niveau, boss rejouables ; lot 5/5B courses, gains = caisses d'argent uniquement ; lot 7 missions quotidiennes/hebdomadaires, succès, calendrier 30 jours ; lot 8 monnaie unique (pièces), seconde chance en pièces, Pack Premier Rodéo |
| Lot 6 | Caisses de niveau ouvrables (remote `OpenCrate`), contenu fixe en pièces, décors exclusifs (Totem du premier rodéo, Arche du grand rodéo) |
| Verrou de session | `LockGuard` : crédits gelés hors verrou confirmé, reprise avec backoff, expulsion après 60 s, mode dégradé ; `OpenCrate`, boss, revive payé gérés pendant le gel ; pièces de boss en attente persistées (`BossPending`) |
| Boutique 3D | `ShopModel` / `ShopPreview` purs et testés, `ShopUI` avec aperçus ViewportFrame remplis par le serveur |
| Modèles des îles | 31 modèles 3D des îles 3 à 5 (Blender, FBX approuvés) branchés dans `Assets.lua` |
| Profils d'animation | Profils des 48 espèces sans rig (îles 1 à 5) puis des 31 espèces des îles 3 à 5, groupes biped/nageoires, test de couverture |
| Ressenti de course | Cavalier lissé, lasso fiabilisé, monture animée, écran de fin de course complet, départ en selle, filet anti-vide |
| Revues | Revue sécurité/QA (DoubleZoo vérifié, remboursement seconde chance), revue finale (OpenCrate et boss gelés par le verrou, monture fantôme, adaptateur MemoryStore, clés de caisses) |
| Zones du bateau | Jungle, Montagnes glacées, Terrains polaires, Antique ne s'ouvrent qu'après les 5 niveaux de l'île ; Arctique et Aquatique « bientôt » ; zoo gelé sans création d'argent |
| Passes retirées de la vente | `MountSlot`, `DailyBonus`, `CustomPack`, `SeasonPremium` : `Sale = false` (aucun effet livré) ; VIP honnête (+5 % de pièces) |
| Îles en sommeil | Désert, Canyon violet, Montagnes enneigées : données conservées, hors chaîne et hors courses |

## 2. À faire (ordre)
1. Publication PRIVÉE pour test Studio (sur ordre de l'utilisateur), puis dérouler la checklist ci-dessous.
2. Corriger ce que Studio révèle (mise en page mobile, réglages de sensation, rig des animaux).
3. Sons (`GameConfig.Sounds` vide) ; piste d'événements temporaires ; passes sans effet : retirer côté Roblox ou leur donner un effet (décision utilisateur).
4. Modèle de l'animal exclusif du boss, 5e skin de boss et 4 skins de boss sans rendu livré.

## 3. À tester dans Studio
Voir `Jeu-2-Rodeo-A-TESTER-STUDIO.md` (ordre : course, caisses, lasso, monture, zoo, boutique, îles, boss, verrou). Points à risque connus : rendu et orientation des modèles FBX, limite de 31 `Highlight`, mise en page mobile, ProcessReceipt et DataStore réels, saccade du cavalier.

## 4. Décisions utilisateur en attente
Sort des 4 passes : TRANCHÉ (2026-12-12) : MountSlot, CustomPack, DailyBonus et SeasonPremium sont retirées de la vente sur Roblox (isForSale=false vérifié) et `Sale=false` en code, sans effet livré. `ShopCatalog.ForSale = true` est l'interrupteur global issu de « publie en live » (v60) : les garde-fous réels sont par produit (`Sale=false`) et l'univers PRIVÉ ; « Double pièces du zoo » (249 R$) reste en vente (effet livré). Revive 45 R$ (3 par course). Produits Mule (799 R$) et Pack Premier Rodéo (349 R$) créés HORS vente sur la plateforme. Décision à venir à la sortie : liste des produits mis en vente (sur « publie en live » seulement).
