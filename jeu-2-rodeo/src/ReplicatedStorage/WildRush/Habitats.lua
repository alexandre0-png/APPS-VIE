-- Habitats : habitats evolutifs, un par espece (logique PURE). Les variantes d'une espece se regroupent dans son enclos.
-- Structure commune par habitat : HabitatId, AnimalCompatible, Niveau (1..9), PrixAmelioration, Revenus (pieces/min),
-- BonusRarete (plafonne), Capacite, Decorations, Attractivite. Les parametres viennent de la classe de l'espece et de
-- l'ile (ZooData) : aucun script par habitat.
local ZooData, ZooState, HabitatPerks
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	ZooState = require(script.Parent:WaitForChild("ZooState"))
	HabitatPerks = require(script.Parent:WaitForChild("HabitatPerks"))
else
	ZooData = require("./ZooData")
	ZooState = require("./ZooState")
	HabitatPerks = require("./HabitatPerks")
end

local Habitats = {}

-- 9 niveaux (jeu de reference). Les niveaux 1 a 5 sont INCHANGES (revenus, couts, capacites, bonus) : les joueurs existants
-- gardent exactement leurs habitats ; les niveaux 6 a 9 s'ajoutent au-dessus.
Habitats.MAX_LEVEL = 9
Habitats.LEGACY_MAX_LEVEL = 5 -- ancien plafond (reference pour les formules normalisees sur 5 niveaux, ex. Satisfaction)
Habitats.LevelNames =
	{ "basique", "amélioré", "développé", "expert", "légendaire", "mythique", "ancestral", "cosmique", "suprême" }
Habitats.BaseIncome = { Common = 6, Uncommon = 9, Rare = 15, Epic = 26, Legendary = 45 } -- pieces/min au niveau 1, ile 1
-- Revenus : au-dela du niveau 5, MAX_INCOME (3000) reste applique ; les habitats legendaires des dernieres iles y
-- plafonnent des le niveau 5/6 (les niveaux suivants y apportent alors surtout des avantages de cavalcade, pas de revenu).
Habitats.LevelMultiplier = { 1, 2, 3.4, 5.5, 9, 13, 18, 25, 35 }
Habitats.BaseUpgrade = { Common = 150, Uncommon = 250, Rare = 450, Epic = 900, Legendary = 1800 }
Habitats.UpgradeFactor = { [2] = 1, [3] = 3.5, [4] = 10, [5] = 28, [6] = 60, [7] = 120, [8] = 240, [9] = 500 }
Habitats.Capacity = { 4, 8, 14, 22, 32, 42, 54, 68, 84 } -- visiteurs simultanes
Habitats.BaseAttract = { Common = 10, Uncommon = 16, Rare = 26, Epic = 42, Legendary = 70 }
Habitats.MAX_INCOME = 3000
Habitats.MAX_STORED_MINUTES = 480
-- Bonus de rarete : +1 % a +5 % selon le niveau (jamais une garantie), plafond cumule par groupe.
Habitats.RarityBonusByLevel = { 0.01, 0.02, 0.03, 0.04, 0.05, 0.06, 0.07, 0.08, 0.09 }
Habitats.RarityBonusCap = 0.15
Habitats.UpkeepPerLevel = 0.1 -- depense par minute et par niveau (x multiplicateur d'ile)

local function species(id)
	return ZooData.SpeciesById[id]
end

function Habitats.isKnown(id)
	return type(id) == "string" and species(id) ~= nil
end

function Habitats.islandMults(id)
	local sp = species(id)
	if not sp then
		return nil
	end
	local _, island = ZooData.islandIndex(sp.Island)
	return island
end

-- Revenu potentiel (pieces/min) pour une espece et un niveau.
function Habitats.income(id, level)
	local sp = species(id)
	if not sp or not ZooState.isNumber(level) or level < 1 then
		return 0
	end
	level = math.min(math.floor(level), Habitats.MAX_LEVEL)
	local island = Habitats.islandMults(id)
	local v = Habitats.BaseIncome[sp.Class] * island.Income * Habitats.LevelMultiplier[level]
	return math.min(math.floor(v * 10 + 0.5) / 10, Habitats.MAX_INCOME)
end

-- Multiplicateur de revenus de zoo donne par le perk du niveau 4 (« +50 % de billets » de l'espece), a partir du niveau 4.
-- CHOIX : Habitats.income reste la table de niveaux PURE (1..5 inchanges, donc aucun revenu existant ne bouge) ; le +50 %
-- est expose a part. A brancher la ou le revenu d'une espece est reellement verse : Visitors.lua (frais d'arret,
-- Habitats.income(c.id, h.level)) et Services/Progress.lua (revenu total et par espece) -> Habitats.incomeWithPerks.
function Habitats.perkIncomeMult(id, level)
	if not species(id) or not ZooState.isNumber(level) then
		return 1
	end
	level = math.min(math.floor(level), Habitats.MAX_LEVEL)
	return HabitatPerks.effectsAt(id, level).TicketMult
end

-- Revenu avec le perk de billets (toujours <= MAX_INCOME).
function Habitats.incomeWithPerks(id, level)
	local v = Habitats.income(id, level) * Habitats.perkIncomeMult(id, level)
	return math.min(math.floor(v * 10 + 0.5) / 10, Habitats.MAX_INCOME)
end

-- Cout pour atteindre `level` (2..9), nil sinon.
function Habitats.upgradeCost(id, level)
	local sp = species(id)
	if not sp or not ZooState.isNumber(level) or level < 2 or level > Habitats.MAX_LEVEL then
		return nil
	end
	local island = Habitats.islandMults(id)
	local v = Habitats.BaseUpgrade[sp.Class] * island.Cost * Habitats.UpgradeFactor[math.floor(level)]
	return math.floor(v / 10 + 0.5) * 10
end

function Habitats.nextCost(id, level)
	return Habitats.upgradeCost(id, level + 1)
end

function Habitats.capacity(level)
	level = ZooState.clamp(math.floor(level or 1), 1, Habitats.MAX_LEVEL)
	return Habitats.Capacity[level]
end

-- Bonus de rarete d'UN habitat (0 si inconnu).
function Habitats.rarityBonus(level)
	level = ZooState.clamp(math.floor(level or 1), 1, Habitats.MAX_LEVEL)
	return Habitats.RarityBonusByLevel[level]
end

-- Somme des decorations de l'habitat (liste d'ids), bornee.
function Habitats.decorAttract(decor)
	local total = 0
	if type(decor) == "table" then
		for i = 1, math.min(#decor, ZooData.MaxDecorPerHabitat) do
			local d = ZooData.DecorationById[decor[i]]
			if d and d.Kind == "habitat" then
				total += d.Attract or 0
			end
		end
	end
	return total
end

-- Attractivite d'un habitat : classe x niveau + decorations.
function Habitats.attractiveness(id, h)
	local sp = species(id)
	if not sp or type(h) ~= "table" then
		return 0
	end
	local level = ZooState.clamp(math.floor(h.level or 1), 1, Habitats.MAX_LEVEL)
	return Habitats.BaseAttract[sp.Class] * (1 + 0.5 * (level - 1)) + Habitats.decorAttract(h.decor)
end

-- Fiche complete d'un habitat (structure commune).
function Habitats.describe(id, h)
	local sp = species(id)
	if not sp or type(h) ~= "table" then
		return nil
	end
	local level = ZooState.clamp(math.floor(h.level or 1), 1, Habitats.MAX_LEVEL)
	return {
		HabitatId = id,
		AnimalCompatible = id,
		Group = sp.Group,
		Island = sp.Island,
		Niveau = level,
		NiveauNom = Habitats.LevelNames[level],
		PrixAmelioration = Habitats.upgradeCost(id, level + 1),
		Revenus = Habitats.income(id, level),
		BonusRarete = Habitats.rarityBonus(level),
		Capacite = Habitats.capacity(level),
		RevenusAvecPerks = Habitats.incomeWithPerks(id, level),
		Perk = HabitatPerks.describe(id, level + 1), -- avantage du niveau suivant (nil au niveau max)
		Perks = HabitatPerks.effectsAt(id, level), -- effets cumules du niveau actuel
		Decorations = h.decor or {},
		Attractivite = Habitats.attractiveness(id, h),
		Style = h.style,
	}
end

-- Apercu avant/apres d'une amelioration (interface : "affichage des bonus avant et apres").
function Habitats.preview(id, level)
	if not Habitats.isKnown(id) or not ZooState.isNumber(level) then
		return nil
	end
	level = ZooState.clamp(math.floor(level), 1, Habitats.MAX_LEVEL)
	local after = math.min(level + 1, Habitats.MAX_LEVEL)
	return {
		Cost = Habitats.upgradeCost(id, level + 1),
		Perk = HabitatPerks.describe(id, level + 1),
		Before = {
			Revenus = Habitats.income(id, level),
			BonusRarete = Habitats.rarityBonus(level),
			Capacite = Habitats.capacity(level),
		},
		After = {
			Revenus = Habitats.income(id, after),
			BonusRarete = Habitats.rarityBonus(after),
			Capacite = Habitats.capacity(after),
		},
	}
end

-- Debloque l'habitat d'une espece (idempotent). `now` : horloge serveur.
function Habitats.unlock(state, id)
	if not Habitats.isKnown(id) then
		return false, "unknown_species"
	end
	if state.habitats[id] == nil then
		state.habitats[id] = { level = 1, decor = {}, style = "safari" }
	end
	return true, nil
end

-- Validation seule d'une amelioration.
function Habitats.canUpgrade(state, id, coins)
	if not Habitats.isKnown(id) then
		return { ok = false, reason = "unknown_species" }
	end
	local h = state.habitats[id]
	if h == nil then
		return { ok = false, reason = "locked" }
	end
	if h.level >= Habitats.MAX_LEVEL then
		return { ok = false, reason = "max_level" }
	end
	local cost = Habitats.upgradeCost(id, h.level + 1)
	if not ZooState.isNumber(coins) or coins < cost then
		return { ok = false, reason = "not_enough_coins", cost = cost }
	end
	return { ok = true, cost = cost }
end

-- Amelioration : retourne { ok, reason, coins (nouveau solde), level, cost }. Un seul niveau a la fois.
function Habitats.upgrade(state, id, coins)
	local check = Habitats.canUpgrade(state, id, coins)
	if not check.ok then
		return { ok = false, reason = check.reason, coins = coins, cost = check.cost }
	end
	local h = state.habitats[id]
	h.level += 1
	return { ok = true, coins = coins - check.cost, level = h.level, cost = check.cost }
end

-- Decoration d'un habitat : consomme 1 element de l'inventaire. Retourne ok, raison.
function Habitats.addDecor(state, id, decoId)
	local h = state.habitats[id]
	local d = ZooData.DecorationById[decoId]
	if h == nil then
		return false, "locked"
	end
	if d == nil or d.Kind ~= "habitat" then
		return false, "bad_item"
	end
	if #h.decor >= ZooData.MaxDecorPerHabitat then
		return false, "habitat_full"
	end
	if (state.inventory[decoId] or 0) < 1 then
		return false, "not_owned"
	end
	state.inventory[decoId] -= 1
	table.insert(h.decor, decoId)
	if d.Style then
		h.style = d.Style
	end
	return true, nil
end

-- Retire une decoration (retour a l'inventaire, jamais perdue : refuse si l'inventaire est plein).
function Habitats.removeDecor(state, id, index)
	local h = state.habitats[id]
	if h == nil then
		return false, "locked"
	end
	if not ZooState.isNumber(index) or index < 1 or index > #h.decor or index ~= math.floor(index) then
		return false, "bad_index"
	end
	local decoId = h.decor[index]
	if (state.inventory[decoId] or 0) >= ZooState.MAX_COUNT then
		return false, "inventory_full" -- le retrait ferait perdre la decoration : on refuse et l'enclos est inchange
	end
	table.remove(h.decor, index)
	state.inventory[decoId] = (state.inventory[decoId] or 0) + 1
	-- le style actif doit rester un style present dans l'enclos : sinon retour au dernier style restant (ou safari)
	if not Habitats.styleAvailable(state, id, h.style) then
		local last = h.decor[#h.decor] and ZooData.DecorationById[h.decor[#h.decor]]
		h.style = last and last.Style or "safari"
	end
	return true, nil
end

-- Styles que l'enclos peut afficher : safari (de base) + chaque style d'une decoration posee dans l'enclos.
-- Liste ordonnee comme ZooData.Styles. Un style premium ne s'obtient donc qu'en possedant une de ses decorations.
function Habitats.styles(state, id)
	local h = state.habitats[id]
	local present = { safari = true }
	if h then
		for _, decoId in ipairs(h.decor) do
			local d = ZooData.DecorationById[decoId]
			if d and d.Style then
				present[d.Style] = true
			end
		end
	end
	local out = {}
	for _, style in ipairs(ZooData.Styles) do
		if present[style] then
			table.insert(out, style)
		end
	end
	return out
end

function Habitats.styleAvailable(state, id, style)
	for _, s in ipairs(Habitats.styles(state, id)) do
		if s == style then
			return true
		end
	end
	return false
end

-- Choisit le style actif d'un enclos parmi les styles disponibles. Retourne ok, raison.
function Habitats.setStyle(state, id, style)
	if not Habitats.isKnown(id) then
		return false, "unknown_species"
	end
	local h = state.habitats[id]
	if h == nil then
		return false, "locked"
	end
	if type(style) ~= "string" then
		return false, "bad_style"
	end
	local known = false
	for _, s in ipairs(ZooData.Styles) do
		known = known or s == style
	end
	if not known then
		return false, "bad_style"
	end
	if not Habitats.styleAvailable(state, id, style) then
		return false, "style_locked"
	end
	h.style = style
	return true, nil
end

-- Bonus de rarete applique a l'apparition d'une espece : somme des habitats du MEME groupe que l'espece cible,
-- plafonnee. Ne s'applique jamais a un groupe sans rapport. Ne garantit jamais une apparition (c'est un modificateur de poids).
function Habitats.groupBonus(state, groupId)
	local total = 0
	for id, h in pairs(state.habitats) do
		local sp = species(id)
		if sp and sp.Group == groupId then
			total += Habitats.rarityBonus(h.level)
		end
	end
	return math.min(total, Habitats.RarityBonusCap)
end

-- Bonus pour une espece cible (groupe de l'espece) ; 0 si inconnue.
function Habitats.bonusForSpecies(state, targetId)
	local sp = species(targetId)
	if not sp then
		return 0
	end
	return Habitats.groupBonus(state, sp.Group)
end

-- Multiplicateur de poids pour les especes rares (Rare et au-dela) ; les communes ne sont jamais boostees.
function Habitats.spawnWeightMultiplier(state, targetId)
	local sp = species(targetId)
	if not sp or ZooData.ClassIndex[sp.Class] < 3 then
		return 1
	end
	return 1 + Habitats.bonusForSpecies(state, targetId)
end

-- Depense d'entretien par minute (habitats uniquement ; les decorations coutent via Visitors/ZooStats).
function Habitats.upkeepPerMinute(state)
	local total = 0
	for id, h in pairs(state.habitats) do
		local island = Habitats.islandMults(id)
		if island then
			total += Habitats.UpkeepPerLevel * h.level * island.Income
		end
	end
	return total
end

-- Variantes possedees regroupees par espece (ids "<Espece>_<Cle>"). Retourne { [speciesId] = { variantId... } }.
function Habitats.groupVariants(ownedVariants)
	local out = {}
	if type(ownedVariants) ~= "table" then
		return out
	end
	for _, vid in ipairs(ownedVariants) do
		if type(vid) == "string" then
			local sp = string.match(vid, "^(.-)_[^_]+$")
			if sp and species(sp) then
				out[sp] = out[sp] or {}
				table.insert(out[sp], vid)
			end
		end
	end
	return out
end

return Habitats
