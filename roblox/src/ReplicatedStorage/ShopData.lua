-- ModuleScript : ReplicatedStorage/Shared/ShopData (LOT 16, boutique pure : DONNÉES, aucun service Roblox)
-- VUE sur le catalogue de Config.SHOP, SOURCE UNIQUE des ids, prix (R$), catégories et drapeaux de TOUS les achats de la boutique. Avant : copie volontaire
-- de Config.SHOP alignée par un test (deux listes à tenir à jour) ; maintenant ShopData.ENTRIES EST Config.SHOP (même table), rien n'est recopié.
-- En Roblox (client comme serveur), le module requiert Config, son voisin dans Shared (Config ne requiert jamais ShopData : aucun cycle). Hors Roblox
-- (tests purs, sans `script`), `ShopData.bind(Config)` branche le catalogue. Config pose lui-même ces champs dans Config.PRODUCTS / Config.PASSES.
-- Drapeaux : random = achat masqué et refusé si PolicyService restreint (LOT 18 : toujours false) ; once = achat unique à vie ; season = achat unique PAR
-- saison (season.premium = n) ; eggTier = rareté FIXE de l'œuf vendu ; retired = retiré de la vente. Aucun plafond d'achat : seuls `once` et `season` limitent.
local D = { ENTRIES = {} }

-- Champs de catalogue recopiés par merge() dans PRODUCTS / PASSES : D.FIELDS EST Config.SHOP_FIELDS (liste unique, posée par bind ; vide avant).
D.FIELDS = {}

-- Branche le catalogue de `config` (Config.SHOP) et sa liste de champs (Config.SHOP_FIELDS). Retourne le module. Config absent ou sans SHOP :
-- catalogue vide (jamais d'erreur).
function D.bind(config)
	local ok = type(config) == "table"
	D.ENTRIES = (ok and type(config.SHOP) == "table") and config.SHOP or {}
	D.FIELDS = (ok and type(config.SHOP_FIELDS) == "table") and config.SHOP_FIELDS or {}
	return D
end

-- Fusionne le catalogue dans config.PRODUCTS / config.PASSES (idempotent ; Config.lua le fait déjà au chargement). `info` (ShopInfo) fournit name / desc
-- des entrées qui n'en ont pas. Catalogue lu dans config.SHOP (sinon celui branché par bind).
function D.merge(config, info)
	config.PRODUCTS = config.PRODUCTS or {}
	config.PASSES = config.PASSES or {}
	local entries = type(config.SHOP) == "table" and config.SHOP or D.ENTRIES
	local fields = type(config.SHOP_FIELDS) == "table" and config.SHOP_FIELDS or D.FIELDS
	for key, e in pairs(entries) do
		local bag = e.kind == "pass" and config.PASSES or config.PRODUCTS
		local def = bag[key] or {}
		bag[key] = def
		for _, f in ipairs(fields) do
			def[f] = e[f]
		end
		if info and info[key] then
			def.name = def.name or info[key].title
			def.desc = def.desc or info[key].def
		end
	end
	return config
end

-- Roblox : catalogue branché sur le vrai Config dès le require (sous pcall : un échec laisse un catalogue vide, sans erreur).
if script ~= nil then
	pcall(function()
		D.bind(require(script.Parent:WaitForChild("Config", 10)))
	end)
end

return D
