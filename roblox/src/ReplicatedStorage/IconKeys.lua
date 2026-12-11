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

-- La clé n'est retenue que si elle appartient à la famille d'icônes (Config.ICONS) : sinon nil, et l'appelant garde son emoji.
function IconKeys.known(icons, key)
	if type(key) == "string" and type(icons) == "table" and icons[key] ~= nil then
		return key
	end
	return nil
end

return IconKeys
