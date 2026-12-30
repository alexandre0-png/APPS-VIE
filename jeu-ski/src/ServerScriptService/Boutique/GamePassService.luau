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

local RECHECK_EVERY = 180 -- secondes entre deux revérifications d'un passe possédé (2 passes : quota d'API négligeable)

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

-- Revérification d'un passe déjà confirmé (remboursement) : au plus une fois par `maxAge` secondes et par passe. Si Roblox répond
-- « non », le cache est corrigé et deps.onLost(player, key) prévient (rendu des couleurs, etc.).
function GamePassService.recheck(player: Player, key: string, maxAge: number?): boolean?
	local was = core:peek(player.UserId, key)
	local now = core:recheck(player.UserId, key, maxAge)
	if was and now == false and deps_.onLost then
		local ok, err = pcall(deps_.onLost, player, key)
		if not ok then
			warn("[GamePass] onLost : " .. tostring(err))
		end
	end
	return now
end

-- Possession pour une ACTION du joueur (couleurs, tenues) : revérifie auprès de Roblox si la dernière vérification a plus de 60 s.
function GamePassService.ownsFresh(player: Player, key: string): boolean?
	return GamePassService.recheck(player, key, 60)
end

-- Accorde (idempotent) les objets des passes possédés : appelé au chargement et après un achat.
-- CHAQUE passe est interrogé, même sans objets : l'écran des produits ne lit que le cache (cachedOwns), un passe sans objets
-- (Double progression) y restait « non possédé » après une reconnexion tant qu'aucune récompense n'avait été calculée.
function GamePassService.syncItems(player: Player)
	for key, pass in Products.GamePasses do
		local owned = core:owns(player.UserId, key) == true
		if owned then
			-- Passe acheté sur le site Roblox, ou confirmé après le départ du joueur : l'historique le montre aussi (idempotent, une entrée par
			-- passe ; la date est celle de la première constatation, Roblox ne donne pas celle de l'achat).
			pcall(deps_.history.recordGamePass, player, key, pass.robux, pass.id)
			if pass.items then
				deps_.inventory.grantMany(player, pass.items)
			end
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
	local sweeping = {} -- [player] = true : balayage périodique déjà lancé
	deps.playerData.Loaded:connect(function(player)
		core:join(player.UserId)
		task.spawn(GamePassService.syncItems, player)
		if not sweeping[player] then
			sweeping[player] = true
			-- Un passe remboursé pendant la session perd ses avantages à la prochaine vérification (pas de reconnexion nécessaire).
			task.spawn(function()
				while player.Parent do
					task.wait(RECHECK_EVERY)
					if not player.Parent then
						break
					end
					for key in Products.GamePasses do
						if core:peek(player.UserId, key) then -- seulement les passes confirmés : un passe absent n'est pas sondé
							GamePassService.recheck(player, key, RECHECK_EVERY - 5)
						end
					end
				end
				sweeping[player] = nil
			end)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		core:forget(player.UserId)
	end)
	deps.inventory.setOutfitSlotsProvider(GamePassService.outfitSlots)
	-- Prix réel : un écart avec Config/Products (hors prix régional, voir PurchaseGuards) bloque la vente de ce passe et prévient (le prix affiché doit être exact).
	task.spawn(function()
		for key, pass in Products.GamePasses do
			if pass.id ~= 0 then
				local ok, info = pcall(MarketplaceService.GetProductInfoAsync, MarketplaceService, pass.id, Enum.InfoType.GamePass)
				local mismatch, real, regional = PurchaseGuards.priceMismatch(pass, if ok then info else nil)
				if mismatch and deps_.blocked then
					deps_.blocked[key] = true
					warn(string.format("[GamePass] %s : prix réel %s R$ <> configuré %s R$ : vente bloquée", key, tostring(real), tostring(pass.robux)))
				elseif regional then
					-- signalé une fois : si aucun prix régional n'est actif sur le Creator Hub, Config/Products est à corriger
					print(string.format("[GamePass] %s : prix réel %s R$ sous le prix de base %s R$ (prix régional) : vente ouverte", key, tostring(real), tostring(pass.robux)))
				end
			end
		end
	end)
end

return GamePassService
