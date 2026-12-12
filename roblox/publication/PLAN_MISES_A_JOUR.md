# Chipe-Œufs : feuille de route des mises à jour post-lancement

Mis à jour le 2026-12-11. **Le jeu n'est pas publié** : ce plan commence à la date de publication (« S0 »), pas avant. Les durées sont des estimations de charge, pas des promesses. Chaque semaine suit la même règle : `check.py` vert, place régénérée, test Studio ciblé à 2 joueurs, `Config.BUILD` +1, publication, surveillance 48 h (voir `CHECKLIST_PUBLICATION.md` §C). **Règle de monétisation** : aucune nouveauté ne vend de hasard ni de force de combat (`audit/D_DECISIONS_UTILISATEUR.md` §2).

## 1. Calendrier hebdomadaire

| Semaine | Thème | Contenu | Livrable testable | Risque |
|---|---|---|---|---|
| S0 | Lancement | Publication privée puis publique (voir la checklist). Aucune nouveauté. | Version 1.x publiée. | élevé |
| S1 | Correctifs des tests | Tout ce que les tests Studio / mobile et les 48 premières heures ont révélé : spawn dans les murs, gardiens trop durs sur téléphone (`Config.INTERCEPT.speed`), icônes manquantes, textes, erreurs rouges de la sortie, échecs `[Assets]` / `[Textures]`. Activation (ou non) de `petsV2Enabled` selon le contrôle visuel. | Liste des anomalies fermée ; sortie serveur propre 10 min. | moyen |
| S2 | Nouveaux mobs et variantes d'attaque | 6 nouveaux mobs d'entraînement / de salle (voir §3) ; 2 variantes d'attaque par famille (voir §4) branchées sur `TypeFx` (9 types). Équilibrage selon `Config.CASTLE` et `Battle.STATS`. | 6 mobs jouables en arène ; tests `mobs.luau` étendus. | moyen |
| S3 | Animations | Module de pets animés procéduralement (§5) : idle, marche, attaque, défense, victoire pour les 6 familles ; interrupteur `Config.Animations`. Pas de modèle nouveau. | 1 famille complète d'abord (quadrupèdes), puis les autres ; budget 8 effets simultanés, mobile 3. | moyen (perf mobile) |
| S4 | Entraînement | Mode « salle d'entraînement » : cible fixe, mesure de dégâts, choix de la variante d'attaque ; progression XP (`PetXp`). Sans achat. | Un pet monte de niveau en entraînement ; sauvegarde conservée. | moyen |
| S5 | Éclosion 3D et audio | Terminer et activer l'éclosion 3D (en cours aujourd'hui), plans caméra par rareté ; premières pistes de musique approuvées (hub, arène, château) ; sons manquants. | Éclosion rejouable sans à-coup à 5 joueurs ; musique audible. | moyen |
| S6 | Contenu saisonnier | Première saison complète (`Config.SEASON` : 30 paliers sur 60 jours), calendrier, 2 espèces d'événement. | Palier gratuit et premium livrés, contenus visibles avant achat. | faible |
| S7 | Qualité de vie | Raccourcis manette (menus et invites, Console à cocher si les tests passent), sacs et collection (tri, recherche), accessibilité (taille du texte, contraste). | Test manette réussi. | moyen |
| S8 | Social et classé | Test à 2 comptes du classé en direct ; si bon, `Config.PVP_LIVE.enabled = true`. Sinon corrections et reporté. | Une partie classée complète sans erreur. | élevé |
| S9+ | Boucle | Un nouveau domaine ou chapitre toutes les 3 à 4 semaines, un événement saisonnier par mois, un correctif de contenu hebdomadaire. | Selon les statistiques (rétention J1/J7). | — |

Décisions en attente de l'utilisateur qui conditionnent le plan : retirer ou garder le tapis et la mini-carte ; poids du tapis ; activation de `petsV2Enabled` (`A_FAIRE_UTILISATEUR.md`).

## 2. Backlog (non planifié)

Entraînement : cible d'entraînement par type, mannequins par élément, mode « duel d'entraînement » contre un pet fantôme ; **attaques** : 2 variantes par type (9 types x 2 = 18 attaques), enchaînements à 3 coups ; **variantes** : attaques spéciales liées à l'évolution (forme 2, aujourd'hui désactivée) ; **nouveaux mobs** : voir §3 ; **animations** : panel §5 ; autres : décorations de maison, nouveaux effets d'éclosion cosmétiques (achat à contenu connu), succès de collection, Hub amélioré.

## 3. Idées de nouveaux mobs (mobs d'entraînement et de salle)

Mobs originaux (aucun emprunt à un jeu existant), à réaliser dans la même direction artistique (voir `PROMPTS_IMAGES.md` §0) :
1. Golem de mousse (Terre / Plante, lent, gros PV) ; 2. Lutin des braises (Feu, rapide, fragile) ; 3. Méduse brumeuse (Eau / Ciel, attaque de zone) ; 4. Chevalier d'armoire (Ombre, bouclier) ; 5. Corneille de tempête (Foudre, volant) ; 6. Champignon sonneur (Plante, étourdit) ; 7. Ver de cristal (Glace, creuse) ; 8. Gargouille de cloître (Terre / Ombre, se fige en pierre). Chaque mob : 3 attaques de base + 1 spéciale, un point faible lisible par la couleur.

## 4. Variantes d'attaque par type (base du backlog)

Pour chaque type de `TypeFx.TYPES` (Feu, Eau, Plante, Glace, Foudre, Terre, Ciel, Ombre, Lumière) : variante **A** « distance » (projectile court) et variante **B** « contact » (élan et choc). Coût visuel plafonné par `Config.VFX.quality` (Élevé 8 effets, Moyen 5, Bas 3).

## 5. Panel de 50 animations procédurales (attaque / défense / idle / déplacement) par famille

Aucun module `PetAnim` n'existe dans la branche actuelle (aucune occurrence dans `roblox/src`) : ce panel est une **spécification pour un futur module**. Les animations existantes (respiration, bonds, capacités, voir `ANIMATIONS.md` §3 et `Animations.client.lua`) restent. Principe : chaque clip est une fonction pure `(t, params) -> décalages` appliquée au modèle entier (position, rotation, échelle via `ScaleTo`) et, quand elles existent, à des pièces nommées (`Head`, `Tail`, `Wing_L/R`, `Jaw`, `Leg_*`, `Body`). Sans pièce nommée, le clip se replie sur le modèle entier (squash and stretch, inclinaison). Les modèles Blender du bestiaire ne garantissent pas ces noms : **à vérifier modèle par modèle avant de s'appuyer sur les pièces** (`blender/BLENDER_REQUESTS.md` pour demander les noms de pièces).

Courbes disponibles : `Easing` (Back, Elastic, Quint, Quad, Sine). Durées en secondes ; amplitude en fraction de la taille du pet. Chaque clip peut être coupé séparément (`Config.Animations`).

### 5.1 Familles de créatures

| Famille | Exemples (bestiaire) |
|---|---|
| Q : quadrupèdes terrestres | Chat, Chien, Renard, Loup gris, Cheval, Lion, Tigre, Panda, Cochon, Mouton, Cerbère, Fenrir, Minotaure |
| O : oiseaux et volants | Poussin, Canard, Hibou, Chauve-souris, Manticore (ailes) |
| R : reptiles et dragons | Dragon, T-Rex, Caméléon, Tortue, Basilic, Dragon squelette |
| A : aquatiques | Manchot, Bébé phoque, Kraken, Calmar stellaire, Kelpie, Grenouille |
| I : insectes et arachnides | Araignée géante, Scorpion des abysses |
| M : mythiques, spectraux, bipèdes | Licorne, Alien, Wyrm astral, Yéti, Sphinx, Wendigo, Faucheur |

### 5.2 Clips communs (toutes familles) : 10

| # | Clip | Catégorie | Description | Durée |
|---|---|---|---|---|
| 1 | `idle_breathe` | idle | échelle verticale +-2 % en sinus | 2,4 |
| 2 | `idle_look` | idle | tête ou modèle pivote +-25° vers un point aléatoire | 1,6 |
| 3 | `idle_blink_hop` | idle | petit saut de 8 % de la taille, clin d'œil (déjà partiellement existant) | 0,6 |
| 4 | `spawn_pop` | apparition | échelle 0 -> 1,1 -> 1 (Back) | 0,5 |
| 5 | `hit_flinch` | défense | recul de 10 % et teinte blanche 0,1 s | 0,3 |
| 6 | `guard_brace` | défense | accroupi (échelle Y 0,9, X 1,06), léger tremblement | 0,5 |
| 7 | `dodge_sidestep` | défense | glissement latéral 30 % + inclinaison 12° | 0,35 |
| 8 | `faint` | défaite | bascule sur le côté, échelle 0,95, fondu | 0,9 |
| 9 | `victory_jump` | victoire | double saut, rotation Y 360° au 2e | 0,9 |
| 10 | `evolve_pulse` | évolution | pulsation d'échelle croissante + flash | 1,2 |

### 5.3 Quadrupèdes (Q) : 10

| # | Clip | Catégorie | Description |
|---|---|---|---|
| 11 | `q_walk_bob` | déplacement | rebond vertical 4 % + roulis alterné des pattes ou du corps |
| 12 | `q_pounce` | attaque | recul accroupi puis bond en avant et retour |
| 13 | `q_bite_lunge` | attaque | élan court, mâchoire (ou modèle) cadencé x2 |
| 14 | `q_claw_swipe` | attaque | patte avant (ou rotation Z) en arc, 2 coups |
| 15 | `q_headbutt` | attaque | recul de la tête puis coup de tête (pour Minotaure, Cheval) |
| 16 | `q_howl` | spéciale | tête levée, onde de choc VFX ; Loup, Fenrir |
| 17 | `q_shake_off` | idle | secousse rapide de rotation Y, poussière |
| 18 | `q_roll_curl` | défense | boule roulée, rotation X continue |
| 19 | `q_tail_wag` | idle | queue en sinus rapide si pièce `Tail` |
| 20 | `q_stomp_charge` | attaque | grattage de sol puis charge en ligne droite |

### 5.4 Oiseaux et volants (O) : 8

| # | Clip | Catégorie | Description |
|---|---|---|---|
| 21 | `o_hover` | déplacement | vol sur place, rebond lent, battement des ailes (`Wing_L/R`) |
| 22 | `o_flap_gust` | attaque | battement fort, souffle (VFX onde), recul de la cible |
| 23 | `o_dive_peck` | attaque | pique en diagonale puis remontée |
| 24 | `o_wing_shield` | défense | ailes rabattues devant le corps |
| 25 | `o_screech` | spéciale | bec ouvert, tremblement, onde sonore |
| 26 | `o_land_flutter` | idle | atterrissage avec rebond |
| 27 | `o_ruffle` | idle | gonflement d'échelle +6 %, plumes |
| 28 | `o_swoop_dodge` | défense | arc latéral en montée |

### 5.5 Reptiles et dragons (R) : 8

| # | Clip | Catégorie | Description |
|---|---|---|---|
| 29 | `r_tail_whip` | attaque | rotation Y de 200° sur la queue (ou du corps) |
| 30 | `r_breath` | attaque | tête levée, souffle de type (feu, glace...) via `TypeFx` |
| 31 | `r_roar` | spéciale | échelle +10 %, tremblement caméra léger |
| 32 | `r_shell_retreat` | défense | rétraction (échelle 0,6) ; Tortue |
| 33 | `r_slither` | déplacement | ondulation latérale en sinus |
| 34 | `r_tongue_snap` | attaque | extension d'une pièce `Tongue` ou impulsion de scale ; Caméléon |
| 35 | `r_stomp_quake` | attaque | piétinement, onde de sol ; T-Rex |
| 36 | `r_scale_flash` | défense | éclat sur la peau, teinte brève |

### 5.6 Aquatiques (A) : 6

| # | Clip | Catégorie | Description |
|---|---|---|---|
| 37 | `a_swim_wave` | déplacement | ondulation verticale et latérale |
| 38 | `a_waddle` | déplacement | dandinement de roulis (Manchot, Phoque) |
| 39 | `a_water_jet` | attaque | recul puis jet (VFX eau) |
| 40 | `a_tentacle_lash` | attaque | 3 coups alternés (Kraken, Calmar) |
| 41 | `a_ink_cloud` | défense | nuage sombre et disparition 0,3 s |
| 42 | `a_belly_slide` | déplacement | glissade sur le ventre |

### 5.7 Insectes, arachnides, mythiques et spectraux (I, M) : 8

| # | Clip | Catégorie | Description |
|---|---|---|---|
| 43 | `i_skitter` | déplacement | trots rapides en zigzag (Araignée, Scorpion) |
| 44 | `i_web_shot` | attaque | recul puis tir de fil (faisceau fin) |
| 45 | `i_pincer_snap` | attaque | claquement de pinces x2 (Scorpion) |
| 46 | `m_float_drift` | déplacement | lévitation lente + inclinaison (Alien, Faucheur, Wendigo) |
| 47 | `m_horn_charge` | attaque | halo corne et charge (Licorne, Minotaure) |
| 48 | `m_spirit_vanish` | défense | fondu partiel 0,3 s et réapparition décalée |
| 49 | `m_riddle_stare` | spéciale | immobilité, yeux lumineux, pulsation (Sphinx) |
| 50 | `m_soul_drain` | attaque | filet de particules vers la cible, échelle +4 % (Faucheur, Araignée) |

### 5.8 Exigences d'implémentation

- Aucune animation ne doit s'exécuter pour les pets hors champ (`Culling`) ni au-delà du budget d'effets de `Config.VFX.quality`.
- Pas de `Tween` sur une pièce détruite ; tous les clips annulables ; sortie propre à la déconnexion ; aucune fuite mémoire après plusieurs minutes (point imposé par la charte du projet).
- Test minimal par clip : courbe pure (entrée t, sortie bornée) dans `tests/`, comme `easing` / `animations` existants ; l'application aux objets Roblox reste **à voir en Studio** (jamais vérifiée).
- Priorité de réalisation conseillée : 10 clips communs + 10 quadrupèdes d'abord (couvre le plus grand nombre d'espèces), puis les autres familles.

## 6. Ce que ce plan ne promet pas

Aucune date de sortie, aucun résultat de jeu, aucun chiffre de joueurs. Les semaines glissent selon les retours des tests. Les semaines S2 à S8 présupposent un lancement sans problème de sauvegarde ; sinon S1 s'allonge.
