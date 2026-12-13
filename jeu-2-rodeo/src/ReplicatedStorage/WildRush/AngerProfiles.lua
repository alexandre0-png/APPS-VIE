-- AngerProfiles : COLERE PAR ESPECE (regle R20 ; logique PURE, Lune). La colere n'est JAMAIS une defaite en soi.
-- Durée avant colere = AngerTime du catalogue (AnimalConfig), deja reglee par espece (et par les avantages d'habitat via
-- PerkRuntime.effectiveAnimal). Avertissement visuel Warn = 1,5 s avant (evenement « AngerWarn » au client).
-- Effets (Effect) :
--   buck   : ruade / secousse (Buffle, Zebre, defaut) : la monture se secoue, la course continue (deja en place) ;
--   throw  : projette le cavalier vers l'AVANT (Elephant x1,3 ; Girafe x1,5, plus haut) : saut FORCE, il faut retomber sur
--            un animal (sinon regle « animal rate » habituelle) ;
--   sprint : accelere temporairement (Autruche : x1,4 pendant 3 s) ;
--   wobble : oscille lateralement (Vautour et oiseaux : 6 studs, 2,5 s) ;
--   eat    : ralentit (x0,6 pendant 2,5 s) puis MANGE l'animal sauvage le plus proche devant (Lion ; s'appuie sur la regle
--            « manger » de PerkRuntime : meme retrait sans capture ni decouverte).
local AngerProfiles = {}

AngerProfiles.WARN = 1.5 -- s avant la colere

local BUCK = { Effect = "buck", Duration = 1.2 }

AngerProfiles.Table = {
	Buffalo = BUCK,
	Zebra = BUCK,
	Elephant = { Effect = "throw", Duration = 1.2, DistanceMult = 1.3 },
	Giraffe = { Effect = "throw", Duration = 1.2, DistanceMult = 1.5, Peak = 1.3 },
	Ostrich = { Effect = "sprint", Duration = 3, SpeedMult = 1.4 },
	Vulture = { Effect = "wobble", Duration = 2.5, Amplitude = 6, Hz = 1.2 },
	Eagle = { Effect = "wobble", Duration = 2.5, Amplitude = 6, Hz = 1.2 },
	Parrot = { Effect = "wobble", Duration = 2.5, Amplitude = 5, Hz = 1.4 },
	Toucan = { Effect = "wobble", Duration = 2.5, Amplitude = 5, Hz = 1.4 },
	SnowOwl = { Effect = "wobble", Duration = 2.5, Amplitude = 6, Hz = 1.2 },
	Crane = { Effect = "wobble", Duration = 2.5, Amplitude = 5, Hz = 1.2 },
	Lion = { Effect = "eat", Duration = 2.5, SpeedMult = 0.6, Range = 16 },
	-- especes entrees au catalogue (lot « animaux autres ») : colere propre, jamais mortelle (projection / oscillation
	-- protegees par le serveur comme pour l'Elephant et les oiseaux)
	Bison = { Effect = "throw", Duration = 1.2, DistanceMult = 1.2 }, -- charge tete baissee : projette devant
	Camel = { Effect = "wobble", Duration = 3, Amplitude = 4, Hz = 0.7 }, -- tangue (« vaisseau du desert »), lent et large
	Flamingo = { Effect = "wobble", Duration = 2, Amplitude = 5, Hz = 1.7 }, -- battements d'ailes affoles, courts
}

-- Profil d'une espece (defaut : ruade). animal (optionnel) : entree AnimalConfig pour Delay.
function AngerProfiles.get(species: string, animal)
	local p = AngerProfiles.Table[species] or BUCK
	local out = { Warn = AngerProfiles.WARN, Delay = animal and animal.AngerTime or nil }
	for k, v in pairs(p) do
		out[k] = v
	end
	return out
end

-- Valeur de la jauge (secondes ponderees, Rules.stepAnger) a partir de laquelle on avertit : Warn secondes AVANT la colere.
function AngerProfiles.warnAt(animal): number
	local rate = animal.AngerRateMult or 1
	return math.max(0, animal.AngerTime - AngerProfiles.WARN * rate)
end

function AngerProfiles.shouldWarn(anger: number, animal): boolean
	return type(anger) == "number" and anger >= AngerProfiles.warnAt(animal)
end

-- Effet en cours (apres la colere) : { Effect, T, Duration, ... }. start -> etat ; step -> (etat ou nil, evenement ou nil).
function AngerProfiles.start(species: string, animal)
	local p = AngerProfiles.get(species, animal)
	p.T = 0
	return p
end

function AngerProfiles.step(fx, dt: number)
	if not fx then
		return nil, nil
	end
	fx.T += math.max(0, dt or 0)
	if fx.T >= fx.Duration then
		return nil, fx.Effect == "eat" and "eat" or nil
	end
	return fx, nil
end

-- Multiplicateur de vitesse de course pendant l'effet (sprint > 1, eat < 1, sinon 1).
function AngerProfiles.speedMult(fx): number
	if fx and (fx.Effect == "sprint" or fx.Effect == "eat") then
		return fx.SpeedMult or 1
	end
	return 1
end

-- Deplacement lateral IMPOSE en cours (oscillation des oiseaux) : le serveur ne laisse alors ni obstacle ni animal tuer
-- (la colere ne tue jamais, REGLES R20).
function AngerProfiles.drifting(fx): boolean
	return fx ~= nil and fx.Effect == "wobble" and (fx.T or 0) < (fx.Duration or 0)
end

-- Decalage lateral (studs/s) de l'oscillation (wobble) a l'instant fx.T.
function AngerProfiles.wobbleVel(fx): number
	if not fx or fx.Effect ~= "wobble" then
		return 0
	end
	local w = 2 * math.pi * (fx.Hz or 1)
	return (fx.Amplitude or 5) * w * math.cos(w * fx.T)
end

-- Proie du Lion : animal sauvage non pris le plus proche DEVANT le cavalier (avant = -Z), a moins de range.
function AngerProfiles.nearestPrey(specs, x: number, z: number, range: number)
	local best, bestD = nil, math.huge
	for _, s in ipairs(specs or {}) do
		if not s.Taken and not s.Reinforcement and z - s.Z >= -2 then
			local d = math.sqrt((s.X - x) ^ 2 + (s.Z - z) ^ 2)
			if d <= range and d < bestD then
				best, bestD = s, d
			end
		end
	end
	return best
end

return AngerProfiles
