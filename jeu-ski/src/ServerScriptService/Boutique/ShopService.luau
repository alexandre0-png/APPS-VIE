-- ShopService : boutique en pièces (aucun Robux). Achat serveur-autoritatif via ShopCore + Economy.spend + InventoryService.
local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Config.Items)
local Prices = require(ReplicatedStorage.Config.Prices)
local ItemPricing = require(ReplicatedStorage.Shared.ItemPricing)
local ShopConfig = require(ReplicatedStorage.Config.Shop)
local ShopCore = require(script.Parent.ShopCore)

local ShopService = {}
ShopService.Errors = ShopCore.Errors

local core

-- Retour : ok, err? (clé de Locale "shop.err.<err>"), price?
function ShopService.buy(player: Player, itemId: string)
	return core:buy(player, itemId)
end

function ShopService.init(deps)
	local Economy = deps.economy
	local Inventory = deps.inventory
	core = ShopCore.new({
		catalog = Items,
		priceOf = function(item)
			return ItemPricing.priceOf(Prices, item)
		end,
		log = function(_level, msg)
			warn("[Boutique] " .. msg)
		end,
		newId = function()
			return HttpService:GenerateGUID(false)
		end,
		cooldown = ShopConfig.PurchaseCooldown,
		now = os.clock,
		owns = function(player, itemId)
			return Inventory.owns(player, itemId)
		end,
		addItem = function(player, itemId)
			local ok, result = Inventory.grant(player, itemId)
			return ok, if ok then nil else result
		end,
		spend = function(player, coins)
			return Economy.spend(player, "shop_item", { coins = coins })
		end,
		refund = function(player, coins, txId)
			local r = Economy.grant(player, "refund", { coins = coins }, { txId = txId })
			return r.ok
		end,
	})
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		core:forget(player)
	end)
end

return ShopService
