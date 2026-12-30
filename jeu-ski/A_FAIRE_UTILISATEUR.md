# À faire par l'utilisateur : Ski & Snow Battle

Cette liste ne contient que ce qu'un agent ne peut pas faire à ta place : ton compte Roblox (ahmzk0), Roblox Studio, le Creator Hub et les décisions de mise en ligne.
Expérience « jeu-neige » : univers **10785783231**, place **89525919353800**. Les points sont dans l'ordre où les faire.

**Déjà fait (2026-12-30) :** la version 63 de la place est publiée en privé (code `claude/ski-jeu3` 34eeb81, `build/SkiSnowBattle_34eeb81.rbxl`, 179 contrôles et 25 campagnes verts, monde construit et mesuré sur un vrai serveur Roblox). L'expérience reste PRIVÉE. Nouveau depuis la 31 : arbres à branches découpées, équipement réaliste, portiques de piste, village dégagé, accès à pied aux remontées, bâtiments ajoutés, ciels et visuels refaits, sauts du snowpark corrigés, bataille, courses et classements corrigés, gare haute et murs d'arène refaits, congères, patinoire, vrai champ de bosses, écrans de téléphone corrigés, décor allégé sur téléphone, lac gelé, rochers du freeride, scènes des lieux à découvrir, patineurs, récompenses jamais perdues, suite après le tutoriel, bataille trouvable à trois. Les captures prises avant ne servent plus de référence.

- [ ] **1. Activer l'accès API aux DataStores (Studio).**
  Où : dans Studio, avec la place publiée ouverte depuis Roblox (onglet Mes jeux) : Accueil > Paramètres du jeu > Sécurité > « Enable Studio Access to API Services » sur On, puis Enregistrer.
  C'est fait quand : au lancement d'un test, Output n'affiche plus `[PlayerData] API DataStore inaccessibles dans Studio : stockage en mémoire, RIEN N'EST SAUVEGARDÉ.`, et des réglages modifiés sont conservés après avoir quitté puis relancé.

- [ ] **2. Vérifier les 5 produits Robux (ils sont EN VENTE).**
  Où : Creator Hub > Créations > jeu-neige > Monétisation > Passes, puis Produits pour développeurs. Comparer avec `src/ReplicatedStorage/Config/Products.luau` :

  | Produit | Type | id | Prix |
  |---|---|---|---|
  | Station VIP | Passe | 2124996002 | 299 R$ |
  | Double progression | Passe | 2123943525 | 299 R$ |
  | Season Pass Premium | Produit dév. | 3746939835 | 399 R$ |
  | Pack Départ | Produit dév. | 3746939836 | 99 R$ |
  | Pack Montagne | Produit dév. | 3746939837 | 249 R$ |

  C'est fait quand : les 5 existent avec ces ids et ces prix, sont « En vente », et affichent leur icône (les mêmes images que `jeu-ski/assets/icones/*.png`). Une icône en attente de modération ou refusée est à signaler. Pour retirer un produit de la vente, le passer « Hors vente » dans cette page, et prévenir l'agent, qui mettra `onSale = false`.

- [ ] **2bis. Relancer un test Studio et copier les lignes `[Monde]` (nouveau rapport de monde, branche claude/ski-audit-monde).**
  Où : Test > Démarrer, attendre 50 s, Output filtré sur `[Monde]`. Procédure détaillée : `docs/CHECKLIST-TEST-STUDIO.md` section 16.
  C'est fait quand : tu as copié le dernier bloc serveur et le dernier bloc client (ou la ligne `[Monde] OK`) et le contenu des lignes rouges qui les précèdent, pour l'agent.

- [ ] **2ter. Au prochain test Studio, suivre la section 18 de `docs/CHECKLIST-TEST-STUDIO.md` (exécution réelle).** Treize lignes de Sortie à constater ; les deux plus importantes : pas de `[CharacterSpawn] TerrainReady absent après 60 s`, et `[Monde] panneaux de piste : trouvé 348 / attendu ≥ 348`. Copier tout l'Output si une ligne rouge apparaît.

- [ ] **3. Tester la version publiée : « Test court (30 minutes) », en tête de `docs/CHECKLIST-TEST-STUDIO.md`.**
  Dix points (T1 à T10) que l'émulateur ne peut pas juger : image, fluidité, sensation. Le reste de la checklist est facultatif. Remplir d'abord ses prérequis : connecté en ahmzk0 (sinon les modèles 3D ne se chargent pas), expérience privée, **aucun achat réel**, et Annuler dans chaque fenêtre d'achat.
  La section 15 (récompense de rang de la course hebdomadaire, branche `claude/ski-rang-hebdo`) ne concerne que les versions qui contiennent cette branche.
  C'est fait quand : chaque case est cochée ou annotée, et les erreurs rouges de l'Output ou de F9 ont été copiées telles quelles pour l'agent.

- [ ] **4. Remplir le questionnaire de maturité et de conformité.**
  Où : Creator Hub > Créations > jeu-neige > Audience > Questionnaire de maturité et de conformité. Répondre honnêtement : bataille de boules de neige sans violence réaliste, achats Robux cosmétiques et de confort, aucun objet aléatoire payant.
  C'est fait quand : la page affiche une classification (par exemple « Minimal » ou « Moyenne ») au lieu de « Non classé ».

- [ ] **4bis. Conditions de Roblox pour un jeu ouvert à tous les âges (règles en vigueur depuis le 19 mai 2026).**
  À avoir sur le compte ahmzk0 : contrôle d'âge fait, identité vérifiée, double authentification active, abonnement Roblox payant actif. Le jeu passe aussi une évaluation Roblox. Confirmer la liste exacte dans le Creator Hub au moment d'ouvrir : elle peut avoir changé.
  C'est fait quand : le Creator Hub n'affiche plus aucun avertissement d'audience pour jeu-neige.

- [ ] **5. Vérification d'identité, si Roblox la demande.**
  Où : roblox.com > Paramètres > Infos du compte > Vérifier mon âge ou mon identité, si le Creator Hub l'exige pour une étape (publication publique, ventes).
  C'est fait quand : le Creator Hub ne bloque plus l'étape concernée.

- [ ] **6. Icône et vignettes de l'expérience, description.**
  Où : Creator Hub > jeu-neige > Paramètres > Informations de base (nom, description), puis Icône et Vignettes. Textes prêts en 6 langues : `docs/FICHE-PUBLICATION.md`. Images prêtes : icône `assets/art/game_icon.png` (512×512), vignettes `assets/art/thumbs/descente.png`, `saut.png`, `village.png`, `village_nuit.png` (1920×1080). Ce sont des rendus Blender du monde réel du jeu avec les vrais modèles, pas des captures : après le test Studio, tu peux les remplacer par de vraies captures.
  C'est fait quand : la page de l'expérience sur roblox.com montre l'icône, au moins une vignette et la description.

- [ ] **7. Décider quand ouvrir l'expérience au public, après le test Studio.**
  Où : Creator Hub > jeu-neige > Paramètres > Visibilité (« Privée » ou « Publique »). L'API ne permet pas de changer la visibilité : seul toi peux le faire, et pas avant d'avoir fini les points 4 et 5. Tant qu'elle est privée, personne d'autre ne peut jouer ni acheter.
  C'est fait quand : la visibilité affiche « Publique » et que le jeu se lance depuis roblox.com avec un autre compte.

- [x] **8. Description du passe « Station VIP » : envoyée sur Roblox le 2026-12-17 (version FR, prix 299 R$ inchangé, relue par l'API).** À vérifier par vous en Studio : le salon VIP, les couleurs personnalisées et leur rendu n'ont PAS été vus. Si l'un des deux ne marche pas, retirez-le de la description (Creator Hub > Monétisation > Passes) et dites-le-moi. Version EN prête dans `docs/PRODUITS-ROBUX.md`.

  C'est fait quand : la page du passe sur roblox.com reprend ce texte ET que le test Studio de `docs/CHECKLIST-TEST-STUDIO.md` (couleurs VIP, salon VIP) est passé. Sinon, ne pas laisser une promesse non vérifiée.

- [ ] **9. Regarder les animations dans Studio (section 17 de `docs/CHECKLIST-TEST-STUDIO.md`).**
  Où : Studio, test à 1 joueur puis 2 clients : glisse à ski et en snowboard, virages gauche/droite, saut, chute, emotes, figurants, marche et course à pied, G (chausser/déchausser), remontée, départ/arrivée/podium de course, bataille de boules, aperçu boutique. Aucune animation n'a été vue dans Studio, seulement calculée et testée sous Lune.
  C'est fait quand : les virages penchent du bon côté (sinon `AnimGraphs.leanSign = 1`), aucun membre ne plie à l'envers, aucun conflit avec les animations par défaut après un respawn ; renvoie-moi les défauts vus (capture ou description).

- [ ] **10. Juger le ressenti de glisse dans Studio (freinage, caméra, liaison animation).** Rien de ce chantier n'a tourné dans Roblox : tout est simulé.
  Où : Studio, clavier puis manette puis téléphone ; listes « ce que seul Studio peut juger » de `docs/RESSENTI_GLISSE.md` (lots 1, 2 et 3).
  À regarder en priorité : (a) arrêt au frein sur bleue et noire, virage clavier ; (b) caméra au village, près des chalets, en forêt (elle traverse les arbres : gênant ou non ?), retour au départ ; (c) skis posés sur la neige sur noire_bosses, genoux à la réception, flexion avant un tremplin, 360 au snowpark compté comme avant ; (d) vibration manette, coupée à la mort et à pied ; (e) fluidité sur téléphone.
  C'est fait quand : vous avez noté ce qui gêne ; chaque gêne se règle avec le tableau « si tu ressens X, change Y » de `docs/RESSENTI_GLISSE.md`.
