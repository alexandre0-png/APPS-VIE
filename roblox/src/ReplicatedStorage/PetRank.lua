-- ModuleScript : ReplicatedStorage/Shared/PetRank   (lot 20 : écran « Classement de mes pets », ouvert depuis la Collection)
-- Logique PURE (aucun service Roblox, testée hors Roblox : tests/lot20.luau) : une ligne par pet de la base (emplacements k = "p"), avec rareté, puissance
-- de combat (Battle.power : pv + 3 x attaque + 2 x vitesse, stats réelles de Battle.unit : taille, mutation, niveau d'XP), PV / ATQ / VIT, type, compétence,
-- clé d'icône PNG de l'espèce (IconKeys.species) et de son type (Config.TYPE_ICON). AUCUN emoji de créature : le client affiche l'icône PNG, sinon rien.
-- Tri stable (égalités départagées par le numéro d'emplacement) sur une des clés de PetRank.SORTS ; affichage seulement (le serveur n'est jamais appelé).
-- Lua 5.x compatible (pas de +=, pas de continue).
local PetRank = {}

-- Clés de tri (ordre des pastilles) : libellé court (lisible sur téléphone) et sens (true = décroissant).
PetRank.SORTS = {
	{ key = "power", label = "Puissance", desc = true },
	{ key = "rarity", label = "Rareté", desc = true },
	{ key = "hp", label = "PV", desc = true },
	{ key = "atk", label = "ATQ", desc = true },
	{ key = "spd", label = "VIT", desc = true },
	{ key = "type", label = "Type", desc = false },
}
PetRank.DEFAULT = "power"
PetRank.MAX_ROWS = 60 -- au-delà : lignes suivantes résumées (mobile : défilement raisonnable)

local function sortDef(key)
	for _, s in ipairs(PetRank.SORTS) do
		if s.key == key then
			return s
		end
	end
	return PetRank.SORTS[1]
end
PetRank.sortDef = sortDef

-- Pastille suivante / précédente (manette : gâchettes) ; dir = 1 ou -1.
function PetRank.step(key, dir)
	local n = #PetRank.SORTS
	local idx = 1
	for i, s in ipairs(PetRank.SORTS) do
		if s.key == key then
			idx = i
		end
	end
	idx = ((idx - 1 + (dir or 1)) % n) + 1
	return PetRank.SORTS[idx].key
end

-- Lignes du classement. deps = { Config, Battle, IconKeys } ; slots = state.slots ; cap = state.cap (défaut : #slots). Jamais d'erreur (pet inconnu ignoré).
function PetRank.rows(deps, slots, cap)
	local Config, Battle, IK = deps.Config, deps.Battle, deps.IconKeys
	local out = {}
	if type(Config) ~= "table" or type(Config.PETS) ~= "table" or type(slots) ~= "table" then
		return out
	end
	local n = type(cap) == "number" and cap or #slots
	for i = 1, n do
		local sl = slots[i]
		local def = type(sl) == "table" and sl.k == "p" and Config.PETS[sl.p] or nil
		if def then
			local u = nil
			if type(Battle) == "table" and type(Battle.unit) == "function" then
				local ok, res = pcall(Battle.unit, Config, { p = sl.p, s = sl.s or 2, m = sl.m or 1, x = sl.x }, 1)
				u = ok and res or nil
			end
			local hp, atk, spd = u and u.maxHp or 0, u and u.atk or 0, u and u.spd or 0
			local ty = u and u.type or (Battle and Battle.SPECIES_TYPE and Battle.SPECIES_TYPE[sl.p]) or nil
			local skill = u and u.skill or nil
			local tier = Config.TIERS and Config.TIERS[def.tier] or nil
			local name = def.name
			if type(Config.petName) == "function" then
				local okN, nm = pcall(Config.petName, sl.p, sl.s or 2, sl.m or 1)
				if okN and type(nm) == "string" then
					name = nm
				end
			end
			local typeLabel = ty and Battle and Battle.TYPE_LABEL and Battle.TYPE_LABEL[ty] or ty
			local skillName = skill and Battle and Battle.SKILLS and Battle.SKILLS[skill] and Battle.SKILLS[skill].name or nil
			if skillName == nil and Battle and type(Battle.specialName) == "function" and (ty or skill) then
				local okS, sn = pcall(Battle.specialName, ty, skill)
				skillName = okS and sn or nil
			end
			out[#out + 1] = {
				slot = i, p = sl.p, s = sl.s or 2, m = sl.m or 1, level = u and u.level or 1,
				name = name, tier = def.tier, tierName = tier and tier.name or "", tierColor = tier and tier.color or nil,
				hp = hp, atk = atk, spd = spd, power = (u and Battle.power) and Battle.power({ hp = hp, atk = atk, spd = spd }) or 0,
				type = ty, typeLabel = typeLabel or "?", typeIcon = ty and Config.TYPE_ICON and Config.TYPE_ICON[ty] or nil,
				skill = skill, skillName = skillName or "?",
				iconKey = (IK and type(IK.species) == "function") and IK.species(Config.BESTIARY, sl.p) or nil,
				badges = (IK and type(IK.badges) == "function") and IK.badges(Config, sl.s or 2, sl.m or 1) or {},
			}
		end
	end
	return out
end

-- Valeur de tri d'une ligne pour une clé.
local function value(r, key)
	if key == "rarity" then
		return (r.tier or 0) * 1e9 + (r.power or 0) -- à rareté égale : la plus puissante d'abord
	elseif key == "type" then
		return r.typeLabel or ""
	end
	return r[key] or 0
end

-- Trie `rows` en place (tri STABLE : égalité -> numéro d'emplacement croissant) et numérote les rangs (r.rank). Retourne rows.
function PetRank.sort(rows, key)
	local def = sortDef(key)
	local k = def.key
	table.sort(rows, function(a, b)
		local va, vb = value(a, k), value(b, k)
		if va ~= vb then
			if def.desc then
				return va > vb
			end
			return va < vb
		end
		if k == "type" and a.power ~= b.power then
			return a.power > b.power
		end
		return a.slot < b.slot
	end)
	for i, r in ipairs(rows) do
		r.rank = i
	end
	return rows
end

-- Texte de la ligne (2 lignes courtes, lisibles sur téléphone) : rareté et puissance, puis PV / ATQ / VIT, type et compétence. Sans emoji de créature.
function PetRank.lines(r, fmt)
	local f = type(fmt) == "function" and fmt or tostring
	local l1 = r.tierName .. " · niv. " .. r.level .. " · Puissance " .. f(math.floor(r.power + 0.5))
	local l2 = "PV " .. f(r.hp) .. " · ATQ " .. f(r.atk) .. " · VIT " .. f(r.spd) .. " · " .. r.typeLabel .. " · " .. r.skillName
	return l1, l2
end

return PetRank
