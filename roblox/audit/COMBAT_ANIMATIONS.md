# Audit des animations de combat (Jeu 3, Chipe-Œufs) : 2026-12-16

Demande du propriétaire : « Voir les animations de combat etc. ». Roblox Studio n'est pas disponible dans l'environnement de l'agent : **aucune animation n'a été vue à l'écran**. Cet audit vient de la lecture du code (BattleIntro, BattleScene, BattleUi, TypeFx, BattleLayout, Battle) et de tests exécutés dans un runtime Roblox simulé (`tests/FakeRuntime.lua`, temps virtuel). Le rendu réel (couleurs, lisibilité, fluidité, sensation) reste à regarder dans Studio : voir la liste de contrôle en fin de document.

Tests permanents : `roblox/tests/combat_anim.luau` (57 assertions, `python3 roblox/tests/run_combat_anim.py`, aussi dans `tests/run.luau` et donc dans `tools/check.py`).

## 1. Inventaire

Durées à la vitesse 1x. En 2x / 3x, tout ce qui suit la chronologie d'un tour est divisé par 2 / 3 (`BattleLayout.animSeconds`, `BattleLayout.timeline`).

| Animation | Fichier | Déclenchement | Durée | Easing | Annulation / protection |
|---|---|---|---|---|---|
| Intro « VS » (bandeaux, noms, décompte) | BattleIntro | message `start` | 2,2 s (3 s avec décompte) ; passable après 1 s | VS : Back 0,3 s ; secousse VS 0,3 s | arrêtée par `SC.close` et par un nouveau `start` (corrigé) ; bouton plein écran ZIndex 80 |
| Caméra du duel | BattleUi (DU.camera) | `start` d'un duel | 0,8 s | Sine | rendue à la fin (`DU.restore`) |
| Entrée d'un pet | BattleScene | changement de pet (vue) | 0,3 s (chute quadratique) | quadratique | attend la fin des coups (`SC.delay`) ; garde `model.Parent` |
| Sortie d'un pet | BattleScene | changement de pet | 0,22 s | linéaire ; un pet K.O. s'enfonce depuis sa pose couchée | idem |
| Élan de l'attaquant | BattleScene (lunge) | coup (`hit`) | 0,32 s (sinus) ; Attack1 / Attack2 si animateur | sin | « Passer » termine (pas = 1) ; `pz.model.Parent` vérifié |
| Message de type « ▲ Super efficace ! / ▼ Peu efficace » | BattleScene (popup) | départ du coup, AVANT le nombre | 0,8 s, monte de 22 px, gonfle 1,15x pendant 0,14 s | Quad In | `popupBox` : jamais sur cartes / grille / narration ; au plus `MAX_POPUPS` |
| Recul + flash blanc du pet touché | BattleScene (recoil) | impact (+0,16 s) | 0,3 s, flash 0,105 s | sinus amorti | couleurs relevées à la construction, restaurées une fois ; aucun recul sur un pet à terre |
| Nombre de dégâts | BattleScene (popup) | impact | 0,8 s, monte de 32 px ; gonfle 1,35x (gros coup) ou 1,15x pendant 0,14 s, plafond 22 px | Quad Out (taille), Quad In (montée) | idem message |
| Secousse de la scène (gros coup) | BattleScene (S.shake) | impact d'un gros coup | 0,22 s, ≤ 5 px (3 px mobile) | oscillation amortie | seul le monde 3D bouge (il déborde de 5 px) ; une à la fois ; « Passer », fin, destruction : remise à -5,-5 |
| Barre de PV | BattleScene | vue du tour | 0,5 s | cubique | valeur finale posée par `skip` |
| Chute K.O. | BattleScene (S.faint) | coup fatal (`hp` = 0) : impact + 0,3 s ; `ko` d'équipe | 0,35 s (Faint si animateur, sinon bascule 80° + enfoncement 0,6) | Quad Out | jamais deux fois ; le pet reste couché jusqu'au remplacement |
| Effet de type (base / spécial) | TypeFx | même instant que l'élan (chronologie partagée) | 0,5 s / 1,2 s ; persistance au sol ≤ 1 s en scène | divers (Quad, Back) | `FX.skip` (Passer, fermeture) ; ZIndex 4 en scène ; voile ≤ 0,35 (0 si effets réduits) |
| Garde / soin | BattleScene (hop, Defend) | `guard`, `heal` | 0,35 s | sin | idem élan |
| Flash du bouton Spécial | BattleScene | charge 5/5 | 0,7 s (0,35 s réduit) | sin | `skip` |
| Pastille d'ordre du tour | BattleScene | tour | 0,45 s | sin | — |
| Narration (machine à écrire) | BattleScene (setLog) | tour | 0,018 s par coupure (temps réel) + 0,45 s de tenue | — | indépendante du FPS (corrigé) |
| Écran de fin (résultat) | BattleUi | `end` | attend la fin du dernier coup (≤ 3 s), assombrissement 0,8 s, panneau 0,95 → 1 en 0,18 s | Quad Out | « Passer » l'affiche aussitôt ; un choix de récompense reçu pendant l'attente passe juste après |
| Cartes de récompense / « Continuer » | BattleUi | `pick`, `picked` | instantané | — | serveur seul juge (id + index) |
| PvP asynchrone, arène en direct | BattleUi + BattleScene | `start` avec `pvp` / `live` | mêmes animations (sol différent) | — | mêmes protections ; départ d'un joueur : client détruit, le serveur gère le forfait |

Moteur (`Battle.lua`) : **il n'existe ni coup critique ni esquive**. Rien n'a été inventé côté client pour eux. Un pet K.O. au milieu d'un combat produit `swap forced` (pas d'événement `ko`) ; `ko` n'arrive que pour une équipe entière à terre. La chute K.O. se déduit donc du champ `hp` du coup.

## 2. Chronologie d'un tour (BattleLayout.timeline)

Une seule chronologie pour la scène, les sons et les effets de type :

- un coup ou un soin occupe une case de 0,6 s (1,0 s après un spécial, dont l'effet dure 1,2 s) ;
- impact (recul, nombre, PV, secousse) 0,16 s après le départ ; un coup reste visible 0,96 s (règle : 0,6 à 1,2 s) ;
- chute K.O. à impact + 0,3 s, pendant 0,35 s ;
- remplacement d'une créature : fin de la dernière case + 0,2 s (chute comprise) ;
- un tour ne dépasse jamais 4 s à 1x (référence REFONTE_V3 §3.3) : au-delà, tout est resserré proportionnellement. Vérifié sur 40 vrais combats du moteur (plus de 100 tours, 3 vitesses).

## 3. Défauts trouvés et corrigés

| # | Défaut | Gravité | Correctif |
|---|---|---|---|
| 1 | `FX.hits` servait à la fois de fonction et de compteur : au premier `start`, `FX.hits = {0,0}` écrasait la fonction, `pcall` échouait sans bruit. **Aucun effet de type ni son d'attaque ne jouait en combat.** | Élevée | compteur renommé `FX.count` ; test de régression (mutation vérifiée : le test échoue si le bug revient) |
| 2 | Effets de type sur 0,6 s fixes : décalés de l'élan en 2x / 3x, et « Passer » ne les arrêtait pas | Moyenne | chronologie partagée + `FX.skip` (génération, poignées arrêtées) ; TypeFx accepte `speed` |
| 3 | Effets plein écran (voile, pilier Lumière, trace) au-dessus des cartes de PV | Moyenne | ZIndex 4 imposé en scène, voile plafonné à 0,35 (coupé en effets réduits), persistance ≤ 1 s |
| 4 | Spécial (1,2 s) recouvert par le coup suivant 0,6 s plus tard | Faible | case de 1,0 s après un spécial |
| 5 | Un pet K.O. au milieu du combat restait debout jusqu'au remplacement | Moyenne | chute K.O. ; plus de recul sur un pet à terre ; sortie depuis la pose couchée |
| 6 | Le résultat et l'assombrissement recouvraient l'animation du coup final | Moyenne | écran de fin différé ≤ 3 s, « Passer » l'affiche aussitôt, choix de récompense mis en file |
| 7 | Machine à écrire liée au FPS (2 fois plus lente à 30 FPS sur téléphone) | Faible | temps réel (`typeIndex`) |
| 8 | Nombres et messages pouvaient chevaucher les cartes de PV / la grille | Moyenne | `popupBox` : matrice de 17 écrans sans aucun chevauchement |
| 9 | Intro non arrêtée à la fermeture du combat | Faible | poignée gardée, `FX.stopIntro` |
| 10 | Effets programmés qui jouaient après la fermeture de la scène | Faible | garde `FX.gen` / `SC.scene` |

## 4. Retours de jeu ajoutés

Sans emoji ajouté, sans asset externe, sans instance persistante de plus dans la scène (budget de 220 instances déjà serré : 122 utilisées en 3 contre 3 avec modèles).

- secousse légère du monde 3D sur gros coup (spécial, super efficace, K.O., ≥ 25 % des PV max) : ≤ 5 px, 0,22 s ; cartes, PV et boutons immobiles ;
- flash blanc de **toutes** les pièces du pet touché (avant : le corps seul) ;
- nombres qui gonflent puis montent (1,35x gros coup, 1,15x sinon, plafond 22 px) ;
- message d'efficacité affiché avant le nombre, au-dessus de la cible, avec flèche ▲ / ▼ (déjà présent, maintenant placé hors des cartes).

Réglages : `Config.BATTLE_FX.punch = false` coupe tout (comportement d'avant), `Config.BATTLE_FX.shake = false` coupe la secousse ; le réglage existant `Config.REVEAL.forceReduced` (effets réduits partout) coupe secousse, gonflement et voile plein écran, garde le flash. Sur tactile sans clavier, secousse à 60 %. **Il n'y a pas de réglage côté joueur dans le jeu** : ce sont des constantes du développeur.

## 5. Risques et limites restants

- **Minuteur du tour (10 s)** : l'intro (2,2 s) mange une partie du premier tour, et un tour animé peut durer jusqu'à 4 s. Le joueur garde au moins 3,8 s pour choisir, mais c'est à juger en Studio. Non modifié (serveur).
- Le message de type et le nombre, tous deux déplacés par `popupBox`, peuvent se superposer **entre eux** sur un très petit écran (jamais sur une carte).
- `Highlight` ne se rend pas dans un ViewportFrame : le flash passe par les couleurs des pièces (≤ 48 pièces). Un modèle Blender d'une seule MeshPart texturée flashera peu (la texture domine).
- « Passer l'animation » n'apparaît qu'à partir du 2e combat vu ; la vitesse 2x / 3x est toujours disponible.
- `ZIndexBehavior` du `BattleGui` (créé par Client) n'est pas fixé : la solution choisie (ZIndex 4 sous les cartes) est valable en Sibling comme en Global, mais à vérifier.
- Emojis préexistants dans quelques étiquettes (✨, ⚡ des pastilles, résultats) : laissés, hors périmètre.
- Les tests tournent sous Lua 5.x (lupa) et non Luau, dans un runtime simulé : pas de rendu, pas de vraie TweenService (les tweens sont instantanés), pas de vraie physique.

## 6. À regarder en Studio (liste de contrôle)

Lancer en Play Solo (et en émulateur de téléphone « iPhone SE » / « Galaxy S » pour les points marqués *mobile*).

1. **Effets de type visibles** (correctif 1) : tour 1 de la tour, attaquer. Attendu : un effet coloré du type de ton pet part vers l'adversaire à chaque coup, avec son. Avant ce correctif, rien.
2. **Coup lisible** : attaquer plusieurs fois. Attendu : élan, puis à l'impact recul + flash blanc de tout le pet touché + nombre qui gonfle et monte. Chaque coup se lit en moins d'une seconde.
3. **Super efficace** : Feu contre Nature (ou tout avantage de type). Attendu : « ▲ Super efficace ! » apparaît au-dessus de la cible AVANT le nombre ; secousse brève et légère de la scène 3D (pas des cartes ni des boutons). Peu efficace : « ▼ Peu efficace », pas de secousse sur un petit coup.
4. **K.O. intermédiaire** : mettre K.O. un pet adverse sur 3. Attendu : le pet bascule et s'enfonce, reste couché, puis est remplacé (entrée par chute). Pas de remise debout.
5. **Spécial** : charger 5/5 et lancer le spécial. Attendu : l'effet de 1,2 s n'est pas coupé par le coup suivant ; le voile de couleur ne cache jamais les barres de PV.
6. **Vitesse 2x / 3x** : changer la vitesse puis attaquer. Attendu : effets de type, élan, sons et nombres restent alignés.
7. **« Passer l'animation »** (dès le 2e combat) : appuyer en plein tour, puis au tout dernier coup du combat. Attendu : tout s'arrête net, scène remise en place (aucun décalage résiduel), écran de fin immédiat au dernier coup.
8. **Fin de combat** : gagner sur un K.O. Attendu : on voit le coup final et la chute AVANT l'assombrissement et le résultat ; le panneau apparaît par un léger zoom (pas de rebond). Avec récompense à choisir : les cartes apparaissent juste après le résultat.
9. *Mobile* : sur l'émulateur 360 x 640 et 640 x 360 : aucun nombre ni message sur une carte de PV, la grille d'actions ou la narration ; secousse encore plus discrète ; narration au même rythme.
10. **Effets réduits** : mettre `Config.REVEAL.forceReduced = true`, rejouer 2 et 3. Attendu : flash conservé, aucune secousse, aucun gonflement, aucun voile plein écran.
11. **Fermeture pendant un tour** : fuir (ou perdre la connexion d'un duel) pendant les animations. Attendu : aucune erreur dans la sortie, aucun effet orphelin à l'écran ensuite.
12. **Minuteur** : premier tour d'un combat avec intro. Juger si le temps restant après l'intro et les animations suffit pour choisir (10 s de tour).
13. **PvP asynchrone et arène** : un combat de chaque. Attendu : mêmes animations, mêmes contrôles que ci-dessus.
14. **Modèles Blender** : un pet avec modèle (`PetModels`). Juger si le flash blanc est visible sur ses pièces.

## Retours Studio 4 (2026-12-17) : combats lisibles, jamais bloqués

Retour du propriétaire après un essai dans Studio : choisir clairement son combat, des animations qui ne bloquent jamais, une arène plus belle, des textes lisibles. Rien de ce qui suit n'a été vu à l'écran (Studio indisponible) ; tout est exécuté dans le runtime factice et dans des tests purs.

**Sources de blocage relevées (avant)** et correction :

| Source | Avant | Après |
|---|---|---|
| Intro « VS » | bouton plein écran 2,2 à 3 s, passable seulement après 1 s | passable d'un toucher après 0,3 s (`IntroPlan.SKIP_AFTER`, évite le double appui de « Combattre ») |
| Bouton « Passer » | caché au premier combat (`skipAvailable(seen >= 1)`) | toujours visible, dès le premier combat |
| Tours enchaînés | les animations d'un nouveau tour se superposaient à celles du précédent (retard qui s'accumule si on joue vite) | un nouveau tour termine aussitôt les animations du précédent (`scene.cues` incrémente `skipGen` si la scène est encore occupée) |
| Boutons d'action | jamais désactivés par une animation (vérifié) | règle écrite et testée : `BattleLayout.inputOpen` (seuls l'écran de fin et l'intro non passable bloquent), `INPUT_BLOCK_MAX = 1` s |
| Écran de fin | attend la fin du dernier coup, 3 s au plus, « Passer » l'affiche aussitôt | inchangé (ce n'est pas une action ; borné et passable) |

Test exécuté (runtime factice, `tests/retours4.luau`) : une vraie scène, des tours du moteur enchaînés ; à 0,05 s, 0,4 s et 0,75 s après chaque tour, « Attaque » est pressé : l'intention part à chaque fois (aucun état inactif), et un nouveau tour pendant les animations ne prolonge jamais la fin visible au-delà d'un coup.

**Menu « Choisis ton combat »** (`BattleLayout.fightMenu` / `menuRects`, `BattleUi` étape « menu ») : à l'ouverture de l'arène, une carte par combat : **Tour** (étage choisi avec ‹ ›, dresseur ou boss nommé, rareté adverse, difficulté Facile / Équilibré / Difficile / Très difficile d'après la puissance de l'équipe et le niveau de l'IA, puissance conseillée, aperçu de la récompense en pièces, œuf garanti au boss, combats restants) et **Classé** (trophées, gain / perte, prochain palier de saison en pièces, raison si indisponible). « Choisir » ouvre l'écran d'équipe pour CE combat ; « ‹ Combats » y ramène. Combats de PNJ et tutoriel : écran d'équipe direct (combat déjà choisi). Téléphone : une colonne sous 460 px, boutons de 44 px, textes de 12 px et plus avec contour sombre.

**Arène** : ciel, lumière et bannières à la couleur du type du pet adverse (`BattleLayout.ambience`, sol inchangé : sable = classé / duel, herbe = tour / PNJ) ; gradins en arc (5 segments, 3 sur mobile) et bannières, ajoutés en DERNIER dans le budget (`BattleLayout.plan`, estimation <= 200 sous le plafond de 220, testée pour 1 à 6 pets par camp) ; cartes de PV en relief (dégradé de carte, barre de PV bombée : +2 instances par carte, `COST.card` 16) ; contour sombre léger sur tous les textes de la scène (aucune instance en plus).

À regarder dans Studio : lisibilité du menu sur téléphone, couleur des bannières et du ciel pour les 9 types, gradins visibles dans le cadrage de la caméra (rayon 40), contraste des textes sur fond clair (herbe).
