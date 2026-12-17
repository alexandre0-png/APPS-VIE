# Jeu 2 Rodéo : écritures (typographie et textes), 2026-12-16

Demande de l’utilisateur : « Améliore les écritures. » Deux volets : la **typographie** (police, tailles, contours, contraste) et les **textes** affichés (orthographe, typographie française, vocabulaire, concision). Branche `ecritures` (base 080e517). Tests : `tests/ecritures.luau`. Rien n’a été vu dans Studio : le rendu réel des polices reste à confirmer.

## A. Typographie

### Police choisie et pourquoi

| Rôle (`Theme.Font`) | Police Roblox | Usage |
|---|---|---|
| Title, Body, Button, Number | **FredokaOne** | titres, texte courant, boutons, compteurs, bulles du tutoriel, annonces « CAPTURÉ ! » |
| Small | **GothamBold** (Montserrat gras côté Roblox) | texte secondaire (couleur atténuée `TextMuted`), légendes, aides d’appareil |
| Label3D | **FredokaOne** | étiquettes 3D : NOUVEAU, noms de variantes, panneaux d’habitat, troupeau, « +12 » des caisses |
| Fallback | GothamBold | si un nom n’existe pas dans `Enum.Font` |

- **FredokaOne** : ronde, épaisse et joyeuse, proche du jeu de référence. La casse mixte reste lisible. Elle était déjà la police des menus : le changement ne surprend pas.
- **Couverture vérifiée** avec fontTools, sur la Fredoka de Google Fonts (famille qui a remplacé Fredoka One) et sur Montserrat :
  - présents : é è ê ë à â ç œ « » … ’ × · et l’espace insécable U+00A0 ;
  - **absents** : la fine insécable U+202F et les symboles → ✔ ✕ ◀ ▶ ★ ♥ █ ⚠ ≥.
  - Le code n’utilise donc que U+00A0. Le seul « → » encore affiché (aperçu d’amélioration du zoo) devient « revenu de X à Y » ; le test refuse → ✔ ★ ♥ dans les textes du joueur.
- **LuckiestGuy et Bangers écartées** : ce sont des capitales de bande dessinée, et leurs minuscules ne sont que des petites capitales. Les phrases accentuées y deviennent illisibles.
- **GothamBold pour le secondaire** : à 16 px, les « e » et « a » de la Fredoka se bouchent sous un contour sombre. La Montserrat a des lettres ouvertes. Le choix est automatique : tout texte de couleur `TextMuted` (MenuKit.text, UiKit.text) passe en police Small.
- **Chiffres** : les chiffres de la Fredoka ne sont pas tabulaires (le « 1 » vaut 0,38 em, les autres environ 0,55 em). `Theme.numberWidth(n, taille)` donne une boîte de largeur fixe, calculée sur le chiffre le plus large. Le test vérifie que « 1111 », « 8888 » et « 0000 » y tiennent.

### Centralisation

- `Theme.Font` est une table de rôles. Ce n’est plus une chaîne : `Enum.Font[Theme.Font]` a disparu, et un test l’interdit.
- `Theme.fontName(role)` donne le nom de la police d’un rôle.
- `UiKit.font(role)` et `MenuKit.font(role)` prévoient un repli sous pcall, ainsi que `FONT` et `FONT_SMALL`.
- Rôle appliqué selon l’élément :
  - HUD (`UiKit.hudText`) : rôle Number ;
  - boutons MenuKit : rôle Button ;
  - annonce de capture (RaceFX) : rôle Title ;
  - étiquettes 3D (BoatFactory, ModelFactory, NewBadge, FlightFX) : rôle Label3D ;
  - ShopUI, MissionsUI, TutorialUI, ZooUI et CrateUI : rôle Body.
- Il ne reste aucune police littérale hors des replis : un test le vérifie.

### Hiérarchie, tailles, contours

- `Theme.textSize` garde la même hiérarchie (Big ≥ Title > Body ≥ Small) et ne descend jamais sous 16 px. Le minimum de l’appareil reste à 18 px sur console (`UiKit.minText`, `MenuKit.minText`).
- Planchers relevés de 13 ou 14 px à 16 px :
  - bouton PASSER du tutoriel ;
  - libellé des pièces du HUD ;
  - boutons de fin de course ;
  - minuteur du coffre (mode étroit) ;
  - texte du boss (`HudLayout.BossTextSize`) ;
  - compteurs du HUD (`SmallSize`).
- **Exception documentée** : `SmallSize` reste à 14 px sous 380 px de hauteur d’écran (paysage minuscule, par exemple 640x360). Sinon la vue 3D centrale passe sous 12 % de la hauteur (test hublisible).
- Contours :
  - texte des menus : contour sombre opaque (inchangé) ;
  - étiquettes 3D : contour opaque, ou 0,35 pour le troupeau, au lieu de transparent ou 0,6.

### Contraste (mesuré, WCAG 2.x)

- `Theme.contrast(a, b)` calcule le contraste et `Theme.TextPairs` liste 14 paires de couleurs.
- Règle : un texte sans contour doit atteindre au moins 4,5 contre son fond. Un texte clair à contour opaque doit atteindre au moins 4,5 contre son contour, et 1,5 contre son fond.
- `TextMuted` passe de (206,218,230) à (224,232,240). L’ancienne valeur ne donnait que 4,4 sur le panneau bleu-gris clair.

| Paire | Rapport |
|---|---|
| Texte blanc sur panneau | 6,3 |
| Texte secondaire sur bandeau | 6,4 |
| Titre cyan sur bandeau | 7,4 |
| Texte sombre sur carte cyan | 11,1 |
| Texte sombre sur carte inactive | 4,9 |
| Boutons, HUD, guide (contre leur contour sombre) | 12,4 à 17,4 |

### Mesure de largeur des textes (tests de mise en page)

- L’ancien test supposait **0,52 em par caractère, fixe**. C’est trop large pour les minuscules et trop étroit pour les MAJUSCULES.
- Mesures de la Fredoka (graisse 600, en em) :

| Classe | Mesure | Valeur retenue (+6 %) |
|---|---|---|
| Minuscule | 0,53 | 0,56 |
| Majuscule | 0,63 | 0,67 |
| Chiffre | 0,38 à 0,58 | 0,58 |
| Espace | 0,24 | 0,26 |
| i l j . , : ; ! ’ | environ 0,22 | 0,30 |
| m w | 0,80 | 0,84 |

- La marge de 6 % couvre la Fredoka One, un peu plus grasse que la Fredoka mesurée, et le contour.
- La Montserrat (rôle Small) est environ 12 % plus large.
- `Theme.textEm` et `Theme.textWidth` appliquent ces valeurs. `tests/menusinterieur.luau` les utilise selon la police réelle de chaque étiquette. Les 1808 contrôles passent.

## B. Textes

### Glossaire (un terme par concept, `Strings.GLOSSARY`, vérifié sur toutes les chaînes du joueur)

| Concept | Terme retenu | Formes retirées |
|---|---|---|
| lieu de vie d’une espèce au zoo | **habitat** | enclos |
| une partie jouée | **course** | partie, exploration (sauf le nom propre de niveau « Exploration ») |
| monnaie | **pièces** | argent, pièces d’or, coins |
| obtenir un animal | **capturer** | dompter, apprivoiser |
| même animal, autre couleur | **variante** | pelage, variété |
| reprise après une chute | **seconde chance** (pièces) ; bouton Robux « REPRENDRE » | revive, réapparition |
| biome de progression | **île** | zone, monde (sauf le nom propre « Monde jurassique ») |
| étape d’une île | **niveau** (abrégé « Niv. ») | niveau d’exploration, Lv, Nv. |
| tâche à récompense | **mission** | quête, défi |
| collection d’espèces et de variantes | **album** | collection, dex |
| progression saisonnière | **points de saison** | XP |
| rareté (espèces ET variantes) | Commun(e) / Peu commun(e) / Rare / Épique / Légendaire | Normale / Insolite / Précieuse / Mythique |
| objet ramassé en course | **caisses de pièces** | caisses d’argent |

Le joueur est tutoyé partout. Les MAJUSCULES sont réservées aux boutons, aux titres et aux annonces courtes (6 mots au plus, vérifié).

### Typographie française

- `Strings.typo` (pur et idempotent) :
  - met l’espace insécable U+00A0 avant ; : ! ? », après « et entre un nombre et son unité (447 m, 50 %, 3 s, 2 h, 12 min) ;
  - remplace l’apostrophe droite par ’ entre deux lettres et « ... » par « … » ;
  - réduit les espaces doubles intérieurs à une seule.
- **Environ 400 chaînes sources** ont été réécrites par cette règle : tous les modules partagés et tous les écrans du client. Les modules techniques, les clés, les motifs Lua et les codes bruts ne sont pas touchés.
- **Messages du serveur** :
  - Ils restent bruts : c’est le protocole que lit `ErrorText`.
  - `ErrorText.serverMessage` compare d’abord le message sous sa forme brute (apostrophe droite, espaces normales), puis applique `Strings.typo` au texte affiché.
  - Les tables de raisons et les motifs n’ont donc pas eu à changer.
- `Strings.upper` met en majuscules les lettres accentuées, ce que `string.upper` de Luau ne fait pas. Il est appliqué à :
  - « NOUVELLE ÎLE : MONTAGNES GLACÉES » (avant : « GLACéES ») ;
  - la mort par le boss, les panneaux d’habitat du bateau et le troupeau ;
  - le HUD du boss, la boutique, le titre DÉCORER et l’annonce de rareté.
- `Strings.number` : milliers séparés par l’espace insécable (« 1 000 m »).
- `Strings.Button` : libellés de boutons répétés.

### Défauts réels trouvés en route

- **Calendrier** : `streakText:match("^[^·]*")` coupait « Série : 2 jours » après « Série ». La classe `[^·]` excluait l’octet commun du « · » et de l’espace insécable. Le texte est maintenant coupé au séparateur exact.
- **Strings.typo** : une classe `[;:!?»]` aurait eu le même défaut. « » » est traité à part.
- **Écran de fin** : l’icône de la ligne « caisses » dépendait du libellé exact. Le libellé et la clé d’icône ont été renommés ensemble.

### Les 30 textes les plus visibles réécrits (avant → après)

| # | Où | Avant | Après |
|---|---|---|---|
| 1 | « Continuer ? » | Continuer ? (espace normale) | Continuer ? (insécable : le « ? » ne passe jamais seul à la ligne) |
| 2 | Annonce d’île | NOUVELLE ZONE : MONTAGNES GLACéES | NOUVELLE ÎLE : MONTAGNES GLACÉES |
| 3 | Bulle tactile | Glisse en haut : sauter. Retombe sur un animal, sinon perdu. / Glisse : évite rochers, animaux · Touche en l'air : plonger | même sens, typographie française (’, insécables), 60 caractères par ligne au plus |
| 4 | Bulle PC | … sinon tu perds. / A / D : évite rochers, animaux … | … sinon tu perds. / A / D : évite rochers et animaux … |
| 5 | Guide du bateau (Missions) | Petits défis du jour : réclame la récompense. | Missions du jour : réclame ta récompense. |
| 6 | Guide (Pièces) | Ton argent. Le « + » ouvre la boutique. | Tes pièces. Le « + » ouvre la boutique. |
| 7 | Guide (Album) | Tous les animaux et leurs couleurs rares à trouver. | Tous les animaux et leurs variantes à trouver. |
| 8 | Guide (Coffre) | Des pièces gratuites toutes les 4 heures. Le point rouge dit qu'il est prêt. | Des pièces gratuites toutes les 4 h. Point rouge = coffre prêt. |
| 9 | Nouvelle variante | … Vois-la dans l'Album. | … Retrouve-la dans l’album. |
| 10 | Mission | Terminer 4 explorations | Terminer 4 courses |
| 11 | Mission | Capturer 2 animaux au pelage rare (Insolite ou mieux) | Capturer 2 variantes peu communes ou mieux |
| 12 | Mission | Ajouter 3 nouveaux pelages à la collection | Ajouter 3 variantes à l’album |
| 13 | Succès | Collectionner 15 pelages | Collectionner 15 variantes |
| 14 | Mission de course | 5 changements d'animaux sans mourir | Changer 5 fois de monture sans tomber |
| 15 | Mission de course | Capturer 5 animaux pendant une partie | Capturer 5 animaux en une course |
| 16 | Fiche d’espèce verrouillée | … (île Savane, niveau d'exploration 3, après 1000 m). | … (île Savane, niveau 3, dès 1 000 m). |
| 17 | Zoo | Enclos inaccessible : relie-le à l'entrée par une allée. | Habitat isolé : relie-le à l’entrée par une allée. |
| 18 | Zoo | 2 enclos non posé(s) : les visiteurs ne les voient pas. | 2 habitats pas encore posés : les visiteurs ne les voient pas. (accord réel) |
| 19 | Zoo | Coffre du zoo niveau 3 : plafond hors ligne 4 h 00 | Réserve hors ligne (niv. 3) : 4 h 00 au plus |
| 20 | Calendrier du zoo | Jour 12 sur 30 — renouvellement dans 18 jour(s). Les objets obtenus sont conservés. | Jour 12/30 : nouveau cycle dans 18 j. Tes objets restent à toi. |
| 21 | Habitat | Lv 4 / 9 ; Prochaine amélioration (Lv 4) : … | Niv. 4/9 ; Prochaine amélioration (niv. 4) : … |
| 22 | Panneau 3D d’habitat | BUFFLE  Nv.3 | BUFFLE · Niv. 3 |
| 23 | Fin de course | CAISSES D'ARGENT | CAISSES DE PIÈCES |
| 24 | Pastille du bateau | Sauvegarde indisponible : cette partie ne sera pas enregistrée | Sauvegarde indisponible : progression non enregistrée |
| 25 | « Continuer ? » (bouton Robux) | REVIVE | REPRENDRE |
| 26 | Carte | Récompense d'exploration : +50 pièces … par mission en partie | Récompense de course : +50 pièces … par mission de course |
| 27 | Carte | QUÊTES : NIVEAU 2 ; (+3 : TOUCHER POUR TOUT VOIR) | OBJECTIFS : NIVEAU 2 ; (+3 sur la carte) |
| 28 | Annonce de capture | CAPTURE MYTHIQUE ! | CAPTURE LÉGENDAIRE ! (une seule échelle de rareté) |
| 29 | Expulsion (verrou de session) | Ta session precedente est peut-etre encore ouverte … ta progression est protegee. | Ta session précédente est peut-être encore ouverte sur un autre serveur. Attends une minute puis reconnecte-toi : ta progression est protégée. |
| 30 | Course trop courte | Course trop courte : une exploration compte à partir de 150 m | Course trop courte : elle compte à partir de 150 m. |

Autres retouches :
- « Cet habitat est plein. » et « Cet habitat est déjà posé. » (refus) ;
- « Capture une espèce pour ouvrir son habitat. » (état vide) ;
- « 3/10 buffles capturés » (compteur d’habitat) ;
- « Horloge du serveur en retard » (plus de phrase entière en MAJUSCULES) ;
- « Ta piste n’a pas pu se charger : reconnecte-toi pour rejouer. » ;
- « Le boss faiblit : reste en selle pour le capturer ! » ;
- « Aucune décoration d’habitat : trouve-en à la boutique ou au calendrier. » ;
- « A : voir l’habitat » ;
- « Île Montagnes glacées » (zones du zoo) ;
- « Océan mystérieux » (au lieu de « Zone aquatique ») ;
- « île précédente fermée » ;
- capacité d’espèce : « +3 % de pièces en course ».

### Non modifié (volontairement)

- **Produits Robux** : noms, prix et descriptions publiques (`ShopCatalog.lua`), puces de contenu des produits (`ShopModel`, dont « 1 Revive en course ») et noms de skins (`Skins.lua`).
- **Clés techniques, identifiants et noms d’instances** : par exemple `Explorations`, `Collection`, `Perk_Lv`, `caisse_argent`.
- **Messages bruts du serveur** : ce sont des entrées du protocole `ErrorText`.
- **Journaux** : warn, print, error.
- **Validations internes** : Segments, Objectives, Profile, fin de Catalog et de Dex.

## Tests

`tests/ecritures.luau` (548 contrôles) :
- **A** :
  - les 7 rôles existent dans `Enum.Font` (base de réflexion de Lune) ;
  - toute police citée dans le code existe ;
  - plus d’ancien accès, plus de police littérale ;
  - contraste des 14 paires ;
  - tailles minimales sur 7 hauteurs et 5 écrans de HUD ;
  - hiérarchie ;
  - largeur estimée ;
  - compteurs à largeur fixe.
- **B** :
  - cas de `Strings.typo` et idempotence, nombre, majuscules, accord ;
  - boutons courts ;
  - messages du serveur normalisés (typographie, pas d’apostrophe droite, pas de « zone ») ;
  - sur toutes les chaînes du joueur extraites des sources (plus de 600, commentaires exclus) : typographie finale, pas de \n parasite, « … », pas de guillemets droits échappés, accents de 36 mots courants (joueur et serveur), glossaire, pas de phrase entière en MAJUSCULES, 130 caractères au plus ;
  - longueurs par type : refus de 60 caractères au plus avec point final, consignes d’appareil de 32 au plus, lignes de bulle de 60 au plus, cartes du guide de 80 au plus.

**Tests existants adaptés** : seulement les formulations, chaque changement est expliqué en commentaire. Aucun contrôle retiré ni affaibli.
- Les chaînes attendues ont reçu la typographie finale.
- Le vocabulaire a changé dans ces tests : courses, capturé, habitat, Niv., échelle de rareté, CAISSES DE PIÈCES, NOUVELLE ÎLE.
- Les messages bruts du serveur restent comparés bruts.
- `menusinterieur.luau` passe à la mesure par classe de caractère.

## À vérifier dans Studio

- Le rendu réel de FredokaOne et de GothamBold : accents, ’, « », espace insécable.
- Le texte secondaire en GothamBold : lisible et cohérent à côté de la Fredoka.
- Les largeurs réelles contre l’estimation `Theme.textEm`.
- Les étiquettes 3D à contour opaque.
