# Audit P4-6 : cibles tactiles de moins de 44 px (lot 26, 2026-12-12)

Recherche systématique (script Python sur `src/StarterPlayerScripts/*.lua`, `src/ReplicatedStorage/*.lua`, `src/ReplicatedFirst/*.lua`) :
toutes les créations de `TextButton` / `ImageButton` (et les fabriques `button(...)`, `make("TextButton", ...)`, `addRow({ btn = ... })`)
avec une taille en pixels lue dans le code. Une taille en échelle (`fromScale`, lignes de menu en `UIListLayout`) n'est pas mesurable
sans rendu : elle est notée « à mesurer en Studio ».

**Rien n'a été vu dans Studio.** Les tailles sont celles du code. Attention : le HUD (`hudRoot`) et les panneaux (`panelFrame`, protections)
passent par un `UIScale` (0,85 à 1,25). Un bouton de 44 px de conception y mesure donc 37 px réels sur un petit écran ; c'est le cas de tous les
boutons du panneau principal, comme avant ce lot.

Méthode de correction, choisie pour ne pas casser les dispositions testées (`Layout.lua`, 10 écrans) :
- agrandir le bouton là où la place existe (déplacement des voisins si nécessaire) ;
- sinon, **zone d'appui transparente** de 44 px avec le **dessin d'origine en enfant** (« Face » / « Pill », `Active = false`), ce qui garde le
  même aspect ;
- pour « Passer › », la zone recouvre un coin du texte de la carte d'objectif (qui est elle-même un bouton) : il faut maintenant **deux appuis**
  (« Sûr ? › », 3 s) pour qu'un appui à côté ne termine pas le tutoriel par erreur.

## Corrigé (lot 26)

| Bouton | Fichier | Avant | Après | Méthode |
|---|---|---|---|---|
| ArenaButton ⚔️ | `BattleUi.lua` | 34 x 34 | 44 x 44 | agrandi ; colonne de droite respacée (pas de 48 px) |
| EvolveButton ✨ | `EvolveUi.lua` | 34 x 34 | 44 x 44 | agrandi, même colonne |
| MiniMapToggle 🗺 (mini-carte désactivée par décision utilisateur) | `MiniMapUi.lua` | 34 x 34 | 44 x 44 | agrandi, cadre de la carte décalé à +48 |
| Colonne de droite (les 3 ci-dessus) | `Layout.side`, `Client.client.lua` | chevauchait le menu sur téléphone en paysage | à gauche du menu quand elle le chevaucherait, replacée au changement de taille d'écran | règle pure testée sur 10 écrans |
| « Passer › » (carte d'objectif) | `Client.client.lua` | 62 x 18 | zone de 72 x 44, pastille de 62 x 18 conservée | zone transparente + deux appuis |
| ✕ de l'offre d'achat | `Client.client.lua` | 26 x 26 | zone de 44 x 44 (toute la hauteur de la carte), pastille de 26 px conservée | zone transparente ; zone de l'offre réduite à `1, -44` |
| ✕ des panneaux (boutique, pets, missions…) | `Client.client.lua` | 34 x 34 | 44 x 44 | agrandi (titre déjà limité à `1, -70`) |
| « Jouer » (promesse d'accueil) | `Client.client.lua` | 120 x 28 | 140 x 44 | agrandi, carte de 104 à 122 px |
| « Fermer la porte » / « Je suis prêt pour le PvP » | `Client.client.lua` | 160 x 36 / 160 x 40 | 160 x 44 / 160 x 44 | agrandis ; PvP à y = 50, fraîcheur à y = 100 (cadre de 124 px inchangé) |
| Réponses des PNJ vendeurs (b1, b2) | `Client.client.lua` | hauteur 38 | hauteur 44 | agrandis, remontés de 4 px (carte de 156 px inchangée) |
| ✕ du panneau Arène | `BattleUi.lua` | 30 x 26 | zone de 44 x 44, dessin de 30 x 26 conservé | zone transparente |
| Fermer (Protections) | `ProtectionsUi.client.lua` | 92 x 30 | 92 x 44 | agrandi ; sous-titre limité à `1, -124` |
| Achats en pièces / Robux (Protections) | `ProtectionsUi.client.lua` | hauteur 30 | hauteur 44 | agrandis ; lignes de 120 à 128 px |
| X du choix de pet (Échanges) | `TradeUi.lua` | 40 x 40 | 44 x 44 | agrandi |
| Suivant ▶ (Mère Poule) | `HenUi.lua` | 100 x 32 | 104 x 44 | agrandi ; bulle de 150 à 160 px |
| Réponses de la Mère Poule | `HenUi.lua` | hauteur 34 | hauteur 44 | agrandies (rangée de 44 px) |
| 🔁 Réécouter (berceuse) | `HenUi.lua` | 112 x 30 | 112 x 44 | agrandi ; pastille de 40 à 52 px |
| « Passer ⏭ » de l'éclosion 3D | `Hatch3D.lua` | 120 x 40 | 120 x 44 | agrandi |

## Déjà conformes (>= 44 px de conception)

Boutons du menu `Nav_*` (52), carte d'objectif (196 x 78), « Commencer l'aventure » (260 x 54), « Acheter » des œufs (220 x 52), offre / départ (300 x 44),
boutons de lignes `addRow` (`ShopView.BUTTON`), « Passer ⏭ » / « Continuer » / « Tout passer » de l'éclosion 3D (Passer corrigé ci-dessus,
« Continuer » 170 x 44, « Tout passer » 150 x 44), Échanges (Accepter / Refuser 40 de haut → **voir plus bas**, Confirmer / Annuler / Proposer 44), bouton du boss « Hit » (56 x 52),
plein écran (intro de combat, éclosion, roue SlotFx : surfaces entières).

## Non corrigé (correctif proposé, à faire avec un contrôle Studio)

| Bouton | Fichier | Taille | Pourquoi pas maintenant | Correctif proposé |
|---|---|---|---|---|
| Panneau Arène : grille des pets (26 de haut, pas de 28), ‹ › (34 x 30), Défense / Classé (28), Combattre (150 x 30), Attaque / Capacité (28), relèves (28), Abandon (60 x 22), Accepter / Refuser du duel (28) | `BattleUi.lua` | 22 à 30 | panneau fixe de 330 px (`UISizeConstraint`) : tout agrandir déborde ; c'est l'ancien écran de combat (la scène face à face `BattleScene` est utilisée par défaut) | refaire la disposition de l'écran d'équipe sur 2 colonnes à 44 px avec défilement (`ScrollingFrame`), ou passer le panneau à 420 px de haut sur les écrans qui le permettent |
| Flèches ‹ › du choix d'œuf | `Client.client.lua` l. ~1338 | 40 x 56 | 4 px de largeur manquants, dessin calé sur l'image de l'œuf | zone transparente de 44 x 56 avec le dessin en enfant |
| Accepter / Refuser l'invitation d'échange | `TradeUi.lua` | hauteur 40 | carte d'invitation de hauteur fixe | hauteur 44, carte agrandie de 8 px |
| Onglets des panneaux, puces de tri, catégories, jours du calendrier, lignes du bestiaire / évolution | `Client.client.lua`, `EvolveUi.lua` | en échelle ou en `UIListLayout` | taille réelle inconnue sans rendu (onglets : hauteur de `tabsFrame`) | mesurer dans Studio (émulateur téléphone 360 x 640 et 844 x 390) |
| Boutons de la scène de combat (attaque, capacité, relève, état) | `BattleScene.lua` / `BattleLayout.lua` | calculés par `BattleLayout` | disposition pure déjà testée par ses propres tests (tailles minimales) | vérifier en Studio sur téléphone |
| Panneaux mis à l'échelle (`panelScale`, `UIScale` des protections) | `Client.client.lua`, `ProtectionsUi.client.lua` | 44 de conception = 37 réels à l'échelle 0,85 | changer l'échelle bouge toutes les dispositions testées | borner l'échelle des panneaux à 1 sur écran tactile, ou viser 52 px de conception pour les boutons principaux |
| Mini-carte (cadre) sous la colonne de droite | `MiniMapUi.lua` | cadre de 150 px | mini-carte désactivée (`Config.MINIMAP.enabled = false`) ; sur un écran bas, le cadre peut atteindre le menu | à revoir si la mini-carte est réactivée |

## Tests

`tests/lot26.luau` (aussi `python3 roblox/tests/run_lot26.py`) : colonne de droite sur 10 écrans (44 px, dans l'écran, jamais sur le menu ni au
centre), tailles des boutons corrigés lues dans les sources, « Passer › » à deux appuis dans le vrai `Client.client.lua` (runtime factice). Le rendu réel
(taille à l'écran, appui au doigt) n'est **pas** testé : à vérifier dans Studio (`A_FAIRE_UTILISATEUR.md`).
