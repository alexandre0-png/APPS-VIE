# Rodéo : suivi global, mis à jour le 2026-12-13

Branche d'intégration : `claude/jolly-cannon-w2wx5h` (jeu-2-rodeo/, HEAD 7df01f6). Univers PRIVÉ (vérifié à chaque publication ; numéro de version publiée : à vérifier avant d'écrire, il apparaît dans les lignes `pv=` du `[HubDiag]`). Aucune publication publique. Tout est vérifié par les tests Lune (simulation, faux serveur et faux client) ; RIEN n'est encore testé dans Studio. Source détaillée : `jeu-2-rodeo/PROJECT_STATUS.md`. Checklist manuelle : `Jeu-2-Rodeo-A-TESTER-STUDIO.md`.

## 1. Fait et intégré
| Thème | État réel |
|---|---|
| Lots 1 à 8 | Lot 1 zoo (formule, hors ligne 50 % plafonné 4 h, coffre par île) ; lot 2 progression ; lot 3 îles (Savane, Jungle, Montagnes glacées, Terrains polaires, Antique ; anciennes sauvegardes converties par rang) ; lot 4 : 25 niveaux, récompenses de niveau, boss rejouables ; lot 5/5B courses, gains = caisses d'argent uniquement ; lot 7 missions quotidiennes/hebdomadaires, succès, calendrier 30 jours ; lot 8 monnaie unique (pièces), seconde chance en pièces, Pack Premier Rodéo |
| Lot 6 | Caisses de niveau ouvrables (remote `OpenCrate`), contenu fixe en pièces, décors exclusifs (Totem du premier rodéo, Arche du grand rodéo) |
| Verrou de session | `LockGuard` : crédits gelés hors verrou confirmé, reprise avec backoff, expulsion après 60 s, mode dégradé ; `OpenCrate`, boss, revive payé gérés pendant le gel ; pièces de boss en attente persistées (`BossPending`) |
| Boutique 3D | `ShopModel` / `ShopPreview` purs et testés, `ShopUI` avec aperçus ViewportFrame remplis par le serveur |
| Modèles des îles | 31 modèles 3D des îles 3 à 5 (Blender, FBX approuvés) branchés dans `Assets.lua` |
| Profils d'animation | Profils des 48 espèces sans rig (îles 1 à 5) puis des 31 espèces des îles 3 à 5, groupes biped/nageoires, test de couverture |
| Ressenti de course | Cavalier lissé (`RideSmooth`), saut libre et plongeon-lasso en vol, monture animée, écran de fin de course complet, départ en selle, filet anti-vide |
| Revues | Revue sécurité/QA (DoubleZoo vérifié, remboursement seconde chance), revue finale (OpenCrate et boss gelés par le verrou, monture fantôme, adaptateur MemoryStore, clés de caisses) |
| Zones du bateau | Jungle, Montagnes glacées, Terrains polaires, Antique ne s'ouvrent qu'après les 5 niveaux de l'île ; Arctique et Aquatique « bientôt » ; zoo gelé sans création d'argent |
| Passes retirées de la vente | `MountSlot`, `DailyBonus`, `CustomPack`, `SeasonPremium` : `Sale = false` (aucun effet livré) ; VIP honnête (+5 % de pièces) |
| Grand nettoyage (audits A à F, puis H) | Code mort supprimé (Boss.lua, outils), robustesse serveur (endRun protégé, bateau de secours, caches LRU), nettoyage client en 3 lots fusionnés (locales racine 228 à 89), 93 fichiers de test verts, stylua et rojo propres |
| Nettoyage client | Drapeaux `Launch` (HUD minimal, onglets avancés masqués) ; `DIAGNOSTICS = true` pour la phase de test (à passer à false pour la version finale) ; `tests/launchflags.luau` contrôle les noms |
| Tutoriel | Minimal à 3 étapes, départ direct en course |
| Hub | Zoo visible, `RenderDiag` / `HubDiag` |
| Modèles | `AssetGauge` (garde-fou unique des modèles importés), `AnimLod` (30 rigs max) |
| Règle de jeu | Rater un animal = perdre (offre « Continuer ? » 10 s), saut libre ; une capture ne fait jamais perdre |
| Îles en sommeil | Désert, Canyon violet, Montagnes enneigées : données conservées, hors chaîne et hors courses |

## 1bis. Ce qui reste
Test Studio réel (jamais fait), passage de `Launch.Flags.DIAGNOSTICS` à `false` pour la version finale, sons, décisions utilisateur ci-dessous, rig et orientation des modèles importés à confirmer via les lignes `[AssetGauge]`.

## 1bis. Refonte du 2026-12-13 (fusionnée, jamais vue dans Studio)
Lots : A règles de course (3 causes de mort, hitbox, saut qui ralentit, revive 40 m + 3 s, difficulté 0,6× à 2,2×, départ lent) ; B animaux (apparition progressive, mouvement 10-30 %, spawn naturel, capture au cercle, colère par espèce, boss ≥ 1 500 m, variantes recolorées) ; C1 hub (bateau-zoo, canon) ; C2 menus (style unique, album 51 espèces, carte, zoo en panneau bas) ; ateliers Blender : 11 animaux de base, 28 autres animaux + oiseau d'ambiance, 36 enclos par biome + 17 décors + props/tuiles/bâtiments, 44 icônes + logo, bateau en 3 étapes + canon + ciel. Branchement avec repli procédural partout ; audit d'intégration (7 bugs corrigés). Docs : `Jeu-2-Rodeo-IMPL-REFONTE-A/B/C2.md`, `Jeu-2-Rodeo-ART-BIBLE-V3.md`.
Points ouverts : oiseaux attrapables en vol (R7, défaut REGLES-DE-BASE = non ; le code les laisse attrapables) ; (atelier félins du 13/12 : Léopard, Hyène, Guépard en V5 Approved ; Bison, Chameau, Flamant au catalogue — à voir dans Studio) ; props/bâtiments seulement en partie posés ; orientation des FBX (`Assets.ModelFront`, `ZooDeck.PenArtYaw`) à confirmer dans Studio ; critère « 300 000 m pas facile » vérifié par extrapolation de simulation seulement.

## 2. À faire (ordre)
1. Publication PRIVÉE pour test Studio (sur ordre de l'utilisateur), puis dérouler la checklist ci-dessous.
2. Corriger ce que Studio révèle (mise en page mobile, réglages de sensation, rig des animaux).
3. Sons (`GameConfig.Sounds` vide) ; piste d'événements temporaires ; passes sans effet : retirer côté Roblox ou leur donner un effet (décision utilisateur).
4. Modèle de l'animal exclusif du boss, 5e skin de boss et 4 skins de boss sans rendu livré.

## 3. À tester dans Studio
Voir `Jeu-2-Rodeo-A-TESTER-STUDIO.md` (ordre : bonne version, rien en rouge, hub = zoo, tutoriel, course, sauter et lasso, rater = perdre, modèles importés, animaux et selle, zoo et boutique, carte et boss). Points à risque connus : rendu et orientation des modèles FBX, limite de 31 `Highlight`, mise en page mobile, ProcessReceipt et DataStore réels, saccade du cavalier.

## 4. Décisions utilisateur en attente
Sort des 4 passes : TRANCHÉ (2026-12-12) : MountSlot, CustomPack, DailyBonus et SeasonPremium sont retirées de la vente sur Roblox (isForSale=false vérifié) et `Sale=false` en code, sans effet livré. `ShopCatalog.ForSale = true` est l'interrupteur global issu de « publie en live » (v60) : les garde-fous réels sont par produit (`Sale=false`) et l'univers PRIVÉ ; « Double pièces du zoo » (249 R$) reste en vente (effet livré). Revive 45 R$ (3 par course). Produits Mule (799 R$) et Pack Premier Rodéo (349 R$) créés HORS vente sur la plateforme. Décision à venir à la sortie : liste des produits mis en vente (sur « publie en live » seulement).

## 2026-12-17 : v119 publiée en privé, passage public à faire dans le Creator Hub
- Phrase « publie en live » reçue dans la session 2. Fait : DIAGNOSTICS=false, tests verts, tag `backup/jeu2-avant-public-2026-12-17`, v119 publiée, Double XP / Pack zoo premium / Changement de nom du zoo retirés de la vente (API, prix relus inchangés).
- Bloqué : l'API Open Cloud (v2 universes, `updateMask=visibility` et `displayName` essayés) répond 200 sans rien changer. L'univers reste PRIVATE.
- À faire par l'utilisateur dans le Creator Hub : (1) Paramètres > Privacy > Public ; (2) nouveau titre libre (recommandé « WILD RUSH : Rodéo et zoo volant », alternatives « Ruée au Lasso : le zoo des nuages » ou « Cavale Sauvage : safari au lasso ») ; (3) vérifier que les 3 produits retirés sont bien hors vente. Détail : `jeu-2-rodeo/publication/CHECKLIST_PUBLICATION.md`.
- Non décidé : Mule (799 R$) et Pack Premier Rodéo (349 R$) restent hors vente (confirmation de prix produit par produit) ; branche `claude/jeu2-achats` à rebaser avant tout merge (base ancienne).

## 2026-12-17 (soir) : identité des menus, images de vente, Mule et Pack en vente
- v120 : Mule de mission (799 R$) et Pack Premier Rodéo (349 R$) mis en vente par l'API sur confirmation de prix de l'utilisateur ; bannières des missions rallumées.
- v121 : identité des menus « affiche de rodéo » (voir Jeu-2-Rodeo-IDENTITE-MENUS.md), jamais vue dans Studio.
- v122 : images de vente (27 icônes) et textes réécrits. Icônes, noms et descriptions des 20 articles en vente posés sur Roblox par l'API (prix et états relus inchangés). Univers toujours PRIVATE.
- Reste : passage en public et nouveau titre dans le Creator Hub ; branche claude/jeu2-achats à rebaser ; doublons de catalogue (Pack débutant = 2 500 pièces, Pack explorateur = 10 000 pièces, mêmes quantités).
