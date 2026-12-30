-- Shared/AvatarLook : apparence du personnage à partir de l'équipement (Boutique). Logique PURE, testée sous Lune.
-- Calcule UNE description (teintes de membres + petites pièces simples) ; la construction des Parts est faite par
-- ServerScriptService/Boutique/AvatarRenderer. Aucun modèle 3D requis, cosmétique pur (aucune donnée de performance).
--   * La teinte d'un objet vient de sa RARETÉ (visuelle), légèrement variée par objet ; les objets de DÉPART ne teintent rien
--     (le joueur garde l'apparence de son avatar) ;
--   * une couleur personnalisée (passe Station VIP) l'emporte sur la teinte de rareté et colore aussi un objet de départ ;
--   * budget de pièces par personnage : MaxParts (priorité casque, masque, sac, bâtons, accessoire).

local AvatarLook = {}

AvatarLook.MaxParts = 8
AvatarLook.FolderName = "BoutiqueLook" -- dossier du personnage qui porte ces pièces

-- Petites pièces sans importance au loin (World/RemoteGearClient) ; `partName` = « Nom » (pavé) ou « Nom_Clé » (modèle). Le casque, les bottes et
-- les skis ou la planche n'en font pas partie : la silhouette d'un joueur ne change pas.
local SMALL: { [string]: boolean } = { Masque = true, Sac = true, BatonG = true, BatonD = true, Accessoire = true, FixationG = true, FixationD = true }
function AvatarLook.isSmallGear(partName: string): boolean
	return SMALL[string.match(partName, "^([^_]+)") or partName] == true
end

-- Teinte par rareté (visuelle uniquement).
AvatarLook.RarityTint = {
	common = { 196, 204, 212 },
	uncommon = { 110, 190, 120 },
	rare = { 80, 150, 230 },
	epic = { 165, 100, 225 },
	legendary = { 238, 192, 72 },
}

-- Parties du corps teintées (noms R15 puis R6 ; les noms absents sont ignorés par le rendu).
AvatarLook.Groups = {
	torso = { "UpperTorso", "LowerTorso", "Torso" },
	arms = { "LeftUpperArm", "LeftLowerArm", "RightUpperArm", "RightLowerArm", "Left Arm", "Right Arm" },
	legs = { "LeftUpperLeg", "LeftLowerLeg", "RightUpperLeg", "RightLowerLeg", "Left Leg", "Right Leg" },
	hands = { "LeftHand", "RightHand" },
	feet = { "LeftFoot", "RightFoot" },
}

local function variant(id: string): number
	local n = 0
	for i = 1, #id do
		n += string.byte(id, i)
	end
	return n % 5 -- 0..4
end

-- Teinte d'un objet : rareté, éclaircie de 0..8 % selon l'objet. nil pour un objet de départ.
function AvatarLook.itemTint(item): { number }?
	if item == nil or item.source == "starter" then
		return nil
	end
	local base = AvatarLook.RarityTint[item.rarity]
	if not base then
		return nil
	end
	local k = 1 + variant(item.id) * 0.02
	return {
		math.min(255, math.floor(base[1] * k + 0.5)),
		math.min(255, math.floor(base[2] * k + 0.5)),
		math.min(255, math.floor(base[3] * k + 0.5)),
	}
end

local function paletteRgb(colorsCfg, id: any): { number }?
	if type(id) ~= "string" then
		return nil
	end
	for _, c in colorsCfg.Palette do
		if c.id == id then
			return table.clone(c.rgb)
		end
	end
	return nil
end

-- equipped : { [clé] = itemId } ; colors : couleurs EFFECTIVES { jacket?, helmet?, pants? } (vides sans le passe) ;
-- discipline : "ski" | "snowboard" | nil.
-- Signature stable de ce qui est rendu (même équipement, mêmes couleurs, même discipline = même texte) : évite de
-- détruire et recréer les pièces à chaque écriture sans rapport (XP, missions...).
function AvatarLook.signature(equipped, colors, discipline: string?): string
	local function sorted(t)
		local keys = {}
		for k in t or {} do
			table.insert(keys, k)
		end
		table.sort(keys)
		local out = {}
		for _, k in keys do
			table.insert(out, k .. "=" .. tostring(t[k]))
		end
		return table.concat(out, ",")
	end
	return (discipline or "-") .. "|" .. sorted(equipped) .. "|" .. sorted(colors)
end

-- Teinte de la traînée (effet de glisse) : couleur de rareté de l'objet ; densité d'émission de base par rareté (particules/s, avant
-- l'échelle de réglages du joueur). Plafond ABSOLU TRAIL_MAX_RATE : aucune rareté ne dépasse ce débit (cosmétique, pas de coût caché).
AvatarLook.TrailRate = { common = 6, uncommon = 8, rare = 10, epic = 12, legendary = 14 }
AvatarLook.TrailMaxRate = 14

-- Retour : { tints = { torso?, arms?, legs?, hands?, feet?, vehicle? : rgb },
--            parts = { { name, model, attach, shape, size, offset, offsetR6?, rgb } } (held : tenu en main, orienté par Shared/PoleGrip ; model : Config/Equipment ; shape et size : pavé de secours),
--            trail = { rgb, rate }? }
-- rig : "R15" (défaut) | "R6" ; en R6 il n'y a pas de pied séparé : les chaussures deviennent deux petites pièces.
-- Le budget MaxParts s'applique par GROUPES de pièces (une paire n'est jamais coupée en deux), par ordre de priorité.
function AvatarLook.compute(items, colorsCfg, equipped, colors, discipline: string?, rig: string?)
	local tints, parts = {}, {}
	local function item(key: string)
		local id = equipped[key]
		return if type(id) == "string" then items.byId(id) else nil
	end
	colors = colors or {}
	local board = discipline == "snowboard"
	local r6 = rig == "R6"

	-- Teintes de membres
	local jacket = paletteRgb(colorsCfg, colors.jacket) or AvatarLook.itemTint(item("jacket"))
	if jacket then
		tints.torso = jacket
		tints.arms = jacket
	end
	local pants = paletteRgb(colorsCfg, colors.pants) or AvatarLook.itemTint(item("pants"))
	if pants then
		tints.legs = pants
	end
	local gloves = AvatarLook.itemTint(item("gloves"))
	if gloves then
		tints.hands = gloves
	end
	local bootsItem = item(if board then "boots_board" else "boots_ski")
	local boots = AvatarLook.itemTint(bootsItem)
	if boots and not r6 then
		tints.feet = boots
	end
	local vehicle = AvatarLook.itemTint(item(if board then "snowboard" else "skis"))
	if vehicle then
		tints.vehicle = vehicle
	end

	-- Petites pièces, par GROUPES et par ordre de priorité ; le budget coupe la fin (groupe entier ou rien)
	local groups = {}
	local function group(...)
		table.insert(groups, { ... })
	end
	local helmetColor = paletteRgb(colorsCfg, colors.helmet) or AvatarLook.itemTint(item("helmet"))
	if helmetColor then
		group({ name = "Casque", model = "Equip_Casque", attach = "Head", shape = "Block", size = { 1.3, 0.55, 1.3 }, offset = { 0, 0.55, 0 }, rgb = helmetColor })
	end
	local goggles = AvatarLook.itemTint(item("goggles"))
	if goggles then
		group({ name = "Masque", model = "Equip_Masque", attach = "Head", shape = "Block", size = { 1.25, 0.3, 0.2 }, offset = { 0, 0.05, -0.62 }, rgb = goggles })
	end
	local bag = AvatarLook.itemTint(item("bag"))
	if bag then
		group({ name = "Sac", model = "Equip_Sac", attach = "Torso", shape = "Block", size = { 1.2, 1.4, 0.6 }, offset = { 0, 0.1, 0.75 }, rgb = bag })
	end
	if not board then
		local poles = AvatarLook.itemTint(item("poles"))
		if poles then
			group(
				{ name = "BatonG", model = "Equip_Baton", held = true, attach = "LeftHand", shape = "Block", size = { 0.15, 3.2, 0.15 }, offset = { 0, -0.5, 0 }, rgb = poles },
				{ name = "BatonD", model = "Equip_Baton", held = true, attach = "RightHand", shape = "Block", size = { 0.15, 3.2, 0.15 }, offset = { 0, -0.5, 0 }, rgb = poles }
			)
		end
	end
	local accessory = AvatarLook.itemTint(item("accessory"))
	if accessory then
		group({ name = "Accessoire", model = "Equip_Cou", attach = "Torso", shape = "Block", size = { 1.1, 0.35, 0.9 }, offset = { 0, 0.95, 0 }, rgb = accessory })
	end
	-- Fixations : une plaque sous chaque pied (skis ou planche selon la discipline)
	local bindings = AvatarLook.itemTint(item(if board then "bindings_board" else "bindings_ski"))
	if bindings then
		group(
			{ name = "FixationG", model = "Equip_Fixation", attach = "LeftFoot", shape = "Block", size = { 0.9, 0.18, 1.1 }, offset = { 0, -0.2, 0 }, offsetR6 = { 0, -0.95, 0 }, rgb = bindings },
			{ name = "FixationD", model = "Equip_Fixation", attach = "RightFoot", shape = "Block", size = { 0.9, 0.18, 1.1 }, offset = { 0, -0.2, 0 }, offsetR6 = { 0, -0.95, 0 }, rgb = bindings }
		)
	end
	-- Chaussures en R6 (pas de pied à teinter) : deux petits blocs à la base des jambes
	if boots and r6 then
		group(
			{ name = "BotteG", model = "Equip_Botte", attach = "LeftFoot", shape = "Block", size = { 1.05, 0.55, 1.15 }, offset = { 0, -0.7, 0 }, offsetR6 = { 0, -0.7, 0 }, rgb = boots },
			{ name = "BotteD", model = "Equip_Botte", attach = "RightFoot", shape = "Block", size = { 1.05, 0.55, 1.15 }, offset = { 0, -0.7, 0 }, offsetR6 = { 0, -0.7, 0 }, rgb = boots }
		)
	end
	for _, g in groups do
		if #parts + #g <= AvatarLook.MaxParts then
			for _, spec in g do
				table.insert(parts, spec)
			end
		end
	end

	-- Traînée (effet de glisse) : description seulement ; l'émetteur est construit côté client (échelle des réglages du joueur)
	local trail
	local trailItem = item("trail")
	local trailRgb = AvatarLook.itemTint(trailItem)
	if trailRgb then
		local rate = AvatarLook.TrailRate[(trailItem :: any).rarity] or AvatarLook.TrailRate.common
		trail = { rgb = trailRgb, rate = math.min(rate, AvatarLook.TrailMaxRate) }
	end
	return { tints = tints, parts = parts, trail = trail }
end

return AvatarLook
