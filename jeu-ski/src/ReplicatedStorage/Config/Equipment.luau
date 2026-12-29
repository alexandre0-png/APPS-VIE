--!strict
-- Config/Equipment : pose des modèles Blender de l'équipement (assets/src/make_equipement.py) à la place des pavés de secours.
-- Purement visuel, commun à tous les objets d'un même emplacement (la boutique ne change que la couleur) : aucun effet de jeu.
-- offset : position de l'origine Blender du modèle dans le repère du PAVÉ remplacé (axes Roblox, studs). Relevé sur un vrai serveur :
--   le pivot du modèle importé EST cette origine (semelle du ski, centre de la tête, pointe du bâton…), axes (x, y, z) -> (-x, z, y).
--   Le pavé garde donc la seule définition de l'emprise et du point d'attache (GlisseEquipment, AvatarLook) ; vérifié par
--   tests/equipement.luau. Modèle absent, refusé ou pas encore chargé : le pavé reste.
-- shadow : clé de la pièce qui porte l'ombre (une seule par objet, les autres n'en projettent pas).
local Equipment = {
	Prefix = "Equip_",
	Tint = "Coque", -- seule clé teintée (topsheet, coque) : carres, fixations, sangles et écran gardent leur matière
	TintAttribute = "EquipTeinte", -- posé sur toute pièce qui suit la couleur de l'objet (pavés compris)
	FallbackAttribute = "EquipRepli", -- posé sur le dossier tant qu'un pavé attend son modèle
	MaxParts = 5,
	Models = {
		Equip_Ski = { offset = { 0, -0.06, 0 }, shadow = "Noir" },
		Equip_Snowboard = { offset = { 0, -0.09, 0 }, shadow = "Noir" },
		Equip_Baton = { offset = { 0, -1.6, 0 } },
		Equip_Casque = { offset = { 0, -0.55, 0 }, shadow = "Coque" },
		Equip_Masque = { offset = { 0, 0, 0 } },
		Equip_Sac = { offset = { 0, 0, 0 }, shadow = "Coque" },
		Equip_Cou = { offset = { 0, 0, 0 } },
		Equip_Fixation = { offset = { 0, 0, 0 } },
		Equip_Botte = { offset = { 0, 0, 0 } },
	} :: { [string]: { offset: { number }, shadow: string? } },
}

return Equipment
