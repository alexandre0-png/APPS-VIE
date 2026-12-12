--!strict
-- Construit le village au démarrage (terrain + décor de remplacement). Le village est la zone d'apparition de la station.
local VillageBuilder = require(script.Parent:WaitForChild("VillageBuilder")) :: any

local ok, err = pcall(VillageBuilder.build)
if not ok then
	warn("[Village] échec de construction : " .. tostring(err))
end
