-- ZooState : etat du zoo evolutif et utilitaires communs (logique PURE, aucun service Roblox).
-- Tout est decide par le serveur : le client n'envoie que des identifiants et des cases, jamais un montant ni un temps.

local ZooData, Islands
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	Islands = require(script.Parent:WaitForChild("Islands"))
else
	ZooData = require("./ZooData")
	Islands = require("./Islands")
end

local ZooState = {}

ZooState.VERSION = 1
ZooState.MAX_CASH = 1e9
ZooState.MAX_COINS = 1e12 -- meme plafond que Profile.MAX_COINS
ZooState.MAX_COUNT = 9999
ZooState.TICKET_MIN = 0
ZooState.TICKET_MAX = 50
ZooState.TICKET_DEFAULT = 5
ZooState.DEFAULT_NAME = "Mon zoo"

function ZooState.isNumber(v)
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

function ZooState.deepCopy(value)
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in pairs(value) do
		copy[k] = ZooState.deepCopy(v)
	end
	return copy
end

function ZooState.clamp(v, lo, hi)
	if v < lo then
		return lo
	elseif v > hi then
		return hi
	end
	return v
end

-- Jour (UTC) d'un horodatage serveur.
function ZooState.dayKey(now)
	return math.floor(now / 86400)
end

-- Generateur pseudo-aleatoire deterministe injecte (LCG) : tests reproductibles. Retourne une fonction () -> [0,1).
function ZooState.rng(seed)
	local s = math.floor(seed or 1) % 2147483647
	if s <= 0 then
		s += 2147483646
	end
	return function()
		s = (s * 48271) % 2147483647
		return s / 2147483647
	end
end

-- Livre UN decor exclusif (ZooData.BonusDecor[key]), une seule fois : le drapeau est ecrit AVANT l'ajout a l'inventaire.
-- Retourne true si le decor vient d'etre livre, false (aucun effet) si la cle est inconnue ou le decor deja livre.
function ZooState.grantBonus(state, key)
	local id = type(key) == "string" and ZooData.BonusDecor[key] or nil
	if id == nil or type(state) ~= "table" then
		return false
	end
	state.bonusGrants = state.bonusGrants or {}
	if state.bonusGrants[key] then
		return false
	end
	state.bonusGrants[key] = true
	state.inventory[id] = math.min((state.inventory[id] or 0) + 1, ZooState.MAX_COUNT)
	return true
end

-- JETONS D'AMELIORATION (P3, Jeu-2-Rodeo-IMPL-HABITATS-P3.md) -----------------------------------------------------------
-- Aux niveaux 2 et 4 de chaque ile, la recompense de niveau donne UN jeton (cle "Ile@niveau", ex. "Savanna@2") : il monte
-- d'un niveau un habitat d'une espece de CETTE ile, sans pieces ni tirage, jusqu'au niveau TOKEN_MAX_LEVEL seulement.
-- Etat : tokenGrants[cle] = true (jeton livre) et tokenUsed[cle] = true (jeton utilise), deux ensembles qui ne font que
-- grandir (fusion ZooSave : union) ; UpgradeTokens = nombre de jetons disponibles (champ plat, toujours RECALCULE :
-- livres - utilises, jamais lu tel quel dans une sauvegarde). Un simple compteur fusionne par maximum rendrait un jeton
-- deja depense (sauvegarde plus ancienne avec 1 jeton, session a 0) : d'ou les deux ensembles.
ZooState.TOKEN_LEVELS = { 2, 4 }
ZooState.TOKEN_MAX_LEVEL = 4

function ZooState.tokenKey(island, level)
	return tostring(island) .. "@" .. tostring(level)
end

-- (ile, niveau) d'une cle de jeton valide (ile de progression active, niveau 2 ou 4), sinon nil.
function ZooState.parseTokenKey(key)
	if type(key) ~= "string" or #key > 32 then
		return nil
	end
	local island, lv = string.match(key, "^(%a+)@(%d)$")
	local level = tonumber(lv)
	if island == nil or Islands.Names[island] == nil then
		return nil
	end
	for _, l in ipairs(ZooState.TOKEN_LEVELS) do
		if l == level then
			return island, level
		end
	end
	return nil
end

-- Ile de progression d'un habitat (espece du zoo), ou nil (espece inconnue ou d'une ile en sommeil).
function ZooState.islandOfHabitat(id)
	local sp = type(id) == "string" and ZooData.SpeciesById[id] or nil
	local island = sp and Islands.ofZone(sp.Island) or nil
	return (island ~= nil and Islands.Names[island] ~= nil) and island or nil
end

local function tokenSets(state)
	state.tokenGrants = type(state.tokenGrants) == "table" and state.tokenGrants or {}
	state.tokenUsed = type(state.tokenUsed) == "table" and state.tokenUsed or {}
	return state.tokenGrants, state.tokenUsed
end

-- Cles des jetons DISPONIBLES (livres, pas utilises), triees ; island (optionnel) : seulement ceux de cette ile.
function ZooState.tokenKeys(state, island)
	local out = {}
	if type(state) ~= "table" then
		return out
	end
	local grants, used = tokenSets(state)
	for key, v in pairs(grants) do
		local isl = ZooState.parseTokenKey(key)
		if v == true and isl and used[key] ~= true and (island == nil or isl == island) then
			table.insert(out, key)
		end
	end
	table.sort(out)
	return out
end

-- Recalcule le champ plat UpgradeTokens (jetons disponibles). Retourne ce nombre.
function ZooState.refreshTokens(state)
	local n = #ZooState.tokenKeys(state)
	state.UpgradeTokens = n
	return n
end

-- Livre le jeton du niveau `level` de l'ile `island`, une seule fois (idempotent). true si livre maintenant.
function ZooState.grantToken(state, island, level)
	local key = ZooState.tokenKey(island, level)
	if type(state) ~= "table" or ZooState.parseTokenKey(key) == nil then
		return false
	end
	local grants = tokenSets(state)
	if grants[key] then
		return false
	end
	grants[key] = true
	ZooState.refreshTokens(state)
	return true
end

-- Validation d'une utilisation : ok, raison, cle du jeton qui serait consomme (le premier dans l'ordre des cles).
function ZooState.canUseToken(state, id)
	if type(id) ~= "string" or ZooData.SpeciesById[id] == nil then
		return false, "unknown_species"
	end
	local h = state.habitats[id]
	if h == nil then
		return false, "locked"
	end
	local island = ZooState.islandOfHabitat(id)
	local keys = island and ZooState.tokenKeys(state, island) or {}
	if #keys == 0 then
		return false, "no_token"
	end
	if h.level >= ZooState.TOKEN_MAX_LEVEL then
		return false, "token_max_level" -- un jeton ne sert jamais au-dela du niveau 4
	end
	return true, nil, keys[1]
end

-- Utilise un jeton sur l'habitat `id` : +1 niveau, aucun cout. Retour { ok, reason, level, receipt } ; receipt permet
-- l'annulation EXACTE (ZooState.undoToken) si l'ecriture de la sauvegarde echoue.
function ZooState.useToken(state, id)
	local good, reason, key = ZooState.canUseToken(state, id)
	if not good then
		return { ok = false, reason = reason }
	end
	local _, used = tokenSets(state)
	local h = state.habitats[id]
	local before = h.level
	used[key] = true
	h.level = before + 1
	ZooState.refreshTokens(state)
	return { ok = true, level = h.level, receipt = { key = key, species = id, before = before } }
end

-- Annule exactement une utilisation (echec d'ecriture) : jeton rendu, niveau d'avant remis s'il n'a pas bouge depuis.
function ZooState.undoToken(state, receipt)
	if type(state) ~= "table" or type(receipt) ~= "table" or type(receipt.key) ~= "string" then
		return false
	end
	local _, used = tokenSets(state)
	used[receipt.key] = nil
	local h = state.habitats[receipt.species]
	if h and h.level == receipt.before + 1 then
		h.level = receipt.before
	end
	ZooState.refreshTokens(state)
	return true
end

function ZooState.new(now)
	return {
		version = ZooState.VERSION,
		name = ZooState.DEFAULT_NAME, -- nom du zoo : ne change que par un achat confirme (ZooActions "rename")
		theme = "safari", -- style general du zoo (parmi ZooData.Styles)
		-- habitats : [speciesId] = { level, decor = { decoId... }, style, since }
		habitats = {},
		-- layout : items = { { uid, id, x, z, r, species? } }, nextUid
		layout = { items = {}, nextUid = 1 },
		-- inventory : [decoId] = nombre possede (jamais perdu, y compris au renouvellement du calendrier)
		inventory = {},
		cash = 0, -- revenus encaisses par les visiteurs, en attente de collecte
		clean = 1, -- proprete 0..1
		reputation = 50, -- satisfaction moyenne lissee 0..100
		ticket = ZooState.TICKET_DEFAULT,
		lastTick = now or 0,
		chest = 0, -- niveau du coffre du zoo (0..2) : plafond hors ligne 4 h -> 5 h -> 6 h, achete en pieces
		stats = { days = {}, totals = { visitors = 0, revenue = 0, expenses = 0 } },
		-- calendrier (ZooCalendar) + serie de connexion du « Calendrier de retour » (ReturnCalendar) : streak = jours de
		-- calendrier consecutifs avec une reclamation, lastDay = dernier jour compte (index absolu, 0 = aucun), lastAt =
		-- heure serveur de la derniere reclamation (anti-recul d'horloge), best = meilleure serie
		calendar = {
			start = now or 0,
			cycle = 1,
			claimed = {},
			bought = {},
			rewarded = {},
			streak = 0,
			lastDay = 0,
			lastAt = 0,
			best = 0,
		},
		bonusGrants = {}, -- [cleDeLivraison] = true : decors exclusifs deja livres (ZooData.BonusDecor), jamais retire
		robuxGrants = {}, -- [idRecu] = cleProduit : achats Robux confirmes cote serveur (aucun identifiant Roblox ici)
		tokenGrants = {}, -- [cle "Ile@niveau"] = true : jetons d'amelioration livres (niveaux 2 et 4), jamais retire
		tokenUsed = {}, -- [cle] = true : jetons utilises, jamais retire
		UpgradeTokens = 0, -- jetons disponibles (recalcule : ZooState.refreshTokens)
	}
end

return ZooState
