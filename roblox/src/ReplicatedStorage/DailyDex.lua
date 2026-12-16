-- ModuleScript : ReplicatedStorage/DailyDex (2026-12-16, « défi des espèces du jour », lié au Grand Index)
-- Règles PURES, partagées serveur / client (le serveur décide de tout ; le client ne fait qu'afficher DailyDex.view) :
--   * chaque jour UTC (date du SERVEUR : os.time() // 86400), le joueur reçoit 3 espèces cibles d'UNE rareté du Grand Index (Config.indexSpecies) ;
--   * rareté cible = la plus haute rareté du Grand Index STRICTEMENT inférieure à sa meilleure rareté découverte (Config.dexTopTier), dont l'œuf coûte
--     au plus `budgetSeconds` de revenu (atteignable dans la session) ; sinon la rareté inférieure, au pire Commun. Jamais au-dessus de ce qu'il a déjà eu :
--     le défi n'avance pas la courbe de rareté figée par le propriétaire (1er Épique 5-7 min, 2e ~20 min, 1er Légendaire ~1 h) ;
--   * espèces tirées par une permutation déterministe du jour (même jour + même rareté = mêmes espèces pour tous, sujet de discussion entre joueurs),
--     les espèces PAS ENCORE découvertes passant devant (chaque défi fait avancer le Grand Index tant qu'il reste des espèces à trouver) ;
--   * réussi en faisant éclore UNE des 3 espèces ; garantie anti-malchance : `guarantee` éclosions de la rareté cible ou mieux suffisent aussi ;
--   * récompense EXISTANTE, versée d'office à la réussite (aucun bouton, aucune friction) : les pièces d'une mission du jour (Config.QUEST_FLOOR ou
--     150 s de revenu, même calcul) et un œuf de la rareté cible (inférieure à la meilleure rareté du joueur) ; rien à acheter, rien en Robux.
-- État sauvegardé `dd` (Data.lua, SANS changement de version : absent = aucun défi encore, assaini par DailyDex.sanitize) :
--   { d = jour UTC, t = rareté cible, s = { 3 indices d'espèces }, g = éclosions comptées pour la garantie, st = 0 en cours | 2 réussi et payé }.
-- Pas d'affectation composée ni de saut de boucle (lanceur lupa des tests).
local DailyDex = {}

DailyDex.DEFAULTS = { picks = 3, guarantee = 5, budgetSeconds = 600, maxTier = 8, minPlayed = 360, rewardIncomeSeconds = 150 }

local function isnum(x)
	return type(x) == "number" and x == x and x > -math.huge and x < math.huge
end

local function cfg(Config)
	local c = type(Config) == "table" and type(Config.DAILY_DEX) == "table" and Config.DAILY_DEX or {}
	local out = {}
	for k, v in pairs(DailyDex.DEFAULTS) do
		out[k] = isnum(c[k]) and c[k] or v
	end
	return out
end
DailyDex.cfg = cfg

-- Espèces du Grand Index d'une rareté (ordre de Config.PETS).
function DailyDex.pool(Config, tier)
	local out = {}
	if type(Config) ~= "table" or type(Config.PETS) ~= "table" or not isnum(tier) then
		return out
	end
	for i, p in ipairs(Config.PETS) do
		if type(p) == "table" and p.tier == tier and Config.indexSpecies(i) then
			out[#out + 1] = i
		end
	end
	return out
end

-- Rareté cible du jour. top = meilleure rareté découverte, income = revenu par seconde (serveur).
function DailyDex.tierFor(Config, top, income)
	local C = cfg(Config)
	local inc = isnum(income) and income > 0 and income or 0
	local maxT = math.min(math.floor(isnum(top) and top or 0) - 1, math.floor(C.maxTier))
	for t = maxT, 2, -1 do
		local price = Config.EGG_PRICE and Config.EGG_PRICE[t]
		if isnum(price) and price > 0 and price <= inc * C.budgetSeconds and #DailyDex.pool(Config, t) > 0 then
			return t
		end
	end
	return 1
end

-- Générateur Park-Miller (48271, 2^31 - 1) : produits < 2^47, exacts en flottant (Luau) comme en entier (lupa).
local function prng(seed)
	local st = seed % 2147483647
	if st <= 0 then
		st = st + 2147483646
	end
	return function()
		st = (st * 48271) % 2147483647
		return st
	end
end

-- 3 espèces du jour (indices), non découvertes d'abord, ordre fixé par (jour, rareté).
function DailyDex.pick(Config, day, tier, dex)
	local C = cfg(Config)
	local list = DailyDex.pool(Config, tier)
	local nextInt = prng(math.floor(isnum(day) and day or 0) * 7919 + math.floor(isnum(tier) and tier or 1) * 104729 + 17)
	for i = #list, 2, -1 do
		local j = (nextInt() % i) + 1
		list[i], list[j] = list[j], list[i]
	end
	local known = type(dex) == "table" and dex or {}
	local fresh, old = {}, {}
	for _, idx in ipairs(list) do
		if known[tostring(idx)] ~= nil then
			old[#old + 1] = idx
		else
			fresh[#fresh + 1] = idx
		end
	end
	local out = {}
	for _, src in ipairs({ fresh, old }) do
		for _, idx in ipairs(src) do
			if #out < C.picks then
				out[#out + 1] = idx
			end
		end
	end
	return out
end

-- Nouveau défi du jour.
function DailyDex.new(Config, day, top, income, dex)
	local t = DailyDex.tierFor(Config, top, income)
	return { d = math.floor(day), t = t, s = DailyDex.pick(Config, day, t, dex), g = 0, st = 0 }
end

-- État sauvegardé assaini (nil si absent ou inutilisable : un nouveau défi sera créé). Idempotent.
function DailyDex.sanitize(Config, raw)
	if type(raw) ~= "table" or not isnum(raw.d) or not isnum(raw.t) or type(raw.s) ~= "table" then
		return nil
	end
	local C = cfg(Config)
	local nT = type(Config) == "table" and Config.TIER_COUNT or 10
	local t = math.floor(raw.t)
	if raw.d < 0 or raw.d > 1e6 or t < 1 or t > nT then
		return nil
	end
	local s, seen = {}, {}
	for k = 1, math.min(#raw.s, C.picks) do
		local idx = raw.s[k]
		if isnum(idx) and idx % 1 == 0 and not seen[idx] and Config.PETS[idx] and Config.PETS[idx].tier == t and Config.indexSpecies(idx) then
			s[#s + 1] = idx
			seen[idx] = true
		end
	end
	local g = isnum(raw.g) and math.floor(math.min(math.max(raw.g, 0), C.guarantee)) or 0
	return { d = math.floor(raw.d), t = t, s = s, g = g, st = raw.st == 2 and 2 or 0 }
end

-- Défi à jour pour `today` : rend (état, changé). Un état d'un autre jour est remplacé (le défi d'hier, réussi ou non, est terminé ; sa récompense a déjà
-- été versée d'office à la réussite : rien n'est perdu).
function DailyDex.ensure(Config, st, today, top, income, dex)
	if not isnum(today) then
		return st, false
	end
	today = math.floor(today)
	if type(st) == "table" and st.d == today then
		return st, false
	end
	return DailyDex.new(Config, today, top, income, dex), true
end

-- Une éclosion (espèce petIdx) : "done" si le défi vient d'être réussi (espèce cible, ou garantie atteinte), "prog" si la garantie a avancé, nil sinon.
function DailyDex.onHatch(Config, st, today, petIdx)
	if type(st) ~= "table" or st.st ~= 0 or not isnum(today) or st.d ~= math.floor(today) or not isnum(petIdx) then
		return nil
	end
	local def = Config.PETS[petIdx]
	if type(def) ~= "table" then
		return nil
	end
	for _, idx in ipairs(st.s) do
		if idx == petIdx then
			st.st = 2
			st.how = "species"
			return "done"
		end
	end
	if isnum(def.tier) and def.tier >= st.t and def.event == nil then
		local C = cfg(Config)
		st.g = math.min(C.guarantee, (st.g or 0) + 1)
		if st.g >= C.guarantee then
			st.st = 2
			st.how = "guarantee"
			return "done"
		end
		return "prog"
	end
	return nil
end

-- Récompense (calcul serveur) : pièces d'une mission du jour + un œuf de la rareté cible.
function DailyDex.reward(Config, st, income)
	local C = cfg(Config)
	local inc = isnum(income) and income > 0 and income or 0
	local floor0 = isnum(Config.QUEST_FLOOR) and Config.QUEST_FLOOR or 60
	return { coins = math.floor(math.max(floor0, inc * C.rewardIncomeSeconds)), egg = type(st) == "table" and isnum(st.t) and st.t or 1 }
end

-- Le défi est-il proposé à ce joueur ? (tutoriel fini, quelques minutes de jeu : il arrive APRÈS l'œuf Épique offert, comme objectif suivant).
function DailyDex.eligible(Config, played, tutorialBusy)
	return tutorialBusy ~= true and isnum(played) and played >= cfg(Config).minPlayed
end

-- Modèle d'affichage (client) : nil si pas de défi pour `today`. modelKey(idx) -> clé d'icône (facultatif).
function DailyDex.view(Config, st, today, dex, modelKey)
	if type(st) ~= "table" or not isnum(today) or st.d ~= math.floor(today) or type(st.s) ~= "table" then
		return nil
	end
	local C = cfg(Config)
	local known = type(dex) == "table" and dex or {}
	local tierName = Config.TIERS[st.t] and Config.TIERS[st.t].name or ""
	local species = {}
	for _, idx in ipairs(st.s) do
		local p = Config.PETS[idx]
		if type(p) == "table" then
			local k = known[tostring(idx)] ~= nil
			species[#species + 1] = { idx = idx, name = k and p.name or "???", known = k, tier = p.tier, iconKey = type(modelKey) == "function" and modelKey(idx) or nil }
		end
	end
	local done = st.st == 2
	local fresh = 0
	for _, s in ipairs(species) do
		if not s.known then
			fresh = fresh + 1
		end
	end
	return {
		done = done,
		tier = st.t,
		tierName = tierName,
		species = species,
		g = st.g or 0,
		goal = C.guarantee,
		title = done and "Défi du jour réussi" or "Défi du jour : 1 de ces espèces",
		text = done and "Récompense reçue. Nouveau défi demain." or ("Fais éclore une de ces espèces (œuf " .. tierName .. ")."),
		guaranteeText = done and "" or ("Ou " .. C.guarantee .. " œufs " .. tierName .. " ou mieux : " .. math.min(st.g or 0, C.guarantee) .. "/" .. C.guarantee),
		newText = fresh > 0 and (fresh == 1 and "1 nouvelle espèce pour le Grand Index" or (fresh .. " nouvelles espèces pour le Grand Index")) or "",
		frac = done and 1 or math.min(1, (st.g or 0) / C.guarantee),
	}
end

return DailyDex
