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
