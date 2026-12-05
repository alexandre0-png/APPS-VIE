-- Purchases : decision pure d'un recu d'achat (ProcessReceipt). Aucun appel Roblox ici.
-- Regles : achat inconnu -> NotProcessedYet (reessai plus tard) ; achat deja accorde -> Granted sans nouvelle recompense ;
-- sinon -> Granted, et la recompense est renvoyee a l'appelant (serveur) qui l'ecrit dans le profil.
local ShopCatalog
if script and script.Parent then
	ShopCatalog = require(script.Parent:WaitForChild("ShopCatalog"))
else
	ShopCatalog = require("./ShopCatalog")
end

local Purchases = {}

-- receipt = { PurchaseId = string, ProductId = number }. processed = ensemble des PurchaseId deja accordes.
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

return Purchases
