--!nocheck
-- Tests Lune autonomes de Zoo.lua : `lune run jeu-2-rodeo/tests/zoo.luau` depuis la racine du dépôt (ou `lune run tests/zoo.luau` depuis jeu-2-rodeo).
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local path = "src/ReplicatedStorage/WildRush/Zoo.lua"
if not fs.isFile(path) then
	path = "jeu-2-rodeo/" .. path
end
local Zoo = luau.load(fs.readFile(path), { debugName = "Zoo" })()

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("  ECHEC : " .. name)
	end
end
local C = Zoo.CONFIG

-- Habitat verrouillé
local s = Zoo.newState()
local r = Zoo.upgrade(s, "Tiger", 1e9, 0)
check("verrouillé : refus", r.ok == false and r.reason == "locked" and r.coins == 1e9)
check("verrouillé : aucun habitat créé", next(s.habitats) == nil)
check(
	"espèce inconnue refusée",
	Zoo.unlock(s, "Dragon", 0) == false and Zoo.upgrade(s, "Dragon", 1e9, 0).reason == "unknown_species"
)
check("espèce non-string refusée", Zoo.upgrade(s, {}, 1e9, 0).reason == "unknown_species")
check("unlock temps NaN refusé", Zoo.unlock(s, "Zebra", 0 / 0) == false)

-- Déblocage idempotent, niveau 1
check("unlock ok", Zoo.unlock(s, "Zebra", 100) == true)
s.habitats.Zebra.stored = 5
Zoo.unlock(s, "Zebra", 999)
check(
	"unlock idempotent (ne réinitialise pas)",
	s.habitats.Zebra.level == 1 and s.habitats.Zebra.stored == 5 and s.habitats.Zebra.lastTick == 100
)
s.habitats.Zebra.stored = 0

-- Amélioration sans pièces
r = Zoo.upgrade(s, "Zebra", C.UpgradeCost.Common[2] - 1, 100)
check("sans pièces : refus", r.ok == false and r.reason == "not_enough_coins" and s.habitats.Zebra.level == 1)
check(
	"pièces invalides refusées",
	Zoo.upgrade(s, "Zebra", "999999", 100).ok == false and Zoo.upgrade(s, "Zebra", 0 / 0, 100).ok == false
)

-- Montée de niveau, coût croissant, pas de niveau 4
r = Zoo.upgrade(s, "Zebra", 10000, 100)
check("niveau 2 : coût débité", r.ok and r.level == 2 and r.coins == 10000 - C.UpgradeCost.Common[2])
r = Zoo.upgrade(s, "Zebra", 10000, 100)
check("niveau 3 : coût débité", r.ok and r.level == 3 and r.coins == 10000 - C.UpgradeCost.Common[3])
check(
	"coûts croissants",
	C.UpgradeCost.Common[3] > C.UpgradeCost.Common[2] and C.UpgradeCost.Rare[3] > C.UpgradeCost.Rare[2]
)
r = Zoo.upgrade(s, "Zebra", 1e9, 100)
check("pas de niveau 4", r.ok == false and r.reason == "max_level" and s.habitats.Zebra.level == 3 and r.coins == 1e9)

-- Revenus : croissance par niveau, plafond de revenu/min
for species in pairs(C.Species) do
	local a, b, c = Zoo.incomePerMinute(species, 1), Zoo.incomePerMinute(species, 2), Zoo.incomePerMinute(species, 3)
	check("revenu croissant " .. species, a > 0 and b > a and c > b and c <= C.MaxIncomePerMinute)
end
check("rare > commun", Zoo.incomePerMinute("Tiger", 1) > Zoo.incomePerMinute("Zebra", 1))
check(
	"niveau hors bornes",
	Zoo.incomePerMinute("Zebra", 0) == 0
		and Zoo.incomePerMinute("Zebra", 99) == Zoo.incomePerMinute("Zebra", 3)
		and Zoo.incomePerMinute("Nope", 1) == 0
)

-- Revenu sur 0 s
local z = Zoo.newState()
Zoo.unlock(z, "Elephant", 1000)
check("revenu sur 0 s = 0", Zoo.collect(z, 1000) == 0 and Zoo.pending(z, "Elephant", 1000) == 0)
-- Revenu normal : 1 min niveau 1 rare = 15
check("revenu 60 s", Zoo.pending(z, "Elephant", 1060) == 15 and Zoo.collect(z, 1060) == 15)
check("collecte puis rien", Zoo.collect(z, 1060) == 0)
-- pending sans effet de bord
Zoo.pending(z, "Elephant", 5000)
check("pending sans effet de bord", z.habitats.Elephant.lastTick == 1060)
-- fractions conservées
check("fraction conservée", Zoo.collect(z, 1061) == 0 and Zoo.collect(z, 1064) == 1)

-- Long délai plafonné
local z2 = Zoo.newState()
Zoo.unlock(z2, "Tiger", 0)
local cap = Zoo.incomePerMinute("Tiger", 1) * C.MaxStoredMinutes
check("long délai plafonné", Zoo.collect(z2, 10 * 365 * 86400) == math.floor(cap))
check("après plafond rien de plus tant que pas de temps", Zoo.collect(z2, 10 * 365 * 86400) == 0)

-- Temps qui recule / invalide
local z3 = Zoo.newState()
Zoo.unlock(z3, "Zebra", 1000)
check("temps qui recule : rien", Zoo.collect(z3, 500) == 0 and z3.habitats.Zebra.lastTick == 500)
check("temps NaN : rien", Zoo.collect(z3, 0 / 0) == 0)

-- Horodatage client ignoré
local z4 = Zoo.newState()
Zoo.unlock(z4, "Zebra", 1000)
Zoo.unlock(z4, "Elephant", 1000)
local before = Zoo.pending(z4, "Zebra", 1000)
local req = { species = "Zebra", clientTime = 9e9, timestamp = 9e9, now = 9e9, coins = 9e9, level = 3, cost = 0 }
local res = Zoo.handleUpgrade(z4, req, 50, 1000)
check("client : pièces/temps/coût ignorés", res.ok == false and res.reason == "not_enough_coins" and res.coins == 50)
res = Zoo.handleUpgrade(z4, req, 5000, 1000)
check(
	"client : niveau demandé ignoré (+1 seulement)",
	res.ok and res.level == 2 and z4.habitats.Zebra.lastTick == 1000
)
check("client : aucun revenu gagné par faux temps", Zoo.pending(z4, "Zebra", 1000) == before)
check(
	"handleUpgrade requête invalide",
	Zoo.handleUpgrade(z4, nil, 5000, 1000).reason == "unknown_species"
		and Zoo.handleUpgrade(z4, "x", 5000, 1000).ok == false
)

-- Revenu crédité à l'ancien taux avant l'amélioration
local z5 = Zoo.newState()
Zoo.unlock(z5, "Zebra", 0)
Zoo.upgrade(z5, "Zebra", 1000, 600) -- 10 min niveau 1 = 60 pièces
check("ancien taux avant achat", z5.habitats.Zebra.level == 2 and Zoo.collect(z5, 600) == 60)

-- Idempotence de la validation
local z6 = Zoo.newState()
Zoo.unlock(z6, "Rhino", 0)
local snap = Zoo.serialize(z6)
local c1 = Zoo.canUpgrade(z6, "Rhino", 1e6)
local c2 = Zoo.canUpgrade(z6, "Rhino", 1e6)
check("canUpgrade idempotent", c1.ok and c2.ok and c1.cost == c2.cost)
local snap2 = Zoo.serialize(z6)
check(
	"canUpgrade sans effet",
	snap.habitats.Rhino.level == snap2.habitats.Rhino.level and snap2.habitats.Rhino.stored == 0
)
local u1 = Zoo.upgrade(z6, "Rhino", C.UpgradeCost.Rare[2], 0)
local u2 = Zoo.upgrade(z6, "Rhino", u1.coins, 0)
check(
	"rejouer l'achat : un seul niveau payé",
	u1.ok and u2.ok == false and u2.reason == "not_enough_coins" and z6.habitats.Rhino.level == 2 and u1.coins == 0
)

-- Sérialisation robuste
local d = Zoo.deserialize({
	habitats = {
		Tiger = { level = 99, stored = 1e12, lastTick = 9e12 },
		Dragon = { level = 1 },
		Zebra = { level = "x" },
	},
}, 5000)
check(
	"deserialize borné",
	d.habitats.Tiger.level == 3
		and d.habitats.Tiger.stored <= Zoo.incomePerMinute("Tiger", 3) * C.MaxStoredMinutes
		and d.habitats.Tiger.lastTick == 5000
)
check("deserialize filtre", d.habitats.Dragon == nil and d.habitats.Zebra.level == 1)
check("deserialize nil", next(Zoo.deserialize(nil, 0).habitats) == nil)
local rt = Zoo.deserialize(Zoo.serialize(z5), 600)
check("aller-retour", rt.habitats.Zebra.level == 2)

print(string.format("zoo : %d assertions réussies, %d échecs", passed, failed))
process.exit(failed == 0 and 0 or 1)
