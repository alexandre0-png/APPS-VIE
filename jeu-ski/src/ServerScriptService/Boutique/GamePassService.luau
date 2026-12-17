-- GamePassService : possession des passes vérifiée par le serveur (UserOwnsGamePassAsync), multiplicateurs, avantages de confort.
-- Aucun passe ne donne de vitesse ni de puissance. Rien n'est vérifié tant que id = 0 (passe non créé).
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Products = require(ReplicatedStorage.Config.Products)
local EconomyConfig = require(ReplicatedStorage.Config.Economy)
local GamePassCore = require(script.Parent.GamePassCore)
local PurchaseGuards = require(script.Parent.PurchaseGuards)

local GamePassService = {}

local core
local deps_

local function passIdToKey(passId: number): string?
	for key, pass in Products.GamePasses do
		if pass.id ~= 0 and pass.id == passId then
			return key
		end
	end
	return nil
end

-- true | false | nil (nil = vérification impossible pour l'instant : ne rien accorder, ne rien retirer).
function GamePassService.owns(player: Player, key: string): boolean?
	return core:owns(player.UserId, key)
end

function GamePassService.multiplier(player: Player, currency: string, activity: string): number
	return core:multiplier(player.UserId, currency, activity)
end

-- Emplacements de tenues : 6 avec Station VIP, sinon rien d'ajouté (Config.Shop fixe la base).
function GamePassService.outfitSlots(player: Player): number
	local pass = Products.GamePasses.station_vip
	if pass.perks and pass.perks.outfitSlots and core:owns(player.UserId, "station_vip") == true then
		return pass.perks.outfitSlots
	end
	return 0
end

-- Possession lue dans le cache uniquement (affichage : ne bloque jamais).
function GamePassService.cachedOwns(player: Player, key: string): boolean
	return core:peek(player.UserId, key)
end

-- Accorde (idempotent) les objets des passes possédés : appelé au chargement et après un achat.
function GamePassService.syncItems(player: Player)
	for key, pass in Products.GamePasses do
		if pass.items and core:owns(player.UserId, key) == true then
			deps_.inventory.grantMany(player, pass.items)
		end
	end
end

-- Ouvre la fenêtre d'achat Roblox. Refus si non en vente, id absent ou déjà possédé. Retour : ok, err?
function GamePassService.prompt(player: Player, key: string)
	local pass = Products.GamePasses[key]
	if not pass then
		return false, "unknown_item"
	end
	if pass.id == 0 or not pass.onSale or (deps_.blocked and deps_.blocked[key]) then
		return false, "not_on_sale"
	end
	if core:owns(player.UserId, key, true) == true then
		return false, "already_have"
	end
	MarketplaceService:PromptGamePassPurchase(player, pass.id)
	return true
end

function GamePassService.init(deps)
	deps_ = deps
	core = GamePassCore.new({
		passes = Products.GamePasses,
		ownsAsync = function(userId, passId)
			return MarketplaceService:UserOwnsGamePassAsync(userId, passId)
		end,
		now = os.clock,
		wait = task.wait,
		log = function(_level, msg)
			warn("[GamePass] " .. msg)
		end,
		maxMultiplier = EconomyConfig.MaxMultiplier,
	})
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, wasPurchased)
		local key = passIdToKey(passId)
		if not key then
			return
		end
		if not wasPurchased then
			deps_.announce(player, "gamepass", key, "cancelled", nil)
			return
		end
		if wasPurchased and player.Parent then
			deps_.announce(player, "gamepass", key, "pending", nil)
			core:onPurchased(player.UserId, passId)
			-- Vérification serveur répétée (0/10/20/40 s) ; les objets du passe ne sont accordés qu'une fois la possession confirmée.
			task.spawn(function()
				if core:confirm(player.UserId, key) and player.Parent then
					-- historique APRÈS la confirmation par l'API (un achat refusé ou remboursé n'y figure pas)
					pcall(deps_.history.recordGamePass, player, key, Products.GamePasses[key].robux, passId)
					pcall(GamePassService.syncItems, player)
					deps_.announce(player, "gamepass", key, "granted", Products.GamePasses[key].items)
				else
					deps_.announce(player, "gamepass", key, "failed", nil)
				end
			end)
		end
	end)
	deps.playerData.Loaded:connect(function(player)
		core:join(player.UserId)
		task.spawn(GamePassService.syncItems, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		core:forget(player.UserId)
	end)
	deps.inventory.setOutfitSlotsProvider(GamePassService.outfitSlots)
	-- Prix réel : un écart avec Config/Products bloque la vente de ce passe et prévient (le prix affiché doit être exact).
	task.spawn(function()
		for key, pass in Products.GamePasses do
			if pass.id ~= 0 then
				local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, pass.id, Enum.InfoType.GamePass)
				local mismatch, real = PurchaseGuards.priceMismatch(pass, if ok then info else nil)
				if mismatch and deps_.blocked then
					deps_.blocked[key] = true
					warn(string.format("[GamePass] %s : prix réel %s R$ <> configuré %s R$ : vente bloquée", key, tostring(real), tostring(pass.robux)))
				end
			end
		end
	end)
end

return GamePassService
