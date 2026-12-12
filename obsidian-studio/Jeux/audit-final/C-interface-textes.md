# Audit C : interface client et textes (Jeu 2 Rodéo, branche claude/jolly-cannon-w2wx5h)

Lecture seule. Rien n'a été lancé dans Studio : tout vient de la relecture du code. Les tailles en pixels sont calculées à la main à partir de HudLayout (barre Roblox supposée à 58 px) et des proportions du code. Chemins relatifs à `jeu-2-rodeo/src/`. Abréviations : SPS = StarterPlayer/StarterPlayerScripts, WR = ReplicatedStorage/WildRush, WRC = SPS/WildRushClient.client.lua.

## Lecture rapide (tailles aux 5 écrans)

HUD course et bateau : les polices du HUD restent à 19-22 px sur 390x844 / 430x932 / 820x1180 / 1366x768 / 1920x1080. Les planchers à 14 px (HudLayout) ne jouent que sur de très petits écrans. Les vrais problèmes de taille viennent des panneaux en TextScaled avec un plancher de 9 à 12 px, et des petits boutons.

## CRITIQUE

C1. Boutique : bouton ÉQUIPER MES SKINS posé sur le bouton « > », et message de retour invisible sur téléphone portrait.
- ShopUI.lua:~255-285. Le pied de panneau fait `largeur - 32`. Sur 390 px il mesure 326 px. Le bouton « > » est à x=130..178 et ÉQUIPER est à x=136..326 : chevauchement de 42 px. Sur 430 px, 2 px.
- Le message (`size = UDim2.new(1,-440,1,0)`) a une largeur négative sous 440 px de pied : « Valide l'achat dans la fenêtre Roblox. » et « Achat impossible pour le moment. » ne s'affichent jamais sur téléphone.
- Correction : en portrait, mettre le message sur une ligne propre au-dessus du pied (hauteur 24, `Size = UDim2.new(1,0,0,24)`), le bouton ÉQUIPER sur la ligne du pied à droite avec `Size = UDim2.new(1,-190,1,0)` pour la zone « < 1/3 > », et réduire ÉQUIPER à `UDim2.new(0, math.min(190, footerW - 190), 1, 0)`. Ou deux lignes de pied (pagination, puis ÉQUIPER pleine largeur).

C2. Messages bruts / techniques visibles par le joueur (serveur vers UpdateRemote "Message", affichés tels quels, WRC:2910).
- WildRushServer.server.lua:190 : `"SKIN : " .. reason` donne par exemple « SKIN : espece invalide », « SKIN : skin non possede », « SKIN : trop d'especes equipees » (sans accents, minuscule).
  Proposé : table de raisons (`skin inconnu`, `espece invalide`, `skin non possede`, `non equipable`, `autre espece`) vers « Ce skin n'existe pas. », « Cet animal n'existe pas. », « Tu ne possèdes pas ce skin. », « Ce skin ne s'équipe pas ici. », « Ce skin va sur une autre espèce. », « Trop d'espèces équipées. », « Réessaie dans un instant. » (pour `trop rapide`), « Profil non chargé, réessaie. » (pour `profil absent`). Fallback : « Action impossible. ».
- WildRushServer.server.lua:1110 : `"ALBUM : " .. reason` donne « ALBUM : espece non decouverte » / « ALBUM : photo introuvable ». Proposé : « Photo impossible : espèce pas encore découverte. » / « Photo introuvable. ».
- WildRushServer.server.lua:1296 : `"Seconde chance impossible : " .. cost`, où cost est la raison : `solde_insuffisant`, `limite_course`, `deja_utilisee`, `error`. Proposé : « Pas assez de pièces pour une seconde chance. » / « Limite de reprises atteinte pour cette course. » / « Seconde chance déjà utilisée dans cette course. » / « Réessaie dans un instant. ».
- Progress.lua:434 et :448 : `"Amélioration impossible : " .. r.reason`. Les raisons exposées sont celles de ZooUIModel.REASONS (not_enough_coins, max_level, locked, credits_paused...). Résultat affiché : « Amélioration impossible : not_enough_coins ». Proposé : réutiliser `ZooUIModel.REASONS[reason]` : « Pièces insuffisantes. », « Niveau maximum atteint. »; fallback « Amélioration impossible pour le moment. ».
- Progress.lua:514 : `"Mission non réclamable : " .. tostring(result)` (raison brute de MissionBoard/Missions). Proposé : « Cette mission n'est pas encore terminée. » / « Récompense déjà réclamée. ».
- Progress.lua:970 : `"Zone impossible : " .. (Hub.status(...).Label or reason)`. Label correct, mais le repli `reason` est brut.
- ZooUIModel.lua:236 : repli `"Refusé : " .. tostring(res.Reason)`. Les raisons `already_rewarded`, `bad_receipt`, `ephemeral`, `unknown_product`, `zoo_unavailable` n'ont pas de traduction (comparaison REASONS vs raisons du serveur). Ajouter : already_rewarded = « Récompense déjà reçue. », bad_receipt = « Achat non reconnu, réessaie. », ephemeral = « Mode test : action indisponible. », unknown_product = « Article inconnu. », zoo_unavailable = « Zoo indisponible pour le moment. ». Et changer le repli en « Action refusée, réessaie. ».

C3. « NOUVELLE ZONE : <identifiant brut> » (Progress.lua:976).
- Texte actuel : `"NOUVELLE ZONE : " .. string.upper(id) .. " — LE BATEAU ÉVOLUE !"`, avec id = identifiant interne (ex. « AQUATIC »). Les noms propres existent (Hub.lua : « Zone aquatique », « Toundra arctique »).
- Correction : utiliser le `Name` de la zone du Hub : `"NOUVELLE ZONE : " .. string.upper(zoneName) .. " : LE BATEAU ÉVOLUE !"`. Aussi, remplacer le tiret long « — » par « : » (ponctuation du reste du jeu).

C4. Cibles tactiles trop petites (< 44 px) sur boutons de fermeture et jeu. Valeurs calculées.
- Panneau historique (WRC:1047, Close) : `Size 0.08 x 0.09` du panneau (0.6 x 0.76 de l'écran). 390x844 : 19 x 58 px; 430x932 : 21 x 63; 820x1180 : 39 x 81. Largeur très insuffisante. Même panneau : lignes et boutons de 0.28 de 234 px = 65 px de large avec texte TextScaled (« ÎLE SUIV. », « REMPL. », « SUPPR. ») donc ~10 px de police.
  Correction : `closeButton.Size = UDim2.fromOffset(48,48)`, `Position = UDim2.new(1,-54,0,6)`; panneau plus large en portrait : `panel.Position = UDim2.new(0.03,0,0.08,0)`, `Size = UDim2.new(0.94,0,0.84,0)` si `gui.AbsoluteSize.X < gui.AbsoluteSize.Y`.
- Missions (MissionsUI.lua:~140, close « X ») : `0.07 x 0.08` du bloc-notes. 390 : 25 x 61 px; 430 : 27 x 67. Correction : `UDim2.new(0,48,0,48)` avec `Position = UDim2.new(1,-56,0,6)`.
- ZooUI (ZooUI.lua:~150, close « ✕ ») : `0.08 x 0.065` de ZooRoot (0.92 x 0.9). 390 : 29 x 38; 430 : 32 x 42. Correction : `UDim2.fromOffset(48,44)`.
- Boutique (ShopUI.lua:~270, « X ») : 40 x 34 px fixes ; onglets 38 px de haut. Correction : X en 48 x 44, onglets en `UDim2.new(0,110,1,0)` dans une barre de 44 px (`tabBar.Size = (1,-32,0,44)`, décaler la grille de +6 px).
- Pause « II » (HudLayout.compute) : `pz = clamp(min(w,h)*0.085, 38, 56)` donne 38 x 38 sur 390 et 430 px. Correction : `clamp(..., 44, 56)`.
- PHOTO (HudLayout `out.Photo`, hauteur `pz*0.7`) : 38 x 26 px sur 390/430, 56 x 39 sur 820/1366/1920. Le texte « PHOTO » en TextScaled y tombe à environ 9 px de police sur téléphone. Correction : `Photo = rect(x, y, math.max(pz, 64), math.max(44, floor(pz*0.8)))` et icône « 📷 » ou libellé sur une ligne.
- PASSER (TutorialUI:PlaceSkip) : hauteur = hauteur du rectangle Help (30 px sur 390/430, 44 sur grands écrans) et texte scalé entre 10 et 16 px. Correction : `h = math.max(r.h, 44)`, `MinTextSize = 14`.
- Crates (CrateUI.lua, bouton OUVRIR) : `0.9 x 40 px` = 36 px de haut. Rangées de 40 px : passer à 48.

## ÉLEVÉ

E1. Textes illisibles en TextScaled avec plancher très bas.
- Planchers : CrateUI 12 (text/button), MissionsUI 11, ShopUI 9-11 (contenu des cartes `minText = 9`), ZooUI 11, TutorialUI skip 10, WRC `reviveSub` 12, `caption.TextSize = 13` (WRC:418, légende des boutons de « Continuer ? », jamais redimensionnée par layoutRevive).
- CrateUI : ligne de caisse « Caisse Légendaire · Montagnes glacées · x2 : 300 pièces » (≈ 55 caractères) dans 0.68 x (0.56 x panneau) = environ 136 px de large sur 390 px, 40 px de haut : 3 lignes à 12 px dans 40 px, débordement. Ligne d'historique « Montagnes glacées · Niveau 2 : +250 pièces + caisse Améliorée » (≈ 60 caractères) dans une hauteur de 26 px.
  Correction : CrateUI en portrait : liste des caisses pleine largeur (0.94) sous le cadre d'ouverture, lignes de 56 px avec le texte sur 2 lignes (`TextWrapped`, `TextSize = 16`) ; raccourcir : MapModel.crateRow = « Caisse Rare · Jungle · x2 » + gain affiché sur le bouton (« OUVRIR »), historyLine = « Jungle · Niv. 2 : +250 pièces + caisse Améliorée ».
- ZooUI : onglets ZOO / HABITATS / CONSTRUIRE / BOUTIQUE / CALENDRIER : 5 onglets dans 0.96 x 0.92 x 390 = 345 px, soit 65 px par onglet : « CONSTRUIRE » et « CALENDRIER » à environ 11 px. Correction : en portrait, barre d'onglets défilante (`ScrollingFrame` horizontal, onglets de 96 px, `TextSize = 16`), ou libellés courts « BÂTIR » / « AGENDA ».
- Boutons des lignes du zoo (ZooUI:Row) : 0.2 de 345 px = 69 px pour « AMÉLIORER 1 200 », « DÉPLACER ICI », « ENCAISSER » : police scalée à 11 px. Correction : boutons de 0.3 de large pour 2 boutons max en portrait, ou passer le texte de la ligne au-dessus et les boutons en dessous (ligne de 2 niveaux).
- Écran de fin (WRC:1000-1010) : 4 boutons de `0.225 x 0.7 x largeur` = 61 px sur 390 px (« REJOUER », « MONTURE ») : environ 9-10 px de police. Correction : écran de fin `Size = UDim2.new(0.94,0,0.92,0)` en portrait (au lieu de 0.7 de large) ; boutons en 2 x 2 (0.47 de large, 0.09 de haut chacun).
- Boutique : contenu des cartes (`minText 9, maxText 13`) toujours < 16. Passer à `minText = 12, maxText = 16` et afficher une seule ligne de contenu (limiter à 1 puce) ou agrandir les cartes (hauteur 210).

E2. Message central trop long : la zone de message est de 34-54 px de haut et 366 px de large sur 390 px. TextScaled sur 3 lignes tombe à environ 12 px.
- Messages > 60 caractères (WRC) :
  - 2806 : « A/D · ESPACE = SAUT · E OU CLIC MAINTENU (0,4 s) SUR UNE CIBLE = LASSO » (71) ; version tactile 58.
  - 3009 : « BOSS VAINCU ! +400 PIÈCES · TROPHÉE · LION ANCESTRAL · NOUVELLE ÎLE ... » (> 80).
  - Serveur (WildRushServer.server.lua:914) : « Récompense du boss en attente (synchronisation de ta session) : elle sera versée dans un instant. » (98).
  - Progress.lua:67 PAUSED_MESSAGE « Récompenses en pause (synchronisation de ta session), réessaie dans un instant. » (80).
  - HudLayout.SaveUnavailableText « Sauvegarde indisponible : cette partie ne sera pas enregistrée » (62) en pastille d'une seule ligne tronquée par `TextTruncate.AtEnd` sur 390 px.
  - bossInfo (WRC:~670) : « LION ANCESTRAL  PHASE 1/3   BOSS ████   TOI ♥♥♥   ÉPREUVE 1/2 : MONTE UN ANIMAL ... » (> 80) dans une ligne de 20-30 px de haut.
- Corrections proposées (texte exact) :
  - Commandes PC : « A / D = ESQUIVER · ESPACE = SAUT · E = LASSO » (46). Tactile : « GLISSE ← → · HAUT = SAUT · APPUI LONG = LASSO » (45).
  - Boss vaincu : « BOSS VAINCU ! +400 PIÈCES » (ligne 1), puis un second message 2,5 s après : « TROPHÉE : LION ANCESTRAL · NOUVELLE ÎLE OUVERTE ».
  - Récompense en attente : « Récompense du boss en route : elle arrive dans un instant. ».
  - PAUSED_MESSAGE : « Récompenses en pause, réessaie dans un instant. ».
  - Pastille : « Sauvegarde indisponible : partie non enregistrée » (50).
  - bossInfo en 2 lignes : `LION ANCESTRAL · PHASE 1/3` puis `BOSS ██░ · TOI ♥♥♥`, l'épreuve dans le message central (« ÉPREUVE 1/2 : MONTE UN ANIMAL DE TYPE X »).
- Tutoriel (Guide.lua:58-60) : « Espace pour sauter, E pour le lasso : retombe SUR un animal, sinon tu perds » (76), version tactile 74. Correction : « Espace = sauter, E = lasso. Retombe sur un animal ! » (49) / « Glisse vers le haut = sauter, touche = lasso » (44) / « A = sauter, X = lasso. Retombe sur un animal ! » (46). Et « sinon tu perds » contredit le jeu : le message « RATÉ ! DE RETOUR EN SELLE » (WRC:2861) et le commentaire de Guide.lua indiquent qu'il n'y a pas de défaite en entraînement.

E3. Rangée de HUD : PASSER recouvre le compteur de pièces en course.
- TutorialUI:PlaceSkip place PASSER sur le rectangle Help (largeur `max(r.w*2, 72)`, alignée à droite du Help). Aucun bouton « ? » n'existe pourtant dans le code (grep « Help » : aucun bouton, rectangle réservé seulement). Le compteur `CoinsTop` finit à `Help.x - 8` ; PASSER (72 px) s'étend 42 px à gauche de Help.x : recouvrement d'environ 34 px sur le total de pièces, et PASSER est dans un ScreenGui à DisplayOrder 20, donc au-dessus.
  Correction : `w = r.w` (largeur du Help) ou décaler `CoinsTop` de la largeur de PASSER tant que le tutoriel est actif ; ou placer PASSER sous la pause (au niveau de la barre de colère).
- Au bateau, PASSER (même rectangle que la pause) peut recouvrir le bouton ✕ du bloc-notes Missions (x≈338-363 vs PASSER ≈307-379 sur 390 px) si le tutoriel est encore skippable. À vérifier en Studio.

E4. Pas de bouton fermer visible / ambigu.
- ShopUI : le fond (root) bloque les clics mais aucune zone tactile hors panneau pour fermer ; seul le « X » de 40 x 34. Ajouter fermeture par clic sur le fond.
- « Continuer ? » : croix de 44 px, mais 44 px exacts et à `Position (1,-8,0,8)` ancrée au centre : dépasse de 14 px hors du panneau (voulu comme la référence) mais sur 390 px le panneau fait 366 px, soit 12 px de marge : la croix sort de 14 px, soit 2 px hors écran. Mettre `Position = UDim2.new(1,-22,0,22)`.

## MOYEN

M1. Vocabulaire incohérent (proposer une règle unique).
- Caisses : « caisse » désigne 4 choses : caisse d'argent ramassée en course (« Ramasser 6 caisses d'argent », ligne CAISSES de l'écran de fin), caisse de récompense de niveau (Récompenses), « Caisse du zoo : N pièces » (ZooUI:~510, la recette à encaisser), « Caisse encaissée : +N pièces » (ZooUIModel:213), et « Coffre du zoo niveau N : plafond hors ligne » (ZooUI:~520) + REASONS.locked_island « pour ce coffre » (ZooUIModel:49). Proposé : caisses de course = « caisses d'argent » ; récompenses de niveau = « caisses » ; recette du zoo = « Recette du zoo » ; plafond = « Coffre du zoo » mais jamais « caisse » pour le zoo. Textes : « Recette du zoo : 450 pièces » / « Recette encaissée : +450 pièces » / ligne de fin « CAISSES D'ARGENT ».
- Îles / zones / mondes : carte et missions disent « île » (« Île terminée », « CARTE DES ÎLES »), la course dit « ZONE : SAVANE » (WRC:2928) et « NOUVELLE ZONE : MONTAGNES GLACÉES » (WRC:2930), le panneau skins « ÎLE : » (WRC:1697), le zoo « Zone aquatique » et « ouvre une nouvelle île pour agrandir le zoo » (ZooUIModel:47). Proposé : « ÎLE » partout pour la progression (course : « ÎLE : SAVANE » / « NOUVELLE ÎLE : ... ») ; « zone » uniquement pour les extensions du bateau (« Zone aquatique »).
- SAISON / XP : HUD « SAISON : 120 » (WRC:683, 2675) sans unité, fin de course « POINTS DE SAISON », boutique « Double XP » (ShopCatalog.lua:28, nom visible) avec puce « points de saison x2 ». Proposé : HUD « SAISON : 120 pts », boutique « Double points de saison », puce « points de saison × 2 ».
- ALBUM / COLLECTION : bouton « ALBUM » (HudLayout:90), titre du panneau « COLLECTION  12/80 » (WRC:1737), sous-ligne « ALBUM PHOTOS : n/50 » (WRC:1741). Proposé : bouton et titre « COLLECTION » (ou « ALBUM » partout) ; la sous-ligne « PHOTOS : n/50 ».
- HUB / BATEAU : bouton de fin « HUB » (WRC:1006) alors que le joueur voit « bateau » partout (« BATEAU : rang », « LE BATEAU ÉVOLUE », « Au bateau »). Proposé : « BATEAU ». « ZOO (PAUSE) » (WRC:2593) : « ZOO (INDISPO) » ou masquer le bouton.
- Rareté : espèces = Commun / Peu commun / Rare / Épique / Légendaire (Catalog.lua:42) ; variantes = Normale / Insolite / Rare / Précieuse / Mythique (GameConfig.lua:383). La capture affiche « CAPTURE LÉGENDAIRE ! » (annonce basée sur `RarityName` de variante : « MYTHIQUE ») et la boutique « Teinte mythique ». Unifier sur une seule échelle (ou renommer la colonne : « Variante : Précieuse » vs « Espèce : Légendaire »).
- Variante / Variété : `KIND_NAME.VariantsDiscovered = "Variétés"` (WRC:1181) alors que le reste dit « variante » (« NOUVELLE VARIANTE : », « Obtenir 1 variante rare »). Remplacer par « Variantes ».
- Revive : « REVIVRE » (ReviveView:39), sous-titre « revive 1/3 », produit boutique « Revive » (ShopCatalog.lua:136), contre « SECONDE CHANCE » et message « Seconde chance impossible ». Proposé : bouton Robux « REPRENDRE », sous-titre « Reprise 25 m en arrière · essai 1/3 », produit « Seconde chance ».
- « crédits » (ZooUI:RenderMenu, « Nom : X (crédits : 1) ») : ambigu avec les pièces. Proposé : « Renommages restants : 1 ».
- Casse : le HUD, les boutons et messages de course sont en MAJUSCULES, les messages serveur (« Habitat amélioré ! », « Zoo : +120 pièces ») et plusieurs panneaux (Annuler / Continuer, « Réessayer », StateLabels « Acheter ») en casse mixte. La référence (planche « Continuer ? », « Habitat des Buffle ») est en casse mixte pour les titres de panneaux. Choisir : majuscules pour les boutons et le HUD de course, casse mixte pour les phrases.

M2. Formats incohérents.
- Distance : « 447m » (HudLayout.distanceText, message de fin `%dm`) contre « DISTANCE : 447 m » (WRC:1388) et « 447 m » (RunSummary:105). Unifier « 447 m » avec espace insécable (U+00A0).
- Milliers : HUD avec espace insécable (HudText), ShopModel.formatNumber avec espace normale (commentaire dit « fine insécable ») donc « 2 500 » peut se couper en fin de ligne ; Missions « PIÈCES : 12500 » (MissionsUI:324), fin de course « +%d PIÈCES (TOTAL %d) » (WRC:1393), MissionCycle « Parcourir 30000 m » (label `%d`), RunSummary « +%d ». Utiliser partout HudText.coins / ZooUIModel.number (espace insécable).
- Prix Robux : « R$ 99 » (ShopModel.price) contre « 99 R$ » (MissionsModel.priceText, ReviveView, WRC:1624). En français : « 99 R$ ».
- Multiplicateur : « x2 » (MissionsModel : « Pièces ... x2 », Badge « x2 », « Mule x2 ») contre « × » typographique : remplacer par « ×2 ».
- Ponctuation française : « Continuer ? » (ReviveView:7), « Sur 30 — renouvellement » (ZooUI:1071 tiret long), « "Bravo !" » : mettre des espaces insécables avant ? ! : ; (U+00A0 ou U+202F ; U+00A0 est sûr avec la police).

M3. Orthographe / accents / grammaire.
- WRC:2654 « NOUVELLE ESPECE : » doit être « NOUVELLE ESPÈCE : ».
- ShopCatalog.lua:75 « decorations de zoo » doit être « décorations de zoo ».
- Pluriel conditionnel : WRC:2926 « RÉAPPARITION ! (2 restante(s)) » devient « RÉAPPARITION ! (2 restantes) » ou « (1 restante) » avec accord ; « jour(s) » dans ZooUI:1071 : « renouvellement dans %d jour(s) » devient accord (« 1 jour » / « 2 jours »).
- MissionCycle.lua:70 : « Capturer %d animal de l'île » correct pour 1 seulement ; si la cible monte, « Capturer 2 animal de l'île ». Utiliser « Capturer %d animal(aux) » ou dériver de la cible.
- MissionCycle :  « Parcourir %d m au total » (distance cumulée) et « Parcourir %d m » : OK mais harmoniser avec « mètres ».
- Durées : « 3h 20m » et « 5m 10s » (MissionBoard.formatDuration) : « m » désigne des minutes, alors que « m » = mètres dans les missions et le HUD. Proposé « 3 h 20 min », « 5 min 10 s ».
- WRC:1148 « seuil à venir » : OK. WRC:1181 « Variétés » (voir M1).
- Titres de menu en anglais visibles : « HUB » (WRC:1006), « Revive » (produit), « Skin » (accepté dans le jeu), « Double XP ».
- Boss Hp : `renderBossInfo` affiche `string.rep("█", hp)` et `♥` : voir M4.

M4. Caractères spéciaux possiblement en carré avec la police FredokaOne (non vérifié hors Studio). Liste : ✔ (MapModel.stepGlyph, panneaux, RunSummary), ✕ (MapUI « Back », ZooUI « Close »), ◀ ▶ (sélecteur de monture, mount hint, panneau boutique), ★ ☆ (starText), ♥ █ (bossInfo), ▲ (gain d'objectif), ⚠ (arrivée du boss), ≥ (seuils), → (ZooUIModel upgrade), « • » (ShopModel.confirmText). Les icônes emoji du bateau 🦁 📜 📖 🗺 🛒 (HudLayout:86-92) dépendent de l'emoji système ; 🗺 (U+1F5FA) sans sélecteur de variation FE0F est souvent rendu en monochrome ou en carré. Le code (MapModel:107) reconnaît déjà le risque pour le cadenas. Proposé : fermeture « X » partout (déjà le cas pour Missions/Boutique/panneau), flèches « < » « > » (déjà utilisées en pagination boutique), étoiles remplacées par des cases colorées (Frame) ou « 1/3 », « OK » au lieu de ✔ si le test Studio montre des carrés ; pour les icônes de boutons, des ImageLabel plutôt que des emoji.

M5. Contrastes faibles.
- MapUI:IslandCard : pastille d'état « OUVERTE » en blanc sur jaune (235,175,30), rapport d'environ 1,9 : illisible malgré le contour à 0.4 de transparence. Texte sombre (`DARK`) sur « OUVERTE », blanc sur les deux autres.
- MissionsUI:Banner : sous-titre blanc sur orange (236,142,44), rapport d'environ 2,6 ; max 16 px, dans une zone de 35 px de haut (0.42 x 84). Texte sombre ou fond plus foncé (180,95,20).
- ShopUI : bouton d'action désactivé = `TextTransparency 0.25` sur gris 90 : environ 3,5:1. Retirer la transparence, griser seulement le fond.
- TutorialUI PASSER : blanc à 20 % de transparence sur fond sombre à 55 % de transparence : peu lisible sur sable clair. Fond à 0.35.
- Panneau historique : lignes (45,52,45) vert-gris hors palette, contre `Outline` (34,24,16) des autres panneaux (ZooUI ROW, Shop). Incohérent avec la DA (fond sombre brun et contour).

M6. Éléments hors écran / recouvrements.
- Panneau « Continuer ? » (WRC:~394) : croix en `(1,-8,0,8)` ancrée au centre (voir E4).
- Écran de fin vs message central : `messageLabel` (« BOSS... RECORD ») est recouvert par `endScreen` (0.04-0.94 de la hauteur) et duplique ses infos. Ne pas écrire ce message quand l'écran de fin est visible.
- Écran de fin en portrait : `endStats` hauteur 0.3, lignes de 12 % ; jusqu'à 8-9 lignes (DISTANCE, RECORD, CAISSES, MISSIONS, HABITATS, TOTAL, CAPTURES, POINTS DE SAISON) = 96-108 % : la 9e déborde sur le panneau de quêtes (`questBoard` à 0.55). Rendre `endStats` défilant ou fixer la hauteur de ligne à 10 %.
- Bulle du tutoriel vs « Continuer ? » : sur 1366x768 la bulle (3 lignes, bas ≈ 319 px) touche le haut du panneau « Continuer ? » (≈ 325 px) ; la bulle est dans un ScreenGui DisplayOrder 20, donc toujours au-dessus. À 4 lignes (texte tactile de 74 caractères) il y aura recouvrement. Raccourcir les textes (E2) règle le cas.
- Bateau : `HudLayout.hub` réserve le rectangle « ? » (Help = Pause) alors qu'aucun bouton « ? » n'existe : espace gaspillé (le compteur de pièces en course est reculé de 40 à 45 px).
- ZIndex : EndScreen, panneau historique, MissionsPad, flash n'ont pas de ZIndex (1) ; Zoo/Boutique/« Continuer ? » = 20, Carte = 10. En mode Sibling cela marche aujourd'hui (le plus haut passe devant). Risque : si EndScreen est visible et qu'une offre « Continuer ? » arrive, le voile (19) passe devant l'écran de fin (voulu). Aucun défaut actuel, mais fixer des ZIndex explicites (fin = 5, panneau = 8, carte = 10, missions = 12) éviterait les surprises.

M7. États de chargement sans message ni sortie.
- Panneau historique : « CHARGEMENT… » (WRC:1533) sans délai d'expiration ni bouton réessayer si Progress n'arrive pas. Ajouter après 6 s : « Chargement impossible. Réessaie. » + bouton RÉESSAYER.
- MissionsUI : « Chargement… » (MissionsUI:~345) sans suite (même cas).
- Boutique : si `#tabs == 0` ou progress nil, `_render` retourne sans rien afficher (écran vide). Message : « Boutique indisponible, réessaie. ».
- ShopUI:_purchase : `if not (ok and product.Id) then return end` silencieux. Ajouter `self.message.Text = "Achat indisponible pour le moment."`.
- ZooUI : bien géré (Chargement du zoo… / Réessayer), mais « Un instant… » (ZooUI:Send) sans point final : OK.

## FAIBLE / POLISH

F1. Fuites et nettoyage.
- MissionsUI.new lance `task.spawn(while true ... task.wait(1))` jamais arrêtée (un seul exemplaire, inoffensif mais tourne même fermé : vérifie `self.open`). OK.
- CrateUI:Request : `task.delay(3, function() self.pending = false end)` peut libérer une demande plus récente. Ajouter un jeton.
- ShopUI:Close détruit `root` et déconnecte Heartbeat : correct. ShopUI crée les ViewportFrame uniquement pour la page courante : correct.
- Tweens du voile « Continuer ? » : pas de nettoyage mais jetons présents (`blurToken`) : correct. `reviveBlur` créé une fois dans Lighting : correct.
- WRC:2828-2830 `task.delay(duration, angerText.Text = "COLÈRE")` sans jeton : deux « ÇA SECOUE ! » rapprochés remettent « COLÈRE » trop tôt. Ajouter un jeton.
- MapUI : `gui:GetPropertyChangedSignal` connecté une fois (ok). ZooUI : `root.DescendantAdded` connecté une fois (ok), recrée tout à chaque rafraîchissement de 8 s : perte de focus possible sur les boutons mais la saisie du nom est protégée.
- Doublons à l'ouverture : MapUI:Render détruit les cartes à chaque appel (ok), CrateUI:Update idem.

F2. Textes à retoucher (courant → proposé).
- WRC:334 « BIENVENUE DANS WILD RUSH » : le nom du jeu côté joueur est-il « Wild Rush » ou « Rodéo » ? (« Pack Premier Rodéo », « Totem du premier rodéo »). Choisir un seul nom.
- WRC:2670 « BIENVENUE ! RECORD : 447 » : « BIENVENUE ! TON RECORD : 447 m ».
- WRC:2677 « MISSION BOSS : LION ANCESTRAL » / WRC:2680 « OBJECTIF BOSS : NIVEAU 5 (3/7) » / WRC:1848 « MISSION BOSS : TERMINE LE NIVEAU 5 (3/7) » (repli `BossNeeded or 7` au lieu de 1 comme dans l'autre branche) : « BOSS : TERMINE LE NIVEAU 5 (3/7) » et même repli.
- WRC:2373 « CIBLE : APPUIE POUR PLONGER ! » / « AUCUNE CIBLE » : OK.
- WRC:1811 « CHOISIS TA MONTURE ◀ ▶ PUIS REJOUER » : « CHOISIS TA MONTURE PUIS APPUIE SUR REJOUER » (bouton réel « JOUER »/« REJOUER » selon l'état).
- WRC:2942 « ⚠ LION ANCESTRAL ARRIVE ! » : si le nom est « Buffle alpha » : « BUFFLE ALPHA ARRIVE ! » correct ; mais « LE LION TE VISE » (2962) est écrit en dur pour tous les boss : « LE BOSS TE VISE : BOUGE ! ».
- WRC:2999 « LE LION RUGIT… CHOISIS TA MONTURE ! » (idem, dur) : « LE BOSS RECULE… CHOISIS TA MONTURE ! ».
- RunSummary.Reasons : « LE LION ANCESTRAL T'A ÉCRASÉ ! » (idem) : « LE BOSS T'A ÉCRASÉ ! » si plusieurs boss.
- ZooUIModel.REASONS.name_chars « Caractères autorisés : lettres, chiffres, espace, - ' . ! » : « Caractères autorisés : lettres, chiffres, espaces, tiret, apostrophe, point, ! ».
- ZooUIModel:257 « (50 %% du rythme en ligne) » : vérifier que l'affichage donne bien « 50 % » (format avec `%%` : correct dans string.format).
- ZooUIModel.UNAVAILABLE_TEXT « Zoo indisponible : la sauvegarde n'a pas pu être chargée » : point final manquant, et « Réessayer » existe : OK.
- ShopModel.confirmText et ShopUI confirm : deux formulations (« l'article est accordé par le serveur » / « le serveur accorde l'article »). Technique. Proposé : « Achat facultatif. Roblox te demandera de confirmer. ». Boutons « Annuler / Continuer » : « ANNULER / ACHETER » (« Continuer » prête à confusion avec « Continuer ? » de la seconde chance).
- ShopModel.price sans prix : « Prix sur Roblox » : OK.
- MissionsModel « Pièces des quotidiennes et hebdomadaires x2 » (43 caractères) : « Pièces des missions ×2 ».
- MissionsModel « PROLONGER » bouton : OK.
- ReviveView:36 `Text = ... "OK"` quand prix 0 : n'arrive que si Price absent ; remplacer par « GRATUIT » ou masquer.
- RunSummary lignes « CAISSES 3  ·  +120 » : « CAISSES D'ARGENT : 3 · +120 » (voir M1).
- MapModel:78 « Récompense du niveau : +250 pièces + caisse Améliorée (à ouvrir) » : OK ; `reward.Trophy` brut seulement si `AnimalName` absent (les 3 boss ont AnimalName).
- Panneau historique « ZOO ÉVOLUTIF : visiteurs, habitats, construction, boutique, calendrier » (76 car.) : « OUVRIR LE ZOO » + sous-titre court.
- « BATEAU : rang 2, 14 améliorations d'habitats » : OK mais « rang » non expliqué.
- Ligne « NIV+ 1200 » (WRC:1587) : « AMÉLIORER 1 200 » (comme ZooUI).
- « SUPPR. », « REMPL. », « ÎLE SUIV. » (abréviations) : « SUPPRIMER », « REMPLACER », « SUIVANTE » (après avoir élargi les boutons, cf. C4).
- ShopCatalog.lua:75 Perks de la saison : « titres » : OK.

F3. DA : conforme sur la police arrondie (FredokaOne), le blanc contouré, les boutons colorés, la bulle violette avec texte jaune et le panneau « Continuer ? » violet, par rapport à `ref2_planche.jpg` et `zoo_ref_habitat.jpg`. Écarts : les titres de la référence sont en casse mixte (« Habitat des Buffle », « Niveau 9 », « Continuer ? ») alors que nos écrans sont en MAJUSCULES ; les boutons de la référence sont plus épais (relief en deux tons) et très grands (« Retour / Jouer » plein bas d'écran, texte > 40 px). Nos boutons plats de 44-60 px sont plus petits.

## Ce qui est correct (vérifié)
- HUD course / bateau : positions calculées sans chevauchement aux 5 tailles (HudLayout, tests dédiés) ; textes de 19-22 px.
- Boutons du bateau ≥ 44 px (clamp 44-72), sélecteur de monture 44 px.
- Zoo : traductions de raisons complètes pour 49 codes, états chargement/indisponible avec « Réessayer ».
- CrateUI / MapModel : raisons traduites (aucune_caisse, caisse_inconnue, profil_absent, credits_paused) et « Ouverture impossible. » en repli.
- Boutique : confirmation avant achat, aucun hasard affiché, ViewportFrame détruits à chaque page.

## Non vérifié (à tester dans Studio)
Rendu réel de ✔ ✕ ◀ ▶ ★ ♥ █ ⚠ et des emoji sur Android/iOS ; valeur réelle de la barre Roblox sur téléphone ; superposition PASSER / Missions pendant le tutoriel.
