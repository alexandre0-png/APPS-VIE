# Jeu 2 : Rodéo / WILD RUSH (décidé le 2026-12-04)

Renumérotation décidée par l'utilisateur :
- **Jeu 1 = Chipe-Œufs** (univers 10776613087, lieu partie 87012762353093, hub 115261336085924). C'était le « Jeu 2 » ; il devient le Jeu 1.
- **Hôpital (ex-Jeu 1) : oublié pour l'instant.** Ne pas toucher à l'univers 10773838736.
- **Jeu 2 = Rodéo / WILD RUSH** : endless runner animalier original, inspiré des mécaniques de Rodeo Stampede (ne reproduire aucune ressource protégée).
- Univers existant « Rodeo Stampede » : 10776615016 (PRIVÉ, vu via l'API). **Cible de publication CONFIRMÉE par l'utilisateur (2026-12-04) : 10776615016 « Rodeo Stampede ».** Lieu racine : 92973490999349. Avant toute publication sur ce lieu, lire son contenu actuel et demander confirmation si de l'existant serait écrasé. Publication uniquement en privé, puis « publie en live » de l'utilisateur.

## Prototype de départ (collé par l'utilisateur)
Dans `jeu-2-rodeo/src/` : `ReplicatedStorage/WildRush/AnimalConfig.lua`, `ServerScriptService/WildRushServer.server.lua`, `StarterPlayer/StarterPlayerScripts/WildRushClient.client.lua`. Le prototype fonctionne en partie (course, saut, capture basique) mais contient des défauts à corriger :
- `Heartbeat` : `if not data then continue end` (sort du bloc sans nettoyer) ;
- la capture ne vérifie ni l'état du joueur ni la durée d'apprivoisement (`TameTime` inutilisé) ;
- `Power` et `Zone` inutilisés ; un seul type de monture visuel (pavé + sphère + pattes) ;
- le joueur change de monture sans animation ; pas d'animation de colère ;
- sauvegarde : une seule clé, pas de version, pas de réessai ; `Coins` modifiable par le client côté `Captured` (à vérifier) ;
- génération : une seule passe (35 obstacles, 100 pièces), pas de génération infinie ni de recyclage ;
- aucun lobby, zoo, missions, boss, collection, mobile.

## Cahier des charges — priorités (dans l'ordre imposé)
1. Gameplay : déplacement latéral, saut, changement de monture fluide.
2. Capture (lasso : portée, durée d'apprivoisement selon espèce/rareté, validation serveur).
3. Comportements distincts des 8 espèces (vitesse, colère, pouvoir).
4. Obstacles avec interaction (destruction par pouvoir pour éléphant, rhinocéros, gorille).
5. Génération infinie par segments de ~150 studs, recyclage, difficulté croissante, aucune configuration impossible.
6. Pièces, récompenses, économie sans obligation de payer.
7. Zoo personnel (habitats 3 niveaux), progression, collection.
8. Missions, boss Buffle Alpha, sauvegarde versionnée (DataStore, réessais), interface mobile + PC.

Huit espèces : Savane = Buffle africain (commun, résistance), Zèbre (commun, sprint), Éléphant (rare, destruction), Girafe (rare, saut amélioré). Jungle = Gorille (commun, force), Crocodile (commun, eau), Tigre (rare, sprint et bond), Rhinocéros (rare, charge). Une valeur par espèce dans `AnimalConfig` : vitesse, colère, apprivoisement, récompense, pouvoir.

## Règles de travail (cahier de l'utilisateur)
- Ne jamais considérer une fonctionnalité finie sans test réel (Studio ou runtime factice + tests Lune).
- Pas de faux modèles cubiques : les animaux doivent être individuels et non cubiques (modèles provisoires acceptables, mais pas des blocs identiques).
- Sauvegarde intégrée dès le début, jamais en dernière minute.
- Données importantes jamais modifiables par le client : tout se valide côté serveur.
- Mobile et PC dès le départ (boutons tactiles + clavier A/D/Espace/E).
- Un fichier `PROJECT_STATUS.md` dans `jeu-2-rodeo/` tenu à jour.

## Plan d'exécution (gestion)
- Étape A (maintenant) : dev gameplay (sonnet) : corriger le prototype, mettre en place le projet Rojo/tests, puis changement de monture, capture, colère, génération par segments, sauvegarde versionnée. Commits non-WIP vérifiés.
- Étape B (en parallèle) : Blender (sonnet) : 8 animaux individuels, non cubiques, en modèles provisoires de qualité correcte, puis animations plus tard.
- Étape C : lobby, zoo, missions, boss, interface finale.
- Publication : seulement après confirmation de l'univers cible et ta phrase « publie en live ».

Estimation : la V1 complète du cahier est largement au-delà d'une session. Une V1 jouable (A + B + lobby minimal) est réaliste en plusieurs sessions de travail.
