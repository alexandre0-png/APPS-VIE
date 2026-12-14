# Jeu 2 Rodéo : retours v98, lot « animaux » (S6, S7, S9, S10, S11, S12, S13)

Source des retours : `Jeu-2-Rodeo-RETOURS-TEST-V95.md` (« Deuxième série de retours »). Règles : `Jeu-2-Rodeo-REGLES-DE-BASE.md` (trois causes de mort ; la colère ne tue jamais). Branche `retours2-animaux` (base `0e00634`).
Tout est vérifié par des tests Lune. **Rien n'a été vu dans Roblox Studio.**

## S12 : recherche sur le jeu de référence

Recherche web du 2026-12-14. Aucun code ni asset n'a été copié : seuls des comportements sont résumés, avec mes mots.

Sur l'identité du jeu :
- Aucune expérience Roblox « Rodeo Stampede » d'un studio « Sonar Studios » n'a été trouvée (recherches Firecrawl et Parallel, aucun résultat).
- Le jeu de référence documenté est le jeu mobile *Rodeo Stampede: Sky Zoo Safari* (Featherweight Games / Yodo1, 2016).
- Des imitations sur Roblox existent (vidéo YouTube « I Raised the FASTEST Animals in Roblox… »), sans documentation exploitable.
- Le tableau ci-dessous décrit donc le jeu mobile, d'après le wiki *Rodeo Stampedia* (fandom, joignable cette fois via Firecrawl et Parallel) et plusieurs guides.

### Comportement par espèce (Savane, référence)

Le wiki décrit l'allure **sauvage** (« Wild ») et l'allure **montée** (« When ridden ») de chaque espèce. Ce sont deux notions différentes : notre ancien code réglait l'allure sauvage sur la vitesse montée, et c'est ce qui rendait le zèbre trop rapide.

| Espèce | Arrivée (sous-zone, distance) | Allure sauvage | Montée | Colère (« When angry ») | Atterrir dessus | Sources |
|---|---|---|---|---|---|---|
| Buffle | Savane 1, dès 0 m | « relativement lente » | un peu plus rapide ; charge à l'atterrissage (amélioration d'habitat niv. 3) | rue par à-coups, comme un taureau, pour faire tomber le cavalier | monté, rien de spécial (charge si habitat 3) | [Buffle](https://rodeo-stampede.fandom.com/wiki/Species:_Buffalo), [Bucking](https://rodeo-stampede.fandom.com/wiki/Bucking_Animals) |
| Zèbre | Savane 1, dès 0 m (« seul avant 2 000 m, en grands groupes après ») | « lente » | « un peu plus rapide » | 3 petits bonds puis un grand saut, en boucle | idem ; habitat 3 : le lasso ne rétrécit pas | [Zèbre](https://rodeo-stampede.fandom.com/wiki/Species:_Zebra) |
| Éléphant | Savane 1 (après le zèbre), « assez rare, souvent seul » | « lente » | rapide et constante, casse tout sauf les gros rochers | s'arrête et projette le cavalier ~50 m devant avec la trompe ; s'énerve **vite** | monté, invincible aux petits obstacles | [Éléphant](https://rodeo-stampede.fandom.com/wiki/Species:_Elephant), [TalkAndroid](https://www.talkandroid.com/460351-rodeo-stampede-tips-hints), [support officiel](https://rodeostampede.zendesk.com/hc/en-us/articles/4832109289887-Core-Gameplay-Riding-and-Taming-Wild-Animals) |
| Autruche | Savane 2, dès 0 m | « marche » | un peu plus rapide ; excellente coureuse | accélère de plus en plus ; on peut la garder longtemps | monté | [Autruche](https://rodeo-stampede.fandom.com/wiki/Species:_Ostrich), [Speeding](https://rodeo-stampede.fandom.com/wiki/Speeding_Animals) |
| Girafe | Savane 3, **après 1 000 m** | « lente » | nettement plus rapide | fouette du cou et lance le cavalier devant (plus haut que l'éléphant) | monté ; habitat 2 : lasso +20 % au saut | [Girafe](https://rodeo-stampede.fandom.com/wiki/Species:_Giraffe), [Throwing](https://rodeo-stampede.fandom.com/wiki/Throwing_Animals) |
| Vautour | Savane 4, dès 0 m (perché sur les rochers) | perché | vole vite au-dessus du troupeau | pique de façon répétée puis remonte | monté en vol | [Vautour](https://rodeo-stampede.fandom.com/wiki/Species:_Vulture), [Flying](https://rodeo-stampede.fandom.com/wiki/Flying_Animals) |
| Lion | Savane 5, **après 1 000 m** | « allure moyenne », mange les animaux proches | rapide, mange ce qu'il percute | ralentit, désarçonne puis **mange le cavalier** (fin de partie), puis s'endort | monté | [Lion](https://rodeo-stampede.fandom.com/wiki/Species:_Lion), [Eating](https://rodeo-stampede.fandom.com/wiki/Eating_Animals) |

Règles générales du jeu de référence :
- **Progression.** Au début, on ne voit que des buffles, des zèbres et des éléphants. Une nouvelle espèce arrive à chaque sous-zone ; la girafe et le lion seulement après 1 000 m. Les variantes rares arrivent plus loin, avec la distance. Sources : [Savannah](https://rodeo-stampede.fandom.com/wiki/Savannah), [Pocket Gamer](https://www.pocketgamer.com/rodeo-stampede/how-to-unlock-every-animal-in-rodeo-stampede).
- **Apprivoiser.** On apprivoise un **nouvel** animal en le montant assez longtemps (photo, puis nom). Chaque variante est un animal distinct, qu'on n'apprivoise qu'une fois. Un animal déjà apprivoisé se monte simplement, sans nouvelle cérémonie. Les animaux qui projettent leur cavalier ne le font jamais avant d'être apprivoisés. Sources : [Taming and Lassoing](https://rodeo-stampede.fandom.com/wiki/Taming_and_Lassoing), [support officiel](https://rodeostampede.zendesk.com/hc/en-us/articles/4832109289887-Core-Gameplay-Riding-and-Taming-Wild-Animals).
- **Avertissement.** Un point d'exclamation rouge clignote près de la monture avant la colère. Il est absent pour les très grosses bêtes, qui projettent tout de suite. Sources : LevelWinner et TalkAndroid (déjà cités dans `audit-final/I-recherche-rodeo-stampede.md`). Chez nous, l'avertissement est un anneau rouge clignotant, 1,5 s avant (règle R9 : pas de « ! »).
- **Types de colère.** Le wiki classe toutes les espèces en sept familles : ruade (*bucking* : buffle, zèbre, sanglier, chèvre, mouton, lapin, biche, cheval), projection (*throwing* : girafe, lama, chameau, minotaure, kirin), emballement (*speeding* : autruche, sanglier, loup, élan, émeu, biche, pangolin qui roule), gros casseurs (*smashing* : éléphant, rhinocéros, yack, morse, tortue ; leur colère projette devant), prédateurs (*eating* : lion, alligator, tigre, ours ; un dragon en colère se comporte comme eux), oiseaux (*flying* : vautour, toucan, aigle, chouette, grue ; ils piquent), charge à l'atterrissage (*charging* : buffle, hippopotame, élan).
- **Atterrissage.** Un atterrissage réussi donne quelques secondes d'invincibilité (support officiel). Chez nous : protection `Landing` existante (`GameConfig.SwitchTime`), inchangée.
- **« NOUVEAU » au-dessus des espèces non capturées.** Aucune source lue ne décrit un tel marqueur dans le jeu de référence. C'est une demande de l'utilisateur (S9), sans équivalent documenté (incertain).

### Incertitudes
- Aucun chiffre de vitesse n'est publié : nos allures sont relatives (adjectifs du wiki, plus la demande S10 pour l'autruche).
- Les durées de colère de base ne sont pas publiées : seuls les bonus d'habitat le sont (+1 à +2 s).
- Hyène, léopard, guépard et flamant n'existent pas dans la Savane de référence. Leur comportement est **extrapolé** depuis la famille la plus proche : hyène = ruade nerveuse, léopard = prédateur, guépard = emballement, flamant = oiseau.
- Espèces des autres îles : famille du wiki quand l'espèce existe (sanglier, chèvre, lama, loup, élan, yack, morse, ours, tigre, rhinocéros, toucan, aigle, grue, minotaure, kirin, chameau, cheval, biche, pangolin, tortue, dragon). Sinon, extrapolation : gorille, singe, renards, phoque, pingouins, renne, lièvre, bœuf musqué, panda, coq, hydre, anaconda, jaguar, lynx.

## S6 : zone d'acceptabilité (effleurer ne tue pas)
- Ce qui change : le choc **mortel** avec un animal sauvage ne prend plus que le **cœur** des deux corps, soit 72 % de la largeur et 80 % de la longueur des boîtes de corps (`GameConfig.Hitbox.AnimalInnerWidth` / `AnimalInnerLength`, `Rules.animalHitHalf`), moins la tolérance de 0,15 stud. Un flanc contre flanc, un coin ou une croupe ne tue plus. Un impact frontal ou central tue toujours.
- Exemple buffle contre zèbre (largeurs visuelles cumulées : 5,1 studs) : on peut se chevaucher latéralement jusqu'à ~0,9 stud par côté sans mourir. Au-delà, c'est la mort.
- Honnêteté, vérifiée sur 8 × 8 paires d'espèces (`tests/hitbox.luau`) :
  - au moins 60 % de la largeur de contact reste mortelle ;
  - on ne peut **pas traverser** un animal sans mourir : un cavalier lancé droit dessus à `MaxSpeed`, avec des pas de 1/30 s (pire cas serveur), est toujours touché, quel que soit son décalage dans le cœur.
- Obstacles : vérifiés et inchangés (boîte pleine moins 0,15 stud). Passer à 0,1 stud ne tue pas, toucher à 0,3 stud tue.
- Tests modifiés, avec explication dans le test :
  - `hitbox` : l'ancien « boîtes à 0,3 stud = choc » est devenu un effleurement ; le choc se vérifie maintenant à mi-flanc ;
  - `reglesmort` : l'impact frontal se vérifie à 2 studs, et le simple contact de bout à 3 studs ne tue plus.

## S7 : les nouvelles espèces arrivent plus tard
Fichier `SpawnProgression` : au départ, il n'y a **que des buffles** ; le zèbre arrive au niveau 1, après 250 m.

| Espèce | Avant (niveau, distance) | Après |
|---|---|---|
| Buffle | 1, 0 m | 1, 0 m |
| Zèbre | 1, 0 m | **1, 250 m** (en pratique ~300 m, car le tirage se fait à mi-segment) |
| Éléphant | 2, 300 m | 2, **500 m** |
| Autruche | 2, 500 m | 2, **700 m** |
| Hyène | 2, 700 m | **3, 900 m** |
| Girafe | 3, 1 000 m | 3, 1 000 m |
| Flamant | 3, 1 200 m | 3, 1 200 m |
| Vautour | 3, 600 m | **4, 800 m** (Savane 4 dans la référence) |
| Lion | 4, 1 000 m | 4, 1 000 m |
| Léopard | 4, 1 500 m | **5**, 1 500 m |
| Guépard | 5, 2 000 m | 5, 2 000 m |

- Les objectifs de la Savane restent atteignables (contrôle existant de `refonteb.luau`). Espèces disponibles par niveau : 2 au niveau 1, 4 au niveau 2, 7 au niveau 3, 9 au niveau 4, 11 au niveau 5. Il en faut respectivement 2, 4, 6, 9 et 10. Le niveau 1 demande 300 m et 2 espèces capturées : le zèbre, présent dès ~300 m, reste à portée.
- Autres îles : inchangées. Leurs niveaux 1 demandent déjà 4 espèces dès 0 m, et on y arrive après la Savane.
- Tests :
  - `refonteb` : « 0-300 m : Buffles ET Zèbres » devient « Buffles seulement », plus un contrôle « le zèbre apparaît ensuite » ; le seuil de l'autruche passe de 500 à 700 m ;
  - nouveaux contrôles S7 : 200 graines de spawn réel, aucun intrus au niveau 1, aucun zèbre avant 250 m, premier niveau de chaque espèce.
- Risque : le niveau 2 demande 4 espèces découvertes, donc d'atteindre 700 m (autruche), alors que son objectif de distance est de 500 m. Si l'agent C (missions et objectifs) change les cibles d'espèces de `ProgressionTables`, le contrôle « aucun blocage » de `refonteb` le signalera.

## S9 : « NOUVEAU » en rouge au-dessus des espèces jamais capturées
- `NewBadgeRules` (pur, testé) et `NewBadge` (client). Le client connaît déjà les espèces capturées (`Progress.Discovered`) : aucun échange réseau. `setOwned` est appelé à chaque mise à jour de progression, et `markOwned` à la capture, pour que l'étiquette disparaisse aussitôt.
- Budget :
  - une seule `BillboardGui` (avec un seul `TextLabel`) par animal sauvage de la piste du joueur, et seulement si son espèce est nouvelle ;
  - elle est détruite quand l'animal quitte la piste ou que l'espèce est capturée ;
  - elle est coupée au-delà de 140 studs (`MaxDistance` et `Enabled`) ;
  - le parcours se fait 4 fois par seconde ;
  - le dossier est suivi par `DescendantAdded`, sans `GetDescendants` à chaque image.
- Jamais sur la monture, le fantôme de la monture quittée ou le boss. Aucun marqueur « ! » ou « ? » (règle R9). Une erreur ne bloque jamais le client : `pcall` et un seul avertissement.
- Aucune locale ajoutée à la racine du script client : le module est chargé par un `require` dans le gestionnaire « Progress ».

## S10 : le zèbre n'est plus trop rapide
- `WildMotion.SpeciesBand` : chaque espèce a sa bande d'allure, toujours dans l'enveloppe de 20 à 45 % de la vitesse du joueur. Exemples : buffle (référence) 27-37 %, zèbre 20-28 %, éléphant 20-26 %, girafe 21-29 %, autruche 36-45 %, guépard 38-45 %, lion et léopard 32-42 %.
- La piste transmet l'espèce à WildMotion. Les espèces sans bande gardent l'ancienne règle.
- Moyennes mesurées sur 400 graines : buffle 0,319 ; zèbre 0,239 ; autruche 0,404 ; éléphant 0,229 ; girafe 0,249. Avant, le zèbre était à environ ×1,2 du buffle, parce que l'allure suivait sa vitesse montée (48).

## S11 : un animal déjà capturé n'est plus annoncé
- Côté client : le cercle de capture se joue toujours (`TameRing:Complete`). L'annonce 3D « CAPTURÉ ! », le son et le toast n'apparaissent que pour une **nouveauté** (`RaceFX.shouldAnnounce` : nouvelle espèce, ou nouvelle variante, puisque chaque variante est un animal distinct dans la référence). Un animal déjà possédé : rien. Ce choix remplace la règle R7 de la v95, qui annonçait toutes les captures.
- Côté serveur : un animal déjà possédé ne rapporte rien. Pièces : `reward = 0` (c'était déjà 0, règle D11). XP : plus de +5 (`Progress.addCapture(..., known)`). Les compteurs de progression (missions et objectifs « captures ») sont **inchangés** : c'est le domaine de l'agent C.
- Tests :
  - `runtime` : une capture connue ne crée ni annonce ni toast ; une nouvelle espèce reste annoncée « CAPTURÉ ! » ;
  - `captureconnue` : sur le vrai serveur, aucune récompense ni XP pour un animal connu ; une nouveauté donne de l'XP et la variante est enregistrée au profil ;
  - `retours2animaux` : sources du client et du serveur.

## S13 : colère refaite d'après la référence
`AngerProfiles` : chaque espèce de course a sa colère propre (famille du wiki, valeurs propres), un texte court (`Label`) et une force de secousse (`Shake`).

| Effet | Espèces | Ce qui se passe (jamais mortel) |
|---|---|---|
| `buck` (ruade) | Buffle (sèche, irrégulière), Zèbre (3 petits bonds + 1 grand), Hyène, Sanglier, Chèvre, Cheval, pingouins, etc. | secousse de la monture et écarts latéraux brusques (`Jolt`) pendant 1,2 à 2 s |
| `throw` (projection) | Éléphant (coup de trompe), Girafe (catapulte, plus loin), Lama, Chameau, Minotaure, Kirin, Rhinocéros, Hippopotame, Yack, Morse, Bison, Bœuf musqué, Tortue, Hydre | saut forcé vers l'avant ; rien dessous = remis en selle (vol `Thrown`) |
| `sprint` (emballement) | Autruche, Guépard, Loup, Élan, Biche, Pangolin | accélération **progressive** (0 → +30-40 % en 1,5 s), sur 3 s |
| `wobble` (piqué) | Vautour, Flamant, Perroquet, Toucan, Aigle, Harfang, Grue | tangage latéral |
| `eat` (prédateur) | Lion, Léopard, Tigre, Jaguar, Crocodile, Anaconda, Ours, Ours polaire, Lynx, Dragon | ralentit 2 s puis se cabre et **désarçonne** (projection courte et haute, vol `Thrown`). La référence fait manger le cavalier ; chez nous, la colère ne tue jamais |

- **Jamais exploitable**. Avant, l'oscillation des oiseaux rendait le cavalier invulnérable 2,5 s (obstacles effacés, animaux traversés). Maintenant, aucun effet ne protège. Un écart imposé (ruade, piqué) n'est appliqué que s'il ne crée aucun contact (`AngerProfiles.safeShift` + `angerContact` côté serveur), et il ne sort jamais le joueur d'un contact qu'il a lui-même créé. Seuls les vols de projection effacent ce qu'ils touchent (règle existante).
- Durée de colère : l'éléphant passe de 16 s à **9 s** (il s'énerve vite dans la référence). Les autres sont inchangées. Nouveau test : pour chaque espèce, la capture (`TameTime`) se termine avant l'avertissement, donc on peut toujours apprivoiser avant la colère, comme dans la référence.
- Avertissement de 1,5 s inchangé (anneau rouge). À la colère : secousse de caméra dosée par espèce, texte court (« ÇA RUE ! », « COUP DE TROMPE ! », « ELLE S'EMBALLE ! », « IL PIQUE ! », « IL SE CABRE ! »…) masqué pendant le tutoriel, et la secousse existante de la monture.
- Tests :
  - `refontebrun` : l'autruche accélère de plus en plus ; le lion désarçonne (`toss`) au lieu de manger ; contrôles « capture avant colère » et « colère propre et bornée pour chaque espèce » ;
  - `reglesmort` : la protection par oscillation est remplacée par des contrôles plus stricts (`safeShift`, aucun contact créé par la colère de toutes les espèces, plus aucune immunité dans le serveur) ;
  - `catalogue_autres` : le chameau passe de `wobble` à `throw` (animal « lanceur » de la référence) ;
  - `capacity` : la durée de colère de l'éléphant passe à 9 s.

## Vérifications
`tools/run_tests.sh` rc=0 sans « ECHEC », `stylua --check src` propre, `rojo build default.project.json -o /tmp/x.rbxl` OK. Locales racine : client et serveur sous les plafonds (`clientlocals`). Le bot du banc `runtime` va maintenant moins loin (690 m au lieu de 1 857) : l'apparition des animaux a changé, mais il reste au-dessus du seuil de 600 m du test.

## À vérifier dans Studio
- Effleurement : se frotter à un animal de flanc ne doit plus tuer. Vérifier que ça ne paraît pas « traverser » visuellement (le chevauchement maximal toléré est d'environ 0,9 stud).
- « NOUVEAU » : lisibilité et hauteur au-dessus des modèles approuvés et des formes de repli.
- Ruades latérales (buffle, zèbre) : sensation « dur à contrôler » sans injustice ; texte de colère pas trop envahissant.
- Allure du zèbre et de l'autruche à l'œil.
