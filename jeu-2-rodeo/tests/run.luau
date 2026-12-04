-- Tests Lune du coeur de course WILD RUSH : AnimalConfig, GameConfig, Rules, Segments.
-- Logique pure : aucun service Roblox. Lancer avec tools/run_tests.sh.
local process = require("@lune/process")
local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

check("placeholder", true)

print(string.format("run : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
