# Rodéo : suivi global (session 2 = intégration), 2026-12-11

Branche d'intégration : `claude/jolly-cannon-w2wx5h` (jeu-2-rodeo/). Univers PRIVÉ, rien publié ni en vente depuis la v74. Tout est vérifié par les tests Lune (simulation) ; RIEN n'est encore testé dans Studio.

## 1. Fait et intégré
| Thème | Fait |
|---|---|
| Course et commandes | Départ du canon DÉJÀ EN SELLE sur la monture choisie avant le départ (sélecteur ◀ ▶, validé serveur) ; filet anti-vide (sol de secours, récupération des chutes) ; modèles importés ancrés (cause probable des chutes) ; caméra recalée aux transitions ; commandes Roblox par défaut coupées en course ; gestes tactiles (glisser, haut = saut, maintenir = lasso), clavier, manette ; HUD compact, nom de monture bref ; pièces en petits groupes au sol ; selle relevée |
| Habitats | 9 niveaux ; règles des captures de référence (Buffle, Vautour, Éléphant, Gorille, Autruche, Lion) ; écran « Habitat des X » ; +50 % de revenus au niveau 4 ; effets réels en course (fréquence, colère, pouvoirs, pièces bonus, charge, aimant, « manger » du Lion) |
| Zoo / bateau | Annexe jusqu'à 24 enclos ; limite de cadence de HubEnter ; correctif du verrou de profil |
| Îles et contenu | 5 îles de course câblées (Savane, Jungle, Désert, Canyon violet, Neige : à REMAPPER selon ton ordre Savane, Jungle, Montagne, Neige, Antique) ; 17 espèces et modèles voxel ; Dex/ZooData cohérents (115 espèces) ; boss ancestraux |
| Missions et carte | Compte à rebours, défis quotidiens, carte avec trajet et checklist, Mule de mission (799 R$) et Pack Premier Rodéo (349 R$) créés HORS vente |
| Achats (session Achats) | 4 passes sans effet retirés de la vente dans le jeu ; VIP honnête ; contenu exact des skins ; skins de boss appliqués ; achat payé toujours livré ; revive limité à 3 par course |
| Animaux (session Animaux) | FBX v4 branchés (buffle 4,6), couleur du suffixe, rig Motor6D + 7 archétypes de poses, sauvages orientés ; MONTURE et zoo encore procéduraux |
| Sauvegarde et sécurité | Verrou de session, fusion par delta (pièces, revives, crédits, gemmes), jeton d'écriture, game passes vérifiés, limites de cadence |

## 2. En cours
- Tutoriel 13 étapes validé serveur (agent, cette session) ; environnement et éclairage par biome (agent) ; document d'économie et progression, 25 niveaux, simulations (agent Opus, aucun code).
- Session Zoo : lot P1 poussé (claude/jeu2-zoo, 440310b), à fusionner après les agents en cours.

## 3. Envoyé aux sessions
Zoo : audit zoo/progression (renvoi à la fin du P1) ; Achats : audit monétisation + cahier (livré) ; Animaux : audit art (livré, monture à venir après test Studio) ; Personnalisation : en attente de la confirmation de l'utilisateur dans sa session.

## 4. À faire (ordre)
1. Fusionner Zoo, tutoriel, environnement ; suite de tests verte ; publication PRIVÉE pour test Studio (sur ordre).
2. Économie : valider le document (îles, caisses, plafonds), puis implémenter par lots (progression 25 niveaux, missions, caisses, zoo, hors ligne).
3. Remapper les îles sur Savane, Jungle, Montagne, Neige, Antique (Désert et Canyon violet en sommeil).
4. Monture animée (selle, pose assise, ruade) après test Studio du rig ; mouvement du cavalier fluide (saccade ~20 Hz) ; lasso déclenché par erreur.
5. Écran de fin de course complet ; menu d'aide ; interface boutique (3D, catégories) ; monétisation P2/P3 (décorations, événements, offres).
6. Passes : donner un effet aux 4 passes ou les retirer côté Roblox (décision utilisateur).

## 5. Décisions utilisateur en attente
Ordre et rattachement des îles ; sort des 4 passes ; revive (3 par course, 49 R$) ; confirmations dans les sessions Personnalisation et Animaux.
