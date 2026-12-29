-- Shared/UI/PriceModel : prix RÉELS des produits Robux, lus chez le joueur (pur, dépendances injectées, testé sous Lune).
-- Roblox applique des prix régionaux aux passes et aux produits : seul un appel CLIENT à GetProductInfoAsync
-- donne le prix que CE joueur paiera (la fenêtre d'achat Roblox reste la référence). En attendant : « R$ … » ; lecture
-- impossible : prix de base de Config/Products. Le prix affiché ne décide de rien : le serveur valide et Roblox encaisse.
--
-- deps = { fetch = (id, kind "gamepass"|"product") -> info (peut suspendre et lever une erreur), spawn, delay, now }

local PriceModel = {}
PriceModel.__index = PriceModel

PriceModel.Refresh = 600 -- s : durée de vie d'un prix lu
PriceModel.RetryAfter = 30 -- s : nouvel essai (à la prochaine ouverture de l'écran) après un échec
PriceModel.Timeout = 6 -- s : au-delà, prix de base ; une réponse tardive est quand même prise
PriceModel.Pending = "R$ …"

function PriceModel.new(deps)
	return setmetatable({ d = deps, entries = {}, onChange = nil :: ((string) -> ())? }, PriceModel)
end

-- Prix exploitable d'une réponse GetProductInfoAsync, ou nil.
function PriceModel.priceOf(info: any): number?
	local p = if type(info) == "table" then info.PriceInRobux else nil
	if type(p) == "number" and p == p and p >= 0 and p < 1e9 then
		return math.floor(p)
	end
	return nil
end

local function changed(self, key: string)
	if self.onChange then
		self.onChange(key)
	end
end

-- rows : { { key, id, kind } }. Lance les lectures manquantes en parallèle (Roblox les regroupe) ; ne suspend jamais.
function PriceModel:request(rows)
	for _, row in rows do
		local key, id, kind = row.key, row.id, row.kind
		local e = self.entries[key]
		local due = e == nil or (not e.loading and self.d.now() - e.at >= (if e.failed then PriceModel.RetryAfter else PriceModel.Refresh))
		if due and type(id) == "number" and id > 0 then
			local old = e and e.robux
			e = { loading = true, failed = false, robux = old, at = self.d.now() } -- rafraîchissement : l'ancien prix reste affiché
			self.entries[key] = e
			local mine = e
			self.d.spawn(function()
				local ok, info = pcall(self.d.fetch, id, kind)
				if self.entries[key] ~= mine then
					return -- remplacée par une lecture plus récente
				end
				local price = if ok then PriceModel.priceOf(info) else nil
				mine.loading = false
				mine.failed = price == nil
				mine.at = self.d.now()
				mine.robux = price or mine.robux
				changed(self, key)
			end)
			self.d.delay(PriceModel.Timeout, function()
				if self.entries[key] == mine and mine.loading then
					mine.loading, mine.failed, mine.at = false, true, self.d.now()
					changed(self, key)
				end
			end)
		end
	end
end

-- Texte du prix. base : prix de Config/Products (repli). Jamais demandé (id absent) : prix de base.
function PriceModel:label(key: string, base: number): string
	local e = self.entries[key]
	if e and e.robux then
		return "R$ " .. tostring(e.robux)
	elseif e and e.loading then
		return PriceModel.Pending
	end
	return "R$ " .. tostring(base)
end

return PriceModel
