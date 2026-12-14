-- ZooState : etat du zoo evolutif et utilitaires communs (logique PURE, aucun service Roblox).
-- Tout est decide par le serveur : le client n'envoie que des identifiants et des cases, jamais un montant ni un temps.

local ZooData
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
else
	ZooData = require("./ZooData")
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
	}
end

return ZooState
