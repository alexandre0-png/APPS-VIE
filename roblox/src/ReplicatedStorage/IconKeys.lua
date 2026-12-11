-- ModuleScript : ReplicatedStorage/IconKeys (thème ICÔNES + ÉTIQUETTES, Jeu 1 / Chipe-Œufs)
-- MODULE DE DONNÉES PUR : aucun service Roblox. Fait correspondre chaque créature, chaque œuf et chaque PNJ à la clé de son icône PNG uploadée
-- (roblox/blender/uploaded_ids_icons_eclosion.json, 105 icônes approuvées : 91 pets, 10 œufs, 4 PNJ). Les identifiants sont dans Config.ICONS
-- (famille d'icônes unique, lot 27) ; le serveur les charge et publie leur URL, le client les affiche. Pas de clé connue = emoji de repli.
-- Le nom de la clé est le nom du modèle : pour une espèce, c'est Bestiary.MODEL_V2[indice] (source unique, déjà utilisée pour les modèles).
local IconKeys = {}

IconKeys.EGG_COUNT = 10 -- œufs oeuf_r1 à oeuf_r10 (une icône par rareté)

-- PNJ : clé de l'icône par archétype (mêmes modèles que Config.Assets.npcV2 : marchand, fermier, enfant, garde).
IconKeys.NPC = {
	pip = "npc_marchand_v2", -- Pip le Colporteur
	bruno = "npc_fermier_v2", -- Bruno le Costaud
	lina = "npc_enfant_v2", -- Lina la Dresseuse
	guard = "npc_garde_v2", -- gardes des zones (Gus, Mara, Zed)
}

-- Clé d'icône d'une espèce (indice 1..N) ; nil si l'indice ou la table de modèles est inconnu.
function IconKeys.species(Bestiary, idx)
	if type(Bestiary) ~= "table" or type(Bestiary.MODEL_V2) ~= "table" then
		return nil
	end
	local key = Bestiary.MODEL_V2[idx]
	if type(key) == "string" and key ~= "" then
		return key
	end
	return nil
end

-- Clé d'icône d'un œuf de rareté `tier` (entier 1..EGG_COUNT) ; nil sinon.
function IconKeys.egg(tier)
	if type(tier) ~= "number" or tier ~= math.floor(tier) or tier < 1 or tier > IconKeys.EGG_COUNT then
		return nil
	end
	return "oeuf_r" .. tostring(tier)
end

-- URL de l'icône publiée par le serveur (attribut du dossier Icons, clé = nom) ; nil si la clé est inconnue ou pas encore publiée.
function IconKeys.urlOf(folder, icons, key)
	if folder == nil or IconKeys.known(icons, key) == nil then
		return nil
	end
	local url = folder:GetAttribute(key)
	if type(url) == "string" and url ~= "" then
		return url
	end
	return nil
end

-- Lot 19 : icônes PNG des tailles, mutations et états de combat (Config.ICONS ui_taille_*, ui_mutation_*, ui_statut_*). Clés par NOM (stable), pas par indice.
IconKeys.SIZE = { Minuscule = "ui_taille_minuscule", Mini = "ui_taille_mini", Normal = "ui_taille_normal", Grand = "ui_taille_grand", ["Géant"] = "ui_taille_geant", Colossal = "ui_taille_colossal" }
IconKeys.MUTATION = { ["Doré"] = "ui_mutation_dore", ["Néon"] = "ui_mutation_neon", ["Arc-en-ciel"] = "ui_mutation_arc_en_ciel", Alien = "ui_mutation_alien", ["Céleste"] = "ui_mutation_celeste" } -- lot 20 : icône Céleste livrée
-- États du moteur de combat (BattleLayout.STATUS_ORDER) et repères d'affichage (K.O., soin, gel du spécial) ; brûlure / poison livrés mais AUCUN état du moteur ne les produit.
IconKeys.STATUS = { stun = "ui_statut_etourdi", guard = "ui_statut_garde", focus = "ui_statut_concentration", ko = "ui_statut_ko", heal = "ui_statut_soin", freeze = "ui_statut_gel", burn = "ui_statut_brulure", poison = "ui_statut_poison" }

-- Clé de l'icône de la taille d'indice `s` (Config.SIZES) ; nil si inconnue.
function IconKeys.size(Config, s)
	local z = type(Config) == "table" and type(Config.SIZES) == "table" and Config.SIZES[s] or nil
	return z and IconKeys.SIZE[z.name] or nil
end

-- Clé de l'icône de la mutation d'indice `m` (Config.MUTS) ; nil pour « aucune » (m = 1) ou un indice inconnu.
function IconKeys.mutation(Config, m)
	local z = type(Config) == "table" and type(Config.MUTS) == "table" and Config.MUTS[m] or nil
	return z and IconKeys.MUTATION[z.name] or nil
end

-- Clé de l'icône d'un état de combat (« stun », « guard », « focus », « ko »...) ; nil si inconnu.
function IconKeys.status(key)
	return type(key) == "string" and IconKeys.STATUS[key] or nil
end

-- Badges d'un pet (taille non normale puis mutation) : liste de clés d'icônes connues de `icons` (Config.ICONS), 0 à 2 éléments.
function IconKeys.badges(Config, s, m)
	local out = {}
	if s ~= 2 then
		local k = IconKeys.known(Config and Config.ICONS, IconKeys.size(Config, s))
		if k then
			out[#out + 1] = k
		end
	end
	local km = IconKeys.known(Config and Config.ICONS, IconKeys.mutation(Config, m))
	if km then
		out[#out + 1] = km
	end
	return out
end

-- La clé n'est retenue que si elle appartient à la famille d'icônes (Config.ICONS) : sinon nil, et l'appelant garde son emoji.
function IconKeys.known(icons, key)
	if type(key) == "string" and type(icons) == "table" and icons[key] ~= nil then
		return key
	end
	return nil
end

return IconKeys
