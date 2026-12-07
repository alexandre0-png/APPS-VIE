-- Corrections de l'audit : Leopard/Hyene cassent, SeasonPass.claim refuse les entrees client malformees.
local process = require("@lune/process")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")
local SeasonPass = require("../src/ReplicatedStorage/WildRush/SeasonPass")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local obstacle = { Breakable = true }
for _, species in ipairs({ "Leopard", "Hyena" }) do
	local a = AnimalConfig.Animals[species]
	check(species .. " : Breaks actif", a ~= nil and a.Breaks == true)
	check(species .. " : casse avec un bon jet", a ~= nil and Rules.resolveObstacle(obstacle, a, 0.1) == "break")
	check(species .. " : crash avec un mauvais jet", a ~= nil and Rules.resolveObstacle(obstacle, a, 0.9) == "crash")
end

local state = { SeasonXP = 100000, Claimed = {} }
local total = 0
for _, tier in ipairs({ 0.1, 0.2, -1, -2, 0, 1.5 }) do
	for _, track in ipairs({ "a", "b", "Free" }) do
		total += SeasonPass.claim(state, tier, track, false)
	end
end
check("tiers non entiers ou < 1 : rien", total == 0)
check("piste inconnue : rien", SeasonPass.claim(state, 1, "x", true) == 0)
check("type invalide : rien", SeasonPass.claim(state, "1", "Free", false) == 0)
check("cas nominal : paye une fois", SeasonPass.claim(state, 1, "Free", false) == SeasonPass.FREE_COINS)
check("cas nominal : pas deux fois", SeasonPass.claim(state, 1, "Free", false) == 0)

print(("audit2 : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
