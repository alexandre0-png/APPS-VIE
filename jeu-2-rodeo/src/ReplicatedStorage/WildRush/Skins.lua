-- Skins : droits cosmetiques permanents achetes en Robux (logique pure, sans Roblox).
-- Un droit s'ecrit uniquement cote serveur, sur recu confirme (Purchases). Le client ne fait que demander l'equipement
-- d'un skin possede. Aucun skin ne donne de progression : cosmetique seulement.
local Skins = {}

Skins.MAX_OWNED = 32
Skins.MAX_EQUIPPED = 16

-- Kind : "tier" (apparence applicable a toute espece), "boss" (apparence du Lion ancestral), "animal" (animal cosmetique exclusif).
-- Species : espece sur laquelle le skin s'equipe ("*" = toutes). Un animal cosmetique n'est pas equipable (pas de modele).
Skins.List = {
	{ Id = "gold", Name = "Skin doré", Kind = "tier", Species = "*", Color = { 255, 205, 60 } },
	{ Id = "neon", Name = "Skin néon", Kind = "tier", Species = "*", Color = { 60, 255, 190 } },
	{ Id = "crystal", Name = "Skin cristallin", Kind = "tier", Species = "*", Color = { 150, 225, 255 } },
	-- Teintes offertes par un Game Pass (calculees depuis la possession du passe, jamais stockees) : confort cosmetique.
	{
		Id = "pass_mountslot",
		Name = "Teinte Écurie (pass)",
		Kind = "tier",
		Species = "*",
		Color = { 205, 140, 80 },
		PassKey = "MountSlot",
	},
	{
		Id = "pass_dailybonus",
		Name = "Teinte Aube (pass)",
		Kind = "tier",
		Species = "*",
		Color = { 255, 170, 90 },
		PassKey = "DailyBonus",
	},
	{
		Id = "pass_custompack",
		Name = "Teinte Aurore (pass)",
		Kind = "tier",
		Species = "*",
		Color = { 235, 120, 220 },
		PassKey = "CustomPack",
	},
	{
		Id = "pass_season",
		Name = "Teinte Saison (pass)",
		Kind = "tier",
		Species = "*",
		Color = { 255, 90, 90 },
		PassKey = "SeasonPremium",
	},
	{ Id = "mythic_animal", Name = "Teinte mythique", Kind = "tier", Species = "*", Color = { 255, 70, 200 } },
	{
		Id = "boss_classique",
		Name = "Lion ancestral classique",
		Kind = "boss",
		Species = "Lion",
		BossSkin = "classique",
		Color = { 205, 205, 205 },
	},
	{
		Id = "boss_rare",
		Name = "Lion ancestral rare",
		Kind = "boss",
		Species = "Lion",
		BossSkin = "rare",
		Color = { 70, 140, 255 },
	},
	{
		Id = "boss_epique",
		Name = "Lion ancestral épique",
		Kind = "boss",
		Species = "Lion",
		BossSkin = "epique",
		Color = { 180, 90, 255 },
	},
	{
		Id = "boss_legendaire",
		Name = "Lion ancestral légendaire",
		Kind = "boss",
		Species = "Lion",
		BossSkin = "legendaire",
		Color = { 255, 150, 30 },
	},
}

-- Droits effectifs = droits achetes + teintes des Game Passes possedes (passKeys : liste de cles ShopCatalog).
function Skins.withPasses(owned, passKeys)
	local out = {}
	for _, id in ipairs(owned or {}) do
		table.insert(out, id)
	end
	local have = {}
	for _, key in ipairs(passKeys or {}) do
		have[key] = true
	end
	for _, s in ipairs(Skins.List) do
		if s.PassKey and have[s.PassKey] and not Skins.owns(out, s.Id) then
			table.insert(out, s.Id)
		end
	end
	return out
end

-- Contenu du pack de 3 skins.
Skins.PACK3 = { "gold", "neon", "crystal" }

function Skins.find(id)
	if type(id) ~= "string" then
		return nil
	end
	for _, s in ipairs(Skins.List) do
		if s.Id == id then
			return s
		end
	end
	return nil
end

-- Liste de droits nettoyee : identifiants connus, uniques, ordre conserve, borne.
function Skins.clean(list)
	local out, seen = {}, {}
	if type(list) == "table" then
		for i = 1, math.min(#list, 200) do
			local id = list[i]
			if Skins.find(id) and not seen[id] and #out < Skins.MAX_OWNED then
				seen[id] = true
				table.insert(out, id)
			end
		end
	end
	return out
end

function Skins.owns(owned, id)
	if type(owned) == "table" then
		for _, v in ipairs(owned) do
			if v == id then
				return true
			end
		end
	end
	return false
end

-- Ajoute des droits (idempotent : un droit deja possede ne change rien). Renvoie la liste des droits nouvellement ajoutes.
function Skins.grant(owned, ids)
	local added = {}
	for _, id in ipairs(ids or {}) do
		if Skins.find(id) and not Skins.owns(owned, id) and #owned < Skins.MAX_OWNED then
			table.insert(owned, id)
			table.insert(added, id)
		end
	end
	return added
end

-- Un skin possede peut-il etre equipe sur cette espece ? Renvoie (ok, raison).
function Skins.canEquip(owned, species, skinId)
	local skin = Skins.find(skinId)
	if skin == nil then
		return false, "skin inconnu"
	end
	if type(species) ~= "string" or species == "" or #species > 32 then
		return false, "espece invalide"
	end
	if not Skins.owns(owned, skinId) then
		return false, "skin non possede"
	end
	if skin.Species == nil then
		return false, "non equipable"
	end
	if skin.Species ~= "*" and skin.Species ~= species then
		return false, "autre espece"
	end
	return true, nil
end

-- Equipe (skinId) ou retire (skinId = nil) le skin d'une espece. Renvoie (true) ou (false, raison). Modifie `equipped`.
function Skins.equip(equipped, owned, species, skinId)
	if skinId == nil then
		if type(species) ~= "string" or species == "" or #species > 32 then
			return false, "espece invalide"
		end
		equipped[species] = nil
		return true, nil
	end
	local ok, reason = Skins.canEquip(owned, species, skinId)
	if not ok then
		return false, reason
	end
	if equipped[species] == nil then
		local n = 0
		for _ in pairs(equipped) do
			n += 1
		end
		if n >= Skins.MAX_EQUIPPED then
			return false, "trop d'especes equipees"
		end
	end
	equipped[species] = skinId
	return true, nil
end

-- Equipement nettoye contre les droits : retire les entrees non possedees ou incompatibles (apres reconnexion).
function Skins.cleanEquipped(equipped, owned)
	local out = {}
	if type(equipped) == "table" then
		for species, id in pairs(equipped) do
			if type(species) == "string" and Skins.canEquip(owned, species, id) then
				out[species] = id
			end
		end
	end
	return out
end

-- Skin equipe pour une espece (ou nil), apres controle de possession.
function Skins.equippedFor(equipped, owned, species)
	local id = type(equipped) == "table" and equipped[species] or nil
	if id ~= nil and Skins.canEquip(owned, species, id) then
		return Skins.find(id)
	end
	return nil
end

return Skins
