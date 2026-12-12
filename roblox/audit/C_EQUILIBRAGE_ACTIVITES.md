# C : audit équilibrage (vol d'œufs, IA des gardiens, progression, équité, activités), lecture seule + mesures

Tête auditée : `aa36d35` (arbre principal, branche `claude/lucid-wozniak-o23lf0`). Un autre agent modifie `Main.server.lua`, `Config.lua`, `Assets.lua` (textures) hors commit : les numéros de ligne ci-dessous sont ceux de `aa36d35` (`git show aa36d35:...`), à ±30 dans l'arbre de travail. **Aucun code du jeu modifié, rien commité.**
Étiquettes : **[CODE]** établi par la lecture ; **[SIM]** mesuré avec un modèle (robots, 5 graines ou 150-200 essais, hypothèses écrites) ; **[STUDIO]** à confirmer en jeu (aucun rendu ni Studio ici). Les simulations donnent des ORDRES DE GRANDEUR : un joueur réel est plus malin ou plus maladroit que les robots.
Base de contrôle : `python3 roblox/tools/run_tests.py` sur `aa36d35` = **5213 réussis, 0 échoué** (lancé avant tout calcul ; l'audit ne change aucun fichier du jeu).
Scripts de mesure (hors dépôt, à recopier dans `roblox/tests/` par l'agent qui implémente) : `/tmp/claude-0/-home-user-APPS-VIE/e36dcabf-6b25-5a70-94a0-6ff23674b340/scratchpad/` : `EconomyT.lua` + `econ_theft.py` / `run3-6.py` (économie avec canal de vol), `sim_ai.lua` + `ai_run.py` / `ai_old.py` / `tune*.py` (vol contre gardiens, ancienne et nouvelle IA), `geo*.py`, `bases2.py` (géométrie), `idle.py` (temps morts).

---------------------------------------------------------------------------
## RÉSUMÉ : les 8 constats les plus graves

1. **Exploit de la zone sûre (P1)** : aucun gardien ne cible un joueur à moins de `GUARD.safeRadius` = 16 studs de l'entrée, et le serveur accepte un vol à <= 18 studs du nid (prompt client 10). Les nids n°1 de **Mara (21,6 studs de l'entrée)** et de **Zed (22,0)** sont donc volables **depuis la zone sûre, sans aucun risque** : 100 % de réussite simulée, zéro dégât, vitesse 0 comprise. Le nid sud-ouest de Gus (7,3) aussi. C'est le « moins de 2 minutes chez Mara ».
2. **Le vol ignore l'économie** : un œuf volé est gratuit mais a la valeur d'un œuf acheté. Espérance par vol : **Mara 1,36 M de pièces** (18 % de Légendaire), **Zed 1,43 Md** (22 % Mythique, 3 % Ultra Rare) ; le joueur actif gagne 4 665 pièces en 5 min et 16 M en 1 h. Simulé (Mara + Zed, joueur actif) : Légendaire à **16 min au lieu de 1,3 h**, Mythique **19 min au lieu de 10,9 h**, Ultra Rare **1,6 h au lieu de 3 j**, maison 8 en **2 j au lieu de 9 j**.
3. **Mara s'ouvre au chapitre 3 (~4 min : éclosion 12 s + 1 vol chez Gus + 45 s de piste, estimation) et Zed au chapitre 6 (~10-15 min : 5 vols chez Mara + un pet Épique)** ; le chapitre « Souffle court » (45 s de piste) donne +36 de vitesse = **25,4 studs/s**, plus vite que le loup de Mara (19) et quasi autant que l'ours de Zed (26) : les vitesses des gardiens sont sans effet sur un joueur entraîné.
4. **L'IA des gardiens a des angles morts** : patrouille 1D (±12 studs sur l'axe X), cône aligné sur la voie de patrouille, nids sur les flancs ; les gardiens sont **bornés au disque (rayon - 14)** alors que les nids sont à 8-23 studs du bord : fuir = sortir du disque en 0,5-1,4 s ; l'alarme des pièges rend les gardiens **aveugles 2,5 s** (état « perte de cible » sans balayage).
5. **Revente d'œuf volé** (`actions.sellEgg`, 25 % du prix, aucune limite) : un Légendaire volé = 1,9 M de pièces immédiates.
6. **Château sans plafond** : chaque victoire rapide (<= 3 min, 0 défaite) donne un œuf Légendaire + 15 min de revenu ; aucune limite quotidienne [CODE `castleFinish`, 2238].
7. **Réapparition des nids : la config est morte** (`Config.TERR.*.respawn` jamais lu) ; le code utilise 9-16 s x (1 + (rival-1) x 0,3) : Mara 11,7-20,8 s, Zed 14,4-25,6 s (au lieu de 12-21 et 18-32 prévus), enclos sauvage et Gus 9-16 s.
8. **Latent** : quand les raretés 8 et 10 seront publiées, les poids de Zed (0,5 % et 0,1 %) donneront des Secret / Divin **125x et 400x plus souvent que le tapis** (0,004 % / 0,00025 %), contre « Divin ≈ 2 mois » (RYTHME_NOTES).

Bonne nouvelle : l'économie PURE (boutique + tapis) est dans ses cibles de design (lot 9/16) ; la changer est du bruit (voir D). Le correctif est dans le **vol** et dans quelques plafonds, pas dans les prix.

---------------------------------------------------------------------------
## A. VOL D'ŒUFS : mesures par zone

### A.1 Mécanique actuelle [CODE]
- Prise d'un œuf de nid : handler de prompt `kind == "Nest"`, `Main.server.lua:1508-1540`. Contrôles : sac (`carryCap` = 1 + niveau Grand sac, max 4), distance joueur-nid <= 18 (`:1510`), zone débloquée (`Config.zoneUnlocked`, histoire : Mara chapitre 3, Zed chapitre 6, `Config.ZONES` :1770), maintien >= 0,7 x `stealTime` (contrôle `holds[player]` du même handler), `lastSteal` 0,3 s.
- Maintien (s) = `TERR.hold` x 0,85^(Doigts agiles) (`Config.stealTime` :300) : sauvage 0,8 ; Gus 1,3 ; Mara 2,2 ; Zed 3,5.
- Réapparition : `n.rt = U(9,16) x (1 + (rival-1) x 0,3)` (`Main:1522`, boucle `:2456`). `Config.TERR[...].respawn` n'est jamais lu (`grep \.respawn` : aucun). Réel : sauvage 9-16 (rival 1), Gus 9-16, **Mara 11,7-20,8 (moy. 16,3)**, **Zed 14,4-25,6 (moy. 20)**. Nids partagés entre les 5 joueurs du serveur.
- Alarme du nid (Mara 0,9 s, Zed 1,2 s) : le gardien le plus proche CHARGE ; s'il touche le voleur, l'œuf retourne au nid. **Aucune charge si le voleur est en zone sûre** (`Main:1837`).
- Surveillance : voir B. Vigilance : +15 % de vue et d'ouïe par vol, plafond +45 %, 60 s (`Config.VIGILANCE` :2335) ; ne touche ni la vitesse ni le délai de réaction.
- Fraîcheur Zed : Légendaire+ refroidit après 75 s (`Traps.freshDeadline`, `Traps.lua:189`). Trajet max base -> entrée de Zed < 30 s : **la fraîcheur ne gêne jamais** [SIM/calcul].
- Poids de rareté des nids (`Config.TERR`, repliés sur les raretés publiées 1, 3, 4, 5, 6, 7 par `Config.foldWeights`) : sauvage 100 % Commun ; Gus 80 % Commun / 17 % Rare / 3 % Épique ; **Mara 10 % Commun / 35 % Rare / 37 % Épique / 18 % Légendaire** ; **Zed 30 % Épique / 45 % Légendaire / 22 % Mythique / 3 % Ultra Rare**.

### A.2 Géométrie mesurée (Python/lupa sur `Config`) [SIM-géométrie]
Entrée = point du bord vers la place (Zed : la herse). « Zone sûre » = disque de 16 autour. Joueur à 9 studs du nid (prompt 10).

| Zone | Nid | Dist. entrée | Volable depuis la zone sûre ? | Sortie du disque | Distance mini à une patrouille (vue) |
|---|---|---|---|---|---|
| Sauvage (r12, 0 gardien) | 1/2/3 | 10 / 12 / 15,5 | oui (3 nids dedans) | <= 12 | aucune |
| Gus NO (vue 16) | 1/2/3 | 47 / 69 / 31 | non | 12 / 11 / 15 | 21,5 / 19,8 / 25 : **hors de toute vue** |
| Gus SO (vue 16) | 1/2/3 | 59 / 59 / **7,3** | **n°3 : dans la zone sûre** | 8 / 10 / 6,5 | 23,9 / 30 / 23,4 : hors de toute vue |
| **Mara** (vue 28, r42) | 1/2/3 | **21,6** / 52 / 69 | **n°1 : OUI** (5,6 hors du disque, prompt 10) | 19,6 / 17 / 11,6 | 12 / 17 / **28,0** (nid 3 : jamais dans le cône) |
| **Zed** (vue 32, r38) | 1/2/3 | **22,0** / 53 / 55 | **n°1 : OUI** | 11 / 23 / 11 | 5 / 5 / 5 |

Les gardiens sont bornés à `max(r - 14, dPost + patrouille + 0,5)` du centre (28 pour Mara, 24-30 pour Zed, Builder:2612) : un voleur qui franchit le bord du disque est intouchable.

### A.3 Temps et risque par zone, joueur actif [SIM]
Cycle d'un aller-retour (bord de base -> poste à 9 studs du nid -> maintien -> retour, 16 studs/s, retour x0,95 / x0,9 en portant) :

| Cible | B1 | B2 | B3 | B4 | B5 |
|---|---|---|---|---|---|
| Enclos sauvage nid 2 (maintien 0,8 s) | **7 s** | 32 | 14 | 33 | 29 |
| Mara nid 1 (2,2 s) | 26 | 35 | 20 | 15 | **14** |
| Zed nid 1 (3,5 s) | 31 | 60 | **15** | 55 | 39 |

Plancher réel = réapparition : **Mara ~18,5 s (3,2 œufs/min/nid), Zed ~23,5 s (2,5/min)**. Chez Mara depuis B5/B4 (cycle < réapparition) : **~6,5 œufs en 2 min : 0,65 Commun, 2,3 Rare, 2,4 Épique, 1,2 Légendaire** (sac de 1 : un aller-retour par œuf).
Réussite simulée (robots, `sim_ai.lua`, ancienne IA, 200 essais, vitesse 0 / 36) :

| Zone | « naïf » (ligne droite) | « stand-off » (zone sûre) | « avisé » (guette, flanc, sortie au bord) |
|---|---|---|---|
| Gus | 100 / 100 % | 100 / 100 % | 100 / 100 % |
| Mara | 47 / 72 % | **100 / 100 %, 0 dégât** | 100 % **si** il traverse un fil (voir B.3) |
| Zed | 18 / 50 % | **100 / 100 %, 0 dégât** | 0-6 % (3 gardiens à 5 studs, charge de l'alarme) |

Zed est dur pour le voleur naïf ou avisé mais gratuit pour le « stand-off ». Les tests existants (`SimSteal.lua` : Mara 30-70 %, Zed < 30 % à vitesse 0) ne modélisent ni la zone sûre exploitée ni le flanc : ils restent verts alors que l'exploit existe. Mes robots donnent des taux plus bas que `SimSteal` (Zed v30 : 50 % ici contre 94 %) car j'ai repris la patrouille à pauses et le demi-tour progressif de la vague 1.

### A.4 Corrections du VOL (distinctes de l'économie)
| # | Changement | Valeur avant -> après | Effet mesuré |
|---|---|---|---|
| V1 | `Config.GUARD.safeRadius` | 16 -> **8** | Zed stand-off 100 -> **0 %** (ancienne IA) |
| V2 | Serveur : refuser le maintien d'un nid gardé si le voleur est à moins de `safeRadius` de l'entrée (message « Avance vers le nid ») ; le voleur PORTANT un œuf de ce territoire n'a plus la zone sûre (`safeSpot` faux pour lui) | nouvelle règle (`Main:1510`, `safeSpot` :1713, `candidate` :1725) | Mara stand-off reste 100 % avec l'ancienne IA (angle mort du flanc) : V1+V2 ne suffisent PAS pour Mara, il faut l'IA (B) |
| V3 | **Brancher** `Config.TERR[*].respawn` (la boucle utilise `rng:NextNumber(r[1], r[2])`) et le fixer : sauvage {20,30}, Gus {20,32}, **Mara {40,70}**, **Zed {60,100}** | codé 9-16 x (1+(rival-1) x 0,3) | débit serveur Mara 3,2 -> ~1,1 œuf/min/nid |
| V4 | **Cooldown par joueur et par territoire** (nouveau `Config.STEAL_COOLDOWN` = { gus = 20, mara = 60, zed = 120 } s) | aucun | égalise toutes les bases (A.3 : le trajet max est 35 s Mara, 60 s Zed) ; voir E |
| V5 | **Verrou de rareté du nid** : un œuf de rareté > (meilleure rareté de pet obtenue) ne peut pas être pris (Mara : plafond +0, Zed : plafond -1) ; le client masque l'invite (même mécanisme que `ZoneGate`/`Rival`), le serveur refuse avec « Verrouillé : fais d'abord éclore un pet <rareté> » | aucun | voir D.3 : jalons à +-10 % du rythme de base |
| V6 | Poids Mara `{0,20,45,30,5,...}` (Commun 20, Rare 45, Épique 30, Légendaire 5) ; Zed `{0,0,0,45,40,14,1,0,0,0}` (Ultra Rare 1 %, **r8 et r10 = 0**) | Mara 10/35/37/18, Zed 30/45/22/3 + 0,5 + 0,1 | espérance par vol Mara 1,36 M -> 0,43 M ; Zed 1,43 Md -> 0,5 Md (avant verrou) |
| V7 | `actions.sellEgg` : un œuf d'origine `og = "g"` (gagné en jouant) se revend `min(25 % du prix, 3 min de revenu)` | 25 % du prix | supprime le canal 340 k pièces/vol ; **simulé : œufs volés tous revendus avec V1-V6 : jalons entre -10 % et +35 % de la base (maison 5 : 2,0 -> 2,7 h)** ; avec V7 on revient vers +-12 % |
| V8 | Château : plafond quotidien d'œufs Légendaire (3 / jour UTC), au-delà pièces seules | illimité | à valider avec l'utilisateur (c'est un mode de jeu) |

---------------------------------------------------------------------------
## B. IA DES GARDIENS

### B.1 IA actuelle [CODE]
`Guard.lua` (pur, 204 + vague 1) + `Main.server.lua:1588-2010` (applique). Un gardien par poste (`Config.TERR.*.posts`, `Builder.lua:2599-2617`) : Gus 1 par territoire, Mara 2, Zed 3.
- **Détection** : `Guard.perceive` = vue (cône `viewAngle`, distance `viewDist`, sans aucun obstacle) + ouïe (`hearRadius` x bruit : immobile = 0, < 12 studs/s = 0,4, sinon 1). Cible = le joueur le plus proche non « à l'abri » (`candidate` :1725, scan toutes les 0,15 s, rayon `max(vue, ouïe) + 2`). Vigilance +15 %/vol.
- **Patrouille** (vague 1) : points de passage sur **l'axe X seulement** (`Guard.patrolStep`, ±4 à ±12 studs autour du poste, pauses 1,5-3 s, regard qui balaie ±40°).
- **États** (`Guard.nextState`) : patrol -> alert (voit ou entend ; ~0,6 s de réaction pour Mara et Zed, 1,6 s pour Gus ; le commentaire de `Main:1585` « Mara 0,9 s, Zed 0,5 s » est périmé : seul Gus a un `alertDelay`) -> chase -> lostChase (2,5 s vers la dernière position) -> return. Abandon à 45 studs.
- **Poursuite** : ligne droite ou `PathfindingService` (recalcul 0,8 s), vitesse `guardSpeed` : Gus 9,5 ; Mara 19 ; Zed 26. Coup : 10 / 25 / 28 pv, portée 4,5, cooldown 1,2 s, invulnérabilité 1,6 s ; **Gus ne blesse pas** (renvoi à la base, 6 s de répit).
- **Réaction au vol** : `nestAlarm` -> `pendingCharges` -> le gardien le plus proche en chase après 0,9 / 1,2 s ; s'il touche, l'œuf retourne au nid (`Main:1659`).
- **Interception** : **n'existe pas** (`Config.INTERCEPT = {enabled=false}` n'est lu nulle part). Les corbeaux (`Raven.lua`) sont le vol À DISTANCE entre joueurs, sans lien avec les gardiens. Les bases n'ont aucun gardien (alarme niveau 3, chien niveau 5 : ralentit x0,7 pendant 3 s).
- **Retour** : marche à 1,6 x la vitesse de patrouille jusqu'au poste.

### B.2 Failles exploitables [CODE + SIM]
1. **Zone sûre d'entrée (A.2)** : exploit complet.
2. **Patrouille 1D, cône dans l'axe** : Mara/Gus regardent ±X, les nids sont au nord ou au sud de la voie. Nid 3 de Mara à 28,0 de la voie (= `viewDist`) : **jamais vu**. Nid 1 de Mara : vu seulement quand le gardien est à l'ouest ou pendant ses balayages de pause.
3. **Gus** : tous ses nids sont à 20-30 studs de sa voie pour une vue de 16 : il ne voit jamais un voleur aux nids. Le chien est décoratif (voulu « clément », mais il n'enseigne rien).
4. **Ouïe nulle à l'arrêt** : maintenir le bouton = bruit 0.
5. **Bornage** : fuir = sortir du disque (0,5-1,4 s depuis les nids) ; la charge d'alarme (0,9-1,2 s) arrive quand le voleur est déjà dehors.
6. **Alarme = cécité** : `alarmGuards` (Main:2005) met les gardiens en `lostChase` sans cible ; ce état ne balaie pas (`Main:1853` ne scanne qu'en patrol/alert/return) : aveugles 2,5 s puis retour. Un fil à clochettes traversé EXPRÈS vide la voie : voleur avisé 100 % réussi avec traversée de fil contre 0 % en l'évitant (Mara, ancienne IA, 200 essais) [SIM]. Cooldown du fil 4 s : on peut enchaîner.
7. **Pas d'occlusion** : les gardiens voient à travers arbres, murs, maisons ; en retour aucune cachette n'existe.
8. **Vitesse** : joueur entraîné (25,4 studs/s) > loup (19) ; l'ours (26) ne rattrape qu'un porteur (x0,9).
9. **Un seul gardien charge** ; les autres ne coupent jamais la sortie.
10. Les vitesses de poursuite sont fixes : aucune adaptation à un joueur entraîné (la piste est un achat/entraînement sans plafond de vitesse : `walkSpeed` max 60).

### B.3 IA proposée : « Chasseur à soupçon » (module pur `GuardAI.lua`, tout dans `Config.GUARD_AI`)
Remplace `Guard.nextState` + la boucle de mouvement ; `Guard.sees/hears/noise/turn/scanLook/clampToDisc/applyDamage/regen/vigilance` sont CONSERVÉS (les tests actuels de `Guard` restent verts).
États : **patrol -> suspect -> chase -> intercept (autres gardiens, sur alarme) -> search -> return**.
- **Soupçon** `sus` (0..1,2) : `+dt/react x (1 + (1 - d/viewDist))` quand il voit (plus il est près, plus vite) ; `+0,5 dt/react` quand il entend seulement ; `-susDecay x dt` sinon. `sus >= 0,35` : suspect (s'arrête, regarde, avance au pas vers la dernière position) ; `sus >= 1` : chase ; `sus = 0` pendant 1,5 s : retour.
- **Temps de réaction** = `react` (tout le paramétrage est par personnage, B.4). **Perte de cible** : `chase` -> `search` après `loseT x 0,4` s sans voir ni entendre ; `search` dure `loseT` s (va à la dernière position puis balaie 360°), puis `return`.
- **Cône + occlusion simple** : `Guard.sees` + `GuardAI.occluded(g, t, occluders)` : segment gardien-cible contre une liste de cercles `{x, z, r}` (troncs, rochers, maisons : les 50 colliders par catégorie de `PropColliders` existent déjà, Scenery vague 1) ; <= 20 cercles par territoire, coût négligeable, 100 % pur et testable. Un buisson bas (`soft = true`) divise le gain de soupçon par 2.
- **Interception** : à l'alarme du nid, le plus proche -> chase ; **les autres -> intercept** : courent au point du bord (ou de la laisse) le plus proche du voleur, puis chase s'ils le voient. En chase, visée avec avance `lead` s (position + vitesse x lead dans la direction de sortie) : plus de poursuite en ligne droite derrière un joueur plus rapide.
- **Laisse** : `leash` studs de poursuite hors du disque (Mara 10, Zed 4 : douve/murs), jamais dans une zone sûre (place, bases).
- **Vitesse adaptative** : `guardSpeed = max(base, min(cap, k x vitesse de marche du voleur))` (Mara k 0,9 cap 26 ; Zed k 1,0 cap 34) : un joueur à 25 studs/s est rattrapable, un joueur à 60 reste plus rapide (l'achat de vitesse garde sa valeur).
- **Alarme sans cécité** : `alarmGuards` passe en `search` avec `sus = 0,6` (ils CHERCHENT, ne sont plus aveugles).
- **Zone sûre** : `safeRadius` 8 ; ne protège plus le porteur d'un œuf du territoire (V1/V2).
- **Patrouille 2D** : boîte `[cx +- half] x [pz +- depth]` (depth Mara 9, Zed 6, Gus 12) pour couvrir les flancs des nids.

### B.4 Paramètres initiaux par personnage (`Config.GUARD_AI`) et mesure
| Paramètre | Gus (chien) | Mara (loup) | Zed (ours) |
|---|---|---|---|
| viewDist / viewAngle | 18 / 90 | **28 / 120** (mesuré) | 34 / 90 |
| hearRadius (marche) | **12** | **10** | 9 |
| react (s) | 1,6 | **2,0** | 1,4 |
| loseT (s) / susDecay | 3 / 0,5 | **5 / 0,6** | 8 / 0,4 |
| lead (s) | 0 | **0,5** | 0,3 |
| vitesse base / k / cap | 9,5 / - / - | **19 / 0,9 / 26** | 26 / 1,0 / 34 |
| turnRate (°/s) | 270 | 360 | **140** |
| patrouille depth | 12 | **9** | 6 (+ circuit de la cour) |
| leash | 0 | **10** | 4 |
| intercept / charge | non / non | **oui / oui** | oui + herse |
Gras = valeurs simulées (`tune2/3.py`, Mara 150 essais, nids inchangés, safeRadius 8, voleur marqué, retaken par le gardien de charge seulement). Les autres colonnes sont des valeurs de départ NON réglées (je n'ai pas fini de régler Zed : mon prototype laisse un trou au flanc de la herse, stand-off Zed 99 % avec la nouvelle IA, et le « naïf » reste bloqué faute de calme ; **le réglage se fait avec le test pur ci-dessous, pas ici**).
Résultats Mara, `v0 / v36` (vitesse 0 / après la piste de l'histoire) :
| Voleur | Ancienne IA | Nouvelle IA (Q1) |
|---|---|---|
| naïf | 47 / 72 % | **18 / 17 %** |
| stand-off | **100 / 100 %** | **0 / 0 %** |
| avisé (fils évités) | 0 / 2 % ; 100 % en traversant un fil | **15 / 51 %** |
Lecture : la nouvelle IA est plus dure pour le naïf (trop : cible 30-45 %, à détendre par `react` 2,5 et `loseT` 4) et récompense l'avisé (+36 points de v0 à v36 : la vitesse reste utile). L'exploit de stand-off est fermé.

### B.5 Fichiers et tests
- Fichiers : **nouveau** `ReplicatedStorage/GuardAI.lua` (pur) ; `Config.lua` (bloc `GUARD_AI`, `GUARD.safeRadius`) ; `Main.server.lua` (`guardsStep` ~:1791-1990, `alarmGuards` :2005, `candidate`, `safeSpot`) ; `Builder.lua:2599-2617` (patrouille 2D, posts) ; `Scenery.lua` (liste des cercles d'occlusion déjà posés pour les colliders).
- Tests purs à créer (`tests/guardai.luau` + `run_guardai.py`, runner lupa existant) : (1) cône et distance (tables d'angles) ; (2) occlusion : segment-cercle (tangent, dedans, derrière) ; (3) soupçon monotone, décroît, bornes ; (4) transitions complètes (aucun état mort, retour toujours atteint) ; (5) intercept : cible dans le disque + laisse ; (6) vitesse adaptative bornée ; (7) **simulation** (portage de `sim_ai.lua`, 3 voleurs x 3 vitesses, graine fixe) : bandes **Mara naïf 25-50 %, stand-off <= 10 %, avisé >= naïf + 15 points ; Zed naïf 5-25 %, stand-off <= 5 %**. Garder `SimSteal.lua` tant que l'ancienne IA existe.
- Régression : `Guard.nextState` utilisé par `SimSteal` et par le Château (chevaliers non concernés). **Risque moyen** (boucle de 200 lignes de Main, tests e2e `run.luau` « Refonte lot 4 »). Priorité **P1** pour V1/V2 + alarme sans cécité ; **P2** pour le reste de l'IA.

---------------------------------------------------------------------------
## C. MARA ET GUS, INDIVIDUELLEMENT (et Zed)

| | Gus (chien) | Mara (loup) | Zed (ours) |
|---|---|---|---|
| Rôle voulu | initiation, clément | chasseuse rapide | forteresse à pièges |
| Aujourd'hui [CODE] | vue 16/80°, ouïe 7, 9,5 studs/s, ne blesse pas, **ne voit jamais les nids** | vue 28/110°, ouïe 14, 19 studs/s, 25 pv, 2 loups, fils + boue | vue 32/120°, ouïe 16, 26 studs/s, 28 pv, 3 ours, herse + dalles + lanternes |
| Prévisible / exploitable | nid SO n°3 dans la zone sûre ; 100 % de réussite | **nid 1 à 21,6 de l'entrée** ; flancs hors cône ; fils = leurre ; 3 nids à 12-28 de la voie | nid 1 à 22 de la herse ; maintien 3,5 s |
| Protège ? | non | partiellement (coups, mais fuite en 1,2 s) | oui hors exploit (18 % naïf) |
| Proposé | patrouille depth 12 + « attrape » le voleur qui s'attarde > 3 s près d'un nid (renvoi sans perte, comme aujourd'hui) ; ouïe 12 (chien) : il aboie, il ne mord pas | IA B.4 ; nid 1 de (65,70) à ~(70,86) (**>= 32 studs de l'entrée**) ; deux gardiens aux postes (72,82) et (100,82) conservés ; fils recalculés sur l'entrée | safeRadius 8 ; nid 1 de (240,-160) à ~(246,-172) (**>= 35 de la herse**) ; ours lent à tourner (140°/s), vue étroite 90° : évitable par zigzag |
Je n'ai pas validé les nouvelles positions de nid dans la simulation (mon essai avec nids déplacés dépassait trop la difficulté : le nid se retrouvait dans la boîte de patrouille). À régler avec le test pur, en gardant : distance entrée-nid >= 30, distance bord-nid >= 15, au moins un point de patrouille à <= 0,6 x vue du nid.
Risque : déplacer un nid change la carte (Scenery.marker, tertres, Parts) ; prévoir `tests/monde.luau` (poches, collisions). Priorité **P2**.

---------------------------------------------------------------------------
## D. PROGRESSION : mesures et cibles

### D.1 Rythme de l'économie pure [SIM]
`python3 roblox/tools/sim_economy.py rythme 300` (5 graines, joueur actif sans vol, quêtes ni événements) et ma variante à 5 graines identique (`EconomyT.lua` sans canal de vol : mêmes valeurs au bit près que la base) :

| Jalon | Mesuré (médiane ; min-max des graines) | Cible lots 9/16 (±25 %) |
|---|---|---|
| 1re éclosion | 12 s | 10-15 s |
| Pet Rare (r3) / Épique (r4) | 3 m 17 s (2:17-3:25) / 12 m 43 (12:30-15:05) | 3 min / 15 min |
| Légendaire (r5) | 1,3 h (1,3-1,6) | 1,5-2 h |
| Mythique (r6) | 10,9 h (9,4-12,3) | 6-10 h (élargi 4,5-12,5) |
| Ultra Rare (r7) | 3,0 j (2,7-3,5) | 2-3 j |
| Maison 2 / 3 / 4 / 5 | 2 m 45 / 13 m 05 / 30 m 03 / 2,0 h | 3 / 12 / 40 min (30-50) / 2 h |
| Maison 6 / 7 / 8 | 5,7 h / 40,2 h / 8,9-10,2 j | 6 h / 2 j / 10 j |
Revenu médian (pièces/s) : 3 à 1 min, 26 à 5 min, 431 à 10 min, 1 066 à 15 min, 4 312 à 30 min, 9 607 à 1 h, 15 840 à 2 h, 69 199 à 6 h, 217 864 à 24 h. Éclosions : 42 en 5 min, 87 en 10 min, 192 en 1 h. Pièces gagnées : 4,7 k (5 min), 282 k (15 min), 16,1 M (1 h), 10 Md (24 h).
Premiers achats d'amélioration (graine 1) : emplacement 1 à 6 min, 4 à 23 min, 6 à 1,3 h, 8 à 7 h ; Incubateur 4 à 9 min, 10 à 6,2 h ; Trèfle 5 à 26 min, 10 à 7,5 h.
**Verdict** : l'enchaînement est déjà progressif (rapports entre maisons successives : x4,7, x2,3, x4, x2,9, x7, x5,4). Les niveaux 2-3 sont accessibles (3 et 13 min), le palier dur est à partir du niveau 5.

### D.2 Temps morts (« temps d'inactivité » demandé en F) [SIM, `idle.py`]
Robot actif ; temps mort = intervalles de plus de 90 s sans achat, éclosion ni amélioration (hors quêtes, combat, vol, événements : donc c'est ce qu'il reste à occuper) :
| Fenêtre | Part de temps mort (5 graines) | Plus long intervalle |
|---|---|---|
| 0-15 min | 0 % | 26-41 s |
| 15-60 min | 8-36 % | 219-409 s |
| 1-2 h | 71-89 % | 640-785 s |
| 2-6 h | 66-92 % | 310-2 340 s |
| 6-24 h | 95-99 % | 5 350-7 530 s |
Au-delà de 1 h, l'écran d'éclosion est le seul contenu : c'est là que les activités du F doivent apporter du jeu.

### D.3 Effet du vol sur le rythme [SIM, `run3-6.py`]
Canal de vol greffé sur le robot (Gus dès 1 min, Mara dès 5 min, Zed dès le 1er pet Épique + 10 min ; œufs éclos, 5 graines, médianes, 240-336 h simulées) :

| Scénario | Épique | Légend. | Mythique | Ultra | M2 | M3 | M4 | M5 | M6 | M7 | M8 |
|---|---|---|---|---|---|---|---|---|---|---|---|
| 0 Base (aucun vol) | 12:43 | 1,3 h | 10,9 h | 3,0 j | 2:45 | 13:05 | 30:03 | 2,0 h | 5,7 h | 40 h | 8,9-10 j |
| 1 Gus seul | 13:00 | 1,5 h | 11,4 h | 2,7 j | 2:44 | 11:42 | 31:10 | 2,4 h | 6,3 h | 39 h | 9,0 j |
| 2 **Actuel** (Mara .9 / 40 s, Zed .7 / 60 s) | **7:49** | **16:13** | **18:48** | **1,6 h** | 2:44 | 11:32 | 21:51 | **28:01** | 1,1 h | **5,6 h** | **2,0 j** |
| 2b Actuel, œufs volés revendus | 11:40 | 19:41 | 38:28 | 7,5 h | 2:44 | 11:42 | 18:31 | 28:19 | 44 min | 5,2 h | > 3 j |
| 3 Exploit fermé seul (Mara .72, Zed .5) | 7:49 | 16:16 | 22:56 | 23 min* | 2:44 | 11:44 | 23:01 | 28:56 | 1,4 h | 7,5 h | 2,4 j |
| 6 Verrou +1 + poids actuels | 7:49 | 16:16 | 27:09 | 1,3 h | 2:44 | 11:39 | 25:31 | 37:29 | 1,3 h | 6,0 h | 2,3 j |
| 6' Verrou +0 + poids actuels | 13:00 | 1,3 h | 7,3 h | 42 h | 2:44 | 11:39 | 28:59 | 1,4 h | 2,7 h | 13 h | 3,6 j |
| 7 Verrou +0, poids neufs, cooldown 45/90, p .5/.35 | 10:12 | 1,6 h | 9,3 h | 2,2 j | 2:44 | 11:49 | 27:44 | 1,8 h | 4,3 h | 22 h | 6,9 j |
| **P Recommandé** : Mara verrou +0, 60 s, p .5, poids neufs ; Zed verrou -1, 120 s, p .35, poids neufs | **11:01** | **1,6 h** | **10,6 h** | **2,9 j** | 2:44 | 11:36 | 30:28 | 1,8 h | 5,8 h | 37 h | 9,0 j |
| P, œufs volés tous revendus (25 %) | 11:01 | 1,5 h | 9,8 h | 3,1 j | 2:44 | 11:53 | 37:17 | 2,7 h | 5,9 h | 38 h | 8,4 j |
(*) scénario 3 : l'Ultra Rare sort de Zed (3 %) avant que le robot n'ait la Mythique, ce qui illustre le saut de raretés que le verrou V5 supprime.
Lecture : le vol actuel avance chaque jalon de **x2 à x30**. Le paquet « P » (V3-V6) ramène TOUS les jalons à +-12 % de la base ; si l'on revend tous les œufs volés, le pire écart est +35 % (maison 5), d'où V7. Le vol reste utile (maisons 4-7 à -10 %), mais n'est plus une accélération.
Hypothèses du canal de vol (à confirmer en jeu [STUDIO]) : cycle 40-60 s avec trajet ; réussite p ; nids pas partagés (en vrai 5 joueurs se les disputent : débit serveur plafonné, donc ces nombres sont des MAJORANTS) ; le robot ne joue ni quêtes, ni Château.

### D.4 Valeurs de Config à modifier : vol vs économie
**Vol (risque, temps)** : A.4 V1-V7 (+ `Config.TERR`, `GUARD.safeRadius`, `STEAL_COOLDOWN`, `TERR.respawn` branché). **Mesuré** : D.3 ligne P.
**Économie pure : NE PAS TOUCHER.** Essais (5 graines, 100 h) : Épique 26 000 -> 32 500 (+25 %) : Légendaire 1,3 -> 1,6 h mais Mythique 10,9 -> 10,6 h, maison 6 5,7 -> 7,3 h ; temps d'éclosion Rare 30 -> 40 s et Épique 106 -> 125 s : Épique 12:43 -> 14:07 mais Mythique 10,9 -> 8,4 h (plus tôt) ; Rare 220 -> 300 : maison 5 2,0 -> 1,4 h (plus tôt) ; éclosions x0,88 : maison 5 2,0 -> 3,1 h (PLUS TARD alors qu'on accélère). La simulation est chaotique (RYTHME_NOTES §3 : un seuil à 2 % déplace le niveau 8 de plusieurs jours) : tout réglage fin de l'économie pure est du bruit à +-25 %. Les cibles du lot 9/16 sont tenues ; le lot 9 (revenu strictement croissant, pièces 4-12 x plus lentes que Robux) et ses tests restent intacts puisque rien de ce qui est listé n'y touche.
**Cibles de rythme proposées pour un joueur actif (avec vol, paquet P), progressives** : 1er œuf 12 s ; 1er œuf volé ~1 min ; maison 2 : 2-3 min ; maison 3 : 12-14 min ; Épique 11-13 min ; maison 4 : 28-40 min ; Légendaire 1,3-1,8 h ; maison 5 : 1,8-2,4 h ; maison 6 : 5-6,5 h ; Mythique 9-12 h ; maison 7 : 36-48 h ; Ultra Rare 2,5-3,5 j ; maison 8 : 8-11 j. Ce sont les mesures du paquet P ; test de non-régression : `Economy.lua` avec canal de vol (bande +-25 %) dans `tests/run.luau`.

### D.5 Autres accélérateurs à surveiller
- Récompenses : quêtes du jour `max(250, 2,5 min de revenu)` (`Main:~377`), but « earn » = 4 min de revenu, chapitres d'histoire `max(coins, mins x 60 x revenu)` (jusqu'à 45 min) : raisonnables.
- Chapitres « vol » : le chapitre 9 (« chipe 15 œufs ») s'accomplit à l'enclos sauvage en ~2,5 min (rival = 1) ; les chapitres 5/10 (Mara 5 œufs, Zed 8) sont des gates de 1-3 min avec l'exploit.
- Tapis : un Mythique passe toutes les ~10 min (0,85 %/5 s), prix x0,6 = 366 M ; Ultra Rare toutes les 40 min : non limitant.
- Château : voir V8.

---------------------------------------------------------------------------
## E. ÉQUILIBRE ENTRE JOUEURS (bases)

Positions : B1 (0,-140), B2 (-205,-45), B3 (200,-45), B4 (-30,165), B5 (175,135). Les distances bord de base -> zones de l'audit B (B1 83 de l'enclos, B3 141 de Zed, B5 105 de Mara) sont confirmées ; temps de cycle : A.3.
Avantages actuels [SIM-calcul] : **B1** 7 s à l'enclos (x4 plus rapide que les autres) ; **B5/B4** 14-15 s chez Mara (x2,5 plus vite que B2) ; **B3** 15 s chez Zed (x4 plus vite que B2/B4) ; **B2** désavantagé partout sauf Gus (cycles 32-60 s).
Corrections :
1. **V4 (cooldown par joueur, 20 / 60 / 120 s) égalise sans déplacer** : le cooldown dépasse le trajet maximal (35 s Mara, 60 s Zed), tous les joueurs obtiennent le même débit ; la distance ne donne plus qu'un confort. C'est la correction principale.
2. Récompense proportionnelle à la distance (bonus de risque) : non retenu (complexe, exploitable par un déplacement de base) ; le cooldown suffit.
3. Enclos sauvage (Commun seulement, valeur ~45 pièces) : après V3 (20-30 s) il n'est plus un robinet ; **ne pas déplacer**. Option P4 : second petit enclos près de B2/B4 si l'utilisateur veut l'équité du « premier œuf volé ».
4. B5 / Mara (37 studs entre le bord de base et le territoire) : avec la zone sûre à 8 et le nid 1 déplacé (C), le voisinage de B5 n'est plus un avantage ; si on veut quand même une marge : `Config.TERR.mara.r` 42 -> 38 (déplace aussi le nid 3 de 4 studs vers l'intérieur : à retester).
5. Attribution des bases par rotation (profils B1 enclos, B3 Zed, B5 Mara, B2 Gus) plutôt qu'au hasard [P3].
Priorité **P2** (dépend de V3/V4 ; aucun changement de carte requis).

---------------------------------------------------------------------------
## F. ACTIVITÉS SECONDAIRES PENDANT L'ÉCLOSION

### F.1 Existant [CODE] (aucune des activités ci-dessous n'est à créer : elles sont à relier)
| Système | Fichier | Fréquence / plafond | Récompense |
|---|---|---|---|
| Tour des Dresseurs (45 étages, boss tous les 5) | `Config.TOWER` :1809, `Main:3870` | 20 combats/jour (+tickets), 10 répétitions | cartes `BattleRewards` (pièces 1,5 min de revenu, XP, œuf, vitesse, effet) |
| Duels locaux | `Config.DUEL`, `Main:4050` | 10 récompensés/jour, 3 par adversaire | 1 min de revenu (gagnant), 0,25 (perdant) |
| PvP classé asynchrone / en direct | `Config.PVP` / `PVP_LIVE` | 10 / 15 par jour | trophées, œufs Rare à Mythique aux paliers |
| Ligues (5) et saison hebdomadaire | `Config.LEAGUES`, `LEAGUE_SEASON` | 7 j | œufs selon la ligue |
| PNJ (Pip, Nora, Lina, Bruno, Kaï) | `Config.NPCS`, `NPC_ENCOUNTER` | 1re après 8 min puis 6-10 min ; 4 échanges + 4 combats/jour | échanges d'œufs, cartes |
| Événements serveur 4 types | `Config.EVENTS` :268, `eventStep` | 60 s toutes les 120-200 s (**27 % du temps**) | x2 revenus, +10 chance, entraînement x3, alien x5 |
| Week-end chanceux / heure dorée | `Config.TIMED_EVENTS` :2753 | sam-dim ; 18-19 h UTC | +5 pts de chance, tapis 4 s ; événement `gold` |
| Événements limités (4 par an) + plumes | `EVENTS_CAL`, `PLUMES` | 10 j, plumes 40/j | espèce Exclusif (150 plumes) |
| Quêtes du jour / bonus / semaine | `Config.QUESTS` :2726 | 3/jour + bonus + 7/semaine | pièces, œuf Épique (Légendaire dès le chapitre 6), Mythique 7/7 |
| Calendrier 30 jours, série 7 jours, saison 60 j (30 paliers, plafond 400 XP/j) | `CALENDAR`, `STREAK`, `SEASON` | quotidien | œufs, jetons, parchemins |
| Château (5 salles à pièges, chrono, classement) | `Castle.lua`, `Main:2094-2290` | **aucun plafond** | Épique, ou Légendaire si <= 3 min sans défaite, + 10-15 min de revenu |
| Énigme des runes, Mère Poule | `HenQuest.lua`, `Config.RUNES` | 1/jour | œuf Épique + 10 min |
Manques : **aucun coffre sur la carte, aucun boss collectif, aucune activité sociale coopérative ou course**, aucun accès unique « événements actifs » (les bandeaux d'événement existent mais pas de liste avec durées).

### F.2 Plan priorisé (3 à 5, chacune facultative, jamais d'œuf garanti au-dessus du verrou V5)

**F.2.1 Chasse aux trésors (coffres de la carte) : P2.** Boucle : 3 coffres actifs sur 25 emplacements définis (arène, lacs, forêts, bords de territoires, ponts), renouvelés toutes les 5 min, durée 10 min, indice sur la mini-carte (`MiniMapUi`) « coffre à 120 m ». Ouverture : maintien 1,2 s, distance <= 12 (serveur), **un coffre par joueur et par emplacement**. Récompense variable : pièces = U(90, 240) s de revenu (plancher 500), 10 % d'une carte « œuf de rareté <= meilleur pet - 1 » (jamais le meilleur), 4 % parchemin/plume ; coffres près d'un territoire gardé : x1,5 mais gardiens actifs. Plafonds : 12 coffres/joueur/jour UTC, 1 ouverture/3 s, pas pendant combat/Château/portage. Serveur : coffre existant + actif + déjà ouvert + distance + cooldown ; client : indicateur. UI : bouton « Activités » (voir F.3). Fichiers : nouveau `Treasure.lua` (pur : emplacements, tirage, plafonds, déterminisme par graine), `Config.TREASURE`, un bloc dans `Main` (prompts + Remote), `Client.client.lua` (indicateur, ~40 lignes), `Data.lua` (compteur `act.chest` du jour). Tests : distribution de 100 000 tirages (plafonds), double ouverture, 2 joueurs, expiration, jour UTC, jamais d'œuf > verrou. Gain attendu : temps mort 15-60 min (8-36 %) rempli : ~10-20 coffres x 25 s de marche.

**F.2.2 Boss collectif « Gardien du Grand Nid » : P2.** Boucle : toutes les 40 min (:10 et :50 UTC), annonce 60 s avant (bandeau + compte à rebours), 3 min de combat au centre de la place (r60, zone sûre : aucune perte). Les joueurs lancent une « attaque d'équipe » (bouton, cooldown 6 s) dont les dégâts = min(puissance d'équipe `Battle`, plafond 8 % des PV du boss) ; PV du boss = 12 x N coups x joueurs présents (borné 1-8 joueurs). **Part de participation** = dégâts / total, plafonnée à 35 % ; seuil : >= 5 attaques. Récompense : pièces = (3 + 7 x part) min de revenu (max 10 min), parchemins, plumes, œuf <= meilleur pet - 1 aux 3 premiers contributeurs seulement. Plafonds : 5 boss/joueur/jour ; arrivée tardive acceptée. Serveur : la puissance vient de `battleUnits(s)` (jamais du client), rate-limit, vérif. distance place. Fichiers : nouveau `WorldBoss.lua` (pur : planning UTC, PV, part, récompenses), `Config.WORLDBOSS`, `Main` (timers, Remote `RBoss`), `Client` (barre de boss, ~60 lignes), modèle Blender du boss facultatif (repli procédural obligatoire, voir BLENDER_REQUESTS). Tests : planning déterministe, PV 1/3/8 joueurs, somme des parts = 1, plafond de part, joueur déconnecté, joueur tardif, pas de récompense sous le seuil.

**F.2.3 Course des Chipeurs (défi entre joueurs) : P3.** Boucle : toutes les 25 min, départ place, 8 points de passage (anneau de ~230 studs), 2 min d'inscription, 90 s de course ; ordre des points validé côté serveur (distance au point <= 8, vitesse plausible `walkSpeed x 1,4 + 3` comme le contrôle de piste existant) ; utilise la vitesse entraînée (un vrai usage de la piste). Récompense : 1er/2e/3e = 3 / 2 / 1 min de revenu + 30 / 20 / 10 plumes d'événement, participation 0,5 min ; 6 courses/joueur/jour. Anti-abus : un seul œuf-portage interdit (portage ralentit), téléport détecté -> disqualifié. Fichiers : `Race.lua` (pur : points, validation, classement), `Config.RACE`, `Main` (départ, checkpoint prompts), tests de classement et de triche.

**F.2.4 Couveuse de base (réduit le temps d'éclosion, jamais instantané) : P2.** Bâtiment de la base, 3 niveaux achetables en pièces (coût = 8 / 40 / 200 min de revenu **au moment de l'achat**, plafonné par niveau de maison : niv. 1 dès la maison 3, niv. 2 dès la 5, niv. 3 dès la 6) ; chaque niveau -6 % du temps d'éclosion, multiplicatif avec « Incubateur » (`Config.UPGRADES.inc`, -10 % par niveau), **plancher global x0,30** du temps de base. **Chaleur** : chaque activité terminée (coffre, boss, course, quête du jour, victoire de tour) retire 15 s au temps restant des œufs en cours, plafond 120 s/h par œuf, jamais en dessous de 20 s. Impact éco mesuré : -18 % sur tous les temps d'éclosion = effet non monotone et borné (+-25 % sur 5 graines, voir D.4) ; reste sous le plafond par conception. Fichiers : `Rules.hatchTime` (+ `Config.COUVEUSE`), `Builder` (modèle/pad), `Main` (achat, `speedUpEgg`), `Data.lua` (champ `base.couveuse`, migration). Tests : plancher, cumul, aucun œuf instantané, sauvegarde/migration, `Economy.lua` bande +-25 %.

**F.2.5 Défense du Grand Œuf (roi de la colline) : P4.** 2 min, toutes les 30 min, zone r22 autour du Grand Œuf (70,-20) : 1 point/s pour le seul occupant, 0 si disputé ; classement serveur, 3 premiers = récompense course. Sans vol ni dégât. Tests : occupation, égalité, déconnexion. Ne faire qu'après F.2.1-F.2.4.

### F.3 Accès unique « Activités » (UI minimale, mobile)
Un bouton « 🎯 Activités » (une des places libres du groupe de boutons existant ; `Layout.lua` testé sur 10 écrans) ouvre UN panneau défilant : lignes « Événement serveur (x2 revenus) 0:42 », « Prochain boss 12:10 », « Coffres : 3 sur la carte, 4/12 ouverts », « Course 18:20 », « Week-end chanceux », « Quêtes 2/3 ». Chaque ligne : icône, durée restante (compte à rebours serveur, pas d'horloge client), récompense maximale visible, bouton « Y aller » (voyage rapide `Config.TRAVEL2` si débloqué). Données : `ActivitiesServer.lua` agrège les modules purs (`Treasure`, `WorldBoss`, `Race`, `Config.TIMED_EVENTS`, événement courant) en un instantané envoyé toutes les 5 s et sur ouverture. Annonce : bandeau 3 s (réutilise `RARITY_BANNERS`/`ZONE_BANNERS`) à T-60 s et au départ. Taille tactile >= 44 px (tests `layout` existants). Fichiers : `Activities.lua` (pur : liste, tri, texte), `Client.client.lua`, `Config.UI`.

### F.4 Tests communs et risques
- Temps d'inactivité en simulation : étendre `Economy.lua` avec un canal « activité » (passage du temps mort de 66-99 % à une cible <= 50 % de 1 h à 6 h, mesuré par `idle.py`) ; fréquence de participation = comptage par jour (cible 3-6 activités/h).
- Multijoueur : 1-5 joueurs, déconnexion en cours d'événement, rejoindre tard, deux serveurs (événements indépendants par serveur, planning basé sur l'heure UTC).
- Exploits : double réclamation (verrou par joueur + identifiant d'événement), 2e compte (âge de compte >= 1 j comme le calendrier), fenêtre de temps manipulée (temps serveur uniquement), farm AFK (seuil d'actions minimal), revente d'œufs d'activité (V7).
- Risque de régression : élevé sur `Data.lua` (nouveaux champs, version), moyen sur `Main` (un seul agent à la fois), faible ailleurs.

---------------------------------------------------------------------------
## G. TABLEAU DE SYNTHÈSE : priorités et fichiers (Main = un seul agent à la fois)

| Pt | Chantier | Prio | Fichiers à toucher | Conflit `Main` | Test à ajouter | Régression |
|---|---|---|---|---|---|---|
| A V1/V2 | zone sûre 16 -> 8, refus du vol en zone sûre, porteur marqué | **P1** | `Config.lua` (GUARD), `Main.server.lua` (nest handler ~1510, `safeSpot` 1713) | OUI | `tests/vague2.luau` : stand-off 0 %, e2e nid | faible |
| A V3/V4 | brancher `TERR.respawn` + cooldown par joueur/territoire | **P1** | `Config.lua` (TERR, `STEAL_COOLDOWN`), `Main.server.lua` (1522, 2456, handler) | OUI | respawn dans les bornes ; cooldown ; 2 joueurs | faible |
| A V5 | verrou de rareté du nid (client masque, serveur refuse) | **P1** | `Config.lua`, `Main.server.lua`, `Client.client.lua` (masque d'invite) | OUI | refus + message ; rareté égale OK | moyen (client) |
| A V6 | poids de nids Mara / Zed, r8 et r10 = 0 chez Zed | **P1** | `Config.lua` (TERR) ; `tests/run.luau` (poids = 100, tests lot 8A de Zed) | non | espérance par vol (D.3) | faible |
| A V7 | revente des œufs volés plafonnée | P2 | `Main.server.lua` (`sellEgg` 3032), `Config.lua` | OUI | gain <= 3 min de revenu | faible |
| A V8 | plafond quotidien du Château | P3 | `Main.server.lua` (2238), `Data.lua` | OUI | 4e victoire sans œuf Légendaire | faible |
| B | IA `GuardAI` + alarme sans cécité + patrouille 2D | P2 | `GuardAI.lua` (nouveau), `Config.lua` (GUARD_AI), `Main.server.lua` (1791-2010), `Builder.lua` (2599-2617) | OUI | `tests/guardai.luau` (B.5) | moyen |
| B | occlusion (cercles) | P3 | `GuardAI.lua`, `Scenery.lua` | non | segment-cercle | faible |
| C | positions de nids Mara / Zed, réglage Gus | P2 | `Config.lua` (TERR), `Scenery.lua`, `tests/monde.luau` | non | poches, distances >= 30 | moyen |
| D | cibles de rythme avec canal de vol | P2 | `tests/Economy.lua`, `tests/run.luau` | non | bande +-25 % du paquet P | faible |
| E | équité (cooldown), bases par rotation | P2 / P3 | `Config.lua`, `Main.server.lua` (attribution) | OUI | débit égal sur 5 bases | faible |
| F.2.1 | coffres de la carte | P2 | `Treasure.lua`, `Config.lua`, `Main`, `Client`, `Data.lua` | OUI (1 bloc) | F.2.1 | moyen |
| F.2.2 | boss collectif | P2 | `WorldBoss.lua`, `Config.lua`, `Main`, `Client` | OUI (1 bloc) | F.2.2 | moyen |
| F.2.4 | couveuse | P2 | `Rules.lua`, `Config.lua`, `Builder.lua`, `Main`, `Data.lua` | OUI | F.2.4 | élevé (sauvegarde) |
| F.2.3 / F.2.5 | course, roi de la colline | P3 / P4 | `Race.lua`, `Config.lua`, `Main` | OUI | F.2.3 | moyen |
| F.3 | panneau « Activités » | P2 | `Activities.lua`, `ActivitiesServer.lua`, `Client.client.lua`, `Config.UI` | non (module à part) | layout 10 écrans | faible |
Ordre conseillé (un agent sur `Main`) : **lot 1** V1-V6 (P1, un seul passage dans `Main`/`Config`) ; **lot 2** `GuardAI` + `guardai.luau` ; **lot 3** `Activities` + coffres + boss ; **lot 4** couveuse + course.
Chaque lot : `python3 roblox/tools/check.py`, `python3 roblox/tools/run_tests.py`, `python3 roblox/tools/build_place.py` ; tag `backup/roblox-<lot>-<date>` avant.

---------------------------------------------------------------------------
## H. HONNÊTETÉ : ce qui n'est PAS établi
- Tout le « mesuré » vient de simulations pures (robots) ou de calculs géométriques : **aucun playtest Studio**. En jeu : le cône réel des modèles Blender, le `PathfindingService`, l'orientation visuelle des gardiens, la portée réelle du prompt (10 studs, donc la marge de 5,6 / 6 studs de l'exploit), les collisions du décor, la herse de Zed et son accès (un autre passage que la herse est possible : [STUDIO]) restent à confirmer.
- L'exploit « stand-off » est établi par le code (`safeSpot`, `candidate`, charge d'alarme refusée en zone sûre, nid <= 26 studs de l'entrée) et reproduit par ma simulation, pas vu en jeu.
- Mes robots « naïf / stand-off / avisé » ne sont pas des joueurs ; l'« avisé » dépend de ma règle de fenêtre. Les écarts avec `SimSteal.lua` (Mara v0 61 % contre 47 % ici ; Zed v30 94 % contre 50 %) viennent de la patrouille à pauses et du demi-tour progressif de la vague 1, absents de `SimSteal`.
- La nouvelle IA n'est réglée que pour Mara (et seulement dans le décor actuel) : Zed et Gus sont des valeurs de départ ; la zone de la herse de Zed laisse un angle mort dans mon prototype.
- Le canal de vol de l'économie ignore la concurrence entre joueurs (majorant), les quêtes, le Château et les événements ; la simulation économique est chaotique (RYTHME_NOTES) : lire les écarts comme des ordres de grandeur (+-25 %).
- Le plan F est un plan, pas un code ; les récompenses chiffrées sont des propositions à valider avec l'utilisateur (règles du lot 9 : jamais de force vendue, œufs de rareté fixe seulement par achat).
