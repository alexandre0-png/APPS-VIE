# Sons de glisse

Identifiants et volumes de base : `src/ReplicatedStorage/Config/Sounds.luau` (source unique, champ `vol` à régler à l'oreille dans Studio). Rôles et courbes : `GlisseConfig.audio` (`roles`, vitesses de vent, lissage, cadence des pas). Lecture : `GlisseAudio` (client), SoundGroup `Effects` (volume « Effets » du menu). Un son d'id 0 ou absent est ignoré sans avertissement ; un son pas encore approuvé par la modération Roblox reste muet.

| Rôle | Clé Config/Sounds | Usage |
|---|---|---|
| windLow | `vent_leger_loop` | vent aux vitesses moyennes (fondu selon la vitesse) |
| windHigh | `vent_fort_loop` | vent à haute vitesse, relaie le vent léger (fondu croisé, renforcé en l'air) |
| glide | `glisse_loop` | glisse au sol, atténuée pendant carre / dérapage |
| carve | `carre_loop` | carving (selon la prise de carre et la vitesse) |
| skid | `derapage_loop` | dérapage et chasse-neige |
| takeoff | `decollage` | décollage |
| land | `reception` | réception (volume selon l'impact) |
| crash | `chute` | chute |
| gateStart | `depart_go` | porte de départ du chrono local |
| gateSplit | `checkpoint` | porte intermédiaire |
| gateFinish | `arrivee` | porte d'arrivée |
| comboBanked | `piece` | combo validé (encaissé) |
| comboLost | `ui_erreur` | combo perdu à la chute |
| step1..3 | `pas_neige_1`, `pas_neige_2`, `pas_neige_3` | pas dans la neige à pied (cadence selon la vitesse de marche) |

Non joués par Glisse : `compte_3`, `compte_2`, `compte_1` (compte à rebours de course : le moment exact du départ est connu de Compétitions / Interface, pas de Glisse).
