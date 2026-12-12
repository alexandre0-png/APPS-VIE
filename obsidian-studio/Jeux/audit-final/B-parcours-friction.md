# Audit final B : parcours joueur et frictions (Jeu 2 Rodeo / Wild Rush)

Date : 2026-12-12. Branche : `claude/jolly-cannon-w2wx5h`. Audit **en lecture seule** : aucun fichier du jeu n'a été modifié.

Méthode : j'ai joué le jeu de tête en lisant le code client et serveur. Je n'ai lancé ni Studio ni un vrai appareil. Tout ce qui suit vient du code ; les points marqués « à vérifier » restent à confirmer sur un écran réel.
Références regardées : `reference-rodeo/ref_planche.jpg`, `ref2_planche.jpg` et `zoo_notre_ecran_v80.jpg` (capture Studio de l'utilisateur).

Fichiers cités (chemins depuis `jeu-2-rodeo/src/`) :
- `C` = `StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua`
- `S` = `ServerScriptService/WildRushServer.server.lua`
- les autres fichiers sont nommés en toutes lettres.

---

## Ce que montre la référence (et ce qu'on doit viser)

Sur l'écran de course de Rodeo Stampede, il n'y a que **la distance en haut à gauche, le bouton pause en haut à droite, et parfois les pièces**. Pas une ligne de texte, pas de jauge, pas de bouton PHOTO, pas de bandeau « CIBLE ». Les seules aides visuelles sont posées dans la scène : un anneau jaune autour de l'animal visé, et un « ! » rouge pour un danger.

La défaite affiche **un seul panneau « Continuer ? »** : un compte à rebours de 7 à 10 s, deux boutons (vidéo / 900 pièces) et une croix.

Notre jeu fait l'inverse : il ajoute à l'écran tout ce qui se passe. La capture `zoo_notre_ecran_v80.jpg` le montre bien : le panneau MON ZOO s'ouvre, mais le sélecteur « ◀ BUFFLE AFRICAIN ▶ », la ligne « OBJECTIF BOSS » et la rangée d'icônes restent visibles par-dessus ou à côté.

---

## Étape 1 : premier chargement et apparition

| # | Friction | Où | Scénario |
|---|---|---|---|
| 1.1 | **Le hub s'affiche brièvement avant le tutoriel.** À l'apparition, le serveur envoie d'abord le joueur au hub. La course d'entraînement ne part que 0,6 s après la fin du chargement des données (DataStore, souvent 1 à 3 s). | S:2423-2441 (`enterHub` dans `onCharacter`), S:2248-2258 (`task.delay(0.6)`) | Un nouveau joueur voit le zoo, 5 icônes, JOUER et « OBJECTIF BOSS » pendant 1 à 3 s, puis un fondu, puis le canon. Il peut cliquer sur ZOO entre-temps : le panneau s'ouvre puis se referme tout seul au départ. |
| 1.2 | « Loaded » est envoyé deux fois (une fois dans `onCharacter`, une fois après le chargement). Chaque envoi réécrit « BIENVENUE ! RECORD : 0 », puis la course l'écrase aussitôt. | S:2432 et S:2515 ; C:2670 | Un message clignote et disparaît sans avoir été lu. |
| 1.3 | **Mode test Studio : le tutoriel revient à chaque lancement.** Sans accès aux API, le profil est temporaire (`Ephemeral`) et rien n'est gardé, donc chaque test Studio recommence au tutoriel. `TestUnlockAll` n'agit que si la lecture DataStore réussit, jamais dans ce mode de secours. | `Services/DataService.lua:276` (TestUnlock seulement si `status == "ok"`) ; `GameConfig.lua:371` (`Tutorial.Enabled`) | L'utilisateur ne peut pas « repasser » directement au hub et au zoo dans Studio : il refait le tutoriel à chaque fois. |
| 1.4 | La pastille « Mode test Studio : rien n'est sauvegardé » est correcte. Mais en Studio, **le bouton Robux de « Continuer ? » ne fait rien** : le serveur refuse tout crédit en mode test. L'achat test se valide dans la fenêtre Roblox, puis rien ne se passe et le compte à rebours continue. | S:2592 (`not DataService.isEphemeral(p)`) | En test : clic sur « 45 R$ », achat test validé, aucun effet, course perdue. Le joueur conclut que « ça bug ». |

## Étape 2 : tutoriel minimal (départ sur le buffle, bulles, lasso)

Le principe est bon : 3 étapes, le joueur part directement sur la monture, un bouton PASSER, aucun échec définitif. Ce qui gêne :

| # | Friction | Où | Scénario |
|---|---|---|---|
| 2.1 | **Bulle de l'étape 2 ambiguë.** Sur PC elle dit « Espace saute, E lasso », mais en selle **E fait aussi sauter** (même action que Espace). En tactile, « Glisse en haut, lasso » ne dit pas qu'il faut **toucher l'écran en l'air**. | `ReplicatedStorage/WildRush/Guide.lua:58-60` ; C:2088-2093 | Le joueur appuie sur E en selle « pour le lasso » : il saute, sans comprendre la différence. |
| 2.2 | Le HUD de course est déjà complet pendant le tutoriel : jauge COLÈRE, bouton PHOTO, « SAISON : 0 » sous la distance, pièces, et surtout le bandeau **« AUCUNE CIBLE »** au milieu de l'écran à chaque saut. | C:2770 (`applyRaceHud("run")`), C:2800 (photo), C:2840-2841 (bandeau cible) | Six informations à l'écran pendant la première minute de jeu, dont quatre inutiles. |
| 2.3 | Après un choc pendant le tutoriel, le joueur est **téléporté 45 studs en arrière sans explication** : le message « ON RÉESSAIE » est masqué parce que la bulle a la priorité. | S:1186-1189, S:1135 ; C:2925 et C:759-762 (message caché pendant le tutoriel) | Saut en arrière brutal, sans aucun texte. |
| 2.4 | La première espèce capturée (celle du tutoriel) déclenche le **ralenti « découverte » le plus long (1,6 s)**. La caméra se fige sur le point de capture pendant que la course continue côté serveur (voir 4.6). | C:2651-2660, C:2325-2338 ; `GameConfig.lua:432-436` | Juste après sa première réussite, le joueur perd son cavalier de vue. |
| 2.5 | « Bravo ! » dure 2,2 s, puis le retour au hub se fait sans transition. Ensuite, rien n'explique le hub (5 icônes). C'est un choix acceptable pour un jeu basique, à condition que le hub soit allégé (voir 3.x). | `StarterPlayer/StarterPlayerScripts/TutorialUI.lua:31`, C:776 | — |

## Étape 3 : retour au hub (zoo, boutons, JOUER, monture, boss)

| # | Friction | Où | Scénario |
|---|---|---|---|
| 3.1 | **BLOQUANT visuel (vu sur la capture v80).** Ouvrir ZOO, MISSIONS, ALBUM, CARTE ou BOUTIQUE ne masque jamais la rangée d'icônes, JOUER, le sélecteur de monture ni la ligne boss. Le sélecteur, créé après le panneau, **passe par-dessus** les lignes du zoo. Les panneaux sont des Frames non `Active` : un toucher sur une zone vide du panneau peut atteindre JOUER en dessous (à vérifier). | C:1787-1798 (`openPanel` et `closePanel` n'appellent pas `setHubControls`), C:1077-1083 (sélecteur créé après `panel`), C:2482-2488 | L'utilisateur ouvre le zoo et voit « ◀ BUFFLE AFRICAIN ▶ » au milieu de la liste des habitats. |
| 3.2 | **Deux zoos l'un dans l'autre.** Le bouton ZOO ouvre l'ancien panneau « MON ZOO » (encaisser, NIV+ des habitats, zones à ouvrir, « BATEAU : rang 1… »). Une ligne « **ZOO ÉVOLUTIF : visiteurs, habitats, construction, boutique, calendrier — OUVRIR** » ouvre ensuite un second « MON ZOO » (ZooUI, 5 onglets). On peut améliorer les habitats aux deux endroits. | C:1536-1593 (texte technique en C:1563) ; `ZooUI.lua` | Le joueur ne sait pas quel « MON ZOO » est le vrai. Le libellé est un jargon de développeur. |
| 3.3 | Le zoo est visible au hub (bien), mais l'écran est encombré : « PIÈCES : 33 », « **SAISON : 435** » (des points qui ne s'achètent rien), 5 icônes, sélecteur de monture, JOUER, et « OBJECTIF BOSS : NIVEAU 5 (0/7) ». Le texte du bouton boss mélange un niveau (5) et un compteur (0/7) ; au clic, le message parle de « TERMINE LE NIVEAU 5 ». | C:683, C:2675 ; C:2680-2681 contre C:1848-1852 | « Niveau 5 (0/7) » : sept quoi ? |
| 3.4 | En portrait tactile, la rangée d'icônes est remontée de près de 100 px pour laisser la place à une « zone de saut » qui n'existe pas au hub. | `ReplicatedStorage/WildRush/HudLayout.lua`, fonction `hub` (`opts.touch` donne `jumpZone`) ; C:902 | Espace perdu en bas, et JOUER plus haut que nécessaire sur téléphone. |
| 3.5 | Les retours des actions faites dans un panneau (« Habitat amélioré ! », « Zoo : +N pièces », « Amélioration impossible : … », « Mission non réclamable : … ») passent par `messageLabel`. Ce texte est créé en premier (couche la plus basse) et s'efface au bout de 5 s : **il est caché sous le panneau ouvert**. | C:333-334 (créé avant `panel`, MissionsUI et ShopUI), C:759-770 ; `Services/Progress.lua:432-514` | On clique sur NIV+ ou ENCAISSER et rien ne se voit, ou alors après avoir fermé le panneau. |
| 3.6 | Manette : aucun bouton n'est sélectionné, aucune navigation n'est prévue, et le bouton B ne ferme rien. Il faut connaître la touche Select de Roblox pour atteindre JOUER. | aucun `GuiService.SelectedObject` dans le code client | Sur console ou à la manette sur PC, on ne trouve pas comment lancer une partie. |
| 3.7 | PC : aucun raccourci clavier pour JOUER ou REJOUER (Entrée ou Espace). | C:1979 | Il faut lâcher le clavier pour la souris entre chaque course. |

## Étape 4 : course

| # | Friction | Où | Scénario |
|---|---|---|---|
| 4.1 | **BLOQUANT mobile : un pouce posé sans bouger pendant 0,5 s fait sauter**, et un saut sans animal en dessous fait **perdre** (règle actuelle hors tutoriel). | C:2000-2014 (appui long), `ReplicatedStorage/WildRush/TouchGesture.lua` (`HoldTouch = 0.5`) ; S:2012-2019 (`Missed` = défaite) | Le joueur pose le pouce pour se préparer à glisser, le cavalier saute dans le vide, puis « Continuer ? ». L'impression est que « ça bug ». |
| 4.2 | Glisser vers le haut de plus de 60 px fait sauter. Un glissement en diagonale pour esquiver déclenche donc un saut, puis une défaite. | C:2051-2055 (`SWIPE_UP = 60`) | Même effet que 4.1. |
| 4.3 | PC : trois commandes font la même chose en selle (Espace, E, clic maintenu 0,4 s). Le texte d'aide est faux et technique : « A/D · ESPACE = SAUT · **E OU CLIC MAINTENU (0,4 s) SUR UNE CIBLE = LASSO** ». Il est de toute façon écrasé dans la même image par « BOUM ! EN SELLE ! ». | C:2081-2093, C:2096-2118 ; C:2806-2808 puis C:2823 (le serveur envoie Cannon juste après RunStarted, S:2166-2179) | L'aide n'est jamais lisible. Un clic maintenu par erreur fait sauter, puis perdre. |
| 4.4 | **Un bandeau de texte reste en permanence au milieu de l'écran pendant la course.** En course, `messageLabel` ne s'efface jamais : l'effacement après 5 s ne s'applique qu'au hub. Chaque événement le réécrit : « BOUM ! EN SELLE ! », « EN L'AIR ! APPUIE POUR PLONGER SUR UN ANIMAL », « LASSO LANCÉ ! », « MONTURE : BUFFLE [COMMUN] », « TA MONTURE SE SECOUE ! TIENS BON ! », « ZONE : … », « CHARGE ! », « MIAM ! », « Obstacle détruit ! », « MISSION TERMINÉE ! OUVRE MISSIONS POUR RÉCLAMER »… | C:759-770 (`if hubMode` seulement) ; C:2823, 2835, 2844, 2854, 2861, 2865, 2892, 2928, 2930, 2706 ; S:1481, 1597, 1779, 1964 | C'est l'inverse de la référence. Le texte change sans cesse, se lit mal et cache la piste. |
| 4.5 | **Une même information affichée deux ou trois fois** à chaque capture : le nom de la monture en petit (2,5 s), le même nom dans `messageLabel` avec la rareté, et une étiquette 3D « CAPTURE RARE ! » pour une capture rare. Pour une nouvelle espèce s'ajoutent un 4e message et des bandes noires. | C:2888 + C:2892-2897 + C:2881-2883 + C:2899-2901 | Trois textes en même temps à l'atterrissage. |
| 4.6 | **Le ralenti « découverte » perd le cavalier de vue.** Pendant 0,6 à 1,6 s, la caméra regarde un point fixe (le lieu de capture) pendant que la course continue côté serveur à pleine vitesse. Le cavalier sort de l'image et les obstacles ne se voient pas. Dans les premières parties, presque chaque capture est une nouvelle espèce. | C:2325-2338, C:2651-2660 ; `GameConfig.lua:432-436` | Le joueur heurte un obstacle pendant la petite cinématique. |
| 4.7 | Le bandeau « AUCUNE CIBLE » / « CIBLE : APPUIE POUR PLONGER ! » s'affiche à chaque saut, au tiers supérieur de l'écran. Il fait doublon avec le surlignage jaune de l'animal. | C:610-611, C:2370-2375, C:2840-2842 | Texte technique inutile. La référence n'a que l'anneau jaune. |
| 4.8 | **La jauge COLÈRE ne sert à rien.** Une colère pleine provoque une petite secousse sans défaite ni pénalité (commentaires serveur). La jauge occupe pourtant le haut droit et change de texte en « ÇA SECOUE ! ». | C:336-338, C:2824-2835 ; S:1309 et S:1367 (« ni défaite ni pénalité ») | Une jauge rouge qui monte sans conséquence : le joueur s'inquiète pour rien. |
| 4.9 | **Bouton PHOTO** en course (haut droit, sous la colère) : flash blanc, HUD masqué 0,45 s, puis « PHOTO PRISE ». Il est inutile pour la sortie, et un appui accidentel coupe la vue en pleine course. | C:801-808, C:1911-1934, C:2800 ; `HudLayout.lua` (`raceHud`, `Photo = true`) | — |
| 4.10 | Le bouton pause « II » **ouvre le menu Roblox, mais la course continue** derrière. | C:810-833 | Le joueur fait pause pour souffler et perd la partie. |
| 4.11 | « SAISON : n » remonte sous la distance pendant la course. | C:886-890 | Information inutile en course. |
| 4.12 | Combat de boss : une ligne d'état très longue en `TextScaled` (« LION ANCESTRAL PHASE 1/3 BOSS ███ TOI ♥♥♥ ÉPREUVE 1/2 : MONTE UN ANIMAL RAPIDE »), plus un bandeau de couloirs, plus `messageLabel`. Sur téléphone, le texte devient illisible (environ 8 px). | C:659-682 ; `HudLayout.lua` (`Boss` et `Lanes`, empilés sous le message) | Trois bandes empilées en haut de l'écran pendant le boss. |
| 4.13 | **Aucun son** : tous les identifiants de `GameConfig.Sounds` sont vides. | `GameConfig.lua:439-451` | Le canon, le lasso et les captures sont muets. Ce n'est pas « agréable à voir et à entendre ». |

### Défaite et « Continuer ? »

| # | Friction | Où | Scénario |
|---|---|---|---|
| 4.14 | **25 s de compte à rebours**, contre 7 à 10 s dans la référence. C'est un long temps mort, flouté, à chaque mort. | S:1133 (`REVIVE_OFFER_SECONDS = 25`) | Le joueur attend ou cherche la croix. |
| 4.15 | Le nouveau joueur voit « 45 R$ » à gauche et « 1000 PIÈCES » en gris à droite (il n'a jamais 1000 pièces au début). L'offre ressemble à un mur payant. Le sous-titre « Reprise 25 m en arrière · revive 1/3 » est technique. | `ReplicatedStorage/WildRush/Revive.lua:13-24` ; `ReplicatedStorage/WildRush/ReviveView.lua` (`Sub`) | — |
| 4.16 | Les crédits de revive achetés sont **consommés automatiquement** à chaque mort (jusqu'à 3 par course), sans demander. | S:1322-1325 | Un joueur qui voulait arrêter une mauvaise partie perd ses revives payés. |
| 4.17 | Le refus de la seconde chance en pièces (« Seconde chance impossible : … ») s'affiche dans `messageLabel`, **sous le voile et le flou** (couche 1 contre 19). | S:1296 ; C:451-460 | Clic sur le bouton pièces, rien de visible. |
| 4.18 | Après un revive, la course repart tout de suite : le voile s'efface en 0,2 s, sans « 3, 2, 1 » ni petit délai. | S:1137-1182 ; C:2914-2926 | Transition brutale : on ressuscite déjà en mouvement. |

### Fin de course et résumé

| # | Friction | Où | Scénario |
|---|---|---|---|
| 4.19 | L'écran de fin est trop chargé : un titre, la ligne « DISTANCE : x m   NOUVEAU RECORD : y m » en `TextScaled`, une ligne pièces, 5 à 8 lignes qui s'animent (caisses, missions, habitats, total, captures, points de saison), un tableau d'objectifs déroulant, et **4 boutons** (REJOUER / HUB / MONTURE / ZOO). En portrait, l'écran fait 70 % de la largeur, soit des boutons d'environ 60 px avec un texte minuscule. | C:948-1023, C:1324-1400, C:1256-1321 | Sur téléphone, on doit viser des boutons de 60 px aux libellés de 10 à 12 px. |
| 4.20 | `messageLabel` reprend le résumé (« … 123m (+40 pièces) RECORD : 300 ») **par-dessus ou derrière** l'écran de fin. En portrait, ses bords dépassent sur les côtés. | C:2599-2605 | Doublon de l'écran de fin. |
| 4.21 | « MONTURE » ferme l'écran de fin et affiche les boutons du hub **sans passer par le hub** : la caméra reste sur la piste, au-dessus du cavalier éjecté. | C:1807-1812 | Un état intermédiaire étrange. Le sélecteur existe déjà au hub. |
| 4.22 | « HUB » masque l'écran de fin **avant** la réponse du serveur. Si le bateau doit être reconstruit (il l'est après chaque capture, `markHubDirty`), l'écran reste vide plusieurs secondes : piste, cavalier au sol, aucun bouton. | C:1803-1806 ; S:1024-1051 (`refreshHub`), S:1465 | Temps mort sans aucun retour visuel. |

## Étape 5 : retour au hub

Ce sont les mêmes problèmes qu'à l'étape 3, en plus du point 4.22. Après le fondu, le message de fin réapparaît puis s'efface au bout de 5 s. « MISSION TERMINÉE ! OUVRE MISSIONS POUR RÉCLAMER » est souvent arrivé **pendant** la course et a déjà disparu. Il n'y a **aucune pastille rouge** sur MISSIONS ni sur CARTE (caisses à ouvrir) : les récompenses passent inaperçues.

## Étape 6 : zoo, missions, calendrier, niveaux, carte, boutique

| # | Friction | Où |
|---|---|---|
| 6.1 | ZooUI : 5 onglets (ZOO / HABITATS / CONSTRUIRE / BOUTIQUE / CALENDRIER). L'onglet ZOO montre visiteurs, revenus, dépenses, bénéfices, satisfaction, historique, plus un renommage avec saisie de texte et « crédits ». CONSTRUIRE impose une grille déplacée avec ▲▼◀▶, « DÉPLACER ICI », « TOURNER », « POSER AUTO ». C'est une gestion complète, trop lourde pour une sortie « basique ». | `ReplicatedStorage/WildRush/ZooUIModel.lua:15-20` ; `ZooUI.lua:440-1060` |
| 6.2 | Il y a trois « boutiques » : l'icône BOUTIQUE (ShopUI en 3D), l'onglet BOUTIQUE du zoo, et l'ancien panneau « BOUTIQUE : … » (équipement des skins, ouvert depuis ShopUI). On y voit des boutons gris « R$ BIENTÔT », « INDISPONIBLE » et « BIENTÔT ». | `ShopUI.lua` ; `ZooUI.lua:1040-1050` ; C:1594-1725 |
| 6.3 | Les missions ont 3 onglets (Quotidiennes / Hebdomadaires / Succès). L'onglet Quotidiennes **commence par deux bannières d'achat** (Mule de mission, offre 7 jours) avant les missions elles-mêmes. | `StarterPlayer/StarterPlayerScripts/MissionsModel.lua:19-22` ; `MissionsUI.lua:327-345` |
| 6.4 | Les récompenses de niveau (caisses) sont rangées dans CARTE puis RÉCOMPENSES. Aucune alerte ne signale qu'une caisse attend. | `MapUI.lua:146-154` ; `CrateUI.lua` |
| 6.5 | Les textes des objectifs sont techniques : « Espèces (1 partie) », « Sans seconde chance », « Habitats niv. 3 », et « n (**seuil à venir**) », un reste de développement. | C:1184-1229 |
| 6.6 | ALBUM mélange collection et photos. Le bouton « REMPLACER LA PLUS RÉCENTE PAR LA MONTURE ACTUELLE — REMPL. » **échoue toujours**, puisque l'album ne s'ouvre qu'au hub et que le serveur exige une course en cours (« ALBUM : pas de course en cours », message caché sous le panneau, voir 3.5). | C:1740-1745 ; S:1093-1095 |
| 6.7 | Messages serveur techniques : « Récompenses en pause (synchronisation de ta session), réessaie dans un instant. », « Sauvegarde du zoo impossible… », « objectifs de l'île non terminés : <île> ». | `Services/Progress.lua:67`, `:468` ; C:1557-1559 |

## Étape 7 : sauvegarde, reconnexion, mode test Studio

- La sauvegarde est solide : verrou de session, nouvelles tentatives, profil temporaire en Studio. Je n'ai pas vu de bug bloquant dans ce que j'ai lu.
- Côté expérience, deux points gênent les tests en Studio : le tutoriel revient à chaque fois (1.3) et l'achat Robux reste sans effet (1.4).
- La console Output est remplie de messages `[RenderDiag]`, `[HubDiag]` et « WILD RUSH CLIENT/SERVER READY ». C'est du diagnostic à couper pour la sortie (`RenderDiag.lua`, `HubZoo.lua`, C:3024).
- Une mort du personnage pendant une course (reset ou chute) donne « Respawn » : retour immédiat au hub alors que l'écran de fin vient de s'ouvrir (S:2400-2401 puis `enterHub`). C'est un cas rare.

---

## Ce qu'il faut MASQUER ou REPORTER pour une sortie basique et solide

À masquer par simples interrupteurs, sans rien supprimer :
1. **PHOTO** (bouton en course) et la partie photos de l'ALBUM.
2. **Jauge COLÈRE** (le mécanisme peut rester côté serveur, invisible).
3. **SAISON** (compteur au hub, ligne du résumé, ligne en course) et le pass saisonnier en boutique.
4. **Bandeau « CIBLE / AUCUNE CIBLE »**.
5. **Ancien panneau MON ZOO** : le bouton ZOO doit ouvrir directement ZooUI.
6. Dans ZooUI : onglets **CALENDRIER**, **CONSTRUIRE** et **BOUTIQUE** ; renommage du zoo ; tableau visiteurs, dépenses et historique. Garder seulement « Habitats : encaisser + améliorer ».
7. Missions **Hebdomadaires** et **Succès**, et les **bannières d'achat** en tête des missions. Garder 3 quotidiennes.
8. Boutons **MONTURE** et **ZOO** de l'écran de fin. Garder **REJOUER** (gros) et **HUB**.
9. La ligne **« OBJECTIF BOSS »** permanente au hub : la montrer seulement quand le boss est débloqué. Le boss reste accessible depuis CARTE.
10. Articles « BIENTÔT » ou « INDISPONIBLE » en boutique, et l'ancien panneau d'équipement des skins (à reporter).
11. Diagnostics RenderDiag et HubDiag.

À garder : course, lasso, caisses, danger « ! », « Continuer ? », zoo visible au hub, habitats améliorables, missions quotidiennes, carte et boss, boutique 3D (produits en vente seulement).

---

## Verdict : lançable ?

**Pas en l'état.** Le cœur du jeu (course, saut, lasso, caisses, revive, sauvegarde) est complet et le serveur est sérieux. Mais un joueur, surtout sur mobile, va rencontrer :
- des **morts involontaires** : pouce posé 0,5 s ou glissement en diagonale, qui font sauter puis perdre ;
- **du texte partout et des superpositions** : bandeau permanent en course, panneaux qui ne masquent pas le hub, retours d'action invisibles sous les panneaux ;
- **trop de fonctions à moitié utiles** : deux zoos, trois boutiques, photo, colère, saison, calendrier, missions hebdo.

C'est exactement « ça bug, c'est frictionnel ». La bonne nouvelle : presque tout se corrige **en masquant et en simplifiant**, sans nouvelle fonction. Les 10 premières corrections ci-dessous (1 à 2 jours de travail ciblé) suffisent pour une sortie propre. Ensuite, un test Studio puis un test sur téléphone sont indispensables.

---

## Les 25 corrections qui comptent le plus

B = bloquant, G = gênant, C = cosmétique.

| # | Niv. | Fichier:ligne | Scénario concret | Correctif simple |
|---|---|---|---|---|
| 1 | B | C:2000-2014 ; `TouchGesture.lua` (`HoldTouch`) ; S:2012-2019 | Sur mobile, pouce posé immobile 0,5 s : saut dans le vide, défaite. | Supprimer l'appui long en selle (saut = glisser vers le haut uniquement) ou le passer à 1 s ou plus ; garder le toucher bref en l'air pour plonger. |
| 2 | B | C:2051 (`SWIPE_UP = 60`) | Glissement en diagonale pour esquiver : saut, défaite. | Ne compter un saut que si le mouvement est surtout vertical (\|dy\| > 2×\|dx\|), avec un seuil d'au moins 90 px. |
| 3 | B | C:1787-1798 ; C:2482 | Ouvrir ZOO ou un autre panneau laisse le sélecteur de monture, JOUER et la ligne boss par-dessus (capture v80). | `openPanel` / `shopUI:Open` / `zooUI:Open` appellent `setHubControls(false)` ; `closePanel` et les fermetures appellent `setHubControls(true)`. Mettre `Active = true` sur les fonds de panneau. |
| 4 | B | C:759-770 | En course, un bandeau de texte reste affiché en permanence et change à chaque événement. | En course, effacer `messageLabel` après 1,5 s. Mieux : ne garder en course que 3 messages (nouvelle zone, boss, nouvelle espèce) et supprimer les autres (BOUM, EN L'AIR, LASSO LANCÉ, MONTURE :, SECOUE, CHARGE, MIAM, Obstacle détruit, MISSION TERMINÉE). |
| 5 | B | C:1536-1593 (C:1563) | Deux « MON ZOO » imbriqués, avec la ligne « ZOO ÉVOLUTIF : visiteurs, habitats… ». | Le bouton ZOO ouvre directement `zooUI:Open()`. L'ancien panneau zoo n'est plus affiché (code conservé). |
| 6 | B | C:2325-2338, C:2651-2660 | Ralenti découverte : la caméra quitte le cavalier pendant que la course continue, d'où des chocs. | Supprimer le zoom (garder un petit message « NOUVELLE ESPÈCE ») ou mettre `FirstSeconds` et `NextSeconds` à 0. |
| 7 | G | C:2088-2093, C:2096-2118 ; `Guide.lua:58-60` ; C:2806-2808 | Trois commandes font sauter (Espace, E, clic maintenu) ; l'aide est fausse ou jamais visible. | PC : Espace seulement (sauter puis plonger), retirer E et le clic maintenu. Bulle : « Espace : saute, puis Espace : lasso ». Tactile : « Glisse en haut : saute, puis touche : lasso ». Supprimer l'aide de C:2806. |
| 8 | G | C:610, C:2370-2375, C:2840 | Bandeau « AUCUNE CIBLE » à chaque saut. | `targetLabel.Visible = false` en permanence ; le surlignage jaune suffit. |
| 9 | G | C:801-808, C:2800 ; `HudLayout.lua` (`raceHud`) | Bouton PHOTO inutile qui fige la vue. | Ne pas l'afficher (`Photo = false`) ; masquer la partie photos de l'album (C:1740-1758). |
| 10 | G | C:336-338, C:2824-2835 | Jauge COLÈRE sans conséquence. | `Anger = false` dans `raceHud` ; garder seulement la secousse visuelle. |
| 11 | G | S:1133 | « Continuer ? » dure 25 s. | `REVIVE_OFFER_SECONDS = 8`. |
| 12 | G | C:333 ; `Progress.lua:432-514` ; S:1296 | Retours d'achat ou d'erreur invisibles sous les panneaux et le voile. | Donner à `messageLabel` un `ZIndex` de 50 (au-dessus des panneaux et du voile) et le placer en bas de l'écran quand un panneau est ouvert. Ou passer `ZIndexBehavior` en Global et définir un ordre explicite. |
| 13 | G | C:948-1023, C:2593 | L'écran de fin a 4 petits boutons et beaucoup de lignes. | Garder REJOUER (grand, vert) et HUB ; masquer MONTURE et ZOO ; limiter à 3 lignes (Distance / Record / Pièces) ; ouvrir le tableau d'objectifs seulement en cas de passage de niveau. Plein écran en portrait. |
| 14 | G | C:2599-2605 | Le résumé apparaît aussi en `messageLabel`, en doublon de l'écran de fin. | Mettre `messageLabel.Text = ""` dans `onRunEnded`. |
| 15 | G | C:1803-1806 ; S:1024-1051 | « HUB » laisse un écran vide pendant la reconstruction du bateau. | Garder l'écran de fin (ou afficher « Retour au zoo… ») jusqu'à l'événement « Hub » ; lancer le fondu de HubZoo tout de suite. |
| 16 | G | S:2423-2441, S:2248-2258 | Un nouveau joueur voit le hub 1 à 3 s avant le tutoriel. | Si `Tutorial.active` est vrai, ne pas appeler `enterHub` dans `onCharacter` et afficher un écran de chargement uni jusqu'au canon. |
| 17 | G | C:810-833 | « II » ouvre le menu Roblox, mais la course continue. | Retirer le bouton pause (la référence a une vraie pause), ou ajouter une vraie pause côté serveur (`FreezeStart` existe déjà pour l'offre de revive). |
| 18 | G | C:2888-2897, C:2881 | Nom de la monture affiché deux ou trois fois à chaque capture. | Garder seulement l'étiquette courte (`showMountName`) et l'annonce 3D pour les rares ; plus de `messageLabel` à la capture. |
| 19 | G | aucune sélection manette | À la manette, on ne peut pas atteindre JOUER ni REJOUER. | Au hub et sur l'écran de fin : `GuiService.SelectedObject = playButton` (ou `endRetry`) ; ButtonB ferme le panneau ouvert ; Entrée ou Espace lancent JOUER sur PC. |
| 20 | G | `ZooUIModel.lua:15-20` ; `MissionsModel.lua:19-22` ; `MissionsUI.lua:327-345` | Trop de fonctions : calendrier, construction, boutique du zoo, missions hebdo et succès, bannières d'achat. | Masquer ces onglets par configuration ; laisser Habitats et Missions quotidiennes, sans bannière en tête. |
| 21 | G | C:683, C:886-890, C:2675 ; `RunSummary.lua:134` | « SAISON : 435 » partout, sans aucune utilité. | Masquer le compteur et la ligne « POINTS DE SAISON ». |
| 22 | G | `DataService.lua:276` ; `GameConfig.lua:371-373` ; S:2592 | En Studio : tutoriel à chaque test, achat Robux test sans effet. | En mode temporaire Studio, marquer le tutoriel terminé (ou ajouter un réglage `Studio.SkipTutorial`). Appliquer aussi `TestUnlockAll` au profil de secours. Afficher « Achat test : non accordé en Studio » au lieu de rien. |
| 23 | G | `GameConfig.lua:439-451` | Le jeu est entièrement muet. | Téléverser 6 sons libres de droits (canon, saut, lasso, capture, choc, caisse) et renseigner les identifiants. |
| 24 | C | C:2680-2681 ; C:1848 ; C:1209 ; `Progress.lua:67` | Textes confus ou techniques : « NIVEAU 5 (0/7) », « seuil à venir », « synchronisation de ta session ». | « BOSS : finis la Savane (0/7 objectifs) », retirer « seuil à venir », « Un instant… réessaie ». |
| 25 | C | `HudLayout.lua` (`hub`, `jumpZone`) ; C:3024 ; `RenderDiag.lua` | Rangée d'icônes remontée pour rien en portrait ; console Output remplie de diagnostics. | Ne pas réserver la zone de saut au hub (`touch = false` à l'appel de C:902) ; désactiver RenderDiag et HubDiag pour la sortie. |

À traiter ensuite (non classé) : les crédits de revive consommés sans demander (S:1322), la reprise sans « 3, 2, 1 » après un revive (S:1137), et le saut arrière silencieux dans le tutoriel (S:1186).

---

## Non vérifié (à tester dans Studio puis sur téléphone)
- Je n'ai joué aucune partie : tout vient de la lecture du code.
- Ordre d'affichage réel des Frames de même `ZIndex` (dépend de `ZIndexBehavior`) : la superposition 3.1 est confirmée par la capture, les autres sont déduites.
- Passage des touchers à travers un panneau jusqu'à JOUER : déduction, à confirmer.
- Rendu des icônes emoji (🦁📜📖🗺🛒) sur tous les appareils.
- Pendant l'audit, le texte de `Guide.lua` a changé par rapport à ma première lecture : les numéros de ligne correspondent à l'état du 2026-12-12.
