# Checklist test Studio — version figée (à exécuter par l'utilisateur ; RIEN n'est testé à ce jour)
Version : `claude/ski-integration` @ 4772348 + décisions du 2026-12-16 (branche `claude/ski-jeu3`). Cocher avec le résultat réel, noter chaque erreur d'Output telle quelle.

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

## Test 2 — après import des modèles
- [ ] Modèles à la place des repères (voir `GUIDE-IMPORT-MODELES.md`), tailles justes, FPS mobile émulé corrects.
- [ ] Défauts connus : neige des épicéas, strates des falaises, tour d'Office_Pistes, intérieur des gares.
