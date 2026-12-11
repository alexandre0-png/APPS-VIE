# Rodéo : lot 6, ouverture des caisses de niveau et décors exclusifs

Branche `claude/jeu2-lot6` (base `claude/jolly-cannon-w2wx5h`). Décisions : D6, D11 ; règle ferme du doc §6 (aucune caisse vendue, aucun hasard payé). Rien n'est publié, aucun produit ni prix créé ou modifié, aucun appel Open Cloud.

## Fait
- **Caisses par île** (`LevelCrates.lua`, pur) : `data.LevelCrates["Palier@Ile"]` (ex. `Rare@Jungle`), alimenté par `LevelRewards.claim`. Contenu **fixe** : Améliorée 50, Rare 150, Légendaire 1 000 pièces × multiplicateur d'île. Aucun tirage, aucun cosmétique de caisse (un skin vendu ne se gagne pas en caisse), aucun effet de jeu. Anciennes clés (palier seul, lot 4) lues comme l'île de départ (Savane), consommées après la clé neuve.
- **Ouverture serveur** : remote `OpenCrate(clé)` (texte de 24 caractères au plus, `remoteAllowed`, 5 appels/s) → `Progress.openCrate` → `LevelCrates.open` : le compteur est décrémenté **avant** le crédit, même pas synchrone, puis sauvegarde. Réponse `CrateResult` (Ok, palier, île, pièces ou raison). Une demande sans caisse ne verse rien (double clic, rejeu).
- **Delta de sauvegarde** : `SaveMerge.baseOf` copie `LevelCrates` ; la fusion fait stocké + (session − base) par clé (plancher 0), comme `SPENDABLE` ; `rebase` repart du résultat fusionné. Une ouverture n'est plus annulée par le maximum. Sans base (profil hors DataService) : maximum, comme avant. `DataService` n'est pas modifié (il appelle déjà `baseOf`/`rebase`).
- **Profil** : `cleanLevelCrates` : clés de 24 caractères au plus, 16 clés, compteurs à zéro retirés.
- **Messages** : « NIVEAU n VALIDÉ (île) : +N pièces + caisse X (à ouvrir sur la carte) » ; la carte annonce « + caisse X (à ouvrir) ». Un niveau déjà réclamé ne regénère ni caisse ni message.
- **Interface** (`CrateUI.lua` nouveau, branché par `MapUI`, `MapModel` pour les textes purs ; `WildRushClient` non touché) : bouton « RÉCOMPENSES (n) » sur la carte, panneau avec lignes de caisses (contenu annoncé avant ouverture) et bouton OUVRIR, animation déterministe (secousse selon le palier, couvercle, lueur, « +N pièces »), dernier résultat conservé, liste « Niveaux validés » calculée depuis l'état serveur (`Progress.view.Crates` et `LevelHistory`, `LevelRewards.history`) : un autre message ne l'écrase pas.
- **Décors exclusifs (D6)** : `deco_rodeo_first` (Totem du premier rodéo, Pack Premier Rodéo) et `deco_cycle_day30` (Arche du grand rodéo, jour 30 du calendrier) dans `ZooData.Decorations` : cosmétiques (attractivité 0), prix 0, hors boutique et catalogue, aucun modèle 3D (la grille du zoo les dessine). Livraison unique par `ZooState.grantBonus` : drapeau `bonusGrants[clé]` écrit avant l'inventaire, sauvegardé (`ZooSave`, union à la fusion). Pack : livré au reçu (`ZooService.onReceiptGranted`, `Grant.BonusDecor`) et rattrapé à la connexion d'après `OneTimePacks` (`ZooShop.reconcilePacks`) si le zoo était indisponible. Jour 30 : livré avec la récompense en pièces (déjà sauvegardée avant le crédit), une seule fois même aux cycles suivants.
- **Doc** : `PROJECT_STATUS.md` du jeu 2 réécrit d'après le code (plus de gemmes, de bonus de distance ni de « 2 gemmes » dans l'état actuel).

## Tests
`tests/levelcrates.luau` (46 : déterminisme, ouverture unique, 50 demandes = 1 versement, delta, cycle de sauvegardes, ouverture pendant l'écriture, migration des anciennes clés, valeurs hostiles, double message, textes et animation purs) ; `tests/zoobonus.luau` (32 : décors, livraison unique, sauvegarde, fusion, pack, rattrapage, jour 30, cycles) ; `tests/runtime.luau` (remote réel avec faux serveur : clés hostiles, ouverture, refus, cadence, sauvegarde, reconnexion ; client réel avec faux Instances : bouton, OUVRIR envoyé une fois, animation, résultat persistant). `levelsv2`, `securityfix`, `zoostyle` ajustés (clés `Palier@Ile`, mention de caisse maintenant attendue, décor exclusif à prix 0).

## Vérifié seulement par les mocks
Tout : aucune exécution dans Studio. Non vérifié : mise en page réelle du panneau et du bouton (mobile), rendu de l'animation, DataStore réel (ordre profil puis zoo), `ProcessReceipt` réel pour la livraison du décor, `MarketplaceService`.

## Risques
- Deux serveurs qui valident le même niveau en même temps verseraient deux caisses (delta cumulé) ; c'est déjà le cas des pièces de niveau (delta aussi).
- La liste « Niveaux validés » inclut les niveaux marqués par la migration sans versement (le drapeau ne distingue pas).
- Le décor du Pack n'est livré qu'à un zoo chargé : si le zoo est en échec, il le sera à la connexion suivante.
- Les produits Roblox et leurs descriptions ne sont pas touchés : le texte du produit « Pack Premier Rodéo » côté plateforme ne mentionne pas encore le décor (à faire par l'utilisateur).
