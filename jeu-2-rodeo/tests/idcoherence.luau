-- Tests Lune : coherence des identifiants Dex / ZooData / Catalog (especes et iles) ; Habitats.unlock connait tout le Dex.
local process = require("@lune/process")
local Dex = require("../src/ReplicatedStorage/WildRush/Dex")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local Catalog = require("../src/ReplicatedStorage/WildRush/Catalog")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local BossDefs = require("../src/ReplicatedStorage/WildRush/BossDefs")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local dexOk, zooOk = true, true
for _, s in ipairs(Dex.Species) do
	local z = ZooData.SpeciesById[s.Id]
	if not z or z.Island ~= s.Island then
		dexOk = false
		print("Dex sans equivalent ZooData : " .. s.Id)
	end
end
for _, z in ipairs(ZooData.Species) do
	local d = Dex.speciesById(z.Id)
	if not d or d.Island ~= z.Island then
		zooOk = false
		print("ZooData sans equivalent Dex : " .. z.Id)
	end
end
check("chaque espece du Dex existe dans ZooData (meme ile)", dexOk)
check("chaque espece de ZooData existe dans le Dex (meme ile)", zooOk)
check("memes effectifs", #Dex.Species == #ZooData.Species)

local catOk = true
for _, c in ipairs(Catalog.Species) do
	if Dex.speciesById(c.Id) == nil or ZooData.SpeciesById[c.Id] == nil then
		catOk = false
		print("Catalog absent du Dex ou de ZooData : " .. c.Id)
	end
end
check("chaque espece du Catalog existe dans Dex et ZooData", catOk)

local islandsOk = #ZooData.Islands == #Dex.IslandOrder
for i, id in ipairs(Dex.IslandOrder) do
	if ZooData.Islands[i] == nil or ZooData.Islands[i].Id ~= id then
		islandsOk = false
	end
end
check("iles ZooData = Dex.IslandOrder (meme ordre)", islandsOk)
local bossOk = true
-- lot 3 : une ile de progression peut avoir plusieurs regions (Antique = Olympus + GreatWall) : ses regions sont dans ZooData
local Islands = require("../src/ReplicatedStorage/WildRush/Islands")
for _, id in ipairs(BossDefs.AllIslands) do
	for _, region in ipairs(Islands.isActive(id) and Islands.zonesOf(id) or { id }) do
		if ZooData.islandIndex(region) == nil then
			bossOk = false
		end
	end
end
check("iles de BossDefs presentes dans ZooData (par region)", bossOk)
for _, old in ipairs({ "SnowyOwl", "SkyWolf", "GreatWhite" }) do
	check("ancien id absent : " .. old, ZooData.SpeciesById[old] == nil)
end

local unlockOk = true
local s = ZooState.new(0)
for _, sp in ipairs(Dex.Species) do
	local ok, why = Habitats.unlock(s, sp.Id)
	if not ok or why == "unknown_species" then
		unlockOk = false
	end
end
check("Habitats.unlock : jamais unknown_species pour une espece du Dex", unlockOk)

-- economie : plafond respecte pour toutes les especes, tous niveaux
local capOk = true
for _, sp in ipairs(ZooData.Species) do
	for lvl = 1, Habitats.MAX_LEVEL do
		if Habitats.income(sp.Id, lvl) > Habitats.MAX_INCOME then
			capOk = false
		end
	end
end
check("revenus <= MAX_INCOME pour toutes les especes", capOk)

print(("idcoherence : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
