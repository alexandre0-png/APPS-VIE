# Rodéo / WILD RUSH : checklist de mise en ligne

Ordre à suivre. Univers 10776615016, lieu racine 92973490999349, **PRIVÉ** aujourd'hui. Le passage en **public** ne se fait que sur ordre explicite de l'utilisateur : « publie en live ». Textes à coller : `LISTING.md`. Visuels : `IMAGES.md` et `images/`.

## A. Bloquants avant le public (lus dans le code et sur Roblox le 2026-12-17)

1. **Nom** : l'univers s'appelle encore « Rodeo Stampede », titre d'un jeu mobile existant. Le renommer (proposition : « WILD RUSH : Rodéo et zoo volant », `LISTING.md` §1).
2. **`Launch.Flags.DIAGNOSTICS = true`** (`src/ReplicatedStorage/WildRush/Launch.lua`) : à passer à **`false`** dans la version finale (lignes `[RenderDiag]`, `[HubDiag]`, `[AssetGauge]`, `[Perf]`, `[Variant]` dans la sortie). Garder `true` tant que les tests Studio ne sont pas faits.
3. **Écarts de vente code / plateforme** (`LISTING.md` §7) : pass « Double XP » (2111070690) en vente sur Roblox mais sans effet visible ; Pack zoo premium et Changement de nom du zoo en vente sur Roblox mais masqués en jeu ; Mule de mission et Pack Premier Rodéo hors vente sur Roblox mais proposés en jeu.
4. **Jamais testé dans Studio** : tout le jeu n'a été vérifié que par les tests Lune et le faux runtime. Faire la section D avant tout passage en public.
5. Sons : `GameConfig.Sounds` vide (le jeu est muet). Pas bloquant, à signaler.

## B. Ce que l'assistant peut faire seul / ce que l'utilisateur doit faire

| L'assistant (sans compte Roblox, sur demande) | L'utilisateur (compte Roblox, Studio, Creator Hub) |
|---|---|
| Écrire et vérifier le code, passer `DIAGNOSTICS` à `false`, tests Lune, `stylua`, `rojo build` | Tester dans Studio (section D) et coller les lignes d'Output |
| Construire le fichier de lieu `.rbxl` de la version à publier | Publier en privé depuis Studio, ou fournir la clé Open Cloud pour que l'assistant publie **en privé** |
| Relire en **lecture seule** l'état des passes et produits (GET, section C) | Retirer ou mettre en vente un pass ou un produit, changer un prix |
| Préparer textes, visuels, plan de mises à jour (ce kit) | Renommer l'expérience, coller descriptions, téléverser icône et miniatures, remplir le questionnaire d'âge |
| Ajuster le code pour qu'il colle à une décision de vente (`Sale = false`) | Décider et écrire « publie en live » pour passer en public |

Rappel : l'API Open Cloud ne change ni la visibilité ni la description de l'expérience (réponse 200 sans effet) : c'est toujours l'utilisateur, dans le Creator Hub.

## C. Passes et produits : relire puis décider

Relire l'état réel (lecture seule, aucune écriture) :
- Passes : `GET https://apis.roblox.com/game-passes/v1/universes/10776615016/game-passes/{id}/creator` (clé API) ou, sans clé, `GET https://apis.roblox.com/game-passes/v1/game-passes/{id}/product-info` (champs `IsForSale`, `PriceInRobux`).
- Produits : `GET https://apis.roblox.com/developer-products/v2/universes/10776615016/developer-products/{id}/creator` (champs `isForSale`, `priceInformation.defaultPriceInRobux`).

État relu le 2026-12-17 :
- [ ] **4 passes retirées de la vente** (sans effet livré) : Emplacement de monture supplémentaire 2111012680, Pack de personnalisation 2109445720, Bonus de récompenses quotidiennes 2109943625, Pass saisonnier premium 2110436759. Hors vente des deux côtés : rien à faire.
- [ ] **3 produits `Sale = false` dans le code** (effet masqué par `Launch`) : Double Saison 2111070690 (pass, nommé « Double XP » sur Roblox), Pack zoo premium 3740428277, Changement de nom du zoo 3740428310. **Tous trois encore en vente sur Roblox** : les retirer de la vente (Creator Hub > Monétisation > Passes / Produits développeur > décocher « En vente »), surtout le pass, visible dans l'onglet Boutique.
- [ ] **Double pièces du zoo** 2108198771 : en vente à 249 R$, effet livré (revenus éligibles du zoo doublés). À garder.
- [ ] **Mule de mission** 3741273028 (799 R$) et **Pack Premier Rodéo** 3741273029 (349 R$) : **hors vente sur Roblox**, proposés par le jeu. Choisir : les mettre en vente avec le passage en public, ou demander à l'assistant de les passer `Sale = false` dans le code.
- [ ] Les 17 autres (VIP, 6 packs de pièces, Revive, 9 skins et teintes) : en vente des deux côtés, prix identiques au code.

## D. Tests dans Studio (avant le public)

Suivre `obsidian-studio/Jeux/Jeu-2-Rodeo-A-TESTER-STUDIO.md` (points 1 à 12 et contrôles A, B), fenêtre Output ouverte, en notant `pv=` du `[HubDiag]`. Minimum :
- [ ] Bonne version (`WILD RUSH CLIENT READY`, `pv=` = version publiée), aucune ligne rouge.
- [ ] Tutoriel sur un profil neuf, puis une course complète : saut, lasso, capture, défaite sur saut raté, offre « Continuer ? ».
- [ ] Hub : bateau et habitats à bonne taille, zoo (AMÉLIORER, ENCAISSER), carte, missions, calendrier, coffre gratuit, animal de la semaine.
- [ ] Boutique : s'ouvre, aperçus 3D, **aucun achat réel**. Vérifier que les produits hors vente ne sont pas proposés.
- [ ] Téléphone (émulateur Studio, portrait et paysage), tablette, manette.
- [ ] Verrou de session : 2 serveurs avec le même compte, aucune pièce dupliquée.
- [ ] Aucune ligne `[AssetGauge] ... refusé`, aucun code d'alerte `[RenderDiag]` / `[HubDiag]`.

## E. Version à publier

1. [ ] Les tests D passent sur la dernière version privée.
2. [ ] Demander à l'assistant : `Launch.Flags.DIAGNOSTICS = false`, tests, `stylua --check src`, `rojo build default.project.json -o build/WildRush.rbxl`, commit.
3. [ ] Publier ce `.rbxl` **en privé** (Studio : Fichier > Publier sur Roblox ; ou l'assistant par Open Cloud avec la clé). Noter le numéro de version.
4. [ ] Refaire un tour rapide de D sur cette version (sans lignes de diagnostic cette fois).

## F. Creator Hub (fiche de l'expérience)

1. [ ] **Nom** (Configurer > Détails du jeu) : `LISTING.md` §1.
2. [ ] **Description** FR : `LISTING.md` §3 (moins de 1 000 caractères). Anglais : Localization > ajouter English, coller la version EN.
3. [ ] **Genre** : `LISTING.md` §4.
4. [ ] **Icône** : `images/icone_512.png` (Places > lieu racine > Icône).
5. [ ] **Miniatures** : `images/vignette_01` à `08` dans l'ordre de `IMAGES.md`, avec leur texte alternatif ; activer 2 à 5 miniatures sur la page d'accueil (personnalisation).
6. [ ] **Questionnaire d'âge** (Audience > Content Ratings) : réponses de `LISTING.md` §5.
7. [ ] **Paramètres** : appareils (téléphone, tablette, ordinateur, console), nombre maximal de joueurs (1 : un monde par joueur), chat Roblox par défaut.
8. [ ] **Passes et produits** : appliquer les décisions de la section C (icônes 512×512, voir `IMAGES.md` §3).
9. [ ] **Accès** : laisser **privé**.

## G. Passage en public (uniquement sur « publie en live »)

Note : `CLAUDE.md` (racine du dépôt) contient depuis le 2026-12-17 une autorisation permanente de l'utilisateur, avec conditions (tests verts, clé Open Cloud valide, tag de sauvegarde, prix inchangés relus par l'API, rien de vendu qui n'existe pas). Pour le Rodéo, la condition « rien de vendu qui n'existe pas » **n'est pas remplie** tant que le pass Double XP reste en vente (§C) : pas de public avant de l'avoir réglé. L'API ne change de toute façon pas la visibilité : c'est l'utilisateur, dans le Creator Hub.

- [ ] Sections A à F cochées, décisions de vente appliquées.
- [ ] L'utilisateur écrit « publie en live ».
- [ ] L'utilisateur passe l'expérience en **Public** dans le Creator Hub.
- [ ] Publier le texte de mise à jour (`LISTING.md` §8).
- [ ] Le lendemain : relire les statistiques (rétention J1, durée de session, achats) pour le plan `PLAN_MISES_A_JOUR.md`.
