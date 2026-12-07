--!strict
-- Zoo.lua : logique PURE du zoo personnel (aucun service Roblox, aucun temps client).
-- Un habitat par espèce, déverrouillé par la capture ; niveaux 1 à 3 ; revenu passif en pièces par minute,
-- accumulé à partir d'horodatages SERVEUR (os.time() / workspace:GetServerTimeNow() passés par l'appelant).
-- Le serveur reste seul juge : le client n'envoie que l'espèce demandée, jamais un temps ni un montant.

local Zoo = {}

Zoo.CONFIG = {
	-- Espèces connues (mêmes identifiants que AnimalConfig.Animals) et leur rareté.
	Species = {
		Buffalo = "Common",
		Zebra = "Common",
		Elephant = "Rare",
		Giraffe = "Uncommon",
		Gorilla = "Common",
		Crocodile = "Common",
		Tiger = "Rare",
		Rhino = "Rare",
	},
	MaxLevel = 3,
	-- Revenu de base (pièces/minute au niveau 1) selon la rareté.
	BaseIncomePerMinute = { Common = 6, Uncommon = 9, Rare = 15 }, -- Uncommon : meme valeur que Habitats.BaseIncome
	-- Multiplicateur de revenu par niveau.
	LevelMultiplier = { 1, 2.2, 4 },
	-- Coût pour atteindre le niveau N (le niveau 1 est offert à la capture), par rareté.
	UpgradeCost = {
		Common = { [2] = 200, [3] = 700 },
		Uncommon = { [2] = 300, [3] = 1000 },
		Rare = { [2] = 450, [3] = 1500 },
	},
	-- Plafonds : une espèce ne dépasse jamais ce revenu/min, et le stock d'un habitat est limité (minutes de revenu).
	MaxIncomePerMinute = 80,
	MaxStoredMinutes = 480,
}

export type Habitat = { level: number, stored: number, lastTick: number }
export type State = { version: number, habitats: { [string]: Habitat } }

local function isNumber(v: any): boolean
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

function Zoo.newState(): State
	return { version = 1, habitats = {} }
end

function Zoo.isKnownSpecies(species: any): boolean
	return type(species) == "string" and Zoo.CONFIG.Species[species] ~= nil
end

function Zoo.incomePerMinute(species: string, level: number): number
	local rarity = Zoo.CONFIG.Species[species]
	if rarity == nil or not isNumber(level) or level < 1 then
		return 0
	end
	level = math.min(math.floor(level), Zoo.CONFIG.MaxLevel)
	local income = Zoo.CONFIG.BaseIncomePerMinute[rarity] * Zoo.CONFIG.LevelMultiplier[level]
	return math.min(income, Zoo.CONFIG.MaxIncomePerMinute)
end

-- Coût du prochain niveau, ou nil si niveau max / habitat inconnu.
function Zoo.nextUpgradeCost(species: string, level: number): number?
	local rarity = Zoo.CONFIG.Species[species]
	if rarity == nil or level >= Zoo.CONFIG.MaxLevel then
		return nil
	end
	return Zoo.CONFIG.UpgradeCost[rarity][level + 1]
end

-- Capture d'une espèce : crée l'habitat niveau 1 (idempotent). `now` = horodatage serveur.
function Zoo.unlock(state: State, species: any, now: number): (boolean, string?)
	if not Zoo.isKnownSpecies(species) then
		return false, "unknown_species"
	end
	if not isNumber(now) then
		return false, "bad_time"
	end
	if state.habitats[species] == nil then
		state.habitats[species] = { level = 1, stored = 0, lastTick = now }
	end
	return true, nil
end

-- Ajoute au stock de l'habitat le revenu écoulé depuis lastTick (plafonné). Un temps qui recule ne donne rien.
local function settle(species: string, h: Habitat, now: number)
	local elapsed = now - h.lastTick
	if isNumber(elapsed) and elapsed > 0 then
		local rate = Zoo.incomePerMinute(species, h.level)
		local cap = rate * Zoo.CONFIG.MaxStoredMinutes
		h.stored = math.min(cap, h.stored + rate * elapsed / 60)
		h.lastTick = now
	elseif isNumber(now) and elapsed < 0 then
		h.lastTick = now -- horloge qui recule : on recale sans rien créditer
	end
end

-- Revenu en attente (pièces entières) pour un habitat, SANS modifier l'état.
function Zoo.pending(state: State, species: string, now: number): number
	local h = state.habitats[species]
	if h == nil then
		return 0
	end
	local copy = { level = h.level, stored = h.stored, lastTick = h.lastTick }
	settle(species, copy, now)
	return math.floor(copy.stored)
end

-- Encaisse tous les habitats. Retourne le nombre de pièces entières gagnées ; le reste fractionnaire est conservé.
function Zoo.collect(state: State, now: number): number
	if not isNumber(now) then
		return 0
	end
	local total = 0
	for species, h in pairs(state.habitats) do
		settle(species, h, now)
		local whole = math.floor(h.stored)
		h.stored -= whole
		total += whole
	end
	return total
end

-- Validation seule (aucun effet de bord, donc idempotente) : { ok, reason, cost }.
function Zoo.canUpgrade(state: State, species: any, coins: any): { ok: boolean, reason: string?, cost: number? }
	if not Zoo.isKnownSpecies(species) then
		return { ok = false, reason = "unknown_species" }
	end
	local h = state.habitats[species]
	if h == nil then
		return { ok = false, reason = "locked" }
	end
	local cost = Zoo.nextUpgradeCost(species, h.level)
	if cost == nil then
		return { ok = false, reason = "max_level" }
	end
	if not isNumber(coins) or coins < cost then
		return { ok = false, reason = "not_enough_coins", cost = cost }
	end
	return { ok = true, cost = cost }
end

-- Amélioration. Seul `species` vient du client ; `coins` (solde serveur) et `now` (horloge serveur) sont fournis par le serveur.
-- Retourne { ok, reason, coins (nouveau solde), level, cost }. Le revenu accumulé avant l'achat est crédité à l'ancien taux.
function Zoo.upgrade(
	state: State,
	species: any,
	coins: number,
	now: number
): { ok: boolean, reason: string?, coins: number, level: number?, cost: number? }
	local check = Zoo.canUpgrade(state, species, coins)
	if not check.ok then
		return { ok = false, reason = check.reason, coins = coins, cost = check.cost }
	end
	local h = state.habitats[species]
	settle(species, h, now)
	h.level += 1
	return { ok = true, coins = coins - (check.cost :: number), level = h.level, cost = check.cost }
end

-- Point d'entrée type pour un RemoteFunction : `request` vient du client et n'est lu que pour `.species`
-- (tout champ de temps, montant ou niveau envoyé par le client est ignoré).
function Zoo.handleUpgrade(state: State, request: any, coins: number, serverNow: number)
	local species = nil
	if type(request) == "table" then
		species = request.species
	end
	return Zoo.upgrade(state, species, coins, serverNow)
end

-- Sérialisation / reprise depuis une sauvegarde (versionnée, tolérante). Les valeurs invalides sont ramenées dans les bornes.
function Zoo.serialize(state: State): any
	local out = { version = state.version, habitats = {} }
	for species, h in pairs(state.habitats) do
		out.habitats[species] = { level = h.level, stored = h.stored, lastTick = h.lastTick }
	end
	return out
end

function Zoo.deserialize(data: any, now: number): State
	local state = Zoo.newState()
	if type(data) ~= "table" or type(data.habitats) ~= "table" then
		return state
	end
	for species, h in pairs(data.habitats) do
		if Zoo.isKnownSpecies(species) and type(h) == "table" then
			local level = isNumber(h.level) and math.clamp(math.floor(h.level), 1, Zoo.CONFIG.MaxLevel) or 1
			local rate = Zoo.incomePerMinute(species, level)
			local stored = isNumber(h.stored) and math.clamp(h.stored, 0, rate * Zoo.CONFIG.MaxStoredMinutes) or 0
			local lastTick = isNumber(h.lastTick) and math.min(h.lastTick, now) or now
			state.habitats[species] = { level = level, stored = stored, lastTick = lastTick }
		end
	end
	return state
end

return Zoo
