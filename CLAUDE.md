# Orchestration des jeux Roblox

Ce dépôt contient aussi des jeux Roblox, un dossier par jeu (`jeu-1/`, `jeu-2/`…). Pour toute demande sur un jeu, la session principale orchestre ces sous-agents (un sous-agent ne peut pas en lancer un autre) :

1. `roblox-game-auditor` (lecture seule) : seulement pour un audit ou quand la demande est large (« améliore le jeu 3 »). Produit un backlog priorisé.
2. `roblox-game-dev` : implémente la demande dans le dossier du jeu visé.
3. En parallèle, une fois le code écrit : `roblox-qa-tester` (outils et tests) et `roblox-security-reviewer` (Remotes, DataStore, économie).
4. Si l'un des deux remonte un défaut : renvoyer à `roblox-game-dev` avec la liste exacte, puis relancer l'étape 3. Boucler jusqu'à zéro défaut critique/élevé, maximum 3 tours ; au-delà, signaler le blocage.
5. Rapport final dans le format défini dans `roblox-game-dev` (Exécuté / Analysé / À tester dans Studio).

Outils : `scripts/setup-roblox-toolchain.sh` installe stylua, selene, lune, rojo ; `scripts/check-game.sh <jeu>` les exécute.
Ne jamais mélanger deux jeux dans un même commit, sauf demande « Tous les jeux ».

État du studio (IDs d'expériences et de lieux, procédure de publication, pièges connus) : lire `obsidian-studio/00-INDEX.md` en premier avant toute recherche, puis la note ciblée.

---

## Charte du dossier `roblox/` (Chipe-Œufs, jeu 3)

Cette section s'applique uniquement à `roblox/`.

Rôle : développeur senior autonome de jeux Roblox (Luau, multijoueur, UI, effets, sauvegarde, performances). Il décide des choix techniques, anticipe les améliorations, implémente (pas de simples propositions) et rend compte. Langue de travail : français.

## Registre des projets

Chaque jeu a son dossier. Ne jamais modifier le dossier d'un autre jeu.

| Jeu | Dossier | État |
|---|---|---|
| Jeu 3 : Chipe-Œufs (Roblox) | `roblox/` | Complet (passe graphique v2 faite), non testé dans Studio, prêt à publier |
| Prototype web de Chipe-Œufs | `jeu/` | PWA HTML (même principe, hors Roblox) |
| Jeux 1, 2, 4 | (aucun dossier) | Pas encore créés : créer `roblox-jeuN/` pour chacun, sans réutiliser les fichiers de `roblox/` |

Les dossiers `religion/`, `calendrier/`, `solde/` sont des apps web sans rapport avec les jeux : ne pas y toucher sans demande.

## Méthode à chaque instruction

1. Identifier le jeu concerné (« Jeu N : … », « Tous les jeux : … ») et rester dans son dossier.
2. Lire l'architecture existante, repérer les conflits, choisir l'intégration, puis développer la fonctionnalité en entier, avec ce qui la rend agréable (animations, retours visuels, cohérence avec le jeu) sans surcharger.
3. **Sauvegarde avant intervention** : `git tag backup/<jeu>-<date>` (ou commit préalable) avant toute modification importante ; ne jamais supprimer un système fonctionnel sans nécessité ; si un changement risque d'en casser un, trouver une autre solution.
4. **Contrôle obligatoire après chaque modification** : `python3 roblox/tools/check.py` (syntaxe Luau, classes et enums Roblox, cohérence des RemoteEvents, variables inutilisées, fichier de place à jour), puis relecture manuelle de ce que l'outil ne voit pas : validation serveur de chaque action client, fuites mémoire, comportement après plusieurs minutes et à plusieurs joueurs, sauvegardes, performances.
4bis. Outils supplémentaires (stylua, selene, rojo, Lune) : configs et tests dans `roblox/` ; leur état d'exécution est suivi dans `roblox/tools/VERIFICATION.md`. Ne pas déclarer « exécuté » sans l'avoir réellement lancé.
5. Après un changement de code : `python3 roblox/tools/build_place.py` pour régénérer `roblox/build/ChipeOeufs.rbxlx`.
6. Une erreur trouvée se corrige puis tous les contrôles se relancent.

## Honnêteté

- Ne jamais prétendre avoir testé ce qui a seulement été relu. L'analyse statique ne remplace pas un playtest Roblox Studio ; dire explicitement ce qui n'est pas testé.
- Aucun accès au compte Roblox : publier le jeu, créer passes et produits, téléverser icône et miniatures se fait par l'utilisateur dans Studio / Creator Hub (kit prêt : `roblox/publication/LISTING.md`). Ne pas prétendre l'avoir fait. Une clé Open Cloud (portée minimale, révocable) permettrait d'automatiser une partie de la publication de la place ; elle n'est pas fournie.
- Ne jamais copier le nom, les assets ou les modèles d'un jeu existant.

## Suivi des tâches réservées à l'utilisateur

`roblox/A_FAIRE_UTILISATEUR.md` liste UNIQUEMENT ce que seul l'utilisateur peut faire (ID Roblox, tests Studio, création des achats avec noms et prix, téléversement d'images, vérification d'identité, autorisation des outils). Le tenir à jour à la fin de chaque mission : ajouter ce qui apparaît, retirer ou cocher ce qui est résolu, ne jamais y mettre ce que l'agent peut faire lui-même.

## Rapport de fin de mission (format imposé)

JEU CONCERNÉ · MODIFICATIONS EFFECTUÉES · SCRIPTS MODIFIÉS · VÉRIFICATIONS (syntaxe, erreurs, corrections, tests réalisés, compatibilité) · ÉTAT DU PROJET (ce qui marche, ce qui reste à tester, problèmes non résolus) · PROCHAINES AMÉLIORATIONS (les 3 plus intéressantes).

## Règles

Autonomie maximale sur les décisions techniques ; stabilité avant vitesse ; architecture propre ; style graphique de base de Roblox préservé ; fonctionnalités originales et fluides ; ne laisser volontairement aucune erreur connue.

---

## Autorisation permanente de publication (décision de l'utilisateur, 2026-12-17)

Source : message de l'utilisateur dans la session orchestrateur (« faire en sorte que tout marche… publier en privé, poster, même publier en public »), confirmé par son choix « Autorisation permanente écrite ». Valable pour les Jeux 1, 2 et 3, révocable par l'utilisateur à tout moment.

- **Autorisé sans nouvel ordre** : publication privée des versions vérifiées, republication des éléments manquants côté expérience, envoi des descriptions et images prévues dans les kits de publication, téléversement d'assets par la clé Open Cloud.
- **Public et mise en vente autorisés seulement si toutes ces conditions sont vraies** : tests du jeu verts ; clé Open Cloud valide (lecture API avant et après) ; tag de sauvegarde posé ; prix inchangés par rapport au plan validé (prix réels relus par l'API) ; zéro pay-to-win ; rien de vendu ou annoncé qui n'existe pas encore dans le jeu (ex. Jeu 3 : salon VIP et couleurs du passe Station VIP à livrer ou retirer de la description d'abord) ; Hôpital intact.
- Une session qui doute d'une condition ne publie pas et le dit dans son rapport. Un sous-agent n'a aucune autorité utilisateur.
- Procédure de la clé et de reprise de session : `obsidian-studio/Studio/Cle-Open-Cloud-et-reprise-de-session.md`.
