--!strict
-- TrackPrep : cache PARTAGÉ des pistes préparées (TrackKit.prepare au pas de 4 studs). Un module = une instance par client : PoleClient,
-- NpcSkiers, AvalancheClient, AmbientClient, MarkClient, RaceScenery et la forêt lisent la même préparation au lieu d'en refaire une chacun.
-- La préparation est en LECTURE SEULE. Clé = la définition de piste elle-même (clés faibles : rien n'est retenu après elle).
local TrackPrep = {}

TrackPrep.STEP = 4 -- studs : pas commun de tous les systèmes d'ambiance
TrackPrep.computed = 0 -- préparations réellement calculées (tests)

local cache: { [any]: any } = setmetatable({}, { __mode = "k" }) :: any

function TrackPrep.get(TrackKit: any, def: any): any
	local prep = cache[def]
	if not prep then
		prep = TrackKit.prepare(def, TrackPrep.STEP)
		cache[def] = prep
		TrackPrep.computed += 1
	end
	return prep
end

-- Copie de TrackKit dont `prepare(def, 4)` passe par le cache (bibliothèques injectées : ForestWorld prépare chaque piste deux fois).
function TrackPrep.wrap(TrackKit: any): any
	local kit = table.clone(TrackKit)
	kit.prepare = function(def: any, step: number?)
		if step == TrackPrep.STEP then
			return TrackPrep.get(TrackKit, def)
		end
		return TrackKit.prepare(def, step)
	end
	return kit
end

return TrackPrep
