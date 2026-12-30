-- Boutique : catalogue, inventaire, boutique en pièces, socle d'achats Robux (passes, produits, Season Pass, historique).
-- Interface : docs/INTERFACES.md (section Boutique). Rien n'est en vente tant que Config/Products a id = 0 / onSale = false.
-- Ce module expose les services aux autres sessions : Boutique.Inventory, .GamePasses, .Season, .Products, .History, .Shop.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local ErrorCodes = require(script.ErrorCodes)
local PurchaseGuards = require(script.PurchaseGuards)
local Season = require(ReplicatedStorage.Config.Season)
local Products = require(ReplicatedStorage.Config.Products)

local Boutique = {}

Boutique.Inventory = require(script.InventoryService)
Boutique.Shop = require(script.ShopService)
Boutique.GamePasses = require(script.GamePassService)
Boutique.Products = require(script.DeveloperProductService)
Boutique.Season = require(script.SeasonPassService)
Boutique.History = require(script.HistoryService)
Boutique.Avatar = require(script.AvatarRenderer)

-- Réponse client : { ok } ou { ok = false, err = clé de Locale existante } (jamais un code interne d'un autre service).
local function result(ok: boolean, err: string?, scope: string?)
	if ok then
		return { ok = true }
	end
	return { ok = false, err = ErrorCodes.key(err or "not_loaded", scope) }
end

-- Passe Station VIP possédé : lecture du CACHE serveur, SANS attente ni appel API (sûr à interroger toutes les 0,5 s par le salon
-- VIP de Montagne). Vrai seulement si la possession a été CONFIRMÉE par UserOwnsGamePassAsync (un achat annoncé mais pas encore
-- vérifié compte comme faux). Le cache est alimenté au chargement du profil et après chaque achat confirmé : échec fermé sinon.
function Boutique.hasVip(player: Player): boolean
	return Boutique.GamePasses.cachedOwns(player, "station_vip") == true
end

-- Même question avec vérification auprès de Roblox si le cache ne sait pas (PEUT attendre) : pour les actions du joueur
-- (couleurs, tenues), jamais pour une boucle de surveillance.
function Boutique.hasVipVerified(player: Player): boolean
	return Boutique.GamePasses.ownsFresh(player, "station_vip") == true -- remboursement détecté ici aussi (au plus 1 appel / 60 s)
end

-- Couleurs personnalisées appliquées au personnage : { jacket?, helmet?, pants? } = ids de Config/Colors.Palette (vide sans le passe).
function Boutique.colorsOf(player: Player)
	return Boutique.Inventory.colors(player, Boutique.hasVip(player)) -- cache seul : rendu sans attente
end

function Boutique.init(deps)
	local router = deps.router
	local blocked = {} -- [clé de produit] = true : prix réel <> prix configuré, vente bloquée (voir PurchaseGuards)
	local shared = { playerData = deps.playerData, economy = deps.economy, router = router, blocked = blocked }
	local function with(extra)
		local d = table.clone(shared)
		for k, v in extra do
			d[k] = v
		end
		return d
	end
	-- Ordre : inventaire -> saison -> historique -> passes -> boutique -> produits (ProcessReceipt en dernier).
	-- Annonce au client l'issue d'un achat Robux (fenêtre fermée, payé, accordé, échec) pour l'écran des produits.
	local function announce(player, kind, key, status, itemIds)
		-- Jamais d'erreur ici : une annonce qui lève ne doit pas faire échouer ProcessReceipt ni la confirmation d'un passe.
		if status == "granted" and player and player.Parent then
			Boutique.Avatar.refresh(player) -- passe confirmé : couleurs et objets apparaissent aussitôt
		end
		if router and player and player.Parent then
			local ok, err = pcall(router.fire, Names.PurchaseResult, player, kind, key, status, itemIds or {})
			if not ok then
				warn("[Boutique] annonce d'achat impossible : " .. tostring(err))
			end
		end
	end
	Boutique.Inventory.init(shared)
	Boutique.Season.init(with({ inventory = Boutique.Inventory }))
	Boutique.History.init(shared)
	Boutique.GamePasses.init(with({
		inventory = Boutique.Inventory,
		history = Boutique.History,
		announce = announce,
		onLost = function(player) -- passe remboursé : les couleurs VIP quittent le personnage aussitôt
			Boutique.Avatar.refresh(player)
		end,
	}))
	Boutique.Shop.init(with({ inventory = Boutique.Inventory }))
	Boutique.Products.init(with({ inventory = Boutique.Inventory, season = Boutique.Season, announce = announce }))

	-- Rendu de l'équipement équipé sur le personnage (formes simples, budget de pièces) ; couleurs : cache du passe, sans attente.
	Boutique.Avatar.init({
		playerData = deps.playerData,
		state = function(player)
			local equipped = deps.playerData.get(player, "equipped")
			if equipped == nil then
				return nil
			end
			return equipped, Boutique.Inventory.colors(player, Boutique.GamePasses.cachedOwns(player, "station_vip"))
		end,
	})
	deps.playerData.Loaded:connect(function(player)
		-- le passe se vérifie auprès de Roblox une fois, puis le cache alimente le rendu des couleurs
		task.spawn(function()
			Boutique.hasVipVerified(player) -- alimente le cache (salon VIP, couleurs)
			Boutique.Avatar.refresh(player)
		end)
	end)

	if not router then
		return
	end
	router.onInvoke(Names.ShopBuyItem, function(player, itemId)
		local ok, err = Boutique.Shop.buy(player, itemId)
		return result(ok, err)
	end)
	router.onInvoke(Names.EquipItem, function(player, itemId, key)
		local ok, err = Boutique.Inventory.equip(player, itemId, key)
		return result(ok, err)
	end)
	router.onInvoke(Names.UnequipSlot, function(player, key)
		local ok, err = Boutique.Inventory.unequip(player, key)
		return result(ok, err)
	end)
	-- Tenues : SaveOutfit / ApplyOutfit renvoient { ok } ou { ok = false, err } plus l'état à jour (outfits, slots) ;
	-- ApplyOutfit ajoute `skipped` (itemIds ignorés car non possédés ou retirés du catalogue).
	router.onInvoke(Names.SaveOutfit, function(player, index)
		local ok, err = Boutique.Inventory.saveOutfit(player, index)
		local r = result(ok, err)
		if ok then
			r.outfits = Boutique.Inventory.outfits(player)
			r.slots = Boutique.Inventory.outfitSlots(player)
		end
		return r
	end)
	router.onInvoke(Names.ApplyOutfit, function(player, index)
		local vip = Boutique.hasVipVerified(player)
		local ok, err, skipped = Boutique.Inventory.applyOutfit(player, index, vip)
		local r = result(ok, err)
		if ok then
			r.skipped = skipped or {}
			r.colors = Boutique.Inventory.colors(player, vip) -- la tenue a pu restaurer ses couleurs : l'écran affiche les vraies
			r.slots = Boutique.Inventory.outfitSlots(player)
		end
		return r
	end)
	router.onInvoke(Names.SetColor, function(player, slot, colorId)
		local vip = Boutique.hasVipVerified(player)
		local ok, err, colors = Boutique.Inventory.setColor(player, slot, colorId, vip)
		local r = result(ok, err)
		if ok then
			r.colors = colors
			Boutique.Avatar.refresh(player)
		end
		return r
	end)
	router.onInvoke(Names.ColorsState, function(player)
		local vip = Boutique.hasVipVerified(player)
		return { owned = vip, colors = Boutique.Inventory.colors(player, vip) }
	end)
	router.onInvoke(Names.OutfitsState, function(player)
		return { outfits = Boutique.Inventory.outfits(player), slots = Boutique.Inventory.outfitSlots(player) }
	end)
	local lastPrompt = {} -- [player] = os.clock() de la dernière fenêtre d'achat demandée
	game:GetService("Players").PlayerRemoving:Connect(function(player)
		lastPrompt[player] = nil
	end)
	router.on(Names.PromptPurchase, function(player, kind, key)
		if type(kind) ~= "string" or type(key) ~= "string" then
			return
		end
		-- Une seule fenêtre d'achat à la fois par joueur (pas de double paiement par double clic).
		local now = os.clock()
		if lastPrompt[player] and now - lastPrompt[player] < 1.5 then
			announce(player, kind, key, "cancelled", nil) -- le client ne reste jamais en « chargement » sans réponse
			return
		end
		lastPrompt[player] = now
		local ok, err
		if kind == "gamepass" then
			ok, err = Boutique.GamePasses.prompt(player, key)
		else
			ok, err = Boutique.Products.prompt(player, key)
		end
		if not ok then
			-- refus : « busy » = un achat de ce produit est déjà en attente (le client reste en confirmation) ; sinon « failed »
			announce(player, kind, key, if err == "busy" then "busy" else "failed", nil)
			router.fire(Names.Notify, player, "shop.err." .. ErrorCodes.code(err))
		end
	end)
	router.onInvoke(Names.SeasonClaim, function(player, track, tier)
		local ok, err = Boutique.Season.claim(player, track, tier)
		return result(ok, err, "season")
	end)
	router.onInvoke(Names.SeasonClaimPast, function(player, key)
		local ok, err = Boutique.Season.claimPast(player, key)
		return result(ok, err, "season")
	end)
	router.onInvoke(Names.SeasonPreview, function(player)
		return Boutique.Season.preview(player)
	end)
	router.onInvoke(Names.ProductsState, function(player)
		-- Possession affichée sur l'écran des produits : passes (vérifiés serveur), Season Pass premium, packs complets.
		local owned = {}
		for key in Products.GamePasses do
			-- cache seul : cet affichage ne doit jamais attendre l'API (UserOwnsGamePassAsync peut durer ~14 s en cas de panne)
			if Boutique.GamePasses.cachedOwns(player, key) then
				owned[key] = true
			end
		end
		if Boutique.Season.hasPremium(player) then
			owned.season_pass_premium = true
		end
		for key, def in Products.Bundles do
			if def.items then
				local all = true
				for _, id in def.items do
					if Boutique.Inventory.owns(player, id) ~= true then
						all = false
					end
				end
				if all then
					owned[key] = true
				end
			end
		end
		return {
			owned = owned,
			blocked = table.clone(blocked),
			season = {
				id = Season.Current.id,
				nameKey = Season.Current.nameKey,
				endsAt = Season.Current.endsAt,
				saleOpen = PurchaseGuards.seasonSaleOpen(Season.Current, os.time()),
			},
		}
	end)
	router.onInvoke(Names.PurchaseHistory, function(player)
		return Boutique.History.list(player, 50)
	end)
end

return Boutique
