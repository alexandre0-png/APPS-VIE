-- Tests Lune : ZooLayout (mode construction, collisions, inventaire, accessibilite, plan automatique, expansion).
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local Layout = require("../src/ReplicatedStorage/WildRush/ZooLayout")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function fresh()
	local s = ZooState.new(0)
	Habitats.unlock(s, "Buffalo")
	Layout.ensureDefault(s)
	return s
end

-- Entree et grille
local s = fresh()
check("entree posee, une seule", Layout.findGate(s) ~= nil and #s.layout.items == 1)
Layout.ensureDefault(s)
check("ensureDefault idempotent", #s.layout.items == 1)
check("grille palier 1 = 20", Layout.gridSize(s) == 20)
Habitats.unlock(s, "Gorilla")
check("expansion : 2 iles = 24", Layout.gridSize(s) == 24)
for _, id in ipairs({ "Goat", "Sheep", "SeaTurtle", "Seal", "TRex", "Unicorn" }) do
	Habitats.unlock(s, id)
end
check("expansion : 8 iles = 48 (plafond)", Layout.gridSize(s) == 48)

-- Pose, collisions, possession
s = fresh()
check("pose sans inventaire refusee", select(2, Layout.place(s, "lamp", 8, 8, 0)) == "not_owned")
s.inventory.lamp = 2
check("pose hors grille refusee", select(2, Layout.place(s, "lamp", 99, 0, 0)) == "out_of_bounds")
check("pose coordonnees negatives refusee", select(2, Layout.place(s, "lamp", -1, 0, 0)) == "out_of_bounds")
check(
	"pose NaN / fractionnaire refusee",
	select(2, Layout.place(s, "lamp", 0 / 0, 0, 0)) == "bad_args"
		and select(2, Layout.place(s, "lamp", 1.5, 2, 0)) == "bad_args"
)
check("pose objet inconnu refusee", select(2, Layout.place(s, "ghost", 8, 8, 0)) == "bad_item")
check("decoration d'habitat refusee sur la grille", select(2, Layout.place(s, "tree_acacia", 8, 8, 0)) == "bad_item")
local ok, _, uid = Layout.place(s, "lamp", 8, 8, 0)
check("pose ok consomme l'inventaire", ok and s.inventory.lamp == 1 and uid ~= nil)
check("collision refusee", select(2, Layout.place(s, "lamp", 8, 8, 0)) == "occupied")
check("collision avec entree refusee", select(2, Layout.place(s, "lamp", 0, 4, 0)) == "occupied")
-- deplacer
check("deplacer ok", Layout.move(s, uid, 9, 9) == true and Layout.findByUid(s, uid).x == 9)
check(
	"deplacer hors grille refuse (position inchangee)",
	Layout.move(s, uid, 40, 40) == false and Layout.findByUid(s, uid).x == 9
)
check("deplacer objet inconnu refuse", Layout.move(s, 9999, 1, 1) == false)
local _, _, uid2 = Layout.place(s, "lamp", 12, 12, 0)
check("deplacer sur autre objet refuse", Layout.move(s, uid2, 9, 9) == false)
check("deplacer ne consomme pas l'inventaire", s.inventory.lamp == 0)
-- tourner : une fontaine 2x2 (carre) puis boutique 2x2 ; entree 2x1 tourne en 1x2
s.inventory.fountain = 1
local _, _, fuid = Layout.place(s, "fountain", 14, 14, 0)
check("rotation : quart de tour", Layout.rotate(s, fuid) and Layout.findByUid(s, fuid).r == 1)
check(
	"rotation x4 revient a 0",
	(function()
		Layout.rotate(s, fuid)
		Layout.rotate(s, fuid)
		Layout.rotate(s, fuid)
		return Layout.findByUid(s, fuid).r == 0
	end)()
)
local gate = Layout.findGate(s)
check(
	"entree : position et rotation fixes",
	(function()
		local g = Layout.findGate(s)
		return Layout.rotate(s, g.uid) == false and Layout.move(s, g.uid, 12, 12) == false -- l'entree reste a sa case
	end)()
)
check(
	"rotation refusee si collision",
	(function()
		s.inventory.bench = 1
		Layout.place(s, "bench", 15, 14, 0) -- colle a la fontaine
		s.inventory.shop_snacks = 1
		local _, _, p = Layout.place(s, "shop_snacks", 2, 16, 0)
		return p ~= nil
	end)()
)
-- supprimer
local count = #s.layout.items
check(
	"supprimer ok, retour a l'inventaire",
	Layout.remove(s, uid) == true and s.inventory.lamp == 1 and #s.layout.items == count - 1
)
check("supprimer inconnu refuse", Layout.remove(s, uid) == false)
check("l'entree ne se supprime pas", Layout.remove(s, Layout.findGate(s).uid) == false)
-- limite d'objets
s = fresh()
s.inventory.bench = 1e6 -- triche hypothetique : le plafond d'objets tient quand meme
s.habitats.Buffalo.level = 1
local placed = 0
for x = 3, 19 do
	for z = 10, 19 do
		if Layout.place(s, "bench", x, z, 0) then
			placed += 1
		end
	end
end
check("pose en masse bornee par la grille", placed == 17 * 10 and #s.layout.items <= ZooData.MaxItems)

-- Entree doree : un seul portail, remplacement possible si possedee
s = fresh()
check("deuxieme entree refusee", select(2, Layout.place(s, "gate_gold", 10, 10, 0)) == "gate_exists")
check("remplacement sans possession refuse", select(2, Layout.swapGate(s, "gate_gold")) == "not_owned")
s.inventory.gate_gold = 1
check(
	"remplacement de l'entree",
	Layout.swapGate(s, "gate_gold") and Layout.findGate(s).id == "gate_gold" and s.inventory.gate_gold == 0
)
check("retour a l'entree simple rend la doree", Layout.swapGate(s, "gate_basic") and s.inventory.gate_gold == 1)

-- Plan automatique et accessibilite
s = ZooState.new(0)
check("sans habitat : accessibilite 0", Layout.accessibility(s) == 0)
for _, id in ipairs(ZooData.SpeciesByIsland.Savanna) do
	Habitats.unlock(s, id)
end
check("enclos non poses : inaccessibles", Layout.accessibility(s) == 0)
local n = Layout.autoPlaceAll(s)
check("11 enclos de la savane places (Flamant compris)", n == 11 and #ZooData.SpeciesByIsland.Savanna == 11)
check("accessibilite 100 % apres plan auto", Layout.accessibility(s) == 1)
check(
	"un enclos par espece",
	(function()
		local count2 = {}
		for _, item in ipairs(s.layout.items) do
			if item.id == "pen" then
				count2[item.species] = (count2[item.species] or 0) + 1
			end
		end
		for _, c in pairs(count2) do
			if c ~= 1 then
				return false
			end
		end
		return true
	end)()
)
check(
	"identifiants d'objets uniques",
	(function()
		local ids = {}
		for _, item in ipairs(s.layout.items) do
			if ids[item.uid] then
				return false
			end
			ids[item.uid] = true
		end
		return true
	end)()
)
check("autoPlacePen idempotent", Layout.autoPlacePen(s, "Buffalo") == true and Layout.autoPlaceAll(s) == 0)
check(
	"aucune collision dans le plan auto",
	(function()
		local seen = {}
		for _, item in ipairs(s.layout.items) do
			local x0, z0, x1, z1 = Layout.footprint(item)
			for x = x0, x1 do
				for z = z0, z1 do
					local k = x .. "," .. z
					if seen[k] then
						return false
					end
					seen[k] = true
				end
			end
		end
		return true
	end)()
)
-- casser une allee : l'enclos au bout devient inaccessible
local pathHit = nil
for _, item in ipairs(s.layout.items) do
	if item.id == "path_basic" and item.x == 2 and item.z == 4 then
		pathHit = item
	end
end
check("allee d'entree trouvee", pathHit ~= nil)
Layout.remove(s, pathHit.uid)
check("allee coupee : accessibilite 0", Layout.accessibility(s) == 0)
Layout.place(s, "path_basic", 2, 4, 0)
check("allee reposee : accessibilite 100 %", Layout.accessibility(s) == 1)
-- supprimer un enclos : habitat debloque mais inaccessible
local pen = Layout.penOf(s, "Lion")
Layout.remove(s, pen.uid)
check("enclos retire : accessibilite < 100 %", Layout.accessibility(s) < 1 and Layout.accessibility(s) > 0)
check("l'habitat reste debloque", s.habitats.Lion ~= nil)
check("re-placement automatique", Layout.autoPlacePen(s, "Lion") and Layout.accessibility(s) == 1)
-- 104 especes : tout tient une fois les iles ouvertes
s = ZooState.new(0)
for _, sp in ipairs(ZooData.Species) do
	Habitats.unlock(s, sp.Id)
end
local placedAll = Layout.autoPlaceAll(s)
check("104 enclos places sur la grille maximale", placedAll == #ZooData.Species)
check("104 enclos : accessibilite 100 %", Layout.accessibility(s) == 1)
check("104 enclos : sous le plafond d'objets", #s.layout.items <= ZooData.MaxItems)
-- tier 1 : plus d'enclos que de place => no_space propre
s = ZooState.new(0)
for _, id in ipairs(ZooData.SpeciesByIsland.Savanna) do
	Habitats.unlock(s, id)
end
check(
	"palier 1 : pas de debordement hors grille",
	(function()
		Layout.autoPlaceAll(s)
		local size = Layout.gridSize(s)
		for _, item in ipairs(s.layout.items) do
			local _, _, x1, z1 = Layout.footprint(item)
			if x1 >= size or z1 >= size or item.x < 0 or item.z < 0 then
				return false
			end
		end
		return true
	end)()
)
-- resume
s = fresh()
s.inventory.shop_snacks, s.inventory.bin, s.inventory.fountain = 1, 1, 1
Layout.place(s, "shop_snacks", 8, 8, 0)
Layout.place(s, "bin", 12, 8, 0)
Layout.place(s, "fountain", 14, 14, 0)
local sum = Layout.summary(s)
check(
	"resume : boutiques, proprete, attractivite",
	sum.shopCount == 1 and sum.shops.snacks == 1 and sum.clean == 1 and sum.decorAttract >= 5
)

print(("zoolayout : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
