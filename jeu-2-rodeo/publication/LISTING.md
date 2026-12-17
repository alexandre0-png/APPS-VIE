# Rodéo / WILD RUSH : fiche de publication Roblox

Kit préparé le 2026-12-17 (branche `kit-publication`, base 408642f). Univers 10776615016, lieu racine 92973490999349, **PRIVÉ** aujourd'hui. Rien n'a été téléversé ni modifié sur Roblox : tout ce qui suit est à copier-coller par l'utilisateur dans le Creator Hub (voir `CHECKLIST_PUBLICATION.md`). Les textes entre balises `<!-- ... -->` sont relus par `tests/publication.luau` (longueurs, mots interdits).

Sources lues : `PROJECT_STATUS.md`, `CHANGELOG.md`, `src/ReplicatedStorage/WildRush/ShopCatalog.lua` (lecture seule), notes `Jeu-2-Rodeo-REGLES-DE-BASE.md`, `SUIVI-GLOBAL`, `A-TESTER-STUDIO`, `IMPL-ECRITURES` (glossaire : habitat, course, pièces, capturer, variante, île, mission ; tutoiement), `IMPL-CALENDRIER`, `IMPL-RETENTION`, `IMPL-HABITATS-NIVEAUX`.

## 1. Nom de l'expérience (50 caractères au plus)

**Attention : le nom actuel de l'univers sur Roblox, « Rodeo Stampede », est le titre d'un jeu mobile commercial existant.** Il ne doit pas être gardé pour une sortie publique (risque de signalement pour marque et de retrait). Le nom du projet, présent dans le jeu (logo `logo_wild_rush`), est **WILD RUSH**. « Wild Rush » seul est une expression générique déjà portée par d'autres produits (recherche web du 2026-12-17) : on lui ajoute un sous-titre propre au jeu.

| Choix | Nom proposé | Longueur |
|---|---|---|
| Recommandé (nom actuel du projet) | <!-- NOM_RECOMMANDE -->WILD RUSH : Rodéo et zoo volant<!-- FIN --> | 31 |
| Alternative 1 (originale) | <!-- NOM_ALT1 -->Ruée au Lasso : le zoo des nuages<!-- FIN --> | 33 |
| Alternative 2 (originale) | <!-- NOM_ALT2 -->Cavale Sauvage : safari au lasso<!-- FIN --> | 32 |

Vérification faite : aucune des trois propositions ne reprend un titre de jeu connu dans la recherche web du 2026-12-17 ; la recherche n'est pas exhaustive. **À faire par l'utilisateur avant d'adopter un nom** : taper le nom dans la recherche Roblox et sur les stores mobiles.

Nom anglais (traduction automatique ou saisie manuelle dans Localization) : <!-- NOM_EN -->WILD RUSH: Rodeo Sky Zoo<!-- FIN -->

## 2. Description courte (160 caractères au plus)

Le Creator Hub n'a qu'un champ « Description » ; la description courte sert aux réseaux, à la page du groupe, au texte d'aperçu et à la première ligne de la description longue.

FR : <!-- DESC_COURTE_FR -->Saute d'animal en animal, capture-les au lasso et fais grandir ton zoo sur un bateau volant ! 5 îles, 25 niveaux et des variantes rares à trouver.<!-- FIN -->

EN : <!-- DESC_COURTE_EN -->Leap from animal to animal, catch them with your lasso and grow your zoo on a flying boat! 5 islands, 25 levels and rare color variants to find.<!-- FIN -->

## 3. Description longue (1 000 caractères au plus par langue)

FR (à coller dans « Description ») :

<!-- DESC_LONGUE_FR -->
Saute d'animal en animal dans une course sans fin et capture-les au lasso !

COMMENT JOUER
- Saute vers un animal et pose-toi sur son dos.
- En l'air, vise avec le cercle et lance ton lasso pour capturer l'animal.
- Évite les rochers, les arbres et les autres animaux : rater ton saut termine la course.

TON ZOO SUR UN BATEAU VOLANT
Chaque espèce capturée ouvre son habitat sur le pont. Améliore les habitats, encaisse les pièces des visiteurs et ouvre de nouvelles zones du bateau.

À DÉCOUVRIR
- 5 îles (Savane, Jungle, Montagnes glacées, Terrains polaires, Antique) et 25 niveaux
- Plus de 60 espèces et des variantes de couleur, de Commun à Légendaire
- Des boss à chaque île, dont le Lion ancestral
- Missions du jour et de la semaine, calendrier de 30 jours
- Coffre gratuit toutes les 4 heures et animal de la semaine

Achats facultatifs en Robux : les animaux, les îles et les niveaux restent gratuits. Aucun achat au hasard.
<!-- FIN -->

EN (à coller dans Localization > English, ou dans la description si l'expérience est publiée en anglais) :

<!-- DESC_LONGUE_EN -->
Leap from animal to animal in an endless run and catch them with your lasso!

HOW TO PLAY
- Jump toward an animal and land on its back.
- In the air, aim with the circle and throw your lasso to catch the animal.
- Dodge rocks, trees and other animals: missing your jump ends the run.

YOUR ZOO ON A FLYING BOAT
Every species you catch opens its habitat on the deck. Upgrade habitats, collect coins from visitors and unlock new areas of the boat.

TO DISCOVER
- 5 islands (Savanna, Jungle, Icy Mountains, Polar Lands, Ancient) and 25 levels
- More than 60 species and color variants, from Common to Legendary
- Bosses on every island, including the Ancestral Lion
- Daily and weekly missions, a 30-day calendar
- A free chest every 4 hours and an animal of the week

Optional Robux purchases: animals, islands and levels stay free. No random purchases.
<!-- FIN -->

Faits vérifiés dans le code ou les notes : 5 îles et 25 niveaux (`ProgressionTables`), 117 espèces au Dex (`Dex.Species`, dont des îles en sommeil : la description dit donc « plus de 60 », chiffre jouable prudent), variantes de rareté Commun à Légendaire (`Variants.lua`), boss par île et Lion ancestral, missions 3 du jour et 5 de la semaine, calendrier de 30 jours, coffre gratuit toutes les 4 heures et animal de la semaine (`IMPL-RETENTION`), caisses de niveau à contenu fixe (aucun tirage, rien de vendu).

## 4. Genre, sous-genre, mots-clés

- **Genre** (liste Roblox) : **Action** recommandé (course sans fin, réflexes). Repli : **Simulation** si l'utilisateur veut mettre le zoo en avant. Confiance moyenne : la liste exacte des genres et sous-genres se choisit dans Creator Hub > Game details ; prendre un sous-genre « course / runner » s'il est proposé.
- **Mots-clés** (10 au plus ; Roblox n'a pas toujours de champ « tags » : à utiliser dans le texte, les mises à jour et les réseaux) :

<!-- TAGS -->
rodéo, lasso, animaux, zoo, course, safari, savane, jungle, bateau volant, capture
<!-- FIN -->

## 5. Classification d'âge (questionnaire « Content Ratings », Creator Hub > Audience > Content Ratings)

Réponses honnêtes d'après le contenu réel du code (2026-12-17). Résultat attendu : **Minimal** ou **Mild** côté Roblox, catégorie la plus basse côté IARC ; c'est le questionnaire qui décide, pas ce document.

| Question | Réponse | Justification (contenu réel) |
|---|---|---|
| Violence, sang, gore | **Oui, violence cartoon légère, non réaliste** (si le choix existe ; sinon « non ») | Collisions avec rochers, arbres et animaux qui terminent la course ; boss (Lion ancestral) affrontés par épreuves de monture. Aucun sang, aucune arme, aucun combat contre des personnages. |
| Peur | Non | Aucun élément d'horreur. |
| Sexualité, rencontres | Non | |
| Jeux d'argent, simulés ou réels | **Non** | Caisses de niveau au contenu fixe en pièces, jamais vendues ; aucun tirage payant ; aucun objet aléatoire contre des Robux. |
| Langage | Non | Textes du jeu seulement. |
| Substances | Non | |
| Humour grossier | Non | |
| Achats numériques | **Oui : achats intégrés en Robux** | Game Pass et produits développeur (`ShopCatalog`) : pièces, skins cosmétiques, revive, VIP. Aucune récompense convertible en argent, aucun NFT. |
| Social / communication | **Chat Roblox par défaut seulement** | Le jeu n'ajoute aucun chat, aucun message libre entre joueurs, aucun échange d'objets. Le nom du zoo est saisi par le joueur et validé et filtré côté serveur. |
| Lieu de rencontre (social hangout) | Non | Chaque joueur a sa piste et son bateau. |
| Création libre par les joueurs | Non | Construction du zoo masquée en sortie (`ZOO_TABS_ADVANCED = false`). |
| Sujets sensibles, IA, partage de médias, flux continu | Non | |

## 6. Appareils, joueurs, accès

- **Appareils** : téléphone, tablette, ordinateur, console (Xbox, PlayStation), **manette prise en charge** (`PadNav.lua`, navigation testée par mocks seulement : à vérifier en vrai avant de cocher console). VR : **non** (non conçu).
- **Nombre maximal de joueurs par serveur** : **1** (décision de l'utilisateur : chaque joueur a son propre monde, un serveur par joueur ; pas de social, un ami ne peut pas rejoindre la partie). Le code fonctionne déjà avec un seul joueur.
- **Accès** : **PRIVÉ** aujourd'hui. Passage en public uniquement sur ordre explicite de l'utilisateur « publie en live ».

## 7. Politique d'achats (état réel relu le 2026-12-17)

Lecture seule faite par l'assistant : `GET apis.roblox.com/game-passes/v1/game-passes/{id}/product-info` (passes) et `GET apis.roblox.com/developer-products/v2/universes/10776615016/developer-products/{id}/creator` (produits). Rien n'a été modifié. Colonne « Code » : `ShopCatalog.onSale` (Sale ≠ false). Prix : `PriceHint` du code, identique au prix lu sur Roblox pour les produits en vente.

<!-- PRODUITS -->
| Key | Type | Nom (code) | Id | PriceHint | Code | Plateforme (lue) |
|---|---|---|---|---|---|---|
| VIP | GamePass | VIP permanent | 2108156743 | 399 R$ | en vente | en vente |
| DoubleXP | GamePass | Double Saison | 2111070690 | 199 R$ | hors vente | **en vente** (nom « Double XP ») |
| DoubleZoo | GamePass | Double pièces du zoo | 2108198771 | 249 R$ | en vente | en vente |
| MountSlot | GamePass | Emplacement de monture supplémentaire | 2111012680 | 149 R$ | hors vente | hors vente |
| CustomPack | GamePass | Pack de personnalisation | 2109445720 | 149 R$ | hors vente | hors vente |
| DailyBonus | GamePass | Bonus de récompenses quotidiennes | 2109943625 | 99 R$ | hors vente | hors vente |
| SeasonPremium | GamePass | Pass saisonnier premium | 2110436759 | 499 R$ | hors vente | hors vente |
| CoinsStarter | DeveloperProduct | Pack débutant | 3740428272 | 99 R$ | en vente | en vente |
| CoinsExplorer | DeveloperProduct | Pack explorateur | 3740428274 | 299 R$ | en vente | en vente |
| Coins500 | DeveloperProduct | 500 pièces | 3740428281 | 29 R$ | en vente | en vente |
| Coins2500 | DeveloperProduct | 2 500 pièces | 3740428286 | 99 R$ | en vente | en vente |
| Coins10000 | DeveloperProduct | 10 000 pièces | 3740428289 | 299 R$ | en vente | en vente |
| Coins30000 | DeveloperProduct | 30 000 pièces | 3740428295 | 699 R$ | en vente | en vente |
| ZooPack | DeveloperProduct | Pack zoo premium | 3740428277 | 499 R$ | hors vente | **en vente** |
| Revive | DeveloperProduct | Seconde chance | 3740428299 | 45 R$ | en vente | en vente (nom « Revivre ») |
| SkinGold | DeveloperProduct | Skin doré | 3740428317 | 99 R$ | en vente | en vente |
| SkinNeon | DeveloperProduct | Skin néon | 3740428326 | 149 R$ | en vente | en vente |
| SkinCrystal | DeveloperProduct | Skin cristallin | 3740428331 | 199 R$ | en vente | en vente |
| MythicAnimal | DeveloperProduct | Teinte mythique | 3740428333 | 399 R$ | en vente | en vente |
| SkinPack3 | DeveloperProduct | Pack de 3 skins | 3740428340 | 299 R$ | en vente | en vente |
| BossClassique | DeveloperProduct | Lion ancestral classique | 3740428343 | 99 R$ | en vente | en vente |
| BossRare | DeveloperProduct | Lion ancestral rare | 3740428345 | 199 R$ | en vente | en vente |
| BossEpique | DeveloperProduct | Lion ancestral épique | 3740428351 | 299 R$ | en vente | en vente |
| BossLegendaire | DeveloperProduct | Lion ancestral légendaire | 3740428357 | 499 R$ | en vente | en vente |
| ZooRename | DeveloperProduct | Changement de nom du zoo | 3740428310 | 49 R$ | hors vente | **en vente** |
| MissionMule | DeveloperProduct | Mule de mission | 3741273028 | 799 R$ | en vente | **hors vente** |
| FirstRodeoPack | DeveloperProduct | Pack Premier Rodéo | 3741273029 | 349 R$ | en vente | **hors vente** |
<!-- FIN -->

**Écarts code / plateforme à trancher par l'utilisateur (aucun n'a été corrigé ici)** :
1. **Double XP / Double Saison (pass 2111070690)** : en vente sur Roblox (visible dans l'onglet Boutique de la page du jeu) alors que son effet est masqué dans le jeu (`SEASON_COUNTER = false`). Un joueur pourrait l'acheter sans effet visible : **à retirer de la vente avant le passage en public** (ou rendre le compteur de saison visible).
2. **Pack zoo premium et Changement de nom du zoo** : en vente sur Roblox, hors vente dans le code (`ZOO_TABS_ADVANCED = false`). Les produits développeur ne s'achètent que depuis le jeu, qui ne les propose pas : risque faible, mais à retirer de la vente pour la cohérence.
3. **Mule de mission et Pack Premier Rodéo** : hors vente sur Roblox, proposés par le code. L'invite d'achat échouera tant qu'ils restent hors vente : soit les mettre en vente (sur ordre « publie en live »), soit les passer `Sale = false` dans le code.
4. Les 4 passes sans effet livré (`MountSlot`, `CustomPack`, `DailyBonus`, `SeasonPremium`) : hors vente des deux côtés depuis le 2026-12-12. OK.

Règles tenues : les animaux, les îles et la progression restent gratuits ; un achat ne donne jamais de niveau ; aucun achat aléatoire ; confirmation avant tout achat de plus de 100 R$ (`ShopCatalog.CONFIRM_ABOVE`).

## 7b. Noms et descriptions de vente (FR et EN), relus le 2026-12-17

Source : `ShopCatalog.lua` (noms et `Perks` affichés en jeu) ; chiffres relus dans `Grant`, `Entitlements.lua`, `Revive.lua`, `MissionBoard.lua`, `ZooData.Products`. Aucun prix, Id ni état de vente modifié. Les noms et descriptions **côté Roblox** (Creator Hub) ne sont pas changés ici : à copier par l'utilisateur. Une description de vente dit ce que le joueur reçoit, rien d'autre : pas de hasard, pas d'urgence, aucune promesse de contenu à venir. Les lignes « pas encore livré » concernent des passes **hors vente**.

Images : `publication/images/produits/<Key>.png` (512×512, ids d'assets dans `ids_produits.json`, non associées aux produits).

| Key | Nom FR | Description FR | Name EN | Description EN |
|---|---|---|---|---|
| VIP | VIP permanent | +5 % de pièces gagnées en course, pour toujours. | Permanent VIP | +5% coins earned in runs, forever. |
| DoubleXP | Double Saison | Points de saison ×2 sur la piste de saison (cosmétique). Hors vente dans le jeu. | Double Season | Season points ×2 on the season track (cosmetic). Not sold in game. |
| DoubleZoo | Double pièces du zoo | ×2 sur les pièces que ton zoo te rapporte à l’encaissement. Permanent, un seul achat. | Double zoo coins | ×2 on the coins your zoo pays out when you collect. Permanent, one purchase. |
| MountSlot | Emplacement de monture supplémentaire | Hors vente : l’avantage n’existe pas encore. | Extra mount slot | Not for sale: the perk does not exist yet. |
| CustomPack | Pack de personnalisation | Hors vente : l’avantage n’existe pas encore. | Customization pack | Not for sale: the perk does not exist yet. |
| DailyBonus | Bonus de récompenses quotidiennes | Hors vente : l’avantage n’existe pas encore. | Daily rewards bonus | Not for sale: the perk does not exist yet. |
| SeasonPremium | Pass saisonnier premium | Hors vente : l’avantage n’existe pas encore. | Premium season pass | Not for sale: the perk does not exist yet. |
| CoinsStarter | Pack débutant | 2 500 pièces d’un coup. | Starter pack | 2,500 coins at once. |
| CoinsExplorer | Pack explorateur | 10 000 pièces d’un coup. | Explorer pack | 10,000 coins at once. |
| Coins500 | 500 pièces | 500 pièces, achat répétable. | 500 coins | 500 coins, can be bought again. |
| Coins2500 | 2 500 pièces | 2 500 pièces, achat répétable. | 2,500 coins | 2,500 coins, can be bought again. |
| Coins10000 | 10 000 pièces | 10 000 pièces, achat répétable. | 10,000 coins | 10,000 coins, can be bought again. |
| Coins30000 | 30 000 pièces | 30 000 pièces, achat répétable. | 30,000 coins | 30,000 coins, can be bought again. |
| ZooPack | Pack zoo premium | 2 fontaines, 4 arbres de cristal, 2 arches de glace, 1 sol doré, 1 porte dorée, 1 statue de dragon, 1 boutique photo. Cosmétique pur. Hors vente dans le jeu. | Premium zoo pack | 2 fountains, 4 crystal trees, 2 ice arches, 1 gold floor, 1 gold gate, 1 dragon statue, 1 photo shop. Cosmetic only. Not sold in game. |
| Revive | Seconde chance | Tu repars loin de l’obstacle, protégé 3 secondes. 3 par course au maximum, seconde chance en pièces comprise. | Second chance | You restart far from the obstacle, protected for 3 seconds. Up to 3 per run, coin second chance included. |
| SkinGold | Skin doré | 1 skin cosmétique doré, pour n’importe quelle espèce. Aucun effet de progression. | Gold skin | 1 gold cosmetic skin for any species. No progression effect. |
| SkinNeon | Skin néon | 1 skin cosmétique néon, pour n’importe quelle espèce. Aucun effet de progression. | Neon skin | 1 neon cosmetic skin for any species. No progression effect. |
| SkinCrystal | Skin cristallin | 1 skin cosmétique cristallin, pour n’importe quelle espèce. Aucun effet de progression. | Crystal skin | 1 crystal cosmetic skin for any species. No progression effect. |
| MythicAnimal | Teinte mythique | 1 skin cosmétique rose mythique, pour n’importe quelle espèce. Aucun effet de progression. | Mythic tint | 1 mythic pink cosmetic skin for any species. No progression effect. |
| SkinPack3 | Pack de 3 skins | Skin doré, skin néon et skin cristallin, tous trois fixes. Cosmétique, aucun effet de progression. | 3-skin pack | Gold skin, neon skin and crystal skin, always these three. Cosmetic, no progression effect. |
| BossClassique | Lion ancestral classique | Skin cosmétique pour le Lion. Aucun effet de progression. | Ancestral Lion, classic | Cosmetic skin for the Lion. No progression effect. |
| BossRare | Lion ancestral rare | Skin cosmétique bleu pour le Lion. Aucun effet de progression. | Ancestral Lion, rare | Blue cosmetic skin for the Lion. No progression effect. |
| BossEpique | Lion ancestral épique | Skin cosmétique violet pour le Lion. Aucun effet de progression. | Ancestral Lion, epic | Purple cosmetic skin for the Lion. No progression effect. |
| BossLegendaire | Lion ancestral légendaire | Skin cosmétique orange pour le Lion. Aucun effet de progression. | Ancestral Lion, legendary | Orange cosmetic skin for the Lion. No progression effect. |
| ZooRename | Changement de nom du zoo | 1 changement de nom pour ton zoo ; le nom est vérifié avant d’être appliqué. Hors vente dans le jeu. | Zoo rename | 1 name change for your zoo; the name is checked before it is applied. Not sold in game. |
| MissionMule | Mule de mission | Permanente : pièces des missions du jour et de la semaine ×2, 5 000 pièces au plus par récompense. | Mission mule | Permanent: coins from daily and weekly missions ×2, up to 5,000 coins per reward. |
| FirstRodeoPack | Pack Premier Rodéo | 10 000 pièces et 7 jours de Mule de mission (missions du jour et de la semaine ×2). Une seule fois par joueur, réservé aux 7 premiers jours du compte. | First Rodeo pack | 10,000 coins and 7 days of the Mission mule (daily and weekly missions ×2). Once per player, only in the first 7 days of the account. |

Points relevés à la relecture (aucun corrigé ici, décision de l’utilisateur) : les skins « boss » sont des apparences du Lion (le modèle du Lion ancestral n’a pas de FBX local : les images utilisent le lion de base recoloré, à remplacer par une capture du vrai boss) ; « Pack débutant » (99 R$) et « 2 500 pièces » (99 R$) donnent le même nombre de pièces, tout comme « Pack explorateur » et « 10 000 pièces » (299 R$) ; la Mule de mission du code annonçait aussi « missions sans délai de renouvellement », ce que `MissionBoard`/`MissionCycle` ne font pas : la promesse n’est plus écrite.

## 8. Texte de mise à jour (lancement)

FR (Creator Hub > Mises à jour, ou message du groupe) :

<!-- MAJ_FR -->
Lancement de WILD RUSH !
- Course sans fin : saute d'animal en animal et capture-les au lasso.
- Ton zoo sur un bateau volant : habitats, visiteurs et pièces.
- 5 îles, 25 niveaux, des boss et le Lion ancestral.
- Variantes de couleur de Commun à Légendaire.
- Missions, calendrier de 30 jours, coffre gratuit toutes les 4 heures et animal de la semaine.
<!-- FIN -->

EN :

<!-- MAJ_EN -->
WILD RUSH is live!
- Endless run: leap from animal to animal and catch them with your lasso.
- Your zoo on a flying boat: habitats, visitors and coins.
- 5 islands, 25 levels, bosses and the Ancestral Lion.
- Color variants from Common to Legendary.
- Missions, a 30-day calendar, a free chest every 4 hours and an animal of the week.
<!-- FIN -->

## 9. Fonctionnalités à mettre en avant (miniatures, réseaux, page du groupe)

<!-- POINTS_FORTS -->
- Saut libre et plongeon-lasso en plein vol, en vue de dessus
- Un zoo sur un bateau volant, un habitat par espèce capturée
- 5 îles et 25 niveaux, 3 boss par île, dont le Lion ancestral
- Variantes de couleur rares qui sortent plus souvent quand tu cours loin
- Missions du jour et de la semaine, calendrier de 30 jours
- Coffre gratuit toutes les 4 heures et animal de la semaine
- Jouable sur téléphone, tablette, ordinateur et manette
<!-- FIN -->

## 10. Mentions légales et prudence

- **Originalité** : aucune ressource d'un jeu existant n'est utilisée. Modèles 3D, icônes et logo fabriqués pour ce projet (Blender, `art/out/`) ; miniatures rendues à partir de ces modèles (`publication/images/`, voir `IMAGES.md`).
- **Polices** : celles de Roblox (FredokaOne, GothamBold), aucune police externe embarquée. Le logo « WILD RUSH » est un dessin en blocs du projet, pas une police.
- **Nom** : ne pas publier sous « Rodeo Stampede » (titre d'un jeu mobile existant). Ne citer aucun autre jeu dans le nom, la description, les miniatures ni les mises à jour.
- **Miniatures** : elles doivent représenter le vrai jeu (règle Roblox). Les rendus fournis utilisent les vrais modèles du jeu ; la vignette 05 (carte) est une composition stylisée : la remplacer par une capture réelle de la carte dès qu'elle est validée dans Studio. Pas de texte publicitaire (« gratuit », « -50 % ») sur les visuels.
- **Achats** : décrire exactement le contenu (déjà affiché avant achat dans le jeu). Aucune promesse de contenu futur dans la description.
- **Données** : aucune donnée personnelle collectée hors de Roblox ; sauvegarde par DataStore Roblox seulement.
