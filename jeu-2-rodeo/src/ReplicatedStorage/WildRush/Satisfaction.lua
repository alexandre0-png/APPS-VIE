-- Satisfaction : note du zoo de 0 a 100 (logique PURE) d'apres sept facteurs :
-- diversite, rarete, qualite des habitats, decoration, proprete, accessibilite, boutiques.
local ZooData, ZooState, Habitats, Layout
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	ZooState = require(script.Parent:WaitForChild("ZooState"))
	Habitats = require(script.Parent:WaitForChild("Habitats"))
	Layout = require(script.Parent:WaitForChild("ZooLayout"))
else
	ZooData = require("./ZooData")
	ZooState = require("./ZooState")
	Habitats = require("./Habitats")
	Layout = require("./ZooLayout")
end

local Satisfaction = {}

-- Poids (somme = 1) et cibles. Chaque facteur est borne dans [0, 1].
Satisfaction.Weights = {
	diversity = 0.15,
	rarity = 0.10,
	quality = 0.20,
	decoration = 0.15,
	cleanliness = 0.15,
	accessibility = 0.15,
	shops = 0.10,
}
Satisfaction.DiversityTarget = 20 -- especes pour une diversite maximale
Satisfaction.DecorHabitatTarget = 12 -- points de decoration moyens par habitat
Satisfaction.DecorZooTarget = 40 -- points de decoration du zoo
Satisfaction.ShopsPerPens = 4 -- une boutique pour 4 enclos suffit

local function clamp01(v)
	return ZooState.clamp(v, 0, 1)
end

-- Retourne { score (0..100), factors = { diversity, rarity, quality, decoration, cleanliness, accessibility, shops } }.
function Satisfaction.compute(state)
	local n, classSum, levelSum, decorSum = 0, 0, 0, 0
	for id, h in pairs(state.habitats) do
		local sp = ZooData.SpeciesById[id]
		if sp then
			n += 1
			classSum += ZooData.ClassIndex[sp.Class]
			levelSum += h.level
			decorSum += Habitats.decorAttract(h.decor)
		end
	end
	local summary = Layout.summary(state)
	local f = {}
	f.diversity = clamp01(n / Satisfaction.DiversityTarget)
	f.rarity = n > 0 and clamp01((classSum / n - 1) / 4) or 0
	f.quality = n > 0 and clamp01(levelSum / n / Habitats.LEGACY_MAX_LEVEL) or 0
	local decorHabitat = n > 0 and clamp01(decorSum / n / Satisfaction.DecorHabitatTarget) or 0
	local decorZoo = clamp01(summary.decorAttract / Satisfaction.DecorZooTarget)
	f.decoration = 0.5 * decorHabitat + 0.5 * decorZoo
	f.cleanliness = clamp01(state.clean)
	f.accessibility = clamp01(Layout.accessibility(state))
	local wanted = math.max(1, math.ceil(n / Satisfaction.ShopsPerPens))
	f.shops = clamp01(summary.shopCount / wanted)
	local score = 0
	for name, w in pairs(Satisfaction.Weights) do
		score += w * f[name]
	end
	return { score = math.floor(score * 1000 + 0.5) / 10, factors = f }
end

return Satisfaction
