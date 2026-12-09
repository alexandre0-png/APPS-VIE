# B : audit des nouvelles demandes (14 points), lecture seule

Branche `claude/lucid-wozniak-o23lf0`, tête `e9f6438`. Aucun fichier de code modifié ; ce document est le seul fichier écrit.
Méthode : lecture du code (Main.server.lua, Client.client.lua, BattleUi, Calendar, Config, Builder, Scenery, Decor...), un script Python/lupa pour les distances (§5.3). Aucun rendu ni exécution Studio : chaque constat est marqué **[CODE]** (établi par la lecture) ou **[STUDIO]** (à confirmer en jeu). Les numéros de ligne sont ceux de la tête `e9f6438` ; « ~ » = approximatif.

Légende des priorités : P1 = bug bloquant ou démarche cassée ; P2 = demande forte de l'utilisateur ; P3 = refonte ; P4 = confort. Tous les chemins sont sous `roblox/src/`.

---------------------------------------------------------------------------------------------------

## 0. Les 5 constats les plus graves

1. **« Combattre » est supprimé silencieusement par la limite de cadence du serveur** [CODE]. Le clic envoie `setTeam` puis `towerStart` dans la même image ; `Main.server.lua:3374` rejette toute action arrivée moins de 0,08 s après la précédente, sans message. Les tests ne le voient pas car leur aide `act` avance l'horloge de 0,2 s (`tests/run.luau:4499`). Même défaut pour « Combat classé » (`setTeam` + `liveQueue`) et « Défense » (`setTeam` + `pvpDefense`). Conséquence en chaîne : l'étape 5 de l'onboarding (« arène ») ne peut pas se valider par ce bouton.
2. **Calendrier : le clic sur la case du jour ne réclame rien** [CODE]. La case de la grille ne fait que sélectionner (`Client.client.lua:1486-1490`) ; le bouton « Réclamer » est dans une ligne de détail placée sous la grille de 30 cases (6 rangées), hors écran sans défilement. S'ajoutent des blocages muets : compte de moins de 1 jour ou moins de 10 min de jeu (seulement une note en haut), cycle non démarré.
3. **Le tapis central est la seule source d'œufs Mythique et Cosmique en pièces** (`Main.server.lua:~2849` : « ne se trouvent qu'au tapis du marché ») et porte l'œuf de bienvenue de l'ancien tutoriel. Le supprimer sans remplacement casse l'économie (§12).
4. **Tailles : Géant et Colossal sont indiscernables** [CODE] : la hauteur est plafonnée à 3,4 studs (`petHard`) ; Colossal (échelle 2,1) atteint le plafond dès la rareté 1, Géant (1,6) dès la rareté 6. Aucune taille « Minuscule » n'existe (`Config.SIZES`, `Config.lua:216`).
5. **Vente et échange** : la vente existe mais sans confirmation, avec un indice d'équipe périmé après vente (`battle.team` jamais nettoyé) ; l'échange entre joueurs n'existe pas (le lot 15 l'interdit, `LOT15_SECURITE.md:28`). Trois systèmes de tutoriel se chevauchent (Onboarding lot 17, `ONBOARD2`, `Config.TUTORIAL`) sans lien entre eux.

---------------------------------------------------------------------------------------------------

## 1. COMBAT : « quand je sélectionne Combattre, l'action ne fonctionne pas » (P1)

### 1.1 Trace du bouton
Il y a quatre boutons portant « Combattre » :

| Bouton | Fichier:ligne | Action envoyée | Serveur |
|---|---|---|---|
| « ⚔️ Combattre » (tour des Dresseurs) | `BattleUi.lua:314-319` | `fire("setTeam", team)` puis `fire("towerStart", floor)` | `Main:3440` puis `Main:3738` |
| « 🏆 Combat classé » | `BattleUi.lua:~296-306` | `setTeam` puis `liveQueue` | `Main:3717` -> `pvpStart` `Main:3672` |
| « 🛡 Défense » | `BattleUi.lua:~290` | `setTeam` puis `pvpDefense` | `Main:3650` |
| « Combattre ! » (PNJ Lina, Bruno, Kaï) | `Client.client.lua:2334`, `~2356` | `npcAnswer {accept}` (un seul envoi) | `Main:4593` -> `L15.accept` `Main:~4452` |

`fire` est défini à `Client.client.lua:3074-3077` : `RAction:FireServer(action, arg)`, sans délai ni file.

### 1.2 Cause la plus probable [CODE, à confirmer en Studio]
`RAction.OnServerEvent` (`Main:3369-3378`) : `if now - s.lastAct < 0.08 then return end`. `setTeam` s'exécute et pose `lastAct` ; `towerStart`, arrivé quelques microsecondes après, est jeté sans `notify`. Rien ne s'affiche, aucun compteur de combats ne bouge, le panneau reste ouvert : exactement « l'action ne fonctionne pas ». Le renvoi de `setTeam` au clic final est redondant (chaque bascule de pet envoie déjà `setTeam`), donc supprimer ce doublon suffit aussi.
Pourquoi aucun test ne l'a vu : la limite de 0,08 s date du premier commit (`git log -S`, `a1c7f66`) et l'aide de test `act` (`tests/run.luau:4499-4502`) avance `RT.now` de 0,2 s avant chaque action.

### 1.3 Autres causes, par ordre de probabilité
2. **Combat serveur resté ouvert** : `towerStart` et `setTeam` retournent sans message si `s.battle` est non nul (`Main:3441`, `3739`). Si l'écran de combat plante côté client après `{k="start"}`, le serveur continue les tours automatiques (boucle 1 s, `Main:~3800`) jusqu'à 40 tours x 10 s : plusieurs minutes de « Combattre ne répond plus ». [CODE pour le silence ; la panne client est un [STUDIO]].
3. **Au château** (`s.castle`) : même retour muet (`Main:3739`).
4. **Quota** : `b.fights >= TW.dailyFights (20) + tickets` : message affiché (`Main:~3747`). Étage verrouillé : message. Équipe vide : message (`~3753`).
5. **Liste d'équipe** : le panneau (`BattleUi.lua:~232-262`) place les pets en 2 colonnes sans défilement ; le panneau fait 330 px et les boutons du bas commencent à y = 140 du corps : au-delà d'environ 10 pets les suivants sont masqués sous les contrôles. Un joueur avec 20 pets ne peut pas tous les choisir. [CODE]
6. **Classé** : `pvpStart` retourne en silence si `s.battle / s.castle / s.pvpPending` (`Main:3673`) ; refuse sans défense enregistrée (message) ; `liveQueue` fermé (`Config.PVP_LIVE.enabled=false`) bascule sur `pvpStart`.
7. **PNJ** : tous les refus passent par `said` (message visible) ; distance non exigée. Ce bouton n'est pas touché par le bug 1.2.
8. Aucune vérification de distance à l'arène n'existe côté serveur pour la tour (`towerStart` ne lit pas la position) : ce n'est pas une cause d'échec.

### 1.4 Fin et récompenses (pour le plan de test)
`battleAct` -> `battleStep` -> `battleFinish` (`Main:3567`) : `s.battle=nil` avant paiement, `b.best`, tirage de 3 cartes (`offerPick`) si victoire récompensée, XP de pet, `RBattle {k="end"}` ; quota de rejeu récompensé `dailyRepeats=10`.

### 1.5 Plan de correction minimal
- Serveur : remplacer la limite globale par une limite par action (table `lastByAction[action]`), ou exempter `{setTeam, battleAct, battleQuit, towerStart, pvpStart, liveQueue, pvpDefense}` ; garder 0,08 s pour les actions économiques.
- Client : un seul envoi `towerStart {floor, team}` (le serveur applique `setTeam` en interne).
- Retours muets : `notify` + son `refuse` dans les trois cas (`s.battle`, `s.castle`, `s.pvpPending`) ; « Un combat est déjà en cours » avec bouton « Abandonner le combat en cours ».
- Liste d'équipe : `ScrollingFrame`, tri par puissance (§9).
- Tests : (a) horloge factice figée entre deux `act` (régression directe) ; (b) combat dont le client ne répond pas à `start` : déblocage par délai ; (c) équipe de 20 pets : tous sélectionnables (mise en page pure `BattleLayout`).
Fichiers : `Main.server.lua` (dispatcher + towerStart), `BattleUi.lua`, `tests/run.luau`, `tests/battlestates.luau`. Risque : spam de `towerStart` : déjà borné par `b.fights` et `s.battle`.

---------------------------------------------------------------------------------------------------

## 2. CALENDRIER : « cliquer pour récupérer une récompense ne fonctionne pas » (P1)

### 2.1 Trace
Kiosque ou Bonus > Calendrier (`Client.client.lua:1422-1520`) -> `RAction:FireServer("calClaim", {day, how})` -> `actions.calClaim` (`Main:3356`, verrou `s.calBusy`) -> `CalSys.claim` (`Main:~3277-3355`) -> `eligible` (`Main:3199` : `Player.AccountAge >= 1` et `played >= 10 min`) -> `Calendar.check` (`Calendar.lua:132`) -> `Calendar.plan` -> sauvegarde `Data.save(..., false)` -> `applyReward` -> `notify` + `sync` -> `RState` -> re-rendu.

### 2.2 Causes possibles
1. **Interface (la plus probable)** [CODE] : dans la grille (`Client.client.lua:1486-1490`), `b.Activated` fait seulement `panel.sel = d; render()`. La réclamation du jour se fait par la ligne « détail » (`1495-1500`) ajoutée APRÈS la grille de 30 cases (`CellSize` 58 px, 5 colonnes = 6 rangées, environ 400 px) : hors écran sur téléphone, sans indice. Le joueur clique la case verte du jour, rien ne se passe. La carte Légendaire du haut (`1446-1458`) ne réclame que si l'état est « t » ; sinon son bouton « Voir » ne fait que re-rendre.
2. **Éligibilité** [CODE] : `Calendar.eligible` exige `AccountAge >= 1 jour` et `played >= 600 s`. Compte neuf ou Studio (`AccountAge` = 0) : le calendrier ne démarre jamais (`cal.start == 0`), toutes les cases sont « f » (futur), aucun bouton ; seule une note en haut le dit.
3. **Jour UTC** : `os.time() // 86400` (`Main:3203`) ; le jour change à 01:00 ou 02:00 heure de Paris ; aucun compte à rebours affiché. [CODE]
4. **Verrous** : `dayCap = 2` réclamations par jour, `monthCap = 30`, `calBusy` pendant la sauvegarde. `Data.save` peut attendre jusqu'à 8 s une sauvegarde concurrente puis réessayer (`Data.lua:709-745`) : l'interface reste muette plusieurs secondes. [CODE]
5. **Base et sac pleins** : message dédié (`Main:~3319`), mais le coffre de débordement (lot 16, `L16.storeEgg`) n'est pas utilisé ici alors qu'il l'est pour les récompenses de saison : incohérence.
6. **Sauvegarde refusée** : profil `noSave` (Studio sans API) : sauvegarde sautée, OK ; `Data.save` faux (verrou d'un autre serveur) : message « Sauvegarde impossible » (`~3328`).
7. Les erreurs du `pcall` ne vont qu'à `warn("[Calendrier] ...")`, jamais à l'écran.

### 2.3 Refonte de la présentation (P2)
- **Bandeau d'état** en tête : « Aujourd'hui : jour 7 / 30 », grand bouton « Récupérer » visible sans défilement si `canToday` ; sinon la raison en toutes lettres (« Encore 4 min de jeu », « Compte trop récent », « Prochaine récompense dans 03:12:40 »).
- **Cases** de 64 px, états distincts autrement que par la couleur : *obtenu* (coche, grisé), *récupérable* (cadre doré pulsant + texte « Récupérer »), *manqué rattrapable* (sablier + coût), *futur* (cadenas), *jalon* (étoile ; jours 3, 7, 10, 14, 17, 20, 25, 28, 30 = `CC.milestones`). Un clic sur une case récupérable réclame directement (aucun coût, pas de confirmation).
- **Infobulle** (panneau de détail ancré sous le bandeau, hauteur fixe, ou appui long) : récompense exacte (`Calendar.rewardText`), état, condition.
- Compte à rebours jusqu'au prochain jour UTC (`serverTime`), texte des jours de grâce.
- Fichiers : `Client.client.lua` (bloc calendrier), `Calendar.lua` (`view` : ajouter `nextAt`, `blocked` = code), `Main.server.lua` (`CalSys.snapshot`). Tests : vue pure (états 30 caractères x cas d'éligibilité), simulation des jours, régression « clic sur la case du jour -> un seul `calClaim` ». Risque : double octroi déjà exclu (jour marqué avant octroi, `calBusy`).

---------------------------------------------------------------------------------------------------

## 3. VENTE d'un pet et d'un œuf (P2)

### 3.1 État [CODE]
- Pet : `actions.sell` (`Main:2893`) -> `Config.sellValue` (`Config.lua:426`) = revenu x 45 s, plafonné à 50 % du prix de l'œuf de sa rareté (`SELL_CAP_RATIO`) ; libère la place (`slots[i]=false`), `refreshPad`, `rebuildFollowers`, quête « sell ». Bouton « Vendre N » dans Collection (`Client.client.lua:~1296-1300`).
- Œuf : `actions.sellEgg` (`Main:2910`) = 25 % du prix (`Config.eggSellValue`, `EGG_SELL_RATIO`), onglet « Œufs » (`Client.client.lua:~1243-1262`).
- Doublons : `actions.sellDupes` (`Main:2926`), garde le meilleur par espèce, jamais la forme 2.
### 3.2 Manques
- Aucune confirmation sur la vente d'un pet (un clic détruit un Divin muté) ; aucun avertissement pour un pet d'équipe, suiveur, de défense, rare ou muté.
- `sell` / `sellEgg` ne nettoient pas `d.battle.team` (seulement `d.equip`, via `rebuildFollowers`) : l'indice reste et désigne ensuite le pet suivant éclos dans cette place (`battleUnits`, `Main:3429`). [CODE]
- Rien dans le monde : la vente se fait uniquement par un menu.
- Pas d'historique ni d'annulation.
### 3.3 Plan
Module pur `Sell.lua` (prix, avertissements : `rare` si rareté >= 6, `muté`, `équipe`, `défense`, `suiveur`) ; action `sell {i, confirm}` avec jeton de confirmation serveur pour les pets à risque (réponse `{k="confirmSell", token}` puis 2e envoi avec jeton) ; nettoyage de `battle.team`, `equip`, défense ; point de vente dans le monde (panneau de kiosque ou étal, `Scenery` a déjà des étals) ouvrant l'onglet Vente ; bouton « Vendre » avec icône et montant. Risque : boucle œuf -> pet -> vente déjà bornée (plafond 50 %) : ne pas le relever. Fichiers : `Main.server.lua`, `Client.client.lua`, `Config.lua` (textes), `Sell.lua`, `Kiosk`/`KioskData` si panneau. Tests : prix, plafond, confirmation, nettoyage d'équipe, double envoi. P2.

---------------------------------------------------------------------------------------------------

## 4. ÉCHANGES ENTRE JOUEURS (P2, nouvelle fonctionnalité)

### 4.1 État
Interdit par conception (`LOT15_SECURITE.md:28` : « aucun échange entre joueurs », contrôle `Npc.violations`). Les échanges PNJ (Pip, Nora) ont un schéma d'offre à identifiant unique, retirée du carnet avant l'effet (`Main:~4480`) : bon modèle de transaction. Le duel (`Main:3912-3990`, `Duel.lua`) fournit le modèle « demande -> réponse -> état partagé » : portée 30 studs, délai 20 s, plafonds par paire.
Profil : `Data.lua` verrouille le profil par serveur (`LOCK_TTL=120`, `Data.SERVER_ID`) ; **un échange n'est possible qu'entre deux joueurs du même serveur**, en mémoire (`sessions[player].data`).
Formats de place : pet `{k="p", p,s,m,o,ov,f,x...}`, œuf `{k="e", t, ends, shield, rv, rvAt, og}` (`og` = origine pour la vitrine ; `rv` = non indemnisable).

### 4.2 Demandes de l'utilisateur
(a) œuf contre pet, (b) œuf contre œuf, (c) œuf contre un pet de la base d'un autre joueur (= (a) avec choix de l'objet de l'autre), confirmation des deux.

### 4.3 Architecture
- `ReplicatedStorage/Trade.lua` (pur, testé par lupa) : machine à états `open -> offering -> locked -> confirmed(A+B) -> done | cancelled`. Données : `offerA`, `offerB` (indices de place), `version` unique de l'échange, `acceptedA/B`. Règles pures : toute modification d'une offre remet les deux acceptations à zéro et incrémente la version ; une acceptation n'est valide que si la version envoyée = version courante ; délai minimal de 3 s entre le dernier changement et la confirmation ; expiration 120 s ; `Trade.check(Config, dataA, dataB, offerA, offerB)` rend `(ok, code)` : place existante et conforme à l'instantané affiché (type, rareté, taille, mutation, temps restant), rareté permise, objet non verrouillé ailleurs, place libre chez le receveur.
- `ServerScriptService/TradeSys.lua` (ou bloc rangé dans `Lot7.Trade` : Main est à la limite de 200 variables locales) :
  - `tradeRequest(userId)` : mêmes gardes que `duelChallenge` (distance <= 30 studs, pas en combat / château / portage / cinématique, réglage `settings.tradeOff`).
  - `tradeOffer {slot}`, `tradeRemove {slot}`, `tradeAccept {version}`, `tradeCancel` : le client n'envoie que des indices et une version ; le serveur relit tout.
  - **Verrouillage** : `s.trade = {id, partner}` bloque `sell`, `sellEgg`, `sellDupes`, `evolve`, `equip`, `setTeam` sur ces places, le vol et le corbeau sur les objets engagés, tant que l'échange est ouvert (message « Objet engagé dans un échange »).
  - **Exécution atomique** (aucune fonction qui cède entre vérification et écriture) : revalider les deux côtés -> retirer les deux objets -> placer chez l'autre -> `refreshPad` x2 -> journal -> `sync`. Un seul crédit par objet : l'objet est retiré avant d'être posé et l'échange est détruit avant toute notification (même schéma que `Npc.accept`).
  - **Sauvegarde** : après l'échange, `Data.save` des DEUX profils (`task.spawn`, `saveSoon`). Limite à documenter : un crash serveur entre les deux sauvegardes peut perdre l'un des deux côtés ; version robuste : écrire d'abord `pendingTrade` dans chaque profil (coût DataStore, décision à prendre avec l'utilisateur).
  - **Déconnexion** : `PlayerRemoving` annule l'échange avant la sauvegarde de départ ; l'exécution étant atomique, un départ pendant l'exécution n'est pas possible.
- Client : panneau à deux colonnes « Toi / Lui », carte d'objet (icône, nom, rareté, taille, mutation, revenu/s, temps d'éclosion, valeur de vente), indicateurs « confirmé » des deux joueurs, bouton « Confirmer » désactivé 3 s après chaque changement, « Annuler ». Ouverture par une invite « Échanger » (touche T, sur le modèle de la touche G des duels, `Client.client.lua:~3093`).
### 4.4 Anti-abus et anti-duplication
- Duplication : objets retirés puis posés dans la même section ; verrou `s.trade` ; identifiant d'échange à usage unique.
- Arnaque : valeur et propriétés **calculées par le serveur** (jamais envoyées par le client), mutation et taille visibles, remise à zéro des confirmations à chaque changement (la version fait partie du message), délai de 3 s, 2e confirmation « Es-tu sûr ? » si l'objet reçu vaut moins de 50 % de l'objet donné.
- Collusion / commerce de comptes : `Config.TRADE = { perDay = 8, perPairPerDay = 2, minAccountAgeDays = 7, minPlayMinutes = 60, maxTier = 8 (jamais Exclusif / Divin, comme `FORBIDDEN_GIFT_TIERS`), cooldown 30 s }` ; pas d'échange avec soi-même (même `UserId`) ; historique `d.trades` (20 derniers : date, partenaire, objets) ; télémétrie `trade_done`, `trade_cancel`.
- Les œufs échangés gardent leur minuterie, `rv = true` (non indemnisés), `og = "t"` (la vitrine ne compte pas un objet échangé comme « gagné en jouant ») ; un pet échangé n'incrémente pas `hatch`.
### 4.5 Questions à trancher avec l'utilisateur
Échange avec un joueur sous protection débutant (proposé : permis) ; objets permis (pets et œufs, pas de pièces ni de Robux) ; place libre exigée des deux côtés (l'échange 1 contre 1 ne change pas le nombre d'objets).
### 4.6 Tests
Pur : toutes les transitions de `Trade.lua`, version remise à zéro, expiration, plafonds. Runtime factice : 2 joueurs, échange réussi, annulation, déconnexion en cours, double `tradeAccept`, vente pendant l'échange, plafond par paire, demandes croisées A->B et B->A, horloge figée (cf. §1). Fichiers : `Trade.lua`, `TradeSys.lua`, `Main.server.lua` (actions + garde du dispatcher), `Client.client.lua`, `Config.lua` (`TRADE`), `Data.lua` (`trades`, `settings.tradeOff`, version de profil), `Telemetry.lua`, `LOT15_SECURITE.md`, `tests/trade.luau`. **P2** (gros chantier, après P1).

---------------------------------------------------------------------------------------------------

## 5. PROTECTIONS DE BASE (P2) et équité de position

### 5.1 État du vol [CODE]
Le vol entre joueurs est **déterministe** (pas de probabilité) : `Main:1495-1530` refuse si débutant (15 min et maison < niveau 3, `Config.NEWBIE`), porte fermée, bouclier d'œuf, `graceUntil`, distance > 20.
- Porte : `lockDoor` (`Main:2768`) : durée `Config.lockSeconds(niveau)` = 20 à 60 s, recharge 60 s ; la « barrière » est visuelle seulement (`setDoorBarrier`, `CanCollide=false`).
- Bouclier d'œuf : `Rules.shieldTime(up.lock)` = 20 + 10 x niveau de Verrou (6 max) ; x2 avec le pass VIP (`Config.VIP_SHIELD_MUL`) ; +10 s au château doré. Le pass VIP double donc la protection : avantage payant à documenter et plafonner.
- Maison : `BASE_LEVELS2` (`Config.lua:2425`) : alarme au niveau 3 (notification, 12 s de délai), chien de garde au niveau 5 (intrus ralenti x0,7 pendant 3 s, délai 20 s) ; **aucun des deux ne bloque le vol** (`Config.INTRUDER`, `onIntrusion`, `Main:~1648`).
- Corbeau : jetons, 3 par jour, délai victime 1200 s, bouclier post-vol 300 s, option « bloquer les corbeaux des amis ». Aucun objet de base ne le contre.
- `Guard.lua` et `Traps.lua` n'existent que pour les domaines de Gus, Mara, Zed et le château : **aucun piège ni garde ne s'installe dans une base de joueur**.
### 5.2 Système d'achat de protections (conception)
Données `Config.DEFENSE` + module pur `Defense.lua` ; achat en pièces uniquement, identique pour tous, effets chiffrés **déterministes** (pas de tirage, ce qui évite aussi toute question de hasard payant) :

| Objet | Niveaux | Effet chiffré | Prix indicatif (pièces) | Remarque |
|---|---|---|---|---|
| Clôture / mur bas | 1-3 | allonge de 15 / 30 / 45 % la durée de tenue du vol sur les pads | 400 x 4^n | collision réelle, une ouverture côté place |
| Porte renforcée | 1-3 | porte fermée +10 / 20 / 30 s, recharge -10 / -15 / -20 s | 600 x 4^n | remplace la barrière lumineuse par une vraie porte |
| Alarme | 1-3 | notification + sirène à 1 / 2 / 3 portées ; nom de l'intrus affiché 10 s | 300 x 3^n | délai 12 s conservé |
| Garde (chien) | 1-3 | intrus ralenti x0,8 / 0,7 / 0,6 pendant 3 s | 900 x 4^n | généralise le chien du niveau 5 |
| Piège à boue | 1-2 | boue (`Traps.mudMul`) à l'entrée | 500 x 3^n | réutilise `Traps.lua` |
| Verrou d'œuf (existe) | 1-6 | bouclier +10 s par niveau | `UPGRADES.lock` | à regrouper dans le même menu |

Installation : emplacements fixes (`Config.baseExtent` : bords, coins, porte) posés par `Builder.defense(plot, state)` d'après `d.defense = { fence, door, alarm, guard, mud }` ; reconstruits à chaque montée de maison (`Builder.baseUpgrade`) ; budget de Parts plafonné (+40 par base, dans `decoBudgetParts`). Serveur : `actions.defenseBuy {key}` valide prix, niveau suivant, plafond selon le niveau de maison (la maison reste la protection « de base » : son niveau limite les niveaux achetables), sauvegarde avant octroi. Équilibrage identique pour tous : effets fonction de `d.defense`, du niveau de maison et du pass VIP (à ramener de x2 à x1,5).
Risques : vol rendu impossible (plafond : -60 % de vitesse de vol cumulé et bouclier total <= 3 min) ; pay-to-win (pièces seulement) ; le corbeau ignore murs et porte (prévoir une alarme anti-corbeau). Tests : effets purs, plafonds, achat sans pièces, persistance, budget de Parts. Fichiers : `Defense.lua`, `Config.lua`, `Builder.lua` (`Builder.defense`, `baseUpgrade`), `Main.server.lua` (vol 1495-1530, `lockDoor`, `onIntrusion`), `Data.lua`, `Client.client.lua` (menu Base). P2.

### 5.3 Distances de chaque base aux zones (script Python/lupa sur `Config.Map2` et `Config.TERR`)
Distance centre à centre, puis entre parenthèses : bord de base (26 studs du centre) moins rayon de la zone ; négatif = chevauche. Gus a deux territoires (NO, SO). Zones circulaires de rayon `r`.

| Base (x, z) | Enclos sauvage (r 12) | Gus NO (r 40) | Gus SO (r 40) | Mara (r 42) | Zed (r 38) | Arène (r 42) | Porte du château | Kiosque | Grand Œuf (r 22) |
|---|---|---|---|---|---|---|---|---|---|
| B1 (0, -140) | **83 (45)** | 112 (46) | 246 (180) | 236 (168) | 267 (203) | 404 (336) | 303 | 163 | 139 (91) |
| B2 (-205, -45) | 286 (248) | **115 (49)** | **147 (81)** | 316 (248) | 486 (422) | 218 (150) | 524 | 229 | 276 (228) |
| B3 (200, -45) | **139 (101)** | 297 (231) | 342 (276) | 170 (102) | **141 (77)** | 510 (442) | **172** | 198 | 132 (84) |
| B4 (-30, 165) | 290 (252) | 253 (187) | **127 (61)** | 143 (75) | 446 (382) | 235 (167) | 481 | 150 | 210 (162) |
| B5 (175, 135) | 260 (222) | 345 (279) | 301 (235) | **105 (37)** | 318 (254) | 441 (373) | 344 | 197 | 187 (139) |

Constats [CODE, calculés ; à vol d'oiseau] :
- **B1 est la seule base à moins de 85 studs de l'enclos sauvage** (83) : œufs Communs (poids 100 % rareté 1) + Gus NO à 112 : avantage de débutant, justifié si B1 est la base d'accueil, injustifié si l'attribution est aléatoire.
- **B3 est la seule base proche de Zed (141) et de la porte du château (172)** : accès le plus rapide aux œufs les plus rares (poids de Zed : Secret 0,5 %, Divin 0,1 %). Mara à 170.
- **B5 est la plus proche de Mara : 105 centre à centre, 37 studs seulement entre le bord de la base et le bord du territoire** ; son trajet vers la place est le plus long (221).
- B2 n'est proche que de Gus (NO 115, SO 147) et de l'arène (218) : base « douce » sans accès aux raretés.
- B4 : Gus SO 127 et Mara 143 : équilibrée.
- Bases les plus proches entre elles : B3-B5 (182), B4-B5 (207) ; B2 est à 405 de B3.
- Aucune base ne chevauche un territoire ; le plus serré est B5 / Mara (+37).
Recommandation : (1) documenter les profils (B1 = enclos, B3 = Zed, B5 = Mara, B2 = Gus, B4 = Gus + Mara) et attribuer les bases par rotation ; (2) si l'équité compte : déplacer B5 d'environ 15 studs au sud-est ou ramener `Config.TERR.mara.r` de 42 à 38 ; (3) ajouter un 2e petit enclos sauvage près de B3/B5 ou allonger la réapparition de celui de B1. Temps de marche réels à mesurer en jeu [STUDIO]. Maison et protection : §13.

---------------------------------------------------------------------------------------------------

## 6. MUTATIONS PAR ESPÈCE (P3)

### 6.1 État [CODE]
`Config.MUTS` (`Config.lua:224`) : « » x1 poids 81,9 ; Doré x2 (9) ; Néon x3 (5) ; Arc-en-ciel x5 (2,6) ; Alien x10 (1,4) ; Céleste x20 (0,1, `aura=true` **non consommé** par `Builder`). Il n'existe pas de « Néo doré » : probablement Néon ou Doré.
Tirage : `Rules.rollPet` (`Rules.lua:105`) : `R.wpick(R.mutWeights(alienBoost))` **indépendant de l'espèce** ; événement « Biome Alien » x5 sur Alien (`Rules.lua:82-90`).
Effets visuels : `Builder.mutateModel` (`Builder.lua:506`) : teinte unique + reflet 0,15 + une particule (`mutationParticles`, `Builder.lua:478`) ; Arc-en-ciel = particules multicolores mais corps teinté rose fixe (`col = mut.color or rgb(255,120,220)`) ; Céleste sans aura. Revenu et vente multiplient `MUTS[m].mult` (`Config.lua:379`).
Dépendances à tenir : `Odds.lua` (compteur « 1 sur N » : `p_ref` utilise la somme des poids de mutation), `Reveal.lua` (affichage = tirage réel), `Config.petName`, dex (`d.dex[k].b`), `Evolution` (interdit Arc-en-ciel et au-delà).
### 6.2 Table de compatibilité proposée
Ajouter à chaque espèce de `Bestiary` (78) un champ `mutFamily` ; `Config.MUT_COMPAT[famille]` = mutations permises :

| Famille (exemples) | Doré | Néon | Arc-en-ciel | Alien | Céleste |
|---|---|---|---|---|---|
| Animal terrestre (Hamster, Lapin, Chat, Chien, Lion...) | oui | oui | oui | non | rareté >= 5 seulement |
| Aquatique (Grenouille, Canard, Kraken, Calmar) | oui | oui | oui | oui | non |
| Ailé / ciel (Poussin, Hibou, Wyrm astral) | oui | oui | oui | non | oui |
| Dragon / reptile (Dragon, T-Rex) | oui | oui | non | non | oui |
| Cosmique (Alien, Calmar stellaire) | oui | oui | non | oui | oui |

Tirage : filtrer les poids selon la compatibilité, la mutation « » absorbe le reste pour que **la probabilité totale de mutation** de chaque espèce reste identique (équité). `Odds.forPet` et `Reveal` doivent utiliser la même fonction `Rules.mutWeightsFor(p)`.
### 6.3 Effets visuels propres
Doré : métal doré, reflet 0,35, étincelles dorées lentes ; Néon : Material Neon sur les motifs seulement + lueur bleue (1 `PointLight`) ; Arc-en-ciel : teinte animée côté client (une pièce) au lieu du rose fixe ; Alien : peau verte + yeux Neon, sans particules ; Céleste : halo fin + aura (flag `aura` déjà prévu). Règles actuelles à garder : aucune Part ajoutée, un seul émetteur par pet, coupé au-delà de 150 studs (`Culling`).
### 6.4 Tests
Table complète (78 x 5), probabilité totale de mutation par espèce constante (tolérance 1e-9), aucune espèce sans mutation permise, compteur `Odds` cohérent avec `rollPet` (échantillon 1e6), profils existants conservés (un pet déjà muté incompatible est gardé ; seuls les tirages futurs sont filtrés). Fichiers : `Config.lua`, `Bestiary.lua`, `Rules.lua`, `Odds.lua`, `Reveal.lua`, `Builder.lua`, `Assets.lua`.

---------------------------------------------------------------------------------------------------

## 7. TAILLES (P3)

### 7.1 État [CODE]
`Config.SIZES` (`Config.lua:216`) : Mini x0,8 (poids 20, échelle 0,8), Normal 1 (62), Grand x1,5 (14, échelle 1,25), Géant x2,5 (3,5, échelle 1,6), Colossal x5 (0,5, échelle 2,1). **« Minuscule » n'existe pas.**
Application : `Config.petTargetHeight(tier, scale)` (`Config.lua:1057`) = `min((1,7 + 0,8 x (r-1)/9) x scale, petHard = 3,4)` ; `AssetsMod.fitHeight` met le modèle Blender à cette hauteur (échelle UNIFORME, vérification +-10 %) ; pets du monde sans collision (`CanCollide=false`) ; animations propres au modèle.
Hauteurs calculées par la formule (studs) :

| Taille | rareté 1 | rareté 5 | rareté 10 |
|---|---|---|---|
| Mini | 1,36 | 1,68 | 2,00 |
| Normal | 1,70 | 2,10 | 2,50 |
| Grand | 2,13 | 2,63 | 3,13 |
| Géant | 2,72 | 3,36 | **3,40 (plafond)** |
| Colossal | **3,40** | **3,40** | **3,40** |

Constat : Colossal vaut toujours 3,4 quel que soit l'animal ; Géant = Colossal dès la rareté 6 ; une souris Colossal égale un dragon Colossal. Un joueur mesure 5 studs (`targetHeights.player`) : 3,4 = 68 %. Les espèces larges (Dragon, Kraken, Wyrm : ailes, tentacules) peuvent dépasser en largeur : la hauteur seule ne les borne pas [STUDIO : mesurer].
### 7.2 Proposition
- Ajouter « Minuscule » (revenu x0,6, échelle 0,6, poids 8 pris sur Normal) ou renommer Mini ; à confirmer.
- Plafond **par espèce** : `Config.PET_HEIGHT_CAP[espèce]` (défaut 3,4 ; Dragon, Wyrm, Kraken 3,0) et empreinte horizontale plafonnée à 4 studs (`GetBoundingBox` : réduire l'échelle si X ou Z > cap).
- Échelles : Mini 0,75, Normal 1, Grand 1,2, Géant 1,45, Colossal 1,7 ; `petHard = 4,2` borné par le plafond de l'espèce ; Colossal au moins 10 % plus grand que Géant (test).
- Pose : le pivot est déjà au bas de la boîte (VAGUE 1) : l'échelle uniforme ne fait pas flotter. Collisions : aucune pour les pets du monde ; vérifier que les suiveurs sont sans collision (`rebuildFollowers`). Animations : les décalages en studs fixes d'`Animations.client.lua` sont à multiplier par l'échelle [STUDIO].
Tests : monotonie par taille et par espèce, plafond par espèce, Colossal/Géant >= 1,1 sur 78 espèces, empreinte <= 4 (boîtes factices). Fichiers : `Config.lua` (SIZES, `petTargetHeight`), `Builder.lua` (`customPet`), `Assets.lua` (`fitHeight`), `BattleLayout.lua` (`modelHeight` borne déjà 0,8 à 1,4), `Odds.lua` si les poids changent (les compteurs « 1 sur N » déjà figés dans `slot.o` restent fixes : `ODDS.version`).

---------------------------------------------------------------------------------------------------

## 8. ARÈNE (P3)

### 8.1 État [CODE]
`Config.Map2.arena = { x=-265, z=165, r=42, sand=28, entry={-235,135} }` : colisée de 84 studs de diamètre au sud-ouest ; entrée au nord-est à 42 studs du centre.
Procédural (`Scenery.arena`, `Scenery.lua:684`) : sable (cylindre rayon 28), gradins `ArenaSteps` (12 segments, rayon 31), mur `ArenaWall` (16 segments, rayon 40, hauteur 9) avec **une brèche d'environ 2 segments** devant l'entrée, panneau « ⚔️ ARÈNE DES PETS ». Modèle Blender `arena_colosseum` (`DecorData.lua:79`, 70,8 x 21 x 70,8) posé par `Decor.anchorArena` (`y0=0,3`, masque `ArenaWall / ArenaSteps`).
Accès : aucun contrôle ; tour, PNJ et classé n'exigent **aucune présence** (le bouton ⚔️ est un bouton d'écran) ; seuls les duels placent les joueurs sur le sable (`D.place`, `Main:~3880`, ±`sandOffset`), spectateurs dans `spectatorRange`. Chemin pavé `Arena` depuis la place (`Map2.paths`), portail « Arène » (`TRAVEL2`: to -225,135).
### 8.2 Plan de refonte
- Réduire : r 42 -> 30, sable 28 -> 18 ; **une seule porte** (arche + 2 piliers, 8 studs de large), entrée et sortie par la même arche.
- Limites : murs collisionnés sur 360° sauf l'arche ; plafond invisible à 30 studs ; `SpawnGuard` ramène à l'arche en cas de chute.
- Circulation : flèches au sol, bancs et gradins hors passage ; `Map2.paths.Arena` ajusté à la nouvelle arche.
- Accès contrôlé : invite « Entrer dans l'arène » à l'arche ; `towerStart` vérifie la distance à `entry` côté serveur (rejet au-delà de ~60 studs, avec message) ; duels et classé en direct placent les joueurs sur le sable ; spectateurs derrière une ligne.
- Impacts : `Config.lightingZoneAt` (rayon 70), `MapGeo.travelSpots`, `Duel` (`sandOffset`), `BattleScene` (`arena = {x,z,side}`), `Decor.anchorArena`, modèle Blender à dimensions figées (à redimensionner ou refaire).
Tests : `MapGeo` (aucune poche, chemin jusqu'à l'arche), budget de Parts, rejet de `towerStart` à 100 studs. Fichiers : `Config.lua` (Map2.arena), `Scenery.lua`, `Decor.lua`, `DecorData.lua`, `MapGeo.lua`, `Main.server.lua` (towerStart, duels), `BattleLayout.lua`. Dépend de §1. Risque : joueur hors arène qui ne peut plus combattre : garder le portail comme repli.

---------------------------------------------------------------------------------------------------

## 9. CLASSEMENT / CATÉGORIES DES PETS POUR LE COMBAT (P3)

### 9.1 Données disponibles [CODE]
`Battle.STATS[rareté]` (pv, attaque, vitesse ; puissance = pv + 3 x atq + 2 x vit, croissance >= x1,25 entre raretés) ; `Battle.PROFILES` : équilibré (x1), tank (1,05), attaquant (1,06), rapide (0,94) ; type (9 types, triangles `BEATS`) ; compétence par espèce (`SKILLS` : strike, drain, heal, guard, stun, focus, freeze, chain, bulwark) ; niveau de pet (`PetXp`, max 20, `LEVEL_STEP` 1,5 %) ; forme 2 (x1,10) ; taille et mutation n'affectent **pas** le combat. Le panneau actuel n'affiche que « type + emoji + nom » (`BattleUi.lua:~250`).
### 9.2 Conception d'un écran « Mes combattants »
- Tri et filtres : puissance, rareté, type, profil, niveau.
- Ligne : nom, **rang de puissance** en texte et en pastilles (« Puissance 1 240, rang B », 5 pastilles pleines ou vides), pv / atq / vit en trois mini-barres avec valeurs numériques, icône du type + nom du type, icône du profil (bouclier = tank, épée = attaquant, éclair = rapide, balance = équilibré), nom du spécial et son effet en 6 mots, niveau + barre d'XP. Jamais l'information par la couleur seule.
- Catégories : Tanks, Attaquants, Rapides, Équilibrés ; rôles Soutien (heal, guard) et Contrôle (stun, freeze).
- Composition : alerte si 3 pets du même type, indicateur d'avantage contre l'étage (`BattleUi.advantage`), bouton « Meilleure équipe » (calcul serveur par puissance).
Le serveur calcule `Battle.rank(unit)` (pur) ; le client affiche. Tests : classement stable, rang monotone en puissance, contraste >= 4,5, 78 espèces x 4 profils. Fichiers : `Battle.lua`, `BattleUi.lua`, `BattleLayout.lua`, `Config.lua` (icônes). Lié à §1 (la liste actuelle n'est pas défilante).

---------------------------------------------------------------------------------------------------

## 10. PROGRESSION EN 6 ÉTAPES (P3)

### 10.1 État [CODE]
Trois mécanismes superposés :
1. **Onboarding lot 17** (`Onboarding.lua`, 5 étapes serveur : gift, hatch, income, house niv. 2, arena) : validation par événements serveur, indice après 45 s, `Passer` (`onbSkip`) ; seuls les profils neufs.
2. **Ancien guide `ONBOARD2`** (`Config.onboarding`, `Config.lua:1330`, 4 étapes : œuf, tapis, base, enclos sauvage), encore utilisé quand `state.onb` est nul (`Client.client.lua:1839-1857`).
3. **`Config.TUTORIAL`** (objectifs par statistiques), quêtes du jour et de la semaine, histoire (`claimStory`), énigme de la Mère Poule (`HenQuest`), calendrier, série de 7 jours.
Aucun lien entre eux ; l'étape 5 de l'onboarding dépend de `towerStart` (§1) ; rien n'enseigne la vente, la collection ni les protections.
### 10.2 Reconstruction proposée
Séquence `Config.PROGRESS` en 6 étapes, une seule active, validée par le SERVEUR, jamais sautée (sauf `Passer` global) :

| N° | Étape | Objectif | Déclencheur serveur | Récompense | Suivante |
|---|---|---|---|---|---|
| 1 | Découverte | rejoindre sa base, ouvrir le menu | `tick` base (existe) + `menuOpen` | œuf offert (existe) | Premiers animaux |
| 2 | Premiers animaux | éclore 1 œuf, voir le pet | `hatched >= 1` | 100 pièces + 1 plume | Économie |
| 3 | Économie | gagner 50 pièces, vendre un doublon, acheter un œuf | `earn`, `sell`, `buyEgg` | 300 pièces | Développement |
| 4 | Développement | maison niveau 2, 1 amélioration achetée | `level`, `buyUp` | œuf Commun doré | Exploration |
| 5 | Exploration | chiper 1 œuf à l'enclos sauvage, ouvrir le kiosque | `steal`, `kioskOpen` | parchemin | Combat |
| 6 | Combat | composer l'équipe, lancer l'étage 1, gagner | `towerStart` accepté puis victoire (`battleFinish`) | 3 cartes + titre | fin |

Pour chaque étape : objectif lisible, 1 à 3 actions avec progression `n/N`, récompense affichée, « prochaine étape » en fin ; **indice contextuel** si bloqué depuis 45 s (existe) avec flèche et texte propre à la cause (pas assez de pièces, base pleine) ; **mini-cinématique** (3 à 4 s, `CinematicKit`, sous-titre, sautable) aux passages 2->3 (marché), 4->5 (carte), 5->6 (arène) ; reprise exacte après déconnexion (`onb.at`, `Onboarding.resume` existe).
Implémentation : étendre `Onboarding.lua` à 6 étapes (tableau `kind` + `need`) plutôt que créer un 4e système ; retirer `ONBOARD2` et `TUTORIAL` de l'affichage (laisser lisibles les anciens profils) ; migration : `onb.step > 5` = terminé. Tests : machine à états (ordre, pas de saut, événement hors étape ignoré, reprise), e2e dans le runtime factice (`tests/onboarding.luau` à étendre). Fichiers : `Onboarding.lua`, `Config.lua`, `Main.server.lua` (`L15.onb` appelé dans sell, buyEgg, buyUp, kiosque), `Client.client.lua` (HUD ~1830-1860), `Cinematics.client.lua`. Dépend de §1 (étape 6), §3 (étape 3), §11.

---------------------------------------------------------------------------------------------------

## 11. CINÉMATIQUE DE PRÉSENTATION (P3)

### 11.1 État [CODE]
`Cinema.lua` (pur : séquences de plans, lecteur, skip, reprise, file) ; `CinematicKit.lua` ; `Cinematics.client.lua` (caméra + légende centrale `TextLabel`, position 0,5/0,5). `Config.CINE` : **`intro`** (4 plans : Grand Nid, Mère Poule, Gus, base ; légendes d'histoire), **`tutorial`** (3 plans), `firstZone`, `firstRare` ; ancres limitées à `arena` (= le Grand Nid, pas l'arène de combat), `hen`, `rival1-3`, `base`, `pad` (`Config.CINE_ANCHORS`, `Config.lua:1551`). Non bloquant (le joueur garde le contrôle), skip bouton / Entrée / B, caméra toujours restituée. Légende non ancrée à un panneau.
Manques : aucun plan sur le kiosque, la boutique, la vente, l'arène de combat, la maison, les améliorations ; pas de circuit guidé.
### 11.2 Plan : visite en 10 lieux (~40 s, sautable, une fois, rejouable depuis Plus)

| # | Lieu | Ancre | Légende courte (<= 70 car.) | Durée |
|---|---|---|---|---|
| 1 | Ta base | `base` | « Ta base : tes œufs éclosent ici. » | 4 s |
| 2 | La maison | `base` | « Améliore la maison : plus de place, plus de protection. » | 4 s |
| 3 | Enclos / pets | `pad` | « Tes pets gagnent des pièces pour toi. » | 4 s |
| 4 | Les œufs | tapis ou étal d'œufs | « Achète des œufs avec des pièces. » | 4 s |
| 5 | La vente | point Vente (§3) | « Vends ce que tu ne veux plus. » | 3 s |
| 6 | La boutique | `Map2.stalls[1]` | « La boutique : œufs et bonus. » | 4 s |
| 7 | Le kiosque | `KioskData.CENTER` | « Le kiosque : probabilités, calendrier, classement. » | 4 s |
| 8 | L'arène | `Map2.arena.entry` | « L'arène : combats et duels. » | 4 s |
| 9 | Zones extérieures | enclos sauvage, Gus | « Dehors, des œufs sauvages… et des gardiens. » | 4 s |
| 10 | Améliorations | HUD | « Améliore vitesse, vol et incubation. » | 4 s |

Technique : nouvelle séquence `tour` dans `Config.CINE` avec ancres ajoutées (`kiosk`, `arenaGate`, `stall`, `wild`, `sell`) ; **légendes ancrées** : BillboardGui posé sur le panneau réel quand il existe (`h.sign` : « 🥚 Boutique d'œufs », « ⚔️ ARÈNE DES PETS »), sinon légende basse ; **caméra jamais à travers les murs** : chaque plan est validé par `Raycast` de la cible vers la caméra (si obstruction, avancer de 1 stud, 8 essais, sinon plan sauté) et, hors ligne, par un test pur d'après `MapGeo` (aucune position de caméra dans une boîte solide). Tests : durées, ancres existantes, skip à tout instant, caméra restituée. Fichiers : `Config.lua` (`CINE`, `CINE_ANCHORS`), `Cinematics.client.lua`, `Builder.lua` (ancres). Sert aussi aux mini-cinématiques de §10.

---------------------------------------------------------------------------------------------------

## 12. ÉLÉMENTS À SUPPRIMER (P2)

### 12.1 « Le tapis au milieu avec les œufs »
Candidat principal : **le tapis roulant central du marché** [CODE] : `Map2.belt = {x0=-22, x1=38, z=0, width=8, height=2, bin={42,0}}` (centre de la place, devant la halle), procédural (`CentralBelt`, `BeltRail`, `BeltMark`) ou modèle Blender `conveyor_belt` + `conveyor_end` (`DecorData.lua:83-84`, masque les pièces procédurales ; désactivable par `Config.Assets.decorOff.conveyor_belt`). Logique serveur : `Belt.lua`, `beltSt`, `beltStep` à 10 Hz, un `ProximityPrompt` par œuf, achat par réservation atomique (`Main:2489-2700`).
Autres candidats : (b) **tapis privé** (« un petit tapis au milieu de ta base », pass PrivateBelt, `Config.BELT.private`, `Main:1432`) ; (c) « Tapis puissant » = piste d'entraînement `Map2.track`. **À confirmer avec l'utilisateur.**
Utilité et dépendances du tapis central :
- seul achat en pièces des œufs Mythique et Cosmique (`buyEgg` refuse au-dessus de `SHOP_MAX_TIER`, `Main:~2849`) ; probabilités `Config.BELT.weights` alignées sur `Config.ODDS.REF` (Odds, kiosque, compteur « 1 sur N ») ;
- œuf de bienvenue (`Belt.welcome`, `Main:2666`), état `s.welcome` lu par `Config.onboarding` (ancien guide, étape 2) ;
- `Config.BELT` : 27 références dans `Main`, 3 dans `Builder`, 2 dans `Decor`, 3 dans `Client` ; week-end chanceux (`beltSeconds`), tapis doré (produit Robux `golden`), télémétrie, vitrine `og`.
Recommandation : **ne pas supprimer sans remplacement.** Option A : retirer seulement le décor 3D et garder la logique sous forme de « Comptoir des œufs » (étal + panneau d'offres) ; option B : trois présentoirs fixes (mêmes poids, rotation toutes les 30 s). Dans les deux cas : `decorOff.conveyor_belt = true`, retirer `Map2.belt` des exclusions (`MapGeo`, `Decor.anchorBelt`), mettre à jour `ONBOARD2` et `Belt.positionX`, conserver `Config.BELT.weights`. Tests à adapter : tapis (`tests/run.luau`), `kiosk`, `onboarding`, `decor`.
Si c'est le tapis privé (b) : sans risque économique, mais le pass est déjà vendu en Robux : prévoir une compensation (œuf quotidien équivalent).
### 12.2 « La boule de cristal au milieu »
Aucun objet nommé « cristal » sur la place. Candidats [CODE] : (1) **la lueur du kiosque** (`Kiosk.lua:274` : balle Neon 1,7 studs + `PointLight` portée 22, au centre `KioskData.CENTER` = (14, 22) ; plus la balle `Pointe` métal doré au sommet, `Kiosk.lua:273`) ; (2) **`HallDomeTop`** (balle métal, `Scenery.lua:593`) au sommet de la halle (-40, 0) ; (3) **le Grand Œuf** `bigEgg` (70, -20, h 16). Aucune sphère propre à Mara trouvée.
Utilité : (1) repère lumineux et pièce taguée `D.LIGHT_PART` (ambiance `kiosk_ambience`) : remplaçable par une lanterne ; (3) cœur de l'énigme de la Mère Poule (`HenQuest`, runes) : à ne pas supprimer. **Recommandation : demander une capture** ; par défaut retirer uniquement la balle Neon du kiosque (garder la `PointLight`). Fichiers : `Kiosk.lua`, `tests/kiosk.luau`.

---------------------------------------------------------------------------------------------------

## 13. MAISONS ENTRANTES (P3, gros chantier)

### 13.1 État [CODE]
Maison évolutive de 8 niveaux (`BASE_LEVELS2`), modèle Blender `house.lN` ou repli procédural (`proceduralHouse`, `Builder.lua:~1313`, 14 à 30 Parts) ; plafond `houseBudgetPerBase = 160` Parts. VAGUE 1 : murs invisibles au fond et sur les côtés, **avant ouvert** (`Builder.houseColliders`, `Builder.lua:1306`) ; porte `HouseDoor` décorative (bloc 2,6 x 3,2 x 0,3, sans collision utile). Un décor intérieur existe (`HouseDecor`, 24 modèles, `HouseDecorData`) mais **n'est pas atteignable** : volume plein. Aucun intérieur modélisé, aucune porte fonctionnelle.
### 13.2 Plan technique
- **Même place, aucun téléport** : l'intérieur est une géométrie ordinaire creuse dans le même monde (aucun changement de lieu). Pour rester dans le budget : coque de 4 murs + toit + plancher (6 à 10 Parts) ; porte = brèche de 4 x 6 studs avec un battant dont l'état (ouvert / fermé, collision) est décidé par le serveur ; `houseColliders` remplacé par les vraies collisions de la coque.
- Un étage au début ; l'intérieur du niveau n utilise `HouseDecorData.LEVELS[n]` (pose idempotente `HouseDecor.apply`, déjà écrite).
- **Budget Parts** : coque 8 + 4 fenêtres + 12 meubles par niveau (plafond 160, `HouseDecor` annonce `budget(n)`) ; meubles coupés au-delà de 80 studs (`Culling`) ; les modèles Blender doivent être refaits creux (demande à ajouter à `BLENDER_REQUESTS.md`).
- **Lien avec la protection** : la porte réelle remplace la barrière lumineuse (`setDoorBarrier`) : fermée = collision ; alarme (niveau 3) et chien (niveau 5) déclenchés à la porte ; intérieur interdit aux non-propriétaires (groupe de collision ou porte verrouillée) ; un coffre intérieur (pièces, œufs rares) serait un nouveau type de pad non volable (à valider).
- Risques : joueur bloqué (sortie d'urgence, `SpawnGuard`), caméra dans les couloirs (`DevCameraOcclusionMode`), performance (lumières : `maxPointLights = 4`), pets suiveurs coincés, animation de montée de niveau 4,5 s (`Builder.baseUpgrade`), `tests/monde.luau`.
Tests : pas de poche (`MapGeo.pockets` appliqué à l'intérieur), budget par niveau, porte ouvrable à 6 studs. Fichiers : `Builder.lua`, `HouseDecor.lua`, `HouseDecorData.lua`, `Config.lua`, `Main.server.lua` (porte), `BLENDER_REQUESTS.md`. Après §5 (la porte porte la protection). **Rien ne se valide sans Studio.**

---------------------------------------------------------------------------------------------------

## 14. INTERFACE ET ICÔNES (P3)

### 14.1 Inventaire des emojis (script sur `StarterPlayerScripts` et `ReplicatedStorage`)
801 occurrences, 206 symboles distincts : `Client.client.lua` 264, `Config.lua` 201 (textes et données), `Bestiary.lua` 78 (un emoji par espèce, dex et combat), `BattleUi.lua` 55, `TypeFx.lua` 16, `HenUi.lua` 15, `BattleIntro.lua` 13, `BattleLayout.lua` 12, `Calendar.lua` 12, `EvolveLayout.lua` 12. Les plus fréquents : 🥚 36, 🪙 31, ✨ 28, ⚔️ 25, 🏆 21, 🔒 21, ✅ 19, 🏠 18, 🔥 15, 📜 14, ⭐ 13, 🎁 12, 📅 12, 🎲 12, 🛡 8. Les polices rendent certains emojis différemment (déjà constaté : ♻ retiré, `CHANGELOG.md:615`).
### 14.2 Icônes disponibles (`Config.ICONS`, lot 27, 42 Decals)
`egg_r1..r10` (10) ; `r_boost_revenu, r_boost_vitesse, r_cadeau, r_calendrier, r_coffre, r_coins_l/m/s, r_cosmetique_traine, r_jeton_combat, r_mystere, r_parchemin_xp, r_plume, r_potion_chance, r_titre` (15) ; `type_ciel/eau/feu/foudre/glace/lumiere/ombre/plante/terre` (9) ; `ui_bouclier, ui_cadenas, ui_coeur, ui_epee, ui_etoile, ui_pastille_rouge, ui_trophee, ui_victoire_defaite` (8). Mécanisme : le serveur charge les Decals (InsertService sous pcall) et publie l'URL en attribut de `ReplicatedStorage.Icons` ; `L10.iconUrl` n'accepte que ces clés ; repli `Config.ICON_FALLBACK` (emoji). Seuls récompenses, éclosion, types et quelques éléments de combat les utilisent ; le reste est en emojis.
### 14.3 Plan de remplacement
1. Étendre `Config.ICONS` + `ICON_FALLBACK` (même clé, emoji de repli conservé) ; fonction unique `UiIcon.make(parent, key, size)` (ImageLabel si l'URL existe, sinon emoji) pour remplacer progressivement les 264 emplacements du client, écran par écran (menus, boutique, collection, calendrier d'abord).
2. Génération : PIL (Python) ou Blender en script ; PNG 256 x 256 transparent, style de `publication/art` (contour sombre, aplat, ombre douce), un fichier par clé dans `roblox/icons/`. **Téléversement** : par l'utilisateur dans Creator Hub, ou par clé Open Cloud (Assets API, type Decal) : aucun accès au compte ici, donc la tâche va dans `A_FAIRE_UTILISATEUR.md`. Modération Roblox : délai d'approbation ; chaque icône garde son repli emoji.
3. Liste des icônes à créer (en plus des 42), environ 100 :
   - Économie : `ui_argent`, `ui_argent_pile`, `ui_robux`, `ui_gain_par_seconde`.
   - Navigation : `ui_boutique`, `ui_inventaire`, `ui_collection`, `ui_missions`, `ui_parametres`, `ui_menu`, `ui_fermer`, `ui_retour`, `ui_info`, `ui_aide`.
   - Animaux : `ui_pet`, `ui_pet_suivre`, `ui_equipe`, `ui_niveau`, `ui_evolution`, `ui_taille_mini`, `ui_taille_grand`, `ui_taille_geant`, `ui_taille_colossal`, `ui_mut_dore`, `ui_mut_neon`, `ui_mut_arcenciel`, `ui_mut_alien`, `ui_mut_celeste`.
   - Actions : `ui_vendre`, `ui_echanger`, `ui_acheter`, `ui_ameliorer`, `ui_voler`, `ui_porter`, `ui_eclore`, `ui_combattre`, `ui_fuir`, `ui_confirmer`, `ui_annuler`.
   - Améliorations : `up_emplacements`, `up_tapis`, `up_doigts`, `up_sac`, `up_incubateur`, `up_trefle`, `up_festin`, `up_verrou`.
   - Nourriture / bonus : `ui_festin`, `ui_bonus`.
   - Bâtiments et lieux : `bld_base`, `bld_maison_n1..n8` (8), `bld_arene`, `bld_kiosque`, `bld_marche`, `bld_chateau`, `bld_enclos`, `bld_lac`.
   - Progression : `ui_etape_1..6`, `ui_coche`, `ui_jalon`, `ui_rang_1..5`, `ui_serie`, `ui_calendrier_obtenu`, `ui_calendrier_manque`, `ui_calendrier_futur`.
   - Protections : `def_cloture`, `def_porte`, `def_alarme`, `def_garde`, `def_piege`, `def_bouclier_oeuf`.
   - Statuts : `ui_alerte`, `ui_sablier`, `ui_pastille_verte`, `ui_nouveau`.
   Ordre de livraison : (1) économie, navigation, actions, calendrier (utiles à §2, §3, §4) ; (2) protections, bâtiments (§5, §13) ; (3) mutations, tailles (§6, §7).
Tests : chaque clé a un repli, `Config.ICONS` n'accepte que des `rbxassetid` numériques, pas de doublon, `check.py` à étendre (toute clé utilisée dans le code est déclarée). Fichiers : `Config.lua` (ICONS / ICON_FALLBACK), `UiIcon.lua` (nouveau, client), `Client.client.lua`, `BattleUi.lua`, `HenUi.lua`, `EvolveUi.lua`, `tools/make_icons.py` (nouveau), `A_FAIRE_UTILISATEUR.md`.

---------------------------------------------------------------------------------------------------

## 15. SYNTHÈSE PAR PRIORITÉ ET CONFLITS DE FICHIERS

| Prio | # | Sujet | Fichiers principaux | Dépend de | Test auto |
|---|---|---|---|---|---|
| P1 | 1 | Combattre : cadence par action, envoi unique, messages | `Main.server.lua` (3374, 3440, 3738), `BattleUi.lua`, `tests/run.luau` | rien | oui (horloge figée) |
| P1 | 2 | Calendrier : réclamation directe, état, compte à rebours | `Client.client.lua` (1422-1520), `Calendar.lua`, `Main.server.lua` (3189-3365) | rien | oui |
| P2 | 3 | Vente : confirmation, nettoyage d'équipe, point de vente | `Main.server.lua` (2893-2950), `Client.client.lua`, `Sell.lua` | 1 | oui |
| P2 | 12 | Retrait du tapis et de la boule : décision, puis décor | `DecorData.lua`, `Decor.lua`, `Kiosk.lua`, `Config.lua`, `Onboarding`, tests tapis | confirmation utilisateur | oui |
| P2 | 4 | Échanges entre joueurs | `Trade.lua`, `TradeSys.lua`, `Main.server.lua`, `Client.client.lua`, `Data.lua` | 1, 3 | oui |
| P2 | 5 | Protections achetables, équité des positions | `Defense.lua`, `Builder.lua`, `Main.server.lua` (1495-1530, 2768), `Config.lua`, `Data.lua` | 13 (porte) | oui |
| P3 | 10 | Progression en 6 étapes | `Onboarding.lua`, `Config.lua`, `Main.server.lua`, `Client.client.lua` | 1, 3, 11 | oui |
| P3 | 9 | Classement des pets de combat | `Battle.lua`, `BattleUi.lua`, `BattleLayout.lua` | 1 | oui |
| P3 | 6 | Mutations par espèce | `Config.lua`, `Bestiary.lua`, `Rules.lua`, `Odds.lua`, `Reveal.lua`, `Builder.lua` | rien | oui |
| P3 | 7 | Tailles et plafonds | `Config.lua`, `Builder.lua`, `Assets.lua`, `Odds.lua` | 6 (poids) | oui |
| P3 | 8 | Arène plus petite, accès contrôlé | `Config.lua`, `Scenery.lua`, `Decor.lua`, `DecorData.lua`, `MapGeo.lua`, `Main.server.lua` | 1 | oui |
| P3 | 11 | Cinématique en 10 lieux | `Config.lua` (CINE), `Cinematics.client.lua`, `Builder.lua` | 3, 8, 12 | partiel |
| P3 | 13 | Maisons entrantes | `Builder.lua`, `HouseDecor*.lua`, modèles Blender | 5 | partiel |
| P3 | 14 | Icônes : `UiIcon` + ~100 images | `Config.lua`, `Client.client.lua`, `tools/make_icons.py` | rien | oui |
| P4 | 14b | Icônes de mutations et de tailles | idem | 6, 7 | non |

Conflits de fichiers à éviter en parallèle :
- `Main.server.lua` (6667 lignes ; **limite de 200 variables locales atteinte** : tout nouveau module se range dans `Lot7.*` / `L15.*`) : touché par 1, 2, 3, 4, 5, 8, 10, 12 : une seule personne à la fois, ou modules externes appelés par une ligne.
- `Client.client.lua` (3223 lignes) : 2, 3, 4, 5, 10, 14 ; découper par blocs (calendrier, collection, échange) avant de paralléliser.
- `Config.lua` (2915 lignes) : presque tous ; ajouter des blocs séparés (`Config.TRADE`, `Config.DEFENSE`, `Config.PROGRESS`) plutôt que modifier l'existant.
- `Builder.lua` : 5, 6, 7, 13 ; `Odds.lua` : 6, 7 ; `Decor*.lua` : 8, 12.
Ordre conseillé : 1, 2, 3, 12 (après réponse), 4, 5, 10, 9, 6 et 7, 8, 11, 13, 14.
Rappel de méthode (CLAUDE.md) : `git tag backup/...` avant chaque lot, `python3 roblox/tools/check.py` puis `build_place.py` après chaque changement, `A_FAIRE_UTILISATEUR.md` mis à jour (tests Studio, téléversement des icônes, décisions de §4.5 et §12).

## 16. Honnêteté : ce qui n'est pas vérifié
Rien n'a été exécuté dans Studio. Les causes de §1 et §2 sont établies par la lecture du code et du dispatcher ; leur effet réel (clic perdu, case hors écran) est à confirmer en jeu. Les distances de §5.3 sont à vol d'oiseau (script lupa sur `Config.Map2` / `Config.TERR`), pas des temps de marche. Les hauteurs de §7 viennent de la formule, pas de mesures sur les modèles. L'identité du « tapis au milieu » et de la « boule de cristal » (§12) est une hypothèse. Les budgets de Parts (§13) sont des estimations. Les tests proposés sont réalisables avec les lanceurs existants (`tests/run*.py`, runtime factice) mais n'ont pas été écrits.
