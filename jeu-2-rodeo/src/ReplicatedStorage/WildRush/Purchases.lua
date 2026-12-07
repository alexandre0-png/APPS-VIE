-- Purchases : traitement des recus d'achat developpeur (ProcessReceipt). Logique pure : les acces au profil
-- et a la sauvegarde sont injectes (deps), ce qui permet de tester sans Roblox.
-- Regles : produit non branche ou inconnu -> "NotProcessedYet" (Roblox reessaie) ; recu deja accorde -> "PurchaseGranted"
-- sans nouvelle recompense ; sinon la recompense est ecrite, le recu enregistre, puis le profil sauvegarde.
-- Si la sauvegarde echoue, l'accord en memoire est annule et l'achat reste en attente (jamais de double recompense).
local ShopCatalog, Profile, Skins
if script and script.Parent then
	ShopCatalog = require(script.Parent:WaitForChild("ShopCatalog"))
	Profile = require(script.Parent:WaitForChild("Profile"))
	Skins = require(script.Parent:WaitForChild("Skins"))
else
	ShopCatalog = require("./ShopCatalog")
	Profile = require("./Profile")
	Skins = require("./Skins")
end

local Purchases = {}

Purchases.MAX_RECEIPTS = 1000

-- receipt = { PurchaseId = string, ProductId = number, PlayerId = number }. processed = ensemble des PurchaseId deja accordes.
-- Renvoie { Decision = "Granted" | "NotProcessedYet", Grant = table|nil, Duplicate = bool, Key = string|nil }.
function Purchases.decide(receipt, processed)
	if type(receipt) ~= "table" or type(receipt.PurchaseId) ~= "string" or receipt.PurchaseId == "" then
		return { Decision = "NotProcessedYet", Grant = nil, Duplicate = false }
	end
	local product = ShopCatalog.byId(receipt.ProductId)
	if product == nil or product.Kind ~= "DeveloperProduct" then
		return { Decision = "NotProcessedYet", Grant = nil, Duplicate = false }
	end
	if processed and processed[receipt.PurchaseId] then
		return { Decision = "Granted", Grant = nil, Duplicate = true }
	end
	return { Decision = "Granted", Grant = product.Grant, Duplicate = false, Key = product.Key }
end

local function copyList(list)
	local out = {}
	for i, v in ipairs(list) do
		out[i] = v
	end
	return out
end

-- Ecrit la recompense et le recu dans le profil. Renvoie une fonction qui annule exactement cette ecriture.
function Purchases.apply(data, receipt, decision)
	local before = {
		Coins = data.Coins or 0,
		Receipts = copyList(data.Receipts or {}),
		Revives = data.Revives or 0,
		Skins = copyList(data.Skins or {}),
		ZooNameCredits = data.ZooNameCredits or 0,
	}
	local grant = decision.Grant or {}
	if grant.Coins then
		data.Coins = math.min((data.Coins or 0) + grant.Coins, Profile.MAX_COINS)
	end
	if grant.Revive then
		data.Revives = math.min((data.Revives or 0) + 1, 1000)
	end
	if grant.Skins then
		-- Droit permanent : idempotent (un skin deja possede ne change rien ; le recu est tout de meme consomme).
		data.Skins = data.Skins or {}
		Skins.grant(data.Skins, grant.Skins)
	end
	if grant.ZooNameCredit then
		data.ZooNameCredits = math.min((data.ZooNameCredits or 0) + 1, 1000)
	end
	data.Receipts = data.Receipts or {}
	table.insert(data.Receipts, receipt.PurchaseId)
	while #data.Receipts > Purchases.MAX_RECEIPTS do
		table.remove(data.Receipts, 1)
	end
	-- Annulation par DELTA (pas de valeurs absolues) : ce que le joueur a depense ou consomme pendant l'ecriture n'est pas ressuscite.
	local added = {
		Coins = (data.Coins or 0) - before.Coins,
		Revives = (data.Revives or 0) - before.Revives,
		Names = (data.ZooNameCredits or 0) - before.ZooNameCredits,
	}
	return function()
		data.Skins = before.Skins
		data.Coins = math.max((data.Coins or 0) - added.Coins, 0)
		data.Revives = math.max((data.Revives or 0) - added.Revives, 0)
		data.ZooNameCredits = math.max((data.ZooNameCredits or 0) - added.Names, 0)
		local receipts = data.Receipts or {}
		for i = #receipts, 1, -1 do
			if receipts[i] == receipt.PurchaseId then
				table.remove(receipts, i)
				break
			end
		end
		data.Receipts = receipts
	end
end

-- Traitement complet d'un recu. deps = { dataOf(userId) -> data|nil, save(userId) -> boolean,
-- onGranted(userId, decision)? }. onGranted est appele apres la sauvegarde reussie d'un NOUVEL accord (jamais sur un
-- recu rejoue) ; une erreur dedans ne remet pas l'achat en cause (le credit est deja ecrit et sauvegarde).
-- Renvoie "PurchaseGranted" ou "NotProcessedYet" (valeurs a mapper sur Enum.ProductPurchaseDecision cote serveur).
local inFlight = {}

function Purchases.process(receipt, deps)
	local id = type(receipt) == "table" and receipt.PurchaseId or nil
	if type(id) == "string" then
		if inFlight[id] then
			return "NotProcessedYet" -- meme recu deja en cours de traitement : Roblox reessaiera
		end
		inFlight[id] = true
		local ok, result = pcall(Purchases.processOnce, receipt, deps)
		inFlight[id] = nil
		if not ok then
			error(result, 0)
		end
		return result
	end
	return Purchases.processOnce(receipt, deps)
end

function Purchases.processOnce(receipt, deps)
	local data = deps.dataOf(receipt.PlayerId)
	if data == nil then
		return "NotProcessedYet"
	end
	local processed = {}
	for _, id in ipairs(data.Receipts or {}) do
		processed[id] = true
	end
	local decision = Purchases.decide(receipt, processed)
	if decision.Decision ~= "Granted" then
		return "NotProcessedYet"
	end
	if decision.Grant and decision.Grant.Zoo then
		-- achats du zoo : accordes dans le zoo (idempotents par identifiant de recu), ecrits AVANT de confirmer
		if deps.grantZoo == nil then
			return "NotProcessedYet"
		end
		return deps.grantZoo(receipt.PlayerId, decision.Grant.Zoo, receipt.PurchaseId) and "PurchaseGranted"
			or "NotProcessedYet"
	end
	if decision.Duplicate then
		return "PurchaseGranted"
	end
	local undo = Purchases.apply(data, receipt, decision)
	if not deps.save(receipt.PlayerId) then
		undo()
		return "NotProcessedYet"
	end
	if deps.onGranted then
		pcall(deps.onGranted, receipt.PlayerId, decision)
	end
	return "PurchaseGranted"
end

return Purchases
