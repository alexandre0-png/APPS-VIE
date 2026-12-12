--!nocheck
-- Tests Lune autonomes de Behaviour.lua : `lune run jeu-2-rodeo/prep/behaviour/behaviour.luau` depuis la racine du dépôt.
local process = require("@lune/process")
local Behaviour = require("../src/ReplicatedStorage/WildRush/Behaviour")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")

-- Schemas par espece : AnimalConfig (Lion absent du jeu pour l'instant : schema de test).
local Animals = {}
for k, v in pairs(AnimalConfig.Animals) do
	Animals[k] = v
end
Animals.Lion = { Behaviour = "charge" }

local B = {
	CONFIG = Behaviour.CONFIG,
	newRng = Behaviour.newRng,
	seedFor = Behaviour.seedFor,
	bounds = Behaviour.bounds,
	step = Behaviour.step,
	pattern = function(id)
		return Behaviour.pattern(id, Animals)
	end,
	newState = function(id, x, rng)
		return Behaviour.newState(id, x, rng, Animals)
	end,
}
Behaviour.CONFIG.Species = nil

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("  ECHEC : " .. name)
	end
end

-- Schémas connus (île 1)
check("Buffalo = wander", B.pattern("Buffalo") == "wander")
check("Zebra = flee", B.pattern("Zebra") == "flee")
check("Elephant = stay", B.pattern("Elephant") == "stay")
check("Giraffe = wander", B.pattern("Giraffe") == "wander")
check("Lion = charge", B.pattern("Lion") == "charge")
for sp in pairs(Animals) do
	check("schéma valide : " .. sp, B.CONFIG.Patterns[B.pattern(sp)] ~= nil)
end

-- Espèce inconnue refusée proprement
local p, e = B.pattern("Dragon")
check("espèce inconnue : nil + raison", p == nil and e == "unknown_species")
check("espèce non-string", B.pattern(42) == nil and B.pattern(nil) == nil and B.pattern({}) == nil)
local st, e2 = B.newState("Dragon", 0, B.newRng(1))
check("newState espèce inconnue", st == nil and e2 == "unknown_species")
check("step état invalide", B.step({ species = "Dragon", x = 0 }, 0.1, B.newRng(1)) == nil)
check("step sans rng", B.step({ species = "Zebra", x = 0 }, 0.1, nil) == nil)

-- Park-Miller : valeur de référence (seed 1 -> 48271 puis 48271^2 mod 2^31-1 = 182605794)
local r = B.newRng(1)
check("Park-Miller 1er", math.abs(r() * 2147483647 - 48271) < 1e-6)
check("Park-Miller 2e", math.abs(r() * 2147483647 - 182605794) < 1e-6)
local rz = B.newRng(0)
check("seed 0 corrigée (jamais bloquée)", rz() > 0)

-- Bornes de couloirs sur 10 000 pas, toutes espèces, avec menace/cible pour fuite/charge
local lo, hi = B.bounds()
check("bornes dans la piste (6 x 14), en deça des falaises", lo == -40 and hi == 40 and hi < 41)
for sp in pairs(Animals) do
	local rng = B.newRng(B.seedFor("run1", 7, sp))
	local s = B.newState(sp, 0, rng)
	local ok, finite = true, true
	for i = 1, 10000 do
		s.threatX = (i // 200) % 2 == 0 and s.x - 5 or s.x + 5
		s.targetX = (i // 300) % 2 == 0 and 25 or -25
		s = B.step(s, 1 / 60, rng)
		if s.x < lo or s.x > hi then
			ok = false
		end
		if s.x ~= s.x or s.vx ~= s.vx then
			finite = false
		end
	end
	check("10000 pas dans les bornes : " .. sp, ok and finite)
end
-- départ hors piste écrêté, gros dt écrêté
local far = B.newState("Zebra", 9999, B.newRng(3))
check("position initiale écrêtée", far.x == hi)
local big = B.step(B.newState("Zebra", 0, B.newRng(3)), 1e9, B.newRng(3))
check("dt énorme écrêté", big.x >= lo and big.x <= hi and math.abs(big.x) <= B.CONFIG.MaxDt * 30)

-- Déterminisme / variation
local function trace(seed, species)
	local rng = B.newRng(seed)
	local s = B.newState(species, 0, rng)
	local xs = {}
	for i = 1, 600 do
		s = B.step(s, 1 / 30, rng)
		xs[i] = s.x
	end
	return xs
end
local function same(a, b)
	for i = 1, #a do
		if a[i] ~= b[i] then
			return false
		end
	end
	return true
end
for _, sp in { "Buffalo", "Zebra", "Giraffe", "Lion" } do
	check("même graine = même trajectoire : " .. sp, same(trace(99, sp), trace(99, sp)))
	check("graine différente = trajectoire différente : " .. sp, not same(trace(99, sp), trace(100, sp)))
end
check("seedFor : partie différente = graine différente", B.seedFor("a", 1, "Lion") ~= B.seedFor("b", 1, "Lion"))
check("seedFor stable", B.seedFor("a", 1, "Lion") == B.seedFor("a", 1, "Lion"))
check("seedFor entité différente", B.seedFor("a", 1, "Lion") ~= B.seedFor("a", 2, "Lion"))
check("seedFor valide (1..2^31-2)", B.seedFor("x", 0, "Zebra") >= 1 and B.seedFor(12345, 9, "Rhino") < 2147483647)
check("stay ne bouge jamais", trace(5, "Elephant")[600] == 0)

-- Pas de mouvement sans dt, rng non consommé, état non muté
local rng = B.newRng(11)
local s0 = B.newState("Buffalo", 4, rng)
s0.vx = 3
local probe = B.newRng(11)
B.newState("Buffalo", 4, probe)
for _, bad in { 0, -1, 0 / 0, math.huge, "x", nil } do
	local s1 = B.step(s0, bad, rng)
	check(
		"dt invalide : aucun mouvement",
		s1 ~= nil and s1.x == 4 and s1.vx == 3 and s1.timer == s0.timer and s1.cycle == s0.cycle
	)
end
check("dt invalide : rng non consommé", rng() == probe())
local before = s0.x
B.step(s0, 0.1, rng)
check("step ne mute pas l'état reçu", s0.x == before)

-- Fuite : s'éloigne de la menace ; charge : cycle complet
local fr = B.newRng(4)
local z = B.newState("Zebra", 0, fr)
z.threatX = -10
for _ = 1, 60 do
	z = B.step(z, 1 / 30, fr)
	z.threatX = -10
end
check("fuite : s'éloigne de la menace", z.x > 5)
local cr = B.newRng(8)
local l = B.newState("Lion", 0, cr)
l.targetX = 20
local sawDash, dashMoved = false, false
for _ = 1, 600 do
	l = B.step(l, 1 / 30, cr)
	if l.mode == "dash" then
		sawDash = true
		if math.abs(l.vx) > 10 then
			dashMoved = true
		end
	end
end
check("charge : phase de dash rapide atteinte", sawDash and dashMoved)
check("charge : cycles comptés", l.cycle >= 1)

print(string.format("behaviour : %d assertions réussies, %d échecs", passed, failed))
process.exit(failed == 0 and 0 or 1)
