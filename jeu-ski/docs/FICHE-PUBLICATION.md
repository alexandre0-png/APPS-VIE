# Ski & Snow Battle : fiche de publication

Matériel de présentation à copier-coller dans le Creator Hub. **Rien n'est publié en public.** L'expérience « jeu neige » (univers 10785783231, lieu 89525919353800) est privée, version 4 du lieu publiée en privé. Le contenu décrit ci-dessous existe dans le code (vérifié le 2026-12-17) mais **rien n'a été testé dans Studio** : relire chaque promesse après votre test, et retirer ce qui ne fonctionne pas.

## 1. Identité
- **Titre** (50 caractères max) : `Ski & Snow Battle` (17). Variante : `Ski & Snow Battle : Glisse, Tricks, Courses`.
- **Genre** : Sports (alternative : Adventure). **Appareils** : Ordinateur, Téléphone, Tablette ; Console seulement après un test manette.
- **Langues prévues** : fr, en, es, de, pt, it (celles du jeu, `Config/Locale`).
- **Mots-clés** : ski, snowboard, neige, freestyle, course, montagne, tricks, bataille de boules de neige.
- **Public** : tout public, sans hasard payant. Questionnaire d'âge à remplir par vous (voir `A_FAIRE_UTILISATEUR.md`).

## 2. Descriptions courtes (~140 caractères)
- **FR** : `Dévale 18 pistes alpines, enchaîne tricks et grinds, défie tes amis en course et en bataille de neige. Aucun achat ne donne d'avantage.`
- **EN** : `Carve 18 alpine runs, land tricks and grinds, race your friends and fight snowball battles. No purchase gives any advantage.`
- **ES** : `Baja 18 pistas alpinas, encadena trucos y grinds, compite con tus amigos y lucha en batallas de nieve. Ninguna compra da ventaja.`
- **DE** : `Fahre 18 Alpenpisten, zeige Tricks und Grinds, fordere Freunde im Rennen und in Schneeballschlachten heraus. Kein Kauf bringt Vorteile.`
- **PT** : `Desça 18 pistas alpinas, faça manobras e grinds, desafie amigos em corridas e batalhas de neve. Nenhuma compra dá vantagem.`
- **IT** : `Scendi 18 piste alpine, fai trick e grind, sfida gli amici in gara e nelle battaglie di neve. Nessun acquisto dà vantaggi.`

## 3. Description longue (1000 caractères max)

**FR** (≈ 900 caractères) :
```
⛷️ Bienvenue à Ski & Snow Battle !

Une grande station alpine, des remontées, un village vivant et 18 pistes à dévaler : vertes, bleues, rouges, noires et deux couloirs freeride.

🏂 Glisse en ski ou snowboard : carving, dérapage, poudreuse, glace
🤸 Freestyle : sauts, vrilles, backflips, frontflips, grabs, rails et boîtes, combos avec score en direct
🏁 Courses chronométrées avec portillon de départ, temps intermédiaires et podium
❄️ Batailles de boules de neige en arène
🎿 Missions du jour, saison de 50 paliers, événements du week-end, 20 succès
🌅 Jour, nuit, coucher de soleil, brouillard et tempêtes de neige
🛍️ Équipement et tenues à personnaliser

Aucun achat Robux ne donne de vitesse ni d'avantage en course : seulement du confort et du cosmétique. Joue sur téléphone, tablette ou ordinateur.
```

**EN** (≈ 880 characters) :
```
⛷️ Welcome to Ski & Snow Battle!

A big alpine resort with lifts, a living village and 18 runs to ride: green, blue, red, black and two freeride couloirs.

🏂 Ski or snowboard: carving, skidding, powder, ice
🤸 Freestyle: jumps, spins, backflips, frontflips, grabs, rails and boxes, live-scoring combos
🏁 Timed races with a start gate, split times and a podium
❄️ Snowball battles in an arena
🎿 Daily missions, a 50-tier season, weekend events, 20 achievements
🌅 Day, night, sunset, fog and snowstorms
🛍️ Gear and outfits to customise

No Robux purchase gives speed or any race advantage: only comfort and cosmetics. Play on phone, tablet or PC.
```

**ES / DE / PT / IT** : même structure ; à traduire depuis le FR à partir de la section 2 (les clés de ton sont déjà dans `Config/Locale*.luau`). Je les rédige sur demande une fois le contenu validé après votre test, pour ne pas traduire des promesses non confirmées.

## 4. Achats (cohérents avec `Config/Products`, tous cosmétiques ou confort)
| Produit | Type | Prix R$ |
|---|---|---|
| Station VIP | Passe | 299 |
| Double progression (hors classements, courses, freestyle, batailles) | Passe | 299 |
| Season Pass Premium (récompenses cosmétiques) | Produit | 399 |
| Pack Départ (cosmétiques) | Produit | 99 |
| Pack Montagne (cosmétiques) | Produit | 249 |

## 5. Images à fournir
| Image | Taille exacte | Format | Où |
|---|---|---|---|
| **Icône de l'expérience** | **512 × 512** (carré, sans texte fin) | PNG ou JPG | Creator Hub > Settings > Icon. Fichier prêt : `jeu-ski/assets/art/game_icon.png` (rendu Blender + logo) |
| **Vignettes** (jusqu'à 10) | **1920 × 1080** (16:9, minimum accepté 1280 × 720) | PNG ou JPG | Creator Hub > Media > Thumbnails |
| Icônes des 5 achats | 512 × 512 | PNG | déjà téléversées (`assets/icones/`) |

Vignettes proposées (7) : 1. descente en poudreuse au coucher de soleil ; 2. freestyle : saut + score ; 3. course : portillon de départ, coureurs ; 4. village de nuit éclairé ; 5. bataille de neige dans l'arène ; 6. rail du snowpark ; 7. écran de boutique/équipement. **Les vignettes 2 à 7 doivent être des captures d'écran du jeu faites par vous dans Studio** (Roblox demande qu'une vignette représente l'expérience ; je ne peux pas capturer le moteur). Rendus Blender fournis pour les vues larges : `jeu-ski/assets/art/thumbs/` (1920 × 1080, quand le rendu est terminé : héros jour, coucher de soleil, nuit, piste).

Captures conseillées : 1920 × 1080, interface visible mais sans pop-up, ciel dégagé, trois joueurs si possible, pas de noms de joueurs réels.

## 6. Checklist avant ouverture au public (vous)
1. Tester la version 4 avec `docs/CHECKLIST-TEST-STUDIO.md`.
2. Questionnaire d'âge, identité, paiements (`A_FAIRE_UTILISATEUR.md`).
3. Icône + au moins 3 vignettes, titre, description, genre, appareils.
4. Creator Hub : passer l'expérience en **Public** (l'API ne le fait pas).
5. Décider de la date : toute mise en public se fait sur votre phrase explicite.
