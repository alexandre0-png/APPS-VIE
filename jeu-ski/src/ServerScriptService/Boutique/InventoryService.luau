-- InventoryService : possession, équipement, tenues. Branche InventoryCore sur PlayerData (sections inventory, equipped,
-- progression.outfits). Interface : docs/INTERFACES.md (section Boutique).
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Config.Items)
local ShopConfig = require(ReplicatedStorage.Config.Shop)
local Names = require(ReplicatedStorage.Remotes.Definitions).Names
local InventoryCore = require(script.Parent.InventoryCore)
local ColorCore = require(script.Parent.ColorCore)
local ColorsConfig = require(ReplicatedStorage.Config.Colors)

local InventoryService = {}
InventoryService.Errors = InventoryCore.Errors

local core = InventoryCore.new(Items)
local colorCore = ColorCore.new(ColorsConfig)
local PlayerData
local router
local extraOutfitSlots = function(_player: Player): number
	return 0
end

local function notifyChanged(player: Player)
	if router and player.Parent then
		router.fire(Names.InventoryChanged, player, PlayerData.get(player, "inventory"), PlayerData.get(player, "equipped"))
	end
end

-- Nombre d'emplacements de tenues (base + passe Station VIP via setOutfitSlotsProvider).
function InventoryService.outfitSlots(player: Player): number
	return math.max(ShopConfig.Outfits.baseSlots, extraOutfitSlots(player))
end

function InventoryService.setOutfitSlotsProvider(fn: (Player) -> number)
	extraOutfitSlots = fn
end

-- Retour : true/false (possédé) ou nil si le profil n'est pas chargé.
function InventoryService.owns(player: Player, itemId: string): boolean?
	local inv = PlayerData.get(player, "inventory")
	if inv == nil then
		return nil
	end
	return core:owns(inv, itemId)
end

-- Accorde un objet (achat, récompense, passe, saison). Idempotent. Retour : ok, "added" | "owned" | erreur.
function InventoryService.grant(player: Player, itemId: string)
	local ok, result = PlayerData.update(player, "inventory", function(inv)
		return core:grant(inv, itemId)
	end)
	if not ok then
		return false, tostring(result)
	end
	if result == "unknown" then
		return false, InventoryCore.Errors.UNKNOWN_ITEM
	end
	if result == "added" then
		notifyChanged(player)
	end
	return true, result
end

-- Accorde plusieurs objets (tout ou rien du point de vue de la validité : un id inconnu refuse l'ensemble avant écriture).
function InventoryService.grantMany(player: Player, itemIds: { string })
	for _, id in itemIds do
		if Items.byId(id) == nil then
			return false, InventoryCore.Errors.UNKNOWN_ITEM
		end
	end
	local ok, result = PlayerData.update(player, "inventory", function(inv)
		local added = 0
		for _, id in itemIds do
			if core:grant(inv, id) == "added" then
				added += 1
			end
		end
		return added
	end)
	if not ok then
		return false, tostring(result)
	end
	if result > 0 then
		notifyChanged(player)
	end
	return true, result
end

function InventoryService.equip(player: Player, itemId: string, key: string?)
	local inv = PlayerData.get(player, "inventory")
	if inv == nil then
		return false, "not_loaded"
	end
	local ok, result = PlayerData.update(player, "equipped", function(equipped)
		local success, e = core:equip(inv, equipped, itemId, key)
		return { success, e }
	end)
	if not ok then
		return false, tostring(result)
	end
	if not result[1] then
		return false, result[2]
	end
	notifyChanged(player)
	return true
end

function InventoryService.unequip(player: Player, key: string)
	local ok, result = PlayerData.update(player, "equipped", function(equipped)
		local success, e = core:unequip(equipped, key)
		return { success, e }
	end)
	if not ok then
		return false, tostring(result)
	end
	if not result[1] then
		return false, result[2]
	end
	notifyChanged(player)
	return true
end

function InventoryService.saveOutfit(player: Player, index: number)
	local equipped = PlayerData.get(player, "equipped")
	if equipped == nil then
		return false, "not_loaded"
	end
	local maxSlots = InventoryService.outfitSlots(player)
	local ok, result = PlayerData.update(player, "progression", function(progression)
		progression.outfits = progression.outfits or {}
		local success, e = core:saveOutfit(progression.outfits, index, equipped, maxSlots)
		if success then
			-- Couleurs de la tenue : copie des couleurs courantes (valides seulement) à côté de la tenue.
			progression.outfitColors = progression.outfitColors or {}
			progression.outfitColors[tostring(index)] = colorCore:snapshot(progression.colors)
		end
		return { success, e }
	end)
	if not ok then
		return false, tostring(result)
	end
	if not result[1] then
		return false, result[2]
	end
	return true
end

function InventoryService.applyOutfit(player: Player, index: number, hasPass: boolean?)
	local inv = PlayerData.get(player, "inventory")
	local progression = PlayerData.get(player, "progression")
	if inv == nil or progression == nil then
		return false, "not_loaded"
	end
	local maxSlots = InventoryService.outfitSlots(player)
	local ok, result = PlayerData.update(player, "equipped", function(equipped)
		local success, e, skipped = core:applyOutfit(progression.outfits or {}, index, inv, equipped, maxSlots)
		return { success, e, skipped }
	end)
	if not ok then
		return false, tostring(result)
	end
	if not result[1] then
		return false, result[2]
	end
	-- Couleurs de la tenue : restaurées si le joueur a le passe (sinon conservées en veille, jamais appliquées).
	if hasPass then
		PlayerData.update(player, "progression", function(live)
			local saved = live.outfitColors and live.outfitColors[tostring(index)]
			if saved then
				live.colors = colorCore:snapshot(saved)
			end
		end)
	end
	notifyChanged(player)
	return true, nil, result[3]
end

-- Équipement filtré pour une discipline ("ski" | "snowboard") : pour Glisse (modèles, effets) et l'aperçu.
function InventoryService.loadout(player: Player, discipline: string)
	local equipped = PlayerData.get(player, "equipped")
	if equipped == nil then
		return nil
	end
	return core:loadout(equipped, discipline)
end

function InventoryService.outfits(player: Player)
	local progression = PlayerData.get(player, "progression")
	return progression and progression.outfits or {}
end

-- ===== Couleurs personnalisées (passe Station VIP ; hasPass vérifié par l'appelant côté serveur) =====

-- Choisit ou retire (colorId = "none") une couleur. Retour : ok, err?, couleurs effectives.
function InventoryService.setColor(player: Player, slot: string, colorId: string, hasPass: boolean)
	local ok, result = PlayerData.update(player, "progression", function(progression)
		progression.colors = progression.colors or {}
		local success, e = colorCore:set(progression.colors, slot, colorId, hasPass)
		return { success, e, colorCore:effective(progression.colors, hasPass) }
	end)
	if not ok then
		return false, tostring(result)
	end
	if not result[1] then
		return false, result[2]
	end
	return true, nil, result[3]
end

-- Couleurs appliquées (vides sans le passe). Pour le rendu du personnage et l'écran Tenues.
function InventoryService.colors(player: Player, hasPass: boolean)
	local progression = PlayerData.get(player, "progression")
	return colorCore:effective(progression and progression.colors, hasPass)
end

-- Objets de départ et nettoyage au chargement (sanitize n'AJOUTE que des objets à l'inventaire).
local function onLoaded(player: Player)
	local inv = PlayerData.get(player, "inventory")
	local equipped = PlayerData.get(player, "equipped")
	if inv == nil or equipped == nil then
		return
	end
	if core:sanitize(inv, equipped) then
		PlayerData.update(player, "inventory", function(target)
			for id in inv do
				target[id] = true
			end
		end)
		PlayerData.update(player, "equipped", function(target)
			for key in target do
				target[key] = nil
			end
			for key, id in equipped do
				target[key] = id
			end
		end)
	end
	notifyChanged(player)
end

function InventoryService.init(deps)
	PlayerData = deps.playerData
	router = deps.router
	PlayerData.Loaded:connect(onLoaded)
	for _, player in game:GetService("Players"):GetPlayers() do
		if PlayerData.isLoaded(player) then
			task.spawn(onLoaded, player)
		end
	end
end

return InventoryService
