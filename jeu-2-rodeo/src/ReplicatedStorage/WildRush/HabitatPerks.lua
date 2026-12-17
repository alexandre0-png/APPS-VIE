-- HabitatPerks : avantages des 9 NIVEAUX d'un habitat (logique PURE, aucun service Roblox, aucun effet en course ici).
-- Structure reprise du jeu de reference (regles seulement, textes ecrits avec nos mots) : niveaux fixes pour toutes les
-- especes (4 billets, 7 pieces d'action, 8 rares x2, 9 variante rare) et niveaux a theme commun (1 frequence, 2 temps
-- avant colere, 3 pouvoir, 5 pouvoir ameliore, 6 avantage de FAMILLE d'especes : IMPL-HABITATS-NIVEAUX).
-- Chaque effet affiche est branche en course (PerkRuntime + WildRushServer) ; un effet sans support en course n'est
-- jamais affiche (WaterSpeedBonus, LowerPerches, SmashElephants retires : voir les commentaires des niveaux concernes).
-- Ce module ne fait que DECRIRE ces avantages (texte francais + table d'effets typee) : le serveur (course) et l'interface
-- s'y branchent plus tard. Aucune valeur n'est lue du client ; toutes sont bornees (voir HabitatPerks.LIMITS).
--
-- API :
--   HabitatPerks.levels(speciesId)          -> liste de 9 { Level, Slot, Text, Effects } (effets du niveau seul) ; nil si inconnue
--   HabitatPerks.effectsAt(speciesId, lvl)  -> effets CUMULES des niveaux 1..lvl (valeurs neutres par defaut) ; nil si inconnue
--   HabitatPerks.describe(speciesId, lvl)   -> { Level, Slot, Text, Effects, Cumulative, Fixed } du niveau lvl ; nil si invalide
--   HabitatPerks.nameForms(speciesId)       -> { Singular, Plural, Feminine, Un, De } (accords utilises dans les textes)
-- Les tables retournees par levels() sont mises en cache : NE PAS LES MODIFIER (copier au besoin).
local ZooData, Catalog, Dex, Variants
if script and script.Parent then
	ZooData = require(script.Parent:WaitForChild("ZooData"))
	Catalog = require(script.Parent:WaitForChild("Catalog"))
	Dex = require(script.Parent:WaitForChild("Dex"))
	Variants = require(script.Parent:WaitForChild("Variants"))
else
	ZooData = require("./ZooData")
	Catalog = require("./Catalog")
	Dex = require("./Dex")
	Variants = require("./Variants")
end

local Perks = {}

Perks.MAX_LEVEL = 9 -- doit rester egal a Habitats.MAX_LEVEL (verifie par test)
Perks.FixedLevels = { [4] = true, [8] = true, [9] = true } -- niveaux identiques pour toutes les especes

-- Slots generiques (categorie fonctionnelle du niveau ; une exception d'espece peut donner un Slot plus precis).
Perks.Slots = { "Spawn", "Anger", "Power", "Tickets", "PowerUp", "Bonus", "Coins", "RareMult", "RareVariant" }

-- BORNES ANTI-ABUS : aucun effet cumule ne depasse ces valeurs (effectsAt les applique en dernier recours).
Perks.LIMITS = {
	SpawnMult = 3, -- frequence dans la cavalcade (x1 a x3)
	AngerBonusSeconds = 6, -- secondes de chevauchee en plus, cumul
	TicketMult = 1.5, -- revenus de zoo de l'espece (+50 % au maximum)
	RareMult = 2, -- poids des variantes rares
	CrateMult = 5, -- valeur des caisses en chevauchant l'espece
	CoinBonusValue = 10, -- pieces bonus par action
	AngerOnEatSeconds = 6, -- secondes de colere retirees par animal mange (Lion), cumul des niveaux 2 et 6
	CoinBonusPerRide = 100, -- pieces bonus par chevauchee (remplacement du niveau 9 des especes sans variante rare)
	LassoRangeMult = 1.5,
	JumpDistanceMult = 1.5,
	ChargeDurationMult = 2,
	WaterSpeedBonus = 0.5, -- retire des textes (aucune eau en course) : toujours 0, borne gardee pour la compatibilite
	PowerDuration = 8, -- secondes
	ExtraRareVariants = 1,
}
-- Plafond de la valeur du pouvoir selon la capacite (Catalog.CapacityId).
Perks.POWER_CAPS = {
	CoinBonus = 0.30,
	LateralSpeed = 0.40,
	HighJump = 2.2,
	BreakWood = 0.95,
	BreakObstacle = 0.95,
	ChargeBreak = 0.95,
	StartBoost = 0.60,
	LeapSprint = 0.60,
	WaterCrossing = 1,
}

-- NOMS ET ACCORDS --------------------------------------------------------------------------------------------------

local MAX = Perks.MAX_LEVEL

-- Majuscules accentuees courantes (UTF-8) -> minuscule, pour mettre la premiere lettre en minuscule.
local LOWER = {
	["É"] = "é",
	["È"] = "è",
	["Ê"] = "ê",
	["Î"] = "î",
	["Ô"] = "ô",
	["Â"] = "â",
	["Ç"] = "ç",
	["Œ"] = "œ",
}

local function lowerFirst(s)
	local first = string.match(s, "^[%z\1-\127\194-\244][\128-\191]*") or ""
	if LOWER[first] then
		return LOWER[first] .. string.sub(s, #first + 1)
	end
	if #first == 1 then
		return string.lower(first) .. string.sub(s, 2)
	end
	return s
end

-- Especes feminines (article « une », « elle »). Toutes les autres sont masculines.
local FEMININE = {}
for _, id in ipairs({
	"Ostrich",
	"Giraffe",
	"Hyena",
	"Bat",
	"SnowPanther",
	"Marmot",
	"Goat",
	"Unicorn",
	"Hydra",
	"Ant",
	"Grasshopper",
	"Spider",
	"Dragonfly",
	"Deer",
	"Tortoise",
	"SeaTurtle",
	"MantaRay",
	"Orca",
	"BlueWhale",
	"Eel",
	"Trout",
	"Crane",
}) do
	FEMININE[id] = true
end

-- Pluriels irreguliers ou composes (le reste suit la regle simple de pluralWord).
local PLURAL_OVERRIDE = {
	DropBear = "drop bears",
	TRex = "tyrannosaures Rex",
	MantaRay = "raies manta",
	Centipede = "mille-pattes",
	Hammerhead = "requins-marteaux",
	ClownFish = "poissons-clowns",
}

-- « h » aspire : pas d'elision (« de harfangs »).
local H_ASPIRE = { SnowOwl = true }

local function pluralWord(w)
	local last = string.sub(w, -1)
	if last == "s" or last == "x" or last == "z" then
		return w
	elseif string.sub(w, -2) == "al" then
		return string.sub(w, 1, -3) .. "aux"
	elseif string.sub(w, -3) == "eau" then
		return w .. "x"
	end
	return w .. "s"
end

local STOP_WORDS = { des = true, du = true, de = true, ["d'"] = true, ["d’"] = true, la = true, le = true }

-- Pluriel d'un nom (premier mot, plus ses adjectifs, jusqu'a un « de/des/du » ; mot compose a trait d'union : tete seule).
local function plural(name)
	local out, stop = {}, false
	for word in string.gmatch(name, "%S+") do
		if stop or STOP_WORDS[string.lower(word)] then
			stop = true
			table.insert(out, word)
		elseif string.find(word, "-", 1, true) then
			local head, rest = string.match(word, "^([^%-]+)(%-.*)$")
			table.insert(out, pluralWord(head) .. rest)
			stop = true
		else
			table.insert(out, pluralWord(word))
		end
	end
	return table.concat(out, " ")
end

local VOWELS = { a = true, e = true, i = true, o = true, u = true }
local ACCENT_VOWELS = {
	["é"] = true,
	["è"] = true,
	["ê"] = true,
	["ë"] = true,
	["â"] = true,
	["à"] = true,
	["î"] = true,
	["ï"] = true,
	["ô"] = true,
	["ù"] = true,
	["û"] = true,
	["œ"] = true,
}

-- Vrai si le mot commence par une voyelle ou un « h » muet (elision : d'éléphants, d'hyènes).
local function elides(word, id)
	local first = string.match(word, "^[%z\1-\127\194-\244][\128-\191]*") or ""
	if #first == 1 then
		if VOWELS[first] then
			return true
		end
		return first == "h" and not H_ASPIRE[id]
	end
	return ACCENT_VOWELS[first] == true
end

local nameCache = {}

function Perks.nameForms(speciesId)
	local cached = nameCache[speciesId]
	if cached then
		return cached
	end
	local sp = ZooData.SpeciesById[speciesId]
	if not sp then
		return nil
	end
	local dex = Dex.speciesById(speciesId)
	local display = (dex and dex.Name) or sp.Name
	local singular = lowerFirst(display)
	local plur = PLURAL_OVERRIDE[speciesId] or plural(singular)
	local fem = FEMININE[speciesId] == true
	local forms = {
		Singular = singular,
		Plural = plur,
		Feminine = fem,
		Un = (fem and "une " or "un ") .. singular, -- « un buffle », « une autruche »
		De = (elides(plur, speciesId) and "d’" or "de ") .. plur, -- « de buffles », « d'éléphants »
		Il = fem and "elle" or "il",
		Nouveau = (fem and "une nouvelle " or (elides(singular, speciesId) and "un nouvel " or "un nouveau "))
			.. singular,
	}
	nameCache[speciesId] = forms
	return forms
end

-- FORMATAGE ---------------------------------------------------------------------------------------------------------

local function num(v) -- 1.5 -> « 1,5 » (virgule francaise), 3 -> « 3 »
	local s = string.format("%.2f", v)
	s = string.gsub(s, "0+$", "")
	s = string.gsub(s, "%.$", "")
	return (string.gsub(s, "%.", ","))
end

local function seconds(n)
	return string.format("%d seconde%s", n, n > 1 and "s" or "")
end

local function round(v, decimals)
	local p = 10 ^ decimals
	return math.floor(v * p + 0.5) / p
end

-- TEXTES GENERIQUES ------------------------------------------------------------------------------------------------

-- Textes ecrits avec nos mots (IMPL-HABITATS-NIVEAUX : conformite, aucun texte du jeu de reference recopie).
local T = {}
function T.spawn(f, n)
	return string.format("Les %s apparaissent %dx plus souvent en course", f.Plural, n)
end
function T.anger(f, n)
	return string.format("Tu tiens %s de plus sur %s avant sa colère", seconds(n), f.Un)
end
function T.crates(f, n)
	return string.format("En selle sur %s, chaque caisse rapporte %dx plus", f.Un, n)
end
function T.tickets(f)
	return string.format("Les %s rapportent 50 %% de billets en plus au zoo", f.Plural)
end
function T.coinsAction(_, phrase)
	return "Gagne des pièces bonus " .. phrase
end
function T.rareMult(f)
	return string.format("Les %s rares apparaissent 2x plus souvent", f.Plural)
end
function T.extraRare(f)
	return string.format("Fait apparaître %s rare en course", f.Nouveau)
end
function T.extraCoins(f, n)
	return string.format("Gagne %d pièces bonus chaque fois que tu montes %s", n, f.Un)
end

-- Actions des pieces bonus (niveau 7) : identifiant -> fin de phrase. Seules les actions de Perks.WIRED_ACTIONS sont
-- declenchees par le serveur (WildRushServer : perkAction / repas du Lion) ; les autres restent decrites pour compatibilite
-- mais aucune espece ne les recoit (IMPL-HABITATS-NIVEAUX : un niveau 7 promis doit payer en course).
Perks.WIRED_ACTIONS = {
	Buck = true, -- secousse de colere (startTantrum)
	Strafe = true, -- changement de couloir
	TopSpeed = true, -- vitesse max de l'espece
	Smash = true, -- obstacle brise (casse, charge)
	Punch = true, -- idem (gorille)
	Jump = true, -- obstacle franchi en sautant
	Sprint = true, -- atterrissage sur l'espece (bond)
	Pounce = true, -- idem
	Hop = true, -- saut depuis le dos de l'espece (JumpRemote)
	Eat = true, -- repas du Lion
}
Perks.Actions = {
	Buck = "en faisant des ruades",
	Dive = "en descendant en piqué",
	TopSpeed = "en te déplaçant à la vitesse max",
	Smash = "en pulvérisant des obstacles",
	Punch = "en donnant des coups",
	Jump = "en sautant par-dessus les obstacles",
	Strafe = "en changeant de couloir",
	Start = "en démarrant en trombe",
	Sprint = "en sprintant après un bond",
	Water = "en traversant des rivières",
	Pounce = "en bondissant",
	Eat = "en mangeant d’autres animaux", -- Lion (niveau 7)
	Stomp = "en piétinant",
	Magic = "en déployant sa magie",
	Skitter = "en détalant",
	Hop = "en sautant depuis son dos",
	Slither = "en rampant à toute vitesse",
}
local ACTION_BY_CAPACITY = {
	CoinBonus = "Buck",
	LateralSpeed = "Strafe",
	HighJump = "Jump",
	BreakWood = "Smash",
	BreakObstacle = "Smash",
	ChargeBreak = "Smash",
	StartBoost = "TopSpeed", -- « demarrer en trombe » n'est pas un evenement serveur : vitesse max a la place
	LeapSprint = "Sprint",
	WaterCrossing = "Strafe", -- aucune riviere en course : changement de couloir a la place
}
local ACTION_BY_GROUP = {
	Herbivore = "Buck",
	BigCat = "Pounce",
	Predator = "Pounce",
	-- IMPL-HABITATS-NIVEAUX : piqué, nage, reptation, pietinement, magie et course d'insecte n'existent pas en course ;
	-- chaque famille recoit une action declenchee par le serveur (Perks.WIRED_ACTIONS)
	Flying = "Hop",
	Aquatic = "Strafe",
	Reptile = "Strafe",
	Primate = "Punch",
	Marsupial = "Hop",
	Dinosaur = "Smash",
	Fantasy = "Hop",
	Insect = "Strafe",
}
-- Pieces bonus par action selon la classe d'habitat (borne par LIMITS.CoinBonusValue).
local COIN_BY_CLASS = { Common = 1, Uncommon = 2, Rare = 3, Epic = 5, Legendary = 8 }
-- Pieces bonus par chevauchee (niveau 9 d'une espece sans variante rare).
local RIDE_COINS_BY_CLASS = { Common = 10, Uncommon = 15, Rare = 25, Epic = 40, Legendary = 60 }
-- Caisses : { niveau 3, niveau 5 } pour une espece sans capacite au catalogue.
local CRATES_BY_CLASS = {
	Common = { 2, 3 },
	Uncommon = { 2, 3 },
	Rare = { 3, 4 },
	Epic = { 3, 5 },
	Legendary = { 4, 5 },
}

-- Valeur/duree d'un pouvoir derive d'une capacite (Catalog). tier 1 = niveau 3 (valeur), tier 2 = niveau 5 (duree/chance).
local function powerStep(cap, value, duration, tier)
	local caps = Perks.POWER_CAPS
	local v, d, extra = value, duration, nil
	if cap == "CoinBonus" then
		v = math.min(value * (tier == 1 and 3 or 5), caps.CoinBonus)
	elseif cap == "LateralSpeed" then
		v = math.min(value * (tier == 1 and 1.5 or 2), caps.LateralSpeed)
	elseif cap == "HighJump" then
		v = math.min(1 + (value - 1) * (tier == 1 and 1.6 or 2.4), caps.HighJump)
	elseif cap == "BreakWood" or cap == "BreakObstacle" or cap == "ChargeBreak" then
		v = math.min(value + (tier == 1 and 0.25 or 0.4), caps[cap])
	elseif cap == "StartBoost" or cap == "LeapSprint" then
		v = math.min(value * 1.5, caps[cap]) -- la valeur monte des le niveau 3 ; le niveau 5 allonge la duree
		d = math.min((duration or 3) * (tier == 1 and 1 or 1.75), Perks.LIMITS.PowerDuration)
	elseif cap == "WaterCrossing" then
		v = 1
		extra = tier == 1 and 0.15 or 0.30
	end
	return round(v, 2), d and round(d, 1) or nil, extra
end

local function powerEntry(id, sp, level)
	local f = Perks.nameForms(id)
	local cat = Catalog.get(id)
	local tier = level == 3 and 1 or 2
	local slot = level == 3 and "Power" or "PowerUp"
	-- Traversee de l'eau (WaterCrossing) : il n'y a aucune eau en course (Capacity : « pas d'effet tant qu'il n'y a pas
	-- d'eau »), un bonus de vitesse dans l'eau serait une promesse vide : ces especes prennent le repli des caisses.
	if not cat or cat.CapacityId == "WaterCrossing" then
		-- Repli generique : caisses x N en chevauchant l'espece (borne par LIMITS.CrateMult).
		local n = math.min(CRATES_BY_CLASS[sp.Class][tier], Perks.LIMITS.CrateMult)
		return {
			Slot = slot,
			Text = T.crates(f, n),
			Effects = { PowerKind = "CrateMult", PowerTier = tier, CrateMult = n },
		}
	end
	local cap = cat.CapacityId
	local v, d, extra = powerStep(cap, cat.CapacityValue, cat.CapacityDuration, tier)
	local effects = { PowerKind = cap, PowerTier = tier, PowerValue = v }
	if d then
		effects.PowerDuration = d
	end
	local _ = extra -- WaterCrossing traite plus haut (repli des caisses)
	local text
	local pct = math.floor(v * 100 + 0.5)
	if cap == "CoinBonus" then
		text = string.format("Lorsque tu chevauches %s, les pièces valent +%d %%", f.Un, pct)
	elseif cap == "LateralSpeed" then
		text = string.format("Lorsque tu chevauches %s, ta vitesse latérale monte à +%d %%", f.Un, pct)
	elseif cap == "HighJump" then
		text = string.format("Les sauts sur %s montent encore plus haut (hauteur ×%s)", f.Un, num(v))
	elseif cap == "BreakWood" then
		text = string.format("Les %s cassent %d %% des obstacles en bois", f.Plural, pct)
	elseif cap == "BreakObstacle" then
		text = string.format("Les %s cassent %d %% des obstacles", f.Plural, pct)
	elseif cap == "ChargeBreak" then
		text = string.format("En charge, les %s cassent %d %% des obstacles", f.Plural, pct)
	elseif cap == "StartBoost" then
		if tier == 1 then
			text = string.format("Chevauche %s : +%d %% de vitesse au départ", f.Un, pct)
		else
			text = string.format("Chevauche %s : le boost de départ dure %s s", f.Un, num(d))
		end
	elseif cap == "LeapSprint" then
		if tier == 1 then
			text = string.format("Chevauche %s : le bond te donne +%d %% de vitesse", f.Un, pct)
		else
			text = string.format("Chevauche %s : le sprint après un bond dure %s s", f.Un, num(d))
		end
	else
		text = string.format("Le pouvoir %s se renforce", f.De)
	end
	return { Slot = slot, Text = text, Effects = effects }
end

local function actionOf(id, sp)
	local cat = Catalog.get(id)
	if cat and ACTION_BY_CAPACITY[cat.CapacityId] then
		return ACTION_BY_CAPACITY[cat.CapacityId]
	end
	return ACTION_BY_GROUP[sp.Group] or "Buck"
end

local RARE_SET = { Rare = true, VeryRare = true, Epic = true, Legendary = true, Mythic = true }
-- Premiere variante rare (ou mieux) de l'espece dans l'ordre de Variants.List ; nil si l'espece n'en a pas.
local function firstRareVariant(id)
	for _, v in ipairs(Variants.List[id] or {}) do
		if RARE_SET[v.Rarity] then
			return v.Id
		end
	end
	return nil
end
Perks.firstRareVariant = firstRareVariant

-- NIVEAU 6 : avantage propre a la FAMILLE (ZooData.Groups), uniquement des effets deja branches en course : aimant en
-- l'air (AirMagnet), lasso pour attraper l'espece (LassoRangeMult), lasso agrandi en l'air (LassoAirOnly), saut plus long
-- (JumpDistanceMult), casse des obstacles cassables (SmashObstacles). La frequence d'apparition est l'avantage du niveau 1.
Perks.FAMILY_LEVEL6 = {
	Herbivore = "Magnet",
	Aquatic = "Magnet",
	Fantasy = "Magnet",
	BigCat = "Lasso",
	Predator = "Lasso",
	Primate = "AirLasso",
	Flying = "Jump",
	Marsupial = "Jump",
	Insect = "Jump",
	Reptile = "Smash",
	Dinosaur = "Smash",
}
local function familyEntry(f, sp)
	local kind = Perks.FAMILY_LEVEL6[sp.Group] or "Jump"
	if kind == "Magnet" then
		return {
			Slot = "Magnet",
			Text = string.format("En plein saut, les %s sauvages glissent vers ton lasso", f.Plural),
			Effects = { AirMagnet = true },
		}
	elseif kind == "Lasso" then
		return {
			Slot = "Bonus",
			Text = string.format("Ton lasso attrape les %s de plus loin (×1,25)", f.Plural),
			Effects = { LassoRangeMult = 1.25 },
		}
	elseif kind == "AirLasso" then
		return {
			Slot = "Bonus",
			Text = string.format("Après un saut depuis %s, ton lasso s’élargit (×1,5)", f.Un),
			Effects = { LassoRangeMult = 1.5, LassoAirOnly = true },
		}
	elseif kind == "Smash" then
		return {
			Slot = "Smash",
			Text = string.format("En selle sur %s, tu brises les obstacles fragiles", f.Un),
			Effects = { SmashObstacles = true },
		}
	end
	return {
		Slot = "Bonus",
		Text = string.format("Tes sauts depuis %s portent plus loin (×1,25)", f.Un),
		Effects = { JumpDistanceMult = 1.25 },
	}
end

local function genericEntry(id, sp, level)
	local f = Perks.nameForms(id)
	local common = ZooData.ClassIndex[sp.Class] <= 2 -- Common / Uncommon
	if level == 1 then
		local n = common and 3 or 2
		return { Slot = "Spawn", Text = T.spawn(f, n), Effects = { SpawnMult = n } }
	elseif level == 2 then
		local n = common and 2 or 1
		return { Slot = "Anger", Text = T.anger(f, n), Effects = { AngerBonusSeconds = n } }
	elseif level == 3 or level == 5 then
		return powerEntry(id, sp, level)
	elseif level == 4 then
		return { Slot = "Tickets", Text = T.tickets(f), Effects = { TicketMult = 1.5 } }
	elseif level == 6 then
		return familyEntry(f, sp)
	elseif level == 7 then
		local action = actionOf(id, sp)
		return {
			Slot = "Coins",
			Text = T.coinsAction(f, Perks.Actions[action]),
			Effects = { CoinBonusAction = action, CoinBonusValue = COIN_BY_CLASS[sp.Class] },
		}
	elseif level == 8 then
		return { Slot = "RareMult", Text = T.rareMult(f), Effects = { RareMult = 2 } }
	end
	-- niveau 9 : une variante rare de plus ; sans variante rare, bonus de pieces a la place
	local vid = firstRareVariant(id)
	if vid then
		return {
			Slot = "RareVariant",
			Text = T.extraRare(f),
			Effects = { ExtraRareVariants = 1, ExtraRareVariantId = vid },
		}
	end
	local coins = RIDE_COINS_BY_CLASS[sp.Class]
	return { Slot = "Coins", Text = T.extraCoins(f, coins), Effects = { CoinBonusPerRide = coins } }
end

-- EXCEPTIONS : 6 especes au parcours propre (structure inspiree du jeu de reference ; TOUS les textes sont reformules avec
-- nos mots, aucun texte d'origine n'est repris). Les niveaux 4, 8 et 9 restent ceux du generique (fixes pour toutes les
-- especes). Chaque fonction recoit les accords.
-- Niveau 9 de Vautour et Autruche : ces deux especes n'ont encore qu'une variante (aucune rare) : l'effet reste le repli en
-- pieces (CoinBonusPerRide) avec le texte de la variante rare tant qu'une variante rare n'existe pas dans Variants.lua.
local function keepExtraRareText(f, id, sp)
	local e = genericEntry(id, sp, 9)
	return { Slot = e.Slot, Text = T.extraRare(f), Effects = e.Effects }
end

local function family6(f, id)
	return familyEntry(f, ZooData.SpeciesById[id])
end

local EXCEPTIONS = {
	Buffalo = {
		[1] = function(f)
			return {
				Slot = "Magnet",
				Text = "En plein saut, les " .. f.Plural .. " sauvages glissent vers ton lasso",
				Effects = { AirMagnet = true },
			}
		end,
		[2] = function(f)
			return { Slot = "Anger", Text = T.anger(f, 2), Effects = { AngerBonusSeconds = 2 } }
		end,
		[3] = function()
			return {
				Slot = "Power",
				Text = "Quand tu atterris sur un buffle, il fonce tout droit et balaie ce qui se trouve devant lui",
				Effects = { PowerKind = "ChargeOnLand", PowerTier = 1, ChargeOnLand = true },
			}
		end,
		[5] = function()
			return {
				Slot = "PowerUp",
				Text = "La charge du buffle dure deux fois plus longtemps",
				Effects = { PowerKind = "ChargeOnLand", PowerTier = 2, ChargeDurationMult = 2 },
			}
		end,
		[6] = function(f)
			return { Slot = "Anger", Text = T.anger(f, 1), Effects = { AngerBonusSeconds = 1 } }
		end,
		[7] = function(f)
			return {
				Slot = "Coins",
				Text = T.coinsAction(f, Perks.Actions.Buck),
				Effects = { CoinBonusAction = "Buck", CoinBonusValue = COIN_BY_CLASS.Common },
			}
		end,
	},
	Vulture = {
		[1] = function(f)
			return { Slot = "Spawn", Text = T.spawn(f, 2), Effects = { SpawnMult = 2 } }
		end,
		[2] = function()
			-- Le jeu de reference fait percher les vautours plus bas (plus faciles a attraper). Chez nous les vautours
			-- VOLENT toujours (R3) et restent atterrissables (R7) : pas de perchoir. Meme intention, effet deja branche :
			-- le lasso attrape les vautours de plus loin (PerkRuntime.targetRangeMults). LowerPerches est retire.
			return {
				Slot = "Bonus",
				Text = "Ton lasso attrape les vautours en vol de plus loin (×1,2)",
				Effects = { LassoRangeMult = 1.2 },
			}
		end,
		[3] = function(f)
			return {
				Slot = "Power",
				Text = T.crates(f, 5),
				Effects = { PowerKind = "CrateMult", PowerTier = 1, CrateMult = 5 },
			}
		end,
		[5] = function()
			-- DiveSteady : en course, un vol qui part d'un vautour plane plus longtemps (PerkRuntime.leapOpts, x1,15,
			-- borne par LIMITS.JumpDistanceMult) ; aucune modification de la physique du vol (Flight).
			return {
				Slot = "PowerUp",
				Text = "Quand tu t’élances d’un vautour, ton vol plané dure 15 % de plus",
				Effects = { PowerKind = "DiveSteady", PowerTier = 2, DiveSteady = true },
			}
		end,
		[6] = function(f)
			return family6(f, "Vulture")
		end,
		[7] = function(f)
			return {
				Slot = "Coins",
				Text = T.coinsAction(f, Perks.Actions.Hop),
				Effects = { CoinBonusAction = "Hop", CoinBonusValue = COIN_BY_CLASS.Rare },
			}
		end,
		[9] = function(f, id, sp)
			return keepExtraRareText(f, id, sp)
		end,
	},
	Elephant = {
		[1] = function(f)
			return { Slot = "Spawn", Text = T.spawn(f, 2), Effects = { SpawnMult = 2 } }
		end,
		[2] = function(f)
			return { Slot = "Anger", Text = T.anger(f, 1), Effects = { AngerBonusSeconds = 1 } }
		end,
		[3] = function()
			return {
				Slot = "Power",
				Text = "Les éléphants réduisent les rochers en miettes",
				Effects = { PowerKind = "SmashRocks", PowerTier = 1, SmashRocks = true },
			}
		end,
		[5] = function()
			-- Le jeu de reference laisse l'elephant ecraser les autres elephants : chez nous ce serait une immunite contre
			-- la cause de mort (b) (percuter un animal). Remplace par la charge a l'atterrissage, deja branchee et bornee
			-- (2 s, PerkRuntime.CHARGE_MAX_SECONDS) : elle ecarte animaux et obstacles comme celle du Buffle. SmashElephants
			-- est retire.
			return {
				Slot = "PowerUp",
				Text = "Quand tu atterris sur un éléphant, il charge un court instant et écarte animaux et obstacles",
				Effects = { PowerKind = "SmashRocks", PowerTier = 2, ChargeOnLand = true },
			}
		end,
		[6] = function(f)
			return family6(f, "Elephant")
		end,
		[7] = function(f)
			return {
				Slot = "Coins",
				Text = T.coinsAction(f, Perks.Actions.Smash),
				Effects = { CoinBonusAction = "Smash", CoinBonusValue = COIN_BY_CLASS.Rare },
			}
		end,
	},
	Gorilla = {
		[1] = function(f)
			return { Slot = "Spawn", Text = T.spawn(f, 3), Effects = { SpawnMult = 3 } }
		end,
		[2] = function()
			return {
				Slot = "Smash",
				Text = "Un coup de poing du gorille brise les obstacles fragiles",
				Effects = { SmashObstacles = true },
			}
		end,
		[3] = function()
			return {
				Slot = "Power",
				Text = "Le gorille frappe encore plus fort",
				Effects = { PowerKind = "BigPunch", PowerTier = 1, BigPunch = true },
			}
		end,
		[5] = function(f)
			return { Slot = "Anger", Text = T.anger(f, 2), Effects = { AngerBonusSeconds = 2 } }
		end,
		[6] = function(f)
			return family6(f, "Gorilla") -- Primates : lasso agrandi apres un saut (x1,5)
		end,
		[7] = function()
			return {
				Slot = "Coins",
				Text = "Chaque coup du gorille rapporte des pièces",
				Effects = { CoinBonusAction = "Punch", CoinBonusValue = COIN_BY_CLASS.Common },
			}
		end,
	},
	Ostrich = {
		[1] = function(f)
			return { Slot = "Spawn", Text = T.spawn(f, 3), Effects = { SpawnMult = 3 } }
		end,
		[2] = function(f)
			return { Slot = "Anger", Text = T.anger(f, 2), Effects = { AngerBonusSeconds = 2 } }
		end,
		[3] = function(f)
			return {
				Slot = "Power",
				Text = T.crates(f, 3),
				Effects = { PowerKind = "CrateMult", PowerTier = 1, CrateMult = 3 },
			}
		end,
		[5] = function()
			-- SafeCollision : marge d'effleurement LATERALE elargie et bornee a pleine vitesse (PerkRuntime.grazeWidth,
			-- au plus PerkRuntime.GRAZE.Width studs) ; un choc franc (frontal ou central) reste mortel : jamais une immunite.
			return {
				Slot = "PowerUp",
				Text = "À pleine vitesse sur une autruche, un simple frôlement est pardonné (un choc franc reste mortel)",
				Effects = { PowerKind = "SafeCollision", PowerTier = 2, SafeCollision = true },
			}
		end,
		[6] = function()
			return {
				Slot = "Bonus",
				Text = "Tes sauts depuis une autruche portent plus loin (×1,3)",
				Effects = { JumpDistanceMult = 1.3 },
			}
		end,
		[7] = function(f)
			return {
				Slot = "Coins",
				Text = T.coinsAction(f, Perks.Actions.TopSpeed),
				Effects = { CoinBonusAction = "TopSpeed", CoinBonusValue = COIN_BY_CLASS.Uncommon },
			}
		end,
		[9] = function(f, id, sp)
			return keepExtraRareText(f, id, sp)
		end,
	},
	Lion = {
		[1] = function(f)
			return { Slot = "Spawn", Text = T.spawn(f, 3), Effects = { SpawnMult = 3 } }
		end,
		[2] = function()
			-- temps de colere retire par animal mange
			return {
				Slot = "EatAnger",
				Text = "Chaque animal dévoré calme le lion plus longtemps",
				Effects = { AngerOnEatSeconds = 2 },
			}
		end,
		[3] = function()
			return {
				Slot = "Power",
				Text = "Le lion peut dévorer les autres lions",
				Effects = { PowerKind = "EatSameSpecies", PowerTier = 1, EatSameSpecies = true },
			}
		end,
		[5] = function()
			return {
				Slot = "PowerUp",
				Text = "Le lion peut dévorer n’importe quel animal",
				Effects = { PowerKind = "EatAnything", PowerTier = 2, EatAnything = true },
			}
		end,
		[6] = function()
			return {
				Slot = "EatAnger",
				Text = "Les repas calment le lion encore plus longtemps",
				Effects = { AngerOnEatSeconds = 2 },
			}
		end,
		[7] = function(f)
			return {
				Slot = "Coins",
				Text = T.coinsAction(f, Perks.Actions.Eat),
				Effects = { CoinBonusAction = "Eat", CoinBonusValue = COIN_BY_CLASS.Rare },
			}
		end,
	},
}
Perks.Exceptions = {}
for id in pairs(EXCEPTIONS) do
	Perks.Exceptions[id] = true
end

-- API --------------------------------------------------------------------------------------------------------------------

local levelsCache = {}

function Perks.levels(speciesId)
	if type(speciesId) ~= "string" then
		return nil
	end
	local cached = levelsCache[speciesId]
	if cached then
		return cached
	end
	local sp = ZooData.SpeciesById[speciesId]
	if not sp then
		return nil
	end
	local list = {}
	for level = 1, MAX do
		local ex = EXCEPTIONS[speciesId] and EXCEPTIONS[speciesId][level]
		local entry = ex and ex(Perks.nameForms(speciesId), speciesId, sp) or genericEntry(speciesId, sp, level)
		list[level] = {
			Level = level,
			Slot = entry.Slot,
			Text = entry.Text,
			Effects = entry.Effects,
			Fixed = Perks.FixedLevels[level] == true,
		}
	end
	levelsCache[speciesId] = list
	return list
end

-- Valeurs neutres : un effet absent ne change rien en course.
local function neutral()
	return {
		Level = 0,
		SpawnMult = 1,
		AngerBonusSeconds = 0,
		AngerOnEatSeconds = 0,
		EatSameSpecies = false,
		EatAnything = false,
		TicketMult = 1,
		RareMult = 1,
		ExtraRareVariants = 0,
		ExtraRareVariantId = nil,
		CoinBonusAction = nil,
		CoinBonusValue = 0,
		CoinBonusPerRide = 0,
		CrateMult = 1,
		PowerKind = nil,
		PowerTier = 0, -- 0 aucun, 1 niveau 3, 2 niveau 5
		PowerValue = 0,
		PowerDuration = nil,
		WaterSpeedBonus = 0,
		LassoRangeMult = 1,
		LassoAirOnly = false,
		JumpDistanceMult = 1,
		ChargeDurationMult = 1,
		AirMagnet = false,
		ChargeOnLand = false,
		DiveSteady = false,
		SmashRocks = false,
		SmashElephants = false,
		SmashObstacles = false,
		BigPunch = false,
		SafeCollision = false,
		LowerPerches = false,
	}
end

local SUMMED = { AngerBonusSeconds = true, AngerOnEatSeconds = true, CoinBonusPerRide = true }

local function clampLimits(e)
	local lim = Perks.LIMITS
	e.SpawnMult = math.clamp(e.SpawnMult, 1, lim.SpawnMult)
	e.AngerBonusSeconds = math.clamp(e.AngerBonusSeconds, 0, lim.AngerBonusSeconds)
	e.AngerOnEatSeconds = math.clamp(e.AngerOnEatSeconds, 0, lim.AngerOnEatSeconds)
	e.TicketMult = math.clamp(e.TicketMult, 1, lim.TicketMult)
	e.RareMult = math.clamp(e.RareMult, 1, lim.RareMult)
	e.CrateMult = math.clamp(e.CrateMult, 1, lim.CrateMult)
	e.CoinBonusValue = math.clamp(e.CoinBonusValue, 0, lim.CoinBonusValue)
	e.CoinBonusPerRide = math.clamp(e.CoinBonusPerRide, 0, lim.CoinBonusPerRide)
	e.LassoRangeMult = math.clamp(e.LassoRangeMult, 1, lim.LassoRangeMult)
	e.JumpDistanceMult = math.clamp(e.JumpDistanceMult, 1, lim.JumpDistanceMult)
	e.ChargeDurationMult = math.clamp(e.ChargeDurationMult, 1, lim.ChargeDurationMult)
	e.WaterSpeedBonus = math.clamp(e.WaterSpeedBonus, 0, lim.WaterSpeedBonus)
	e.ExtraRareVariants = math.clamp(e.ExtraRareVariants, 0, lim.ExtraRareVariants)
	if e.PowerDuration then
		e.PowerDuration = math.clamp(e.PowerDuration, 0, lim.PowerDuration)
	end
	if e.PowerKind and Perks.POWER_CAPS[e.PowerKind] then
		e.PowerValue = math.min(e.PowerValue, Perks.POWER_CAPS[e.PowerKind])
	end
end

-- Effets CUMULES des niveaux 1..level (level borne a 0..9). Nombres : somme (colere, pieces par chevauchee), produit
-- (frequence) ou maximum (le reste : les niveaux superieurs ne font que renforcer) ; booleens : OU ; textes : le dernier.
function Perks.effectsAt(speciesId, level)
	local list = Perks.levels(speciesId)
	if not list or type(level) ~= "number" or level ~= level then
		return nil
	end
	level = math.clamp(math.floor(level), 0, MAX)
	local acc = neutral()
	acc.Level = level
	for i = 1, level do
		for k, v in pairs(list[i].Effects) do
			if k == "SpawnMult" then
				acc.SpawnMult *= v
			elseif SUMMED[k] then
				acc[k] += v
			elseif type(v) == "number" then
				acc[k] = math.max(acc[k] or 0, v)
			else
				acc[k] = v
			end
		end
	end
	clampLimits(acc)
	return acc
end

-- Fiche d'un niveau (interface) ; nil si espece inconnue ou niveau hors 1..9.
function Perks.describe(speciesId, level)
	local list = Perks.levels(speciesId)
	if not list or type(level) ~= "number" or level ~= level or level < 1 or level > MAX then
		return nil
	end
	level = math.floor(level)
	local e = list[level]
	return {
		Level = level,
		Slot = e.Slot,
		Text = e.Text,
		Effects = e.Effects,
		Fixed = e.Fixed,
		Cumulative = Perks.effectsAt(speciesId, level),
	}
end

return Perks
