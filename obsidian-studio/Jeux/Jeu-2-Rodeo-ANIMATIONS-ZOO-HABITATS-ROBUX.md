# Rodéo Stampede : animations, zoo évolutif, habitats, visiteurs, achats Robux (reçu le 2026-12-05)

Statut : spec de l'utilisateur enregistrée telle quelle. RIEN n'est implémenté, ni publié, tant que le point Z0 n'est pas tranché.

## Z0. BLOQUANT : le zoo était en pause, cette spec le rouvre

Les règles définitives (même journée) disaient : « Le système de zoo doit rester désactivé pour le moment. Ne pas développer : gestion des visiteurs, revenus du zoo, attractions, déplacements des visiteurs, animations de visiteurs, système de satisfaction, expansion du zoo. » Cette spec demande exactement ces éléments : visiteurs, revenus, satisfaction, expansion, habitats, décorations.

Ce document ne les code pas. Question : le zoo est-il réactivé maintenant (et dans quel ordre par rapport à la course et à la capture), ou reste-t-il en pause et cette spec est-elle reportée ?

## 1. Animations et cinématiques (gameplay, hors zoo)
- **Lancement au canon** : chargement, tremblement, fumée, compte à rebours, propulsion, caméra qui suit, effets de vitesse et de vent, atterrissage, départ immédiat. Plusieurs animations de lancement, déblocables et personnalisables.
- **Découverte d'une espèce** : ralentissement progressif puis arrêt du temps de l'exploration, animaux et obstacles immobilisés, caméra vers l'animal, zoom cinématique, nom et rareté affichés, effets adaptés, message « NOUVELLE ESPÈCE DÉCOUVERTE ! ». La partie est interrompue pendant ce temps.
- **Mode photographie** : caméra libre autour de l'animal, zoom, angles, pose, cadres, nom de l'espèce, date, fond, prise de photo, album personnel. Boutons PRENDRE LA PHOTO et CONTINUER L'EXPLORATION. La partie ne reprend jamais pendant le mode photo. Puis compte à rebours de 3 s, reprise au point exact d'interruption. Les découvertes suivantes d'une espèce connue ont une animation plus courte, sans interrompre la partie.
- **Album** : premières découvertes, photos, nom, rareté, île, date. Consulter, supprimer, remplacer.

## 2. Visiteurs du zoo (dépend de Z0)
- Arrivée progressive à l'entrée, billet payé, déplacements dans les allées, visite des habitats, arrêts devant les animaux, photos, réaction aux animaux rares, achats en boutique, départ.
- Plusieurs types de visiteurs (apparence, comportement, budget).
- Chaque visiteur : durée de visite (dépend de l'attractivité du zoo), budget, préférences animales, satisfaction, parcours.
- Revenus : billets, habitats visités, boutiques, attractions, services. Calcul automatique.
- Menu du zoo : visiteurs actuels et du jour, revenus, dépenses, bénéfices, satisfaction moyenne, habitat le plus populaire, historique 7 et 30 jours.
- Satisfaction : diversité, rareté, qualité des habitats, décoration, propreté, accessibilité des allées, boutiques et attractions.

## 3. Habitats améliorables (dépend de Z0 pour l'économie, mais les bonus d'exploration sont un choix de conception à confirmer)
- Chaque habitat : niveau (1 à 5 : basique, amélioré, développé, expert, légendaire), capacité, apparence, revenu potentiel, bonus, coût en pièces.
- Bonus de rencontre pendant les explorations, adaptés à l'île et à l'espèce, plafonnés, qui ne garantissent jamais une apparition. Exemples : habitat des buffles +1 % à +5 % selon le niveau ; girafes : espèces rares de grande taille ; félins : grands félins ; oiseaux : espèces volantes ; aquatique : espèces aquatiques. Ne jamais appliquer le bonus d'un animal à une espèce sans rapport.
- Améliorations : agrandir, végétation, points d'eau, abris, décorations, confort, capacité, éléments interactifs. Coût progressif.
- Interface : nom, animaux présents, niveau, prochain niveau, coût, revenus, bonus d'exploration, bonus de rareté (%), capacité max. Bouton AMÉLIORER. Affichage des bonus avant et après.
- Programmation : structure commune (HabitatId, AnimalCompatible, Niveau, PrixAmelioration, Revenus, BonusRarete, Capacite, Decorations, Attractivite), paramètres par espèce et par environnement, sans réécrire le script de chaque habitat.

Point à confirmer (QUESTION H1) : « Buffle » est listé ici, or le buffle n'est pas dans la liste de la savane validée pour la progression (voir PROGRESSION-SAVANE-ET-ROBUX, B1).

## 4. Personnalisation des enclos et du zoo (dépend de Z0)

> Statut 2026-12-06 (branche claude/rodeo-zoo-personnalisation, privé uniquement) : implémenté en code : styles d'enclos et de zoo (7), mode construction, sauvegarde automatique, nom du zoo par crédit de renommage (produit « Changement de nom du zoo » 3740428310, non en vente). Détails : jeu-2-rodeo/CHANGELOG.md. Reste : décorations payantes en Robux (Pack zoo premium 3740428277 non branché), rendu 3D des styles (le zoo est une interface), test dans Studio.
- Enclos : barrières, clôtures, sol, végétation, arbres, rochers, points d'eau, abris, décorations, panneaux avec le nom de l'animal. Styles : safari, tropical, moderne, naturel, luxe, fantastique, hivernal. Décorations en pièces ou en Robux.
- Zoo : entrée, allées, lampadaires, bancs, fontaines, boutiques, panneaux, arbres, fleurs, sols, bâtiments, décorations générales.
- Mode construction : placer, déplacer, tourner, supprimer. Sauvegarde automatique.

## 5. Calendrier de personnalisation sur 30 jours (dépend de Z0)
- 30 jours de thèmes et décorations (safari, tropical, désertique, jungle, moderne, doré, hivernal, fantastique, légendaire, etc.), renouvelable tous les 30 jours.
- Chaque jour : décoration gratuite si annoncée gratuite, achats en pièces ou en Robux, éléments payants clairement indiqués.
- Les objets déjà obtenus restent dans l'inventaire, y compris au renouvellement.

## 6. Achats Robux nouveaux

### 6.1 Revivre pendant une exploration
- À la mort : TERMINER LA PARTIE ou REVIVRE AVEC DES ROBUX (conseillé : 29 R$).
- Achat officiel Roblox, puis réapparition après confirmation, animaux et obstacles replacés, progression de partie conservée.
- Limite de résurrections par exploration.
- Ne jamais retirer de Robux si l'achat n'est pas confirmé.
- QUESTION P1 : « revivre » est un achat qui permet de continuer une partie. Il ne bloque pas la progression (le joueur peut terminer la partie), mais il donne un avantage en exploration. Confirmes-tu que c'est acceptable au regard de la règle « pas de pay-to-win » ?

### 6.2 Skins de boss (cosmétiques)
- Lion ancestral doré, spectral, volcanique, cristallin, obscur. Prix indicatifs : classique premium 99 R$, rare 199 R$, épique 299 R$, légendaire 499 R$.
- Les boss se débloquent gratuitement en progressant. Effets lumineux, animations, apparition, victoire, sons, traces, couleurs alternatives.

### 6.3 Boutique du zoo
- Enclos premium, entrées, fontaines, décorations, thèmes complets, bâtiments, éclairages, végétation spéciale. En pièces ou en Robux. (Dépend de Z0.)

## 7. Sauvegarde et équilibrage
Tout sauvegardé : progression des îles, espèces découvertes, animaux capturés, album, niveaux et bonus des habitats, revenus et historique des visiteurs, décorations, organisation du zoo, skins, achats permanents, récompenses quotidiennes, calendrier de 30 jours.
- Achats vérifiés côté serveur. DataStoreService pour les sauvegardes, MarketplaceService pour les achats, ProcessReceipt pour les Developer Products, Game Pass pour les avantages permanents.
- Ne jamais faire confiance aux données envoyées par le client.
- Gérer les erreurs de sauvegarde, reconnexions et achats interrompus.

## 8. Règles de publication (rappel)
- Aucun Game Pass, aucun Developer Product, aucun prix ne sont créés, modifiés ou publiés sans accord explicite par produit (voir PROGRESSION-SAVANE-ET-ROBUX, R3 et R4).
- Tout élément doit avoir un fonctionnement réel dans le jeu : pas de boutons décoratifs.
