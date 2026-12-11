---
type: implementation
jeu: jeu-2-rodeo
lot: 3 (îles : mapping et sommeil)
date: 2026-12-11
statut: code + tests Lune livrés, tools/run_tests.sh entièrement vert (64 fichiers), aucun commit
---

# IMPL lot 3 : îles (mapping D1 et mise en sommeil)

## Mapping appliqué (décision D1 validée)

| Rang | Île (cahier) | Id de progression | Zones de course (régions du Dex) | Espèces | Boss final (niveau 5) |
|---|---|---|---|---|---|
| 1 | Savane | Savanna | Savanna | 10 | Lion ancestral |
| 2 | Jungle | Jungle | Jungle | 10 | Anaconda ancestrale |
| 3 | Montagne | Glacier (« Montagnes glacées ») | Glacier | 9 | Aigle ancestral |
| 4 | Neige | Polar (« Terrains polaires ») | Polar | 10 | Ours polaire ancestral |
| 5 | Antique | Antique | Olympus + GreatWall (deux décors de piste) | 12 | **Hydre ancestrale (créée, boss final du jeu)** |

- **Source unique** : nouveau module pur `Islands.lua` (ordre, zones par île, noms, sommeil, conversion par rang). `GameConfig.Islands`, `GameConfig.Zones` (déduite), `Catalog.Islands`, `ProgressionTables.Order`, `BossDefs.IslandOrder` en dérivent.
- **Île ≠ zone** : une espèce garde sa région du Dex (une espèce = une île) ; `Islands.ofZone` donne l'île de progression (Olympus, GreatWall → Antique). Ce choix laisse `Economy.lua` intact (ses multiplicateurs Glacier/Polar/Olympus/GreatWall étaient déjà prévus).
- **Sommeil** : Desert, PurpleCanyon, Snow sortent de `GameConfig.Zones`, des tables et de la chaîne (leurs boss n'ouvrent plus rien). Rien n'est supprimé : Catalog, AnimalConfig, Variants, ZooData, habitats, obstacles, biomes, éclairage, boss (Oryx, Puma, Panthère des neiges : trophées et rejeux conservés). Les espèces capturées restent montables et équipables (sélecteur de skins : zones actives puis régions en sommeil).

## Règle de conversion des sauvegardes (Profile.sanitize, idempotente)

Ancien ordre Savanna, Jungle, Desert, PurpleCanyon, Snow → nouveau ordre, **par rang** : Desert → Glacier, PurpleCanyon → Polar, Snow → Antique.
1. `UnlockedIslands` et `HubZones` : l'ancien id reste (les listes ne rétrécissent jamais, `validateTransition` et `SaveMerge` intacts) et l'id de même rang est ajouté. Aucune île au-delà du rang déjà atteint.
2. `IslandStats` : l'entrée ancienne reste (archives) ; l'île de même rang reçoit le **maximum par champ** des deux (jamais d'addition).
3. Position sur le chemin : avoir vaincu le boss final de l'ancienne île de même rang (Oryx → Glacier, Puma → Polar, Panthère des neiges → Antique) vaut « île terminée » (`Islands.legacyCleared`, lu par `Progress.islandCleared`). **Aucun trophée, animal ou pièce n'est donné** ; les boss de l'île convertie restent proposés en première victoire.
4. `Access.isOpen` applique aussi la conversion sur une donnée brute ; une île en sommeil n'est jamais ouverte en course.
5. Limite assumée : les objectifs d'espèces (rencontrer/capturer) sont par espèce ; ceux d'une île en cours ne se transfèrent pas (espèces différentes) ; les espèces du sommeil restent en collection.

Profils types testés (`tests/raceislands.luau` §8, `tests/runtime.luau` scénario 9) : nouveau joueur ; Savane finie / Jungle en cours ; Anaconda vaincu (Desert entamé) → Glacier courant avec ses compteurs ; ancien joueur avancé (3 anciennes îles, Oryx et Puma vaincus) → Polar et Glacier terminés par rang, Antique ouverte, aucun nouveau trophée ; profil déjà partiellement converti (maximum, pas de somme) ; fusion stocké ancien + session convertie.

## Contenu ajouté

- **31 espèces originelles** (git blame Dex : `84cb55b` Glacier/Polar, `7d3edd4` Lièvre, `aae2b6d` Olympe/Grande Muraille) dans Catalog (stats, capacités), AnimalConfig (rendu local), Variants (entrée de base). Raretés = §10.2 (Aigle Épique ; `ZooData` Eagle Rare → Epic, seul changement de classe). Pas de Guépard fantôme, Anaconda géant, Yéti (reste créature spéciale), pas d'Alligator. Sans modèle approuvé : repli procédural `ModelFactory` (testé pour 48 espèces, sans erreur).
- **Zones** : `GameConfig` ZoneColors / ZoneMaterials (Glacier, Snow, Limestone, Cobblestone) / ZoneNames (+ « Antique ») / IslandOverrides / Obstacles (éboulis + sérac ; banc de neige + banquise ; colonne tombée + statue ; marche de pierre + tour laquée). `Scenery` : biomes Glacier, Polar (reprend le style Neige), Olympus (colonnes, portiques, oliviers), GreatWall (gradins de pierre, portes, bambous). `LightingProfiles` : 4 profils.
- **Tables** : Glacier, Polar, Antique reprennent PAR RANG les quotas validés des anciennes îles 3, 4, 5 (cohérent avec la conversion des compteurs) et les noms de niveau du §3 ; les quotas V2 du §3 sont l'objet du lot 4.
- **Boss** : Antique = Minotaure alpha (niv. 3), Kirin ancestral (niv. 4), Hydre ancestrale (niv. 5, n'ouvre rien). Glacier et Polar : boss déjà écrits. Chaîne Lion → Jungle → Glacier → Polar → Antique.
- **Hub** (bateau) : zones 3-5 renommées par rang (coûts, améliorations, nombre d'enclos inchangés). **Levels** : identités et ordre de déblocage des 3 îles. **Dex/ZooData** : un seul ordre (zones actives, sommeil, futures), multiplicateurs ZooData inchangés.

## Fichiers

Nouveau : `src/ReplicatedStorage/WildRush/Islands.lua`.
Modifiés : `GameConfig`, `Catalog`, `AnimalConfig`, `Variants`, `Dex`, `ZooData` (ordre + classe de l'Aigle), `ProgressionTables`, `BossDefs`, `LionBoss` (enregistrement de tous les boss), `Access`, `Profile` (conversion), `IslandProgress` (île d'une espèce), `Hub`, `Levels`, `TestUnlock`, `Scenery`, `LightingProfiles`, `Services/Progress.lua` (île terminée par rang, total d'espèces par île, boss d'une île convertie), `WildRushClient.client.lua` (2 éditions ciblées : sélecteur de skins, annonce de déblocage). `WildRushServer.server.lua` : aucune modification nécessaire. Non touchés : Economy, ZooService, Habitats, missions, caisses.

Tests (attendus modifiés, justifiés en commentaire dans chaque fichier) : `raceislands` (réécrit : 5 îles, sommeil, conversion), `runtime` (scénario 9), `capacity`, `catalog`, `courses` (31 → 62 espèces, raretés réelles = §10.2), `dex`, `environment`, `habitatperks` (l'Aigle a désormais une capacité de course : action Jump ; repli par groupe vérifié sur le Ptéranodon), `hub`, `idcoherence`, `islandprogress`, `lionboss` (30 boss), `questmodel`, `run`, `testunlock`, `variants`.

Résultat : `tools/run_tests.sh` vert (64 fichiers) ; `stylua --check src` OK ; `rojo build` OK ; selene : limite connue (std Roblox indisponible, erreurs d'analyse des types Luau préexistantes).

## Non testable hors Studio

1. Rendu des 4 nouveaux biomes et obstacles (lisibilité des colonnes, gradins de la Muraille, contraste du sol Polar), matériaux Glacier / Limestone / Cobblestone.
2. Réglage visuel des 4 éclairages et transitions Olympe ↔ Grande Muraille.
3. Aspect du repli procédural (forme Tigre teintée) pour les 31 espèces et les boss Antique (buffle agrandi) ; modèles à produire.
4. Difficulté réelle des boss Antique et Glacier/Polar (paliers recalculés : Glacier tier 3 au lieu de 6).
5. Messages de la carte et des annonces de zone (« ANTIQUE : OLYMPE ») sur mobile.
