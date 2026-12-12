# AUDIT A2 : GAMEPLAY ET SYSTÈMES (lecture seule)

Branche claude/lucid-wozniak-o23lf0, tête 8249046. Aucun fichier de code modifié, aucun test lancé, aucun rendu vu.
Légende : **[CODE]** = établi par lecture du code ; **[STUDIO]** = à confirmer dans Roblox Studio (je ne vois ni rendu ni exécution).
Priorités : P1 bloquant, P2 fonctionnement, P3 visuel, P4 finition. Chemins relatifs à `roblox/src/`.
Tests « FakeRuntime/lupa » : le harnais existant est `tests/run.luau` (runtime factice, lancé par `tools/run_*.py`) ; les tests proposés s'y ajoutent.

---------------------------------------------------------------------------
## (a) TAPIS DU MARCHÉ

### Cartographie : ce qui existe réellement (4 « tapis » + 1 décor) [CODE]

| Objet | Où | Rôle | Mouvement |
|---|---|---|---|
| Tapis central du marché | `ReplicatedStorage/Belt.lua` (logique pure), `Config.BELT` (Config.lua:2331), `Config.Map2.belt` (x0 = -22, x1 = 38, z = 0, largeur 8, bac en x = 42), construit par `Builder.lua:2508-2568` (CentralBelt, 2 BeltRail, BeltMark, bac, panneau BeltPanel), animé par `Main.server.lua:2488-2735` | vend des œufs en pièces (60 % du prix boutique), œuf de bienvenue gratuit, tapis doré (Robux) | UNIQUEMENT les œufs : le serveur écrit `part.CFrame` à 10 Hz (`beltStep`, Main:2594-2635) ; le tapis lui-même est statique (BeltMark « fixes », commentaire Builder:2518) |
| Décor `conveyor_belt` / `conveyor_end` | `DecorData.lua:81-82`, `Decor.lua:576-602` (`anchorBelt`) | tuiles Blender posées sur le tapis ; masquent CentralBelt, BeltRail, BeltMark (`hide`) | statique (aucun défilement) |
| Piste d'entraînement (« TrainingTrack ») | `Builder.lua:2489-2506`, `Config.Map2.track` (x = -60, z = -45, 16 x 40), `Main:2272` (gain de vitesse), `Client.client.lua:2972-2982` (rayures `BeltStripe`) | vraie piste roulante : `AssemblyLinearVelocity = (0,0,-14)` sur une Part ancrée, rayures déplacées localement par le client | oui (poussée -14 studs/s vers -Z, rayures animées côté client seulement) |
| Tapis privé (pass PrivateBelt) | `Builder.privateBelt` (Builder:3104-3132), `Config.BELT.private` (Config.lua:2335), `Main:5564-5612` (`Lot7.priv*`) | un œuf gratuit / 180 s d'activité, 3 en attente | statique (bande 10 x 3 + 1 à 3 petites sphères) |
| Tapis doré | état `goldenUntil` de `Belt.lua`, produit `GoldenBelt` (Main:5456-5465) | ce n'est PAS un objet : c'est un mode du tapis central (intervalle 4 s, poids x2) ; seul le panneau change | aucun objet propre |

Doublons : aucun doublon sans justification dans le code. Le décor conveyor_* est une peau optionnelle du tapis central (TOUT OU RIEN, DecorData:79) ; le tapis doré n'est qu'un état. Les deux seuls objets qui ressemblent à « un autre tapis » sont la **piste d'entraînement** (qui pousse réellement le joueur) et le **tapis privé** : l'un des deux est très probablement celui qui « semble incorrect » (A4, D1). **[STUDIO]** : demander à l'utilisateur lequel (capture) avant de corriger.

Chiffres : vitesse 3 studs/s, longueur 60, donc 20 s de trajet ; intervalle 5 s (4 s en week-end chanceux, 4 s doré) donc 4 à 5 œufs visibles au plus. `Config.BELT.maxEggs = 12` est inatteignable (60/3/4 = 5) : réglage mort.

### A1 (P1) Les œufs du tapis sont écrasés côté client par l'animation EggShake : « ils partent directement à la fin » / restent figés
- **Symptôme** : œufs qui ne glissent pas (figés à leur point d'apparition ou de première vue pendant 20 s), prompt « Acheter » qui n'apparaît qu'au mauvais endroit, flèche du didacticiel qui pointe un œuf immobile, puis l'œuf disparaît au bout.
- **Preuve [CODE]** : `Main.server.lua:2557` pose le tag `EggShake` sur chaque œuf du tapis ; `Animations.client.lua:35-38` mémorise `d.base = egg.CFrame` UNE SEULE FOIS (première image où le client voit l'œuf), puis `Animations.client.lua:105-108` réécrit à CHAQUE `RenderStepped` `egg.CFrame = d.base * (rebond, rotation)`. Le serveur ne cesse de réécrire un nouveau CFrame (Main:2623), mais le client l'écrase avant l'affichage de l'image suivante : l'œuf s'affiche à `d.base`. Le ProximityPrompt (calculé côté client sur la position de l'œuf) suit cette position fausse, tandis que l'achat est validé côté serveur sur la vraie position (`BELT_REACH`, Main:2709) : le joueur voit un œuf près de lui, achète, et le serveur répond « trop loin » en silence (Main:2709-2711, aucun message).
- **Cause probable** : le tag `EggShake` (conçu pour pads et nids immobiles : « les œufs à animer (pads, nids) », Animations:31) a été réutilisé pour des œufs mobiles (lot 3 de la refonte).
- **Correction minimale** : (1) retirer `CollectionService:AddTag(part, "EggShake")` de `beltAddVisual` (Main:2557) ; (2) pour un mouvement fluide, poser sur la Part les attributs `Born` (= `workspace:GetServerTimeNow() - (os.clock() - egg.born)`), `Speed`, `X0`, `Z`, `Y`, et laisser un petit script client (Client.client.lua ou Animations) calculer `x = X0 + Speed * (GetServerTimeNow() - Born)` à chaque image pour les parts taguées `BeltMover` ; le serveur n'écrit plus le CFrame à 10 Hz (réduit aussi le trafic), tout en gardant sa position calculée pour la validation.
- **Régression** : le rebond cosmétique des œufs du tapis disparaît (peut être refait dans le script client) ; vérifier EggAura / halos soudés (suivent la Part racine, inchangé) ; l'achat serveur (`Belt.positionX`) reste la référence.
- **Test auto** : dans `tests/run.luau`, scène avec une part taguée EggShake et un « serveur » qui avance le CFrame : vérifier que le module d'animation ne réécrit pas les parts `BeltEgg` ; test pur du calcul `x(t)` (borné à x1).
- **[STUDIO]** à confirmer visuellement (œuf immobile vs glissant, flèche d'onboarding, prompt).

### A2 (P3) Rattrapage après un à-coup serveur : œufs nés dans le passé, apparus puis supprimés
- **Preuve [CODE]** `Belt.lua:92-105` : `born = st.nextSpawn` dans la boucle `while now >= st.nextSpawn` (jusqu'à 50 tours) ; la garde « serveur en pause » (`if now - st.nextSpawn > 60`) est placée APRÈS la boucle, donc jamais vraie (la boucle a déjà rattrapé `nextSpawn`). Après une pause de 40 s, jusqu'à 8 œufs « nés » entre -40 s et 0 s sont créés d'un coup ; ceux de plus de 20 s ont `positionX == nil` et sont retirés à l'appel suivant, après avoir déclenché `beltAnnounce` (« Un œuf Légendaire arrive ! ») et un visuel posé à x0 (Main:2530).
- **Correction** : déplacer la garde AVANT la boucle (`if now - st.nextSpawn > C.interval * 2 then st.nextSpawn = now end`) et ne jamais créer un œuf dont `positionX` est nil. **Régression** : faible. **Test** : `Belt.step` avec `now` = +60 s : aucun œuf créé hors du tapis, aucune annonce. Priorité P3.

### A3 (P2) Un tapis statique avec des œufs qui glissent : rien ne montre qu'il « roule »
- **Preuve [CODE]** Builder:2518 (« repères fixes ») ; Decor `conveyor_belt` = tuiles fixes. Aucun défilement visuel sur le tapis central, contrairement à la piste d'entraînement. Si A1 est corrigé les œufs bougent seuls ; sinon le tapis paraît mort.
- **Correction minimale** : réutiliser le mécanisme `BeltStripe` (Client:2972) sur les `BeltMark` : même formule modulo, vitesse 3 studs/s, direction +X, en gardant les marques dans la longueur [x0, x1]. **Régression** : aucune logique ; ~12 parts déplacées par image (coût négligeable). **Test** : pur (fonction de modulo). Priorité P3.

### A4 (P2) La piste d'entraînement peut être prise pour le tapis du marché et pousse le joueur
- **Preuve [CODE]** Builder:2492-2493 : Part ancrée de 16 x 40 qui pousse à -14 studs/s ; rayures client-only (Client:2972-2982) ; panneau « PISTE D'ENTRAÎNEMENT » à une seule face. Elle porte la clé `BeltStripe`/« Belt » dans le code, et la flèche d'onboarding (Client:2858) vise `CentralBelt`, pas elle.
- **Risques** : un joueur mobile subit -14 studs/s (> sa vitesse de marche de départ ?) ; la vitesse de marche est `Config.walkSpeed(d.speed)` : à comparer à 14 **[STUDIO]**. La poussée est une propriété physique : un joueur AFK dessus est expulsé et peut déclencher l'anti-triche (Main:2283-2296 : `moved > allowed`, remise en place après 3 infractions, sans notification).
- **Correction minimale** : conserver, mais (1) ajouter des flèches « ◀ » orientées sur la piste et (2) exempter la zone de piste du contrôle anti-triche (`s.noCheckUntil` quand `world.treadmillContains`). **Test** : unité sur `treadmillContains` + anti-triche. Priorité P2 si c'est le tapis visé par l'utilisateur, sinon P4.

### A5 (P2) Rythme et œuf de bienvenue
- **Preuve [CODE]** : durée de vie d'un œuf = 20 s (`60 / 3`) ; l'œuf de bienvenue (`Belt.welcome`, `born = now`) n'existe que 20 s, pose 20 s après l'arrivée du joueur (`BELT.welcome.delay`, Config.lua:2334), alors que le joueur doit marcher de sa base jusqu'à (-22 .. 38, 0). S'il n'arrive pas à temps : `welcome = "gone"` (Main:2509-2512), et PAS de nouvelle tentative (`beltSt.welcomed[userId]` déjà vrai) : le seul œuf gratuit d'onboarding est perdu. À cela s'ajoute A1 (flèche vers un œuf figé).
- **Correction minimale** : l'œuf de bienvenue reste en attente à l'entrée du tapis (ou ralentir à 1 stud/s, ou durée de vie `welcome.life` = 60 s) et la suppression repose `s.welcome = "wait"`. **Régression** : `Belt.positionX` doit connaître une vitesse par œuf. **Test** : `Belt.welcome` puis 25 s : l'œuf existe toujours. Priorité P2.

### A6 (P3) Mouvement saccadé
Un CFrame écrit à 10 Hz = pas de 0,3 stud, visible. Réglé par A1 (calcul client). Priorité P3.

---------------------------------------------------------------------------
## (b) ACHAT D'ŒUFS

### Flux pièces [CODE]
Tapis : prompt `BeltEgg` -> `PromptTriggered` (Main:1373) -> `beltBuy` (Main:2693) : anti-rafale 0,25 s, distance 14, sac (`carryCap`), `Belt.tryBuy` (réservation atomique, délai d'achat 3 s, limite Légendaire+ 1/min), débit, œuf ajouté à `s.carry` avec la MÊME rareté (`egg.tier`) que le visuel. Aucun écart de rareté entre l'étiquette et l'œuf livré (le visuel est créé depuis `egg.tier`). Boutique en pièces : `actions.buyEgg` (Main:2841) : rareté <= `SHOP_MAX_TIER`, place libre, débit, œuf posé en base.

### Flux Robux [CODE] (trace de bout en bout)
1. Client : carte boutique -> `RAction:FireServer("shopBuy", clé)` (Client:836). 2. `actions.shopBuy` (Main:5905) : validation de la clé, `L16.canBuy` (`Shop.canBuy` : id valide, **PolicyService**, possession, rareté publiée `Config.tierLive`, place base+sac) AVANT l'invite ; puis `MarketplaceService:PromptProductPurchase(player, def.id)` sous `pcall`. 3. `MarketplaceService.ProcessReceipt` (Main:6190) : retrouve le produit par `def.id == info.ProductId`, attend PolicyService, appelle `L16.grant` (Main:5949) qui pour `eggTier` appelle `L16.storeEgg(s, tier)` (base, puis sac, puis coffre de débordement), notifie, enregistre le reçu, `sync`, sauvegarde (`Data.save`) avant `PurchaseGranted`.
Produits : `EggR2..R5`, `ExclusiveEgg` (= Mythique, rareté 6), `EggR7`, `EggSecret` (8), `EggExclusive` (9), `EggDivine` (10) : ids et `eggTier` identiques dans `ShopData.lua:24-32` et `Config.lua:2813-2821` ; `Shop.EFFECTS` (Shop.lua:78) lie chaque clé à sa rareté ; aucun id en double (vérifié). Pas de double crédit : `pendingReceipts` + `data.receipts` + boucle `pairs(Config.PRODUCTS)` sur des ids uniques.

### B1 (P2) L'invite d'achat peut ne jamais s'afficher, sans aucun retour
- **Preuve [CODE]** : Main:5922-5927 : `pcall(PromptProductPurchase)` ignore l'échec ; `gap(s, "buy", 1)` (Main:5906) renvoie silencieusement si deux clics à moins d'1 s ; `Shop.status` masque / refuse toute offre `random` tant que `s.restricted ~= false` (Main:5689-5691, Main:5531-5545 : jusqu'à 8 s après l'arrivée, ou pour toujours si `GetPolicyInfoForPlayerAsync` échoue). Tous les œufs Robux sont `random = true` : TOUS les œufs sont donc refusés en cas d'échec PolicyService.
- **Symptôme probable (« buggé »)** : bouton sans réaction ; ou message « offre non disponible » ; ou, si les ids de produits n'appartiennent pas à l'expérience publiée / testée, invite refusée par Roblox sans trace.
- **Correction minimale** : `local ok, err = pcall(...)` puis `notify(player, "🛒 L'achat n'a pas pu s'ouvrir, réessaie")` + `warn` avec la clé et l'id ; message explicite au refus de `gap` ; journal `tele.event(..., "prompt_failed")`. **Régression** : aucune. **Test** : FakeRuntime dont `PromptProductPurchase` lève une erreur -> une notification est émise. **[STUDIO]** : vérifier que les 9 ids de produits existent dans la place publiée (Creator Hub : tâche utilisateur).

### B2 (P2) Le joueur ne sait pas où est passé l'œuf acheté
- **Preuve [CODE]** : `L16.grant` (Main:5949-5975) appelle `L16.storeEgg` mais IGNORE la valeur de retour (`"slot"`, `"bag"` ou `"overflow"`, Main:5711-5718) ; le message est identique dans les 3 cas (« 🛒 Œuf Rare »). Un œuf rangé dans le sac d'œufs n'apparaît pas sur un emplacement : c'est le cas « l'œuf n'apparaît pas » ; un œuf du coffre de débordement n'apparaît nulle part (`actions.overflowTake`, Main:5719).
- **Correction minimale** : utiliser le retour (« posé sur l'emplacement N » / « dans ton sac d'œufs (ouvre le sac) » / « dans le coffre de débordement : bouton Sortir »). **Régression** : textes seulement. **Test** : tout cas de remplissage (base pleine -> sac, sac plein -> débordement) vérifie le texte. Priorité P2.

### B3 (P2) « Rareté livrée différente de la rareté affichée » : comportement voulu mais présenté comme « fixe »
- **Preuve [CODE]** : `hatch` (Main:1098) tire `rollPet(s, eggT, ...)` ; `Config.UPGRADE = { base = 5, maxEggTier = 6 ... }` (Config.lua:1903) : tout œuf <= Mythique (donc EggR2..R5, ExclusiveEgg, et aussi les œufs du tapis et de la boutique en pièces) peut éclore une rareté plus haut (« AMÉLIORÉ ! », 5 % de base, jusqu'à 70 %, + garantie `PITY_EVERY`). Seuls Ultra Rare et plus (tier 7 à 10) sont réellement fixes. Or les descriptions `Config.PRODUCTS.EggR2..R5` (Config.lua:612-615) et `ExclusiveEgg` (Config.lua:595, « placé directement dans ta base (il faut une place libre) », faux depuis le lot 16 : base, sac ou débordement) disent « rareté fixe ».
- **Correction minimale** : texte « rareté de l'œuf ; 5 % de chances d'une amélioration d'un cran » (ShopInfo.lua porte déjà `UP_HEAD`/`FIXED_HEAD`, harmoniser `Config.PRODUCTS` dessus) ; afficher l'amélioration possible sur l'étiquette de l'œuf. **Régression** : tests de texte (`tests/*` qui comparent les descriptions). Priorité P2 (confusion perçue comme bug).

### B4 (P3) Nommage trompeur des clés
`ExclusiveEgg` = œuf **Mythique** (tier 6) mais `EggExclusive` = œuf **Exclusif** (tier 9) : risque d'erreur de livraison lors d'une future modification (ShopInfo:31 le signale déjà). Ne pas renommer (ids produits stables) ; ajouter un test qui verrouille clé -> `eggTier` -> nom. Priorité P4.

### B5 (P3) Raretés « sans espèce » : achat refusé avant l'invite, OK ; mais le reçu déjà payé reste `NotProcessedYet`
`L16.grant` (Main:5952-5957) renvoie `false` si `Config.tierLive(tier)` est faux : sans risque tant que `canBuy` bloque l'invite. **À vérifier** : que `Config.tierLive(2, 8, 9, 10)` est vrai (les 18 espèces historiques ne couvrent que les raretés 1, 3-7 ; les raretés 2, 8, 9, 10 viennent des 78 espèces de `Bestiary.lua`). Test : pour chaque `eggTier` de `ShopData`, `tierLive == true`. **[STUDIO]**.

### B6 (P3) Œuf du tapis perdu / mort du porteur
Remboursement des pièces si l'œuf est perdu (Main:899-902) : correct. L'œuf de bienvenue (`paid = 0`) perdu n'est pas rendu (A5). `s.carry` plein : message « Sac plein ! » (Main:2713) mais le mot « sac » désigne aussi le sac d'œufs (C1).

---------------------------------------------------------------------------
## (c) SLOTS ET BASES

### Ce qui existe [CODE]
- **Emplacements de base** (`d.slots[1..20]`, `Config.padLocal` : grille 5 x 4, pas de 9) : chacun contient soit un œuf (`k = "e"`, incube, protégé, volable) soit un pet (`k = "p"`, produit des pièces, vendable). Capacité `cap(s)` = 4 de départ + amélioration « slots » (8) + niveau de maison (4) + pass ExtraSlots (+4), plafond `Config.SLOTS_MAX = 20` (Config.lua:2468). Les emplacements verrouillés sont les pads sombres avec 🔒.
- **Portage** (`s.carry`, `carryCap = 1 + up.bag`, Rules.lua:142) : œufs portés en main, volés ou achetés au tapis, à rapporter à la base ; vitesse réduite (`Config.CARRY`).
- **Sac d'œufs** (`d.eggBag`, `Config.EGG_BAG.size` 10, 20 avec EggBagPlus) : réserve d'œufs sans emplacement.
- **Coffre de débordement** (`d.overflow`) : filet de sécurité après achat Robux.

### C1 (P2) Trois « sacs » aux noms confondus, aucune explication en jeu
- **Preuve [CODE]** : les messages « Sac plein ! Rapporte tes œufs à ta base. » (Main:1463, 2713) parlent du PORTAGE ; « Ta base et ton sac d'œufs sont pleins » (Main:4192) parle de la RÉSERVE ; produit « Sac d'œufs +10 » = la réserve, alors que l'amélioration `bag` (`carryCapacity`) est le portage. Pad vide débloqué : aucun texte (`refreshPad`, Main:777-800, ne pose rien si `not sl`) ; pad verrouillé : `🔒` seul pour tous sauf le prochain (`Config.slotHint`, Config.lua:2450-2467 : `idx ~= capacity + 1 -> "🔒"`), le prochain indique « 🔒 coût 🪙 » ou « Maison niv. N » ou « Pass +4 » (sans prix Robux ni explication).
- **Usage des animaux** : un pet posé sur un pad produit des pièces, est vendu (`actions.sell`) ou compose l'équipe de combat ; aucune indication in-world (pas de prompt sur les pets).
- **Correction minimale** : renommer côté texte « Mains » (portage) / « Réserve » (sac) ; texte sur pad vide « Emplacement libre : pose un œuf » ; sur pad verrouillé « 🔒 Niv. maison N / 🪙 X / Pass » pour TOUS les pads (dans l'ordre de déblocage) ; une bulle d'aide à la première arrivée. **Régression** : textes (`tests` sur `slotHint`). Priorité P2 (compréhension) ; changement d'intitulés = P4.
- **Test auto** : `Config.slotHint` pour idx = 1..20 pour chaque combinaison (up, niveau, pass) : jamais de chaîne vide ni générique pour le prochain pad.

### C2 (P4) ExtraSlots
`Main:6182` : l'achat du pass déverrouille et rafraîchit (`refreshAllPads`) ; à confirmer [STUDIO] que les 4 pads se déverrouillent immédiatement sans reconnexion. Le texte de la carte du pass (Config.lua:597) doit mentionner « jusqu'à 20 » (c'est le cas).

---------------------------------------------------------------------------
## (d) TAPIS PRIVÉ : placement

- **Preuve [CODE]** `Config.lua:2335` : `private = { ..., width = 10, depth = 3, z = -13 }` « au centre-avant de la base » ; `Builder.lua:3109` : CFrame = `plot.cf * CFrame.new(P.x or 0, 1.3, P.z)` ; le spawn est à z = -20 (`Config.Map2.spawnForward = 20`, Config.lua:2207), la rangée 1 de pads à z = -4 (côtés -8 à 0), la porte / bord avant à z = -26 (`Config.inBase` : rz >= -27). Le tapis (x -5..5, z -14,5..-11,5) est donc SUR le trajet naturel spawn -> pads. Il est sans collision (`CanCollide = false`), mais son ProximityPrompt (portée 10) et son panneau (`sign`, 220 px) se superposent aux prompts des pads de la rangée 1 (qui ont 10 de portée) et couvrent la vue au spawn. **[STUDIO]** pour la gêne visuelle (non vue).
- **Replacement propre** : `Builder.privateBelt` accepte déjà `P.x`. Poser dans `Config.BELT.private` : `x = -17, z = -19` (coin avant-gauche : x de -22 à -12 reste dans la plateforme niveau 1, demi-largeur 26 ; il libère le couloir x = 0 ; ne touche ni le panneau `Board` (x = 17, z = -25), ni les pads (z >= -8), ni le spawn (x = 0)). Les 3 petits œufs suivent déjà (`P.x + (i - 2) * 3.4`). Alternative : tourner la bande de 90° contre le bord gauche (x = -24,3), trop étroit au niveau 1.
- **Régression** : les tests existants (tests/run.luau:10253-10272) mesurent la distance prompt/joueur à partir de la position réelle ; vérifier qu'aucun ne code `z = -13` en dur ; `Config.inBase` inclut déjà cette zone. **Test auto** : position du tapis privé hors rectangles des pads (x ±22,4, z -8..27) et hors couloir spawn (|x| < 4 pour z < -8) pour les niveaux 1 à 8 (`baseExtent`). Priorité P3 (gêne) / P2 si le joueur le perçoit comme « au milieu de la base ».

### D1 (P3) Reconstruction du tapis privé à chaque œuf
`Lot7.privRefresh` détruit puis recrée dossier, bande, prompt, panneau (Main:5565-5570) à chaque production / prise : acceptable (4 parts), mais le prompt et le panneau clignotent. Correction : ne mettre à jour que le texte et `Enabled`. Priorité P4.

---------------------------------------------------------------------------
## (e) PORTES ET PROTECTION

### Fonctionnement [CODE]
Bouton client « 🔒 Fermer la porte » (Client:2085-2108, HUD gauche, 160 x 36) -> `actions.lockDoor` (Main:2768) : durée `Config.lockSeconds(niveau)` (défaut 15 s), recharge `Config.DOOR.cooldown` 60 s APRÈS la fermeture ; pose `DoorBarrier` (mur néon sans collision à z = -(demi-largeur + 0,2), Main:649-667), retiré par `slowTick` (Main:2360-2363). Seule règle appliquée : refus du vol d'emplacement (`stealEgg`, Main:1515).

### E1 (P2) La porte n'arrête ni le Corbeau (vol à distance) ni rien d'autre que le vol direct
- **Preuve [CODE]** : `grep lockUntil` ne trouve que Main:1515, 2361, 2770, 2778, 2779 ; `victimCtx` (Main:5023-5026, contexte de `Raven.lua`) n'a pas de champ de porte. Le message « personne ne peut voler tes œufs » (Main:2789) est donc faux pour le Corbeau.
- **Correction minimale** : ajouter `doorUntil = vs.lockUntil` (converti) à `victimCtx` et refuser dans `Raven` (`"doorClosed"`), ou corriger le texte. **Régression** : équilibrage (le Corbeau est un produit payant, `RemoteSteal`) : décision de design à confirmer par l'utilisateur. **Test** : `Raven` avec victime porte fermée.

### E2 (P3) Superposition d'interactions
- **Preuve [CODE]** : un pad d'œuf a un `ProximityPrompt` « Voler l'œuf » (Main:812-823, portée 10) ET un `ClickDetector` (portée 40) pour accélérer (Main:824-828) ; aucune `Exclusivity` ni `UIOffset` n'est réglée sur ces prompts (seul le prompt de duel, Client:3119, a `OnePerButton`) ; les rangées de pads sont espacées de 9 studs, donc 2 à 4 prompts « Voler l'œuf » sont visibles en même temps pour un voleur, plus le tapis privé (E/D) et les nids. Sur sa propre base le propriétaire voit aussi ces prompts (le serveur refuse `vs == s`, Main:1496-1500 ; le client doit les masquer : `Client.client.lua:2769-2884` utilise le tag `StealPrompt` pour la flèche, à relire pour le masquage). **[STUDIO]** pour la lisibilité réelle.
- **Correction minimale** : `Exclusivity = OnePerButton` + `MaxActivationDistance = 7` pour les pads, masquer le prompt `Pad` pour son propriétaire (le client compare `Owner` à son UserId), `RequiresLineOfSight = false` conservé. **Test** : parcourir tous les prompts d'une base : aucun `Pad` visible pour le propriétaire. Priorité P3.

### E3 (P3) PvP
Protection débutant, grâce de connexion tardive (`graceUntil`), bouclier d'œuf (`sl.shield`) et porte sont vérifiés dans cet ordre (Main:1511-1521) avec des messages distincts : bon. Manques : (1) fermer la porte est possible sous protection débutant (inutile, consomme le recharge de 60 s) ; (2) le bouton reste visible en château / combat / duel (aucune condition `inCastleMode`) ; (3) pas de rappel sonore à l'expiration. Corrections : masquer le bouton quand `Newbie` ou en mode château (attribut déjà disponible). Priorité P4.

---------------------------------------------------------------------------
## (f) GUS ET GARDIENS : IA

### IA actuelle [CODE]
- **Perception** (`ReplicatedStorage/Guard.lua`, pur et testé) : cône de vue (Gus : 16 studs, 80 degrés, ouïe 7 ; Mara 28 / 110 / 14 ; Zed 32 / 120 / 16, `Config.RIVALS`, Config.lua:246-250) ; bruit selon la vitesse du joueur (`stillSpeed`, `sneakSpeed`) ; vigilance qui augmente après des vols (+15 % par vol, plafond +45 %).
- **États** : patrouille -> alerte (arrêt, regarde, 0,6 s) -> poursuite -> perte de cible (2,5 s vers la dernière position) -> retour ; `Guard.nextState` ; marque ❓ / ❗ (Main:1735). Alarme de nid et pièges (`alarmGuards`, `Guard.charge`).
- **Déplacement** (`guardsStep`, Main:1750-1930) : tourne à chaque `Heartbeat`, patrouille = aller-retour en LIGNE DROITE sur l'axe X (`patrolHalf` 4 à 12 studs autour du poste, `g.dir` s'inverse aux extrémités), chemin par `PathfindingService` en tâche de fond toutes les 0,8 s seulement en poursuite (repli : ligne droite), blocage détecté après 4 s (remise au poste), dégâts non mortels avec invulnérabilité ; `Model:PivotTo` direct, `g.look` remplacé instantanément (rotation immédiate de 180 degrés à chaque bout de patrouille), animation = rebond et roulis procéduraux (`Guard.walkPose`).

### Défauts
- **F1 (P3) Comportement répétitif** : patrouille rectiligne de 8 à 24 studs à vitesse constante, sans pause, sans regard autour, sans variation ; le joueur apprend le motif en 10 s. Gus (rival « clément », 9,5 / 4,5) n'a aucun comportement distinct.
- **F2 (P3) Orientation instantanée** : `g.look` écrase la direction à chaque tick (Main:1930-1933) ; demi-tour sec en bout de ligne et au changement d'état ; cône de vue qui pivote à 180 degrés en une image : perception incohérente avec le visuel.
- **F3 (P2) Coût réseau** : `guardsStep` est appelé à CHAQUE Heartbeat (Main:2458) et fait `PivotTo` sur un modèle de 14 à 15 pièces ancrées (Builder, GUARD_SHAPES) : environ 60 écritures de CFrame par seconde et par gardien et par pièce (vs 10 Hz pour les œufs du tapis). **[STUDIO]** : à mesurer (Network). Correction : calcul à 20 Hz, rendu interpolé par le client (même schéma que A1).
- **F4 (P3) Perception « magique »** : `candidate` ne regarde que la distance (Main:1684-1698) et pas d'obstacle : le cône ignore les murs et les décors (aucun `Raycast`) ; en poursuite le gardien suit le chemin, mais la vue traverse tout. Correction : `Raycast` (filtre sur le décor) avant `sees = true`, à 5 Hz seulement.
- **F5 (P3) Réaction à l'ouïe** : en alerte, un bruit seul fait « rester méfiant mais ne pas poursuivre » (`Guard.nextState`) puis retour après 3 s : Gus ne va jamais voir d'où vient le bruit (il se tourne sans bouger).
- **F6 (P4) Pas d'animation de membres** : le repli est un corps rigide qui rebondit ; les modèles Blender (`dressGuards`) remplacent la forme ; aucune animation de marche ni d'attaque (`ANIMATIONS.md` : à relire).

### Plan d'amélioration concret (sans changer la machine à états pure, déjà testée)
1. **États supplémentaires dans `Guard.nextState` (pur)** : `investigate` (aller à la position du bruit, regarder à gauche puis à droite, 2 s), `idle` (pause 1,5 à 3 s aux extrémités de patrouille, tête qui balaie 40 degrés), `taunt` (Gus, après une prise : aboiement + attente `gentleRecover` 6 s), `patrol` avec points de passage (3 à 5 points aléatoires dans `patrolHalf`, au lieu d'un va-et-vient X).
2. **Perception** : angle de vue lissé (`g.look` tourne à `turnRate` degrés/s, ex. 240 pour Gus, 360 pour Zed), `Raycast` d'occlusion, mémoire de la dernière position (déjà `g.last`), cône plus large en poursuite, bruit amplifié par le sprint (déjà), pièges qui réveillent (déjà).
3. **Réaction** : chaîne alerte -> poursuite plus lisible (❓ -> ❗ + aboiement 0,6 s avant de courir), abandon après `giveUpDist` avec « retour en trottinant », Gus qui s'arrête sur un œuf lâché (distraction par un leurre ; hors périmètre).
4. **Animation** : cycle de marche sur le modèle de repli (pattes qui oscillent via `Motor6D`/offset de pièces `Leg*` à 20 Hz côté client, queue qui remue en patrouille, tête qui suit la cible), interpolation client de la position (attributs `Pos`, `Vel`, `Yaw` répliqués à 10 Hz).
5. **Tests** : tout dans `tests/*` pur (Guard) : transitions des nouveaux états, `turnRate` (jamais plus de X degrés par pas), aucun état bloquant, durée de patrouille bornée ; test d'intégration : Gus n'inflige jamais de coup dans `safeSpot`.
Fichiers concernés : `ReplicatedStorage/Guard.lua`, `Config.lua` (`Config.GUARD`, `Config.RIVALS`), `ServerScriptService/Main.server.lua` (guardsStep), `ServerScriptService/Builder.lua` (pose et animation du modèle). Risque de régression : élevé sur l'équilibrage du vol (tests de simulation `tests/Economy` / vol) ; livrer par étapes, Gus d'abord.

---------------------------------------------------------------------------
## (g) MUTATIONS

### Fonctionnement [CODE]
`Config.MUTS` (Config.lua:224-231) : 6 niveaux (Normal x1 81,9 %, Doré x2 9 %, Néon x3 5 %, Arc-en-ciel x5 2,6 %, Alien x10 1,4 %, Céleste x20 0,1 %). Tirée par `Rules.rollPet` (avec `alien` : l'événement « Biome Alien » multiplie le poids Alien par 5) ; stockée dans le slot (`m`) ; revenu = `inc * taille * mutation` (Config.lua:379) ; affichage : couleur du pet (`Builder.pet`, `mut.color` / `mut.rainbow`, particules), nom `Config.petName`, flash d'éclosion (Client:529), annonce serveur à `m >= 5` (Main `oddsAnnounce`), « 1 sur N » (`Odds`). Compatible avec les éclosions et raretés : la mutation est indépendante de la rareté.

### Risques
- **G1 (P3) Règle de design (1)** : « taille et mutation multiplient ensuite » le revenu ; un Commun Céleste (x20) rapporte 40 pièces/s > un Rare normal ; la règle ne vaut qu'à mutation égale. À afficher dans `ShopInfo` / bestiaire (le « 1 sur N » compense). Pas de bug.
- **G2 (P4)** Quête « Mutation » (Config.lua:1792) cite « Doré, Néon, Arc-en-ciel ou Alien » sans Céleste. Texte.
- **G3 (P3)** Les 6 mutations sont visibles sur le modèle procédural ; pour les modèles Blender (`customPet`, Builder:459-463), `mut` n'est PAS appliqué : le `custom` est renvoyé avant la ligne de couleur (Builder:460-464) -> un pet Blender Doré / Néon / Alien ne montre aucune mutation sur son modèle [CODE] ; seule l'étiquette change. À confirmer [STUDIO] avec un modèle chargé. Correction minimale : appliquer un `Highlight` / `SurfaceAppearance` tinte + particules (réutiliser la section « mutation : particules », Builder:~606-625) au modèle `custom`. Régression : budget de Parts (`petsMaxParts`) et couleurs d'origine ; test : `Builder.pet(p, s, m>1)` pour un modèle factice ajoute un effet.
- **G4 (P4)** Interdit d'évolution : `Config.EVOLUTION` exclut Arc-en-ciel et au-delà (commentaire Config.lua:236) ; sécurité conservée par `Evolution` (testée).
- **G5 (P4) Données** : `Data.lua:836` valide `Config.MUTS[e.m]` : une mutation retirée casserait la sauvegarde ; ne jamais retirer ni réordonner `MUTS`.

---------------------------------------------------------------------------
## SYNTHÈSE (triée par priorité) avec les fichiers à toucher

| # | Prio | Problème | Fichiers à toucher (éviter les conflits entre agents) |
|---|---|---|---|
| A1 | **P1** | Œufs du tapis écrasés par EggShake côté client (figés / « à la fin ») | `Main.server.lua` (beltAddVisual, beltStep), `StarterPlayerScripts/Animations.client.lua` ou nouveau `BeltEggs.client.lua`, `tests/run.luau` |
| A5 | P2 | Œuf de bienvenue : vie 20 s, perdu pour toujours | `Belt.lua`, `Config.lua` (BELT.welcome), `Main.server.lua` (beltWelcome) |
| B1 | P2 | Invite Robux silencieuse (pcall, gap, PolicyService) | `Main.server.lua` (actions.shopBuy), `Client.client.lua` (retour) |
| B2 | P2 | Œuf acheté : rangement (base / sac / débordement) non annoncé | `Main.server.lua` (L16.grant) |
| B3 | P2 | « Rareté fixe » affichée mais amélioration possible (<= Mythique) ; texte ExclusiveEgg périmé | `Config.lua` (PRODUCTS 595, 612-616), `ShopInfo.lua`, `tests/*` textes |
| C1 | P2 | Slots / sac / portage : noms confondus, pads vides ou verrouillés muets | `Config.lua` (slotHint), `Main.server.lua` (refreshPad), `Client.client.lua` (messages) |
| E1 | P2 | La porte ne bloque pas le Corbeau (message faux) | `Main.server.lua` (victimCtx, lockDoor), `Raven.lua` (si décision) |
| A4 | P2 | Piste d'entraînement prise pour un tapis, anti-triche sans message | `Builder.lua` (flèches), `Main.server.lua` (contrôle de vitesse) |
| A3 | P3 | Tapis central sans défilement visuel | `Client.client.lua` (BeltStripe), `Builder.lua` (BeltMark) |
| A2 | P3 | Rattrapage Belt.step : œufs nés dans le passé | `Belt.lua`, `tests/run.luau` |
| A6 | P3 | Mouvement saccadé 10 Hz | (même correctif que A1) |
| D | P3 | Tapis privé devant le spawn, gêne et prompts superposés | `Config.lua` (BELT.private x, z), tests de position |
| E2 | P3 | Prompts des pads : Exclusivity, propriétaire, portée | `Main.server.lua` (refreshPad), `Client.client.lua` |
| E3 | P4 | Bouton porte visible sous protection / château | `Client.client.lua` |
| F1-F5 | P3 | IA des gardiens : patrouille rectiligne, rotation instantanée, vue sans obstacle, ouïe passive | `Guard.lua`, `Config.lua` (GUARD, RIVALS), `Main.server.lua` (guardsStep), `Builder.lua` |
| F3 | P2/P3 | `guardsStep` à 60 Hz avec PivotTo de 15 pièces | `Main.server.lua`, client d'interpolation |
| G3 | P3 | Mutation non appliquée aux modèles Blender (`customPet`) | `Builder.lua` (pet) |
| B4, B5, B6, C2, D1, F6, G1, G2, G4, G5 | P4 | Nommage, vérifications, finitions | `ShopData.lua`/tests, `Config.lua`, `Builder.lua` |

Décompte : **P1 : 1** (A1) ; **P2 : 8** (A4, A5, B1, B2, B3, C1, E1, F3) ; **P3 : 9** (A2, A3, A6, D, E2, F1-F5 groupés, G1, G3, B5) ; **P4 : 8** (B4, B6, C2, D1, E3, F6, G2, G4/G5).

Aucun correctif ne touche le même fichier de façon indépendante sauf `Main.server.lua` (A1, A5, B1, B2, E1, E2, F3) et `Config.lua` (A5, B3, C1, D, F) : à séquencer (un seul agent pour `Main.server.lua`, dans l'ordre A1 -> B1/B2 -> A5 -> E -> F3).

## Ce qui n'est PAS établi (à confirmer en Studio)
Tout le rendu (œufs figés, prompts, flèche d'onboarding, gêne du tapis privé, lisibilité des prompts), la réplication réelle du CFrame écrasé en A1 (déduite de l'ordre de réplication et de `RenderStepped`), l'existence des ids de produits dans l'expérience publiée (B1), `Config.tierLive` pour 2, 8, 9, 10 (B5), la vitesse de marche face à la piste (A4), le coût réseau des gardiens (F3), la mutation sur modèles Blender (G3), lequel des deux « tapis » l'utilisateur juge incorrect.
