# Ressenti de glisse

État : **tout est simulé sous Lune (physique réelle, 18 pistes réelles, joueurs simulés). Rien n'a été joué dans Studio.**
Le banc dit si les chiffres sont cohérents ; il ne dit pas si la glisse est agréable. Le tableau « si tu ressens X » en bas sert à corriger vite après un vrai test.

## Lot 1 : banc de ressenti et réglage (2026-12-23)

### Outils
| Fichier | Rôle |
|---|---|
| `tools/lib/feel_bench.luau` | noyau : pilotes types, schuss, rayon de virage, réponse du braquage (à travers `GlisseInput`), arrêt, sauts, descentes sur `TrackKit`/`WorldField` |
| `tools/banc_ressenti.luau` | rapport complet origine + actuel (≈ 5 min), CSV/JSON dans `build/ressenti/` (non versionné) ; `--rapide` : 6 pistes, 2 graines |
| `tools/lib/feel_baseline.luau` | instantané figé des réglages d'origine (`claude/ski-jeu3` 529e593) pour la comparaison avant / après |
| `tools/plot_ressenti.py` | 19 courbes PNG avant / après dans `assets/apercu/ressenti/` (matplotlib) |
| `tests/glisse_ressenti.luau` | 27 règles (cibles, équité des aides, déterminisme) |

Pilotes : débutant (aide forte, retard 0,35 s, freine tard, sur-corrige), moyen (aide off et light, 0,2 s), expert (0,1 s, recherche de vitesse, regard lointain), tactile (joystick bruité, quantifié, relâchements, 0,25 s ; variante avec aide au virage). Graine fixe (Park-Miller), sorties identiques d'une exécution à l'autre.

**Limites du banc** : aucun arbre, rocher ni autre joueur (les chutes « obstacle » n'existent pas dans la simulation) ; neige = damée ou poudreuse des zones ; pilotes = lois de commande, pas des humains ; ni caméra ni son. Un taux de chute nul au banc veut dire « le relief de la piste ne fait pas tomber », rien de plus.

### Cibles et justification
Échelle : 1 stud ≈ 0,3 m ; « g de jeu » = 120 studs/s². Confiance : moyenne sur la physique réelle (formules), **faible** sur les références de jeux (ordres de grandeur de mémoire, aucune mesure instrumentée de Steep / Riders Republic / SSX / Grand Mountain Adventure).

| Indicateur | Cible | Raisonnement |
|---|---|---|
| 60 % de la vitesse max (75) en schuss | 4 à 6 s à 12°, 2 à 4 s à 18° | réel : a = g(sin θ − μ cos θ), μ ≈ 0,05 → 22 m/s en ≈ 8 s à 18° ; les jeux compressent le temps 1,5 à 2× ; les pistes font 20 à 40 s, une montée en vitesse de plus de 6 s mangerait la descente |
| 30 studs/s depuis l'arrêt | ≤ 2 s à 8° | le départ doit donner de la vitesse avant que le joueur doute de la commande |
| Arrêt depuis 60 studs/s, damée | 1,0 à 1,7 s, 30 à 60 studs, jusqu'à 20° de pente | dérapage réel ≈ 0,7 à 1 g → 18 m/s en 2 à 2,5 s ; jeux ≈ 1 à 1,5 s |
| Réponse du braquage clavier | 50 % du lacet ≤ 0,2 s, 10° de cap ≤ 0,3 s | au-delà de ≈ 150 à 200 ms la commande paraît molle ; en dessous de ≈ 50 ms le tapotement donne un virage à fond |
| Rayon mini à la vitesse de croisière | ≤ 60 % du rayon de courbure mini de la piste | marge pour le tactile imprécis ; accélération latérale 120 à 180 studs/s² (1 à 1,5 g de jeu, carving réel 1 à 1,5 g) |
| Chutes injustes (relief seul) | 0 sur verte et bleue, ≤ 1 par descente ailleurs | une chute sans faute du joueur est le premier motif d'abandon |
| Hors piste, joueur moyen au clavier | < 10 % du temps (verte, bleue, rouge) | tenir la piste doit être l'état normal |
| Écart expert / débutant (rapport des temps) | 0,55 à 0,75 | l'habileté compte, le débutant finit sans attendre 3× plus |
| Flottement des sauts (vol / vol sous gravité Roblox 196) | ≤ 1,7 | gravité 120 : sauts lisibles ; au-delà l'avatar plane |
| Expert sur rouge | pointe 70 à 115, < 40 % du temps au plafond | la vitesse ne doit pas plafonner tôt |
| Descentes terminées | 100 % pour chaque pilote sur les pistes de son niveau | |

### Mesures avant → après (ski, sauf mention)
| Indicateur | Origine | Après | Cible tenue |
|---|---|---|---|
| Arrêt frein tenu, 10° damée, depuis 60 | **ne s'arrête jamais** (dérive à 4 studs/s) | 1,1 s / 37 studs | oui |
| Arrêt 20° damée depuis 60 | ne s'arrête jamais (13 studs/s) | 1,6 s / 59 studs | oui |
| Arrêt snowboard 20° damée depuis 60 | 2,7 s / 71 studs | 1,3 s / 44 studs | oui |
| Arrêt 20° glacée depuis 30 / 60 | chute | pas de chute, pas d'arrêt complet | non (voulu : la glace à 20° ne tient pas) |
| Braquage clavier : 50 % du lacet / 10° de cap à 40 studs/s | 0,28 s / 0,25 s | 0,15 s / 0,20 s | oui |
| Inversion gauche → droite clavier (90 % opposé) | 0,57 s | 0,40 s | |
| Pivot maximal | 3,6 rad/s (206°/s) | 2,6 rad/s (150°/s) | |
| Rayon à fond à 60 / 100 studs/s | 18 / 49 studs | 23 / 61 studs | oui (≤ 60 % des rayons de piste) |
| 60 % vmax, recherche de vitesse, 12° / 18° | jamais / 3,0 s | 4,6 s / 2,5 s | oui |
| Vitesse à 20 s en schuss 18° (recherche de vitesse) | 94 | 123 | |
| Hors piste, moyen clavier : verte / bleue / rouge / noire | 9 / 36 / 14 / 17 % | 0 / 0 / 0 / 7 % | oui |
| Hors piste, expert : bleue / noire | 49 / 23 % | 2 / 12 % | |
| Vitesse de pointe expert : bleue / rouge / noire | 71 / 82 / 97 | 85 / 86 / 95 | oui |
| Temps débutant : bleue / rouge | 80 s / 70 s | 47 s / 41 s | |
| Rapport expert / débutant : verte / bleue / rouge / noire | 0,60 / 0,33 / 0,28 / 0,34 | 0,67 / 0,48 / 0,46 / 0,42 | **non** sur bleue, rouge, noire (cible 0,55) |
| Chutes par descente (toutes causes) | 0 sauf snowboard tactile freeride 0,1 | ≤ 0,17, seulement noire et freeride | oui |
| Descentes terminées | 100 % sauf snowboard débutant au snowpark 80 % | 100 % | oui |
| Ollie chargé : vol / hauteur / flottement | 0,51 s / 3,9 studs / ×1,61 | inchangé | oui |
| Temps de référence des pistes (`tests/track_times`) | | dans la tolérance, aucun fichier de piste modifié | |

Courbes : `assets/apercu/ressenti/` (`schuss_*`, `rayon_virage`, `arret_*`, `reponse_braquage_*`, `profil_<piste>_*`, `chutes`, `hors_piste`, `durees_*`).

### Ce qui a été changé et pourquoi
| Paramètre (`GlisseConfig`) | Avant → après | Mesure qui le motive |
|---|---|---|
| `disciplines.ski.skidDecel` / `snowboard` | 52 → 66 / 62 → 80 | arrêt trop long |
| `disciplines.*.skidSteerCut` 0,8, `skidLongDecel` 32 (ski) / 90 (planche), `skidFullAt` 0,85 (nouveaux, `GlissePhysics`) ; arrêt tenu plein dès frein 0,75 | correctifs de la revue QA | frein + virage tenu : la planche accélérait à 20° ; au ski le frein à fond s'arrêtait 2 à 4 fois plus loin que le frein à 85 % ; frein partiel qui glissait sans fin. Vérifié par `tests/glisse_ressenti_edges.luau` |
| `Config/Tracks/*` : `medals.gold` −1 à −2 s sur 17 pistes (valeurs de `tools/recalibrate_times.luau`) | revue sécurité | la glisse plus rapide ne laissait que 7 à 10 % de marge entre un schuss honnête et le plancher « temps impossible » (or × 0,6) sur noire et freeride ; argent, bronze et temps moyen inchangés |
| `disciplines.*.brakeHoldSpeed`, `brakeHoldDecel` (nouveau, `GlissePhysics`) | 18 et 14 studs/s, 70 studs/s² | défaut de modèle : l'adhérence latérale exponentielle ne donne aucune tenue statique, le ski en chasse-neige dérivait sans fin ; arrêt tenu = décélération de Coulomb sous cette vitesse, frein > 0,5 |
| `disciplines.ski.maxYawRate` / `snowboard` | 3,6 → 2,6 / 2,8 → 2,2 | touche tenue = demi-tour, zigzags hors piste (36 % du temps sur bleue) |
| `disciplines.ski.maxLatAccel`, `carveLatAccelBonus` / `snowboard.maxLatAccel` | 150 → 125, 1,35 → 1,3 / 135 → 115 | virage trop nerveux à haute vitesse ; reste 1 à 1,35 g de jeu |
| `input.keyboardSteerRampUp`, `steerSmoothing` | 2,6 → 5,0, 14 → 20 | réponse clavier 0,28 s → 0,15 s |
| `disciplines.ski.tuckDrag` / `snowboard` | 0,58 → 0,34 / 0,8 → 0,55 | la recherche de vitesse ne rapportait presque rien, l'expert plafonnait tôt |
| `disciplines.snowboard.pushAccel`, `pushMaxSpeed` | 9 → 12, 12 → 14 | départ mou en planche sur le plat (verte_retour 34 s → 27 s) |
| `assist.byLevel.{off,light,strong}` (nouveau) | un jeu de paramètres explicite par niveau | lisible et réglable niveau par niveau ; `carveHelp` = 0 partout (c'était un gain de vitesse) ; nouveau `turnRateMult` 1 / 0,85 / 0,6 (pivot adouci) |
| Rendement de carving sous aide (`GlissePhysics`) | carre ramenée au même virage | à virage égal, l'aide conservait 0,4 stud/s de plus (test d'équité) |
| Plafond de vitesse (`GlissePhysics`) | marge 4e-7 | arrondi simple précision au-dessus du plafond |

Inchangés (lus par le serveur) : `world.maxSpeed`, `world.gravity`, `jumpMax`, `airSpinRate`, `airFlipRate`, `assist.speedCap`, `assist.airFlipAlign`. Bancs de triche et tests serveur relancés : verts.

### Écarts connus, non corrigés
1. Rapport expert / débutant sous la cible sur bleue, rouge, noire (0,42 à 0,48). Le débutant simulé freine jusqu'à l'arrêt dans les virages. Resserrer encore demanderait soit un plafond d'aide plus haut, soit un frein d'aide dosé : à décider après un test réel, le pilote simulé est peut-être plus maladroit qu'un vrai débutant.
2. Débutant hors piste 12 % du temps sur bleue (4 % avant) : il va plus vite qu'avant (47 s au lieu de 80 s) avec un pivot adouci.
3. Noire et freeride : chutes rares (≤ 0,17 par descente) apparues au tactile avec aide et au niveau moyen, causes réception / compression sur le relief.
4. Glace à 20° : aucun arrêt complet depuis 30 à 60 studs/s.

## Lot 2 : caméra (2026-12-23)

Calcul dans `Modules/Glisse/GlisseCameraMath` (pur, mesuré hors ligne) ; `StarterPlayerScripts/Glisse/CameraSystem` ne fait que les lancers de rayon et l'écriture du CFrame. Réglages : `GlisseConfig.camera` (mode confort : `camera.reduced`).

| Règle | Mise en œuvre | Réglages |
|---|---|---|
| Recul et FOV selon la vitesse | inchangé (recul 12 → 19 studs, FOV 70 → 84°) | `baseDistance`, `distancePerSpeed`, `maxDistance`, `fovKick`, `fovRate` |
| Anticipation du virage | le regard précède le cap : taux de lacet × 0,22 s, borné à 12°, lissé ; nul sous 12 studs/s | `lookAheadTime`, `lookAheadMax`, `lookAheadRate`, `lookAheadMinSpeed` |
| Cap sans à-coup | ressort critique à vitesse angulaire bornée (3,2 rad/s) au lieu d'un filtre du premier ordre ; cible continue au seuil de vitesse | `yawSmoothTime`, `yawMaxSpeed` |
| Amortissement des bosses | le point visé suit la tendance de la pente (vitesse verticale lissée) sans retard et n'amortit que les écarts (bosses, marches), retard borné à 2 studs | `verticalRate`, `verticalAirRate`, `verticalTrendRate`, `verticalMaxLag` |
| Jamais dans le terrain | la caméra est **relevée** au-dessus du relief (3 rayons verticaux par image : caméra et 2 points du rayon de visée), garde visée 3 studs, plancher dur 1,2 stud à chaque image | `groundClearance`, `hardClearance`, `liftUpRate`, `liftDownRate` |
| Obstacles (bâtiments, structures) | lancer de sphère skieur → caméra : rapprochement immédiat, retour à 10 studs/s ; obstacle fin (moins de 4 studs : tronc, piquet, barrière) ignoré | `occludeMargin`, `occludeReleaseSpeed`, `occludeMinSize`, `occludeRadius`, `minDistance` |
| Retour doux après un saut | recul, hauteur et tangage reviennent en rampe sur 0,5 s au lieu de retomber à la réception | `airReturnTime` |
| Retour doux après une chute | cap figé pendant la chute (la vitesse angulaire s'éteint), puis recalage 2,5× plus lent pendant 0,8 s | `settleTime`, `settleSlow` |
| Entrée en glisse | fondu en S de 0,45 s depuis la caméra précédente (à pied, scène) | `enterBlendTime` |
| Mode confort | aucun FOV, roulis, secousse ni anticipation ; cap plus posé (0,4 s, 2,2 rad/s) ; retours plus lents | `camera.reduced.*` |

### Mesure hors ligne (`lune run tools/banc_camera.luau`, 18 pistes × 3 pilotes, ski, 60 Hz)
Direction de visée (cap + tangage) dérivée image par image ; relief = champ de hauteur du massif.

| Caméra | ω max (rad/s) | α max (rad/s²) | α 99e centile | à-coup moyen (rad/s³) | garde mini (studs) | images à moins d'1 stud du relief | angle vers la sortie de virage |
|---|---|---|---|---|---|---|---|
| origine | 2,23 | 44,2 | 4,5 | 69 | 2,41 | 0 % | 11,5° |
| origine, confort | 2,23 | 40,1 | 4,4 | 57 | 2,35 | 0 % | 11,5° |
| actuelle | 2,04 | 11,4 | 3,5 | 14 | 3,10 | 0 % | 11,0° |
| actuelle, confort | 1,49 | 7,4 | 2,0 | 6 | 3,20 | 0 % | 12,4° |

Lecture : les pics d'origine venaient de la réception (tangage qui retombe d'un coup, 27 à 38 rad/s² à chaque saut) et des demi-tours à basse vitesse (saut de cible à 2 studs/s). L'à-coup moyen est divisé par 5 (par 10 en confort). Le pic restant (35 rad/s²) est un relèvement au-dessus du relief pendant un pivot sur place du débutant dans la noire.
L'anticipation coûte un peu de mouvement (ω au 99e centile 0,95 → 1,05 rad/s) pour 0,6° de regard en plus vers la sortie : gain faible sur ces pistes peu sinueuses, à juger en jeu.
Courbes : `assets/apercu/ressenti/camera_stabilite.png`, `camera_descente.png`. Tests : `tests/glisse_camera.luau` (14 règles, 3 mutations vérifiées).

**Constat honnête** : l'ancienne caméra n'était jamais dans le relief (0 % des images sur ces descentes ; mesures refaites après les correctifs de freinage, qui ont supprimé les rares chutes où elle y entrait) ni écrasée contre le skieur (0 %) sur ces pistes ; le gain mesurable est la stabilité, pas le placement. Les arbres et bâtiments ne sont pas dans le banc : la règle d'obstacle est testée en logique, pas en situation.

### Ce que seul Studio peut juger (caméra)
1. Forêt : les arbres (`ForestClient`) et le décor (`DecorLoader`) sont en `CanQuery = false`, donc invisibles aux lancers : la caméra les traverse sans se rapprocher. À juger : est-ce gênant ? Si oui, il faut rendre les troncs interrogeables (coût) ; `occludeMinSize` ne règle que les pièces interrogeables.
2. Le terrain Roblox est en voxels de 4 studs : la garde réelle diffère du champ de hauteur du banc ; vérifier dans les couloirs raides.
3. Anticipation : aide-t-elle ou donne-t-elle le tournis ? (`lookAheadTime` à 0 pour la couper.)
4. Seul le Terrain compte comme relief pour le relèvement (un toit ou un pont sous la caméra ne la soulève pas) ; les bâtiments passent par le lancer de sphère. Vérifier au village et près des chalets.
5. Limites connues, gardées comme `H.known` dans `tests/glisse_camera_edges.luau` : une falaise verticale du terrain sous la caméra la relève en une image (plancher dur) ; un mur à moins de 3,8 studs du skieur laisse la caméra derrière lui (distance minimale de 3 studs).
5. Sortie de glisse (glisse → à pied) : la caméra Roblox reprend sans fondu.
6. Coût : 3 rayons + 1 lancer de sphère par image, à mesurer sur mobile.

## Lot 3 : liaison animation-physique et retours sensoriels (2026-12-23)
Modules : `Shared/AnimIK`, `Shared/AnimHandoff`, `Modules/Glisse/GlisseAnimLink`, `Modules/Glisse/GlisseFeedback` (purs) ; réglages `Config/GlisseLink.luau` ; plafonds `Config/PerfBudget.Glisse`.
Composition de la racine : `Modules/Glisse/GlisseRootPose` (partagée entre le client et le test contre le validateur). Branchés dans `GlisseAnimator`, `GlisseClient`, `AnimBinding`, `AnimActor`, `EmoteController`, `GlisseEffects`, `GlisseAudio`. Aucun validateur serveur, aucune règle de physique ni de caméra modifiés.

### Cibles et justification
| Règle | Cible | Pourquoi |
|---|---|---|
| Ski dans la neige | ≤ 0,12 stud (épaisseur du ski) | au-delà, la spatule disparaît à l'écran |
| Ski au-dessus de la neige (au sol) | ≤ 0,3 stud | en dessous, l'ombre et la trace masquent l'écart |
| Jambe | portée entre 0,3 et 0,995 × longueur du rig | jamais étirée ni genou retourné |
| Inclinaison, carre | continues, ≤ 4,5 rad/s au sol | pas de saut quand le dérapage commence |
| Flexion (lèvre, réception) | ≤ 0,75 stud, ressort critique | pas de rebond, bassin au-dessus des skis |
| Fondu entre systèmes | 0,18 à 0,3 s, un seul écrivain par image, priorité fixe emote > scène > glisse > à pied | plus de coupure franche à pied ↔ glisse ↔ scène ↔ emote |
| Pas d'articulation des jambes | aucune image au-delà de 45° | au-delà, la jambe « saute » à l'écran (réception, décollage, bosses) |
| Annonces de lèvre sans décollage | ≤ 35 % | une flexion pour rien se voit |
| Budget mobile (tactile, qualité 1 : `PerfBudget.GlisseMobileMax`) | aucun rayon d'animation, ≤ 90 particules/s, 3 émetteurs, gerbe de réception ≤ 30 (les deux émetteurs réunis), 3 boucles, 4 sons, 15 ordres de vibration/s | lu dans `PerfBudget.Glisse`, testé ; à relever quand le coût des rayons aura été mesuré sur un appareil |

### Mesures avant → après (`lune run tools/banc_anim.luau`, 18 pistes × expert et débutant, 60 Hz)
« Avant » = pose des clips seule, comme avant ce lot ; « après » = même pose passée par la liaison. Le sol du banc est le champ de hauteur des pistes.
| Mesure | Ski (55 085 images) | Snowboard (62 648 images) |
|---|---|---|
| Pénétration maximale | 2,42 → 0,20 stud | semelle dans la planche 0,24 → 0,00 |
| Images au-delà de 0,12 stud | 98,69 % → 0,08 % | 99,69 % → 0,00 % |
| Pénétration moyenne | 0,291 → 0,004 | 0,182 → 0,000 |
| Flottement maximal | 0,54 → 0,07 | 0,22 → 0,00 |
| Images au-delà de 0,3 stud | 0,25 % → 0,00 % | 0,00 % → 0,00 % |
| Plus grand pas d'articulation par image | 18,0° → 35,1° (97,1° avant le tour 2) | 9,4° → 30,0° |
| Images au-delà de 30° / de 45° (jambes) | 10 / 0 sur 55 712 poses | 0 / 0 sur 63 245 poses |

- Le « avant » à ski contient un défaut constant de construction : le ski est soudé 0,12 stud sous la semelle, donc toute pose à plat le plantait de 0,12.
- Le banc lit maintenant le sol comme le jeu : rayon parti de 3 studs au-dessus de la référence, portée 11 studs (avant le tour 2 il lisait le champ de hauteur sans limite, ce qui cachait les fausses lèvres et les rayons manqués).
- **Tour 3 : la racine redevient exacte.** La CFrame de `HumanoidRootPart` porte la normale de la physique sans aucun filtre (terrain au sol, verticale en l'air, avec l'inclinaison lissée, le salto et le lacet du corps). Au tour 2 la normale filtrée était écrite dans la racine : le serveur y lisait un salto fantôme et un lacet décalé, un 360 honnête posé avec un peu d'avance n'était plus compté. Le lissage de la bascule (8 rad/s, `body.normalSlew`) est maintenant purement visuel : `GlisseAnimLink.body` l'écrit dans le Motor6D Root (LowerTorso), autour du point de contact, et résout les jambes dans le repère basculé (cibles des pieds en monde). **Lissage visuel gardé**, à ski seulement : en planche le corps suit la racine d'un bloc (la planche y est soudée ; avec la bascule visuelle les jambes encaissaient l'écart : 69,3°, 3 images au-delà de 45°, mesuré puis retiré). Les autres joueurs n'ont pas ce lissage (leur état physique n'est pas connu du client).
- Pas d'articulation : en l'air la flexion ne s'ajoute plus à l'enfoncement de la racine, le pied ne descend plus que de `ik.airStep` en l'air, tangage et roulis des skis bornés à `skis.tiltSlew`, pied gardé 0,1 s quand un rayon manque. Mesure finale (tour 3, banc passé par la composition du client `GlisseRootPose` puis `GlisseAnimLink.body`) : ski 35,1° au plus, 10 images entre 30° et 35,1° sur 55 712 poses, 0 au-delà de 45° ; planche 30,0° au plus, 0 image au-delà de 30° ; pénétration maximale 0,20 stud.
- Budget bas (qualité 1, `--plan`, aucun rayon) : pénétration maximale 2,42 → 1,32, images en défaut 98,69 % → 6,42 %, moyenne 0,030, pas maximal 38,1°, aucune recherche de lèvre (donc aucune flexion d'anticipation). Moins bon sur les bosses, attendu ; c'est le réglage de tout appareil tactile.
- Lèvres : 112 décollages, 40 annoncés (36 %), 57 annonces dont 30 % sans décollage (39 % avant l'exigence de deux recherches concordantes) ; avance médiane 0,32 s, erreur de temps médiane 0,02 s (90e centile 0,03 s). Les autres décollages n'ont pas d'anticipation, seulement la réception.
- Vitesses maximales mesurées : carre 4,50 rad/s, inclinaison en l'air 11,23 rad/s (retour à plat), flexion 3,60 studs/s.
- Planche de snowboard contre le terrain (hors de portée de l'animation, la planche est soudée à la racine par le serveur) : jusqu'à 1,16 stud, 4,8 % des images au-delà de 0,12. Non corrigé.
- Retours sensoriels (`tests/glisse_feedback.luau`, 22 575 images) : débit de particules maximal 90/s avec le budget mobile (plafond 90), gerbe et vibration finies et bornées à chaque image.

### Ce qui a été ajouté
- Gerbe : la plus forte de l'ancienne règle (par état) et d'une règle continue carre × vitesse et angle de dérapage × vitesse. Débit des deux émetteurs réduit ensemble sous le plafond ; gerbe de réception bornée ; seuls les skieurs les plus proches gardent une gerbe.
- Sons (complète `GlisseAudioMix`, ne le remplace pas) : volume du dérapage selon l'angle, identique des deux côtés ; crissement de carre plus aigu en carre forte ; les boucles les plus faibles sont coupées au-delà du plafond ; chocs et portes de chrono toujours joués.
- Vibration manette (`HapticService:SetMotor`, grand moteur = réception et chute, petit moteur = carre et dérapage), coupée avec « secousses de caméra » ou « réduire les effets », et tant que la manette n'est pas la dernière entrée utilisée. Jusqu'au tour 2 elle ne partait jamais (réglage `cameraShake` jamais renseigné côté client, trouvé par le test d'exécution). **Pas de vibration sur téléphone** (non fait).
- Validateur freestyle (`tests/glisse_anim_validateur.luau`) : descentes honnêtes (sauts, backflips, frontflips, 360, mêlés ; ski et planche) composées par le code du client et relues comme le serveur : 0 rejet, mêmes figures et mêmes scores qu'avec la composition d'avant la liaison ; rotations seules arrêtées de 90 à 720° (pas de 45°, avec et sans 20° d'avance, deux sens, ski et planche : 120 descentes) : aucune ne gagne ni ne perd de points ; 3 tricheurs (salto trop rapide, réception à l'envers, salto au sol) : mêmes rejets qu'avant.

### Ce que seul Studio peut juger (lot 3)
1. Rien de ce lot n'a été vu en jeu : la mesure porte sur des poses calculées, pas sur l'image.
2. Terrain réel en voxels de 4 studs et rayons réels : la pose des skis peut trembler là où le champ de hauteur du banc est lisse.
3. Skis rigides sur les bosses : le tangage des skis peut paraître nerveux à haute vitesse.
4. Avatars qui ne sont pas à l'échelle R15 par défaut : les longueurs de jambe sont approchées par `rootScale`.
5. Fondus : durée agréable ou molle ? Pose neutre visible une image à la sortie d'un emote ?
6. Chute orientée et anticipation de saut : lisibles ou exagérées ?
7. Vibration : intensité sur une vraie manette ; coût des 6 rayons par image sur mobile (désactivés sur tactile tant que ce coût n'est pas mesuré : `PerfBudget.GlisseMobileMax`).
9. Bascule visuelle du corps à 8 rad/s (Motor6D Root, à ski) : le corps peut sembler en retard sur une rupture de pente franche ; la caméra, elle, suit la racine exacte. Autres joueurs et planche : pas de lissage, la bascule est franche.
8. Autres joueurs : leurs jambes suivent le plan de leur racine, sans rayon ; à vérifier à 10 joueurs.

## Ce que seul Studio peut juger
1. Si 150°/s de pivot et 0,15 s de réponse sont agréables au clavier, et si le tactile réel ressemble au bruit simulé.
2. L'arrêt tenu : est-il lisible (gerbe, pose) ou ressemble-t-il à un mur invisible ?
3. La vitesse ressentie (dépend de la caméra, du FOV, du son : lots 2 et 3).
4. Les chutes contre les arbres et rochers, absents du banc.
5. Tout ce que listait l'auto-revue en annexe.

## Si tu ressens X, change Y
Tout est dans `src/ReplicatedStorage/Modules/Glisse/GlisseConfig.luau`, sauf les clés `GlisseLink.*` (`Config/GlisseLink.luau`, relancer `tests/glisse_anim_liaison.luau`, `tests/glisse_anim_sol.luau`, `tests/glisse_feedback.luau`) et `PerfBudget.*` (`Config/PerfBudget.luau`). Après un changement : `lune run tests/glisse_ressenti.luau`, puis `lune run tools/banc_ressenti.luau actuel --rapide`.

| Ressenti | Clé | Sens | Pas conseillé |
|---|---|---|---|
| Le virage au clavier est mou | `input.keyboardSteerRampUp` | augmenter | +1 (5 → 6) |
| Un tapotement tourne trop | `input.keyboardSteerRampUp` | diminuer | −1 |
| La commande « flotte » (retard) | `input.steerSmoothing` | augmenter | +5 |
| Le skieur fait demi-tour sur une touche tenue | `disciplines.<d>.maxYawRate` | diminuer | −0,3 |
| Impossible de prendre une épingle à basse vitesse | `disciplines.<d>.maxYawRate` | augmenter | +0,3 |
| Virage trop large à haute vitesse | `disciplines.<d>.maxLatAccel` | augmenter | +10 |
| Virage trop nerveux à haute vitesse | `disciplines.<d>.maxLatAccel` | diminuer | −10 |
| Le frein est trop long | `disciplines.<d>.skidDecel` | augmenter | +8 |
| Le frein est brutal | `disciplines.<d>.skidDecel` | diminuer | −8 |
| Le skieur glisse encore, frein tenu dans la pente | `disciplines.<d>.brakeHoldDecel` | augmenter | +10 |
| L'arrêt final est un mur | `disciplines.<d>.brakeHoldSpeed` | diminuer | −4 |
| Départ mou | `disciplines.<d>.pushAccel` | augmenter | +4 |
| La vitesse plafonne trop tôt | `disciplines.<d>.tuckDrag` (et `dragK`) | diminuer | −0,05 |
| Trop rapide, incontrôlable | `disciplines.<d>.dragK` | augmenter | +0,0005 |
| Sauts qui planent | `world.gravity` (lu par le serveur : relancer `glisse_freestyle`, `qa_freestyle`) | augmenter | +10 |
| Chutes injustes à la réception | `disciplines.<d>.maxLandImpact`, `maxLandYaw` | augmenter | +6, +5° |
| Chutes injustes sur les bosses | `snowTypes.bosselee.stabilityLoss` | diminuer | −0,05 |
| La caméra a du retard dans les virages | `camera.yawSmoothTime` | diminuer | −0,05 |
| La caméra est nerveuse | `camera.yawSmoothTime`, `camera.yawMaxSpeed` | augmenter, diminuer | +0,05, −0,4 |
| Je ne vois pas la sortie du virage | `camera.lookAheadTime`, `camera.lookAheadMax` | augmenter | +0,05 s, +3° |
| Le regard anticipé donne le tournis | `camera.lookAheadTime` | diminuer (0 = coupé) | −0,05 |
| La caméra tressaute sur les bosses | `camera.verticalRate` | diminuer | −2 |
| Le skieur sort du cadre dans les compressions | `camera.verticalMaxLag` | diminuer | −0,5 |
| La caméra rase la neige | `camera.groundClearance` | augmenter | +0,5 |
| La caméra pompe en forêt | `camera.occludeReleaseSpeed` (et `occludeMinSize` ↑) | diminuer | −3 (+1) |
| La caméra entre dans les troncs | `camera.occludeMinSize` | diminuer | −1 |
| Pas de sensation de vitesse | `camera.fovKick`, `camera.distancePerSpeed` | augmenter | +3, +0,01 |
| Mal des transports | activer le mode confort ; sinon `camera.fovKick`, `camera.rollFactor` | diminuer | −3, −0,1 |
| La réception secoue trop | `camera.landShake` | diminuer | −0,1 |
| La reprise après une chute est brusque | `camera.settleTime`, `camera.settleSlow` | augmenter | +0,2, +0,5 |
| L'entrée en glisse traîne | `camera.enterBlendTime` | diminuer | −0,1 |
| L'aide légère change trop la conduite | `assist.byLevel.light.turnRateMult` | vers 1 | +0,05 |
| Le débutant zigzague encore | `assist.byLevel.strong.turnRateMult` | diminuer | −0,05 |
| Le débutant trouve le plafond frustrant | `assist.byLevel.<niveau>.speedCap` (≤ `assist.speedCap`) | augmenter les deux | +5 |
| Le corps penche trop (ou pas assez) en virage | `GlisseLink.body.bankMax` | diminuer (augmenter) | −0,1 |
| L'inclinaison a du retard | `GlisseLink.body.bankRate`, `bankSlew` | augmenter | +2, +0,5 |
| Les skis ne prennent pas assez de carre | `GlisseLink.skis.edgeFollow`, `edgeMax` | augmenter | +0,1, +5° |
| Les skis tremblent sur les bosses | `GlisseLink.skis.slew`, `ik.weightIn` | diminuer, augmenter | −0,5, +0,02 |
| Les skis basculent d'un coup sur une bosse | `GlisseLink.skis.tiltSlew` | diminuer | −2 rad/s |
| Le corps bascule d'un coup sur une rupture de pente | `GlisseLink.body.normalSlew` | diminuer | −1 rad/s |
| Les jambes s'allongent d'un coup au décollage | `GlisseLink.ik.airStep` | diminuer (les skis flottent plus) | −0,1 |
| Les skis restent en l'air après la réception | `GlisseLink.ik.stepRelease` | augmenter | +2 studs/s |
| La flexion avant un saut part pour rien | `GlisseLink.jump.lipAgree` | diminuer | −0,05 s |
| Les skis entrent dans la neige | `GlisseLink.ik.ski.drop` | augmenter | +0,03 |
| Les skis flottent | `GlisseLink.ik.ski.drop` | diminuer | −0,03 |
| Les genoux se bloquent, jambes raides | `GlisseLink.ik.maxReach` | diminuer | −0,01 |
| Le bassin s'écrase dans les creux | `GlisseLink.ik.pelvisMax` | diminuer | −0,1 |
| La flexion avant le saut est invisible | `GlisseLink.jump.lipDrop`, `lipPeak` | augmenter | +0,1, +0,04 |
| La réception est molle | `GlisseLink.jump.landGain` (plafond `landMax`) | augmenter | +0,004 |
| La réception rebondit ou traîne | `GlisseLink.jump.freq` | augmenter | +3 |
| La chute tourne trop | `GlisseLink.fall.tumbleRate`, `rockPitch`, `rockRoll` | diminuer | −0,02, −0,05 |
| Le passage à pied ↔ glisse saute | `GlisseLink.handoff.pairs` (`foot>glisse`, `glisse>foot`) | augmenter | +0,05 s |
| Le retour d'un emote est mou | `GlisseLink.handoff.pairs` (`emote>*`) | diminuer | −0,05 s |
| Pas assez de neige projetée en carre | `GlisseLink.feedback.carveGain` | augmenter | +0,1 |
| Trop de neige au dérapage | `GlisseLink.feedback.skidGain` | diminuer | −0,1 |
| La manette vibre trop en virage | `GlisseLink.feedback.haptic.carveGain`, `skidGain`, `smallMax` | diminuer | −0,1 |
| La réception ne se sent pas dans la manette | `GlisseLink.feedback.haptic.landGain` | augmenter | +0,005 |
| Saccades sur téléphone | `PerfBudget.GlisseMobileMax` (1 = aucun rayon d'animation) ou `PerfBudget.Glisse[2]` | diminuer | 2 → 1 |

## Annexe : auto-revue du 2026-12-17 (avant le banc)

Mesuré sous Lune (bancs et tests), relu ; rien n'a été joué dans Studio. Les réglages cités sont dans `GlisseConfig`.

| Moment | Ce qui est en place | Mesure / garde-fou | À juger dans Studio |
|---|---|---|---|
| Démarrage | Glisse installée à l'apparition (hors village : à pied d'emblée), poussée des bâtons jusqu'à 24 studs/s (ski) / 12 (planche) | test de démarrage réel | la poussée au départ est-elle assez vive ? |
| Arrêt | frein = chasse-neige (ski, 22 studs/s²) ou dérapage (planche, 62) ; menu ouvert : freinage doux, jamais de chute | glisse_client (pentes 8-35°) | distance d'arrêt confortable, sensation de dérapage planche |
| Chute | réception dure / de travers / salto à l'envers ; combo perdu affiché (snowpark) ; caméra sans tourbillon | glisse_sensations | lisibilité de la cause de chute (message court) |
| Relevé | nouvel appui (saut ou n'importe quelle direction) dès 0,45 s, auto en 1,4 s ; garde la moitié de la vitesse | glisse_sensations, edges | le relevé en mouvement n'enchaîne-t-il pas une 2e chute ? (grâce 1,5 s) |
| Réception | gerbe selon impact et vitesse, flexion d'amorti, secousse caméra, son « réception » | banc_freestyle | dosage de la secousse, son assez sourd |
| Caméra | FOV + recul selon la vitesse, suit la trajectoire en l'air (pas le salto), vibration légère au-delà de 55 % de la vitesse max ; mode confort = rien de tout cela | glisse_sensations (vibration) | mal des transports, collision caméra dans les forêts |
| Sons | vent léger / fort en fondu, glisse, carre, dérapage, décollage, réception, chute, portes, pas, combo validé / perdu (`Config/Sounds`) | glisse_client (rôles résolus) | volumes relatifs (`vol` dans Config/Sounds), sons approuvés par la modération |
| Figures | vrilles, grabs, backflip / frontflip, combos ×1,25 par figure (max ×3), chiffres flottants en snowpark | banc : 36/36 sauts, 12/12 saltos | un salto en ~0,85 s est-il lisible et faisable au tactile ? |
| HUD | message sous y 150, panneau sous `Ski_TopRightInset`, score centré, boutons tactiles sans chevauchement | glisse_hud_layout (4 tailles) | taille des boutons tactiles réels, lisibilité des chiffres |

## Ce que seul Studio peut juger
1. Vitesse ressentie (FOV, vent, vibration) à 60, 90 et 125 studs/s ; envie d'aller vite sans perte de contrôle.
2. Salto au tactile : Figure + glisser vers le bas du joystick pendant ~0,85 s, sans lâcher par erreur.
3. Animation procédurale R15 (signes des articulations : `GlissePose.SIGNS`) ; salto vu par un autre joueur (pivot, pose groupée non répliquée).
4. Volumes et timbre des 15 sons de glisse (synthétiques, qualité prototype).
5. Collision caméra et lisibilité en forêt / nuit ; mal des transports avec et sans mode confort.
6. Placement réel des boutons Recommencer / À pied sous les boutons Menu / Quitter d'Interface sur téléphone.
