# Chipe-Œufs : kit de publication Roblox

Mis à jour le 2026-12-11 pour l'état réel du jeu (lots 8 à 18 : monétisation sans hasard payant, 46 achats, bestiaire de 91 espèces). Source du code : branche `claude/lucid-wozniak-o23lf0` (dernier commit de code `d691d33`, marqué « non vérifié : ne pas publier » par son auteur, voir les bloquants dans `CHECKLIST_PUBLICATION.md`).

**Rien n'est publié, rien n'a été testé dans Studio.** Je n'ai pas accès à ton compte Roblox : toutes les étapes marquées 🖱️ se font dans Studio ou le Creator Hub, en copiant-collant ce qui est ci-dessous.

Documents du kit :

| Quoi | Fichier |
|---|---|
| Étapes ordonnées de mise en ligne, bloquants | `roblox/publication/CHECKLIST_PUBLICATION.md` |
| Prompts d'images, tailles, où téléverser | `roblox/publication/PROMPTS_IMAGES.md` |
| Feuille de route des mises à jour | `roblox/publication/PLAN_MISES_A_JOUR.md` |
| Place à ouvrir dans Studio | `roblox/build/ChipeOeufs.rbxlx` (à régénérer : `python3 roblox/tools/build_place.py`) |
| Visuels existants (illustrations de marque, anciennes) | `roblox/publication/art/` (voir §3 : plusieurs sont obsolètes) |

## 1. Fiche du jeu (à copier-coller)

**Titre** (50 caractères max) : `Chipe-Œufs : Vole, Éclos, Combats !` (35 caractères). Variante courte : `Chipe-Œufs`.
Le titre précédent (« Vole des Œufs ! ») reste valable ; celui-ci annonce aussi l'éclosion et le combat, qui sont maintenant au cœur du jeu.

**Genre** : Adventure (alternative : Comedy). **Appareils** : Ordinateur, Téléphone, Tablette. **Console** : seulement après un test manette (menus et invites jamais testés à la manette). VR : décoché.

**Tags / mots-clés conseillés** (Creator Hub propose un nombre limité de genres ; le reste sert à la description et aux réseaux) : pets, œufs, collection, éclosion, aventure, combat de pets, coopération, farm, idle, francophone. À vérifier dans le Creator Hub : les tags libres disponibles changent ; ne coche que ce qu'il propose.

**Description courte** (accroche, ~140 caractères, pour les réseaux et la page de présentation) :

```
Vole des œufs à des gardiens rusés, fais-les éclore, collectionne 91 créatures et combats en arène. Tout achat Robux : contenu connu d'avance.
```

**Description FR** (1000 caractères max, vérifiée sur le code au 2026-12-11) :

```
🥚 Bienvenue dans Chipe-Œufs !

La Grande Couvée s'est brisée : reprends ses œufs, fais-les éclore et deviens Roi des Couvées !

🥚 Chipe des œufs gardés par des gardiens malins (ils te suivent, te coupent la route !) ou à d'autres joueurs
🐣 91 créatures, 10 raretés, tailles et mutations (Doré, Néon, Arc-en-ciel, Alien...)
📜 Une histoire en chapitres, 3 domaines à débloquer
⚔️ Entraîne tes pets, affronte des salles à pièges, l'arène et le Château
📚 Complète ta collection : bonus de revenus définitif
💰 Tes pets rapportent des pièces, et un peu de revenu continue quand tu pars (30 min max)
🎯 Missions du jour, calendrier de 30 jours, saison, énigmes des runes
♻️ Renais pour des bonus permanents

Attention : un œuf posé dans ta base n'est protégé que quelques secondes, puis un autre joueur peut te le voler !

💎 Boutique honnête : aucun achat Robux n'est un tirage au sort. Tu vois la créature, le contenu et le prix AVANT de payer. Les œufs gratuits (vol, missions, événements) restent surprise, avec leurs probabilités affichées dans le menu Plus.
```

**Description EN** (même contenu) :

```
🥚 Welcome to Chipe-Œufs!

The Great Clutch is shattered: take its eggs back, hatch them and become King of Clutches!

🥚 Steal eggs from clever guards (they chase you and cut you off!) or from other players
🐣 91 creatures, 10 rarities, sizes and mutations (Gold, Neon, Rainbow, Alien...)
📜 A chaptered story, 3 domains to unlock
⚔️ Train your pets, take on trap rooms, the arena and the Castle
📚 Complete your collection: permanent income bonus
💰 Your pets earn coins, and a little income keeps coming while you're away (30 min max)
🎯 Daily missions, 30-day calendar, season, rune riddles
♻️ Rebirth for permanent bonuses

Careful: an egg placed in your base is only protected for a few seconds, then another player can steal it!

💎 Honest shop: no Robux purchase is a random draw. You see the creature, the contents and the price BEFORE paying. Free eggs (stealing, missions, events) stay a surprise, with drop rates shown in the Plus menu.
```

**Ce que la description ne dit volontairement pas** (à ne pas ajouter tant que ce n'est pas vérifié en Studio) : « tapis », « mini-carte », « éclosion 3D », musique, classé en direct, vitrines : voir §6.

**Serveurs** : Max Players = **5** pour le lieu de jeu (`Config.PLOT_COUNT` = `Config.Game.MaxPlayers` = 5) ; le hub est un lieu à part (Max Players plus élevé, par exemple 30). Avatar : R15. Serveurs privés : désactivés au lancement.

## 2. Classification d'âge (questionnaire de maturité) 🖱️

Seul le créateur peut répondre (Creator Hub → expérience → Settings → Maturity & compliance). Je n'ai pas le texte exact du formulaire actuel (il change) : voici les réponses **conformes au code**, à adapter à la formulation du jour. Réponds honnêtement ; une réponse sous-évaluée peut faire retirer le jeu.

| Sujet | Réponse | Pourquoi (vérifié dans le code / la doc) |
|---|---|---|
| Violence | Légère, de dessin animé, fantastique | Combats pet contre pet, pièges de salles du Château, gardiens qui étourdissent ; pas de sang, pas de mort d'humain. |
| Sang / gore | Aucun | Aucun effet de sang. |
| Peur | Aucune ou très légère | Gardiens et chiens de dessin animé, alerte « ❗ » ; créatures sombres (Faucheur, Dragon squelette, Wendigo) au rendu stylisé : relis leur rendu en Studio avant de répondre « aucune ». |
| Humour grossier, langage, alcool, drogues, romance | Aucun | Aucun contenu de ce type. |
| Jeu d'argent simulé / hasard | **Aucun hasard payant.** Hasard gratuit seulement (éclosion d'œufs gagnés) | Décision `audit/D_DECISIONS_UTILISATEUR.md` §2 et lot 18 : chaque achat a un contenu connu avant paiement (`contents` renseigné, `random = false`, test d'énumération `tests/lot18.luau`). Aucune roue, relance ni coffre payant. |
| Objets aléatoires payants (« paid random items ») | **Non** | Idem. Les œufs payants sont à créature choisie ; le Coffre royal / Pack Légende listent leur contenu exact. À re-confirmer par un `grep` des produits avant de cocher (voir CHECKLIST, étape 3). |
| Échange entre joueurs (trading), dons | **Absent** | Aucun échange ni don joueur à joueur dans le code (relu 2026-12-11). Seuls existent : échange avec des PNJ (Pip, Nora) contre un doublon et des pièces ; vol d'œufs entre joueurs. Si tu ajoutes un échange plus tard, il faudra changer cette réponse et l'étiquette de l'expérience. |
| Interaction entre joueurs / « conflit » | **Oui, modérée** | Vol d'œufs entre joueurs (mécanique centrale), duels locaux, classé. Aucune attaque sur le joueur lui-même. Le produit « Corbeau chipeur » vole un œuf en incubation à un joueur : voir §5 (risque de plainte « pay-to-grief »). |
| Discussion en ligne (chat) | Chat Roblox standard seulement | Aucun chat maison ni contenu généré par les joueurs. À confirmer : `Config.Showcase` (vitrines avec nom saisi) est désactivé (`enabled = false`). |
| Voix, caméra | Non | Aucune fonction vocale. |
| Achats intégrés | **Oui** : 10 passes + 36 produits développeur | Voir §4. |
| Classement attendu | Probablement tout public / 9+ (à lire dans le résultat du questionnaire) | Je ne peux pas prédire la décision de Roblox. |

## 3. Visuels 🖱️

Voir `PROMPTS_IMAGES.md` pour les prompts, tailles et le chemin dans le Creator Hub.

**Les visuels déjà dans `art/` datent de l'ancienne version (6 raretés, 18 pets, « chance »).** Statut :
- `icon_512.png` et `thumb_1..4` : illustrations de marque, à remplacer par de vraies captures et les nouveaux visuels (91 créatures, 10 raretés).
- `pass_lucky_512.png` (trèfle « +10% ») et `product_luckpotion_512.png` (fiole « CHANCE ») : **à NE PLUS UTILISER.** Ils montrent un trèfle et le mot « CHANCE », alors que ces achats sont devenus « Revenus +10 % » et « Potion de pièces » sans aucun effet sur le contenu des œufs. Le document `audit/E_PRODUITS_A_RENOMMER.md` dit « icônes inchangées (aucune ne montre de dé ni de roue) » : c'est exact pour les dés, **mais ces deux icônes parlent de chance** et contredisent la vitrine. À remplacer (prompts fournis).
- `pass_coins2x_512.png`, `pass_fast_512.png`, `product_instanthatch_512.png`, `product_coinpack_512.png` : cohérents avec les noms actuels (relire avant de les garder).

## 4. Achats intégrés : 46 (10 passes + 36 produits) 🖱️

Creator Hub → expérience → **Monetization** (Passes / Developer Products). **Les 46 ID existent déjà** dans `roblox/src/ReplicatedStorage/Config.lua` (créés par l'utilisateur lors des lots précédents) : il s'agit de **renommer** chaque achat avec les noms et descriptions ci-dessous (identiques à `audit/E_PRODUITS_A_RENOMMER.md`, généré depuis `Config.lua` / `ShopInfo.lua`). Ids, prix et clés internes ne changent pas. Limites : nom ≤ 50 caractères, description ≤ 1000. Roblox prélève 30 %. Je ne peux pas vérifier que les ID existent encore sur ton compte.

Colonne Icône : fichier à téléverser (512×512). Les 4 premiers existent dans `art/` ; les autres sont à produire (`PROMPTS_IMAGES.md` §5, dossier `art/icons/`, **non créé**). Un achat sans icône est autorisé par Roblox mais pénalise la vitrine.


### Base et confort (7)

| Type | ID | Nom | Description à coller | Prix | Icône |
|---|---|---|---|---|---|
| Produit | 3736695392 | Rattrapage du calendrier | Rattrape UN jour manqué du calendrier de 30 jours : tu en choisis le jour, la récompense est celle affichée sur la carte. | 29 R$ | `icons/CalendarCatchup_512.png` |
| Passe | 2099556764 | Collectionneur | Un pet suiveur de plus (4 au lieu de 3), des indices de silhouette dans la collection. | 249 R$ | `icons/Collector_512.png` |
| Passe | 2099454839 | Sac d'œufs +10 | Ton sac d'œufs passe de 10 à 20 places, pour toujours. | 149 R$ | `icons/EggBagPlus_512.png` |
| Passe | 2098181699 | +4 emplacements | 4 emplacements d'œufs en plus dans ta base, pour toujours (jusqu'à 20). | 249 R$ | `icons/ExtraSlots_512.png` |
| Produit | 3734229329 | Éclosion instantanée | Fait éclore tous tes œufs tout de suite. | 49 R$ | `product_instanthatch_512.png` |
| Produit | 3736703610 | Sauvetage de série | Sauve ta série de 7 jours quand elle est en danger (2 jours manqués). Le moyen gratuit : les 3 missions du jour. Aucun hasard. | 29 R$ | `icons/StreakRestore_512.png` |
| Passe | 2094209172 | Base VIP | Boucliers d'œufs x2 et bonus quotidien x2. | 399 R$ | `icons/VipBase_512.png` |

### Pièces (3)

| Type | ID | Nom | Description à coller | Prix | Icône |
|---|---|---|---|---|---|
| Produit | 3734229339 | Sac de pièces | Offre 20 minutes de revenus (minimum 5 000 pièces). | 99 R$ | `product_coinpack_512.png` |
| Produit | 3736703557 | Petit sac de pièces | Les revenus de 5 minutes de jeu (au moins 1 000 pièces). | 19 R$ | `icons/CoinPackS_512.png` |
| Passe | 2093291260 | Revenus x2 | Double tous tes revenus, pour toujours. | 199 R$ | `pass_coins2x_512.png` |

### Combat et vol (4)

| Type | ID | Nom | Description à coller | Prix | Icône |
|---|---|---|---|---|---|
| Produit | 3736703606 | Ticket d'arène | 5 combats de tour récompensés en plus, pour la journée UTC en cours. Aucune force n'est vendue. | 19 R$ | `icons/ArenaTickets_512.png` |
| Produit | 3736121232 | Corbeau chipeur | 1 jeton de vol à distance. Le corbeau tente de rapporter un œuf en incubation d'un joueur du serveur. La victime peut le chasser ; si ça échoue, ton jeton t'est rendu. | 79 R$ | `icons/RemoteSteal_512.png` |
| Produit | 3736121238 | 3 Corbeaux chipeurs | 3 jetons de vol à distance. | 199 R$ | `icons/RemoteStealPack_512.png` |
| Produit | 3734229323 | Relance immédiate | Au Château : repars aussitôt là où tu es tombé, pv rétablis, sans compter la défaite. Si l'offre a expiré : une Potion de pièces (revenus x2, 15 min) à la place. | 49 R$ | `icons/Revive_512.png` |

### Cosmétiques (6)

| Type | ID | Nom | Description à coller | Prix | Icône |
|---|---|---|---|---|---|
| Produit | 3736703619 | Pose de victoire 1 | Une pose jouée par ton personnage après une victoire. Purement visuelle. | 39 R$ | `icons/EmoteVictory1_512.png` |
| Produit | 3736703629 | Pose de victoire 2 | Une pose jouée par ton personnage après une victoire. Purement visuelle. | 39 R$ | `icons/EmoteVictory2_512.png` |
| Produit | 3736703634 | Pose de victoire 3 | Une pose jouée par ton personnage après une victoire. Purement visuelle. | 39 R$ | `icons/EmoteVictory3_512.png` |
| Produit | 3736703641 | Pose de victoire 4 | Une pose jouée par ton personnage après une victoire. Purement visuelle. | 39 R$ | `icons/EmoteVictory4_512.png` |
| Produit | 3736703649 | Pose de victoire 5 | Une pose jouée par ton personnage après une victoire. Purement visuelle. | 39 R$ | `icons/EmoteVictory5_512.png` |
| Produit | 3736703657 | Pose de victoire 6 | Une pose jouée par ton personnage après une victoire. Purement visuelle. | 39 R$ | `icons/EmoteVictory6_512.png` |

### Œufs à créature garantie (9)

| Type | ID | Nom | Description à coller | Prix | Icône |
|---|---|---|---|---|---|
| Produit | 3736452072 | Œuf Divin | Œuf Divin GARANTI : avant de payer, tu choisis la créature précise (liste de la rareté ou trois créatures du jour) ; tu reçois exactement celle-là, taille Normale, sans mutation, niveau 1. Rangé dans ta base, sinon ton sac, sinon le coffre de débordement (jamais perdu). Aucun bonus de combat. | 6999 R$ | `icons/EggDivine_512.png` |
| Produit | 3736452061 | Œuf Exclusif | Œuf Exclusif GARANTI : avant de payer, tu choisis la créature précise (liste de la rareté ou trois créatures du jour) ; tu reçois exactement celle-là, taille Normale, sans mutation, niveau 1. Rangé dans ta base, sinon ton sac, sinon le coffre de débordement (jamais perdu). Aucun bonus de combat. | 3499 R$ | `icons/EggExclusive_512.png` |
| Produit | 3736703563 | Œuf Peu commun | Œuf Peu commun GARANTI : avant de payer, tu choisis la créature précise (liste de la rareté ou trois créatures du jour) ; tu reçois exactement celle-là, taille Normale, sans mutation, niveau 1. Rangé dans ta base, sinon ton sac, sinon le coffre de débordement (jamais perdu). | 15 R$ | `icons/EggR2_512.png` |
| Produit | 3736703571 | Œuf Rare | Œuf Rare GARANTI : avant de payer, tu choisis la créature précise (liste de la rareté ou trois créatures du jour) ; tu reçois exactement celle-là, taille Normale, sans mutation, niveau 1. Rangé dans ta base, sinon ton sac, sinon le coffre de débordement (jamais perdu). | 25 R$ | `icons/EggR3_512.png` |
| Produit | 3736703588 | Œuf Épique | Œuf Épique GARANTI : avant de payer, tu choisis la créature précise (liste de la rareté ou trois créatures du jour) ; tu reçois exactement celle-là, taille Normale, sans mutation, niveau 1. Rangé dans ta base, sinon ton sac, sinon le coffre de débordement (jamais perdu). | 49 R$ | `icons/EggR4_512.png` |
| Produit | 3736703667 | Œuf Légendaire | Œuf Légendaire GARANTI : avant de payer, tu choisis la créature précise (liste de la rareté ou trois créatures du jour) ; tu reçois exactement celle-là, taille Normale, sans mutation, niveau 1. Rangé dans ta base, sinon ton sac, sinon le coffre de débordement (jamais perdu). | 99 R$ | `icons/EggR5_512.png` |
| Produit | 3736703695 | Œuf Ultra Rare | Œuf Ultra Rare GARANTI : avant de payer, tu choisis la créature précise (liste de la rareté ou trois créatures du jour) ; tu reçois exactement celle-là, taille Normale, sans mutation, niveau 1. Rangé dans ta base, sinon ton sac, sinon le coffre de débordement (jamais perdu). | 799 R$ | `icons/EggR7_512.png` |
| Produit | 3736452048 | Œuf Secret | Œuf Secret GARANTI : avant de payer, tu choisis la créature précise (liste de la rareté ou trois créatures du jour) ; tu reçois exactement celle-là, taille Normale, sans mutation, niveau 1. Rangé dans ta base, sinon ton sac, sinon le coffre de débordement (jamais perdu). Aucun bonus de combat. | 1499 R$ | `icons/EggSecret_512.png` |
| Produit | 3734229320 | Œuf Mythique | Œuf Mythique GARANTI : avant de payer, tu choisis la créature précise (liste de la rareté ou trois créatures du jour) ; tu reçois exactement celle-là, taille Normale, sans mutation, niveau 1. Rangé dans ta base, sinon ton sac, sinon le coffre de débordement (jamais perdu). | 249 R$ | `icons/ExclusiveEgg_512.png` |

### Boosts fixes (ex-« chance ») (10)

| Type | ID | Nom | Description à coller | Prix | Icône |
|---|---|---|---|---|---|
| Produit | 3736703673 | Double pièces | Revenus de pièces x2 pendant 30 min. Les durées s'ajoutent. | 149 R$ | `icons/DoubleLuck_512.png` |
| Passe | 2097173053 | Éclosion rapide | Les œufs éclosent 25% plus vite. | 149 R$ | `pass_fast_512.png` |
| Produit | 3736121227 | Tapis doré | 10 min : le tapis du marché livre un œuf toutes les 4 s au lieu de 5, pour tout le serveur (mêmes raretés que le tapis standard). Durées cumulables. | 99 R$ | `icons/GoldenBelt_512.png` |
| Produit | 3734229337 | Potion de pièces | Revenus de pièces x2 pendant 15 min. Les durées s'ajoutent. | 99 R$ | `icons/LuckPotion_512.png` |
| Produit | 3736703579 | Potion express | Tout de suite : le temps d'incubation restant de chacun de tes œufs est divisé par 2. | 29 R$ | `icons/LuckPotionMini_512.png` |
| Passe | 2093447290 | Revenus +10 % | Tes revenus de pièces augmentent de 10 %, pour toujours. Aucun effet sur le contenu des œufs. | 149 R$ | `icons/Lucky_512.png` |
| Passe | 2102045961 | Confort+ | Pour toujours : revenus de pièces +15 % et temps d'éclosion -10 %. Aucun effet sur le contenu des œufs. | 349 R$ | `icons/Lucky2_512.png` |
| Passe | 2098265697 | Tapis privé | Un petit tapis dans ta base : un œuf Peu commun toutes les 3 min tant que tu joues, avec sa créature GARANTIE du jour (affichée), 3 en attente au plus. | 299 R$ | `icons/PrivateBelt_512.png` |
| Produit | 3736121217 | Pluie de pièces pour tous | 10 min : revenus de pièces x1,5 pour TOUS les joueurs du serveur. Ton nom est remercié. Durées cumulables. | 129 R$ | `icons/ServerLuck_512.png` |
| Passe | 2092253306 | Vitesse +20 % | Cours 20 % plus vite, pour toujours. | 149 R$ | `icons/Speed_512.png` |

### Packs au contenu exact (4)

| Type | ID | Nom | Description à coller | Prix | Icône |
|---|---|---|---|---|---|
| Produit | 3736703706 | Pack Légende | 🐉 Wyrm astral (Ultra Rare), 🦁 Lion, 🐯 Tigre et 🦄 Licorne (Légendaires) garantis, et 60 min de Double pièces. | 999 R$ | `icons/BundleLegend_512.png` |
| Produit | 3736703714 | Coffre royal | 👽 Alien, 🦑 Calmar stellaire (Ultra Rares), 🐲 Dragon, 🦖 T-Rex, 🐙 Kraken (Mythiques) garantis et le passe de combat premium de la saison. | 1499 R$ | `icons/BundleRoyal_512.png` |
| Produit | 3736704205 | Coffre royal sans passe | Pour qui a déjà le passe premium : 👽 Alien, 🦑 Calmar stellaire, 🐲 Dragon, 🦖 T-Rex et 🐙 Kraken garantis. | 1100 R$ | `icons/BundleRoyalNoPass_512.png` |
| Produit | 3734229313 | Pack de départ | Une seule fois : 20 000 pièces, 3 œufs Rares garantis (🐱 Chat, 🐶 Chien, 🦊 Renard) et 15 min de Double pièces. | 99 R$ | `icons/StarterPack_512.png` |

### Passe de combat (3)

| Type | ID | Nom | Description à coller | Prix | Icône |
|---|---|---|---|---|---|
| Produit | 3736703683 | Passe de combat premium | La piste premium de la saison en cours (paliers déjà atteints crédités une fois ; chaque œuf de la piste contient une créature précise, affichée sur son palier). | 399 R$ | `icons/SeasonPremium_512.png` |
| Produit | 3736703689 | Passe de combat + 10 paliers | Le passe premium de la saison et 10 paliers tout de suite. | 799 R$ | `icons/SeasonPremiumPlus_512.png` |
| Produit | 3736704000 | Passe de combat + (suite) | Pour qui a déjà le premium de la saison : 10 paliers tout de suite. | 400 R$ | `icons/SeasonUpgradePlus_512.png` |

**Politique d'achats (à respecter, et à afficher dans la description si Roblox le demande)**
1. Aucun achat Robux n'est un tirage au sort : contenu et créature connus avant paiement, choix explicite, confirmation.
2. Œufs achetés : créature précise de rareté fixe (Normale, sans mutation, niveau 1), livraison base, puis sac, puis coffre de débordement (jamais perdue). Aucun bonus de combat vendu.
3. Aucune force de combat vendue : le Ticket d'arène donne des combats récompensés, pas de la puissance. Boosts de pièces fixes, sans effet sur le contenu des œufs.
4. Serveur : un crédit par reçu (`ProcessReceipt`), sélection stockée côté serveur avant l'invite d'achat, jamais confiance au client. (Relu et testé en simulation, jamais avec de vrais Robux ; test purchase Studio obligatoire, voir CHECKLIST.)
5. Les anciens noms (« Potion de chance », « Double chance », « Chance du serveur », « Chanceux ») doivent avoir disparu de la page Roblox : sinon la vitrine contredit le jeu.
6. Prix : conseillés tels quels dans la config, à ajuster. Les gros œufs (Divin 6 999 R$, Exclusif 3 499 R$) sont des prix assumés par la config : à relire avant lancement (risque de plainte de parents).

## 5. Texte de confidentialité et d'avertissement

À coller dans la description longue ou une section « À savoir » (Roblox n'impose pas de page de confidentialité pour un jeu sans collecte hors plateforme, mais autant être clair) :

```
Données : le jeu enregistre ta progression (pièces, créatures, réglages) grâce au système de sauvegarde de Roblox. Il ne collecte aucune donnée personnelle en dehors de Roblox, n'utilise pas de chat maison et n'a pas de publicité.
Jeu avec vol d'œufs entre joueurs : c'est un jeu, et un œuf volé n'est jamais perdu définitivement si tu protèges ta base. Sois fair-play.
Achats : tous les achats Robux sont facultatifs et à contenu connu d'avance. Aucun achat n'est un tirage au sort. Demande l'accord d'un parent avant d'acheter.
Probabilités des œufs gratuits : menu Plus > Probabilités.
```

Réserves honnêtes : « un œuf volé n'est jamais perdu définitivement » est à vérifier en jeu (la mort du voleur rend l'œuf à la victime ; le reste dépend des règles de vol non testées en Studio) : retire cette phrase si tu ne l'as pas vérifiée. L'événement analytique (`AnalyticsService`) existe dans le code ; reformule « aucune donnée personnelle » si tu l'actives en connaissance de cause.

## 6. Écarts entre la demande et le code (vérifiés le 2026-12-11)

| Point | Code réel (branche `claude/lucid-wozniak-o23lf0`) | Conséquence pour la fiche |
|---|---|---|
| « Pas de tapis » | **Le tapis existe encore** : tapis du marché, piste d'entraînement, `PrivateBelt` (« Tapis privé », passe 299 R$), `GoldenBelt` (« Tapis doré », produit 99 R$). | La description ne parle plus de tapis, mais les 2 achats « Tapis » sont dans la liste officielle des 46. Si le tapis doit disparaître, c'est un changement de code (hors de ce kit) et il faudra retirer / renommer ces 2 achats. **À trancher par toi.** |
| « Pas de minimap » | `Config.MINIMAP.enabled = true` (module `MiniMap`, bouton 🗺 côté client). | Non mentionnée dans la fiche. Si tu veux la retirer : `enabled = false` (changement de code). |
| Éclosion 3D | « en cours » : non présente comme fonctionnalité terminée. | Non annoncée. |
| Pitié | `Config.PITY_ENABLED = false` : désactivée. | L'ancienne ligne « Pitié » de la description est supprimée. |
| Bestiaire | 91 espèces dans le code ; modèles v2 désactivés (`petsV2Enabled = false`), sauf les 13 nouvelles espèces. | « 91 créatures » est exact ; leur aspect final n'a pas été vu. |
| Musique | `Config.MUSIC.tracks` vides : jeu muet côté musique. | Non annoncée. |
| Classé en direct | Désactivé (`Config.PVP_LIVE.enabled = false`). | Non annoncé. |
| Évolution, vitrines | `Config.EVOLUTION.enabled = false`, `Config.SHOWCASE.enabled = false`. | Non annoncées. |

## 7. Mises à jour ensuite

Voir `PLAN_MISES_A_JOUR.md`. Procédure : modifie le code, lance `python3 roblox/tools/check.py`, régénère la place (`build_place.py`), ouvre-la dans Studio, **File > Publish to Roblox**. Change `Config.BUILD` à chaque publication. Pour une mise à jour importante, utilise *Shut down servers* dans le Creator Hub.
