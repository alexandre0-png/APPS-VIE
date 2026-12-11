-- ZooState : etat du zoo evolutif et utilitaires communs (logique PURE, aucun service Roblox).
-- Tout est decide par le serveur : le client n'envoie que des identifiants et des cases, jamais un montant ni un temps.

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
		calendar = { start = now or 0, cycle = 1, claimed = {}, bought = {}, rewarded = {} },
		robuxGrants = {}, -- [idRecu] = cleProduit : achats Robux confirmes cote serveur (aucun identifiant Roblox ici)
	}
end

return ZooState
