---
type: game-design
jeu: jeu-2-rodeo
date: 2026-12-11
statut: PROPOSITION À VALIDER (aucun code modifié)
source des chiffres: jeu-2-rodeo/tools/economy_sim.py (graine 20261211)
---

# Rodéo : économie et progression V2 (document de game design complet)

Réponse au cahier `Jeu-2-Rodeo-MISSION-ECONOMIE.md`, section par section (§1 à §20), suivie de la section MIGRATION et des décisions à valider.

**Méthode.** Les chiffres « actuels » viennent du code de la branche `claude/jolly-cannon-w2wx5h` (fichier et constante cités). Les chiffres « proposés » sont tous encodés dans `jeu-2-rodeo/tools/economy_sim.py`. Le script recalcule tous les tableaux de ce document et les 6 simulations : `python3 tools/economy_sim.py` (ou `--section runs|crates|zoo|offline|balance|rarity|levels|sims|global`). Si une valeur change, on relance le script et on recopie la sortie. Le document n'a pas d'autre source de chiffres.

**Hypothèses de mesure (à vérifier en Studio).**
- Une exploration prend 3 min en cycle complet (lancement, course, résultats, retour), soit 20 explorations par heure. C'est l'hypothèse du cahier PROGRESSION V2.
- 1 m affiché = 1 stud. La vitesse va de 38 à 58 studs/s, et la colère impose un changement de monture environ tous les 450 m.
- Il y a environ 35 pièces posées par 1 000 m (`CoinChance` 0,4, groupes de 3 à 5) et environ 6 animaux atteignables au lasso par 1 000 m.
- Les profils (distances, réussite au lasso, courses ratées) sont définis dans `PROFILES` du script. Les mesures réelles du playtest remplaceront ces valeurs.

## Synthèse en 10 lignes

1. **Îles.** Savane, Jungle, **Montagne = Montagnes glacées (Glacier, 9 espèces originelles)**, **Neige = Terrains polaires (Polar, 10)**, **Antique = Olympe + Grande Muraille (12)**. Désert, Canyon violet et Montagnes enneigées (11 espèces ajoutées sans validation) passent en sommeil, sans rien retirer aux joueurs. **À VALIDER.**
2. **Une seule monnaie : les pièces.** Les gemmes sont supprimées et converties (1 gemme = 100 pièces). L'XP n'est plus une monnaie : elle devient des « points de saison », non dépensables, qui alimentent la piste de saison cosmétique.
3. **Course.** Elle rapporte de 154 pièces (débutant, Savane) à 1 935 pièces (avancé, Antique), soit de 3 000 à 39 000 pièces/h. Les caisses gratuites pèsent 7 à 17 % de ce gain.
4. **Zoo.** Le revenu vient d'une formule serveur unique : rareté × niveau × île × variantes × services. Les visiteurs ne servent plus qu'à l'affichage. Le zoo rapporte de 193 pièces/h (Savane) à 12 465 pièces/h (Antique). Les niveaux sont monotones, ce qui corrige le bogue B3.
5. **Rapport actif / passif en session.** Le passif pèse 6 % (Savane), 12 % (Jungle), environ 20 % (Montagne, Neige) et 24 % (Antique). Il ne dépasse jamais 30 %.
6. **Hors ligne.** Le zoo produit à 50 % du rythme en ligne, plafonné à 4 h. Ce plafond vaut de 2,5 à 13 courses, soit 8 à 40 min de jeu actif.
7. **Durée.** Les 25 niveaux demandent 253 explorations, soit environ 13 h de jeu actif (Monte-Carlo, 400 joueurs). La Savane prend 1,4 h, la Jungle 2,7 h, la Montagne 2,4 h, la Neige 2,8 h et l'Antique 3,3 h.
8. **Plafond d'habitat lié à l'île atteinte** (3, 5, 6, 7, 8, puis 9). Les pièces, achetées ou gagnées, ne font jamais sauter la progression.
9. **Monétisation.** Le revive en Robux est retiré de la vente et remplacé par une seconde chance en pièces, limitée à 1 par course. Le Pack Premier Rodéo passe de 100 000 à 10 000 pièces. La Mule est recentrée. Aucun achat aléatoire.
10. **Mise en œuvre.** 8 lots indépendants (zoo, progression, missions, caisses, monétisation), 10 décisions à valider (fin du document).

---

## §1. Structure : 5 îles, 25 niveaux (mapping fidèle aux espèces originelles)

### 1.1 Constat (git log / blame)

| Région du code | Origine | Commit | Espèces |
|---|---|---|---|
| Savanna, Jungle | Catalogue V5, validé par l'utilisateur | `84cb55b` (Dex V5, 2026-12-05), `bed4d66`, `45005c5` | 10 + 10 |
| **Glacier** « Montagnes glacées » | Catalogue V5 originel | `84cb55b` | 9 (Chèvre, Lama, Ours, Loup, Yak, Aigle, Élan, Renard, Lynx) + Yéti (créature spéciale) |
| **Polar** « Terrains polaires » | Catalogue V5 originel, + Lièvre (réserve V5) en `7d3edd4` | `84cb55b`, `7d3edd4` | 10 |
| Outback, Jurassic, Fantasy, Ocean | Catalogue V5 originel | `84cb55b` | îles futures |
| **Olympus**, **GreatWall**, Garden | « espèces de l'image » fournie par l'utilisateur | `aae2b6d` (2026-12-07) | 4, 8, 8 |
| Desert, PurpleCanyon, Snow | **ajoutés pendant la session, sans validation** (PROPOSITION-BIOMES) | `467c6d5` (2026-12-07) | 4, 3, 4 |

Le code de course (`GameConfig.Zones`, `ProgressionTables.Order`, `Catalog.Islands`) suit encore l'ordre Savanna, Jungle, Desert, PurpleCanyon, Snow. Les boss de Glacier (Loup alpha, Ours ancestral, Aigle ancestral) et de Polar (Morse alpha, Bœuf musqué ancestral, Ours polaire ancestral) existent déjà dans `BossDefs.lua`.

### 1.2 Mapping proposé — DÉCISION À VALIDER (D1)

| # | Île (cahier) | Région Dex | Justification | Boss final (niveau 5) |
|---|---|---|---|---|
| 1 | Savane | Savanna | inchangée | Lion ancestral (existe) |
| 2 | Jungle | Jungle | inchangée | Anaconda ancestrale (existe) |
| 3 | Montagne | **Glacier** | île 3 du catalogue V5 originel ; boss déjà écrits | Aigle ancestral (existe) |
| 4 | Neige | **Polar** | « neige » = terrains polaires du V5 ; boss déjà écrits | Ours polaire ancestral (existe) |
| 5 | Antique | **Olympus + GreatWall** | Antiquité grecque (Biche, Tortue, Minotaure, Hydre) + Antiquité chinoise (Cheval, Singe, Coq, Panda, Grue, Pangolin, Kirin, Dragon chinois), toutes « de l'image » de l'utilisateur. Olympe seule n'a que 4 espèces, trop peu pour 5 niveaux | Hydre ancestrale (à créer) |

Règle « une espèce = une île » respectée : chaque espèce garde son identifiant de région du Dex (`Olympus` ou `GreatWall`). L'île de course « Antique » regroupe deux régions : ce sont deux décors de piste (temple grec, muraille), et le Pokédex de l'île affiche les deux sous-régions. Le biome visuel de course « Snow » (couleurs, obstacles neigeux) peut être réutilisé comme décor de l'île Neige.

**Mis en sommeil (gelé, pas supprimé)** : les régions Desert (Fennec, Chacal, Faucon, Oryx), PurpleCanyon (Puma, Chauve-souris, Varan) et Snow (Panthère des neiges, Mouflon, Marmotte, Lagopède). Elles n'apparaissent plus en course et sortent des tables de progression. Leurs données restent dans `Catalog`, `Variants`, `ZooData` et `BossDefs`. Pour un joueur qui en a capturé, l'espèce reste dans sa collection, son habitat continue de rapporter, et l'album les range sous « Expéditions (archives) ». Restent aussi en sommeil : Outback, Jurassic, Fantasy, Ocean et Garden (îles 6 et suivantes, futures).

**Respect des règles.** Le Crocodile reste une espèce distincte et l'Alligator n'existe pas. Le Guépard fantôme et l'Anaconda géant restent des variantes, jamais des espèces. Le Yéti reste une créature spéciale du Glacier : il n'est pas réintroduit d'office, n'apparaît pas en course et n'entre dans aucune règle (voir §10).

### 1.3 Règles de structure

- 5 niveaux par île, soit 25 niveaux. Valider le niveau 5 (boss final) ouvre l'île suivante, comme le fait aujourd'hui `LionBoss.applyVictory` vers `UnlockedIslands`.
- **Les anciennes îles restent utiles.** Elles offrent les variantes Mythiques et Précieuses à collectionner, les habitats à monter jusqu'au plafond (qui monte avec l'île atteinte), les missions quotidiennes qui peuvent viser une ancienne île, et des boss rejouables payés (§3.3).
- **Mini-boss des niveaux 3 et 4** (Buffle alpha, Éléphant ancestral, etc.) : ils deviennent des **défis facultatifs**, avec trophée et pièces. Le boss final ne dépend plus de leur victoire (aujourd'hui `BossRoster.next` exige le précédent). Raison : « un boss au niveau 5 de chaque île » ; les mini-boss restent un bonus.

---

## §2. Missions : deux systèmes distincts

| | A. Missions de course | B. Objectifs de progression |
|---|---|---|
| Rôle | variété, gains rapides | débloquer les niveaux et les îles |
| Durée | 3 emplacements actifs, la mission suivante arrive dès qu'une est validée | permanents, cumulés, jamais perdus |
| Récompense | 40 × mult. de course de l'île, plus une **caisse Améliorée toutes les 3 missions** | récompense de niveau (§3) |
| Débloque un niveau | **jamais** | oui |
| Code actuel | `RunMissions.lua` (8 missions, toutes payées à chaque course, 50 pièces + 20 XP) | `ProgressionTables` + `Objectives` |

### 2.A Missions de course (pool proposé : 16, filtré par île ouverte)

Trois missions sont actives à la fois (modèle Rodeo Stampede). Une mission « en une course » se fait en une exploration ; une mission « cumulée » se poursuit d'une course à l'autre.

| Id | Libellé | Type | Seuils par île (Sav / Jun / Mon / Nei / Ant) |
|---|---|---|---|
| m_capture | Capturer N animaux en une course | une course | 3 / 4 / 5 / 6 / 7 |
| m_survive | Survivre N s | une course | 45 / 60 / 75 / 90 / 120 |
| m_species | Capturer un(e) [espèce commune de l'île] | cumulée | 1 |
| m_switch | N changements de monture en une course | une course | 4 / 5 / 6 / 7 / 8 |
| m_nolife | Parcourir N m sans être éjecté | une course | 800 / 1 000 / 1 200 / 1 500 / 1 800 |
| m_jumps | Réussir N sauts | une course | 5 / 6 / 8 / 10 / 12 |
| m_rare | Capturer un animal Rare ou mieux | cumulée | 1 |
| m_obstacles | Franchir ou casser N obstacles | une course | 15 / 20 / 25 / 30 / 35 |
| m_distance | Atteindre N m | une course | 1 000 / 1 500 / 2 000 / 2 500 / 3 000 |
| m_variant | Capturer une variante non normale | cumulée | 1 |
| m_ride_new | Monter N espèces différentes en une course | une course | 3 / 4 / 5 / 6 / 6 |
| m_coins | Ramasser N pièces en une course | une course | 15 / 20 / 25 / 30 / 35 |
| m_breaker | Casser 3 obstacles avec une monture qui casse | une course | 3 |
| m_water | Traverser une rivière sur une monture nageuse | une course | 1 |
| m_crate | Ouvrir une caisse de piste | cumulée | 1 |
| m_chain | 3 captures sans toucher le sol entre deux montures | une course | 3 |

Gain moyen mesuré : 0,4 mission par course (débutant), 0,8 (intermédiaire), 1,2 (avancé). Cela représente 8 % du gain d'une course (tableau §5.2).

### 2.B Objectifs de progression

Types de compteurs, tous **par île** (correction du bogue B8 : aujourd'hui `Explorations` et `CoinsEarned` sont globaux).

| Code | Sens | Existe ? |
|---|---|---|
| EXPL | explorations terminées sur l'île (une course abandonnée ne compte pas) | oui, à rendre par île |
| SEEN | espèces **découvertes = rencontrées** (vues à moins de 40 m) | **non** : aujourd'hui « découverte » = capture (`finishCapture` remplit `Discovered`), donc SEEN et CAPT sont identiques. Nouvelle liste `Seen` |
| CAPT | espèces capturées | oui (`CapturedSpecies`) |
| RIDE | N animaux différents montés dans une même exploration | oui (`RunMax.DistinctAnimals`) |
| DISTRUNS | N explorations d'au moins X m | partiel : seul le meilleur est gardé (`CapRunTargetsToLatentState`), à compter par île |
| SWAPRUNS | N explorations avec au moins K changements | idem |
| SURV | une exploration d'au moins S secondes | oui |
| CLEAN | explorations sans seconde chance | oui |
| VAR | variantes non normales obtenues sur l'île | oui |
| COINS | pièces gagnées en course sur l'île (ne baisse jamais quand on dépense) | oui, à rendre par île |
| HAB | N habitats de l'île au niveau ≥ L (objectif de zoo léger) | **non**, à créer |
| BOSS | boss final vaincu | oui |

**L'interface (carte d'île) affiche** : l'objectif, la progression actuelle, ce qui reste, la récompense, et les conditions du niveau suivant (champ `next` de `Progress.levelPath`).

**Règle de rareté.** Aucun objectif obligatoire n'exige une espèce Légendaire. Les objectifs CAPT n'exigent jamais toutes les espèces quand l'île a une espèce Épique, sauf la Jungle, qui n'a pas d'Épique.

---

## §3. Les 25 niveaux

Temps : moyenne et 90e centile du Monte-Carlo (`--section levels`, 400 joueurs ; Débutant sur la Savane, Intermédiaire sur la Jungle et la Montagne, Avancé sur la Neige et l'Antique).

**Statut (lot 4, branche `claude/jeu2-lot4`) : IMPLÉMENTÉ.** Les 25 niveaux de ce § sont dans `ProgressionTables` (bloc `V2_OBJECTIVES`, synchronisé avec `LEVELS` du script : `python3 tools/economy_sim.py --section luasync`). Les récompenses de niveau sont versées par le serveur, une fois (`LevelClaimed[île][niveau]`). Détails : `Jeu-2-Rodeo-IMPL-LOT4-NIVEAUX.md`.

Récompense de niveau : 150 / 250 / 400 / 600 / 1 500, multipliée par le mult. de course de l'île. On y ajoute une caisse : aucune au niveau 1, Améliorée au niveau 2, Rare aux niveaux 3 et 4, Légendaire + trophée + monture exclusive cosmétique au niveau 5. **Aucun niveau ne coûte de pièces** (une barrière payante bloquerait sans rien apporter au jeu). Les objectifs COINS comptent les pièces **gagnées**, pas le solde.

### Différences type entre les niveaux 1 à 5 d'une île
- **Niveau 1** (15 à 20 min) : prise en main de l'île, rencontrer et capturer ses communes.
- **Niveau 2** (15 à 30 min) : élargir la collection, premier objectif de distance, un objectif de zoo léger.
- **Niveau 3** (30 à 50 min) : maîtrise (survie, enchaînement de montures), mini-boss facultatif.
- **Niveau 4** (30 à 45 min) : régularité (plusieurs courses longues), premières variantes, mini-boss facultatif.
- **Niveau 5** (45 à 85 min) : collection presque complète, performance de référence, boss final.

### 3.1 Savane (objectifs V2 de l'utilisateur, ajustés)

| Niv | Nom | Objectifs obligatoires | À capturer | Espèces à débloquer | Zoo | Courses (cumul île) | Coût | Récompense | Temps moyen (p90) | Débloque le suivant |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Découverte | 4 explorations ; capturer 3 espèces | 3 | communes et peu communes | — | 4 | 0 | 150 | 12 min (12) | tous les objectifs cochés |
| 2 | Exploration | découvrir 6 espèces ; 7 explorations | — | rencontrer 6 | 1 habitat au niveau 2 (80 pièces, 1re amélioration du tutoriel) | 7 | 0 | 250 + caisse Améliorée | 9 min (9) | idem |
| 3 | Aventurier | 10 explorations ; capturer 6 espèces | 6 | 1 rare | — | 10 | 0 | 400 + caisse Rare | 9 min (9) | idem ; mini-boss Buffle alpha facultatif |
| 4 | Expert | découvrir 9 espèces ; monter 5 animaux différents en une exploration ; 15 explorations | — | rencontrer 9 | — | 15 | 0 | 600 + caisse Rare | 29 min (60) | idem ; mini-boss Éléphant ancestral facultatif |
| 5 | Maître de la savane | découvrir les 10 espèces ; capturer 8 espèces sur 10 ; 20 explorations ; Lion ancestral vaincu | 8 | 2 Épiques facultatifs | — | 20 + tentatives de boss | 0 | 1 500 + Légendaire + trophée | 23 min (39) | ouvre la **Jungle** |

Total : 28 explorations, **1 h 23** (90e centile : environ 2 h). L'écart avec la cible de « environ 1 h » vient surtout du niveau 4 (« 5 animaux en une exploration » est difficile pour un débutant). Si la cible d'1 h est stricte, on passe à 4 animaux au niveau 4 et 5 au niveau 5 (voir D8).

Ajustements par rapport à la V2 : « découvrir 12 espèces » devient « les 10 » (la Savane en compte 10) ; « capturer 8 sur 10 » remplace « toutes » pour que les 2 Épiques (Lion, Guépard) restent facultatifs ; « découvrir » signifie « rencontrer » (SEEN).

### 3.2 Jungle (table V6 de l'utilisateur, conservée sauf 2 points)

| Niv | Nom | Objectifs obligatoires | À capturer | Espèces | Zoo | Courses | Coût | Récompense | Temps (p90) | Débloque |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Sous la canopée | 5 expl. ; découvrir 4 ; capturer 3 ; 4 animaux en une expl. ; 750 pièces gagnées | 3 | communes | — | 5 | 0 | 210 | 15 min (15) | tout coché |
| 2 | Rivière aux hippopotames | 10 expl. ; découvrir 6 ; capturer 5 ; 5 animaux en une expl. ; 2 000 pièces ; 2 expl. ≥ 1 000 m | 5 | Hippopotame | 1 habitat Jungle niv 2 (120) | 10 | 0 | 350 + Améliorée | 15 min (15) | idem |
| 3 | Lianes et marais | 15 expl. ; découvrir 10 ; capturer 7 ; 6 en une expl. ; 4 000 pièces ; 3 expl. ≥ 1 500 m ; survivre 45 s | 7 | 1re rare | — | 15 | 0 | 560 + Rare | 16 min (15) | idem ; Gorille alpha facultatif |
| 4 | Cœur de la jungle | 25 expl. ; capturer **9** (V6 : 10) ; 5 expl. ≥ 7 changements ; 7 en une expl. ; 7 500 pièces ; 5 expl. ≥ 2 000 m ; 3 sans seconde chance ; 3 variantes | 9 | rares | 2 habitats Jungle niv 3 (720) | 25 | 0 | 840 + Rare | 32 min (39) | idem ; Jaguar ancestral facultatif |
| 5 | L'anaconda ancestrale | 40 expl. ; découvrir 10 ; capturer 10 ; **8 espèces en une même expl.** (V6 : 10) ; 12 000 pièces ; 5 expl. ≥ 3 000 m ; 3 expl. ≥ 10 changements ; 5 variantes ; boss | 10 | toutes | — | 40 + boss | 0 | 2 100 + Légendaire | 83 min (141) | ouvre la **Montagne** |

Total : 54 explorations, **2 h 41**. Les 2 changements : « 10 espèces différentes dans une même partie » exige de croiser les 4 Rares (2,6 % chacune) dans la même course, c'est de la chance pure ; le passage à 8 l'évite. Au niveau 4, on capture 9 espèces sur 10. Les montants de pièces de la V6 sont conservés : ils sont atteints avant les autres objectifs (environ 25 000 pièces gagnées dans la Jungle).

### 3.3 Montagne (Glacier, 9 espèces)

| Niv | Nom | Objectifs obligatoires | À capturer | Espèces | Zoo | Courses | Coût | Récompense | Temps (p90) | Débloque |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Contreforts | 5 expl. ; découvrir 4 ; capturer 3 ; 1 500 pièces | 3 | communes | — | 5 | 0 | 285 | 15 min (15) | tout coché |
| 2 | Cols venteux | 12 expl. ; découvrir 6 ; capturer 5 ; 5 en une expl. ; 2 expl. ≥ 1 500 m ; 4 500 pièces | 5 | peu communes | 1 habitat Montagne niv 3 (530) | 12 | 0 | 475 + Améliorée | 21 min (21) | idem |
| 3 | Glaciers suspendus | 20 expl. ; découvrir 8 ; capturer 6 ; 6 en une expl. ; 3 expl. ≥ 2 000 m ; survivre 60 s ; 9 000 pièces | 6 | Ours, Lynx | — | 20 | 0 | 760 + Rare | 33 min (57) | Loup alpha facultatif |
| 4 | Crête des aigles | 32 expl. ; capturer 8 ; 5 expl. ≥ 7 changements ; 5 expl. ≥ 2 000 m ; 4 variantes ; 16 000 pièces | 8 | toutes sauf l'Épique | 3 habitats Montagne niv 3 (1 590) | 32 | 0 | 1 140 + Rare | 31 min (36) | Ours ancestral facultatif |
| 5 | L'aigle ancestral | 45 expl. ; découvrir 9 ; capturer 8 ; 7 en une expl. ; 5 expl. ≥ 2 500 m ; 6 variantes ; 24 000 pièces ; boss | 8 | Aigle facultatif | — | 45 + boss | 0 | 2 850 + Légendaire | 45 min (57) | ouvre la **Neige** |

Total : 49 explorations, **2 h 26**.

### 3.4 Neige (Polar, 10 espèces)

| Niv | Nom | Objectifs obligatoires | À capturer | Espèces | Zoo | Courses | Coût | Récompense | Temps (p90) | Débloque |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Premières neiges | 6 expl. ; découvrir 4 ; capturer 4 ; 5 000 pièces | 4 | communes | — | 6 | 0 | 375 | 18 min (18) | tout coché |
| 2 | La banquise | 14 expl. ; découvrir 7 ; capturer 6 ; 6 en une expl. ; 2 expl. ≥ 2 000 m ; 12 000 pièces | 6 | peu communes | 2 habitats Neige niv 3 (1 440) | 14 | 0 | 625 + Améliorée | 24 min (24) | idem |
| 3 | Aurores | 25 expl. ; découvrir 9 ; capturer 7 ; 7 en une expl. ; 3 expl. ≥ 2 500 m ; survivre 75 s ; 25 000 pièces | 7 | Manchot empereur, Harfang | — | 25 | 0 | 1 000 + Rare | 33 min (33) | Morse alpha facultatif |
| 4 | Blizzard | 38 expl. ; capturer 9 ; 5 expl. ≥ 8 changements ; 5 expl. ≥ 3 000 m ; 5 variantes ; 5 sans seconde chance ; 40 000 pièces | 9 | toutes sauf l'Épique | 3 habitats Neige niv 4 (4 680 au total sur l'île) | 38 | 0 | 1 500 + Rare | 39 min (39) | Bœuf musqué ancestral facultatif |
| 5 | L'ours polaire ancestral | 55 expl. ; découvrir 10 ; capturer 9 ; 8 en une expl. ; 5 expl. ≥ 3 500 m ; 7 variantes ; 60 000 pièces ; boss | 9 | Ours polaire facultatif | — | 55 + boss | 0 | 3 750 + Légendaire | 56 min (60) | ouvre l'**Antique** |

Total : 57 explorations, **2 h 50**.

### 3.5 Antique (Olympe + Grande Muraille, 12 espèces)

| Niv | Nom | Objectifs obligatoires | À capturer | Espèces | Zoo | Courses | Coût | Récompense | Temps (p90) | Débloque |
|---|---|---|---|---|---|---|---|---|---|---|
| 1 | Les ruines | 6 expl. ; découvrir 4 ; capturer 4 ; 7 000 pièces | 4 | communes | — | 6 | 0 | 480 | 18 min (18) | tout coché |
| 2 | La Grande Muraille | 16 expl. ; découvrir 7 ; capturer 6 ; 6 en une expl. ; 2 expl. ≥ 2 500 m ; 18 000 pièces | 6 | peu communes | 2 habitats Antique niv 3 | 16 | 0 | 800 + Améliorée | 30 min (30) | idem |
| 3 | Le temple | 30 expl. ; découvrir 9 ; capturer 8 ; 7 en une expl. ; 3 expl. ≥ 3 000 m ; survivre 90 s ; 35 000 pièces | 8 | Panda | — | 30 | 0 | 1 280 + Rare | 48 min (60) | Minotaure alpha facultatif |
| 4 | Le labyrinthe | 45 expl. ; capturer 9 ; 5 expl. ≥ 9 changements ; 5 expl. ≥ 3 500 m ; 6 variantes ; 55 000 pièces | 9 | 1 Épique | 4 habitats Antique niv 4 (8 320 au total sur l'île) | 45 | 0 | 1 920 + Rare | 42 min (45) | Kirin ancestral facultatif |
| 5 | L'hydre ancestrale | 65 expl. ; découvrir 11 ; capturer 10 ; 8 en une expl. ; 5 expl. ≥ 4 000 m ; 8 variantes ; 85 000 pièces ; boss | 10 | Légendaires facultatives | — | 65 + boss | 0 | 4 800 + Légendaire | 64 min (69) | fin du chemin principal ; habitats niv 9 débloqués |

Total : 67 explorations, **3 h 21**. **Total des 25 niveaux : 253 explorations, environ 12 h 40 de jeu actif.**

### 3.6 Boss : récompenses
- **Boss final, première victoire** : c'est la récompense du niveau 5 ci-dessus. Le trophée et la monture exclusive sont cosmétiques (`LionBoss.applyVictory`, `FirstBonus`).
- **Rejeu payé** : 200 × mult. de course, **3 rejeux payés par jour** (aujourd'hui `LionBoss.MAX_REPLAYS_PER_DAY = 5` et 400 pièces fixes).
- **Mini-boss facultatifs** (niveaux 3 et 4) : première victoire 300 / 500 × mult., puis rejeu 100 × mult. dans la même limite de 3 par jour.

---

## §4. Pièces : grille complète des coûts

Il n'y a qu'**une seule monnaie**, les pièces. Elles financent les habitats, les services, les décorations, le coffre du zoo et la seconde chance. Les prix suivent la progression réelle : **une amélioration courante coûte entre 0,5 et 3 courses de l'île où l'on joue**, et un achat important (service niveau 3, coffre) entre 5 et 15 courses.

### 4.1 Habitats (enclos) : pièces pour atteindre le niveau

Formule : `UPGRADE_BASE[rareté] × COST_ISLAND[île] × COST_FACTOR[niveau]`, arrondi à 10.
- UPGRADE_BASE : Commun 80, Peu commun 120, Rare 200, Épique 320, Légendaire 520.
- COST_FACTOR (niveaux 2 à 9) : 1 ; 2 ; 3,5 ; 6 ; 10 ; 16 ; 25 ; 40.
- COST_ISLAND : 1 ; 1,5 ; 2,2 ; 3 ; 4.

| Île / rareté | →2 | →3 | →4 | →5 | →6 | →7 | →8 | →9 |
|---|---|---|---|---|---|---|---|---|
| Savane Commun | 80 | 160 | 280 | 480 | 800 | 1 280 | 2 000 | 3 200 |
| Savane Rare | 200 | 400 | 700 | 1 200 | 2 000 | 3 200 | 5 000 | 8 000 |
| Savane Épique | 320 | 640 | 1 120 | 1 920 | 3 200 | 5 120 | 8 000 | 12 800 |
| Jungle Commun | 120 | 240 | 420 | 720 | 1 200 | 1 920 | 3 000 | 4 800 |
| Jungle Rare | 300 | 600 | 1 050 | 1 800 | 3 000 | 4 800 | 7 500 | 12 000 |
| Montagne Commun | 180 | 350 | 620 | 1 060 | 1 760 | 2 820 | 4 400 | 7 040 |
| Montagne Épique | 700 | 1 410 | 2 460 | 4 220 | 7 040 | 11 260 | 17 600 | 28 160 |
| Neige Commun | 240 | 480 | 840 | 1 440 | 2 400 | 3 840 | 6 000 | 9 600 |
| Neige Épique | 960 | 1 920 | 3 360 | 5 760 | 9 600 | 15 360 | 24 000 | 38 400 |
| Antique Commun | 320 | 640 | 1 120 | 1 920 | 3 200 | 5 120 | 8 000 | 12 800 |
| Antique Légendaire | 2 080 | 4 160 | 7 280 | 12 480 | 20 800 | 33 280 | 52 000 | 83 200 |

(Toutes les raretés de toutes les îles : `--section zoo`.)

**Niveau maximal d'habitat selon l'île atteinte** : Savane 3, Jungle 5, Montagne 6, Neige 7, Antique 8, puis 9 après l'Hydre. C'est la garantie que les pièces (gagnées ou achetées) ne remplacent jamais les courses (§9, §15).

Comparaison avec l'actuel (`Habitats.lua`) : BaseUpgrade 150 à 1 800, UpgradeFactor jusqu'à ×500, soit 144 380 pièces pour monter un Buffle au niveau 9 (75 000 pour le seul dernier niveau). Proposé : 11 280 pour le Buffle au niveau 9.

### 4.2 Services, coffre, décorations, seconde chance

| Achat | Coût (pièces) | Effet | Condition |
|---|---|---|---|
| Snacks 1 / 2 / 3 | 500 / 1 500 / 4 000 | revenu du zoo +3 / +5 / +8 % (cumul) | Savane |
| Toilettes et propreté 1 / 2 / 3 | 450 / 1 350 / 3 500 | +2 / +4 / +6 % | Savane |
| Souvenirs 1 / 2 / 3 | 900 / 2 700 / 7 000 | +3 / +5 / +8 % | Jungle |
| Studio photo 1 / 2 / 3 | 1 400 / 4 200 / 10 000 | +3 / +5 / +8 % | Montagne |
| **Plafond services** | | **+30 % au total** | |
| Coffre du zoo 1 / 2 | 6 000 / 20 000 | plafond hors ligne 4 h → 5 h → 6 h | Montagne / Neige |
| Décorations (existantes, `ZooData.Decorations`) | 25 à 1 500 | +0,25 % de revenu par point d'attractivité, plafond +15 % (60 points) ; certaines sont purement esthétiques (allées, sols) | aucune |
| Seconde chance en pièces (une par course, comptée dans les 3 revives) | **1 000 / 3 000 / 6 000 / 12 000 / 20 000** selon l'île (lot 8, recalibré ; proposition D4 : 1 000 / 3 000 / 8 000 / 20 000 / 50 000) | reprendre la course après une éjection, 25 m en arrière | facultative ; 6 à 11 courses du profil de l'île, 100 à 150 min de zoo (`economy_sim.py --section secondchance`) |

### 4.3 Ordres de grandeur

| Achat | Prix | En courses de l'île |
|---|---|---|
| 1re amélioration (Buffle →2) | 80 | 0,5 course de débutant |
| Snacks niveau 1 | 500 | 3,3 courses de débutant |
| Habitat Commun Jungle →4 | 420 | 0,9 course |
| Souvenirs niveau 1 | 900 | 1,8 course de Jungle |
| Tous les habitats de la Savane au plafond (3) | 5 280 | environ 1,7 h de Savane pour un débutant |
| Coffre du zoo niveau 2 | 20 000 | 12 courses de Neige |
| Tous les habitats des 5 îles au niveau 9 | 2 182 180 | environ 43 h de jeu avancé (objectif d'après-jeu) |

---

## §5. Économie des courses

### 5.1 Formule (D11 appliquée, lot 5B) : l'argent de course vient UNIQUEMENT des caisses d'argent

> D11 REMPLACE l'ancienne formule (0,08 pièce/m, captures payées, pièces au sol). Plus de paiement au mètre, plus de pièces au sol : elles sont remplacées par des **caisses d'argent** posées sur le parcours. Les captures rapportent **0 pièce** (XP, collection, progression). Ancienne formule conservée dans `tools/economy_sim.py` (`legacy_income`) comme référence de calibrage seulement.

| Élément | Valeur retenue |
|---|---|
| Valeur d'une caisse | **base 30 × mult. d'île × facteur de distance** (entier) |
| Mult. d'île | Savane 1 ; Jungle 1,4 ; Montagne 1,9 ; Neige 2,5 ; Antique 3,2 |
| Facteur de distance | 1 au départ, linéaire jusqu'à **2,5 à 1 500 m** de course, puis borné |
| Densité | **6 caisses par 1 000 m** (`GameConfig.CratesPerKm`, une caisse au plus par intervalle entre rangées) |
| Taux de ramassage supposé | 60 % des caisses posées, identique pour tous les profils (hypothèse de calibrage) |
| Contact | proximité serveur (rayon 4), `CanCollide = false` : la course ne s'arrête jamais ; caisse consommée une seule fois |
| Garde-fou par course | inchangé : 2 000 × mult. d'île, sur le total des caisses encaissées |
| Monture / Game Pass | capacité `CoinBonus` et VIP (+5 %) multiplient la valeur ; « Collecteur » (`CrateMult`) ajoute (CrateMult - 1) × 10 % de la caisse, sous le plafond de 500 pièces bonus d'habitat |
| Missions de course | inchangées (40 × mult. dans la simulation, 50 pièces en jeu) |

Valeur d'une caisse selon la distance de course (pièces) :

| Distance | Savane | Jungle | Montagne | Neige | Antique |
|---|---|---|---|---|---|
| 0 m | 30 | 42 | 57 | 75 | 96 |
| 500 m | 45 | 63 | 85 | 112 | 144 |
| 1 000 m | 60 | 84 | 114 | 150 | 192 |
| 1 500 m et plus | 75 | 105 | 142 | 187 | 240 |

Calibrage : les caisses redistribuent le revenu moyen d'avant D11 (distance + ramassées + captures + caisses de piste, hors missions). Écart mesuré sur le joueur du chemin principal : Savane/Débutant -5 %, Jungle/Intermédiaire +5 %, Montagne/Intermédiaire 0 %, Neige/Avancé -2 %, Antique/Avancé -5 % ; sur les 15 combinaisons, écart moyen environ 4 % (pire cas : Débutant en Antique -17 %, hors chemin principal). Les durées de progression du Monte-Carlo (§17) restent identiques à l'heure près.

### 5.2 Gain moyen RÉALISTE d'une course (courses ratées comprises)

> Chiffres d'avant D11 (référence). Avec les caisses, le total est conservé à quelques pour cent près : chemin principal 146 / 508 / 630 / 1 547 / 1 849 (missions comprises) ; tableau complet : `python3 tools/economy_sim.py --section runs`.

| Île | Débutant | Intermédiaire | Avancé |
|---|---|---|---|
| Savane | 154 (781 m) | 387 (1 746 m) | 776 (3 155 m) |
| Jungle | 195 (724 m) | 487 (1 610 m) | 982 (2 912 m) |
| Montagne | 257 (675 m) | 629 (1 490 m) | 1 272 (2 696 m) |
| Neige | 322 (639 m) | 780 (1 405 m) | 1 582 (2 540 m) |
| Antique | 401 (604 m) | 954 (1 319 m) | 1 935 (2 384 m) |

Part des courses ratées (moins de 400 m) : 30 % pour un débutant, 15 % pour un intermédiaire, 8 % pour un avancé.

Décomposition pour le joueur du chemin principal :

| Île | Profil | Distance | Bonus distance | Ramassées | Captures | Missions | Caisses | **Total** | Part caisses |
|---|---|---|---|---|---|---|---|---|---|
| Savane | Débutant | 781 | 62 | 12 | 55 | 12 | 11 | **154** | 7 % |
| Jungle | Intermédiaire | 1 610 | 179 | 47 | 151 | 40 | 70 | **487** | 14 % |
| Montagne | Intermédiaire | 1 490 | 226 | 59 | 207 | 54 | 82 | **629** | 13 % |
| Neige | Avancé | 2 540 | 489 | 167 | 537 | 114 | 276 | **1 582** | 17 % |
| Antique | Avancé | 2 384 | 593 | 200 | 677 | 145 | 320 | **1 935** | 17 % |

Course courte / moyenne / longue (intermédiaire) :

| Île | 500 m | 1 500 m | 3 000 m | 5 000 m |
|---|---|---|---|---|
| Savane | 136 | 343 | 730 | 1 123 |
| Jungle | 185 | 468 | 1 001 | 1 535 |
| Montagne | 259 | 651 | 1 388 | 2 133 |
| Neige | 340 | 857 | 1 826 | 2 807 |
| Antique | 443 | 1 113 | 2 368 | 3 643 |

### 5.3 Sur 10 courses, 30 min, 1 h

| Profil (île) | 10 courses = 30 min | 1 h |
|---|---|---|
| Débutant (Savane) | 1 535 | 3 071 |
| Intermédiaire (Jungle) | 4 871 | 9 742 |
| Intermédiaire (Montagne) | 6 287 | 12 574 |
| Avancé (Neige) | 15 823 | 31 646 |
| Avancé (Antique) | 19 352 | 38 705 |

(Tableau complet par île et par profil : `--section runs`.)

**On a assez de pièces sans Robux.** Chaque île se joue au plafond des habitats avec ses propres gains : la Savane rapporte environ 5 000 pièces de course pour 5 280 de plafond d'habitats ; pour les îles suivantes, voir §16. Les objectifs de zoo obligatoires coûtent 4,6 % des gains (simulation 6).

---

## §6. Caisses (D11 : caisses d'argent en course ; caisses à contenu pour le reste)

> **D11 appliquée.** Les caisses posées sur la piste sont des **caisses d'argent** (§5.1) : pièces seulement, non bloquantes, animation de pièces côté client (`CrateHit`). Les tirages à contenu aléatoire ci-dessous (boosts, décorations, points de saison) ne sont plus posés sur la piste ; ils restent prévus pour les paliers, missions et calendrier (hors lot 5B, non implémentés). Le tableau §5.2 « Caisses » est donc fusionné dans le total des caisses d'argent.

**Règles fermes.** Aucune caisse n'est vendue. Aucune caisse n'est indispensable. Leur contenu est aléatoire, **avec des probabilités publiées dans le jeu** (bouton « i » de la caisse). Les montants s'ajustent à l'île où la caisse est obtenue (× mult. de course). Une caisse ne donne jamais d'espèce, de niveau d'habitat ni de progression d'île.

| Caisse (nom en jeu) | Obtention | Disponible | Fréquence moyenne | Contenu et probabilités | Pièces moy. (× mult.) | Valeur moy. Savane / Antique |
|---|---|---|---|---|---|---|
| **Classique** (bois) | posée sur la piste, à ramasser | toutes îles, dès le niveau 1 | 1,5 par 1 000 m posées ; 0,5 à 1,7 ramassée par course | 80 % pièces (15, de 10 à 20) ; 12 % 20 points de saison ; 8 % boost de course | 12 | 21 / 155 |
| **Améliorée** (fer) | palier tous les 1 500 m ; 3 missions de course validées ; récompense du niveau 2 | toutes îles | 0,3 à 1,4 par course | 70 % pièces (50) ; 15 % 60 points de saison ; 10 % boost de course ; 5 % décoration commune | 35 | 53 / 276 |
| **Rare** (argent) | palier 3 000 m et 6 000 m ; 3 quotidiennes du jour ; niveaux 3 et 4 ; calendrier | toutes îles | environ 1 par jour + paliers | 60 % pièces (150) ; 15 % boost de zoo ; 15 % décoration commune ; 10 % décoration rare | 90 | 165 / 973 |
| **Épique** (or) | 4 hebdomadaires sur 5 ; mini-boss (1re victoire) ; calendrier, jour 14 | dès la Jungle | environ 1 par semaine | 50 % pièces (400) ; 20 % décoration rare ; 20 % double boost ; 10 % skin de caisse (teinte cosmétique) | 200 | 333 / 1 874 |
| **Légendaire** (diamant) | 5 hebdomadaires sur 5 ; boss final (1re victoire) ; calendrier, jour 30 | toutes îles | environ 1 par semaine + 5 boss | 100 % pièces (1 000) + 100 % décoration rare + 25 % skin de caisse exclusif | 1 000 | 1 500 / 4 800 |

**Boosts.** Le boost de course donne +25 % de pièces sur les 3 explorations suivantes. Le boost de zoo donne +25 % de revenus du zoo pendant 1 h (en ligne ou hors ligne). Le double boost donne les deux. Deux boosts du même type ne se cumulent pas : la durée s'ajoute, avec un plafond de 6 courses ou 3 h en réserve.

**La Légendaire** vaut environ 2,5 courses du joueur à son île. Elle est intéressante (décoration rare garantie, skin exclusif possible), mais ne contourne rien.

**Poids dans le revenu.** Les caisses font 7 % du gain d'une course débutant et environ 17 % en avancé (tableau §5.2). Hors course (quotidiennes, hebdomadaires, calendrier), elles ajoutent environ 5 % du revenu hebdomadaire d'un joueur régulier.

**Code actuel.** Il n'existe pas de vraie caisse : `HabitatPerks.CrateMult` multiplie seulement les pièces ramassées (« caisses x N ») et `GameConfig.Capacity` (coffre ChestChance) est vide. On garde `CrateMult` sous le nom « Collecteur », un avantage d'habitat qui multiplie les pièces ramassées, borné à ×5 par `LIMITS`.

---

## §7. Économie du zoo

### 7.1 Formule unique (serveur)

```
Revenu/h = Σ habitats [ ZOO_BASE_H[rareté] × ZOO_ISLAND[île] × LEVEL_MULT[niveau] × (1 + bonus variantes ≤ 50 %) ]
           × (1 + services ≤ 30 % + décor ≤ 15 %) × (2 si Game Pass Double zoo) × (1,25 si boost de zoo)
```

- ZOO_BASE_H (pièces/h au niveau 1) : Commun 24, Peu commun 36, Rare 60, Épique 96, Légendaire 156.
- LEVEL_MULT (niveaux 1 à 9) : 1 ; 1,5 ; 2 ; 2,6 ; 3,2 ; 3,9 ; 4,6 ; 5,4 ; 6,3. Strictement croissant : **un niveau de plus rapporte toujours plus**, ce qui corrige le bogue B3.
- ZOO_ISLAND : 1 ; 1,2 ; 1,45 ; 1,7 ; 2.

**Les visiteurs deviennent un affichage** : 1 visiteur visible par tranche de 60 pièces/h, 40 au maximum. Les données existantes (`Visitors.lua` : types, satisfaction, statistiques) restent pour l'ambiance et l'historique, mais **ne fixent plus le montant**. Aujourd'hui, le revenu dépend du budget des visiteurs (60 à 500) et du prix d'arrêt (50 % du revenu/min) : c'est la cause des niveaux qui font baisser le revenu (B3) et du zoo qui rapporte jusqu'à 50 000 pièces/h (B4). Voir D2.

### 7.2 Grille des revenus par rareté (pièces/h)

| Rareté (Savane) | N1 | N2 | N3 | N4 | N5 | N6 | N7 | N8 | N9 |
|---|---|---|---|---|---|---|---|---|---|
| Commun | 24 | 36 | 48 | 62 | 77 | 94 | 110 | 130 | 151 |
| Peu commun | 36 | 54 | 72 | 94 | 115 | 140 | 166 | 194 | 227 |
| Rare | 60 | 90 | 120 | 156 | 192 | 234 | 276 | 324 | 378 |
| Épique | 96 | 144 | 192 | 250 | 307 | 374 | 442 | 518 | 605 |
| Légendaire (Antique) | 312 | 468 | 624 | 811 | 998 | 1 217 | 1 435 | 1 685 | 1 966 |

Un Commun au niveau 1 rapporte 24 pièces/h, contre 156 pour un Légendaire : le commun rapporte moins mais reste utile (c'est aussi le moins cher à améliorer). Autres îles : × mult. de zoo (`--section zoo`).

### 7.3 Bonus d'enclos (bornés)
- **Niveau** : revenu × LEVEL_MULT (ci-dessus). La capacité visible (`Habitats.Capacity`) et l'attractivité suivent, sans effet économique caché.
- **Variantes possédées de l'espèce** : Insolite +3 %, Rare +6 %, Précieuse +10 %, Mythique +20 %, cumulés et plafonnés à **+50 %** par habitat.
- **Avantages de course par niveau** (`HabitatPerks`, déjà codé) : fréquence de l'espèce, temps de colère, pouvoir, +50 % de billets au niveau 4, variante rare au niveau 9. Les bornes existantes (`LIMITS`) sont gardées.
- **Amortissement par le zoo seul** (cherché volontairement, pour que le zoo ne devienne pas une machine) : 6,7 h pour le niveau 2, 15 h pour le niveau 3, 22 h pour le niveau 4, 39 h pour le niveau 5, jusqu'à 148 h pour le niveau 9. Les hauts niveaux se paient d'abord par les avantages de course et la collection.

### 7.4 Zoo type d'un joueur du chemin principal (à son arrivée au niveau 3 de l'île)

| Île | Habitats | Niveau moyen | Services | Décor | Pièces/h | Pièces/min |
|---|---|---|---|---|---|---|
| Savane | 5 | 1,4 | 0 % | +1 % | 193 | 3,2 |
| Jungle | 16 | 2,3 | +5 % | +3 % | 1 374 | 23 |
| Montagne | 26 | 3,2 | +13 % | +6,2 % | 3 635 | 61 |
| Neige | 36 | 3,9 | +21 % | +10 % | 7 183 | 120 |
| Antique | 46 | 4,4 | +27 % | +13,8 % | 12 465 | 208 |

**Départ** : un seul habitat ouvert, celui du **Buffle** (la monture de départ, `AnimalConfig.StartingAnimal`). Les 3 autres habitats d'office (Zèbre, Éléphant, Girafe, `Hub.StarterSpecies`) s'ouvrent à la capture, ce qui supprime l'incohérence E14 de l'audit. Voir D9.

---

## §8. Hors connexion et plafond

| Paramètre | Actuel | Proposé |
|---|---|---|
| Rythme hors ligne | 100 % (simulation des visiteurs) | **50 % du rythme en ligne** |
| Durée maximale | 240 min (`Visitors.MAX_OFFLINE_MINUTES`) ; `Habitats.MAX_STORED_MINUTES = 480` inutilisé et contradictoire | **4 h**, puis 5 h et 6 h avec le coffre du zoo (§4.2) ; `MAX_STORED_MINUTES` supprimé |
| Calcul | `Visitors.advance` depuis `state.lastTick` (horloge serveur) | même point de départ : `gain = taux × 0,5 × min(absence, plafond)`, calcul en une fois, sans simulation minute par minute |
| Notification | aucune (audit E4) | « Absent 6 h 12. Ton zoo a généré 4 121 pièces. Plafond de 4 h atteint : 2 748 pièces récupérées. » + bouton ENCAISSER |

| Zoo (île) | Pièces/h en ligne | 1 h hors ligne | 2 h | 4 h (plafond) | 24 h | 72 h | Avec coffre 6 h |
|---|---|---|---|---|---|---|---|
| Savane | 193 | 96 | 193 | 385 | 385 | 385 | 578 |
| Jungle | 1 374 | 687 | 1 374 | 2 748 | 2 748 | 2 748 | 4 121 |
| Montagne | 3 635 | 1 818 | 3 635 | 7 271 | 7 271 | 7 271 | 10 906 |
| Neige | 7 183 | 3 591 | 7 183 | 14 366 | 14 366 | 14 366 | 21 549 |
| Antique | 12 465 | 6 232 | 12 465 | 24 929 | 24 929 | 24 929 | 37 394 |

Justification des 50 %. Au plafond, le hors ligne vaut 2,5 à 13 courses (8 à 40 min de jeu). C'est intéressant pour qui se connecte 2 ou 3 fois par jour, mais une semaine d'absence n'apporte pas plus que 4 h. Jouer reste toujours plus rentable qu'attendre. À 100 %, le plafond vaudrait jusqu'à 26 courses, et l'attente concurrencerait le jeu.

**Sauvegarde.** `lastTick` est écrit à chaque sauvegarde du zoo. Le gain hors ligne est versé dans la caisse du zoo (`state.cash`), jamais directement dans le solde. L'encaissement reste celui d'aujourd'hui (caisse remise à zéro AVANT le crédit), donc rien n'est versé deux fois.

---

## §9. Équilibre zoo / courses (point le plus important)

| Île | Profil | 1 course | 30 min | 1 h de courses | Zoo /h | Zoo 4 h | Zoo 8 h en ligne | Hors ligne au plafond | Part passive en session | Plafond = N courses |
|---|---|---|---|---|---|---|---|---|---|---|
| Savane | Débutant | 154 | 1 535 | 3 071 | 193 | 771 | 1 542 | 385 | 6 % | 2,5 |
| Jungle | Intermédiaire | 487 | 4 871 | 9 742 | 1 374 | 5 495 | 10 990 | 2 748 | 12 % | 5,6 |
| Montagne | Intermédiaire | 629 | 6 287 | 12 574 | 3 635 | 14 541 | 29 083 | 7 271 | 22 % | 12 |
| Neige | Avancé | 1 582 | 15 823 | 31 646 | 7 183 | 28 732 | 57 464 | 14 366 | 18 % | 9,1 |
| Antique | Avancé | 1 935 | 19 352 | 38 705 | 12 465 | 49 859 | 99 717 | 24 929 | 24 % | 13 |

**Rapport idéal (cible de réglage).** En session, le revenu passif pèse 5 à 10 % au début, 15 à 25 % en milieu de jeu et 25 à 30 % en fin de jeu, **jamais plus de 30 %**. Au retour, le gain hors ligne au plafond vaut **5 à 15 courses** de l'île courante.

**Rôles distincts.**
- **Courses** : seule source de nouvelles espèces, de variantes, de progression d'île et de boss. Elles apportent 70 à 95 % des pièces.
- **Zoo** : il valorise chaque capture (chaque espèce rapporte pour toujours), donne un revenu de retour et constitue le premier puits de pièces. Avec un zoo très développé, les courses gardent leur intérêt : elles rapportent 3 à 15 fois plus par heure, et le plafond d'habitat exige d'avancer dans les îles.

**Garde-fous.** Plafond d'habitat par île, hors ligne à 50 % sur 4 h, services plafonnés à +30 %, décor à +15 %, variantes à +50 %.

---

## §10. Raretés et espèces

### 10.1 Hiérarchie

On garde **5 raretés d'espèce**, déjà présentes dans le code (`Catalog.Rarities`, `Spawner.RarityWeights`) : Commun, Peu commun, Rare, Épique, Légendaire. On ne garde pas Mythique ni Divin pour les espèces : le mot « Mythique » est réservé au palier de variante le plus haut (§11), et une 6e ou 7e rareté d'espèce compliquerait sans rien apporter. Le Dex liste 7 raretés (`Dex.Rarities`) : il sera aligné sur 5.

Le libellé affiché « Différent » (`Catalog.Rarities.Uncommon.DisplayName`) devient « Peu commun », comme dans le cahier de l'utilisateur.

| Rareté | Poids de rencontre | Difficulté de capture (1-5) | Récompense de capture (× mult.) | Zoo N1 (/h, × île) | Coût d'habitat (× île) | Fréquence | Intérêt |
|---|---|---|---|---|---|---|---|
| Commun | 60 | 2 | 25 | 24 | 80 | 12 à 30 % par espèce | rapide à capturer, monture de base, habitat peu coûteux |
| Peu commun | 25 | 3 | 40 | 36 | 120 | environ 8 % par espèce | capacités utiles (saut, sprint) |
| Rare | 10 | 4 | 60 | 60 | 200 | 2,6 à 5 % (10 % si seule de son rang) | capacités fortes, bon revenu |
| Épique | 4 | 5 | 100 | 96 | 320 | 2 à 4 % | espèces prestigieuses, jamais obligatoires |
| Légendaire | 1 | 5 | 200 | 156 | 520 | 0,5 % | objectif ultime, jamais obligatoire |

Le poids d'une rareté absente de l'île se répartit sur les raretés présentes, comme dans `Spawner.pickRarity` aujourd'hui. Conséquence notable : l'Hippopotame, seul Peu commun de la Jungle, sort à 26 %. C'est un choix du catalogue validé, à garder ou à corriger en ajoutant un 2e Peu commun.

### 10.2 Espèces par île et par rareté

| Île | Commun | Peu commun | Rare | Épique | Légendaire |
|---|---|---|---|---|---|
| Savane (10) | Buffle, Zèbre | Girafe, Autruche, Hyène | Éléphant, Vautour, Léopard | Lion, Guépard | — |
| Jungle (10) | Gorille, Sanglier, Crocodile, Toucan, Perroquet | Hippopotame | Rhinocéros, Tigre, Jaguar, Anaconda | — | — |
| Montagne (9) | Chèvre, Lama, Renard | Loup, Yak, Élan | Ours, Lynx | **Aigle** (ZooData : Rare) | — |
| Neige (10) | Phoque, Renard arctique, Renne, Lièvre | Manchot royal, Morse, Bœuf musqué | Manchot empereur, Harfang | Ours polaire | — |
| Antique (12) | Biche, Cheval, Singe, Coq | Tortue, Grue, Pangolin | Panda | Minotaure, Kirin | Hydre, Dragon chinois |

Savane et Jungle reprennent les raretés de `Catalog.lua` (validées). Montagne, Neige et Antique reprennent les classes de `ZooData` (choix de conception non validés), avec un seul changement : l'Aigle passe Épique, car c'est le boss final de l'île. Les statistiques de course de ces 31 espèces (vitesse, capacité) sont à créer dans `Catalog.lua`, hors du périmètre de ce document.

### 10.3 Classements

| Catégorie | Espèces |
|---|---|
| Les plus communes | Buffle et Zèbre (30 % chacun en Savane), Chèvre, Lama, Renard (20 %) |
| Les plus rares, par île | Savane : Lion, Guépard (2 %) ; Jungle : les 4 Rares (2,6 %) ; Montagne : Aigle (4 %) ; Neige : Ours polaire (4 %) ; Antique : Hydre, Dragon chinois (0,5 %) |
| Les plus difficiles à capturer (5/5) | Lion, Guépard, Aigle, Ours polaire, Minotaure, Kirin, Hydre, Dragon chinois |
| Exceptionnelles | Hydre, Dragon chinois (seules Légendaires) |
| Les plus prestigieuses (objectifs ultimes) | variante **Mythique** d'une Légendaire (0,5 % × 0,9 %), montures exclusives des 5 boss finaux, collection complète 51 espèces × 9 variantes |

---

## §11. Variantes (même espèce, autre apparence)

Les 9 variantes nommées par espèce sont gardées (`Variants.lua`, par exemple Buffle Doré ou Buffle Soleil). Elles sont rangées en **5 paliers**, nommés autrement que les raretés d'espèce pour éviter la confusion : Normale (1), Insolite (2), Rare (3), Précieuse (2), Mythique (1). Une variante ne compte **jamais** comme une espèce (`Dex.addVariant`). On n'ajoute pas de mutation Cristal, Ombre ou Cosmique : 9 apparences par espèce suffisent, et en ajouter multiplierait le contenu artificiellement.

| Palier | Nb | Probabilité par capture, début de course (actuel → proposé) | à 3 000 m | ≥ 6 000 m | × capture | Bonus d'habitat | Effet visuel |
|---|---|---|---|---|---|---|---|
| Normale | 1 | 42,4 % → 42,4 % | 25,4 → 34,8 % | 18,1 → 29,6 % | ×1 | 0 | aucun |
| Insolite | 2 | 33,9 → 33,9 % | 30,5 → 34,8 % | 29,0 → 35,5 % | ×1,5 | +3 % | teinte |
| Rare | 3 | 19,1 → 19,1 % | 28,6 → 23,5 % | 32,7 → 26,6 % | ×2 | +6 % | teinte + reflets |
| Précieuse | 2 | 4,2 → 4,2 % | 12,7 → 6,1 % | 16,3 → 7,4 % | ×4 | +10 % | brillance, particules |
| Mythique | 1 | 0,4 → 0,4 % | 2,8 → 0,7 % | 3,8 → 0,9 % | ×10 | +20 % | aura, traînée |

- **Changement de réglage** : `GameConfig.Variants.RarityGain` passe de 0 / 1 / 3 / 8 / 20 à 0 / 0,5 / 1 / 1,5 / 2. Aujourd'hui, une longue course rend la Mythique 9 fois plus probable (3,8 %), ce qui vide la collection de son prestige. `RewardMult` passe de 1 / 1,5 / 3 / 6 / 15 à 1 / 1,5 / 2 / 4 / 10.
- **Conditions de rencontre** : la probabilité monte avec la distance de la course et 25 % du record (inchangé). Recommandation : `OwnedBoost` 2 → 1, car proposer 2 fois plus une variante déjà possédée ralentit la collection.
- **Cumul** : les bonus de variantes d'une espèce s'additionnent (plafond +50 % par habitat). Ils ne se cumulent ni avec une autre espèce ni entre îles. Une Mythique vaut un vrai bonus (+20 %) mais n'égale pas 2 niveaux d'habitat, donc les autres animaux gardent leur valeur.
- **Mission boss par variantes** (`BossUnlockRatio = 0,7`, 7 sur 9) : retirée du chemin principal (le boss vient du niveau 5) ; à garder en défi facultatif.

---

## §12. Améliorations du zoo

| Catégorie | Contenu | Effet chiffré | Esthétique ? |
|---|---|---|---|
| A. Enclos | 9 niveaux par espèce (§4.1) | revenu × LEVEL_MULT ; capacité visible (4 à 84) ; attractivité ; avantages de course `HabitatPerks` | apparence par niveau à faire (audit E3 : 3 modèles pour 9 niveaux) |
| B. Services | Snacks, Toilettes et propreté, Souvenirs, Studio photo (3 niveaux chacun) | +2 à +8 % chacun, plafond +30 % | partiellement (bâtiments visibles) |
| C. Décorations | 41 objets existants (`ZooData.Decorations`), calendrier | +0,25 %/point d'attractivité, plafond +15 % ; allées, sols et entrée simple : 0 | oui pour la plupart |
| D. Spéciales | avantages d'habitat par espèce (`HabitatPerks`) | par exemple Buffle : niveau 1 fréquence ×1,5 en course, niveau 4 billets +50 %, niveau 9 variante rare +1 ; tous bornés (`LIMITS`) | non |
| D'. Coffre du zoo | 2 niveaux | plafond hors ligne 5 h puis 6 h | non |

Chaque bonus s'affiche sous la forme « actuel → suivant » (`Habitats.preview`), avec le **revenu réel** de la formule (et non plus `h.Revenus` fictif, audit B3). L'exemple « enclos de buffles : +3 % de rareté » correspond à `Habitats.RarityBonusByLevel` (+1 % à +9 %, plafond 15 % par groupe), qu'on garde.

---

## §13. Missions quotidiennes et hebdomadaires

Elles se renouvellent seules, à l'heure serveur UTC (`Missions.dayKey`). **Seules les quotidiennes se renouvellent** : correction de B6, aujourd'hui les permanentes repartent chaque heure. Les permanentes deviennent des succès à paliers, réclamables une seule fois. Le pool est filtré selon les îles ouvertes (correction de B7 : « tigre » impossible avant la Jungle). Les défis quotidiens (`MissionBoard.ChallengeDefs`) et les quotidiennes de `Missions.lua` sont **fusionnés** en un seul tableau de 3 quotidiennes.

> **LOT 7 IMPLÉMENTÉ** (`MissionCycle.lua`, détail dans `Jeu-2-Rodeo-IMPL-LOT7-MISSIONS.md`). Écarts assumés avec le tableau ci-dessous : « Encaisser N pièces au zoo » est remplacée par « Récolter N pièces en course » (cohérente avec D11 : cible ≈ 3 courses moyennes, soit 400 / 1 500 / 1 800 / 4 500 / 5 400) ; « Ouvrir une caisse » devient « Ramasser 6 caisses d'argent » ; les caisses à contenu (Rare, Épique, Légendaire) n'existent pas (lot 6 fusionné dans D11) : les bonus sont des **montants fixes de pièces** (150 / 400 / 1 000 × mult. d'île). Aucun hasard nulle part. Clés UTC : jour = `floor(t/86400)`, semaine = lundi 00:00 UTC.

| Quotidienne (3 par jour, une par famille) | Cible (× par île : Sav / Jun / Mon / Nei / Ant) | Récompense |
|---|---|---|
| Capturer N animaux | 6 / 8 / 10 / 12 / 14 | 100 × mult. de course |
| Terminer N explorations | 4 | 100 × mult. |
| Parcourir N m au total | 3 000 / 4 000 / 5 000 / 6 000 / 7 000 | 100 × mult. |
| Ouvrir une caisse de piste | 1 | 100 × mult. |
| Encaisser N pièces au zoo | 2 × revenu horaire du zoo | 100 × mult. |
| Capturer un(e) [espèce de l'île courante] | 1 | 100 × mult. |
| **Les 3 quotidiennes du jour** | | **caisse Rare** |

Durée : 20 à 30 min de jeu normal, environ 3 % du revenu quotidien d'un joueur d'1 h.

| Hebdomadaire (5 par semaine) | Cible | Récompense |
|---|---|---|
| Capturer N espèces différentes | 8 | 400 × mult. |
| Terminer N explorations | 25 | 400 × mult. |
| Distance cumulée | 30 000 m | 400 × mult. |
| Améliorer un habitat ou un service | 2 améliorations | 400 × mult. |
| Obtenir une variante Rare ou mieux | 1 | 400 × mult. |
| Terminer N quotidiennes | 12 | 400 × mult. |
| **4 sur 5** / **5 sur 5** | | caisse **Épique** / caisse **Légendaire** |

Total par jour : 300 × mult. (Savane 300, Antique 960) + caisse Rare. Par semaine : 2 000 × mult. + Épique + Légendaire. Cela représente environ 10 % du revenu hebdomadaire d'un joueur à 1 h/jour : de quoi motiver, sans déséquilibrer.

---

## §14. Connexion et événements

### 14.1 Calendrier de connexion (30 jours, il étend `ZooCalendar`)

Il y a un seul calendrier, pour ne pas multiplier les systèmes. Les 30 entrées actuelles (une décoration par jour) **gagnent une récompense gratuite garantie** :

| Jours | Récompense gratuite |
|---|---|
| jours ordinaires (20) | 100 × mult. de course + la décoration du jour quand elle est gratuite (1 jour sur 3, inchangé) |
| 3, 9, 15, 21, 27 | caisse Améliorée |
| 5, 10, 20, 25 | caisse Rare |
| 7 et 22 | boost de zoo (+25 %, 1 h) |
| 14 | caisse Épique |
| 30 | caisse Légendaire + décoration exclusive du cycle (thème du mois) |

> **LOT 7 IMPLÉMENTÉ.** Chaque jour ouvert donne une récompense gratuite en pièces, fixe et sans hasard (`ZooData.CalendarRewards`, × mult. d'île du serveur) : 100 les jours ordinaires, 200 (jours 3, 9, 15, 21, 27), 300 (5, 10, 20, 25), 250 (7, 22, boost de zoo remplacé par des pièces), 600 (14), 1 500 (30). Drapeau `calendar.rewarded` par jour et par cycle, écrit AVANT le crédit. La décoration exclusive du jour 30 n'est pas ajoutée (pas de contenu défini).

Les jours déjà ouverts restent réclamables jusqu'à la fin du cycle (règle actuelle, aucune perte). Les jours « en pièces » (−20 %) et « en Robux » restent des offres facultatives, affichées à côté de la récompense gratuite, jamais à sa place.

### 14.2 Événements temporaires
- Cinq événements par an : Halloween, Noël, Printemps, Été, Anniversaire. Chacun dure 14 jours.
- **Piste d'événement gratuite** de 10 paliers, débloqués par des objectifs (« capturer 40 animaux », « 20 explorations sur l'île du thème ») : décorations thématiques, skin de variante d'événement (cosmétique, statut « Événement » du Dex), boost. Pas de jeton d'événement (ce serait une monnaie de plus).
- **Bonus temporaire d'événement** : +25 % de pièces de course sur l'île du thème.
- **Rattrapage** : les décorations d'un événement reviennent l'année suivante, puis dans le calendrier du mois correspondant. Les skins d'événement reviennent à l'édition suivante. Un ancien joueur n'a jamais d'avantage de jeu.
- **Partie payante** (cahier de monétisation §9) : lots cosmétiques à contenu fixe, prix et date de fin affichés.

---

## §15. Robux et monétisation : prises de position

Principe : le jeu est entièrement jouable sans payer, tout contenu payant est connu avant l'achat, il n'y a **aucun tirage payant**, et rien ne bloque la progression.

| Produit (code) | Aujourd'hui | Position | Raison |
|---|---|---|---|
| **Revive** 45 R$, 3 par course | vendu, avantage de course | **[D4 validée, lot 8] CONSERVÉ à 45 R$, 3 par course maximum**, plus une **seconde chance en pièces** (1 par course, 1 000 à 20 000 selon l'île, comptée dans les 3). _Texte d'origine, remplacé par D4 :_ « retiré de la vente, remplacé par une seconde chance en pièces (100 à 400) » | cahier V2 §11 : « rien qui déséquilibre les courses » ; 3 revives payés contournent la difficulté. Une seconde chance en pièces garde le confort et devient un puits utile (D4) |
| Pièces 500 / 2 500 / 10 000 / 30 000 (29 / 99 / 299 / 699 R$) | vendues | **gardées** | contenu fixe ; le plafond d'habitat par île empêche d'acheter la progression ; 2 500 pièces = environ 50 min de Savane, 1,3 course d'Antique |
| CoinsStarter / CoinsExplorer | doublons exacts de Coins2500 / 10000 | **transformés** en Pack Débutant (2 500 pièces + tenue d'explorateur + décoration exclusive) et Pack Explorateur (10 000 + skin de monture + décoration) | cahier de monétisation §4 |
| **Pack Premier Rodéo** 349 R$ | 100 000 pièces + 7 jours de Mule (6,7 fois le meilleur taux) | **[lot 8 fait : 10 000 pièces + 7 jours de Mule ; la décoration exclusive reste à ajouter avec le lot décor, elle n'est ni promise ni livrée]** **10 000 pièces + 7 jours de Mule + décoration exclusive**, une fois par joueur, éligibilité vérifiée avant l'invite d'achat | 100 000 pièces = tous les habitats Savane + Jungle au plafond d'un coup (D6) |
| **Mission Mule** 799 R$ | missions sans délai, pièces ×2 | **recentrée** : +1 quotidienne par jour (4 au lieu de 3), 1 relance de quotidienne par jour, pièces des quotidiennes ×2. Plus de « renouvellement immédiat » | sans délai, les quotidiennes deviennent infinies et la ×2 n'a plus de borne (D6) |
| Double zoo 249 R$ | encaissement ×2 | **gardé** (×2 sur le revenu du zoo) | autorisé par le cahier de monétisation §5 ; le zoo plafonne à 30 % du revenu et le plafond d'habitat tient |
| VIP 399 R$ | +5 % de pièces de course + cosmétiques | gardé (+5 % affiché) | bonus annoncé, modéré |
| Double XP 199 R$ | XP ×2 | gardé : **points de saison ×2** | les points de saison ne donnent que des cosmétiques |
| Skins de monture, de boss, Teinte mythique, Pack zoo premium, Renommage | contenu fixe | gardés | cosmétique et confort |
| Pass saisonnier premium 499 R$ | inerte, hors vente | remis en vente une fois `SeasonPass` câblé, **sans pièces** dans la piste premium | cosmétique |
| MountSlot, DailyBonus, CustomPack | hors vente (inertes) | restent hors vente ; CustomPack devient le futur Pack de personnalisation (tenue, lasso, traînée) | — |
| **Les 4 passes sans effet (lot 8 : recommandation, rien n'est vendu)** | `Sale=false` | **MountSlot : retirer** (aucun système de monture multiple, et « +1 emplacement » toucherait la progression). **DailyBonus : retirer**, ou définir l'effet « +10 % sur la récompense du calendrier de connexion » (`Entitlements.DailyMult` existe, non câblé) lors du lot calendrier. **CustomPack : retirer** (le Pack de 3 skins couvre le besoin ; un futur pack cosmétique sera un produit développeur à contenu fixe). **SeasonPremium : garder hors vente** jusqu'à ce que la piste de saison cosmétique existe ; effet = piste premium 100 % cosmétique (aujourd'hui `SeasonPass.PREMIUM_COINS` donne des pièces : à supprimer). Un test garde les 4 hors vente. | un pass vendu doit livrer un effet connu |
| Capacité hors ligne en Robux (cahier de monétisation §5) | — | **non proposée** : le coffre du zoo s'achète en pièces | le plafond hors ligne est un réglage d'équilibre |
| Caisses | — | **jamais vendues** | règle absolue |

Valeur pour un payeur type (Double zoo + VIP) en Antique : (38 705 × 1,05 + 12 465 × 2) par heure de session, soit 65 570 au lieu de 51 170 (+28 %). C'est une accélération, mais le plafond d'habitat et les objectifs de course ne bougent pas.

---

## §16. Tableau de balancing global

| Île | Espèces | Explorations (Monte-Carlo) | Heures | Récompenses de niveaux | Course moy. (profil du chemin) | dont caisses | Zoo /h (arrivée niv 3) | Hors ligne au plafond | Habitats de l'île au plafond (coût) | Plus rare | Quotidiennes /j | Hebdo /sem |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| Savane | 10 | 28 | 1,4 | 2 900 | 154 | 11 | 193 | 385 | 5 280 (niv 3) | Lion, Guépard (Épique, 2 %) | 300 + Rare | 2 000 + Épique + Légendaire |
| Jungle | 10 | 54 | 2,7 | 4 060 | 487 | 70 | 1 374 | 2 748 | 24 750 (niv 5) | 4 Rares (2,6 %) | 420 + Rare | 2 800 + … |
| Montagne | 9 | 49 | 2,4 | 5 510 | 629 | 82 | 3 635 | 7 271 | 65 330 (niv 6) | Aigle (Épique, 4 %) | 570 + Rare | 3 800 + … |
| Neige | 10 | 57 | 2,8 | 7 250 | 1 582 | 276 | 7 183 | 14 366 | 161 700 (niv 7) | Ours polaire (Épique, 4 %) | 750 + Rare | 5 000 + … |
| Antique | 12 | 67 | 3,3 | 9 280 | 1 935 | 320 | 12 465 | 24 929 | 650 240 (niv 8) | Hydre, Dragon chinois (Légendaire, 0,5 %) | 960 + Rare | 6 400 + … |
| **Total** | **51** | **253** | **12,7** | **29 000** | | | | | | | | |

**Cohérence vérifiée par le script.**
- Les pièces de course gagnées sur le chemin principal (302 856) et les récompenses de niveaux (29 000) couvrent les objectifs de zoo obligatoires (15 404, soit 4,6 %).
- Elles couvrent aussi les habitats de la Savane et de la Jungle au plafond.
- Les plafonds de la Neige et de l'Antique (161 700 et 650 240) sont des objectifs longs, voulus comme puits d'après-jeu : ils demandent de rejouer, en environ 43 h pour tout porter au niveau 9.

---

## §17. Les 6 simulations (`--section sims`)

### 17.1 Débutant (Savane)
- Après 3 courses (9 min) : 377 pièces, 3 espèces capturées, 6 rencontrées.
- Après 10 courses (30 min) : 2 465 pièces, 8 espèces capturées, 8 rencontrées.
- Premier achat (Buffle → niveau 2, 80 pièces) possible dès la 1re course. Snacks niveau 1 (500 pièces) : environ 3,3 courses.
- Niveau 1 validé à la 4e course (12 min). Savane terminée en 28 courses en moyenne (1 h 23).

### 17.2 Intermédiaire (Jungle, zoo développé)
- Course moyenne : 487 pièces (1 610 m). 1 h de courses : 9 742 pièces. Zoo : 16 habitats, 1 374 pièces/h. Part passive : 12 %.
- Prochains achats : habitat Commun Jungle → 4 (420 pièces, 0,9 course), Rare → 3 (600, 1,2 course), Souvenirs niveau 1 (900, 1,8 course), Snacks niveau 2 (1 500, 3,1 courses).
- Progression : Jungle en 54 courses (2 h 41), dont 83 min pour le niveau 5.

### 17.3 Avancé (Antique)
- Course moyenne : 1 935 pièces. 1 h de courses : 38 705 pièces. Zoo : 46 habitats, 12 465 pièces/h. Part passive : 24 %.
- Anciennes îles : une course de Savane rapporte 776 pièces (40 % de l'Antique), une course de Jungle 982 (51 %). On y retourne pour les variantes Mythiques et Précieuses (bonus d'habitat jusqu'à +50 %), les quotidiennes et les boss rejouables.
- Collection : Hydre à 0,5 % des rencontres ; une Mythique précise à 0,9 % par capture ; 51 espèces × 9 variantes. Tous les habitats au niveau 9 : 2 182 180 pièces, environ 43 h d'après-jeu.
- Derniers niveaux : Antique 4 et 5 en 14 + 21 courses (environ 1 h 45).

### 17.4 Absent plusieurs heures (zoo de la Jungle, 1 374 pièces/h)

| Absence | Généré hors ligne (50 %) | Récupéré | Plafond atteint |
|---|---|---|---|
| 30 min | 343 | 343 | non |
| 2 h | 1 374 | 1 374 | non |
| 4 h | 2 748 | 2 748 | **oui (à 4 h)** |
| 12 h | 8 243 | 2 748 | oui |
| 48 h | 32 971 | 2 748 | oui |

### 17.5 Zoo seulement (arrêt des courses après le niveau 2 de la Savane, 3 connexions par jour)

| Jour | Zoo /h | Pièces en banque | Niveau max d'habitat | Niveaux validés |
|---|---|---|---|---|
| 1 | 360 | 408 | 3 | 2 / 25 |
| 7 | 410 | 6 376 | 3 | 2 / 25 |
| 14 | 410 | 23 613 | 3 | 2 / 25 |

Le joueur ne progresse pas : plafond d'habitat à 3, aucune nouvelle espèce, aucun niveau. Les pièces s'accumulent sans rien acheter d'important.

### 17.6 Courses seulement (aucun achat de zoo hors objectifs)
- Les 25 niveaux se terminent en 253 explorations (environ 13 h).
- 302 856 pièces de course + 29 000 de récompenses. Dépenses de zoo obligatoires : 15 404 (4,6 %).
- **La progression ne demande pas de développer le zoo.** Les objectifs de zoo coûtent chacun moins de 2 courses de l'île.

---

## §18. Règles d'équilibrage : vérification

| Règle | Comment elle est tenue |
|---|---|
| Pas de progression artificiellement lente | aucun niveau payant ; 90e centile ≤ 2 fois la moyenne, sauf Savane 4 et Jungle 5 (signalés) |
| Pièces pas trop faciles | 1re amélioration en 1 course, puis coûts croissants ; plafond de niveau par île |
| Améliorations pas excessivement chères | amélioration courante entre 0,5 et 3 courses de l'île |
| Communs jamais inutiles | montures de base, objectifs CAPT, habitats les moins chers, missions « capturer un(e) [commun] » |
| Espèces rares jamais obligatoires | Épiques et Légendaires facultatives (sauf la Jungle, qui n'a pas d'Épique) |
| Zoo sans revenu illimité | formule bornée, plafonds, hors ligne 50 % sur 4 h, au plus 30 % du revenu en session |
| Courses jamais inutiles | seule source d'espèces, de variantes et de progression ; 70 à 95 % des pièces |
| Caisses pas trop puissantes | 7 à 17 % du revenu ; la Légendaire vaut environ 2,5 courses |
| Pas de monnaie superflue | pièces seulement (gemmes supprimées, XP → points de saison non dépensables) |
| Pas de système qui complique | défis et quotidiennes fusionnés ; calendrier unique ; visiteurs en affichage |

---

## §19. Règles techniques (pour l'implémentation APRÈS validation)

- **Tout se calcule côté serveur** : gains de course (`endRun`, `finishCapture`, ramassage), ouverture des caisses (tirage serveur, graine par course comme `Variants.roll`), revenu et hors ligne du zoo, missions. Le client n'envoie que des identifiants.
- **Une seule écriture par monnaie** : un seul module crédite les pièces (`Economy.addCoins` via `Progress`). On supprime le repli sur l'ancien zoo (`Progress.zooOf` → `st.Zoo`, B9), qui crée des pièces en parallèle.
- **Pas de double récompense** : caisse = identifiant unique de course et d'emplacement ; récompense de niveau = drapeau `LevelClaimed[île][niveau]` ; quotidiennes et hebdomadaires = clé jour ou semaine ; hors ligne = `lastTick` avancé avant le crédit.
- **Abus de reconnexion** : le gain hors ligne est calculé à partir de `lastTick` sauvegardé. Une reconnexion immédiate rapporte 0, une horloge qui recule recale sans rien créer (comportement actuel de `Visitors.advance`, conservé).
- **Interfaces** : elles affichent les valeurs envoyées par le serveur (revenu réel, plafond, probabilités des caisses), jamais une valeur recalculée par le client.

## §20. Livrables

Ce document, le script `jeu-2-rodeo/tools/economy_sim.py` (source unique des chiffres), et la section MIGRATION ci-dessous.

---

## MIGRATION

### M1. Règle par règle : fichiers, fonctions, effet sur les sauvegardes

| # | Règle | Fichiers / fonctions | Effet sur les joueurs existants |
|---|---|---|---|
| 1 | Îles Savane, Jungle, Montagne (Glacier), Neige (Polar), Antique (Olympus + GreatWall) | `GameConfig.Zones`, `IslandOverrides`, `ZoneColors` ; `Catalog.Islands` + fiches des 31 espèces ; `ProgressionTables.Order`/`Islands` ; `Dex.IslandOrder` ; `Hub.Zones` ; `BossDefs.Islands` (Hydre, Minotaure, Kirin à créer) ; `BossRoster` ; `Access.isOpen` ; `Spawner` (pools par île, avec la règle multi-régions de l'Antique) | `UnlockedIslands` est converti par rang : Desert → Glacier, PurpleCanyon → Polar, Snow → Antique. Trophées et captures des îles en sommeil conservés |
| 2 | Compteurs par île (EXPL, COINS, DISTRUNS, SWAPRUNS) | `Progress.levelStats`, `Progress.onRunEnd`, `addExploration`, `addCapture` ; `Profile` (nouveau bloc `IslandStats`) ; `SaveMerge` (maximum par champ) ; `ProgressionTables` (supprimer `CapRunTargetsToLatentState`) | île courante : le compteur part des valeurs globales actuelles (personne ne recule) ; îles suivantes : à 0 |
| 3 | « Découvrir » = rencontrer | serveur : marquer `Seen` quand un animal passe à moins de 40 m (`liveSpecs`) ; `Profile.Seen` ; `levelStats.SpeciesDiscovered` | `Seen` démarre avec `Discovered` (aucune perte) |
| 4 | Tables des 25 niveaux, mini-boss facultatifs | `ProgressionTables` (5 fonctions d'île), `Objectives` (types HAB, SEEN) ; `BossRoster.next` (le boss final n'exige plus les mini-boss) ; `Progress.levelReward` (récompenses §3) | un niveau déjà validé le reste (drapeau `LevelClaimed` initialisé selon le statut actuel) |
| 5 | Revenu du zoo par formule ; visiteurs en affichage | `Habitats.BaseIncome`, `LevelMultiplier`, `income`, `incomeWithPerks` ; `Visitors.advance` (crédit = formule, plus de budget) ; `ZooData.Islands` (Income/Cost) ; `Habitats.upgradeCost`, `BaseUpgrade`, `UpgradeFactor` ; `Habitats.canUpgrade` (plafond par île) | **niveaux d'habitat conservés**, y compris au-dessus du nouveau plafond (gardés, sans nouvelle montée). Le revenu baisse pour les zoos gonflés par l'ancienne simulation : message « rééquilibrage du zoo » |
| 6 | Hors ligne 50 %, 4 h, coffre 5 h / 6 h, notification | `Visitors.MAX_OFFLINE_MINUTES`, `advance` ; `ZooService.attach` (résumé envoyé au client) ; `ZooUIModel`/`ZooUI` (message de retour) ; supprimer `Habitats.MAX_STORED_MINUTES` | la caisse déjà accumulée est conservée |
| 7 | Services et décor en % plafonné | `ZooData.Shops`, `Decorations` ; `Layout.summary` ; nouvelle fonction `Habitats.zooMultiplier` | boutiques et décorations posées conservées, leur effet est recalculé |
| 8 | Habitat de départ = Buffle seul | `Hub.StarterSpecies`, `ZooService.attach` | les habitats déjà ouverts restent (aucun retrait) |
| 9 | Gains de course (distance, ramassage, capture par rareté, mult. d'île) | `Economy.CONFIG`, `runReward` ; `Rules.captureReward` ; `AnimalConfig.Reward` → `Catalog` par rareté ; serveur (ramassage `CoinFrac × mult`) ; `GameConfig.Variants.RewardMult` | aucun (gains futurs seulement) |
| 10 | Variantes : gains, paliers, bonus d'habitat | `GameConfig.Variants.RarityGain`, `RewardMult`, `OwnedBoost` ; noms des paliers (client) ; `Habitats.income` (bonus variantes) | variantes possédées conservées ; `Profile.MAX_VARIANTS` 128 → 512 (B11) |
| 11 | Caisses | nouveau module pur `Crates.lua` (tables, probabilités, tirage) ; `Segments`/`Spawner` (pose de la caisse Classique) ; `endRun` (paliers) ; `Profile.Boosts` ; client (ouverture + probabilités) | aucun |
| 12 | Missions de course à 3 emplacements | `RunMissions` (pool, emplacements, seuils par île) ; `Progress.onRunEnd` ; `Profile.RunMissions` (devient les 3 emplacements) | l'ancien compteur est conservé pour les statistiques |
| 13 | Quotidiennes et hebdomadaires ; succès | `Missions.CONFIG.Defs`, `pickDaily` (filtre d'île) ; `MissionBoard` (fusion avec `ChallengeDefs`, `renewClaimed` limité aux quotidiennes, hebdomadaires) | les permanentes déjà réclamées sont marquées « succès obtenu » |
| 14 | **[lot 8 fait]** Gemmes supprimées ; XP → points de saison | `Economy` (supprimer `addGems`, `Prices`, `spend`, `canAfford`) ; `Profile.Gems` ; `Missions` (récompenses `gems`) ; `SeasonPass` (lit les points de saison) ; client (libellé) | **conversion unique : 1 gemme = 100 pièces** (drapeau `GemsConverted`) ; XP conservée = points de saison de la saison 1 |
| 15 | Calendrier enrichi | `ZooData.Calendar` (champ `Reward`), `ZooCalendar.claim` | cycle en cours conservé ; jours déjà réclamés non payés de nouveau |
| 16 | Monétisation **[lot 8 fait, voir `Jeu-2-Rodeo-IMPL-LOT8-MONETISATION.md` ; D4 : Revive Robux conservé]** | `ShopCatalog` (Revive `Sale=false`, FirstRodeoPack 10 000, packs Débutant / Explorateur) ; `Revive.LIMIT_PER_RUN = 1` + coût en pièces ; `MissionBoard` (Mule) ; `Entitlements` | crédits de revive conservés (1 par course) ; Mule possédée conservée sous ses nouveaux effets ; achats passés jamais repris |
| 17 | Boss : rejeux 3 par jour, 200 × mult. | `LionBoss.MAX_REPLAYS_PER_DAY`, `CONFIG.Reward`, `BossDefs` (formule des pièces) | trophées conservés |
| 18 | Nettoyage | supprimer le repli `Progress.zooOf` → `Zoo.lua` (B9), `Levels.lua` sauf `penSlots`, `Economy.Prices`, `ZoneUnlocked`/`ZonesReached` | aucun |

### M2. Lots indépendants (ordre conseillé)

| Ordre | Lot | Thème | Contenu (règles M1) | Dépend de | Modèle |
|---|---|---|---|---|---|
| 1 | **Zoo : formule et hors ligne** | zoo | 5, 6, 7, 8 + tests de monotonie (« niveau + 1 ⇒ revenu plus grand ») et de plafond | — | **Opus** (formule + migration des zoos gonflés), puis Sonnet pour l'interface |
| 2 | **Progression : compteurs par île, Seen** | progression | 2, 3 | — | Sonnet |
| 3 | **Îles : mapping et sommeil** | progression | 1 (données, pools, boss Antique, conversion `UnlockedIslands`) | lot 2 | Opus (décision appliquée, données nombreuses), puis Sonnet |
| 4 (FAIT) | **Tables des 25 niveaux et récompenses** | progression | 4, 17 | lots 2 et 3 | Sonnet |
| 5 | **Gains de course et variantes** | progression | 9, 10 | — | Sonnet |
| 6 | **Caisses et boosts** | caisses | 11 | lot 5 (mult. d'île) | Sonnet |
| 7 | **Missions** (course, quotidiennes, hebdomadaires, succès, calendrier) | missions | 12, 13, 15 | lot 6 (caisses en récompense ; sinon pièces seules en attendant) | Sonnet ; Haiku pour les tables de données |
| 8 | **Monétisation et monnaie unique** [FAIT, branche `claude/jeu2-lot8`] | monétisation | 14, 16, 18 | lot 7 (Mule) | Haiku (ShopCatalog, Revive), Sonnet (gemmes, saison) |

Les lots 1, 2 et 5 peuvent partir en parallèle. Après chaque lot : tests Lune (`tests/*.luau`), puis QA et revue de sécurité (économie, Remotes, DataStore), selon `CLAUDE.md`. À mesurer en Studio après le lot 5 : durée réelle d'une exploration, distance moyenne, pièces ramassées. On recopie ces mesures dans `PROFILES` du script, puis on relance pour recalibrer les multiplicateurs.

---

## DÉCISIONS À VALIDER PAR L'UTILISATEUR (10)

1. **D1 Îles** : Montagne = Montagnes glacées (Glacier), Neige = Terrains polaires (Polar), Antique = Olympe + Grande Muraille ; Désert, Canyon violet et Montagnes enneigées en sommeil (rien n'est retiré aux joueurs). *Recommandé : oui.*
2. **D2 Zoo** : le revenu est donné par une formule serveur (rareté × niveau × île × variantes × services) ; les visiteurs ne servent plus qu'à l'affichage. *Recommandé : oui (corrige B3 et B4).*
3. **D3 Plafond d'habitat** selon l'île atteinte (3, 5, 6, 7, 8, puis 9). *Recommandé : oui (empêche d'acheter la progression).*
4. **D4 Revive** : retrait de la vente du revive à 49 R$, remplacé par une seconde chance en pièces (1 par course, 100 à 400) ; les crédits achetés restent utilisables. *Recommandé : oui.*
5. **D5 Monnaies** : gemmes supprimées (1 gemme = 100 pièces) et XP devenue « points de saison » cosmétiques. *Recommandé : oui.*
6. **D6 Packs** : Pack Premier Rodéo ramené de 100 000 à 10 000 pièces ; Mule recentrée (+1 quotidienne, relance, ×2 sur les quotidiennes). *Recommandé : oui.*
7. **D7 Découvrir** : « découvrir » signifie « rencontrer » (nouvelle liste), distinct de « capturer ». *Recommandé : oui (aujourd'hui les deux comptent la même chose).*
8. **D8 Tables** : Savane V2 et Jungle V6 conservées, sauf 3 points (« 10 espèces » au lieu de 12 en Savane ; 8 espèces au lieu de 10 dans une même course en Jungle ; Épiques et Légendaires jamais obligatoires) ; mini-boss des niveaux 3 et 4 facultatifs ; objectifs de zoo légers (moins de 2 courses chacun). *Recommandé : oui.*
9. **D9 Départ** : un seul habitat au départ (Buffle, la monture de départ) au lieu de 4. *Recommandé : oui (nouveaux joueurs seulement).*
10. **D10 Hors ligne** : 50 % du rythme en ligne, plafond de 4 h, porté à 5 h puis 6 h par le coffre du zoo en pièces (jamais en Robux). *Recommandé : oui.*

---

## DÉCISIONS VALIDÉES PAR L'UTILISATEUR (2026-12-11) — elles PRIMENT sur les recommandations ci-dessus
1. **D1 Îles** : l'utilisateur laisse le choix ; mapping retenu : Savane, Jungle, Montagne = Glacier, Neige = Polar, Antique = Olympe + Grande Muraille. Désert, Canyon violet, Montagnes enneigées en sommeil.
2. **D2 Revenu du zoo** : PLUS LE JOUEUR A D'ANIMAUX, PLUS LE ZOO RAPPORTE (somme sur les animaux installés ; chaque animal compte). Le revenu vient des VISITES : formule serveur déterministe qui modélise les visites (nombre d'animaux, rareté, niveau d'habitat, île, variantes, services), versée dans la caisse du zoo pendant que le joueur est connecté.
3. **D3 Plafond d'habitat** : PAS de plafond par île. Les habitats suivent les captures de référence : 9 niveaux (Lv 1 à Lv 9), le niveau 9 reste atteignable. Les coûts doivent rester élevés (les pièces deviennent faciles à obtenir avec le temps : les coûts élevés sont le frein, pas un plafond de niveau).
4. **D4 Revive** : REVIVE EN ROBUX CONSERVÉ à **45 R$** (3 par course maximum) ; EN PLUS, une seconde chance en PIÈCES, UNE seule par course, à un coût très ÉLEVÉ (« c'est beaucoup de pièces pour une seule revive » ; les pièces deviennent faciles à obtenir) : proposition 1 000 / 3 000 / 8 000 / 20 000 / 50 000 pièces selon l'île (Savane, Jungle, Montagne, Neige, Antique), à recalibrer avec la simulation ; la seconde chance en pièces compte dans la limite de 3 revives par course.
5. **D5 Monnaies** : adopté (gemmes converties à 1 gemme = 100 pièces, XP devenue points de saison cosmétiques) — non contesté.
6. **D6 Packs** : adopté (Pack Premier Rodéo à 10 000 pièces ; Mule recentrée) — non contesté.
7. **D7 Découvrir ≠ capturer** : adopté. **D8 Tables** : adopté. **D9 Un habitat au départ (Buffle), nouveaux joueurs seulement** : adopté.
8. **D10 HORS LIGNE : AUCUN GAIN.** Le zoo ne rapporte RIEN hors connexion. Seules les visites (joueur connecté) rapportent, plus les caisses gagnées en course et les aptitudes des animaux. Plus de plafond de 4 h, plus de coffre du zoo à pièces pour l'étendre, plus de notification de retour avec gains ; `lastTick` est simplement remis à l'heure de connexion. (Ceci remplace la section §8 et le plafond de 4 h du cahier de progression du 2026-12-05.)
9. **D11 GAINS DE COURSE = CAISSES D'ARGENT** (correction de l'utilisateur, 2026-12-11 ; REMPLACE les §5 « 0,08 pièce par mètre » et « captures payées », et fusionne le LOT 6). En course, l'argent vient UNIQUEMENT de **caisses d'argent** placées sur le parcours : quand l'animal monté et le joueur « rentrent dedans », cela NE STOPPE PAS la course ; une animation fait tomber des pièces, et le joueur gagne des pièces, c'est tout. **Les captures ne rapportent pas forcément d'argent** (0 pièce de base ; elles servent aux espèces, à la collection et à la progression). **Plus on avance dans le jeu (île), plus le multiplicateur d'argent est grand ; et plus on fait de mètres dans une course, plus une caisse rapporte** (la valeur d'une caisse croît avec la distance parcourue dans la course, bornée). Plus de pièces au sol type « runner » : elles sont remplacées par les caisses. Le revenu moyen par course de chaque profil et de chaque île reste celui du §5.2 (les caisses redistribuent le même total, elles ne changent pas l'économie globale) ; le garde-fou par course reste.
9. **D12 HORS LIGNE : PLAFOND RÉTABLI (2026-12-11, remplace D10).** Raison donnée par l'utilisateur : inciter les joueurs à revenir et à se reconnecter. Retour au dispositif du §8 initial, laissé au jugement de l'agent : le zoo produit hors ligne à **50 % du rythme en ligne**, plafonné à **4 h** (5 h puis 6 h avec les 2 niveaux du coffre du zoo, payés en pièces, jamais en Robux), versé dans la caisse du zoo (`state.cash`) jamais directement dans le solde, notification de retour (« Absent 6 h 12. Ton zoo a généré … Plafond de 4 h atteint : … récupérées ») + bouton ENCAISSER, `lastTick` avancé avant le crédit (anti-rejeu, reconnexion immédiate = 0, horloge qui recule = recalage). `Habitats.MAX_STORED_MINUTES` supprimé. Le revenu en ligne reste issu des visites (D2). Le §8 et les chiffres hors ligne du doc (§4.2, 8, 12) redeviennent valides.
10. **LOT 4 (choix d'implémentation, 2026-12-11).** (a) Récompense de niveau versée automatiquement par le serveur dès que les objectifs sont remplis (pas de bouton) ; niveaux dans l'ordre ; drapeau `LevelClaimed` posé avant le crédit. (b) La caisse de niveau (Améliorée / Rare / Légendaire) est comptée dans `LevelCrates` en attendant le module de caisses (lot 6) ; aucun contenu aléatoire ni payant. (c) Boss final : première victoire = récompense du niveau 5 (le bonus de boss passe à 0) ; défis facultatifs des niveaux 3 et 4 : première victoire 300 / 500 × mult., rejeu 100 × mult. ; rejeu du boss final 200 × mult. ; 3 rejeux payés par jour ; le boss final ne dépend plus des défis. (d) Migration : un niveau validé sous l'ancienne règle reste validé sans rien verser ; un joueur dont le niveau 5 n'était rempli qu'aux anciens quotas doit atteindre les nouveaux avant le boss final.
11. **RÈGLE DES ZONES DU BATEAU (2026-12-12, décision déléguée par l'utilisateur ; principe : « les zones se débloquent une fois les objectifs finis »).** Une zone du hub (Jungle, Glacier, Polar, Antique) ne s'ouvre que si l'île de course correspondante a ses **5 niveaux validés** (drapeaux `LevelClaimed`, migration comprise ; `LevelRewards.islandDone`), **en plus** du coût en pièces et des améliorations de zoo déjà exigés (400/2, 1 200/5, 1 900/7, 2 400/8) et de l'ordre des zones. La Savane reste ouverte d'office. Ordre des refus : zone précédente fermée, puis « objectifs de l'île non terminés : <île> » (`objectives_missing`), puis pièces, puis améliorations. Les zones **Toundra arctique (Arctic) et Zone aquatique (Aquatic)** n'ont ni espèce ni île : elles sont non achetables, statut « bientôt » (`coming_soon`), sans prix affiché. Compatibilité : une zone déjà ouverte le reste (la liste `HubZones` n'est jamais réduite), le rang de bateau déjà obtenu (jusqu'à 7) est conservé. Serveur seul juge (`Progress.unlockZone`) ; l'interface affiche la raison envoyée par le serveur. Tests : `tests/hub.luau`, scénario 6e de `tests/runtime.luau`.
12. **Écarts fermés (2026-12-12).** (a) Pièces de boss gelées : champ borné `BossPending` du profil (delta dans `SaveMerge`, écrit dans la même écriture que le crédit de `Coins`), versé à la reprise du verrou ou à la prochaine connexion, jamais deux fois (`tests/bosspending.luau`). (b) Liste « Niveaux validés » : champ `LevelMigrated` (union) distingue les niveaux marqués par la migration (affichés « validé (ancienne sauvegarde) », ni pièces ni caisse promises) des niveaux payés (`tests/migratedlevels.luau`). (c) Zoo sous le verrou : l'écriture du zoo reste permise pendant un gel (les achats ne sont pas perdus) mais ne peut plus recréer d'argent (`ZooSave.merge`, `frozen` : caisse = minimum, `lastTick` = maximum ; `tests/zoofrozen.luau`).
