-- ModuleScript : ReplicatedStorage/Shared/EggChoice (LOT 18 « monétisation transparente » : œufs GARANTIS, module PUR, aucun service Roblox)
-- Décision de l'utilisateur (audit/D_DECISIONS_UTILISATEUR.md §2) : plus AUCUN hasard payant. Les 9 œufs payants (EggR2..EggDivine) deviennent des PALIERS
-- DE PRIX (même id, même prix) : le joueur choisit AVANT paiement la créature exacte qu'il reçoit.
--   Système A « œuf garanti » : n'importe quelle créature de la rareté du palier (liste complète, espèces ouvertes maintenant).
--   Système B « trois au choix » : trois créatures de la rareté, rotation DÉTERMINISTE par jour UTC (Park-Miller 48271 mod 2^31-1, graine = jour et rareté).
-- Le serveur valide la sélection (espèce dans l'offre), la garde EN ATTENTE par produit (profil d.eggSel, sauvegardé avant l'invite), puis ProcessReceipt
-- livre EXACTEMENT cette espèce : taille Normale, sans mutation, niveau 1 (la force vient du niveau gagné en jouant). Aucun tirage dans ce module.
-- Style : pas de `+=`, pas de `continue`, pas de math.atan2, aucun générateur aléatoire (compatibilité lupa).
local E = {}

-- Palier de prix -> rareté de l'œuf (identique à Shop.EFFECTS / Config.SHOP eggTier). Ordre d'affichage = prix croissant.
E.KEYS = { "EggR2", "EggR3", "EggR4", "EggR5", "ExclusiveEgg", "EggR7", "EggSecret", "EggExclusive", "EggDivine" }
E.TIER_OF = { EggR2 = 2, EggR3 = 3, EggR4 = 4, EggR5 = 5, ExclusiveEgg = 6, EggR7 = 7, EggSecret = 8, EggExclusive = 9, EggDivine = 10 }
E.MODES = { A = true, B = true }
E.TRIO = 3 -- créatures de l'offre B
E.SELECT_SECONDS = 600 -- une sélection ouvre l'invite d'achat pendant 10 min
E.KEEP_SECONDS = 7 * 86400 -- une sélection reste livrable 7 jours (reçu traité après une déconnexion ou un redémarrage de serveur)
E.SIZE, E.MUT, E.LEVEL = 2, 1, 1 -- taille Normale (Config.SIZES[2]), aucune mutation (Config.MUTS[1]), niveau 1
E.PM_A, E.PM_M = 48271, 2147483647

function E.tierOf(key)
	return type(key) == "string" and E.TIER_OF[key] or nil
end
function E.keyOfTier(tier)
	for _, k in ipairs(E.KEYS) do
		if E.TIER_OF[k] == tier then
			return k
		end
	end
	return nil
end
local function isInt(x)
	return type(x) == "number" and x == x and x % 1 == 0
end

-- Espèces de la rareté proposées MAINTENANT (open = fenêtres d'événement / de saison ouvertes, calculées par le serveur ; nil = aucune).
function E.listA(Config, key, open)
	local tier = E.tierOf(key)
	if not tier then
		return {}
	end
	if type(Config.speciesPool) == "function" then
		return Config.speciesPool(tier, open)
	end
	local out = {}
	for i, p in ipairs(Config.PETS or {}) do
		if p.tier == tier then
			out[#out + 1] = i
		end
	end
	return out
end

-- Graine Park-Miller dans [1, 2^31 - 2] (multiplication en double précision : 48271 x 2^31 < 2^53).
local function nextPm(x)
	return (x * E.PM_A) % E.PM_M
end
function E.seed(day, tier)
	local d = isInt(day) and day or 0
	local s = (d * 7919 + (isInt(tier) and tier or 0) * 104729) % (E.PM_M - 1)
	if s < 0 then
		s = s + (E.PM_M - 1)
	end
	return s + 1
end

-- Offre B du jour `day` (jour UTC = os.time() // 86400) : 3 espèces distinctes de la rareté, mêmes pour tous les joueurs et tous les serveurs ce jour-là.
function E.trio(Config, key, day, open)
	local pool = E.listA(Config, key, open)
	local list = {}
	for i, v in ipairs(pool) do
		list[i] = v
	end
	if #list <= E.TRIO then
		return list
	end
	local x = E.seed(day, E.tierOf(key))
	for i = 1, E.TRIO do
		x = nextPm(x)
		local j = i + (x % (#list - i + 1))
		list[i], list[j] = list[j], list[i]
	end
	local out = {}
	for i = 1, E.TRIO do
		out[i] = list[i]
	end
	return out
end

local function contains(list, v)
	for _, x in ipairs(list) do
		if x == v then
			return true
		end
	end
	return false
end

-- Validation d'une sélection envoyée par le client. sel = { mode = "A"|"B", key = clé de palier (ou tier = rareté), sp = indice d'espèce }.
-- Retourne (true, clé, espèce, mode) ou (false, motif) : "args" | "mode" | "key" | "species" | "offer".
function E.validate(Config, sel, day, open)
	if type(sel) ~= "table" then
		return false, "args"
	end
	local mode = sel.mode
	if type(mode) ~= "string" or not E.MODES[mode] then
		return false, "mode"
	end
	local key = sel.key
	if key == nil and isInt(sel.tier) then
		key = E.keyOfTier(sel.tier)
	end
	if type(key) ~= "string" or not E.TIER_OF[key] then
		return false, "key"
	end
	local sp = sel.sp
	if sp == nil then
		sp = sel.speciesIdx
	end
	if not isInt(sp) or sp < 1 or type(Config.PETS) ~= "table" or not Config.PETS[sp] then
		return false, "species"
	end
	if Config.PETS[sp].tier ~= E.TIER_OF[key] then
		return false, "offer"
	end
	local allowed = mode == "B" and E.trio(Config, key, day, open) or E.listA(Config, key, open)
	if not contains(allowed, sp) then
		return false, "offer"
	end
	return true, key, sp, mode
end

---------------------------------------------------------------- Sélections en attente (profil d.eggSel = { [clé] = { sp, m, at } })
function E.setPending(store, key, mode, sp, now)
	if type(store) ~= "table" or not E.TIER_OF[key] or not isInt(sp) or not isInt(now) then
		return false
	end
	store[key] = { sp = sp, m = mode == "B" and "B" or "A", at = now }
	return true
end
-- Sélection valable pour OUVRIR l'invite (10 min) : entrée ou nil.
function E.freshPending(store, key, now)
	local e = type(store) == "table" and store[key] or nil
	if type(e) == "table" and isInt(e.sp) and isInt(e.at) and isInt(now) and now >= e.at and now - e.at <= E.SELECT_SECONDS then
		return e
	end
	return nil
end
-- Espèce à livrer pour un reçu de `key` : la sélection en attente (7 jours), sinon le PREMIER choix de l'offre B du jour (jamais un tirage).
-- La sélection est consommée. Retourne (espèce, "choice" | "fallback") ou (nil, "none") si la rareté n'a aucune espèce ouverte.
function E.resolve(Config, store, key, day, now, open)
	local tier = E.tierOf(key)
	if not tier then
		return nil, "none"
	end
	local e = type(store) == "table" and store[key] or nil
	if type(e) == "table" and isInt(e.sp) and isInt(e.at) and isInt(now) and now - e.at <= E.KEEP_SECONDS and now >= e.at - 60
		and type(Config.PETS) == "table" and Config.PETS[e.sp] and Config.PETS[e.sp].tier == tier then
		store[key] = nil -- consommée : un reçu = une créature
		return e.sp, "choice"
	end
	if type(store) == "table" then
		store[key] = nil -- sélection périmée ou invalide : retirée
	end
	local t = E.trio(Config, key, day, open)
	if t[1] then
		return t[1], "fallback"
	end
	for i, p in ipairs(Config.PETS or {}) do -- aucune espèce ouverte (fenêtre d'événement fermée après le paiement) : première espèce de la rareté
		if p.tier == tier then
			return i, "fallback"
		end
	end
	return nil, "none"
end
-- Assainit une table de sélections chargée d'une sauvegarde (clés connues, espèce de la bonne rareté, moins de 7 jours). Idempotent.
function E.sanitize(Config, saved, now)
	local out = {}
	if type(saved) ~= "table" then
		return out
	end
	for _, key in ipairs(E.KEYS) do
		local e = saved[key]
		if type(e) == "table" and isInt(e.sp) and isInt(e.at) and type(Config.PETS) == "table" and Config.PETS[e.sp] and Config.PETS[e.sp].tier == E.TIER_OF[key]
			and (not isInt(now) or (now - e.at <= E.KEEP_SECONDS and e.at <= now + 60)) then
			out[key] = { sp = e.sp, m = e.m == "B" and "B" or "A", at = e.at }
		end
	end
	return out
end

---------------------------------------------------------------- Fiche d'une créature (affichage) et textes
-- Battle (facultatif) : STATS, SPECIES_TYPE, SPECIES_SKILL, SKILLS, TYPE_LABEL, TYPE_EMOJI. Stats au NIVEAU 1, taille Normale, sans mutation.
function E.card(Config, idx, Battle)
	local def = type(Config.PETS) == "table" and Config.PETS[idx] or nil
	if type(def) ~= "table" then
		return nil
	end
	local tierDef = Config.TIERS and Config.TIERS[def.tier] or nil
	local c = {
		sp = idx, name = def.name, emoji = def.emoji, tier = def.tier, tierName = tierDef and tierDef.name or "?", income = def.inc,
		size = Config.SIZES and Config.SIZES[E.SIZE] and Config.SIZES[E.SIZE].name or "Normal", mutation = "aucune", level = E.LEVEL,
	}
	if type(Battle) == "table" then
		local st = Battle.STATS and Battle.STATS[def.tier]
		if st then
			c.hp, c.atk, c.spd = st.hp, st.atk, st.spd
		end
		local ty = Battle.SPECIES_TYPE and Battle.SPECIES_TYPE[idx]
		if ty then
			c.type = (Battle.TYPE_LABEL and Battle.TYPE_LABEL[ty]) or ty
			c.typeEmoji = Battle.TYPE_EMOJI and Battle.TYPE_EMOJI[ty] or ""
		end
		local sk = Battle.SPECIES_SKILL and Battle.SPECIES_SKILL[idx]
		if sk and Battle.SKILLS and Battle.SKILLS[sk] then
			c.skill = Battle.SKILLS[sk].name
		end
	end
	return c
end
-- « Tu reçois : … » : contenu EXACT d'un achat d'œuf garanti (aucun mot de hasard).
function E.receiveText(Config, idx)
	local c = E.card(Config, idx)
	if not c then
		return "Tu reçois : ?"
	end
	return string.format("Tu reçois : %s (%s), dans un œuf garanti. Taille %s, sans mutation, niveau 1.", c.name, c.tierName, c.size) -- lot 20 : sans emoji de créature
end
-- Ligne de fiche (stats et capacité), pour l'écran de choix.
function E.statsText(c)
	if type(c) ~= "table" then
		return ""
	end
	local bits = { string.format("Revenu %s/s", tostring(c.income)) }
	if c.hp then
		bits[#bits + 1] = string.format("PV %d · Attaque %d · Vitesse %d (niveau 1)", c.hp, c.atk, c.spd)
	end
	if c.type then
		bits[#bits + 1] = "Type " .. (c.typeEmoji or "") .. c.type .. (c.skill and (" · Capacité : " .. c.skill) or "")
	end
	return table.concat(bits, "\n")
end

return E
