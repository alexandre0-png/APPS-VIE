-- PurchaseGuards : garde-fous des achats Robux. Logique pure, testée sous Lune.
--   * PromptGuard : un seul achat « en attente » par joueur et par produit (pas de double paiement par second clic) ;
--   * priceMismatch : le prix réel (GetProductInfoAsync) doit être le prix configuré, ou un prix régional plausible en dessous ;
--   * seasonSaleOpen : le Season Pass premium n'est pas vendu juste avant la fin de la saison.

local PurchaseGuards = {}

-- ===== PromptGuard =====
local PromptGuard = {}
PromptGuard.__index = PromptGuard
PurchaseGuards.PromptGuard = PromptGuard

-- now() : secondes ; ttl : durée maximale d'attente d'un achat (au-delà, un nouvel essai est permis).
function PromptGuard.new(now: () -> number, ttl: number)
	return setmetatable({ now = now, ttl = ttl, pending = {} }, PromptGuard)
end

local function keyOf(userId: number, key: string): string
	return userId .. ":" .. key
end

-- Réserve l'achat. Retour : true, ou false si un achat du même produit est déjà en attente pour ce joueur.
function PromptGuard:begin(userId: number, key: string): boolean
	local k = keyOf(userId, key)
	local at = self.pending[k]
	if at and self.now() - at < self.ttl then
		return false
	end
	self.pending[k] = self.now()
	return true
end

-- Fenêtre fermée : sans achat, la réservation est levée ; payé, elle reste jusqu'à `settle` (reçu traité) ou ttl.
function PromptGuard:finish(userId: number, key: string, purchased: boolean)
	if not purchased then
		self.pending[keyOf(userId, key)] = nil
	end
end

-- Reçu traité (accordé) : réservation levée ; le contrôle « déjà possédé » prend le relais.
function PromptGuard:settle(userId: number, key: string)
	self.pending[keyOf(userId, key)] = nil
end

function PromptGuard:forget(userId: number)
	local prefix = userId .. ":"
	for k in self.pending do
		if string.sub(k, 1, #prefix) == prefix then
			self.pending[k] = nil
		end
	end
end

-- ===== Prix réel =====
-- Prix régionaux (documentation « Regional pricing ») : jamais au-dessus du prix de base, jamais plus de 70 % en dessous.
PurchaseGuards.RegionalFloor = 0.3

-- info : table de MarketplaceService:GetProductInfoAsync (PriceInRobux). Retour : écart ?, prix réel (nombre) ou nil, régional ?.
--   * réel > configuré : toujours une mauvaise configuration (le joueur paierait plus que prévu) : vente bloquée ;
--   * réel entre 30 % et 100 % du configuré : prix régional légitime, la vente continue (l'écran lit le prix réel) ;
--   * réel < 30 % du configuré (0 compris) : aucun prix régional n'y descend : vente bloquée.
function PurchaseGuards.priceMismatch(def, info): (boolean, number?, boolean?)
	local real = if type(info) == "table" then info.PriceInRobux else nil
	if type(real) ~= "number" then
		return false, nil, false -- information indisponible : on ne bloque pas sur une réponse absente
	end
	local regional = real < def.robux and real >= math.floor(def.robux * PurchaseGuards.RegionalFloor)
	return real ~= def.robux and not regional, real, regional
end

-- ===== Saison =====
-- season : Config/Season.Current (endsAt en os.time, 0 = fin non annoncée ; noSaleDays). Retour : vente ouverte ?
function PurchaseGuards.seasonSaleOpen(season, now: number): boolean
	if type(season.endsAt) ~= "number" or season.endsAt <= 0 then
		return true -- aucune fin annoncée
	end
	local days = season.noSaleDays or 3
	return season.endsAt - now > days * 86400
end

return PurchaseGuards
