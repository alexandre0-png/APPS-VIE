# Jeu 2 Rodéo : nettoyage client pour la sortie basique

Branche `claude/jeu2-nettoyage-client`. Tout est du **masquage côté client** : le serveur, les sauvegardes et les produits ne changent pas. Seule exception serveur : l'offre « Continuer ? » dure 10 s au lieu de 25 s (`REVIVE_OFFER_SECONDS`, une ligne).

## Ce qui est masqué, et comment le rallumer

Un seul fichier : `jeu-2-rodeo/src/ReplicatedStorage/WildRush/Launch.lua`. Pour rallumer une fonction, passez son drapeau à `true`. Aucune autre ligne de code n'est à modifier.

| Drapeau | Par défaut | Effet quand il vaut `false` |
|---|---|---|
| `PHOTO` | false | Bouton PHOTO masqué en course, photos absentes de l'Album |
| `ANGER_BAR` | false | Jauge COLÈRE masquée (la secousse de la monture reste) |
| `SEASON_COUNTER` | false | Compteur SAISON masqué (bateau et course), ligne « points de saison » retirée de l'écran de fin |
| `TARGET_BANNER` | false | Bandeau « CIBLE / AUCUNE CIBLE » masqué (le surlignage jaune de l'animal reste). Ancien nom, inversé : `NO_TARGET_BANNER` |
| `DISCOVERY_ZOOM` | false | Plus de ralenti caméra à la découverte d'une espèce (un toast le remplace) |
| `ZOO_TABS_ADVANCED` | false | Le zoo garde 2 onglets, ZOO et HABITATS. Sont masqués : Calendrier, Construire, Boutique, le renommage, le style, les statistiques et la décoration |
| `MISSIONS_WEEKLY` | false | Onglet Hebdomadaires masqué |
| `ACHIEVEMENTS` | false | Onglet Succès masqué |
| `PURCHASE_BANNERS_IN_MISSIONS` | false | Bannières Mule et offre 7 jours masquées en tête des missions |
| `END_BUTTONS_EXTRA` | false | Écran de fin réduit à REJOUER et RETOUR AU ZOO (MONTURE et MON ZOO masqués) |
| `BOSS_LINE_PERMANENT` | false | Ligne boss affichée au bateau seulement quand le boss est débloqué ; sinon, on la trouve dans la carte |
| `SOON_ITEMS` | false | Articles « Bientôt », « Hors vente » et « Indisponible » masqués, ainsi que les zones « bientôt » du zoo |
| `PAUSE_BUTTON` | false | Bouton pause « II » masqué en course. Il n'ouvrait que le menu Roblox, et la course continuait côté serveur. À rallumer seulement avec une vraie pause serveur (voir plus bas) |
| `DIAGNOSTICS` | **true** | Si on le passe à false : RenderDiag, HubDiag et « CLIENT READY » coupés (à faire à la dernière publication) |

## Produits retirés de la vente (code seulement)

Ces produits portent `Sale = false` dans `ShopCatalog.lua`, parce que leur effet est masqué par un drapeau Launch. La boutique les affiche « hors vente » (ou les cache avec `SOON_ITEMS = false`) et le serveur ne propose pas l'achat. **Rien n'a été modifié sur la plateforme Roblox** : les produits y restent tels quels. Pour remettre un produit en vente, passer son drapeau à `true` **et** retirer sa ligne `Sale = false`.

| Produit | Clé | Prix indicatif | Drapeau dont dépend l'effet |
|---|---|---|---|
| Double Saison | `DoubleXP` | 199 R$ | `SEASON_COUNTER` |
| Pack zoo premium | `ZooPack` | 499 R$ | `ZOO_TABS_ADVANCED` (objets posables seulement dans CONSTRUIRE) |
| Changement de nom du zoo | `ZooRename` | 49 R$ | `ZOO_TABS_ADVANCED` (renommage dans la partie avancée du zoo) |

- La table `ShopCatalog.LaunchDeps` liste ces dépendances (avec `SeasonPremium` → `SEASON_COUNTER`, déjà hors vente). `tests/shoplaunch.luau` échoue si un produit en vente dépend d'un drapeau à `false`, ou si son texte annonce des points de saison, une décoration ou un renommage pendant que le drapeau correspondant est éteint.
- Pack Premier Rodéo : il reste en vente (pièces et Mule visibles). La ligne « décoration exclusive du zoo » n'apparaît que si `ZOO_TABS_ADVANCED` vaut `true`. Le décor est toujours livré dans l'inventaire du zoo.

## Pause

Décision : le bouton pause est **masqué** (`PAUSE_BUTTON = false`). Nous n'avons pas fait de vraie pause serveur. Il aurait fallu geler la course, la colère, le boss, la caméra et la seconde chance, puis reprendre avec un compte à rebours, sans aucun gain pendant le gel. Ce risque était trop grand sans test dans Studio. `tests/launchflags.luau` interdit de rallumer le drapeau tant que le serveur n'a pas de Remote `Pause`.

## Manette (PadNav)

Nouveau module : `StarterPlayerScripts/PadNav.lua`. Il n'agit que si le **dernier type d'entrée est une manette**.
- **Sélection automatique** (`GuiService.SelectedObject`) : JOUER au bateau, REJOUER à l'écran de fin, la seconde chance sur « Continuer ? », et le bouton principal de chaque panneau. Le bouton principal est un texte préféré (ENCAISSER, AMÉLIORER, ACHETER…) ou, à défaut, le bouton visible le plus haut ; ce n'est jamais une croix.
- **A** active le bouton sélectionné (comportement natif de Roblox).
- **B** ferme le panneau ouvert, ou refuse le revive (même demande que la croix).
- À la fermeture d'un panneau, la sélection précédente revient (par exemple le bouton ZOO).
- En course, la sélection est retirée : A redevient le saut.
- Souris, clavier et tactile ne voient aucune sélection.

## Tutoriel et aide (audit G)

- Pendant la course d'entraînement, « RATÉ : DE RETOUR EN SELLE » s'affiche dans la bulle. Le bonus de départ (des **pièces** pour la première amélioration) s'affiche 4 s au retour au zoo.
- Au premier chargement, le serveur annonce le départ automatique (`Hub.Tutorial = true`). Le hub reste masqué jusqu'à `RunStarted`, au plus 5 s ; PASSER reste disponible.
- Aide des premières courses : deux lignes de 60 caractères au plus, avec la règle réelle (« Retombe sur un animal : sinon tu perds »). La première vraie course de la session affiche aussi un rappel unique de 3 s : « Retombe sur un animal ! ».
- Vocabulaire : on écrit « plonger » pour l'action en vol, jamais « lasso ». Le bouton de fin s'appelle « RETOUR AU ZOO », comme le voile d'attente.
- Zoo en mode basique : DÉCORER est masqué, et les avertissements d'enclos ne renvoient plus à CONSTRUIRE ni aux allées. La carte n'affiche plus de « points de saison » quand `SEASON_COUNTER` vaut `false`.

## Autres changements (sans drapeau)

- **Course** : le HUD permanent affiche la distance (« 447 m ») et les pièces avec leur gain « (+3) ». Les événements n'apparaissent plus que dans un toast unique de 1,2 s au plus (nouvel animal, boss, réapparition). Le nom de la monture n'apparaît qu'une fois par capture.
- **Mobile** : un pouce posé sans bouger ne fait plus jamais sauter. Pour sauter, il faut glisser vers le haut (geste surtout vertical) ; un glisser en diagonale ne change pas de voie. En l'air, un **nouveau** toucher fait plonger, y compris avec un second doigt. Le seuil latéral passe à 36 px. Sur PC, le clic maintenu ne fait plus sauter.
- **Commandes** (audit F) : les commandes Roblox par défaut sont coupées en permanence, et la coupure est rejouée dès que PlayerModule a chargé. Perdre le focus de la fenêtre (Alt-Tab) remet tout à zéro. Le stick et la croix de la manette sont gérés séparément du clavier. La caméra reste en mode Scriptable même sans personnage. Les textes d'aide sont exacts pour chaque plateforme.
- **Bateau** : tout panneau ouvert masque la rangée de boutons, JOUER, le sélecteur de monture et la ligne boss ; ils reviennent à la fermeture. Il n'y a plus qu'un seul « MON ZOO » (ZooUI), qui permet aussi d'ouvrir les zones. Le bouton RETOUR AU ZOO affiche le voile « RETOUR AU ZOO… » pendant le chargement ; si le serveur ne répond pas sous 8 s, l'écran de fin revient. Une pastille sur MISSIONS signale une récompense à réclamer.
- **Textes** : tous les refus passent par une table unique, `ErrorText.lua`, et plus aucune raison brute n'est visible. Le jeu affiche « NOUVELLE ZONE : <nom français> » et le vrai nom du boss. Les nombres suivent un seul format : « 447 m », « 99 R$ », milliers séparés par une espace insécable, « × ». Les symboles ✔ ✕ ◀ ▶ ★ ♥ █ ⚠ et les emoji des boutons sont remplacés par du texte simple ou des formes dessinées.
- **Interface** : toutes les cibles tactiles font au moins 44 px et les textes au moins 14 px. PASSER est placé sous la pause et ne recouvre plus les pièces. Dans la boutique, le message de retour a sa propre ligne et ÉQUIPER est borné en largeur. L'écran de fin occupe presque tout l'écran en portrait.
- **Code** : `WildRushClient.client.lua` passe de 228 à 89 locales racine. Le code est réparti dans des modules : `UiKit`, `ReviveUI`, `EndScreenUI`, `HubPanel`, `BossHud`, `Controls`, `RaceFX`. L'ancien panneau zoo, le catalogue de l'ancien panneau boutique (l'équipement des skins est conservé dans HubPanel) et le handler mort « Missed » sont supprimés.

## Tests

Nouveaux fichiers : `errortext.luau` (raisons, messages serveur, drapeaux), `clientlocals.luau` (échoue au-delà de 170 locales racine), `hudsizes.luau` (5 écrans : tailles et chevauchements), ainsi que les gestes dans `ridefeel.luau` (cas « pouce immobile ≠ saut »).

Audit G : `shoplaunch.luau` (produits / drapeaux), `padnav.luau` (manette, objets factices). Ajouts dans `guide.luau` (aide, rappel), `launchflags.luau` (pause, TARGET_BANNER), `zoouimodel.luau`, `runtime.luau` (bulle RATÉ, bonus, hub masqué, DÉCORER, rappel), et `clientlocals.luau`, qui couvre aussi le serveur (échec au-delà de 180 ; 158 aujourd'hui).

**Vérifié seulement par des mocks** : PadNav (sélection, A, B, restauration) n'est testé qu'avec des objets factices. Dans `runtime.luau`, le banc n'a pas de GuiService, donc PadNav n'y est pas instancié. Son branchement au client n'est contrôlé que par lecture du source (contextes présents). Le comportement natif de A et B, le surlignage de sélection de Roblox et la non-interférence avec le saut à la manette restent à tester dans Studio avec une vraie manette. Même chose pour la bulle RATÉ, le bonus de départ et le masquage du hub, qui ne sont vérifiés que dans le faux runtime.

L'interface du client n'est vérifiée **que par le faux runtime** de `runtime.luau`, avec des mocks : panneaux, toasts, gestes et drapeaux. Le rendu réel, la police, le toucher réel et `GetGuiObjectsAtPosition` restent à tester dans Studio, puis sur téléphone.
