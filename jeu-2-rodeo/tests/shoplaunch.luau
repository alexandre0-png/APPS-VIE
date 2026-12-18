-- Tests Lune (audit G1) : aucun produit en vente ne doit dependre d'un drapeau Launch eteint. Sinon le joueur paie un
-- effet qu'il ne peut ni voir ni utiliser (points de saison masques, objets de zoo posables seulement dans CONSTRUIRE...).
local process = require("@lune/process")
local Launch = require("../src/ReplicatedStorage/WildRush/Launch")
local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")
local ShopModel = require("../src/ReplicatedStorage/WildRush/ShopModel")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local deps = ShopCatalog.LaunchDeps
check("table de dependances produit -> drapeau presente", type(deps) == "table")
-- les trois produits signales par l'audit sont couverts
check("DoubleXP depend de SEASON_COUNTER", deps.DoubleXP == "SEASON_COUNTER")
check("ZooPack depend de ZOO_TABS_ADVANCED", deps.ZooPack == "ZOO_TABS_ADVANCED")
check("ZooRename depend de ZOO_TABS_ADVANCED", deps.ZooRename == "ZOO_TABS_ADVANCED")

for key, flag in pairs(deps) do
	local p = ShopCatalog.byKey(key)
	check("dependance : le produit " .. key .. " existe", p ~= nil)
	check("dependance : le drapeau " .. flag .. " existe dans Launch.Flags", Launch.Flags[flag] ~= nil)
	if p and not Launch.on(flag) then
		check(key .. " : Sale = false tant que " .. flag .. " est faux", p.Sale == false)
		check(key .. " : non achetable (onSale faux)", ShopCatalog.onSale(p) == false)
		check(key .. " : carte boutique hors vente", ShopModel.state(p, {}) == "off_sale")
	end
end

-- Filet textuel : un produit en vente qui annonce un effet masque doit figurer dans la table de dependances.
local MASKED_WORDS = {
	{ word = "saison", flag = "SEASON_COUNTER" },
	{ word = "décoration", flag = "ZOO_TABS_ADVANCED" },
	{ word = "décor", flag = "ZOO_TABS_ADVANCED" },
	{ word = "renomm", flag = "ZOO_TABS_ADVANCED" },
	{ word = "nom du zoo", flag = "ZOO_TABS_ADVANCED" },
}
for _, p in ipairs(ShopCatalog.Products) do
	if p.Sale ~= false then
		local text = string.lower(p.Name .. " " .. table.concat(p.Perks or {}, " "))
		for _, m in ipairs(MASKED_WORDS) do
			if not Launch.on(m.flag) then
				check(
					p.Key .. " (en vente) n'annonce pas « " .. m.word .. " » (" .. m.flag .. " faux)",
					not string.find(text, m.word, 1, true)
				)
			end
		end
		check(p.Key .. " (en vente) ne depend d'aucun drapeau eteint", deps[p.Key] == nil or Launch.on(deps[p.Key]))
	end
end

-- Pack Premier Rodeo : la ligne decoration suit le drapeau
local pack = ShopCatalog.byKey("FirstRodeoPack")
local hasDecor = false
for _, line in ipairs(pack.Perks) do
	if line == ShopCatalog.FIRST_RODEO_DECOR_PERK then
		hasDecor = true
	end
end
check(
	"Pack Premier Rodeo : ligne decoration si et seulement si ZOO_TABS_ADVANCED",
	hasDecor == Launch.on("ZOO_TABS_ADVANCED")
)
check("Pack Premier Rodeo : toujours en vente (pieces + Mule visibles)", ShopCatalog.onSale(pack))
check("catalogue valide", #ShopCatalog.validate() == 0)

print(string.format("shoplaunch : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
