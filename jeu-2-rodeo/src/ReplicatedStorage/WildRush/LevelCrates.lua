-- LevelCrates : OUVERTURE des caisses de niveau (lot 6, logique PURE, testable sous Lune).
-- Source : Jeu-2-Rodeo-ECONOMIE-PROGRESSION-V2.md (section 6 + decisions validees : aucune caisse vendue, aucun hasard paye).
--   * Une caisse de niveau est gagnee par LevelRewards.claim (niveaux 2 a 5) et comptee dans data.LevelCrates, cle
--     "Palier@Ile" (ex. "Rare@Jungle"). Une cle ancienne (lot 4) est le palier seul : elle vaut l'ile de depart (Savanna).
--   * Contenu FIXE et deterministe : des pieces, selon le palier et l'ile (x multiplicateur d'argent de l'ile). Aucun tirage,
--     aucune probabilite, aucun effet de jeu (pas de boost, pas d'espece, pas de niveau). Rien ne s'achete.
--   * Ouverture : le compteur est decremente AVANT que les pieces ne soient creditees (meme etape synchrone). Le compteur est
--     fusionne par DELTA (SaveMerge), donc une ouverture n'est jamais annulee par une ecriture concurrente.
local Economy
local Islands
local Profile
if script and script.Parent then
	Economy = require(script.Parent:WaitForChild("Economy"))
	Islands = require(script.Parent:WaitForChild("Islands"))
	Profile = require(script.Parent:WaitForChild("Profile"))
else
	Economy = require("./Economy")
	Islands = require("./Islands")
	Profile = require("./Profile")
end

local LevelCrates = {}

LevelCrates.LEGACY_ISLAND = "Savanna" -- ile des caisses d'avant le lot 6 (cle sans ile)
-- Paliers, du plus modeste au plus haut, et pieces de base (avant le multiplicateur d'ile). Fixes.
LevelCrates.Tiers = { "Amelioree", "Rare", "Legendaire" }
LevelCrates.Names = { Amelioree = "Améliorée", Rare = "Rare", Legendaire = "Légendaire" }
LevelCrates.BaseCoins = { Amelioree = 50, Rare = 150, Legendaire = 1000 }

function LevelCrates.key(tier: any, island: any): string?
	if LevelCrates.BaseCoins[tier] == nil or not Islands.isActive(island) then
		return nil
	end
	return tier .. "@" .. island
end

-- Cle -> palier, ile ; nil si la cle est inconnue (palier ou ile invalide).
function LevelCrates.parse(key: any): (string?, string?)
	if type(key) ~= "string" or #key == 0 or #key > 24 then
		return nil, nil
	end
	local tier, island = string.match(key, "^([%a]+)@([%a]+)$")
	if tier == nil then
		tier, island = key, LevelCrates.LEGACY_ISLAND
	end
	if LevelCrates.BaseCoins[tier] == nil or not Islands.isActive(island) then
		return nil, nil
	end
	return tier, island
end

-- Pieces d'une caisse (fixe, entier) ; 0 si la cle est inconnue.
function LevelCrates.coins(key: any): number
	local tier, island = LevelCrates.parse(key)
	if tier == nil then
		return 0
	end
	local zones = Islands.zonesOf(island)
	return math.floor(LevelCrates.BaseCoins[tier] * Economy.zoneMult(zones[1] or island) + 1e-6)
end

-- Ajoute une caisse (plafond 100 000) ; retourne la cle, nil si palier ou ile invalide.
function LevelCrates.add(data: any, tier: any, island: any): string?
	local key = LevelCrates.key(tier, island)
	if key == nil or type(data) ~= "table" then
		return nil
	end
	if type(data.LevelCrates) ~= "table" then
		data.LevelCrates = {}
	end
	data.LevelCrates[key] = math.min((data.LevelCrates[key] or 0) + 1, 100000)
	return key
end

-- Nombre de caisses en attente pour une cle.
function LevelCrates.count(data: any, key: any): number
	local crates = type(data) == "table" and data.LevelCrates or nil
	local n = type(crates) == "table" and type(key) == "string" and crates[key] or 0
	return type(n) == "number" and n > 0 and math.floor(n) or 0
end

-- Ouvre UNE caisse. Retourne { Key, Tier, Island, Coins } ou (nil, raison). Le compteur est decremente avant le credit ;
-- aucune caisse = aucun effet (un double clic ou une requete rejouee ne verse rien de plus).
function LevelCrates.open(data: any, key: any): (any, string?)
	if type(data) ~= "table" then
		return nil, "profil_absent"
	end
	local tier, island = LevelCrates.parse(key)
	if tier == nil then
		return nil, "caisse_inconnue"
	end
	-- cle a consommer : la cle demandee, sinon (ile de depart) la cle ancienne du meme palier
	local slot = key
	if LevelCrates.count(data, slot) < 1 and island == LevelCrates.LEGACY_ISLAND then
		slot = tier
	end
	if LevelCrates.count(data, slot) < 1 then
		return nil, "aucune_caisse"
	end
	data.LevelCrates[slot] = LevelCrates.count(data, slot) - 1 -- 1) consommer
	if data.LevelCrates[slot] <= 0 then
		data.LevelCrates[slot] = nil
	end
	local coins = LevelCrates.coins(key)
	data.Coins = math.min((data.Coins or 0) + coins, Profile.MAX_COINS) -- 2) crediter
	return { Key = tier .. "@" .. island, Tier = tier, Island = island, Coins = coins }
end

-- Vue pour l'interface : caisses en attente, rangees par ile puis par palier ; { Key, Tier, Name, Island, IslandName, Count, Coins }.
-- Les cles legacy (palier seul) sont comptees sur l'ile de depart ; deux cles de meme palier et ile sont additionnees.
function LevelCrates.view(data: any): { any }
	local out = {}
	for _, island in ipairs(Islands.Order) do
		for _, tier in ipairs(LevelCrates.Tiers) do
			local n = LevelCrates.count(data, tier .. "@" .. island)
			if island == LevelCrates.LEGACY_ISLAND then
				n += LevelCrates.count(data, tier)
			end
			if n > 0 then
				local key = tier .. "@" .. island
				table.insert(out, {
					Key = key,
					Tier = tier,
					Name = LevelCrates.Names[tier],
					Island = island,
					IslandName = Islands.name(island),
					Count = n,
					Coins = LevelCrates.coins(key),
				})
			end
		end
	end
	return out
end

return LevelCrates
