# Direction artistique — photoréalisme (instruction utilisateur, 2026-12-16)
Cible : une vraie station alpine photographiée (Courchevel, Val Thorens, Tignes, Les Arcs, Val d'Isère). Planche de référence fournie : vue aérienne, village et station, pistes damées, snowpark, forêt enneigée, sommet, remontées, freeride. Interdits : low poly, cartoon, stylisé, jouet/miniature, textures simplifiées, rendu plastique. La planche « Méchant Feu/Glace/Nature » jointe au même message est cartoon : elle contredit ces interdits et n'est PAS une référence.

## Écart avec l'existant (honnête)
- Les 38 FBX actuels (≤ 40 pièces, couleur unie × texture 512², pas de normal/roughness) ne répondent pas à la consigne : arbres en plaques de neige, falaises en strates. Ils servent de volumes de substitution, pas de rendu final.
- Aucun réglage `Lighting`/`Atmosphere`/post-process n'existe dans le jeu (seul le profil d'ombres de `SettingsApply`). Pas de ciel ni d'ambiances.
- Le terrain est généré par `TrackKit`/`TrackBuilder` ; matériaux et traces de ski non traités.
- Limite Roblox : pas de volumétrique natif complet, pas de neige déformable. Le plafond réaliste est : `Lighting.Technology = Future`, `Atmosphere`, `Sky`, `Bloom`/`ColorCorrection`/`SunRays`/`DepthOfField`, SurfaceAppearance PBR (albedo, normal, roughness, metalness), terrain `Snow`/`Glacier`/`Rock`, décals de traces, particules de neige.

## Chantiers (propriétaire → livrable)
1. **Éclairage et ambiances** (Technique, session « Ambiances ») : 6 presets implémentés (jour bleu, haute altitude froide, coucher de soleil, brouillard épais, chutes de neige, nuit éclairée) avec ciel, nuages, neige bornée, éclairages de nuit par tags, transitions et profils qualité mobile. État : code et tests logiques seulement ; AUCUN rendu n'a été vérifié dans Studio, le photoréalisme n'est donc pas acquis (valeurs de départ à régler à l'œil, skybox photo à fournir). Checklist : `docs/AMBIANCE-STUDIO.md`.
2. **Matériaux PBR** (Blender, session de gestion) : refaire textures neige/roche/bois/béton/verre/métal en PBR 1024–2048, bake normal map, SurfaceAppearance.
3. **Modèles** : arbres à feuillage dense (cartes alpha + neige fondue dans la silhouette), falaises sculptées (displacement + bake), bâtiments avec architecture savoyarde réelle (balcons, bardage, béton, verre), remontées conformes (pylônes à galets, télécabines Poma/Doppelmayr).
4. **Terrain et pistes** (Montagne) : matériaux Snow/Rock selon pente, damage en bandes, traces, relief de crêtes.
5. **Budget** : LOD, `StreamingEnabled`, plafonds triangles par modèle relevés (> 3 k LOD0 autorisé si LOD1/LOD2 ≤ 600/200), contrôle mobile. Contrainte « 40 pièces » à lever pour les modèles texturés PBR (un MeshPart unique par matériau).

## Livraison
Par lots (village, remontées, forêt, falaises, sommet), chaque lot testé dans Studio par l'utilisateur avant le lot suivant. Rien n'est promis comme photoréaliste avant ce test visuel.

## Lot 1 — remontées (en cours, 2026-12-16)
- **Gondola_Cabin v2** : `assets/fbx_v2/Gondola_Cabin.fbx` (15 pièces, 2792 triangles, 8×9×8 studs), source `assets/src/make_lift_pbr.py` (+ `lib_ski.diff` : peinture vernie, alu brossé). Caisse arrondie peinte, pare-chocs caoutchouc, montants alu, joints de portes, banquettes, toit bombé, fourche de suspente et pince. Rendus : `assets/apercu/Gondola_Cabin_v0/v1.png`.
- **Limites reconnues** : l'empreinte reste carrée (spec 8×9×8 de `DecorModels`) ; le vitrage est un volume plein, pas encore une coque fine ; aucune texture PBR (normal/roughness) générée, couleurs unies + matériaux de rendu Blender. Ce n'est pas encore du photoréalisme, c'est la première étape géométrique.
- **Pylon_Lift_A/B v2** : `assets/fbx_v2/` (17 pièces chacun ; 5162 et 6056 triangles, au-dessus du budget d'origine de 3 k : à couvrir par un LOD1 ≤ 600 avant intégration). Mât tubulaire conique en viroles bridées, fondation béton avec platine et boulons, échelle de sécurité, plateforme à garde-corps, traverse avec deux balanciers à 5 galets caoutchouc chacun, bande rouge de balisage et balise. Tailles 4×40×4 et 5×55×5 respectées.
- **Textures PBR** : `assets/textures_pbr/` (acier, peinture, caoutchouc_pbr, béton ; albedo, normal, roughness, metalness en 1024², tuilables), générées par `assets/src/make_textures_pbr.py`. Procédurales : elles ne sont pas encore posées sur les FBX (à faire dans Studio via SurfaceAppearance, avec la teinte `Color3` de la pièce pour la peinture). Visuel non vérifié en jeu.
- **Pylon_Lift_A/B_LOD1** : 516 triangles, 8 pièces (mât à 6 pans, 2 galets par balancier, sans garde-corps ni échelle).
- **Chair_3/4/6 v2** : 11 pièces, 1084 triangles chacun, 7/9/13 × 7 × 4 studs. Assise et dossier rembourrés, accoudoirs, repose-pieds caoutchouc, barre de sécurité, cadre alu, suspente en V et pince.
- **Gondola_Cabin_LOD1** : 9 pièces, 748 triangles (cible 600 : un peu au-dessus).
- **Gares v2 (géométrie corrigée, détail photoréaliste non refait)** : `fbx_v2/Gondola_StationBottom/Top.fbx` (29 et 28 pièces, 2537 et 2377 triangles, 70×30×40). Cohérent avec `LiftLogic` : voie montante en y = −4 et voie de retour en y = +4 (RETURN_OFFSET = 8), ouvertures de 18×12 aux deux extrémités (cabines de 8 studs), roue de renvoi de rayon 4,4 entre les voies, rails à y = ±4, quai côté −Y. Vérifié par rendu axial (passage dégagé). **Placement à coder (Montagne)** : l'ancre de LiftService (`bottom`/`top`) est la voie montante ; le modèle doit être tourné pour que son axe X suive la ligne et décalé de 4 studs latéralement pour que sa voie montante passe sur l'ancre, sens droite/gauche à vérifier dans Studio.
- **Reste du lot** : habillage photoréaliste des gares (béton, acier, façade vitrée, PBR).
