-- Tests Lune : ZooData (75 especes) et Habitats (niveaux 1 a 5, bonus plafonne, amelioration, decorations).
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local ZooIncome = require("../src/ReplicatedStorage/WildRush/ZooIncome")
local Catalog = require("../src/ReplicatedStorage/WildRush/Catalog")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- DONNEES -----------------------------------------------------------------------------------------------------
check(
	"117 especes (104 + 11 des iles de course Desert, Canyon violet, Neige + Flamant, Bison)",
	#ZooData.Species == 117
)
local expected = {
	Savanna = 11, -- + Flamant (atelier felins)
	Jungle = 10,
	Desert = 4,
	PurpleCanyon = 3,
	Snow = 4,
	Glacier = 10, -- + Bison
	Outback = 8, -- Chameau passe a la Grande Muraille
	Polar = 10,
	Jurassic = 12,
	Fantasy = 10,
	Ocean = 14,
	Olympus = 4,
	Garden = 8,
	GreatWall = 9, -- + Chameau
}
for island, n in pairs(expected) do
	check(island .. " : " .. n .. " especes", #ZooData.SpeciesByIsland[island] == n)
end
local seen, allValid = {}, true
for _, sp in ipairs(ZooData.Species) do
	if
		seen[sp.Id]
		or ZooData.ClassIndex[sp.Class] == nil
		or ZooData.Groups[sp.Group] == nil
		or ZooData.islandIndex(sp.Island) == nil
	then
		allValid = false
		print("espece invalide : " .. sp.Id)
	end
	seen[sp.Id] = true
end
check("ids uniques, classes/groupes/iles valides", allValid)
-- Coherence avec le catalogue (non modifie) : meme ile, meme rarete
local coherent = true
for _, c in ipairs(Catalog.Species) do
	local sp = ZooData.SpeciesById[c.Id]
	if not sp or sp.Island ~= c.Island or sp.Class ~= c.Rarity then
		coherent = false
		print("incoherent avec Catalog : " .. c.Id)
	end
end
check("especes du Catalog : ile et rarete identiques", coherent)
check("calendrier : 30 jours", #ZooData.Calendar == 30)
local calOk = true
for _, e in ipairs(ZooData.Calendar) do
	local d = ZooData.DecorationById[e.Item]
	if not d or (e.Free and e.Robux) or (d.Robux and not e.Robux) then
		calOk = false
		print("calendrier incoherent jour " .. e.Day)
	end
end
check("calendrier : objets existants, jamais un objet Robux gratuit", calOk)
local noIds = true
for _, d in ipairs(ZooData.Decorations) do
	for k, v in pairs(d) do
		if (k == "ProductId" or k == "GamePassId" or k == "AssetId") or (type(v) == "number" and k == "Robux") then
			noIds = false
		end
	end
end
check("aucun identifiant Roblox (Game Pass / produit) dans les donnees", noIds)

-- NIVEAUX ET PARAMETRES -------------------------------------------------------------------------------------
check(
	"revenu croit avec le niveau",
	(function()
		for _, sp in ipairs(ZooData.Species) do
			local prev = 0
			for l = 1, 5 do
				local v = Habitats.income(sp.Id, l)
				if v <= prev or v > Habitats.MAX_INCOME then
					return false
				end
				prev = v
			end
		end
		return true
	end)()
)
check(
	"cout croit avec le niveau 2..9, nil hors 2..9 (plafond passe de 5 a 9)",
	(function()
		for _, sp in ipairs(ZooData.Species) do
			local prev = 0
			for l = 2, 9 do
				local c = Habitats.upgradeCost(sp.Id, l)
				if c == nil or c <= prev then
					return false
				end
				prev = c
			end
			if Habitats.upgradeCost(sp.Id, 1) ~= nil or Habitats.upgradeCost(sp.Id, 10) ~= nil then
				return false
			end
		end
		return true
	end)()
)
check("revenu : ile plus loin = plus cher (meme classe)", Habitats.income("Buffalo", 1) < Habitats.income("Gorilla", 1))
check(
	"cout : ile plus loin = plus cher (meme classe)",
	Habitats.upgradeCost("Buffalo", 2) < Habitats.upgradeCost("Gorilla", 2)
)
check(
	"espece inconnue : revenu 0, cout nil",
	Habitats.income("Dragonne", 1) == 0 and Habitats.upgradeCost("Dragonne", 2) == nil
)
check("niveau invalide : revenu 0", Habitats.income("Lion", 0 / 0) == 0 and Habitats.income("Lion", -3) == 0)
check("niveau > 9 plafonne", Habitats.income("Lion", 99) == Habitats.income("Lion", 9))
check(
	"capacite croissante 1..9 (1..5 inchanges)",
	Habitats.capacity(1) == 4
		and Habitats.capacity(5) == 32
		and Habitats.capacity(9) == 84
		and Habitats.capacity(99) == 84
)
check("bonus rarete 1 % a 5 %", Habitats.rarityBonus(1) == 0.01 and Habitats.rarityBonus(5) == 0.05)

-- STRUCTURE COMMUNE ---------------------------------------------------------------------------------------
local s = ZooState.new(0)
check("unlock espece inconnue refuse", Habitats.unlock(s, "Dragonne") == false)
check("unlock ok", Habitats.unlock(s, "Buffalo") == true)
s.habitats.Buffalo.level = 3
Habitats.unlock(s, "Buffalo")
check("unlock idempotent", s.habitats.Buffalo.level == 3)
local d = Habitats.describe("Buffalo", s.habitats.Buffalo)
check(
	"describe : champs de la structure commune",
	d.HabitatId == "Buffalo"
		and d.AnimalCompatible == "Buffalo"
		and d.Niveau == 3
		and d.PrixAmelioration == Habitats.upgradeCost("Buffalo", 4)
		and d.Revenus == Habitats.income("Buffalo", 3)
		and d.BonusRarete == 0.03
		and d.Capacite == 14
		and type(d.Decorations) == "table"
		and d.Attractivite > 0
)
local pv = Habitats.preview("Buffalo", 1)
check(
	"preview avant/apres",
	pv.Before.Revenus < pv.After.Revenus
		and pv.After.BonusRarete == 0.02
		and pv.Cost == Habitats.upgradeCost("Buffalo", 2)
)
local pmax = Habitats.preview("Buffalo", 9)
check("preview niveau max : avant = apres, pas de cout", pmax.Cost == nil and pmax.Before.Revenus == pmax.After.Revenus)

-- AMELIORATION ----------------------------------------------------------------------------------------------
local u = ZooState.new(0)
check("verrouille : refus", Habitats.upgrade(u, "Zebra", 1e9).reason == "locked")
check("inconnue : refus", Habitats.upgrade(u, "Zzz", 1e9).reason == "unknown_species")
check("non-string : refus", Habitats.upgrade(u, {}, 1e9).reason == "unknown_species")
Habitats.unlock(u, "Zebra")
local cost2 = Habitats.upgradeCost("Zebra", 2)
local r = Habitats.upgrade(u, "Zebra", cost2 - 1)
check(
	"pieces insuffisantes : rien ne change",
	r.ok == false and r.reason == "not_enough_coins" and u.habitats.Zebra.level == 1 and r.coins == cost2 - 1
)
check("pieces NaN refusees", Habitats.upgrade(u, "Zebra", 0 / 0).ok == false)
r = Habitats.upgrade(u, "Zebra", cost2 + 7)
check("amelioration niveau 2, solde debite", r.ok and r.level == 2 and r.coins == 7 and u.habitats.Zebra.level == 2)
local coins = 1e9
for _ = 1, 10 do
	local rr = Habitats.upgrade(u, "Zebra", coins)
	if rr.ok then
		coins = rr.coins
	end
end
check(
	"niveau max 9 jamais depasse",
	u.habitats.Zebra.level == 9 and Habitats.upgrade(u, "Zebra", 1e9).reason == "max_level"
)

-- BONUS DE RARETE PLAFONNE, PAR GROUPE ---------------------------------------------------------------
local b = ZooState.new(0)
check("aucun habitat : bonus 0", Habitats.bonusForSpecies(b, "Giraffe") == 0)
Habitats.unlock(b, "Elephant")
b.habitats.Elephant.level = 5
check("elephant niv 5 : +5 % pour les grands herbivores", Habitats.groupBonus(b, "Herbivore") == 0.05)
check(
	"jamais applique a un groupe sans rapport",
	Habitats.groupBonus(b, "BigCat") == 0 and Habitats.bonusForSpecies(b, "Lion") == 0
)
check(
	"rare herbivore boostee, commune jamais",
	Habitats.spawnWeightMultiplier(b, "Rhino") > 1 and Habitats.spawnWeightMultiplier(b, "Zebra") == 1
)
for _, id in ipairs({ "Buffalo", "Zebra", "Giraffe", "Rhino", "Hippo", "Boar", "Goat", "Llama" }) do
	Habitats.unlock(b, id)
	b.habitats[id].level = 5
end
check("bonus de groupe plafonne a 15 %", Habitats.groupBonus(b, "Herbivore") == Habitats.RarityBonusCap)
check("multiplicateur borne (jamais une garantie)", Habitats.spawnWeightMultiplier(b, "Rhino") <= 1.15 + 1e-9)

-- DECORATIONS D'HABITAT ----------------------------------------------------------------------------------
local dd = ZooState.new(0)
Habitats.unlock(dd, "Lion")
check("decor sans inventaire : refus", Habitats.addDecor(dd, "Lion", "tree_acacia") == false)
dd.inventory.tree_acacia = 2
dd.inventory.lamp = 1
check("decor de zoo refuse dans un habitat", select(2, Habitats.addDecor(dd, "Lion", "lamp")) == "bad_item")
check("decor inconnu refuse", select(2, Habitats.addDecor(dd, "Lion", "xx")) == "bad_item")
check("decor sur habitat verrouille refuse", select(2, Habitats.addDecor(dd, "Zebra", "tree_acacia")) == "locked")
check(
	"decor ok consomme l'inventaire",
	Habitats.addDecor(dd, "Lion", "tree_acacia") == true
		and dd.inventory.tree_acacia == 1
		and #dd.habitats.Lion.decor == 1
)
local before = Habitats.attractiveness("Lion", dd.habitats.Lion)
check("decor augmente l'attractivite", before > Habitats.BaseAttract.Epic)
check(
	"retirer rend a l'inventaire",
	Habitats.removeDecor(dd, "Lion", 1) == true and dd.inventory.tree_acacia == 2 and #dd.habitats.Lion.decor == 0
)
check(
	"retirer index invalide refuse",
	Habitats.removeDecor(dd, "Lion", 5) == false and Habitats.removeDecor(dd, "Lion", 0 / 0) == false
)
-- inventaire plein : le retrait est refuse, la decoration n'est pas perdue
do
	local full = ZooState.new(0)
	Habitats.unlock(full, "Lion")
	full.inventory.tree_acacia = 1
	Habitats.addDecor(full, "Lion", "tree_acacia")
	full.inventory.tree_acacia = ZooState.MAX_COUNT
	local ok, why = Habitats.removeDecor(full, "Lion", 1)
	check(
		"retrait refuse si inventaire plein, decoration conservee",
		ok == false
			and why == "inventory_full"
			and #full.habitats.Lion.decor == 1
			and full.inventory.tree_acacia == ZooState.MAX_COUNT
	)
end
dd.inventory.tree_acacia = 100
local filled = 0
for _ = 1, 30 do
	if Habitats.addDecor(dd, "Lion", "tree_acacia") then
		filled += 1
	end
end
check("capacite de decor plafonnee", filled == ZooData.MaxDecorPerHabitat)

-- VARIANTES REGROUPEES DANS L'ENCLOS ------------------------------------------------------------------
local g = Habitats.groupVariants({ "Buffalo_Base", "Buffalo_Dore", "Lion_Noir", "Inconnu_X", 5 })
check("variantes regroupees par espece (un enclos par espece)", #g.Buffalo == 2 and #g.Lion == 1 and g.Inconnu == nil)

-- Zoo.lua : Giraffe alignee sur Catalog / ZooData
do
	local Zoo = require("../src/ReplicatedStorage/WildRush/Zoo")
	check(
		"Zoo.CONFIG.Giraffe = rarete du Catalog (Uncommon)",
		Zoo.CONFIG.Species.Giraffe == "Uncommon"
			and Zoo.incomePerMinute("Giraffe", 1) > 0
			and Zoo.nextUpgradeCost("Giraffe", 1) ~= nil
	)
	for id, rarity in pairs(Zoo.CONFIG.Species) do
		check("Zoo.CONFIG " .. id .. " : meme rarete que ZooData", ZooData.SpeciesById[id].Class == rarity)
	end
end

-- NIVEAUX 6 A 9 ET PERKS ------------------------------------------------------------------------------------
check(
	"9 niveaux, 9 noms, tables completes",
	Habitats.MAX_LEVEL == 9
		and #Habitats.LevelNames == 9
		and #ZooIncome.LEVEL_MULT == 9
		and #Habitats.Capacity == 9
		and #Habitats.RarityBonusByLevel == 9
)
check(
	"niveaux 1 a 5 : multiplicateurs V2, capacites, bonus",
	table.concat(ZooIncome.LEVEL_MULT, ",", 1, 5) == "1,1.5,2,2.6,3.2"
		and table.concat(Habitats.Capacity, ",", 1, 5) == "4,8,14,22,32"
		and Habitats.rarityBonus(5) == 0.05
)
check(
	"revenu Buffalo niv. 1..5 (formule V2 : 24/h x multiplicateur)",
	Habitats.income("Buffalo", 1) == 0.4
		and Habitats.income("Buffalo", 2) == 0.6
		and Habitats.income("Buffalo", 3) == 0.8
		and Habitats.income("Buffalo", 4) == 1.04
		and Habitats.income("Buffalo", 5) == 1.28
)
-- courbe allegee (IMPL-HABITATS-NIVEAUX) : avant 80,160,280,480,800,1280,2000,3200 ; controle exact conserve
check("cout Buffalo niv. 2..9 = courbe allegee (Savane, Commun)", table.concat({
	Habitats.upgradeCost("Buffalo", 2),
	Habitats.upgradeCost("Buffalo", 3),
	Habitats.upgradeCost("Buffalo", 4),
	Habitats.upgradeCost("Buffalo", 5),
	Habitats.upgradeCost("Buffalo", 6),
	Habitats.upgradeCost("Buffalo", 7),
	Habitats.upgradeCost("Buffalo", 8),
	Habitats.upgradeCost("Buffalo", 9),
}, ",") == "80,160,240,360,520,720,1040,1440")
do
	local good = true
	for _, sp in ipairs(ZooData.Species) do
		local prev, prevCost = 0, 0
		for l = 1, 9 do
			local v, w = Habitats.income(sp.Id, l), Habitats.incomeWithPerks(sp.Id, l)
			if v < prev or v > Habitats.MAX_INCOME or w > Habitats.MAX_INCOME or w < v then
				good = false
			end
			prev = v
			local c = Habitats.upgradeCost(sp.Id, l)
			if l >= 2 and (c == nil or c <= prevCost) then
				good = false
			end
			prevCost = c or prevCost
		end
	end
	check("revenus 1..9 croissants (plafonnes a MAX_INCOME), couts croissants", good)
end
check("revenu niv. 9 > niv. 5 pour une espece commune", Habitats.income("Buffalo", 9) > Habitats.income("Buffalo", 5))
check(
	"perk +50 % de billets a partir du niveau 4 (multiplicateur separe)",
	Habitats.perkIncomeMult("Buffalo", 3) == 1
		and Habitats.perkIncomeMult("Buffalo", 4) == 1.5
		and Habitats.perkIncomeMult("Buffalo", 9) == 1.5
		and Habitats.perkIncomeMult("Zzz", 9) == 1
)
check(
	"revenu avec perks niv. 4 = 1,5 x revenu",
	Habitats.incomeWithPerks("Buffalo", 4) == 1.56
		and Habitats.incomeWithPerks("Buffalo", 3) == Habitats.income("Buffalo", 3)
)
local pd = Habitats.describe("Buffalo", { level = 3, decor = {} })
check(
	"describe : perk du niveau suivant (niv. 4)",
	pd.Perk ~= nil and pd.Perk.Level == 4 and pd.Perk.Text:find("50 %%") ~= nil and pd.Perks.Level == 3
)
check("describe niveau 9 : plus de perk suivant", Habitats.describe("Buffalo", { level = 9, decor = {} }).Perk == nil)
check(
	"preview expose le perk suivant",
	Habitats.preview("Buffalo", 1).Perk.Level == 2 and Habitats.preview("Buffalo", 9).Perk == nil
)
check("bonus de rarete 6 a 9 : 6 % a 9 %", Habitats.rarityBonus(9) == 0.09 and Habitats.rarityBonus(6) == 0.06)

print(("habitats : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
