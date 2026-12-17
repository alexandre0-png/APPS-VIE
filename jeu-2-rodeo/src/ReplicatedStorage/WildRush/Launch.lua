-- Launch : reglages de SORTIE du jeu, en un seul endroit (logique PURE, aucun service Roblox, testable sous Lune).
-- Un drapeau par fonction d'interface. Valeurs par defaut = « sortie basique » : interface simple, sans friction.
-- Tout est du MASQUAGE COTE CLIENT : le serveur, les sauvegardes et les produits ne changent pas. Pour rallumer une
-- fonction, passer son drapeau a true ici (aucune autre ligne de code a toucher). Doc : obsidian-studio/Jeux/
-- Jeu-2-Rodeo-IMPL-NETTOYAGE-CLIENT.md.
local Launch = {}

Launch.Flags = {
	PHOTO = false, -- bouton PHOTO en course + partie « photos » de l'album
	ANGER_BAR = false, -- jauge COLERE en course (la secousse de la monture reste, seule la barre disparait)
	SEASON_COUNTER = false, -- compteur « SAISON » (bateau, course) et ligne « POINTS DE SAISON » de l'ecran de fin
	TARGET_BANNER = false, -- bandeau « CIBLE / AUCUNE CIBLE » en vol (le surlignage jaune de l'animal reste)
	DISCOVERY_ZOOM = false, -- ralenti « decouverte » (camera fixe sur l'animal, bandes noires) : le cavalier sortait de l'image
	ZOO_TABS_ADVANCED = false, -- onglets Calendrier / Construire / Boutique du zoo, renommage et style du zoo
	MISSIONS_WEEKLY = false, -- onglet « Hebdomadaires » des missions
	ACHIEVEMENTS = false, -- onglet « Succès » des missions
	END_BUTTONS_EXTRA = false, -- boutons MONTURE et ZOO de l'ecran de fin (restent : REJOUER et RETOUR AU ZOO)
	BOSS_LINE_PERMANENT = false, -- ligne « BOSS » permanente sous JOUER (sinon : seulement quand le boss est debloque)
	SOON_ITEMS = false, -- articles « BIENTÔT » / « INDISPONIBLE » dans les boutiques
	PURCHASE_BANNERS_IN_MISSIONS = true, -- bannieres d'achat (Mule, Pack Premier Rodeo) en tete des missions : produits mis en vente le 2026-12-17
	PAUSE_BUTTON = true, -- bouton « II » en course : PAUSE SOLO validee par le serveur (remote Pause, PauseRules, reprise 3-2-1)
	DIAGNOSTICS = false, -- RenderDiag / HubDiag dans la console Output (a couper a la derniere publication)
}

-- Lecture sure : un nom inconnu vaut false (jamais d'erreur, jamais de fonction rallumee par une faute de frappe).
function Launch.on(name: string): boolean
	return Launch.Flags[name] == true
end

return Launch
