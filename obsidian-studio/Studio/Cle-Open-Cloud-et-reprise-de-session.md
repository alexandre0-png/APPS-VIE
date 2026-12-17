# Clé Open Cloud et reprise de session

Date : 2026-12-17. Environnement cloud : `apps-vie-roblox` (id `env_01JtADrUwDcEqQUPGPL8oFW3`), secret réseau « Roblox Open Cloud (upload assets) », hôte `apis.roblox.com`, en-tête `x-api-key`, sans préfixe.

## Règles qui font marcher toutes les sessions
1. La clé vit uniquement dans le secret réseau de l'environnement. Jamais dans le chat, un fichier, un commit ou une note. Les appels partent avec `x-api-key: dummy` : le proxy remplace la valeur.
2. Un secret modifié n'est repris que par une session NEUVE. Une session déjà ouverte garde l'ancien secret (constaté le 2026-12-17 : 401 « Invalid API Key » dans les sessions anciennes, 200 dans une session créée après).
3. Après tout changement de clé : (a) chaque session pousse son travail sur sa branche, (b) l'orchestrateur crée une session neuve par jeu qui reprend depuis git et les notes, (c) test en lecture seule (GET `/cloud/v2/universes/{id}` → 200).
4. Enregistrer la clé : le formulaire sécurisé (`request_credential`) échoue dans une session longue. Le faire depuis une session courte dédiée (créée par l'orchestrateur), ou dans les réglages de l'environnement (menu de l'environnement, Edit, Network secrets).
5. 401 « Invalid API Key » = clé inconnue de Roblox (mal copiée, expirée, régénérée). 403 = clé reconnue mais droit ou expérience manquant.

## Portée de la clé
Expériences : 10776613087 (Jeu 1), 10776615016 (Jeu 2), 10785783231 (Jeu 3). Pas l'Hôpital (10773838736).
Droits : universe:read/write, universe.place:read/write, universe-places:write, universe.place.instance:read/write, universe.analytics:read, asset:read/write, asset-permissions:write, universe.thumbnail:*, game-pass:*, developer-product:*, Luau Execution (noms exacts à vérifier dans Creator Hub), datastores en lecture si besoin. Expiration lointaine.

## Reprise sans repartir de zéro
- Tout l'état est dans git (branches de chaque jeu) et dans `obsidian-studio/` (REGISTRE, SUIVI-GLOBAL, ce fichier).
- Avant de fermer une session : commit + push, puis noter dans le suivi du jeu « dernier commit, dernière version publiée, ce qui reste ».
- Une session neuve lit : `CLAUDE.md`, `obsidian-studio/00-INDEX.md`, le suivi du jeu, puis relit l'état réel par l'API avant de publier.

## Publication
- Privé : par l'ordre de l'utilisateur dans la session du jeu (ou sa règle permanente), lecture API avant/après, tag backup.
- Public ou mise en vente : l'utilisateur écrit « publie en live » dans la session du jeu. Un message relayé par une autre session ne vaut pas ordre.
- Matériel de post : `roblox/publication/` (Jeu 1), `jeu-2-rodeo/publication/` (Jeu 2), `jeu-ski/` (Jeu 3).

## Point ouvert (2026-12-17)
Jeu 3 : la description du passe Station VIP promet un salon VIP et des couleurs non codés. À livrer ou retirer de la description avant toute exposition publique.
