# Jeu 2 Rodéo : nettoyage client pour la sortie basique

Branche `claude/jeu2-nettoyage-client`. Tout est du **masquage côté client** : le serveur, les sauvegardes et les produits ne changent pas. Seule exception serveur : l'offre « Continuer ? » dure 10 s au lieu de 25 s (`REVIVE_OFFER_SECONDS`, une ligne).

## Ce qui est masqué, et comment le rallumer

Un seul fichier : `jeu-2-rodeo/src/ReplicatedStorage/WildRush/Launch.lua`. Pour rallumer une fonction, passez son drapeau à `true`. Aucune autre ligne de code n'est à modifier.

| Drapeau | Par défaut | Effet quand il vaut `false` |
|---|---|---|
| `PHOTO` | false | Bouton PHOTO masqué en course, photos absentes de l'Album |
| `ANGER_BAR` | false | Jauge COLÈRE masquée (la secousse de la monture reste) |
| `SEASON_COUNTER` | false | Compteur SAISON masqué (bateau et course), ligne « points de saison » retirée de l'écran de fin |
| `NO_TARGET_BANNER` | false | Bandeau « CIBLE / AUCUNE CIBLE » masqué (le surlignage jaune de l'animal reste) |
| `DISCOVERY_ZOOM` | false | Plus de ralenti caméra à la découverte d'une espèce (un toast le remplace) |
| `ZOO_TABS_ADVANCED` | false | Le zoo garde 2 onglets, ZOO et HABITATS. Sont masqués : Calendrier, Construire, Boutique, le renommage, le style, les statistiques et la décoration |
| `MISSIONS_WEEKLY` | false | Onglet Hebdomadaires masqué |
| `ACHIEVEMENTS` | false | Onglet Succès masqué |
| `PURCHASE_BANNERS_IN_MISSIONS` | false | Bannières Mule et offre 7 jours masquées en tête des missions |
| `END_BUTTONS_EXTRA` | false | Écran de fin réduit à REJOUER et HUB (MONTURE et MON ZOO masqués) |
| `BOSS_LINE_PERMANENT` | false | Ligne boss affichée au bateau seulement quand le boss est débloqué ; sinon, on la trouve dans la carte |
| `SOON_ITEMS` | false | Articles « Bientôt », « Hors vente » et « Indisponible » masqués, ainsi que les zones « bientôt » du zoo |
| `DIAGNOSTICS` | **true** | Si on le passe à false : RenderDiag, HubDiag et « CLIENT READY » coupés (à faire à la dernière publication) |

## Autres changements (sans drapeau)

- **Course** : le HUD permanent affiche la distance (« 447 m »), la pause et les pièces avec leur gain « (+3) ». Les événements n'apparaissent plus que dans un toast unique de 1,2 s au plus (nouvel animal, boss, réapparition). Le nom de la monture n'apparaît qu'une fois par capture.
- **Mobile** : un pouce posé sans bouger ne fait plus jamais sauter. Pour sauter, il faut glisser vers le haut (geste surtout vertical) ; un glisser en diagonale ne change pas de voie. En l'air, un **nouveau** toucher fait plonger, y compris avec un second doigt. Le seuil latéral passe à 36 px. Sur PC, le clic maintenu ne fait plus sauter.
- **Commandes** (audit F) : les commandes Roblox par défaut sont coupées en permanence, et la coupure est rejouée dès que PlayerModule a chargé. Perdre le focus de la fenêtre (Alt-Tab) remet tout à zéro. Le stick et la croix de la manette sont gérés séparément du clavier. La caméra reste en mode Scriptable même sans personnage. Les textes d'aide sont exacts pour chaque plateforme.
- **Bateau** : tout panneau ouvert masque la rangée de boutons, JOUER, le sélecteur de monture et la ligne boss ; ils reviennent à la fermeture. Il n'y a plus qu'un seul « MON ZOO » (ZooUI), qui permet aussi d'ouvrir les zones. Le bouton HUB affiche « RETOUR AU ZOO… » pendant le chargement ; si le serveur ne répond pas sous 8 s, l'écran de fin revient. Une pastille sur MISSIONS signale une récompense à réclamer.
- **Textes** : tous les refus passent par une table unique, `ErrorText.lua`, et plus aucune raison brute n'est visible. Le jeu affiche « NOUVELLE ZONE : <nom français> » et le vrai nom du boss. Les nombres suivent un seul format : « 447 m », « 99 R$ », milliers séparés par une espace insécable, « × ». Les symboles ✔ ✕ ◀ ▶ ★ ♥ █ ⚠ et les emoji des boutons sont remplacés par du texte simple ou des formes dessinées.
- **Interface** : toutes les cibles tactiles font au moins 44 px et les textes au moins 14 px. PASSER est placé sous la pause et ne recouvre plus les pièces. Dans la boutique, le message de retour a sa propre ligne et ÉQUIPER est borné en largeur. L'écran de fin occupe presque tout l'écran en portrait.
- **Code** : `WildRushClient.client.lua` passe de 228 à 89 locales racine. Le code est réparti dans des modules : `UiKit`, `ReviveUI`, `EndScreenUI`, `HubPanel`, `BossHud`, `Controls`, `RaceFX`. L'ancien panneau zoo, le catalogue de l'ancien panneau boutique (l'équipement des skins est conservé dans HubPanel) et le handler mort « Missed » sont supprimés.

## Tests

Nouveaux fichiers : `errortext.luau` (raisons, messages serveur, drapeaux), `clientlocals.luau` (échoue au-delà de 170 locales racine), `hudsizes.luau` (5 écrans : tailles et chevauchements), ainsi que les gestes dans `ridefeel.luau` (cas « pouce immobile ≠ saut »).

L'interface du client n'est vérifiée **que par le faux runtime** de `runtime.luau`, avec des mocks : panneaux, toasts, gestes et drapeaux. Le rendu réel, la police, le toucher réel et `GetGuiObjectsAtPosition` restent à tester dans Studio, puis sur téléphone.
