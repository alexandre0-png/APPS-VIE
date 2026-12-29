-- Autorité des achats : seul le reçu serveur (ProcessReceipt) attribue un produit développeur ; rien côté client n'attribue.
-- Un LocalScript modifié peut appeler MarketplaceService:PromptProductPurchase (le serveur ne peut pas l'empêcher) : au pire le
-- joueur paie un pack déjà possédé, le reçu est confirmé SANS nouvel effet (cas accepté, voir docs/BOUTIQUE.md).
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Products = require("../src/ReplicatedStorage/Config/Products")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"

local function walk(dir: string, out: { [string]: string })
	for _, entry in fs.readDir(dir) do
		local path = dir .. "/" .. entry
		if fs.isDir(path) then
			walk(path, out)
		elseif string.sub(entry, -5) == ".luau" then
			out[path] = fs.readFile(path)
		end
	end
end

local client, server = {}, {}
for _, d in { "ReplicatedStorage", "ReplicatedFirst", "StarterPlayer", "StarterGui", "StarterPack" } do
	if fs.isDir(ROOT .. "/" .. d) then
		walk(ROOT .. "/" .. d, client)
	end
end
walk(ROOT .. "/ServerScriptService", server)

local function find(files: { [string]: string }, needle: string): { string }
	local hits = {}
	for path, src in files do
		if string.find(src, needle, 1, true) then
			table.insert(hits, path)
		end
	end
	table.sort(hits)
	return hits
end

-- Seule exception (prix régionaux) : l'écran Premium LIT le prix affiché par GetProductInfoAsync. Aucun achat, aucune possession.
H.test("aucun code client n'achète ni n'encaisse ; MarketplaceService sert seulement à lire le prix affiché", function()
	for _, needle in { "ProcessReceipt", "PromptProductPurchase", "PromptGamePassPurchase", "PromptPurchaseFinished", "PromptBundlePurchase" } do
		local hits = find(client, needle)
		H.eq(#hits, 0, needle .. " côté client : " .. table.concat(hits, ", "))
	end
	local users = find(client, "MarketplaceService")
	H.eq(#users, 1, "MarketplaceService côté client : " .. table.concat(users, ", "))
	H.ok(string.find(users[1], "Screens/ProductsScreen.luau", 1, true))
	local calls = 0
	for method in string.gmatch(client[users[1]], "MarketplaceService[:%.]([%w_]+)") do
		calls += 1
		H.eq(method, "GetProductInfoAsync", "seule lecture autorisée")
	end
	H.eq(calls, 1)
end)

H.test("le client ne peut pas attribuer : aucun appel d'attribution d'inventaire, de saison ou de monnaie dans le code client", function()
	local code = {}
	for path, src in client do
		if not string.find(path, "/Config/", 1, true) then -- les commentaires de Config citent Economy.grant : on contrôle le code
			code[path] = src
		end
	end
	for _, needle in { "grantMany", "unlockPremium", "Economy.grant", ".grant(", "updateProtected", "claimWalletCapability" } do
		local hits = find(code, needle)
		H.eq(#hits, 0, needle .. " côté client : " .. table.concat(hits, ", "))
	end
end)

H.test("un seul ProcessReceipt dans le jeu, dans DeveloperProductService", function()
	local hits = find(server, "MarketplaceService.ProcessReceipt =")
	H.eq(#hits, 1, "affectations : " .. table.concat(hits, ", "))
	H.ok(string.find(hits[1] or "", "Boutique/DeveloperProductService.luau", 1, true) ~= nil, "propriétaire du callback")
end)

H.test("seuls les services Boutique appellent grantMany / unlockPremium, et seulement via le reçu", function()
	for _, needle in { "grantMany", "unlockPremium" } do
		for _, path in find(server, needle) do
			H.ok(string.find(path, "ServerScriptService/Boutique/", 1, true) ~= nil, needle .. " hors Boutique : " .. path)
		end
	end
	local service = server[ROOT .. "/ServerScriptService/Boutique/DeveloperProductService.luau"]
	-- l'attribution est dans le callback `apply` de ReceiptCore, jamais dans prompt() ni dans un gestionnaire de remote
	local applyAt = string.find(service, "apply = function(player, def, _txId)", 1, true)
	local grantAt = string.find(service, "deps.inventory.grantMany", 1, true)
	local promptAt = string.find(service, "function DeveloperProductService.prompt", 1, true)
	local initAt = string.find(service, "function DeveloperProductService.init", 1, true)
	H.ok(applyAt ~= nil and grantAt ~= nil and applyAt < grantAt, "grantMany dans apply")
	H.ok(promptAt ~= nil and initAt ~= nil and promptAt < initAt and grantAt > initAt, "aucune attribution dans prompt()")
	local init = server[ROOT .. "/ServerScriptService/Boutique/init.luau"]
	local handler = string.sub(init, string.find(init, "router.on(Names.PromptPurchase", 1, true) or 1, (string.find(init, "router.on(Names.PromptPurchase", 1, true) or 1) + 900)
	H.ok(not string.find(handler, "grantMany", 1, true) and not string.find(handler, "unlockPremium", 1, true), "le gestionnaire de remote n'attribue pas")
end)

H.test("PromptPurchase : le client n'envoie que (kind, key) ; le serveur lit prix et contenu dans Config/Products", function()
	local defs = require("../src/ReplicatedStorage/Remotes/Definitions")
	local d = defs.Definitions[defs.Names.PromptPurchase]
	H.eq(d.direction, "c2s")
	H.eq(#d.args, 2, "deux arguments : kind, key")
	for _, a in d.args do
		H.eq(a.type, "string")
	end
	for key, def in Products.Bundles do
		H.ok(type(def.robux) == "number" and def.robux > 0 or def.id == 0, key .. " : prix décidé par la config")
	end
end)

H.finish("purchase_authority")
