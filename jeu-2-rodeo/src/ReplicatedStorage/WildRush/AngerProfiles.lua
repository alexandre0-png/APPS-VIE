-- AngerProfiles : COLERE PAR ESPECE (regle R20 ; logique PURE, Lune). La colere n'est JAMAIS une defaite en soi.
-- Refaite apres les retours v98 (S13 « mauvais enervement ») d'apres le jeu de reference (Rodeo Stampedia, categories
-- « Bucking / Throwing / Speeding / Smashing / Eating / Flying Animals » et fiches d'especes ; resume et sources dans
-- obsidian-studio/Jeux/Jeu-2-Rodeo-IMPL-RETOURS2-ANIMAUX.md). Aucun code ni asset copie : seulement le comportement.
-- Declenchement : jauge (Rules.stepAnger) qui monte pendant la monte jusqu'a AngerTime (catalogue, par espece, allonge par
-- les avantages d'habitat) ; avertissement Warn = 1,5 s avant (evenement « AngerWarn » : anneau rouge clignotant). Puis
-- secousse de la monture (Rules.TANTRUM_TIME) et l'effet propre a l'espece (Effect) :
--   buck   : RUADES (Buffle : ruades seches comme un taureau ; Zebre : trois petits bonds puis un grand saut, en boucle ;
--            Sanglier, Chevre, Lievre, Cheval...) : la monture se secoue et donne des ecarts lateraux brusques (Jolt) ;
--   throw  : PROJECTION vers l'avant (Elephant : s'arrete et projette loin avec la trompe ; Girafe : fouette du cou et lance
--            plus haut et plus loin ; Lama, Chameau, Minotaure, Kirin, gros animaux) : saut FORCE ; si le cavalier ne
--            retombe sur aucun animal, il est remis en selle (vol « Thrown », jamais une defaite) ;
--   sprint : EMBALLEMENT (Autruche, Loup, Elan, Guepard, Pangolin) : accelere progressivement (Ramp) puis se calme ;
--   wobble : PIQUES des oiseaux (Vautour, Aigle, Toucan...) : plonge et remonte en tanguant lateralement ;
--   eat    : PREDATEURS (Lion, Tigre, Ours, Crocodile...) : ralentit, puis se cabre et DESARCONNE le cavalier (projection
--            courte et haute, « Toss »). Dans le jeu de reference le predateur mange le cavalier (fin de partie) : ici la
--            colere ne tue jamais (REGLES DE BASE), seule la desarconnade est gardee.
-- JAMAIS MORTELLE, JAMAIS EXPLOITABLE : un ecart lateral IMPOSE (ruade, pique) n'est applique que s'il ne fait toucher
-- aucun obstacle ni animal (safeShift) ; il ne donne AUCUNE protection : ce que le joueur percute lui-meme reste mortel
-- (avant v98, une oscillation d'oiseau rendait le cavalier invulnerable 2,5 s). Les projections (throw, Toss) restent des
-- vols « Thrown » : remis en selle si rien dessous.
-- Champs visuels (client) : Label (texte court de l'effet), Shake (force de la secousse de camera, 0..1).
local AngerProfiles = {}

AngerProfiles.WARN = 1.5 -- s avant la colere

-- Gabarits par comportement (valeurs reprises par chaque espece, ajustees au cas par cas)
local function buck(duration, jolt, hz, style, label, shake)
	return {
		Effect = "buck",
		Duration = duration,
		Jolt = jolt, -- amplitude laterale (studs) des ruades
		Hz = hz,
		Style = style, -- "jerky" (seches, irregulieres) ou "hops" (3 petits bonds + 1 grand)
		Label = label or "ÇA RUE !",
		Shake = shake or 0.35,
	}
end
local function throw(mult, peak, label)
	return {
		Effect = "throw",
		Duration = 1.0,
		DistanceMult = mult,
		Peak = peak,
		Label = label or "PROJETÉ !",
		Shake = 0.5,
	}
end
local function sprint(mult, label)
	return {
		Effect = "sprint",
		Duration = 3,
		SpeedMult = mult,
		Ramp = 1.5,
		Label = label or "IL S'EMBALLE !",
		Shake = 0.25,
	}
end
local function swoop(amp, hz, duration)
	return {
		Effect = "wobble",
		Duration = duration or 2.5,
		Amplitude = amp,
		Hz = hz,
		Label = "IL PIQUE !",
		Shake = 0.3,
	}
end
local function eat(slow, toss)
	return {
		Effect = "eat",
		Duration = 2,
		SpeedMult = slow or 0.6,
		TossMult = toss or 0.8, -- projection courte (x la portee d'un saut)
		TossPeak = 1.5, -- et haute
		Label = "IL SE CABRE !",
		Shake = 0.45,
	}
end

local BUCK = buck(1.6, 1.2, 2.2, "jerky")

AngerProfiles.Table = {
	-- Savane
	Buffalo = buck(1.6, 1.4, 2.5, "jerky", "ÇA RUE !", 0.4), -- ruades seches de taureau
	Zebra = buck(2.0, 1.0, 1.6, "hops", "RUADES !", 0.35), -- 3 petits bonds puis un grand saut
	Hyena = buck(1.4, 1.2, 3.0, "jerky", "ÇA MORD !", 0.3), -- (hors reference) secousses nerveuses
	Elephant = throw(1.4, nil, "COUP DE TROMPE !"), -- s'arrete et projette loin devant
	Giraffe = throw(1.5, 1.3, "CATAPULTE !"), -- fouette du cou : plus loin et plus haut
	Ostrich = sprint(1.4, "ELLE S'EMBALLE !"), -- accelere de plus en plus
	Cheetah = sprint(1.35), -- (hors reference) coureur
	Vulture = swoop(6, 1.2),
	Flamingo = swoop(5, 1.7, 2), -- battements d'ailes affoles, courts
	Lion = eat(0.6, 0.8),
	Leopard = eat(0.65, 0.75), -- (hors reference) felin predateur
	-- Jungle
	Gorilla = buck(1.6, 1.4, 1.8, "jerky", "IL SE DÉCHAÎNE !", 0.45),
	Crocodile = eat(0.55, 0.7), -- alligator : predateur
	Boar = buck(1.4, 1.2, 3.0, "hops", "ÇA RUE !", 0.35),
	Parrot = swoop(5, 1.4),
	Toucan = swoop(5, 1.4),
	Hippo = throw(1.25, nil, "IL CHARGE !"),
	Tiger = eat(0.6, 0.8),
	Rhino = throw(1.3, nil, "IL CHARGE !"),
	Jaguar = eat(0.65, 0.75),
	Anaconda = eat(0.55, 0.7),
	-- Montagnes glacees
	Goat = buck(1.6, 1.2, 2.6, "hops", "ÇA SAUTE !", 0.35),
	Llama = throw(1.2, 1.2, "IL CRACHE !"),
	Fox = buck(1.2, 1.0, 3.0, "jerky"),
	Wolf = sprint(1.35, "IL S'EMBALLE !"),
	Yak = throw(1.3),
	Moose = sprint(1.3, "IL S'EMBALLE !"),
	Bison = throw(1.2, nil, "COUP DE TÊTE !"), -- charge tete baissee : projette devant
	Lynx = eat(0.7, 0.7),
	Bear = eat(0.55, 0.8),
	Eagle = swoop(6, 1.2),
	-- Terrains polaires
	Seal = buck(1.4, 1.0, 2.0, "hops", "ÇA GLISSE !", 0.3),
	Reindeer = buck(1.6, 1.2, 2.2, "hops"),
	ArcticFox = buck(1.2, 1.0, 3.0, "jerky"),
	Hare = buck(1.4, 1.0, 2.8, "hops", "ÇA BONDIT !", 0.3),
	Walrus = throw(1.25),
	KingPenguin = buck(1.4, 0.8, 2.4, "hops", "ÇA GLISSE !", 0.3),
	MuskOx = throw(1.2, nil, "COUP DE TÊTE !"),
	SnowOwl = swoop(6, 1.2),
	EmperorPenguin = buck(1.4, 0.8, 2.2, "hops", "ÇA GLISSE !", 0.3),
	PolarBear = eat(0.55, 0.8),
	-- Antique (Olympe + Grande Muraille)
	Deer = sprint(1.3, "ELLE S'EMBALLE !"), -- biche : coureuse
	Tortoise = throw(1.2, 1.2, "CARAPACE !"),
	Minotaur = throw(1.35, nil, "COUP DE CORNES !"),
	Hydra = throw(1.4, 1.3),
	Horse = buck(1.6, 1.2, 2.2, "hops", "IL SE CABRE !", 0.4),
	Camel = throw(1.25, 1.1, "IL CRACHE !"), -- reference : animal « lanceur »
	Monkey = buck(1.4, 1.2, 3.0, "jerky", "IL S'AGITE !", 0.3),
	Rooster = buck(1.2, 0.8, 3.0, "hops", "COCORICO !", 0.25),
	Crane = swoop(5, 1.2),
	Pangolin = sprint(1.3, "IL ROULE !"),
	Panda = buck(1.6, 1.0, 1.8, "jerky", "IL BOUDE !", 0.35),
	Kirin = throw(1.4, 1.3),
	ChineseDragon = eat(0.6, 0.9), -- reference : un dragon en colere se comporte comme un predateur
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
-- Evenement de fin : « toss » pour un predateur (eat) : le serveur projette alors le cavalier (vol Thrown).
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
		return nil, fx.Effect == "eat" and "toss" or nil
	end
	return fx, nil
end

-- Multiplicateur de vitesse de course pendant l'effet : sprint > 1 (montee progressive sur Ramp s), eat < 1, sinon 1.
function AngerProfiles.speedMult(fx): number
	if not fx then
		return 1
	end
	if fx.Effect == "sprint" then
		local ramp = fx.Ramp or 0
		local k = ramp > 0 and math.clamp((fx.T or 0) / ramp, 0, 1) or 1
		return 1 + ((fx.SpeedMult or 1) - 1) * k
	elseif fx.Effect == "eat" then
		return fx.SpeedMult or 1
	end
	return 1
end

-- Ecart lateral IMPOSE en cours (piques des oiseaux, ruades) ? N'accorde AUCUNE protection (voir safeShift).
function AngerProfiles.drifting(fx): boolean
	if not fx or (fx.T or 0) >= (fx.Duration or 0) then
		return false
	end
	return fx.Effect == "wobble" or (fx.Effect == "buck" and (fx.Jolt or 0) > 0)
end

-- Vitesse laterale (studs/s) imposee a l'instant fx.T : oscillation douce (oiseaux) ou ruades (enveloppe en cloche ;
-- « hops » : trois petits ecarts puis un grand, « jerky » : ecarts secs d'amplitude irreguliere). 0 hors effet.
function AngerProfiles.wobbleVel(fx): number
	if not fx then
		return 0
	end
	local t = fx.T or 0
	if fx.Effect == "wobble" then
		local w = 2 * math.pi * (fx.Hz or 1)
		return (fx.Amplitude or 5) * w * math.cos(w * t)
	elseif fx.Effect == "buck" and (fx.Jolt or 0) > 0 then
		local d = math.max(fx.Duration or 1, 0.1)
		if t >= d then
			return 0
		end
		local w = 2 * math.pi * (fx.Hz or 2)
		local env = math.sin(math.pi * t / d) -- monte puis retombe : jamais d'a-coup a l'entree ni a la sortie
		local amp = fx.Jolt
		local beat = math.floor(t * (fx.Hz or 2))
		if fx.Style == "hops" then
			amp *= (beat % 4 == 3) and 1.8 or 0.6 -- trois petits bonds, puis un grand saut
		else
			amp *= (beat % 3 == 1) and 1.4 or 0.8 -- ruades seches, irregulieres
		end
		return amp * w * math.cos(w * t) * env
	end
	return 0
end

-- Applique un ecart lateral IMPOSE dx a la position x (deja pilotee par le joueur) SANS jamais creer de contact :
-- hits(x) -> true si le cavalier toucherait un obstacle ou un animal a cette position. L'ecart est refuse s'il cree un
-- contact (la colere ne tue jamais) et il n'aide jamais a sortir d'un contact cree par le joueur (aucune immunite).
function AngerProfiles.safeShift(x: number, dx: number, hits): number
	if type(dx) ~= "number" or dx ~= dx or dx == 0 then
		return x
	end
	if hits and hits(x) then
		return x -- contact du fait du joueur : la colere ne le deplace pas (ni piege ni sauvetage)
	end
	local nx = x + dx
	if hits and hits(nx) then
		return x
	end
	return nx
end

-- Retombee apres une projection par la colere (vol Thrown, rien dessous) : position laterale la plus proche de x, dans
-- [-half, half], ou le cavalier remis en selle ne touche rien (pas de `step` studs, au plus `maxShift` de chaque cote).
-- nil si aucune n'est libre (l'appelant ecarte alors ce qui le toucherait) : la colere ne tue jamais (audit v100).
function AngerProfiles.safeLanding(x: number, hits, half: number, step: number?, maxShift: number?): number?
	if type(x) ~= "number" or x ~= x then
		return nil
	end
	if not hits or not hits(x) then
		return x
	end
	local s = (type(step) == "number" and step > 0) and step or 1
	local m = (type(maxShift) == "number" and maxShift > 0) and maxShift or 12
	local h = (type(half) == "number" and half > 0) and half or math.huge
	local k = s
	while k <= m + 1e-9 do
		for _, dir in ipairs({ -1, 1 }) do
			local nx = x + dir * k
			if math.abs(nx) <= h and not hits(nx) then
				return nx
			end
		end
		k += s
	end
	return nil
end

-- Proie la plus proche DEVANT le cavalier (avant = -Z), a moins de range (outil conserve : capacites « manger »).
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
