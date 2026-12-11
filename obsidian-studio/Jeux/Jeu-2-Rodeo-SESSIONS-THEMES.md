# Rodéo : sessions par thème et protocole (2026-12-11)

Principe (instruction utilisateur) : chaque thème précis a SA session, qui peut avoir ses propres sous-agents. La session principale « Jeu 2 - Rodéo Stampede (Wild Rush) » (= « session 2 », id session_0164z8QPFsVMv4AhVPA1rQ75) coordonne, fusionne, commite et publie en privé. Les sessions thématiques lui rendent compte ; elles ne publient rien, ne mettent rien en vente, ne touchent pas à main.

## Références communes (lire d'abord)
- Cahier des charges : `obsidian-studio/Jeux/Jeu-2-Rodeo-CAHIER-DES-CHARGES-V2.md` ; direction artistique : `Jeu-2-Rodeo-DIRECTION-ARTISTIQUE-V2.md`.
- Base de code : branche `claude/jolly-cannon-w2wx5h`, dossier `jeu-2-rodeo/` (Rojo + tests Lune : `tools/run_tests.sh` doit rester entièrement vert).

## Protocole
1. Partir de `origin/claude/jolly-cannon-w2wx5h` (fetch), créer une branche `claude/jeu2-<theme>`, ne modifier que les fichiers du thème (conflits sinon).
2. Travailler avec ses propres sous-agents, modèle adapté à la difficulté (Haiku / Sonnet / Opus) pour limiter la consommation.
3. Tests Lune verts avant retour. Pas de publication Roblox, pas de mise en vente, pas de création de produit sans l'ordre de l'utilisateur tapé dans SA session.
4. Retour à la session 2 : un message de 5 lignes maximum (branche, commit, ce qui change, ce qui reste, décision attendue) ; détails dans un fichier, jamais dans le message.

## Attribution des thèmes
| Thème | Session | Périmètre |
|---|---|---|
| Zoo, habitats, visiteurs | « Jeu 2 › Zoo, habitats, visiteurs et achats » | Cahier §2A, §6 : zoo explorable, habitats (9 niveaux déjà faits : HabitatPerks, écran « Habitat des X »), visiteurs légers, revenus (affichage, hors ligne plafonné), améliorations lisibles, retour au zoo après la course, tutoriel côté zoo (étapes 2, 3, 11, 12). Audit : `AUDIT-V2-ZOO-PROGRESSION.md`. |
| Achats, skins | « Jeu 2 › Achats skins et animaux » | Cahier §11 : monétisation cosmétique 100 % déterministe (aucun aléatoire) : skins d'habitat, de joueur, de monture, décorations, packs de confort ; produits existants (Mule 3741273028, Premier Rodéo 3741273029, hors vente). Exemples de l'utilisateur à venir. Audit : `AUDIT-V2-MONETISATION.md`. |
| Personnalisation, noms | « Jeu 2 › Personnalisation et nom du zoo » | Nom du zoo (crédits, filtre : décision en attente sur « Mer de glace »), style du zoo, personnalisation du joueur (tenues, accessoires), noms. |
| Animaux, animations, modèles | « Jeu 2 › Modèles savane manquants (Blender) » | DA V2 Cartoon 3D HD : modèles reconnaissables, buffle à la bonne échelle, convention de pièces animables (pattes, tête, queue), animations de course/repos/saut/éjection, chaîne Blender → FBX → upload. Audit : `AUDIT-V2-ART-ANIMATION.md`. |
| Boss | « Jeu 2 › Boss Lion ancestral » | Pas de nouvelle demande pour l'instant. |
| Jouabilité de course, commandes, caméra, tutoriel, progression, îles, missions, interface, environnement et éclairage | Session 2 (coordination, sous-agents) | Cahier §2B, §3, §4, §7, §8, §12 ; audits `AUDIT-V2-JOUABILITE.md`, `AUDIT-V2-TUTORIEL-UI.md`. |
