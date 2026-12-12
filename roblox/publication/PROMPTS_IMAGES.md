# Chipe-Œufs : prompts d'images et spécifications

Mis à jour le 2026-12-11. **Aucune image de ce document n'a été générée ni téléversée** : ce sont des prompts prêts à coller dans un générateur d'images, et des spécifications. Seul l'utilisateur peut téléverser dans le Creator Hub.

## 0. Style commun (à coller au début ou à la fin de CHAQUE prompt)

Direction artistique du projet : « Stylized Semi-Realistic », donc **semi-réaliste stylisé 3D à influence cartoon** (référence interne : `roblox/blender/STYLE.md` sur la branche `origin/claude/blender-chipe-oeufs` ; photos de référence de l'ambiance : `roblox/blender/refs/ref1_village.jpg` à `ref6_personnage.jpg`, présentes dans le dépôt). Formes arrondies, volumes simples, matériaux lisses à texture légère, palette unique : feuillage 3E8E44 / 5CB256, bois 6E4C2E / 96622C, pierre B0A082 / 8A8A92, or FFCD46, eau 4FA3D8, toits C46E50 / 8A3A2A / 5A6A8A.

```
semi-realistic stylized 3D render with cartoon influence, rounded chunky shapes, soft studio lighting, subtle rim light, clean smooth materials with light painterly texture, saturated but harmonious palette, friendly and polished mobile-game look, centered single subject, plain radial-burst colored background, no text, no letters, no numbers, no logo, no watermark
```

Règles communes :
- **Original** : ne copie ni ne mentionne aucun jeu existant (pas de « in the style of <jeu> », pas de personnage de licence, pas de pet reconnaissable d'un autre jeu). Créatures inventées à partir des espèces du bestiaire (voir `Bestiary.lua`).
- **Pas de texte** dans les images générées : les générateurs écrivent mal. Le titre éventuel se superpose ensuite dans un éditeur (police épaisse, ≥ 120 px sur 1920×1080). Évite aussi tout chiffre.
- **Pas de contenu de hasard payant** dans les visuels : aucune roue, aucun dé, aucune machine à sous, aucun point d'interrogation sur un œuf, aucun trèfle ni mot « chance » (voir l'incident des deux anciennes icônes, `LISTING.md` §3).
- **Honnêteté** : Roblox modère les images, elles doivent représenter le jeu. Remplace ou complète par de **vraies captures d'écran** (Studio, après tes tests) dès que possible. Marque les visuels illustrés comme tels si Roblox le demande.
- Tout téléversement passe par une vérification de Roblox (quelques minutes) ; exporte en PNG (icônes) ou PNG/JPG (miniatures), 8 bits, sRGB, sans transparence pour les miniatures.
- Prompt négatif conseillé : `text, letters, digits, watermark, logo, signature, blurry, low-resolution, photorealistic human faces, gore, blood, weapons pointed at viewer, real-brand characters, dice, roulette, clover, slot machine`.

## 1. Icône du jeu : 512×512

Spécification Roblox : carré 512×512 recommandé (minimum 150×150), PNG ou JPG, s'affiche en petit (jusqu'à ~100 px) : un sujet, silhouette lisible, fort contraste, aucune petite écriture.

Prompt :
```
Square game icon. A big cheerful speckled egg cracking open, a cute round fluffy golden-and-teal creature peeking out with big shiny eyes, a few golden sparkles, a small cartoon guard dog silhouette running in the far background on green grass, warm sunrise sky. Subject fills 70% of the frame, bold readable silhouette. semi-realistic stylized 3D render with cartoon influence, rounded chunky shapes, soft studio lighting, subtle rim light, clean smooth materials with light painterly texture, saturated but harmonious palette, friendly and polished mobile-game look, centered single subject, plain radial-burst colored background, no text, no letters, no numbers, no logo, no watermark
```
Fichier cible : `roblox/publication/art/v2/icon_512.png` (le dossier `v2/` n'existe pas encore : à créer avec les images générées).

## 2. Miniatures : 5 × 1920×1080

Spécification : 16:9, **1920×1080** (minimum accepté 1280×720), PNG ou JPG ≤ 4 Mo recommandé. La première miniature est la plus vue. Garde les bords sûrs (80 px) libres de sujets importants ; laisse un tiers de l'image calme si tu ajoutes un titre.

| # | Fichier | Sujet | Prompt |
|---|---|---|---|
| 1 | `thumb_1_hero_1920x1080.png` | Héros : œuf, gardien, créature | `Wide cinematic shot, 16:9. A young player avatar in a green hoodie sneaking away holding a glowing speckled egg, a comic guard dog and a knight guard in a tower chasing behind with exclamation-mark alert bubbles, a village with round trees and a stone castle on a hill, golden hour light. Clear foreground subject on the left third, space on the right. semi-realistic stylized 3D render with cartoon influence, rounded chunky shapes, soft studio lighting, subtle rim light, clean smooth materials with light painterly texture, saturated but harmonious palette, friendly and polished mobile-game look, centered single subject, plain radial-burst colored background, no text, no letters, no numbers, no logo, no watermark` |
| 2 | `thumb_2_vol_1920x1080.png` | Le vol et les gardiens | `Wide 16:9 action scene. Two guards cutting off a player carrying an egg at a crossroads of a stone path, motion lines, a rope bridge and a river, tension but friendly cartoon tone, no violence, bright daylight. semi-realistic stylized 3D render with cartoon influence, rounded chunky shapes, soft studio lighting, subtle rim light, clean smooth materials with light painterly texture, saturated but harmonious palette, friendly and polished mobile-game look, centered single subject, plain radial-burst colored background, no text, no letters, no numbers, no logo, no watermark` |
| 3 | `thumb_3_pets_1920x1080.png` | Collection : famille de créatures | `Wide 16:9 lineup of nine different original stylized creatures in a meadow (a fluffy lion cub, a round blue penguin, a small green dragon, a unicorn foal, a space squid, an owl, a panda, a fox, a golden kraken), each with a soft glowing rarity-colored aura ranging from white to gold to rainbow, all clearly different silhouettes. semi-realistic stylized 3D render with cartoon influence, rounded chunky shapes, soft studio lighting, subtle rim light, clean smooth materials with light painterly texture, saturated but harmonious palette, friendly and polished mobile-game look, centered single subject, plain radial-burst colored background, no text, no letters, no numbers, no logo, no watermark` |
| 4 | `thumb_4_combat_1920x1080.png` | Combat et arène | `Wide 16:9 arena scene. Two cute armored pets facing each other on a sand colosseum with colorful banners, elemental sparks (fire and ice) between them, a cheering crowd of tiny silhouettes, no blood, playful tone. semi-realistic stylized 3D render with cartoon influence, rounded chunky shapes, soft studio lighting, subtle rim light, clean smooth materials with light painterly texture, saturated but harmonious palette, friendly and polished mobile-game look, centered single subject, plain radial-burst colored background, no text, no letters, no numbers, no logo, no watermark` |
| 5 | `thumb_5_chateau_1920x1080.png` | Château et récompense | `Wide 16:9. The interior hall of a small stone castle with nine glass display pedestals, each holding a glowing creature, a warm golden light through arched windows, a treasure chest at the end. semi-realistic stylized 3D render with cartoon influence, rounded chunky shapes, soft studio lighting, subtle rim light, clean smooth materials with light painterly texture, saturated but harmonious palette, friendly and polished mobile-game look, centered single subject, plain radial-burst colored background, no text, no letters, no numbers, no logo, no watermark` |

Avertissement : le jeu actuel n'affiche pas encore de modèles v2 validés ni l'éclosion 3D en cours de développement : **ne fais pas de miniature qui promet un rendu que le jeu n'a pas.** Utilise l'illustration comme ambiance, puis remplace par des captures réelles.

## 3. Bannière

Roblox n'a pas d'emplacement « bannière » obligatoire pour une expérience (à vérifier dans le Creator Hub : les emplacements changent). Usage : réseaux sociaux, serveur Discord, groupe Roblox. Formats proposés :
- Bannière large **1920×1080** (réutilise la miniature 1) ;
- Bannière étroite **1500×500** (réseaux) : prompt `Ultra-wide 3:1 banner. A row of colorful speckled eggs on a wooden shelf along the bottom, a cheerful cracked egg with a creature peeking out at the right, left two-thirds empty sky gradient for a title, no text. semi-realistic stylized 3D render with cartoon influence, rounded chunky shapes, soft studio lighting, subtle rim light, clean smooth materials with light painterly texture, saturated but harmonious palette, friendly and polished mobile-game look, centered single subject, plain radial-burst colored background, no text, no letters, no numbers, no logo, no watermark`.

## 4. Icônes de passes et produits (46)

Spécification : **512×512** PNG, carré (Roblox accepte à partir de 150×150 ; vise 512 pour la netteté sur écran large). Une seule icône par achat, sujet centré, fond en « rayons » de couleur. Les icônes de créatures ne doivent pas promettre autre chose que le contenu exact vendu.

Fichiers existants à garder (cohérents, à relire) : `pass_coins2x_512.png`, `pass_fast_512.png`, `product_instanthatch_512.png`, `product_coinpack_512.png`.
Fichiers **à ne plus utiliser** : `pass_lucky_512.png`, `product_luckpotion_512.png` (trèfle et mot « CHANCE »).
Dossier cible des nouvelles : `roblox/publication/art/icons/<CléInterne>_512.png`.

| Clé | Type | Nom (voir `LISTING.md`) | Prix | Fichier | Motif / prompt (à faire suivre du style commun §0) |
|---|---|---|---|---|---|
| `CalendarCatchup` | Produit | Rattrapage du calendrier | 29 R$ | `icons/CalendarCatchup_512.png` | a tear-off calendar page with a glowing arrow looping back to a missed day, golden star, dominant color teal |
| `Collector` | Passe | Collectionneur | 249 R$ | `icons/Collector_512.png` | a cute open collector album with three tiny creature silhouettes on its pages and a small gold star, dominant color purple |
| `EggBagPlus` | Passe | Sac d'œufs +10 | 149 R$ | `icons/EggBagPlus_512.png` | a sturdy leather satchel overflowing with colorful decorated eggs, a small plus-shaped gold badge, dominant color orange |
| `ExtraSlots` | Passe | +4 emplacements | 249 R$ | `icons/ExtraSlots_512.png` | four empty round wooden egg nests in a 2x2 grid, a glowing plus-shaped gold badge, dominant color green |
| `InstantHatch` | Produit | Éclosion instantanée | 49 R$ | `product_instanthatch_512.png` | existant, garder : a cracked egg bursting open with a bright flash and a lightning bolt, a tiny fluffy chick emerging, dominant color yellow |
| `StreakRestore` | Produit | Sauvetage de série | 29 R$ | `icons/StreakRestore_512.png` | a flame with a heart-shaped bandage, rescuing a burning streak ember, dominant color orange-red |
| `VipBase` | Passe | Base VIP | 399 R$ | `icons/VipBase_512.png` | a small cozy house with a golden crown floating above its roof and two glowing egg shields, dominant color gold |
| `CoinPack` | Produit | Sac de pièces | 99 R$ | `product_coinpack_512.png` | existant, garder : a medium cloth sack spilling a pile of gold coins, dominant color gold |
| `CoinPackS` | Produit | Petit sac de pièces | 19 R$ | `icons/CoinPackS_512.png` | a small cloth pouch with a few gold coins beside it, dominant color gold |
| `Coins2x` | Passe | Revenus x2 | 199 R$ | `pass_coins2x_512.png` | existant, garder : a large gold coin with two smaller coins orbiting it and sparkles, dominant color gold |
| `ArenaTickets` | Produit | Ticket d'arène | 19 R$ | `icons/ArenaTickets_512.png` | a pair of crossed tickets with a small sword-and-shield stamp, dominant color red |
| `RemoteSteal` | Produit | Corbeau chipeur | 79 R$ | `icons/RemoteSteal_512.png` | a mischievous cartoon raven carrying a speckled egg in its claws mid-flight, dominant color dark blue |
| `RemoteStealPack` | Produit | 3 Corbeaux chipeurs | 199 R$ | `icons/RemoteStealPack_512.png` | three cartoon ravens in a V formation, the front one carrying an egg, dominant color dark blue |
| `Revive` | Produit | Relance immédiate | 49 R$ | `icons/Revive_512.png` | a glowing heart rising from a small cracked shield with green healing sparkles, dominant color green |
| `EmoteVictory1` | Produit | Pose de victoire 1 | 39 R$ | `icons/EmoteVictory1_512.png` | a cute round pet jumping with both arms raised, confetti, dominant color pink |
| `EmoteVictory2` | Produit | Pose de victoire 2 | 39 R$ | `icons/EmoteVictory2_512.png` | a cute round pet doing a victory spin, trailing stars, dominant color magenta |
| `EmoteVictory3` | Produit | Pose de victoire 3 | 39 R$ | `icons/EmoteVictory3_512.png` | a cute round pet striking a hero pose with a tiny cape, dominant color blue |
| `EmoteVictory4` | Produit | Pose de victoire 4 | 39 R$ | `icons/EmoteVictory4_512.png` | a cute round pet doing a happy dance, musical notes, dominant color yellow |
| `EmoteVictory5` | Produit | Pose de victoire 5 | 39 R$ | `icons/EmoteVictory5_512.png` | a cute round pet holding a small golden trophy overhead, dominant color gold |
| `EmoteVictory6` | Produit | Pose de victoire 6 | 39 R$ | `icons/EmoteVictory6_512.png` | a cute round pet flexing with sparkles and a shining star burst, dominant color orange |
| `EggDivine` | Produit | Œuf Divin | 6999 R$ | `icons/EggDivine_512.png` | a majestic pearl-white egg with golden angel wings and a halo, radiant light rays, dominant color pale gold |
| `EggExclusive` | Produit | Œuf Exclusif | 3499 R$ | `icons/EggExclusive_512.png` | a sleek black-and-white egg with a gold crown, exclusive collector feel, dominant color black and white |
| `EggR2` | Produit | Œuf Peu commun | 15 R$ | `icons/EggR2_512.png` | a pastel green speckled egg, dominant color green |
| `EggR3` | Produit | Œuf Rare | 25 R$ | `icons/EggR3_512.png` | a blue egg with small scale patterns, dominant color blue |
| `EggR4` | Produit | Œuf Épique | 49 R$ | `icons/EggR4_512.png` | a purple egg with gold veins, dominant color violet |
| `EggR5` | Produit | Œuf Légendaire | 99 R$ | `icons/EggR5_512.png` | a golden egg with a small crown shape on top, dominant color gold |
| `EggR7` | Produit | Œuf Ultra Rare | 799 R$ | `icons/EggR7_512.png` | a crystal egg with icy cyan facets, dominant color cyan |
| `EggSecret` | Produit | Œuf Secret | 1499 R$ | `icons/EggSecret_512.png` | a dark egg with a rainbow-pink shimmering outline and a keyhole, dominant color dark magenta |
| `ExclusiveEgg` | Produit | Œuf Mythique | 249 R$ | `icons/ExclusiveEgg_512.png` | a deep red egg with chain-like black bands and ember glow, dominant color crimson |
| `DoubleLuck` | Produit | Double pièces | 149 R$ | `icons/DoubleLuck_512.png` | two gold coins side by side with a bold "x2"-like double-coin symbol drawn as two stacked coins (no digits), dominant color gold |
| `Fast` | Passe | Éclosion rapide | 149 R$ | `pass_fast_512.png` | existant, garder : an egg with a small lightning bolt and speed lines, hatching quickly, dominant color yellow |
| `GoldenBelt` | Produit | Tapis doré | 99 R$ | `icons/GoldenBelt_512.png` | a short golden conveyor belt carrying three small eggs, golden sparkles, dominant color gold |
| `LuckPotion` | Produit | Potion de pièces | 99 R$ | `icons/LuckPotion_512.png` | a round flask of golden liquid with floating coins inside (no clover, no dice), dominant color gold |
| `LuckPotionMini` | Produit | Potion express | 29 R$ | `icons/LuckPotionMini_512.png` | a small vial of orange liquid with an hourglass shape cut in half, dominant color orange |
| `Lucky` | Passe | Revenus +10 % | 149 R$ | `icons/Lucky_512.png` | a gold coin with a green upward arrow and a few sparkles (no clover), dominant color green |
| `Lucky2` | Passe | Confort+ | 349 R$ | `icons/Lucky2_512.png` | a soft cushion-like star badge with a coin and a small clock, comfort feel, dominant color purple |
| `PrivateBelt` | Passe | Tapis privé | 299 R$ | `icons/PrivateBelt_512.png` | a tiny conveyor belt inside a cozy house corner carrying one small egg, dominant color teal |
| `ServerLuck` | Produit | Pluie de pièces pour tous | 129 R$ | `icons/ServerLuck_512.png` | a rain of gold coins falling from a cloud over several tiny silhouettes, dominant color blue |
| `Speed` | Passe | Vitesse +20 % | 149 R$ | `icons/Speed_512.png` | a winged sneaker with speed lines, dominant color cyan |
| `BundleLegend` | Produit | Pack Légende | 999 R$ | `icons/BundleLegend_512.png` | a lion, a tiger and a unicorn heads fanned out behind a glowing dragon egg, dominant color gold |
| `BundleRoyal` | Produit | Coffre royal | 1499 R$ | `icons/BundleRoyal_512.png` | an ornate royal chest overflowing with glowing eggs and a crown, dominant color royal purple |
| `BundleRoyalNoPass` | Produit | Coffre royal sans passe | 1100 R$ | `icons/BundleRoyalNoPass_512.png` | an ornate royal chest with eggs, no ticket, silver trim, dominant color royal blue |
| `StarterPack` | Produit | Pack de départ | 99 R$ | `icons/StarterPack_512.png` | a small wooden gift crate with three blue eggs and a coin pile, dominant color blue |
| `SeasonPremium` | Produit | Passe de combat premium | 399 R$ | `icons/SeasonPremium_512.png` | a shining ticket-shaped premium banner with a star and a crown, dominant color purple |
| `SeasonPremiumPlus` | Produit | Passe de combat + 10 paliers | 799 R$ | `icons/SeasonPremiumPlus_512.png` | a premium banner with a staircase of ten glowing steps rising, dominant color purple |
| `SeasonUpgradePlus` | Produit | Passe de combat + (suite) | 400 R$ | `icons/SeasonUpgradePlus_512.png` | a plain staircase of ten glowing steps with an upward arrow, dominant color blue |

Prompt type pour une icône : `Square game-pass icon. <motif de la table>. Dominant color <couleur>. ` suivi du style commun §0. Les 6 « Pose de victoire » doivent former une série reconnaissable (même pet rond, poses différentes).
Pour les œufs de rareté : la couleur de l'œuf reprend `Config.TIERS` (Commun gris-blanc, Peu commun vert, Rare bleu, Épique violet, Légendaire or, Mythique rouge, Ultra Rare cyan, Secret rose sur noir, Exclusif noir et blanc, Divin or pâle ailé).

## 5. Checklist de téléversement 🖱️ (utilisateur)

Rien de ceci n'est fait. Chemins du Creator Hub (peuvent bouger) : https://create.roblox.com → Creations → ton expérience.

- [ ] **Icône du jeu 512×512** : Configure > **Basic Settings** (ou Settings > Icon) > Icon > Upload.
- [ ] **Miniatures 1920×1080 (jusqu'à 10)** : Configure > Basic Settings > **Thumbnails** > Add. Ordre : 1 = hero, puis 2, 3, 4, 5 ; ajoute 2 à 3 vraies captures d'écran après ton playtest. Chaque image passe en modération.
- [ ] **Icône de chaque passe (10)** : Monetization > **Passes** > ouvre la passe > Icon > Upload (512×512).
- [ ] **Icône de chaque produit développeur (36)** : Monetization > **Developer Products** > ouvre le produit > Icon (selon le Creator Hub actuel) > Upload.
- [ ] **Bannière / réseaux** : groupe Roblox (icône + bannière du groupe), Discord ou autre : hors expérience.
- [ ] Vérifier que **aucune** ancienne icône « chance » (`pass_lucky_512.png`, `product_luckpotion_512.png`) n'est encore attachée à « Revenus +10 % » et « Potion de pièces ».
- [ ] Les captures d'écran réelles : Studio, Test > Clients and Servers, Windows : Win+Maj+S ; hors événements « secrets » spoilers.
