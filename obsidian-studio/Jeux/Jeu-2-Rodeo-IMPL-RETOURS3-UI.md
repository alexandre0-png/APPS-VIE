# Jeu 2 Rodéo : retours v103, interface (U1 à U4)

Branche `retours3-ui` (base c95d5c9). Source : test de la v103 par l'utilisateur (capture de la colonne gauche du bateau : anneau jaune du tutoriel sur Album, anneau plus pâle et pastille rouge sur Calendrier, libellés « Mission/Boutique » et « Album/Calendrier » superposés, bouton « Prêt ! » du coffre).

Aucune publication, aucun produit ni prix Robux, aucune offre payante. Fichiers de l'autre agent (WildMotion, Flight, Spawner, Capture) non touchés. Locales racine inchangées (client et serveur : 0 en plus). **Rien n'a été vu dans Studio** : tout est vérifié par les tests Lune (`tests/retours3ui.luau`, 196 vérifications).

## U1 : « toujours un cercle autour de Calendrier » (cause trouvée)
- **Cause** : la « pulsation du bouton utile » (`HubGuideUI`) posait un contour jaune (UIStroke `GuidePulse`) sur la cible du tracker **tant que la consigne restait la même**. Avec un jour de calendrier à réclamer, la consigne était « Ton cadeau du jour t'attend ! » et la cible Calendrier : l'anneau restait donc **en permanence**. Comme la réclamation ne marchait pas (U2), il ne partait jamais. La pulsation continuait aussi pendant les cartes de l'accueil des menus : deux anneaux à la fois (Album par la carte, Calendrier par la pulsation), exactement la capture.
- L'anneau du tutoriel lui-même (`TargetRing`) est enfant du voile : il disparaissait déjà avec la carte. Il est maintenant aussi caché explicitement à la fermeture.
- **Règles** (`HubGuide.pulseStep`, `HubGuide.mutePulse`, logique pure) :
  - la pulsation dure `HubGuide.PULSE_SECONDS` = 4 s après un **changement de consigne** (texte + cible), puis s'arrête, même si l'état ne change pas ;
  - jamais pendant une carte du guide (un seul anneau : celui de la carte), jamais sous un panneau ou quand le tracker est caché ;
  - à la fermeture d'une carte (Passer ou dernière carte), la consigne courante devient « muette » : aucun anneau ne subsiste ;
  - la boucle d'image éteint la pulsation à l'échéance, même sans nouvel appel à `Update`.

## U2 : « le calendrier ne marche pas quand on veut récupérer » (cause trouvée)
- **Cause réelle** : le bouton « RÉCLAMER » du panneau était créé par `UiKit.bigButton(..., "Play", false, 20)`. Le paramètre `false` (désactivé) met `Active = false`. Ensuite `UiKit.setButtonKind` ne changeait que les couleurs, jamais `Active`. Or, **dans Roblox, un GuiButton avec `Active = false` ne déclenche jamais `Activated`**. Le bouton paraissait vert et cliquable, mais un clic ne faisait rien, dans tous les modes (profil normal ou temporaire). Seul un double toucher sur une case du jour passait. Les tests Lune ne le voyaient pas : leurs faux Instances déclenchent `Activated` sans regarder `Active`.
- Le serveur était correct : vérifié sur le faux serveur réel en profil normal, profil temporaire Studio (accès API refusé) et profil Studio avec accès API. La réclamation crédite 40 pièces et le jour passe « réclamé ».
- **Corrections** :
  - `CalendarUI` : bouton créé actif et remis `Active = true` à chaque rendu. `UiKit.setButtonKind` remet aussi `Active = true` : l'aspect « désactivé » ne coupe plus jamais le clic.
  - **Jamais de silence**, côté client :
    - un clic sur un jour non réclamable donne une explication locale, sans demande au serveur (`ReturnCalendar.clickText`) : « Jour 1 déjà réclamé ! », « Reviens demain : jour suivant dans 5 h 12 min », « Ce jour n'est pas encore ouvert », « Chargement… ».
    - chaque refus du serveur a son message (`ReturnCalendar.resultText` / `REASON_TEXT`) : « Déjà réclamé ! », « Reviens demain… », « Sauvegarde indisponible, réessaie. » (verrou de session, zoo non sauvegardable), « Chargement de ta sauvegarde… », « Un instant… réessaie. », « Horloge du serveur en retard… ». Une raison inconnue donne un message générique, jamais rien.
    - sans réponse à une réclamation pendant 5 s : « Pas de réponse du serveur : réessaie. », puis une nouvelle vue est demandée et le bouton est libéré (avant, il pouvait rester bloqué sur « … »). Sans vue 4 s après l'ouverture : « Chargement… » et nouvelle demande.
    - le message s'affiche dans le panneau et en notification. Le client traite le résultat du calendrier **avant** l'écran du zoo (sous `pcall`), pour qu'une erreur du zoo n'avale jamais le message.
  - **Jamais de silence**, côté serveur (`ZooService.handle`) : une demande `returnClaim` reçoit toujours un `ZooResult`. C'est le cas aussi quand le zoo n'est pas encore attaché ou que le profil est encore en chargement (`loading`), et pour une demande trop rapprochée (`busy`). Ces deux cas étaient auparavant ignorés sans réponse.
  - **Pastille exacte** (`ZooService.calendarBadge`) : `Ready` vaut 0 quand le serveur refuserait la réclamation, c'est-à-dire quand les crédits sont gelés (`DataService.canCredit` faux, verrou de session) ou que l'horloge est en arrière (`clock_back`). Elle est absente si le zoo n'est pas prêt. Un test sur 40 jours, avec des jours manqués, vérifie que « pastille rouge » équivaut à « réclamation acceptée ».
- **Mode test Studio** (profil temporaire, sans accès API) : la réclamation fonctionne, les pièces sont créditées dans le profil temporaire et **aucune** écriture DataStore n'est tentée (test). `ZOO_TABS_ADVANCED = false` ne masque rien sur ce chemin : `returnClaim` passe par `ZooService` comme les autres actions.

## U3 : libellés des tuiles superposés
- **Cause** : libellé de 16 px sans retour à la ligne, centré sous une tuile de 44 à 72 px. Or « Calendrier » mesure environ 85 px, « Missions » et « Boutique » environ 75 px. Sur deux colonnes (téléphone), les libellés débordaient sur la tuile voisine. Sur une colonne, ils débordaient hors de l'écran ou sur le message.
- **Correctif** (`HudLayout.hub`, `HubMenu`) :
  - chaque colonne prend la largeur du plus long libellé qu'elle contient (estimation prudente `HudLayout.labelWidth`, police grasse et contour compris, plus 6 px de marge). L'icône reste carrée et **centrée** dans la tuile ;
  - si la colonne dépasse 36 % de la largeur en portrait (24 % en paysage), les libellés longs passent sur **deux lignes coupées**, toujours à 16 px : « Mis-/sions », « Bou-/tique », « Calen-/drier ». C'est le cas d'un écran de 360×640 ;
  - si deux lignes ne tiennent pas en hauteur (petit paysage 640×360), le libellé reste sur une ligne avec une colonne plus large ;
  - `H.Labels`, `H.LabelH`, `H.LabelLines`, `H.ColumnWidths` sont exposés.
- Tests sur 360×640, 390×844, 844×390, 640×360, tablette 768×1024 et 1180×820, PC 1366×768 et 1920×1080 :
  - chaque libellé tient dans sa tuile ;
  - aucune tuile n'en chevauche une autre ;
  - les tuiles restent dans l'écran ;
  - libellé de 16 px, icône d'au moins 44 px ;
  - la colonne est à gauche de JOUER ou au-dessus.
- Effet de bord corrigé : avec des tuiles plus larges, la carte du guide pouvait couvrir la tuile Boutique à 640×360. `HubGuide.cardRect` pose alors la carte à droite de la cible, resserrée jusqu'à 240 px (boutons toujours ≥ 44 px).
- Les tests existants (`hublisible`, `menus`, `retention`, `appareils`, `artwiring`, `interface`…) passent sans changement de seuil.

## U4 : « animal du jour et rare même si on n'a pas débloqué la zone… on voit juste le skin »
Le terme « voie de disparition » n'existe nulle part dans le code ni dans les textes : je ne l'ai pas inventé. Les mots « menacé », « en danger » et « disparition » ne sont pas non plus des libellés de jeu. J'ai traité l'interprétation demandée.

**Règles** (appliquées et testées) :
1. **Animal de la semaine** : uniquement une espèce d'une île **ouverte en course** (`Access.isOpen`), découvrable à son niveau d'exploration (`SpawnProgression.discoverable`), disponible à sa distance minimale et capturable.
   - Faille trouvée et fermée : `Progress.exploreLevels` marque « terminée » (niveau 99) une île dont le trophée final est possédé **sans** qu'elle soit ouverte. C'est le cas d'un trophée d'ancienne sauvegarde (`Islands.LegacyFinal`), par exemple « OryxAncestral » pour les Montagnes glacées.
   - Ses espèces pouvaient alors devenir animal de la semaine, alors que la course ne les fait jamais apparaître (`Access.zones`).
   - Nouveau `Progress.weekLevels` (= `exploreLevels` filtré par `Access.isOpen`, via `Retention.openLevels`). Il est utilisé pour le bandeau, les poids de course, le bonus de capture et les enclos « ??? » du bateau. `Retention.weeklyPool(levels, isOpen)` accepte aussi le filtre.
   - `exploreLevels` lui-même n'est pas modifié : il sert aussi à la course et aux objectifs.
2. **Album** : la vue Progress porte `OpenIslands`. Une espèce **non capturée** d'une île fermée est « locked » :
   - vignette en silhouette « ? » avec « Île fermée » ;
   - fiche « ? » avec « Débloque l'île X pour la rencontrer. » ;
   - aucun nom, aucun badge de rareté, aucune variante.
   - Une espèce déjà capturée d'une île fermée (ancienne sauvegarde) reste visible, rien n'est retiré.
   - Une vue sans `OpenIslands` garde le comportement d'avant.
3. **Aucune variante en vitrine pour une espèce non possédée** : `AlbumModel.variantRows` est vide pour une espèce non capturée, donc la fiche n'a plus de bande de variantes avec ses pastilles « Rare / Légendaire ».
   - Le sélecteur de monture ne liste déjà que les variantes possédées.
   - Les variantes ne s'obtiennent que par capture (vérifié dans le serveur : aucune caisse, aucun achat ne donne une variante).

Tests : 5 îles × 6 niveaux × 52 semaines. Ils vérifient :
- aucune espèce d'île fermée ;
- toujours atteignable et capturable ;
- un témoin sans filtre, qui montre que la fuite existait ;
- le serveur réel avec un trophée d'ancienne sauvegarde ;
- l'album sur 1 à 5 îles ouvertes.

**Ce que je n'ai pas pu déterminer** (questions à poser à l'utilisateur) :
- « Animal du jour » : le jeu n'a pas d'animal du jour, seulement un **animal de la semaine** (bandeau). S'agit-il bien de ce bandeau, ou d'autre chose (la bulle « Variante ! », la boutique) ?
- « Il s'affiche uniquement sur [espèce en voie de disparition], c'est le titre » : quel écran affiche ce titre ? (Album, fiche, bandeau, boutique, enclos du bateau ?) Quel texte exact voit-il ?
- « On ne peut pas le débloquer, on voit juste le skin » : parle-t-il :
  - d'un **skin de la boutique** (skins du Lion ancestral, offres Robux masquées) ?
  - de la **couleur d'une variante** affichée sans moyen de l'avoir ?
  - de la **zone du zoo** (achat en pièces de la zone Jungle, etc.), différente de l'île de course ?
- « Zone » : île de course (débloquée par le boss) ou zone du bateau-zoo (achetée en pièces après les 5 niveaux) ? J'ai pris l'**île de course**, car c'est elle qui décide si l'animal peut être rencontré.

## Fichiers
- Modifiés :
  - `ReturnCalendar.lua` (textes de refus, `clickText`) ;
  - `ZooService.lua` (refus jamais muets, pastille exacte) ;
  - `CalendarUI.lua` (cause U2, délais, messages) ;
  - `UiKit.lua` (`setButtonKind` remet `Active`) ;
  - `WildRushClient.client.lua` (notification du calendrier, ordre des résultats ; 0 locale racine) ;
  - `HubGuide.lua` et `HubGuideUI.lua` (U1) ;
  - `HudLayout.lua` et `HubMenu.lua` (U3) ;
  - `Retention.lua`, `Progress.lua`, `AlbumModel.lua` et `AlbumUI.lua` (U4).
- Tests :
  - nouveau `tests/retours3ui.luau` ;
  - `tests/lib/fakeserver.luau` gagne `opts.studio` / `opts.apiDenied`, `world.setStudio`, `world.dsWriteAttempts` et `world.clientModule` (modules client sur les mêmes faux Instances, pour les tests de bout en bout client vers serveur).
  - Aucun test existant affaibli.

## À vérifier dans Studio
- RÉCLAMER au premier clic (souris, toucher, manette A), en profil temporaire et en profil normal ; message affiché ; pastille éteinte ensuite.
- Pulsation de 4 s visible mais pas gênante ; aucun anneau après l'accueil des menus.
- Libellés sur deux lignes à 360×640 (« Calen-/drier ») : lisibilité. Tuiles plus larges que hautes sur PC (95 px) : rendu.
- Album : vignettes « Île fermée » pour les îles 2 à 5 d'un nouveau joueur.
