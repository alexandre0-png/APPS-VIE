-- ModuleScript : ReplicatedStorage/Shared/Battle   (LOT 12 partie A : moteur refait, D.1 à D.4 et D.6 de LOTS_9_PLUS.md)
-- Moteur de combat PUR (aucun service Roblox) de l'Arène des pets : équipes de 3 pets, tour par tour, résolution DÉTERMINISTE d'après une graine.
-- Le serveur est la seule autorité : le client n'envoie qu'une intention (attaque, spécial, changer de pet) et rejoue les événements reçus.
-- Types (9) : 3 triangles primaires (BEATS, x1,5 / x0,67) : Feu > Nature > Eau > Feu, Lumière > Ombre > Ciel > Lumière, Terre > Foudre > Glace > Terre ;
-- relations secondaires (BEATS2, x1,25 / x0,8), une sortante et une entrante par type. La clé `Nature` est conservée (affichée « Plante » : Battle.TYPE_LABEL).
-- Spécial : CHARGE u.charge 0..5 ; chaque attaque +1 (+1 de plus si le coup est x1,25 ou mieux) ; le spécial exige 5 et consomme 5.
-- Aucune dépendance Roblox ; pas de `+=` ni de `continue` (lanceur lupa).
local Battle = {}

Battle.TYPES = { "Feu", "Eau", "Nature", "Glace", "Foudre", "Terre", "Ciel", "Ombre", "Lumière" }
Battle.TYPE_EMOJI = { Feu = "🔥", Eau = "💧", Nature = "🌿", Glace = "❄️", Foudre = "⚡", Terre = "⛰️", Ciel = "🌪️", Ombre = "🌑", ["Lumière"] = "✨" }
Battle.TYPE_LABEL = { Feu = "Feu", Eau = "Eau", Nature = "Plante", Glace = "Glace", Foudre = "Foudre", Terre = "Terre", Ciel = "Ciel", Ombre = "Ombre", ["Lumière"] = "Lumière" }
-- Nom du spécial par type (D.3) : l'EFFET vient de la compétence de l'espèce (Battle.SKILLS), le NOM du type de l'attaquant.
Battle.SPECIAL_NAME = {
	Feu = "Souffle ardent", Eau = "Raz-de-marée", Nature = "Fouet de lianes", Glace = "Blizzard", Foudre = "Arc électrique",
	Terre = "Séisme", Ciel = "Tempête", Ombre = "Voile des ténèbres", ["Lumière"] = "Rayon sacré",
}
Battle.BEATS = { Feu = "Nature", Nature = "Eau", Eau = "Feu", ["Lumière"] = "Ombre", Ombre = "Ciel", Ciel = "Lumière", Terre = "Foudre", Foudre = "Glace", Glace = "Terre" }
Battle.BEATS2 = { Feu = "Glace", Glace = "Ciel", Ciel = "Terre", Terre = "Feu", Foudre = "Eau", Eau = "Ombre", Ombre = "Nature", Nature = "Lumière", ["Lumière"] = "Foudre" }
Battle.STRONG, Battle.WEAK = 1.5, 0.67
Battle.STRONG2, Battle.WEAK2 = 1.25, 0.8
Battle.MAX_TURNS = 40
Battle.CHARGE_MAX = 5 -- charge nécessaire au spécial
Battle.CHARGE_BONUS_MUL = 1.25 -- un coup de cette efficacité ou mieux donne +1 de charge en plus
-- Multiplicateur global de dégâts (les deux camps : ne change aucun rapport de force). Les STATS de D.4 étant imposées (6 à 7 coups pour mettre un pet à terre),
-- il ramène la durée moyenne d'un combat 3 contre 3 à 8-14 tours (cible du lot 12, mesurée par tests/lot12a.luau) ; à 1 : ~18 tours.
Battle.DAMAGE_MUL = 1.6

-- FUSION LOTS 11 + 12 : modules frères optionnels, lus par `require` seulement dans Roblox (en tests, `script` n'existe pas : le pcall les ignore et les tests
-- injectent `Battle.PetXp` / `Battle.SPECIES_*` ou fournissent un `script`/`require` simulé).
local okB, Bestiary = pcall(function()
	return require(script.Parent:WaitForChild("Bestiary", 10))
end)
if not okB or type(Bestiary) ~= "table" then
	Bestiary = nil
end
local okX, PetXp = pcall(function()
	return require(script.Parent:WaitForChild("PetXp", 10))
end)
if not okX or type(PetXp) ~= "table" then
	PetXp = nil
end
Battle.PetXp = PetXp -- source UNIQUE de l'XP et des niveaux (exposant 1,1) ; sans elle, tous les pets sont niveau 1

-- Type et spécial de chaque espèce (indice = Config.PETS) : source unique Bestiary.SPECIES_TYPE / SPECIES_SKILL (78 espèces, 9 types). Bestiary écrit « Plante » ;
-- le moteur garde la clé `Nature` (affichée « Plante » par Battle.TYPE_LABEL), d'où la conversion. Repli sans Bestiary : les 18 espèces historiques.
local LEGACY_TYPE = { "Ciel", "Ombre", "Lumière", "Eau", "Nature", "Feu", "Lumière", "Ombre", "Ciel", "Feu", "Nature", "Eau", "Ciel", "Ombre", "Lumière", "Nature", "Eau", "Feu" }
local LEGACY_SKILL = { "focus", "heal", "guard", "stun", "strike", "drain", "heal", "stun", "guard", "drain", "strike", "heal", "strike", "focus", "stun", "drain", "heal", "guard" }
Battle.SPECIES_TYPE, Battle.SPECIES_SKILL = {}, {}
for i, t in ipairs((Bestiary and Bestiary.SPECIES_TYPE) or LEGACY_TYPE) do
	Battle.SPECIES_TYPE[i] = (t == "Plante") and "Nature" or t
end
for i, k in ipairs((Bestiary and Bestiary.SPECIES_SKILL) or LEGACY_SKILL) do
	Battle.SPECIES_SKILL[i] = k
end
-- Spécial « signature » des trois nouveaux types (pour les espèces du lot 11 qui n'en choisissent pas un autre).
Battle.TYPE_SKILL = { Glace = "freeze", Foudre = "chain", Terre = "bulwark" }
Battle.SKILLS = {
	strike = { name = "Coup puissant", mul = 2.5 },
	drain = { name = "Morsure vampire", mul = 1.6, leech = 0.4 }, -- soigne 40 % des dégâts
	heal = { name = "Soin", heal = 0.35 }, -- 35 % des pv max, retire l'étourdissement
	guard = { name = "Garde", keep = 0.3, hits = 2 }, -- les 2 prochains coups reçus ne font que 30 %
	stun = { name = "Étourdissement", mul = 1.2 }, -- l'ennemi passe 1 tour
	focus = { name = "Concentration", mul = 1.4, boost = 1.4, turns = 3 }, -- puis attaque +40 % pendant 3 tours
	freeze = { name = "Gel", mul = 1.5, drain = 2 }, -- l'ennemi perd 2 de charge
	chain = { name = "Chaîne d'éclairs", mul = 1.6, splash = 0.35 }, -- 35 % des dégâts sur le pet suivant en réserve
	bulwark = { name = "Rempart", mul = 1.3, keep = 0.5, hits = 1 }, -- puis le prochain coup reçu ne fait que 50 %
}

-- Multiplicateur d'efficacité du type `atk` contre le type `def` : 1,5 / 0,67 (primaire), 1,25 / 0,8 (secondaire), sinon 1.
function Battle.typeMul(atk, def)
	if Battle.BEATS[atk] == def then
		return Battle.STRONG
	elseif Battle.BEATS[def] == atk then
		return Battle.WEAK
	elseif Battle.BEATS2[atk] == def then
		return Battle.STRONG2
	elseif Battle.BEATS2[def] == atk then
		return Battle.WEAK2
	end
	return 1
end

-- Nom affiché du spécial d'une unité : nom propre au type de l'attaquant (D.3), à défaut celui de la compétence.
function Battle.specialName(unitOrType, skill)
	local ty = type(unitOrType) == "table" and unitOrType.type or unitOrType
	local sk = skill or (type(unitOrType) == "table" and unitOrType.skill)
	return Battle.SPECIAL_NAME[ty] or (Battle.SKILLS[sk] and Battle.SKILLS[sk].name) or "Spécial"
end

-- Générateur déterministe de qualité (Park-Miller « MINSTD » révisé : multiplicateur 48271, modulo 2^31 - 1). Le produit reste < 2^47, donc EXACT en
-- double précision (un LCG 1103515245 dépasserait 2^53 et perdrait des bits). État = entier 1..2^31-2, retourne (valeur 0..1 exclu, nouvel état).
Battle.RNG_MUL, Battle.RNG_MOD = 48271, 2147483647
local function nextRnd(state)
	state = (state * 48271) % 2147483647
	return state / 2147483647, state
end
Battle.nextRnd = nextRnd

-- Graine -> état initial valide (1..2^31-2) puis 4 tirages d'échauffement (des graines voisines ne donnent pas des premiers tirages voisins).
function Battle.seedState(seed)
	local n = tonumber(seed) or 1
	if n ~= n or n == math.huge or n == -math.huge then
		n = 1
	end
	local s = (math.floor(n) % 2147483646) + 1
	for _ = 1, 4 do
		local _v
		_v, s = nextRnd(s)
	end
	return s
end

local SIZE_BONUS = { 0.95, 1, 1.05, 1.10, 1.15, 0.92 } -- indices de Config.SIZES (stables) : 6 = Minuscule (lot B), la plus petite
local MUT_BONUS = { 1, 1.03, 1.05, 1.08, 1.10, 1.12 }
Battle.SIZE_BONUS, Battle.MUT_BONUS = SIZE_BONUS, MUT_BONUS

-- LOT 9, REGLE DE DESIGN (2) : stats de base par rareté (1..10). Puissance = pv + 3 x attaque + 2 x vitesse (Battle.power), strictement croissante,
-- facteur >= 1,25 entre raretés consécutives (testé). Raretés 3 à 7 (Rare .. Ultra Rare) = valeurs EXACTES de l'ancienne formule pour les anciennes
-- raretés 2 à 6 (un pet migré garde ses stats) ; le Commun passe de 60/10/12 à 50/8/12 pour laisser la place au Peu commun (règle x1,25).
Battle.STATS = {
	{ hp = 50, atk = 8, spd = 12 },
	{ hp = 68, atk = 11, spd = 12 },
	{ hp = 87, atk = 14, spd = 14 },
	{ hp = 126, atk = 20, spd = 16 },
	{ hp = 183, atk = 27, spd = 18 },
	{ hp = 265, atk = 38, spd = 20 },
	{ hp = 385, atk = 54, spd = 22 },
	{ hp = 490, atk = 68, spd = 24 },
	{ hp = 620, atk = 86, spd = 26 },
	{ hp = 785, atk = 108, spd = 28 },
}
Battle.POWER_GROWTH_MIN = 1.25
function Battle.power(st)
	return st.hp + 3 * st.atk + 2 * st.spd
end
-- Profils de combat au sein d'une rareté (lot 12 : attribués par espèce). `k` = répartition pv / attaque / vitesse, `power` = puissance visée
-- relative à l'équilibré : l'écart entre le profil le plus faible et le plus fort d'une rareté est de 8 à 15 % (1,06 / 0,94 = +12,8 %), et le
-- plus fort d'une rareté reste sous le plus faible de la suivante (testé). Rien d'achetable ne modifie ces tables.
Battle.PROFILES = {
	balanced = { k = { hp = 1, atk = 1, spd = 1 }, power = 1 },
	tank = { k = { hp = 1.3, atk = 0.85, spd = 0.85 }, power = 1.05 },
	attacker = { k = { hp = 0.85, atk = 1.3, spd = 1 }, power = 1.06 },
	fast = { k = { hp = 0.85, atk = 0.95, spd = 1.35 }, power = 0.94 },
}
function Battle.profileStats(r, profile)
	local b = Battle.STATS[r]
	local pr = Battle.PROFILES[profile] or Battle.PROFILES.balanced
	local raw = { hp = b.hp * pr.k.hp, atk = b.atk * pr.k.atk, spd = b.spd * pr.k.spd }
	local f = pr.power * Battle.power(b) / Battle.power(raw)
	return { hp = raw.hp * f, atk = raw.atk * f, spd = raw.spd * f }
end

-- ---------------------------------------------------------------- Niveaux de pets (D.6)
-- L'XP (slot.x), les niveaux et les gains vivent dans PetXp (source unique) : Battle ne garde que le multiplicateur de stats, délégué à PetXp.statMul.
Battle.MAX_LEVEL = 20
Battle.LEVEL_STEP = 0.015
function Battle.levelMul(level)
	if Battle.PetXp then
		return Battle.PetXp.statMul(level)
	end
	return 1 + Battle.LEVEL_STEP * (math.min(math.max(level or 1, 1), Battle.MAX_LEVEL) - 1)
end
-- Unité de combat à partir de paramètres bruts (aussi utilisée par les tests). spec = { type, skill, tier, level, scale, size, mut, p }.
function Battle.rawUnit(spec)
	local t = math.min(math.max(spec.tier or 1, 1), #Battle.STATS)
	local st = Battle.STATS[t]
	local level = math.min(math.max(math.floor(spec.level or 1), 1), Battle.MAX_LEVEL)
	local bonus = (SIZE_BONUS[spec.size or 2] or 1) * (MUT_BONUS[spec.mut or 1] or 1) * (spec.scale or 1) * Battle.levelMul(level)
	local hp = math.floor(st.hp * bonus + 0.5)
	return {
		p = spec.p or 1, s = spec.size or 2, m = spec.mut or 1, tier = t, level = level,
		type = spec.type, skill = spec.skill,
		maxHp = hp, hp = hp, atk = math.floor(st.atk * bonus + 0.5), spd = st.spd,
		charge = 0, guard = 0, guardKeep = 1, stun = 0, focus = 0,
	}
end

-- Unité de combat d'un pet { p = espèce, s = taille, m = mutation, x = XP (optionnel) } ; `scale` : multiplicateur (adversaires de la tour) ;
-- `tierOverride` : rareté des stats (étage de la tour dont la rareté n'a pas encore d'espèce : apparence d'une rareté inférieure, stats de l'étage).
-- Niveau d'après `pet.x` (XP de l'emplacement) ; sans `x` : niveau 1 (adversaires, anciens profils).
function Battle.unit(Config, pet, scale, tierOverride)
	local def = Config.PETS[pet.p]
	return Battle.rawUnit({
		p = pet.p, size = pet.s, mut = pet.m, scale = scale, tier = tierOverride or def.tier,
		type = Battle.SPECIES_TYPE[pet.p], skill = Battle.SPECIES_SKILL[pet.p], level = Battle.PetXp and Battle.PetXp.level(pet.x) or 1,
	})
end

local function copyUnit(u)
	local c = {}
	for k, v in pairs(u) do
		c[k] = v
	end
	c.charge, c.guard, c.guardKeep, c.stun, c.focus = c.charge or 0, c.guard or 0, c.guardKeep or 1, c.stun or 0, c.focus or 0
	return c
end

-- Nouveau combat. teamA/teamB : listes d'unités (Battle.unit). Camp A = joueur (ou attaquant), camp B = adversaire (ou défenseur).
-- `seed` : graine injectable ; même graine + mêmes équipes + mêmes actions = même journal.
-- Retours Studio 4 : `opts.ai = { skill = 0..1 }` (facultatif) confie le camp B à l'IA tactique (Battle.smartAction) au lieu de l'IA historique
-- (Battle.aiAction). Sans `opts` : comportement d'avant, au bit près (duels et classé en direct : deux joueurs, aucune IA).
function Battle.new(seed, teamA, teamB, opts)
	local function side(team)
		local units = {}
		for i, u in ipairs(team) do
			units[i] = copyUnit(u)
		end
		return { units = units, active = 1 }
	end
	local st = { seed = seed, rnd = Battle.seedState(seed), turn = 0, sides = { side(teamA), side(teamB) }, over = false, winner = nil, log = {}, swapAt = { -9, -9 } }
	local ai = type(opts) == "table" and opts.ai or nil
	if type(ai) == "table" and type(ai.skill) == "number" and ai.skill == ai.skill then
		st.ai = { skill = math.max(0, math.min(1, ai.skill)) }
		if ai.adapt == true then
			Battle.adaptLead(st.sides[2], st.sides[1], st.ai.skill)
		end
	end
	return st
end

local function alive(u)
	return u.hp > 0
end

local function activeOf(st, i)
	local sd = st.sides[i]
	return sd.units[sd.active]
end

local function firstAlive(sd, from)
	for k = 0, #sd.units - 1 do
		local idx = ((from - 1 + k) % #sd.units) + 1
		if alive(sd.units[idx]) then
			return idx
		end
	end
	return nil
end

-- Actions : { kind = "attack" } | { kind = "skill" } (le spécial) | { kind = "swap", to = n }. Retourne nil si valide, sinon la raison du refus.
function Battle.validate(st, sideIdx, action)
	if type(action) ~= "table" then
		return "action invalide"
	end
	local sd = st.sides[sideIdx]
	local u = sd.units[sd.active]
	if action.kind == "attack" then
		return nil
	elseif action.kind == "skill" then
		if u.charge < Battle.CHARGE_MAX then
			return "spécial pas prêt (" .. u.charge .. "/" .. Battle.CHARGE_MAX .. ")"
		end
		return nil
	elseif action.kind == "swap" then
		local to = action.to
		if type(to) ~= "number" or to % 1 ~= 0 or not sd.units[to] then
			return "pet inconnu"
		elseif to == sd.active or not alive(sd.units[to]) then
			return "pet indisponible"
		end
		return nil
	end
	return "action inconnue"
end

-- Action de l'IA (déterministe, sans tirage) : spécial dès que la charge est pleine, sauf `heal` tant que les pv > 70 % et `guard` tant que l'ennemi
-- n'a pas 4+ de charge (il attend alors en attaquant) ; change de pet quand le type adverse est très favorable, que ce pet est blessé et qu'un meilleur existe.
function Battle.aiAction(st, sideIdx)
	local sd, foe = st.sides[sideIdx], activeOf(st, 3 - sideIdx)
	local u = sd.units[sd.active]
	if Battle.typeMul(foe.type, u.type) >= Battle.STRONG and u.hp < u.maxHp * 0.6 then
		for i, o in ipairs(sd.units) do
			if i ~= sd.active and alive(o) and Battle.typeMul(foe.type, o.type) <= 1 then
				return { kind = "swap", to = i }
			end
		end
	end
	if u.charge >= Battle.CHARGE_MAX then
		local sk = u.skill
		local wait = (sk == "heal" and u.hp > u.maxHp * 0.7) or (sk == "guard" and foe.charge < 4)
		if not wait then
			return { kind = "skill" }
		end
	end
	return { kind = "attack" }
end

---------------------------------------------------------------- IA tactique (retours Studio 4 : « les bots sont trop mauvais, trop programmés »)
-- Choisit entre attaque, spécial et changement de pet en NOTANT chaque option d'après les mêmes formules que le moteur (dégâts attendus sans le tirage, type,
-- concentration, garde, charge), puis ajoute un léger aléa BORNÉ et déterministe (graine du combat, tour, camp : jamais le tirage des dégâts `st.rnd`).
-- Garde-fous : l'IA ne lit ni l'action du joueur pour ce tour ni les tirages à venir ; aucun dégât n'est modifié (elle ne fait que choisir une action
-- valide) ; erreurs absurdes interdites (soin à PV pleins, garde inutile, spécial gaspillé sur un coup qui suffit, changements en boucle, changer pour un
-- pet aussi mal placé). `skill` 0..1 : bruit d'autant plus faible et lecture du jeu d'autant meilleure que `skill` est haut (difficulté croissante).
Battle.AI = {
	noise = 0.12, -- amplitude maximale du bruit (x (1 - skill)), en fraction des PV max adverses
	noiseMin = 0.005, -- bruit résiduel même au meilleur niveau (départage les égalités)
	koBonus = 0.55, -- un coup qui met à terre vaut plus que ses dégâts
	swapGain = 0.22, -- gain minimal d'un changement volontaire (en fraction de PV)
	swapCooldown = 2, -- tours entre deux changements volontaires
	slipMax = 0.25, -- part maximale de « distractions » (attaque simple au lieu du meilleur choix) au niveau 0
	adaptFrom = 0.5, -- niveau à partir duquel l'adversaire choisit son pet d'ouverture selon l'équipe du joueur
	horizon = 40, -- tours joués par une anticipation (au-delà : marge de PV)
	rollMin = 1, rollMax = 8, -- anticipations par option : 1 au niveau 0, 8 au niveau 1
	readWeight = 0.15, -- poids de la lecture du tour (Battle.aiOptions) à côté des anticipations
	rolloutFrom = 0.35, -- en dessous : lecture du tour seule, au-dessus : anticipations
	legacyBelow = 0.2, -- en dessous : IA historique, avec une part croissante (0 à 50 %) de choix de la lecture du tour (débuts de tour doux, mesurés)
}

-- Tirage d'IA dans [0, 1) : dépend de la graine, du tour, du camp et d'un sel ; ne consomme PAS st.rnd (les dégâts restent ceux du moteur).
function Battle.aiNoise(st, sideIdx, salt)
	local base = tonumber(st.seed) or 1
	if base ~= base or base == math.huge or base == -math.huge then
		base = 1
	end
	local s = Battle.seedState((math.floor(base) % 2147483646) + st.turn * 7919 + sideIdx * 104729 + (salt or 0) * 15485863)
	local v = nextRnd(s)
	return v
end

-- Dégâts attendus (sans tirage : facteur moyen 1) d'un coup de `a` sur `d` au multiplicateur `mul`, garde de `d` comprise.
function Battle.expectedDamage(a, d, mul)
	local atk = a.atk * ((a.focus or 0) > 0 and Battle.SKILLS.focus.boost or 1)
	local dmg = math.max(1, atk * (mul or 1) * Battle.typeMul(a.type, d.type) * Battle.DAMAGE_MUL)
	if (d.guard or 0) > 0 then
		dmg = math.max(1, dmg * (d.guardKeep or 1))
	end
	return dmg
end

-- Adaptation à l'équipe du joueur (IA tactique, `skill` >= AI.adaptFrom) : l'adversaire ouvre avec le pet qui affronte le mieux le PREMIER pet du joueur
-- (même règle de face-à-face que l'IA ; l'équipe adverse est montrée dès l'intro, rien n'est caché). Aucune unité n'est modifiée, seul l'ordre change.
function Battle.adaptLead(foeSide, mySide, skill)
	if (tonumber(skill) or 0) < Battle.AI.adaptFrom or type(foeSide) ~= "table" or type(mySide) ~= "table" then
		return false
	end
	local lead = mySide.units[mySide.active or 1]
	if not lead then
		return false
	end
	-- règle douce (mesurée : le contre-choix systématique rendait les miroirs injouables) : l'adversaire ne garde pas un pet d'ouverture nettement
	-- désavantagé ; il prend le PREMIER pet de son équipe qui n'est pas désavantagé (pas forcément le meilleur contre), sinon il ne change rien
	local function edge(o)
		local out = Battle.expectedDamage(o, lead, 1) / math.max(1, lead.maxHp)
		local inc = Battle.expectedDamage(lead, o, 1) / math.max(1, o.maxHp)
		return out - inc
	end
	local cur = foeSide.units[foeSide.active or 1]
	if cur and cur.hp > 0 and edge(cur) >= -0.02 then
		return false
	end
	for i, o in ipairs(foeSide.units) do
		if o.hp > 0 and edge(o) >= -0.02 then
			foeSide.active = i
			return true
		end
	end
	return false
end

-- Difficulté de l'IA d'un étage de la tour : 0 au premier étage (IA historique), 0,9 au dernier, +0,08 aux boss (plafond 0,95).
function Battle.towerAI(floor)
	local f = math.max(1, math.min(45, math.floor(tonumber(floor) or 1)))
	-- difficulté croissante et mesurée (tests/ia_combat.luau) : étages bas proches de l'IA historique,
	-- l'adaptation à l'équipe du joueur n'arrive qu'à partir de skill >= AI.adaptFrom (vers l'étage 25), boss un cran au-dessus
	local s = 0.9 * (f - 1) / 44
	if f % 5 == 0 then
		s = s + 0.08
	end
	return { skill = math.min(0.95, s), adapt = true }
end

-- Réglages d'IA par mode (serveur) : PvP enregistré = équipe d'un autre joueur, jouée avec soin mais dans SON ordre ; PNJ = intermédiaire.
Battle.AI_PVP = { skill = 0.8, adapt = false }
Battle.AI_NPC = { skill = 0.6, adapt = true }

-- Bilan d'un face-à-face (fraction des PV de l'adversaire retirée par tour moins fraction de ses propres PV perdue par tour) : > 0 = favorable.
local function matchup(u, foe)
	local out = Battle.expectedDamage(u, foe, 1) / math.max(1, foe.hp)
	local inc = Battle.expectedDamage(foe, u, 1) / math.max(1, u.hp)
	return out - inc, inc
end

-- Liste notée des options { { action, score, why } } (meilleure en tête), utile aux tests et au réglage. `skill` 0..1.
function Battle.aiOptions(st, sideIdx, skill)
	local sk = math.max(0, math.min(1, tonumber(skill) or 0.5))
	local sd, foeSd = st.sides[sideIdx], st.sides[3 - sideIdx]
	local u, f = sd.units[sd.active], foeSd.units[foeSd.active]
	local C = Battle.AI
	local opts = {}
	local function add(action, score, why)
		opts[#opts + 1] = { action = action, score = score, why = why }
	end
	local foeHp = math.max(1, f.hp)
	local function dmgValue(mul)
		local e = Battle.expectedDamage(u, f, mul)
		local v = math.min(e, foeHp) / math.max(1, f.maxHp)
		local kills = e * 0.9 >= foeHp -- même au tirage le plus bas (0,9), le coup met à terre
		if kills then
			v = v + C.koBonus
		end
		return v, kills, e
	end
	-- attaque simple : dégâts + charge gagnée (le spécial approche)
	local aVal, aKills = dmgValue(1)
	local gain = 1 + (Battle.typeMul(u.type, f.type) >= Battle.CHARGE_BONUS_MUL and 1 or 0)
	local chargeVal = (u.charge < Battle.CHARGE_MAX) and 0.04 * math.min(gain, Battle.CHARGE_MAX - u.charge) or 0
	add({ kind = "attack" }, aVal + chargeVal, aKills and "ko" or "attack")
	-- menace adverse : un spécial prêt (ou presque) chez l'adversaire rend la garde et le soin plus utiles (adaptation à l'équipe du joueur)
	local foeThreat = (f.charge >= Battle.CHARGE_MAX - 1) and 1.5 or 1
	local incoming = Battle.expectedDamage(f, u, 1) * foeThreat
	if u.charge >= Battle.CHARGE_MAX and (u.stun or 0) == 0 then
		local key = u.skill
		local S = Battle.SKILLS[key]
		local v, why = nil, key
		if key == "heal" then
			local missing = u.maxHp - u.hp
			local heal = math.min(missing, u.maxHp * S.heal)
			v = (missing < u.maxHp * 0.2) and -1 or (heal / u.maxHp) * 1.25 + (incoming >= u.hp and 0.4 or 0) -- jamais de soin à PV (presque) pleins
		elseif key == "guard" then
			local saved = math.min(u.hp, incoming * S.hits) * (1 - S.keep)
			v = (f.hp <= 0 or (f.stun or 0) > 0) and -1 or (saved / u.maxHp) * 1.1 -- inutile si l'adversaire ne peut pas frapper
		else
			local dv, kills, e = dmgValue(S.mul or 1)
			v = dv
			if aKills then
				v = v - 0.25 -- le coup simple suffit : on garde la charge
			end
			if key == "drain" then
				v = v + math.min(u.maxHp - u.hp, e * S.leech) / u.maxHp
			elseif key == "stun" then
				v = v + ((not kills) and 0.3 * math.min(1, incoming / math.max(1, u.hp)) + 0.12 or 0)
			elseif key == "focus" then
				v = v + ((not kills) and 0.18 or 0)
			elseif key == "freeze" then
				v = v + ((not kills) and 0.07 * math.min(f.charge, S.drain) or 0)
			elseif key == "chain" then
				local nxt = firstAlive(foeSd, foeSd.active + 1)
				if nxt and nxt ~= foeSd.active then
					local rs = foeSd.units[nxt]
					v = v + math.min(rs.hp, e * S.splash) / math.max(1, rs.maxHp)
				end
			elseif key == "bulwark" then
				v = v + (incoming * (1 - S.keep)) / math.max(1, u.maxHp) * 0.8
			end
		end
		add({ kind = "skill" }, v, why)
	end
	-- changement volontaire : seulement si le face-à-face actuel est nettement perdant, qu'un pet en réserve fait nettement mieux, que l'on ne vient
	-- pas de changer, et que le coup actuel ne met pas l'adversaire à terre (on ne quitte pas un K.O. assuré)
	local lastSwap = type(st.swapAt) == "table" and st.swapAt[sideIdx] or -9
	if not aKills and st.turn - lastSwap > C.swapCooldown and sk >= 0.15 then
		local cur, curInc = matchup(u, f)
		for i, o in ipairs(sd.units) do
			if i ~= sd.active and alive(o) then
				local m, oInc = matchup(o, f)
				-- coût : l'adversaire frappe gratuitement le pet qui entre ; plus le pet actif est en danger, plus le changement vaut
				local danger = (curInc >= 0.5) and 0.25 or 0
				local g = (m - cur) - oInc * 0.6 + danger
				if Battle.typeMul(f.type, o.type) < Battle.typeMul(f.type, u.type) and g > C.swapGain then
					add({ kind = "swap", to = i }, aVal + g, "swap")
				end
			end
		end
	end
	-- bruit borné (difficulté) et « distraction » rare aux bas niveaux : jamais un choix invalide ni absurde (options déjà filtrées)
	local amp = C.noiseMin + C.noise * (1 - sk)
	for k, o in ipairs(opts) do
		o.score = o.score + (Battle.aiNoise(st, sideIdx, k) - 0.5) * 2 * amp
	end
	table.sort(opts, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.why < b.why
	end)
	return opts
end

-- Copie de travail d'un combat pour une simulation d'anticipation : unités copiées, journal vide, IA tactique coupée (aucune récursion) et SURTOUT
-- un tirage de dégâts NEUF (graine `rseed`) : l'IA ne connaît jamais les vrais tirages à venir du combat (aucune triche).
local function totalFracOf(sd)
	local hp, mx = 0, 0
	for _, u in ipairs(sd.units) do
		hp, mx = hp + math.max(0, u.hp), mx + u.maxHp
	end
	return mx > 0 and hp / mx or 0
end

local function scratch(st, rseed)
	local c = { seed = st.seed, rnd = Battle.seedState(rseed), turn = st.turn, over = st.over, winner = st.winner, log = {}, sides = {}, swapAt = { -9, -9 } }
	for i = 1, 2 do
		local sd = st.sides[i]
		local units = {}
		for k, u in ipairs(sd.units) do
			units[k] = copyUnit(u)
		end
		c.sides[i] = { units = units, active = sd.active }
	end
	return c
end

-- Valeur d'une action de départ pour le camp `sideIdx` : le combat est joué jusqu'à `horizon` tours (IA historique des deux camps ensuite : modèle
-- simple et prudent du joueur), sur une copie aux tirages neufs. 1 = victoire nette ; 0 = défaite nette ; entre les deux : marge de PV restants.
function Battle.rollout(st, sideIdx, action, rseed, horizon)
	local c = scratch(st, rseed)
	local first = true
	local limit = c.turn + (horizon or 10)
	while not c.over and c.turn < limit do
		if first then
			first = false
			if sideIdx == 2 then
				Battle.turn(c, Battle.aiAction(c, 1), action)
			else
				Battle.turn(c, action, Battle.aiAction(c, 2))
			end
		else
			Battle.turn(c, Battle.aiAction(c, 1))
		end
	end
	local mine, theirs = totalFracOf(c.sides[sideIdx]), totalFracOf(c.sides[3 - sideIdx])
	if c.over then
		return (c.winner == sideIdx and 0.75 or 0) + 0.25 * mine
	end
	return 0.375 + 0.375 * (mine - theirs)
end

-- Action de l'IA tactique pour le camp `sideIdx` (skill pris dans st.ai, sinon 0,5). Toujours une action valide.
-- Chaque option raisonnable (attaque, spécial, changements utiles) est évaluée par 1 à 4 anticipations jouées sur des copies aux tirages neufs
-- (plus `skill` est haut, plus il y en a), plus la note de Battle.aiOptions (lecture du tour) et un léger bruit borné.
function Battle.smartAction(st, sideIdx, skill)
	local sk = tonumber(skill) or (type(st.ai) == "table" and st.ai.skill) or 0.5
	sk = math.max(0, math.min(1, sk))
	local sd = st.sides[sideIdx]
	local u = sd.units[sd.active]
	if not u or u.hp <= 0 then
		return { kind = "attack" }
	end
	if sk < Battle.AI.legacyBelow then -- tout premier niveau : IA historique, pimentée par moments de la lecture du tour (moins prévisible, à peine plus forte)
		if Battle.aiNoise(st, sideIdx, 98) >= 0.5 * sk / Battle.AI.legacyBelow then
			return Battle.aiAction(st, sideIdx)
		end
	end
	-- distraction (niveaux bas seulement) : attaque simple, le choix le plus « humain » d'un débutant
	if Battle.aiNoise(st, sideIdx, 99) < Battle.AI.slipMax * (1 - sk) then
		return { kind = "attack" }
	end
	local opts = Battle.aiOptions(st, sideIdx, sk)
	if sk < Battle.AI.rolloutFrom then -- bas niveau : meilleure option notée (bruit compris), sans anticipation
		for _, o in ipairs(opts) do
			if o.score > -0.5 and not Battle.validate(st, sideIdx, o.action) then
				return o.action
			end
		end
		return { kind = "attack" }
	end
	local n = Battle.AI.rollMin + math.floor(sk * (Battle.AI.rollMax - Battle.AI.rollMin) + 0.5) -- anticipations par option (plus nombreuses quand la difficulté monte)
	local best, bestV = nil, -math.huge
	for k, o in ipairs(opts) do
		if o.score > -0.5 and not Battle.validate(st, sideIdx, o.action) then
			local sum = 0
			for r = 1, n do
				sum = sum + Battle.rollout(st, sideIdx, o.action, math.floor(Battle.aiNoise(st, sideIdx, 200 + r) * 2147483000) + 1, Battle.AI.horizon)
			end
			local v = sum / n + Battle.AI.readWeight * o.score + (Battle.aiNoise(st, sideIdx, 300 + k) - 0.5) * 2 * (Battle.AI.noiseMin + Battle.AI.noise * (1 - sk)) * 0.5
			if v > bestV then
				best, bestV = o.action, v
			end
		end
	end
	return best or { kind = "attack" }
end

local function emit(st, ev)
	st.log[#st.log + 1] = ev
	return ev
end

-- Inflige des dégâts de `side` (attaquant) à l'unité active adverse ; retourne (dégâts, multiplicateur de type).
local function strike(st, atkSide, mul)
	local a, d = activeOf(st, atkSide), activeOf(st, 3 - atkSide)
	local r
	r, st.rnd = nextRnd(st.rnd)
	local tm = Battle.typeMul(a.type, d.type)
	local atk = a.atk * (a.focus > 0 and Battle.SKILLS.focus.boost or 1)
	local dmg = math.max(1, math.floor(atk * mul * tm * Battle.DAMAGE_MUL * (0.9 + 0.2 * r) + 0.5))
	if d.guard > 0 then
		dmg = math.max(1, math.floor(dmg * d.guardKeep))
		d.guard = d.guard - 1
		if d.guard == 0 then
			d.guardKeep = 1
		end
	end
	d.hp = math.max(0, d.hp - dmg)
	return dmg, tm
end

local function perform(st, sideIdx, action)
	local sd = st.sides[sideIdx]
	local u = sd.units[sd.active]
	if not alive(u) then
		return
	end
	if u.stun > 0 then -- un pet étourdi passe son tour et ne charge pas
		u.stun = u.stun - 1
		emit(st, { t = "stunned", side = sideIdx, p = u.p })
		return
	end
	if action.kind == "swap" then
		sd.active = action.to -- la charge reste attachée au pet
		if type(st.swapAt) == "table" then
			st.swapAt[sideIdx] = st.turn -- IA tactique : jamais deux changements volontaires de suite (pas de valse des pets)
		end
		emit(st, { t = "swap", side = sideIdx, to = action.to, p = sd.units[action.to].p })
		return
	end
	local foe = activeOf(st, 3 - sideIdx)
	if action.kind == "skill" and u.charge >= Battle.CHARGE_MAX then
		local sk = Battle.SKILLS[u.skill]
		u.charge = u.charge - Battle.CHARGE_MAX
		if u.skill == "heal" then
			local h = math.min(u.maxHp - u.hp, math.floor(u.maxHp * sk.heal + 0.5))
			u.hp = u.hp + h
			u.stun = 0
			emit(st, { t = "heal", side = sideIdx, amount = h, skill = u.skill, special = true, name = Battle.specialName(u), p = u.p })
		elseif u.skill == "guard" then
			u.guard, u.guardKeep = sk.hits, sk.keep
			emit(st, { t = "guard", side = sideIdx, skill = u.skill, special = true, name = Battle.specialName(u), p = u.p })
		else
			local dmg, tm = strike(st, sideIdx, sk.mul)
			emit(st, { t = "hit", side = sideIdx, dmg = dmg, mul = tm, skill = u.skill, special = true, name = Battle.specialName(u), hp = foe.hp, p = u.p, target = foe.p })
			if u.skill == "drain" then
				local h = math.min(u.maxHp - u.hp, math.floor(dmg * sk.leech))
				u.hp = u.hp + h
			elseif u.skill == "stun" and foe.hp > 0 then
				foe.stun = 1
			elseif u.skill == "focus" then
				u.focus = sk.turns + 1 -- décrémenté en fin de ce tour : 3 tours complets ensuite
				emit(st, { t = "buff", side = sideIdx, skill = u.skill, p = u.p })
			elseif u.skill == "freeze" and foe.hp > 0 then
				local lost = math.min(foe.charge, sk.drain)
				foe.charge = foe.charge - lost
				emit(st, { t = "discharge", side = sideIdx, amount = lost, target = foe.p, charge = foe.charge })
			elseif u.skill == "chain" then
				local fs = st.sides[3 - sideIdx]
				local nxt = firstAlive(fs, fs.active + 1)
				if nxt and nxt ~= fs.active then
					local rs = fs.units[nxt]
					local sp = math.max(1, math.floor(dmg * sk.splash))
					rs.hp = math.max(0, rs.hp - sp)
					emit(st, { t = "splash", side = sideIdx, dmg = sp, to = nxt, hp = rs.hp, p = u.p, target = rs.p })
				end
			elseif u.skill == "bulwark" then
				u.guard, u.guardKeep = sk.hits, sk.keep
				emit(st, { t = "guard", side = sideIdx, skill = u.skill, p = u.p })
			end
		end
	else
		local dmg, tm = strike(st, sideIdx, 1)
		u.charge = math.min(Battle.CHARGE_MAX, u.charge + 1 + (tm >= Battle.CHARGE_BONUS_MUL and 1 or 0))
		emit(st, { t = "hit", side = sideIdx, dmg = dmg, mul = tm, hp = foe.hp, p = u.p, target = foe.p, charge = u.charge })
	end
end

local function settle(st)
	for i = 1, 2 do
		local sd = st.sides[i]
		if not alive(sd.units[sd.active]) then
			local nxt = firstAlive(sd, sd.active)
			if nxt then
				sd.active = nxt
				emit(st, { t = "swap", side = i, to = nxt, forced = true, p = sd.units[nxt].p })
			else
				emit(st, { t = "ko", side = i })
			end
		end
	end
	local aOut, bOut = firstAlive(st.sides[1], 1) == nil, firstAlive(st.sides[2], 1) == nil
	if aOut or bOut then
		st.over, st.winner = true, aOut and 2 or 1
		if aOut and bOut then
			st.winner = 2 -- égalité : le défenseur l'emporte
		end
	end
end

local function totalFrac(sd)
	local hp, mx = 0, 0
	for _, u in ipairs(sd.units) do
		hp, mx = hp + u.hp, mx + u.maxHp
	end
	return hp / mx
end

-- Joue UN tour : actionA = intention du camp A (validée ici ; invalide -> attaque), le camp B joue l'IA (ou actionB). Retourne les événements du tour.
function Battle.turn(st, actionA, actionB)
	if st.over then
		return {}
	end
	local from = #st.log + 1
	st.turn = st.turn + 1
	if Battle.validate(st, 1, actionA) then
		actionA = { kind = "attack" }
	end
	actionB = actionB or (st.ai and Battle.smartAction(st, 2) or Battle.aiAction(st, 2))
	if Battle.validate(st, 2, actionB) then
		actionB = { kind = "attack" }
	end
	emit(st, { t = "turn", n = st.turn })
	-- les changements de pet passent en premier, puis la vitesse décide (égalité : tirage)
	local order = { 1, 2 }
	local acts = { actionA, actionB }
	local function prio(i)
		return acts[i].kind == "swap" and 1 or 0
	end
	local ua, ub = activeOf(st, 1), activeOf(st, 2)
	local tie
	tie, st.rnd = nextRnd(st.rnd)
	if prio(2) > prio(1) or (prio(2) == prio(1) and (ub.spd > ua.spd or (ub.spd == ua.spd and tie < 0.5))) then
		order = { 2, 1 }
	end
	for _, i in ipairs(order) do
		if not st.over and alive(activeOf(st, i)) then
			perform(st, i, acts[i])
			settle(st)
		end
	end
	settle(st) -- même si personne n'a pu agir (deux camps déjà à terre)
	for i = 1, 2 do -- effets qui s'estompent
		for _, u in ipairs(st.sides[i].units) do
			if u.focus > 0 then
				u.focus = u.focus - 1
			end
		end
	end
	if not st.over and st.turn >= Battle.MAX_TURNS then
		local fa, fb = totalFrac(st.sides[1]), totalFrac(st.sides[2])
		st.over, st.winner = true, fa > fb and 1 or 2 -- limite de tours : le plus de PV restants gagne, égalité au défenseur
		emit(st, { t = "timeout" })
	end
	local out = {}
	for i = from, #st.log do
		out[#out + 1] = st.log[i]
	end
	return out
end

-- Équipe adverse de l'étage `floor` de la tour (déterministe) : 3 espèces de la rareté de l'étage, taille normale, niveau Config.towerScale.
function Battle.towerTeam(Config, floor)
	local tier = Config.towerTier(floor)
	local look = Config.liveEggTier(tier) -- lot 9 : rareté sans espèce publiée : espèces de la rareté inférieure, stats de l'étage
	local ids = {}
	for i, d in ipairs(Config.PETS) do
		if d.tier == look then
			ids[#ids + 1] = i
		end
	end
	local scale = Config.towerScale(floor)
	local team = {}
	for k = 1, Config.TOWER.teamSize do
		team[k] = Battle.unit(Config, { p = ids[(floor + k) % #ids + 1], s = 2, m = 1 }, scale, tier)
	end
	return team
end

-- Combat complet automatique (IA des deux côtés) : sert à l'équilibrage et aux tests. Retourne l'état final.
function Battle.run(seed, teamA, teamB)
	local st = Battle.new(seed, teamA, teamB)
	while not st.over do
		Battle.turn(st, Battle.aiAction(st, 1))
	end
	return st
end

-- Texte court d'un événement pour le journal : « 🐰 Lapin : Coup puissant ! 12 dégâts (super efficace) ». `side` 1 = toi.
function Battle.describe(Config, ev)
	local def = ev.p and Config.PETS[ev.p]
	local who = def and (def.emoji .. " " .. def.name) or ""
	local pre = ev.side == 1 and "" or "Adversaire · "
	if ev.t == "turn" then
		return "— Tour " .. ev.n .. " —"
	elseif ev.t == "hit" then
		local eff = ev.mul > 1 and " (super efficace !)" or (ev.mul < 1 and " (peu efficace)" or "")
		local sk = ev.skill and ((ev.name or Battle.SKILLS[ev.skill].name) .. " ! ") or ""
		return pre .. who .. " : " .. sk .. ev.dmg .. " dégâts" .. eff
	elseif ev.t == "heal" then
		return pre .. who .. " se soigne de " .. ev.amount
	elseif ev.t == "guard" then
		return pre .. who .. " se met en garde"
	elseif ev.t == "buff" then
		return pre .. who .. " se concentre (attaque +40 %)"
	elseif ev.t == "stunned" then
		return pre .. who .. " est étourdi et passe son tour"
	elseif ev.t == "discharge" then
		return pre .. who .. " : l'adversaire perd " .. ev.amount .. " de charge"
	elseif ev.t == "splash" then
		return pre .. who .. " : l'éclair touche le pet en réserve (" .. ev.dmg .. " dégâts)"
	elseif ev.t == "swap" then
		return pre .. (ev.forced and "envoie " or "change pour ") .. who
	elseif ev.t == "ko" then
		return (ev.side == 1 and "Ton équipe est" or "L'équipe adverse est") .. " à terre"
	elseif ev.t == "timeout" then
		return "Limite de " .. Battle.MAX_TURNS .. " tours : les PV restants décident"
	end
	return ""
end

-- Vue minimale d'un camp pour l'interface (aucune donnée de graine). `cd` = charge restante avant le spécial (0 = prêt) : l'ancien écran qui lit `cd` reste valable.
function Battle.view(st)
	local out = { turn = st.turn, over = st.over, winner = st.winner, sides = {} }
	for i = 1, 2 do
		local sd = st.sides[i]
		local units = {}
		for k, u in ipairs(sd.units) do
			units[k] = {
				p = u.p, s = u.s, m = u.m, type = u.type, hp = u.hp, maxHp = u.maxHp, skill = u.skill, level = u.level,
				charge = u.charge, chargeMax = Battle.CHARGE_MAX, cd = math.max(0, Battle.CHARGE_MAX - u.charge),
				guard = u.guard > 0, stun = u.stun, focus = u.focus,
			}
		end
		out.sides[i] = { units = units, active = sd.active }
	end
	return out
end

return Battle
