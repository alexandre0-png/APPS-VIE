-- DeveloperProductService : produits développeur (packs de pièces, packs cosmétiques, Season Pass premium).
-- ProcessReceipt est idempotent (ReceiptCore) : voir les garanties dans ReceiptCore.luau. Un seul callback ProcessReceipt
-- existe par jeu : ce service le possède.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Products = require(ReplicatedStorage.Config.Products)
local PurchaseHistory = require(script.Parent.PurchaseHistory)
local ReceiptCore = require(script.Parent.ReceiptCore)
local PurchaseGuards = require(script.Parent.PurchaseGuards)
local Season = require(ReplicatedStorage.Config.Season)

local DeveloperProductService = {}

local core
local deps_
local guard = PurchaseGuards.PromptGuard.new(os.clock, 180) -- un seul achat en attente par joueur et par produit

-- Tous les groupes de produits développeur : { [productId] = { key, kind, def } } pour id > 0
-- (un produit déjà créé reste honoré même si onSale = false : le joueur a payé).
local function buildProductMap()
	local map = {}
	for _, group in { { "coins", Products.DevProducts }, { "bundle", Products.Bundles } } do
		for key, def in group[2] do
			if def.id ~= 0 then
				assert(map[def.id] == nil, "id de produit en double : " .. def.id)
				map[def.id] = { key = key, kind = group[1], def = def }
			end
		end
	end
	return map
end

local function findProduct(key: string)
	return Products.DevProducts[key] or Products.Bundles[key]
end

-- Ouvre la fenêtre d'achat. Refus : produit inconnu, non en vente, ou déjà possédé (pack déjà complet, premium actif).
function DeveloperProductService.prompt(player: Player, key: string)
	local def = findProduct(key)
	if not def then
		return false, "unknown_item"
	end
	if def.id == 0 or not def.onSale or (deps_.blocked and deps_.blocked[key]) then
		return false, "not_on_sale"
	end
	if def.season and not PurchaseGuards.seasonSaleOpen(Season.Current, os.time()) then
		return false, "season_ending"
	end
	if def.season and deps_.season.hasPremium(player) then
		return false, "already_have"
	end
	if def.items then
		local allOwned = true
		for _, id in def.items do
			if deps_.inventory.owns(player, id) ~= true then
				allOwned = false
			end
		end
		if allOwned and not def.grant then
			return false, "already_have"
		end
	end
	-- Un achat déjà en attente (fenêtre ouverte ou reçu pas encore traité) refuse le suivant : pas de double paiement.
	if not guard:begin(player.UserId, key) then
		return false, "busy"
	end
	MarketplaceService:PromptProductPurchase(player, def.id)
	return true
end

function DeveloperProductService.init(deps)
	deps_ = deps
	local PlayerData = deps.playerData
	local Economy = deps.economy
	local products = buildProductMap()
	core = ReceiptCore.new({
		products = products,
		getPlayer = function(userId)
			return Players:GetPlayerByUserId(userId)
		end,
		waitLoaded = function(player)
			return PlayerData.waitForProfile(player, 15)
		end,
		find = function(player, purchaseId)
			local receipts = PlayerData.get(player, "receipts")
			return receipts and receipts[purchaseId]
		end,
		write = function(player, purchaseId, record)
			local ok = PlayerData.update(player, "receipts", function(receipts)
				PurchaseHistory.record(receipts, purchaseId, record)
			end)
			return ok
		end,
		remove = function(player, purchaseId)
			PlayerData.update(player, "receipts", function(receipts)
				receipts[purchaseId] = nil
			end)
		end,
		apply = function(player, def, txId)
			if def.items then
				local ok, err = deps.inventory.grantMany(player, def.items)
				if not ok then
					return false, err
				end
			end
			if def.grant then
				local r = Economy.grant(player, "purchase", def.grant, { txId = txId })
				if not r.ok then
					return false, r.err
				end
			end
			if def.season then
				local ok, err = deps.season.unlockPremium(player)
				if not ok then
					return false, err
				end
			end
			return true
		end,
		save = function(player)
			return PlayerData.saveNow(player)
		end,
		now = os.time,
		wait = task.wait,
		log = function(_level, msg)
			warn("[Reçus] " .. msg)
		end,
	})
	local function keyOfProductId(productId)
		local p = products[productId]
		return p and p.key, p and p.def
	end
	MarketplaceService.PromptProductPurchaseFinished:Connect(function(userId, productId, isPurchased)
		local player = Players:GetPlayerByUserId(userId)
		local key = keyOfProductId(productId)
		if key then
			guard:finish(userId, key, isPurchased)
		end
		if player and key then
			pcall(deps_.announce, player, "product", key, if isPurchased then "pending" else "cancelled", nil)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		guard:forget(player.UserId)
	end)
	-- Prix réel : un écart avec Config/Products bloque la vente du produit et prévient.
	task.spawn(function()
		for _, p in products do
			local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, p.def.id, Enum.InfoType.Product)
			local mismatch, real = PurchaseGuards.priceMismatch(p.def, if ok then info else nil)
			if mismatch and deps_.blocked then
				deps_.blocked[p.key] = true
				warn(string.format("[Produits] %s : prix réel %s R$ <> configuré %s R$ : vente bloquée", p.key, tostring(real), tostring(p.def.robux)))
			end
		end
	end)
	MarketplaceService.ProcessReceipt = function(info)
		local result = core:process(info)
		-- NotProcessedYet : Roblox rappellera ; l'interface reste en « confirmation » (délai d'attente côté client).
		local key, def = keyOfProductId(info.ProductId)
		local player = Players:GetPlayerByUserId(info.PlayerId)
		if key and result == ReceiptCore.Result.GRANTED then
			guard:settle(info.PlayerId, key)
		end
		if player and key then
			pcall(deps_.announce, player, "product", key, if result == ReceiptCore.Result.GRANTED then "granted" else "pending", def and def.items)
		end
		if result == ReceiptCore.Result.GRANTED then
			return Enum.ProductPurchaseDecision.PurchaseGranted
		end
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
end

return DeveloperProductService
