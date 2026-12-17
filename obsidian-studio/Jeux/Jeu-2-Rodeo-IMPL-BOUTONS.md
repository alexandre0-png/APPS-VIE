# Jeu 2 Rodéo : fiabilité des boutons (retour v103)

Branche `boutons` (base c95d5c9). Retour de l'utilisateur (test v103, souris dans Studio) : « Les boutons bugent un peu. » Il n'a pas donné de détail. Méthode : lecture du code, puis tests sur de faux Instances (`tests/boutons.luau`). **Rien n'a été vu dans Studio.** Aucun produit, prix ni publication touché.

## Défauts trouvés et corrigés

| # | Défaut (fichier:ligne avant correction) | Effet pour le joueur | Correction |
|---|---|---|---|
| 1 | `UiKit.lua:234` `setButtonKind` ne remettait jamais `Active`. Le bouton RÉCLAMER du calendrier est créé désactivé (`CalendarUI.lua:69`, `bigButton(..., false)`, donc `Active = false`), puis seulement recoloré. | Roblox ne déclenche `Activated` que si `Active = true` (doc GuiObject.Active). Le gros bouton RÉCLAMER du calendrier **ne répondait jamais à la souris ni au toucher**. Seuls le double toucher d'une case et la manette marchaient. **Cause la plus probable du retour.** | `setButtonKind` règle `Active` selon l'état. |
| 2 | `CalendarUI.lua:161` : l'état `pending` n'était effacé que par une réponse du serveur. | Sans réponse (erreur, remote perdue), le bouton restait sur « … » jusqu'à la réouverture du panneau. | L'attente est bornée à 6 s (`CalendarUI.PENDING_TIMEOUT`), puis le bouton est rendu. |
| 3 | `CalendarUI.lua:309` : chaque rendu remettait `CanvasPosition` sur aujourd'hui. | Un toucher de case (nouveau rendu) ou une nouvelle vue faisait bouger la grille. Le second toucher tombait alors sur une autre case. | Le défilement automatique n'a lieu qu'à l'ouverture et quand le jour change. |
| 4 | `ReviveUI.lua:176` : pendant le fondu de sortie (0,25 s), le voile plein écran restait `Active`. | Ce voile presque transparent avalait les clics et touches (`processed = true` pour Controls). Le premier saut après la seconde chance ou la croix était perdu. | Le voile passe à `Active = false` dès le début de la fermeture et repasse à `true` à l'ouverture. |
| 5 | `ReviveUI.lua:143-149` : aucun anti-rebond. | Un double clic sur la seconde chance envoyait deux demandes (refus et message parasite). | `ButtonGuard` est remis à zéro à chaque nouvelle offre. |
| 6 | `WildRushClient.client.lua:1083` (coffre) et `:1136`, `:1028`, `:696`, `:730` (JOUER, BOSS, REJOUER, Jouer du zoo et de la carte) : aucun anti-rebond. | Un double clic envoyait deux demandes. REJOUER reste affiché jusqu'au départ, donc il était facile de cliquer deux fois. | `hubState.requestRun` et `hubState.launchRun` passent par `ButtonGuard` (fenêtre de 1 s). Coffre : 1,5 s. |
| 7 | `MissionsUI.lua:474` : RÉCLAMER sans anti-rebond. | Un double clic envoyait deux demandes. | Anti-rebond par mission (2,5 s). Une autre mission reste réclamable tout de suite. |
| 8 | `PauseUI.lua:81` : « II », REPRENDRE, P, Entrée et B envoyaient chacun leur demande. | Doubles demandes de pause ou de reprise. | Anti-rebond par sens (0,5 s). |
| 9 | `Controls.lua:237` `OverGui` : tout objet visible avec un fond comptait comme « sur l'interface ». | Un clic de plongeon à la souris était ignoré au-dessus d'un bandeau décoratif (aide des commandes en bas pendant 4 s, message, jauge, voile en fondu). | Seuls comptent les boutons et les calques `Active`. |
| 10 | `PadNav.lua:163` : la sélection native de la manette pouvait sortir du panneau ouvert. | La croix directionnelle pouvait aller sur une tuile du bateau cachée derrière la carte du guide ou la pause. A l'activait alors **à travers** le voile. | `resolve` rend aussi la racine du contexte. Une sélection hors de cette racine revient sur le bouton principal (`PadNav.inside`). |

Nouveau module pur : `ReplicatedStorage/WildRush/ButtonGuard.lua`. Il fournit :
- l'anti-rebond par clé (`try`) ;
- l'état occupé borné, qui se libère toujours seul (`hold` / `busy` / `release`) ;
- `setEnabled` et `passive` ;
- des audits sans dépendance à Roblox : `blockingLayers` (voiles Active visibles), `buriedButtons` (bouton de ZIndex inférieur à un parent), `zeroSizeButtons`.

## Vérifié sans défaut

- Les gestionnaires sont tous `Activated`. Il n'y a aucun `MouseButton1Click` ni `TouchTap`, et `InputBegan` n'est branché que sur UserInputService. Chaque bouton n'a qu'un gestionnaire.
- Voiles plein écran `Active` : GuideVeil (Z70), PauseVeil (Z30), ReviveVeil, ReturnVeil (borné à 8 s). Chacun n'est visible que dans son état. Panneaux fermés : plus aucun calque n'avale les clics (Calendrier, Missions, Album, Carte, Boutique, Zoo, HubPanel, guide, pause). Le voile de transition `WildRushFade` (HubZoo) et le flash photo (RaceFX) sont déjà `Active = false`.
- ZIndex (ScreenGui en Global) : aucun bouton dessiné sous son fond dans les écrans suivants : Calendrier, Pause, Continuer ?, Missions, fin de course, guide, Album, Carte, Boutique, Zoo, HubPanel, bateau.
- Bateau sur 6 écrans (1280×720, 1920×1080, 1366×768, 390×844, 844×390, 768×1024) :
  - aucun bouton de taille nulle ;
  - cibles d'au moins 44 px ;
  - **aucune zone cliquable partagée** entre tuiles, « + », coffre et aide ;
  - une fois le bateau masqué, aucun bouton reste visible.
- Les étiquettes qui se chevauchent sur la capture (« Mission/Boutique ») sont donc du **texte qui déborde** de tuiles disjointes. Les rectangles cliquables ne se chevauchent pas. La correction revient à l'autre agent (`HudLayout.hub`).
- Pulsation du guide : un seul contour, retiré dès que le bateau est masqué.

## Fichiers partagés touchés (corrections minimales)

- `CalendarUI.lua` (agent interface) : délai de l'état « en attente », défilement.
- `UiKit.lua` : `setButtonKind` règle `Active`.
- `WildRushClient.client.lua` :
  - champ `hubState.guard` et `hubState.requestRun` ;
  - racines passées à PadNav ;
  - 0 locale racine en plus (95).
- `ReviveUI.lua`, `PauseUI.lua`, `MissionsUI.lua`, `PadNav.lua`, `Controls.lua`.
- Non touchés : HudLayout, HubGuide/HubGuideUI, HubZoo, ZooUI, Track, Scenery, serveur.

## Tests

- `tests/boutons.luau` (152 vérifications) : ButtonGuard, puis les vrais modules client chargés sur de faux Instances avec une horloge virtuelle, puis la lecture des sources.
- Contrôle inverse : avec les anciens fichiers, les tests 1 (Active), 2 et 3 (calendrier) échouent.
- Aucun test existant affaibli.
- `tests/interface.luau` a échoué **une fois sur 17 lancements** (« 640x360 Shop : carte hors de la cible »). Ce test est pur, sur HubGuide et HudLayout, que je n'ai pas modifiés. Il n'a pas été reproduit sur 15 relances : instabilité préexistante à surveiller.

## Incertain sans Studio : questions à poser à l'utilisateur

1. Quel bouton « bugue » ? Il ne répond pas du tout, il faut cliquer deux fois, il ouvre le mauvais panneau, ou il reste enfoncé ou surligné ?
2. Le gros bouton vert « RÉCLAMER LE JOUR n » du calendrier répondait-il au clic ? (défaut 1, corrigé)
3. Le problème arrive-t-il juste après la fermeture d'un panneau, de la carte du tutoriel des menus (Passer/Suivant) ou de « Continuer ? » ?
4. L'anneau jaune autour d'une tuile : est-ce la pulsation volontaire (la tuile conseillée, ex. Missions à réclamer) ? Disparaît-il une fois l'action faite ? Une tuile a déjà un contour (UIStroke) ; un second UIStroke sur le même objet peut ne pas s'afficher, ou remplacer le premier. A vérifier dans Studio (agent interface).
5. Le coffre « Prêt ! » : le clic donne-t-il des pièces du premier coup ? Le « + » voisin ouvre-t-il bien la boutique (et pas le coffre) ?
6. Test avec la manette : la croix directionnelle peut-elle encore atteindre un bouton caché derrière la carte du guide ? (correction 10, filet toutes les 0,2 s)
7. Sur téléphone : les tuiles réagissent-elles au premier toucher ? Le défilement du calendrier et des missions déclenche-t-il un bouton par erreur ?
