-- Tests Lune de la duree du ralenti de decouverte (Rules.discoveryDuration) et de GameConfig.Discovery.
-- Logique pure : aucun service Roblox. Lancer avec tools/run_tests.sh.
local process = require("@lune/process")
local cfg = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- valeurs DEFAUT documentees dans GameConfig
check("DEFAUT : premiere decouverte 1.6 s", cfg.Discovery.FirstSeconds == 1.6)
check("DEFAUT : decouverte suivante 0.6 s", cfg.Discovery.NextSeconds == 0.6)
check("premiere decouverte plus longue que les suivantes", cfg.Discovery.FirstSeconds > cfg.Discovery.NextSeconds)
check("durees strictement positives", cfg.Discovery.NextSeconds > 0)
check("zoom ferme mais lisible (20 a 60)", cfg.Discovery.ZoomFov >= 20 and cfg.Discovery.ZoomFov <= 60)

-- pas une nouvelle espece (variante seulement) : aucun ralenti
check("sans nouvelle espece : nil (premiere session)", Rules.discoveryDuration(false, true, cfg) == nil)
check("sans nouvelle espece : nil (session suivante)", Rules.discoveryDuration(false, false, cfg) == nil)

-- nouvelle espece : longue pour la premiere de la session, courte ensuite
check("premiere decouverte : duree longue", Rules.discoveryDuration(true, true, cfg) == cfg.Discovery.FirstSeconds)
check("decouverte suivante : duree courte", Rules.discoveryDuration(true, false, cfg) == cfg.Discovery.NextSeconds)

-- la duree suit la configuration (pas de constante codee en dur)
local custom = { Discovery = { FirstSeconds = 3, NextSeconds = 1, ZoomFov = 30 } }
check("duree lue dans la configuration fournie", Rules.discoveryDuration(true, true, custom) == 3)
check("duree suivante lue dans la configuration fournie", Rules.discoveryDuration(true, false, custom) == 1)

print(string.format("discovery : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
