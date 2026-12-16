# Checklist test Studio — version figée (à exécuter par l'utilisateur ; RIEN n'est testé à ce jour)
Version figée : `claude/ski-integration` @ d4746d6 (check-game 77 contrôles OK, 0 défaut connu ouvert), fichier de place prêt : `jeu-ski/build/SkiSnowBattle_d4746d6.rbxl` (branche `claude/ski-jeu3`, construit par `rojo build`, 600 Ko, terrain généré au lancement). Cocher avec le résultat réel, noter chaque erreur d'Output telle quelle.

## Comment lancer
1. Ouvrir le .rbxl dans Roblox Studio (Fichier > Ouvrir depuis le fichier). Pour tester sauvegardes et achats : Paramètres du jeu > Sécurité > « Activer l'accès Studio aux services d'API » (sinon les sauvegardes DataStore échouent, ce qui est normal hors publication).
2. Test > Clients and Servers > 3 joueurs. Laisser Output visible : noter toute erreur rouge telle quelle.
3. Les modèles 3D se chargent par `InsertService:LoadAsset` (41 ids, tous approuvés) : le compte qui ouvre la place doit être celui qui possède les modèles (ahmzk0) ; sinon repli sur les repères procéduraux.
4. Sons : 34 sur 35 approuvés au dernier contrôle ; un son non approuvé reste muet.

## Test 1 — pièces de substitution (sans modèles 3D)
- [ ] Place chargée, aucune erreur rouge dans Output au démarrage ; Rojo synchronisé.
- [ ] Le Park : 3 joueurs (Test → Clients and Servers, 3 joueurs), apparition sur la place du village, pas de blocage.
- [ ] Glisse : départ, virages, retour au départ (`GlisseRestart`) au niveau 1.
- [ ] Figures : une figure isolée est comptée, aucune figure sans enchaînement n'est surcomptée.
- [ ] Petit-Pas : durée d'environ 12 s.
- [ ] Tutoriel : joueur neuf (réinitialiser les données) déroule le tutoriel jusqu'au bout.
- [ ] Remontée : montée, arrivée en haut, déconnexion en trajet libère le siège.
- [ ] Boutique : fenêtre ouverte ; AUCUN achat possible (ids à 0, `onSale = false`).
- [ ] Carte : plein écran, pas de minimap.
- [ ] Serveur longue durée (≥ 30 min) : `os.clock` stable, pas de dérive de mémoire (Developer Console → Memory).
- [ ] Connus : courses/batailles ne versent pas de récompense (colle non écrite), concours freestyle inaccessibles (`Freestyle.Zones = {}`).

## Ajouts depuis l'audit de friction (à contrôler en priorité)
- [ ] Remontée : embarquement avec bandeau « Prochain siège dans X s » et bouton Annuler ; sortie orientée vers la piste ; aucune bascule de position pendant le trajet ; passager au niveau du siège (pas sous le quai).
- [ ] Départ de course : joueur figé pendant 3-2-1 avec sons, faux départ signalé ; placement sans recalage.
- [ ] Snow Battle : viser, lancer (clic / F / gâchette / bouton tactile), touche, vie, élimination, réapparition, zone qui rétrécit, scores.
- [ ] Menu ouvert en descente : freinage doux, aucune chute ; commandes de glisse suspendues.
- [ ] Un seul HUD, pas de chevauchement (mobile émulé, 6 langues), bouton Ménu / Quitter cliquables.
- [ ] Récompenses : popups de gains/niveau, résultat de descente (record, refus avec délai).
- [ ] Ambiances : 6 ambiances et transitions de 20 s, lampes et fenêtres de nuit, neige bornée, profils qualité mobile/PC.
- [ ] Sons : vent selon la vitesse, glisse, carre, réception, chute, interface.

## Test 2 — après import des modèles
- [ ] Modèles à la place des repères (voir `GUIDE-IMPORT-MODELES.md`), tailles justes, FPS mobile émulé corrects.
- [ ] Défauts connus : neige des épicéas, strates des falaises, tour d'Office_Pistes, intérieur des gares.
