-- Tests Lune : PerkRuntime (avantages d'habitat appliques en course : poids d'apparition, variantes rares, colere, pouvoirs,
-- pieces bonus plafonnees, aimant, charge, vol) + non-regression (sans avantage, resultats identiques a l'ancien).
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local HabitatPerks = require("../src/ReplicatedStorage/WildRush/HabitatPerks")
local PerkRuntime = require("../src/ReplicatedStorage/WildRush/PerkRuntime")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local GameConfig = require("../src/ReplicatedStorage/WildRush/GameConfig")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local Spawner = require("../src/ReplicatedStorage/WildRush/Spawner")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")
local Flight = require("../src/ReplicatedStorage/WildRush/Flight")
local Economy = require("../src/ReplicatedStorage/WildRush/Economy")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local LIM = HabitatPerks.LIMITS
local CAPS = HabitatPerks.POWER_CAPS
local Animals = AnimalConfig.Animals

local function stateWith(levels)
	local s = ZooState.new(0)
	for id, level in pairs(levels) do
		Habitats.unlock(s, id)
		s.habitats[id].level = level
	end
	return s
end

-- 1. fromState : niveaux, bornes, entrees hostiles ----------------------------------------------------------------------------
check("etat vide : aucun avantage", next(PerkRuntime.fromState(ZooState.new(0))) == nil)
check(
	"etat invalide : aucun avantage",
	next(PerkRuntime.fromState(nil)) == nil and next(PerkRuntime.fromState({})) == nil
)
local st = stateWith({ Buffalo = 9, Gorilla = 1, Zebra = 3 })
local perks = PerkRuntime.fromState(st)
check("fromState : un jeu d'effets par habitat", perks.Buffalo ~= nil and perks.Gorilla ~= nil and perks.Zebra ~= nil)
check("fromState : niveaux conserves", perks.Buffalo.Level == 9 and perks.Gorilla.Level == 1 and perks.Zebra.Level == 3)
check("fromState : espece sans habitat absente", perks.Lion == nil)
st.habitats.Buffalo.level = 99
check("niveau 99 borne a 9", PerkRuntime.fromState(st).Buffalo.Level == 9)
st.habitats.Buffalo.level = 0
check("niveau 0 : pas d'avantage", PerkRuntime.fromState(st).Buffalo == nil)
st.habitats.Buffalo.level = 0 / 0
check("niveau NaN : pas d'avantage", PerkRuntime.fromState(st).Buffalo == nil)
st.habitats.Buffalo.level = "9"
check("niveau texte : pas d'avantage", PerkRuntime.fromState(st).Buffalo == nil)
st.habitats.Buffalo.level = 4.9
check("niveau fractionnaire arrondi vers le bas", PerkRuntime.fromState(st).Buffalo.Level == 4)
st.habitats.Inconnue = { level = 5 }
check("espece inconnue ignoree", PerkRuntime.fromState(st).Inconnue == nil)

-- toutes les especes, tous les niveaux : valeurs dans les bornes
local inBounds = true
for _, sp in ipairs(ZooData.Species) do
	for level = 1, 9 do
		local e = PerkRuntime.fromState({ habitats = { [sp.Id] = { level = level } } })[sp.Id]
		if
			not e
			or e.SpawnMult < 1
			or e.SpawnMult > LIM.SpawnMult
			or e.AngerBonusSeconds > LIM.AngerBonusSeconds
			or e.RareMult > LIM.RareMult
			or e.CrateMult > LIM.CrateMult
			or e.CoinBonusValue > LIM.CoinBonusValue
			or e.CoinBonusPerRide > LIM.CoinBonusPerRide
			or e.LassoRangeMult > LIM.LassoRangeMult
			or e.JumpDistanceMult > LIM.JumpDistanceMult
			or e.ChargeDurationMult > LIM.ChargeDurationMult
			or (e.PowerDuration or 0) > LIM.PowerDuration
			or e.ExtraRareVariants > LIM.ExtraRareVariants
			or (e.PowerKind and CAPS[e.PowerKind] and e.PowerValue > CAPS[e.PowerKind])
		then
			inBounds = false
			print("hors bornes : " .. sp.Id .. " niveau " .. level)
		end
	end
end
check("115 especes x 9 niveaux : tous les effets dans HabitatPerks.LIMITS / POWER_CAPS", inBounds)

-- sanitize : entrees hostiles
local hostile = PerkRuntime.sanitize("Buffalo", {
	Level = 99,
	SpawnMult = 1e9,
	AngerBonusSeconds = 1e9,
	TicketMult = -5,
	RareMult = 0 / 0,
	CrateMult = 1000,
	CoinBonusValue = 99999.7,
	CoinBonusPerRide = 1e12,
	LassoRangeMult = 50,
	JumpDistanceMult = 50,
	ChargeDurationMult = 50,
	PowerKind = "HighJump",
	PowerValue = 99,
	PowerDuration = 1e6,
	ExtraRareVariants = 5,
	ExtraRareVariantId = "Zebra_Royal", -- variante d'une AUTRE espece : refusee
	AirMagnet = "oui",
	BigPunch = true,
})
check("sanitize : Level <= 9", hostile.Level == 9)
check(
	"sanitize : nombres bornes (NaN, infini, enormes)",
	hostile.SpawnMult == LIM.SpawnMult
		and hostile.AngerBonusSeconds == LIM.AngerBonusSeconds
		and hostile.TicketMult == 1
		and hostile.RareMult == 1
		and hostile.CrateMult == LIM.CrateMult
		and hostile.CoinBonusValue == LIM.CoinBonusValue
		and hostile.CoinBonusPerRide == LIM.CoinBonusPerRide
		and hostile.LassoRangeMult == LIM.LassoRangeMult
		and hostile.JumpDistanceMult == LIM.JumpDistanceMult
		and hostile.ChargeDurationMult == LIM.ChargeDurationMult
)
check(
	"sanitize : pouvoir borne par POWER_CAPS et duree par LIMITS",
	hostile.PowerValue == CAPS.HighJump and hostile.PowerDuration == LIM.PowerDuration
)
check(
	"sanitize : variante rare d'une autre espece refusee",
	hostile.ExtraRareVariantId == nil and hostile.ExtraRareVariants == 0
)
check("sanitize : booleens stricts", hostile.AirMagnet == false and hostile.BigPunch == true)
check("sanitize : entree non table", PerkRuntime.sanitize("Buffalo", 5) == nil)
local okVariant = PerkRuntime.sanitize("Buffalo", { ExtraRareVariants = 1, ExtraRareVariantId = "Buffalo_Dore" })
check(
	"sanitize : variante de la bonne espece acceptee",
	okVariant.ExtraRareVariantId == "Buffalo_Dore" and okVariant.ExtraRareVariants == 1
)

-- 2. frequence dans la cavalcade -------------------------------------------------------------------------------------------
check("aucun avantage : aucun poids (plan identique a l'ancien)", PerkRuntime.spawnWeights(ZooState.new(0), {}) == nil)
local wGor = PerkRuntime.spawnWeights(stateWith({ Gorilla = 1 }), PerkRuntime.fromState(stateWith({ Gorilla = 1 })))
check("Gorille niveau 1 : poids x3", wGor ~= nil and wGor.Gorilla == 3)
check("autres especes non boostees", wGor.Zebra == nil and wGor.Lion == nil)
-- zoo x avantage : Elephant niveau 5 donne +15 % aux rares du groupe ; Rhino niveau 1 (Rare : SpawnMult 2) => 2 x 1.15
local stRh = stateWith({ Elephant = 5, Rhino = 1 })
local wRh = PerkRuntime.spawnWeights(stRh, PerkRuntime.fromState(stRh))
local zooOnly = Habitats.spawnWeightMultiplier(stRh, "Rhino")
check("combinaison zoo x SpawnMult", math.abs(wRh.Rhino - zooOnly * 2) < 1e-9 and zooOnly > 1)
check(
	"sans avantage de Rhino : seul le bonus du zoo (comme avant)",
	math.abs(PerkRuntime.weightFor(stRh, {}, "Rhino") - zooOnly) < 1e-9
)
-- borne totale <= 3 meme avec un avantage a x3 et un bonus de zoo
local wCap = PerkRuntime.weightFor(stRh, { Rhino = { SpawnMult = 3 } }, "Rhino")
check("poids total borne a 3", wCap == PerkRuntime.MAX_WEIGHT and wCap == 3)
local allBounded = true
for _, w in pairs(wGor) do
	if w > 3 or w < 1 then
		allBounded = false
	end
end
check("tous les poids dans [1, 3]", allBounded)

-- Spawner : le poids x3 augmente la frequence, sans garantie ; sans maxWeight le plafond reste 2 (comportement existant)
local list = { "Gorilla", "Hippo", "Boar" }
local function share(mult, maxWeight, species, n)
	local counts = { Gorilla = 0, Hippo = 0, Boar = 0 }
	for seed = 1, n do
		counts[Spawner.pickSpecies(Spawner.newRng(seed * 7 + 1), list, mult, maxWeight)] += 1
	end
	return counts[species] / n, counts
end
local base3 = share(nil, nil, "Gorilla", 6000)
local x3, counts3 = share({ Gorilla = 3 }, 3, "Gorilla", 6000)
local x3capped = share({ Gorilla = 3 }, nil, "Gorilla", 6000)
check("poids x3 (plafond 3) : l'espece apparait ~ 3/5 des tirages", x3 > base3 * 1.6 and math.abs(x3 - 0.6) < 0.04)
check("poids x3 : jamais une garantie", counts3.Hippo > 1000 and counts3.Boar > 1000)
check("sans maxWeight : plafond historique a 2", math.abs(x3capped - 0.5) < 0.04)
local hugeShare = share({ Gorilla = 1e9 }, 3, "Gorilla", 6000)
check("poids demesure plafonne a 3", math.abs(hugeShare - 0.6) < 0.04)
-- non-regression : pickSpecies sans multiplicateur ni maxWeight = ancien tirage, rng synchronise
local same = true
for seed = 1, 200 do
	local a, b = Spawner.newRng(seed), Spawner.newRng(seed)
	if list[a:NextInteger(1, #list)] ~= Spawner.pickSpecies(b, list, nil, 3) or a:NextNumber() ~= b:NextNumber() then
		same = false
	end
end
check("non-regression : tirage sans bonus identique (meme avec maxWeight)", same)
-- plan complet : un avantage Gorille x3 augmente les apparitions du Gorille (Jungle) sur beaucoup de segments
local function count(weights, species)
	local n = 0
	for seg = 0, 199 do
		for _, a in
			ipairs(
				Spawner.planSegment("Jungle", 4242, seg, Animals, {}, { WeightMultipliers = weights, MaxWeight = 3 })
			)
		do
			if a.Species == species then
				n += 1
			end
		end
	end
	return n
end
check("plan : Gorille plus frequent avec le poids x3", count({ Gorilla = 3 }, "Gorilla") > count(nil, "Gorilla") * 1.3)
local planSame = true
for seg = 0, 99 do
	local a = Spawner.planSegment("Savanna", 99, seg, Animals, {}, nil)
	local b = Spawner.planSegment("Savanna", 99, seg, Animals, {}, { WeightMultipliers = nil, MaxWeight = 3 })
	if #a ~= #b then
		planSame = false
	else
		for i = 1, #a do
			if a[i].Species ~= b[i].Species or a[i].Lane ~= b[i].Lane or a[i].Dist ~= b[i].Dist then
				planSame = false
			end
		end
	end
end
check("non-regression : plan identique sans poids", planSame)

-- 3. variantes rares ----------------------------------------------------------------------------------------------------------
local cfg = GameConfig
local neutral = { RareMult = 1 }
local identical = true
for _, species in ipairs({ "Buffalo", "Zebra", "Tiger", "Lion", "Ostrich" }) do
	for seed = 1, 300 do
		local roll = Variants.roll(seed, seed % 17, seed % 5)
		local progress = (seed % 11) / 10
		local a = Variants.pick(species, roll, progress, { Buffalo_Dore = true }, cfg)
		local b = Variants.pick(species, roll, progress, { Buffalo_Dore = true }, cfg, nil)
		local c = Variants.pick(species, roll, progress, { Buffalo_Dore = true }, cfg, neutral)
		if a ~= b or a ~= c then
			identical = false
		end
	end
end
check("non-regression : pick sans avantage (nil ou RareMult=1) identique, RNG fixe", identical)
local sameOdds = true
local o1, o2 = Variants.odds("Buffalo", 0.4, nil, cfg), Variants.odds("Buffalo", 0.4, nil, cfg, neutral)
for id, p in pairs(o1) do
	if o2[id] ~= p then
		sameOdds = false
	end
end
check("non-regression : odds identiques", sameOdds)
check(
	"PerkRuntime.variantPerk : neutre = nil",
	PerkRuntime.variantPerk(perks.Zebra) == nil and PerkRuntime.variantPerk(nil) == nil
)

local function rareShare(odds)
	local total = 0
	for id, p in pairs(odds) do
		local v = Variants.ById[id]
		if v.Rarity == "Rare" or v.Rarity == "Epic" or v.Rarity == "Legendary" then
			total += p
		end
	end
	return total
end
local vp9 = PerkRuntime.variantPerk(PerkRuntime.fromState(stateWith({ Buffalo = 9 })).Buffalo)
check(
	"Buffle niveau 9 : RareMult 2 et variante rare en plus",
	vp9 ~= nil and vp9.RareMult == 2 and vp9.ExtraRareVariantId == "Buffalo_Dore"
)
local oBase, oPerk = Variants.odds("Buffalo", 0.3, nil, cfg), Variants.odds("Buffalo", 0.3, nil, cfg, vp9)
check("RareMult : la part des variantes rares monte", rareShare(oPerk) > rareShare(oBase))
check("variante rare designee plus probable", oPerk.Buffalo_Dore > oBase.Buffalo_Dore * 1.5)
local total = 0
for _, p in pairs(oPerk) do
	total += p
end
check("probabilites sommees = 1", math.abs(total - 1) < 1e-9)
check("les variantes communes restent possibles", oPerk.Buffalo_Base > 0.1)
-- RareMult seul : les non-rares ne bougent pas en poids absolu (donc baissent en part), la rare designee n'est pas doublee en plus
local rareOnly = Variants.odds("Buffalo", 0.3, nil, cfg, { RareMult = 2 })
check(
	"RareMult seul : variante Rare x2 en poids relatif (part < x2 car le total monte)",
	rareOnly.Buffalo_Sable > oBase.Buffalo_Sable and rareOnly.Buffalo_Sable < oBase.Buffalo_Sable * 2
)
-- variante rare en plus : meme sans l'avoir (non possedee) ; hostile : RareMult borne a 2
local wBig =
	Variants.weight(Variants.ById.Buffalo_Dore, 0.3, nil, cfg, { RareMult = 1e9, ExtraRareVariantId = "Buffalo_Dore" })
local wRef =
	Variants.weight(Variants.ById.Buffalo_Dore, 0.3, nil, cfg, { RareMult = 2, ExtraRareVariantId = "Buffalo_Dore" })
check("RareMult hostile borne a 2", wBig == wRef)
check(
	"variante non rare jamais boostee",
	Variants.weight(Variants.ById.Buffalo_Base, 0.3, nil, cfg, { RareMult = 2, ExtraRareVariantId = "Buffalo_Base" })
		== Variants.weight(Variants.ById.Buffalo_Base, 0.3, nil, cfg)
)
-- frequence mesuree avec des rolls
local hits, hitsBase = 0, 0
for seed = 1, 4000 do
	local roll = Variants.roll(seed, seed % 31, seed % 7)
	if Variants.pick("Buffalo", roll, 0.3, nil, cfg, vp9).Id == "Buffalo_Dore" then
		hits += 1
	end
	if Variants.pick("Buffalo", roll, 0.3, nil, cfg).Id == "Buffalo_Dore" then
		hitsBase += 1
	end
end
check("tirages : la variante rare designee sort nettement plus souvent", hits > hitsBase * 1.5)

-- 4. monture : colere et capacites -----------------------------------------------------------------------------------------------
local buf9 = PerkRuntime.fromState(stateWith({ Buffalo = 9 })).Buffalo
local baseBuf = Animals.Buffalo
local snapshot = { AngerTime = baseBuf.AngerTime, Value = baseBuf.Capacity.Value, Breaks = baseBuf.Breaks }
local effBuf = PerkRuntime.effectiveAnimal(baseBuf, buf9)
check(
	"Buffle niveau 9 : +3 s de colere (2 + 1)",
	effBuf.AngerTime == baseBuf.AngerTime + 3 and buf9.AngerBonusSeconds == 3
)
check(
	"copie de config par course : AnimalConfig.Animals intacte",
	baseBuf.AngerTime == snapshot.AngerTime
		and baseBuf.Capacity.Value == snapshot.Value
		and baseBuf.Breaks == snapshot.Breaks
		and effBuf ~= baseBuf
		and effBuf.Capacity ~= baseBuf.Capacity
)
check("sans avantage : meme table (comportement identique)", PerkRuntime.effectiveAnimal(baseBuf, nil) == baseBuf)
check("niveau 0 : meme table", PerkRuntime.effectiveAnimal(baseBuf, { Level = 0 }) == baseBuf)
-- temps avant la premiere SECOUSSE (colere pleine : la monture se secoue, la jauge repart de zero, aucune ejection)
local function tantrumTime(animal)
	local anger, t = 0, 0
	while t < 120 do
		t += 1 / 60
		local tantrum
		anger, tantrum = Rules.stepAnger(anger, 1 / 60, animal)
		if tantrum then
			return t, anger
		end
	end
	return t, anger
end
local tBase, aBase = tantrumTime(baseBuf)
local tPerk, aPerk = tantrumTime(effBuf)
check("la colere met plus longtemps a monter (~ +3 s / 0,75)", tPerk - tBase > 3.5 and tPerk - tBase < 4.5)
check("colere pleine : jauge remise a zero dans les deux cas (secousse, pas d'ejection)", aBase == 0 and aPerk == 0)
check("angerRatio : plus bas avec l'avantage", Rules.angerRatio(6, effBuf) < Rules.angerRatio(6, baseBuf))
check("AngerRateMult conserve", effBuf.AngerRateMult == baseBuf.AngerRateMult)
-- colere : bonus borne pour TOUTES les especes jouables et tous les niveaux
local angerOk, capsOk = true, true
for id, animal in pairs(Animals) do
	for level = 1, 9 do
		local e = PerkRuntime.fromState({ habitats = { [id] = { level = level } } })[id]
		local eff = PerkRuntime.effectiveAnimal(animal, e)
		if eff.AngerTime < animal.AngerTime or eff.AngerTime > animal.AngerTime + LIM.AngerBonusSeconds then
			angerOk = false
		end
		local c, c0 = eff.Capacity, animal.Capacity
		if c.Value < c0.Value or (c.Value > c0.Value and c.Value > CAPS[c.Kind]) or c.Kind ~= c0.Kind then
			capsOk = false
			print("capacite hors bornes : " .. id .. " niveau " .. level)
		end
		if (c.Duration or 0) > math.max(c0.Duration or 0, LIM.PowerDuration) then
			capsOk = false
		end
	end
end
check("toutes especes jouables x niveaux : AngerTime dans [base, base + 6]", angerOk)
check("toutes especes jouables x niveaux : capacite jamais diminuee, dans POWER_CAPS", capsOk)
-- pouvoirs
local zebra5 = PerkRuntime.effectiveAnimal(Animals.Zebra, PerkRuntime.fromState(stateWith({ Zebra = 5 })).Zebra)
check(
	"Zebre niveau 5 : vitesse laterale renforcee, <= 0,40",
	zebra5.Capacity.Value > Animals.Zebra.Capacity.Value and zebra5.Capacity.Value <= CAPS.LateralSpeed
)
check("capacityValue lit la capacite renforcee", Rules.capacityValue(zebra5, "LateralSpeed") == zebra5.Capacity.Value)
local giraffe5 = PerkRuntime.effectiveAnimal(Animals.Giraffe, PerkRuntime.fromState(stateWith({ Giraffe = 5 })).Giraffe)
check(
	"Girafe niveau 5 : saut plus haut",
	Rules.jumpPeak(giraffe5, cfg) > Rules.jumpPeak(Animals.Giraffe, cfg) and giraffe5.Capacity.Value <= CAPS.HighJump
)
local tiger5 = PerkRuntime.effectiveAnimal(Animals.Tiger, PerkRuntime.fromState(stateWith({ Tiger = 5 })).Tiger)
check(
	"Tigre niveau 5 : sprint plus fort et plus long (duree <= 8 s)",
	tiger5.Capacity.Value > Animals.Tiger.Capacity.Value
		and tiger5.Capacity.Duration > Animals.Tiger.Capacity.Duration
		and tiger5.Capacity.Duration <= LIM.PowerDuration
)
local hyena3 = PerkRuntime.effectiveAnimal(Animals.Hyena, PerkRuntime.fromState(stateWith({ Hyena = 3 })).Hyena)
check(
	"Hyene niveau 3 : chance de casse plus haute, <= 0,95",
	Rules.breakChance(hyena3) > Rules.breakChance(Animals.Hyena) and Rules.breakChance(hyena3) <= CAPS.BreakObstacle
)
-- coups / rochers : Breaks
local noBreak = { Speed = 30, AngerTime = 10, Breaks = nil, Capacity = { Kind = "LateralSpeed", Value = 0.1 } }
local punch = PerkRuntime.effectiveAnimal(noBreak, { Level = 3, BigPunch = true, AngerBonusSeconds = 0 })
check(
	"BigPunch : l'animal casse les obstacles",
	noBreak.Breaks == nil
		and punch.Breaks == true
		and Rules.resolveObstacle({ Breakable = true }, punch, 0.99) == "break"
)
local rocks = PerkRuntime.effectiveAnimal(Animals.Elephant, PerkRuntime.fromState(stateWith({ Elephant = 3 })).Elephant)
check(
	"SmashRocks : l'elephant casse les rochers avec la chance maximale",
	rocks.Breaks == true and Rules.breakChance(rocks) == CAPS.BreakWood
)
local gorilla = PerkRuntime.effectiveAnimal(Animals.Gorilla, PerkRuntime.fromState(stateWith({ Gorilla = 3 })).Gorilla)
check(
	"SmashObstacles / BigPunch : le gorille casse (chance au plafond)",
	gorilla.Breaks == true and Rules.breakChance(gorilla) == CAPS.BreakObstacle
)
check(
	"sans flag : Breaks inchange",
	PerkRuntime.effectiveAnimal(Animals.Zebra, PerkRuntime.fromState(stateWith({ Zebra = 3 })).Zebra).Breaks
		== Animals.Zebra.Breaks
)

-- 5. pieces : plafond, actions, chevauchee, caisses --------------------------------------------------------------------------------
local ledger = PerkRuntime.newLedger()
check("grant : montant normal", PerkRuntime.grant(ledger, 10) == 10 and ledger.Granted == 10)
check(
	"grant : valeurs invalides ignorees",
	PerkRuntime.grant(ledger, -5) == 0
		and PerkRuntime.grant(ledger, 0 / 0) == 0
		and PerkRuntime.grant(ledger, math.huge) == 0
		and ledger.Granted == 10
)
local total2 = 10
for _ = 1, 1000 do
	total2 += PerkRuntime.grant(ledger, 100)
end
check(
	"grant : plafond Economy.MaxCoinsPerRun par course",
	total2 == Economy.CONFIG.MaxCoinsPerRun
		and ledger.Granted == Economy.CONFIG.MaxCoinsPerRun
		and PerkRuntime.grant(ledger, 1) == 0
)
check("le plafond de course est celui d'Economy", PerkRuntime.MAX_COINS_PER_RUN == Economy.CONFIG.MaxCoinsPerRun)
check("grant : une autre course repart de zero", PerkRuntime.grant(PerkRuntime.newLedger(), 5) == 5)
local zeb7 = PerkRuntime.fromState(stateWith({ Zebra = 7 })).Zebra
check(
	"action : Zebre niveau 7 = pieces au changement de couloir",
	zeb7.CoinBonusAction == "Strafe"
		and PerkRuntime.actionCoins(zeb7, "Strafe") == zeb7.CoinBonusValue
		and zeb7.CoinBonusValue >= 1
)
check(
	"action : autre action = 0, sans avantage = 0",
	PerkRuntime.actionCoins(zeb7, "Jump") == 0
		and PerkRuntime.actionCoins(nil, "Strafe") == 0
		and PerkRuntime.actionCoins(zebra5 and {}, "Strafe") == 0
)
check(
	"action : valeur bornee a LIMITS.CoinBonusValue",
	PerkRuntime.actionCoins({ CoinBonusAction = "Jump", CoinBonusValue = 1e9 }, "Jump") == LIM.CoinBonusValue
)
local hy9 = PerkRuntime.fromState(stateWith({ Hyena = 9 })).Hyena
check(
	"chevauchee : Hyene niveau 9 (sans variante rare) = pieces bonus",
	PerkRuntime.rideBonus(hy9) == hy9.CoinBonusPerRide and hy9.CoinBonusPerRide > 0 and PerkRuntime.rideBonus(nil) == 0
)
check("chevauchee : bornee a 100", PerkRuntime.rideBonus({ CoinBonusPerRide = 1e9 }) == LIM.CoinBonusPerRide)
local vul3 = PerkRuntime.fromState(stateWith({ Vulture = 3 })).Vulture
check("caisses : Vautour niveau 3 = x5", vul3.CrateMult == 5)
check(
	"caisses : pieces en plus = (x - 1) x multiplicateur de base",
	math.abs(PerkRuntime.crateExtra(vul3, 1) - 4) < 1e-9
		and PerkRuntime.crateExtra(nil, 1) == 0
		and PerkRuntime.crateExtra({ CrateMult = 1e9 }, 1) == LIM.CrateMult - 1
)
local act = PerkRuntime.newActionState()
check(
	"anti-rafale : une action par intervalle",
	PerkRuntime.actionReady(act, "Jump", 1)
		and not PerkRuntime.actionReady(act, "Jump", 1.2)
		and PerkRuntime.actionReady(act, "Jump", 1.6)
)
check(
	"anti-rafale : actions independantes, TopSpeed 1 s",
	PerkRuntime.actionReady(act, "Strafe", 1.2)
		and PerkRuntime.actionReady(act, "TopSpeed", 2)
		and not PerkRuntime.actionReady(act, "TopSpeed", 2.9)
		and PerkRuntime.actionReady(act, "TopSpeed", 3.1)
)
check(
	"vitesse max : seuil 98 %",
	PerkRuntime.atTopSpeed(79, 80) and not PerkRuntime.atTopSpeed(70, 80) and not PerkRuntime.atTopSpeed(10, 0)
)
check(
	"couloirs : 6 couloirs bornes",
	PerkRuntime.laneOf(-100, cfg) == 1
		and PerkRuntime.laneOf(100, cfg) == 6
		and PerkRuntime.laneOf(0, cfg) == 4
		and PerkRuntime.laneOf(0 / 0, cfg) == 4
)

-- 6. charge, aimant, vol, lasso -----------------------------------------------------------------------------------------------------
check(
	"charge : Buffle niveau 3 = 2 s",
	PerkRuntime.chargeDuration(PerkRuntime.fromState(stateWith({ Buffalo = 3 })).Buffalo) == 2
)
check(
	"charge : niveau 5 = x2 (4 s, plafond)",
	PerkRuntime.chargeDuration(PerkRuntime.fromState(stateWith({ Buffalo = 5 })).Buffalo) == 4
)
check(
	"charge : niveau 2 ou autre espece = aucune",
	PerkRuntime.chargeDuration(PerkRuntime.fromState(stateWith({ Buffalo = 2 })).Buffalo) == nil
		and PerkRuntime.chargeDuration(zeb7) == nil
		and PerkRuntime.chargeDuration(nil) == nil
)
check(
	"charge : duree bornee meme hostile",
	PerkRuntime.chargeDuration({ ChargeOnLand = true, ChargeDurationMult = 1e9 }) <= PerkRuntime.CHARGE_MAX_SECONDS
)
local buf1 = PerkRuntime.fromState(stateWith({ Buffalo = 1 })).Buffalo
check("aimant : Buffle niveau 1", buf1.AirMagnet == true)
local m = PerkRuntime.MAGNET
local x = 10
for _ = 1, 600 do
	x = PerkRuntime.magnetX(x, 10, -20, 20, 1 / 60, GameConfig.FieldHalf)
end
check(
	"aimant : derive vers le cavalier mais jamais au-dela de MaxDrift",
	x < 10 and x >= 10 - m.MaxDrift - 1e-9 and math.abs(x - (10 - m.MaxDrift)) < 1e-9
)
check(
	"aimant : vitesse bornee",
	math.abs(PerkRuntime.magnetX(0, 0, 100, 0, 1, 27.5) - m.Speed) < 1e-9
		and math.abs(PerkRuntime.magnetX(0, 0, 100, 0, 0.1, 27.5) - 0.8) < 1e-9
)
check("aimant : hors portee (profondeur) aucun mouvement", PerkRuntime.magnetX(5, 5, 20, m.Range + 1, 1, 27.5) == 5)
check(
	"aimant : reste dans le terrain",
	PerkRuntime.magnetX(27, 27, 100, 0, 5, 27.5) <= 27.5 and PerkRuntime.magnetX(-27, -27, -100, 0, 5, 27.5) >= -27.5
)
check(
	"aimant : entrees invalides sans plantage",
	PerkRuntime.magnetX(5, 5, 0 / 0, 0, 1, 27.5) == 5 and PerkRuntime.magnetX(5, 5, 10, 0, -3, 27.5) == 5
)

local ostrich6 = PerkRuntime.fromState(stateWith({ Ostrich = 6 })).Ostrich
local gor6 = PerkRuntime.fromState(stateWith({ Gorilla = 6 })).Gorilla
-- IMPL-HABITATS-NIVEAUX : le niveau 6 suit la FAMILLE ; le Rhinoceros (grand herbivore) prend l'aimant en l'air, le lasso
-- par espece passe aux grands felins (Tigre, Rare) : meme controle sur une espece de la famille concernee
local rhino6 = PerkRuntime.fromState(stateWith({ Tiger = 6 })).Tiger
local o = PerkRuntime.leapOpts(ostrich6)
check("saut plus loin : Autruche niveau 6 = x1,3", o ~= nil and o.DistanceMult == 1.3 and o.RangeMult == 1)
local og = PerkRuntime.leapOpts(gor6)
check("lasso en l'air : Gorille niveau 6 = cercle x1,5", og ~= nil and og.RangeMult == 1.5)
check(
	"lasso sur espece cible : Tigre niveau 6 = portee par espece, pas de cercle global",
	PerkRuntime.leapOpts(rhino6) == nil and PerkRuntime.targetRangeMults({ Tiger = rhino6 }).Tiger == 1.25
)
check(
	"lasso par espece : le Gorille (en l'air) n'y figure pas",
	PerkRuntime.targetRangeMults({ Gorilla = gor6 }) == nil
)
check(
	"sans avantage : pas d'options de vol",
	PerkRuntime.leapOpts(nil) == nil and PerkRuntime.leapOpts(zeb7) == nil and PerkRuntime.targetRangeMults({}) == nil
)
-- Flight : DistanceMult / RangeMult / portee par espece, bornes, non-regression
local start = { X = 0, Z = 0, Y = 5, Speed = 40, Distance = 100 }
local f0, f1 = Flight.new(start, cfg), Flight.new(start, cfg, nil)
check(
	"non-regression : Flight.new sans options identique",
	f0.Duration == f1.Duration and f0.Radius == f1.Radius and f0.Peak == f1.Peak
)
local fl = Flight.new(start, cfg, o)
check(
	"Flight : saut plus long (duree x1,3), cercle inchange",
	math.abs(fl.Duration - f0.Duration * 1.3) < 1e-9 and fl.Radius == f0.Radius
)
local flg = Flight.new(start, cfg, og)
check("Flight : cercle x1,5", math.abs(flg.Radius - f0.Radius * 1.5) < 1e-9 and flg.Duration == f0.Duration)
local flh = Flight.new(start, cfg, { DistanceMult = 1e9, RangeMult = 1e9 })
check(
	"Flight : options hostiles bornees a 1,5",
	math.abs(flh.Duration - f0.Duration * 1.5) < 1e-9 and math.abs(flh.Radius - f0.Radius * 1.5) < 1e-9
)
local flbad = Flight.new(start, cfg, { DistanceMult = 0 / 0, RangeMult = -3 })
check("Flight : options invalides ignorees", flbad.Duration == f0.Duration and flbad.Radius == f0.Radius)
local specs = { { Name = "Rhino", X = 20, Z = 0 }, { Name = "Zebra", X = -20, Z = 0 } }
check("pickTarget : sans portee etendue, cible hors du cercle", Flight.pickTarget(0, 0, specs, 15) == nil)
local picked = Flight.pickTarget(0, 0, specs, 15, { Rhino = 1.5 })
check("pickTarget : portee etendue pour l'espece Rhino seulement", picked ~= nil and picked.Name == "Rhino")
check(
	"pickTarget : multiplicateur hostile borne a 1,5",
	Flight.pickTarget(0, 0, { { Name = "Rhino", X = 40, Z = 0 } }, 15, { Rhino = 1e9 }) == nil
)

-- MANGER (Lion) : eligibilite, contact, plafonds, anti-rafale ------------------------------------------------------------------
do
	local pl3 = PerkRuntime.fromState(stateWith({ Lion = 3 })).Lion
	local pl5 = PerkRuntime.fromState(stateWith({ Lion = 5 })).Lion
	local pl2 = PerkRuntime.fromState(stateWith({ Lion = 2 })).Lion
	local pl9 = PerkRuntime.fromState(stateWith({ Lion = 9 })).Lion
	check("manger : rien au niveau 2 ni sans perk", PerkRuntime.eatRule(pl2) == nil and PerkRuntime.eatRule(nil) == nil)
	check(
		"manger : niveau 3 = meme espece seulement",
		PerkRuntime.eatRule(pl3).Same and not PerkRuntime.eatRule(pl3).Any
	)
	check("manger : niveau 5 = n'importe quoi", PerkRuntime.eatRule(pl5).Any == true)
	local cfg = GameConfig
	local lion = { Name = "Lion", X = 1, Z = -100, Taken = false }
	local zebra = { Name = "Zebra", X = 1, Z = -100, Taken = false }
	check("contact : lion mange lion (niv. 3)", PerkRuntime.eatContact(pl3, "Lion", lion, 0, -102, cfg))
	check("contact : niv. 3 ne mange pas un zebre", not PerkRuntime.eatContact(pl3, "Lion", zebra, 0, -102, cfg))
	check("contact : niv. 5 mange un zebre", PerkRuntime.eatContact(pl5, "Lion", zebra, 0, -102, cfg))
	check("contact : niv. 3 sur une autre monture : rien", not PerkRuntime.eatContact(pl3, "Zebra", lion, 0, -102, cfg))
	check(
		"contact : animal pris ignore",
		not PerkRuntime.eatContact(pl5, "Lion", { Name = "Zebra", X = 1, Z = -100, Taken = true }, 0, -102, cfg)
	)
	check("contact : trop loin en Z", not PerkRuntime.eatContact(pl5, "Lion", zebra, 0, -120, cfg))
	check(
		"contact : autre couloir",
		not PerkRuntime.eatContact(pl5, "Lion", { Name = "Zebra", X = 12, Z = -100 }, 0, -100, cfg)
	)
	check(
		"contact : hostile (NaN, nil, sans nom)",
		not PerkRuntime.eatContact(pl5, "Lion", { Name = "Zebra", X = 0 / 0, Z = 0 }, 0, 0, cfg)
			and not PerkRuntime.eatContact(pl5, "Lion", nil, 0, 0, cfg)
			and not PerkRuntime.eatContact(pl5, "Lion", { X = 0, Z = 0 }, 0, 0, cfg)
	)
	local st = PerkRuntime.newEatState()
	check(
		"anti-rafale : 1er repas ok, 2e a 0,2 s refuse, 3e a 0,5 s ok",
		PerkRuntime.tryEat(st, 1) and not PerkRuntime.tryEat(st, 1.2) and PerkRuntime.tryEat(st, 1.5)
	)
	local n = 0
	for i = 1, 200 do
		if PerkRuntime.tryEat(st, 10 + i) then
			n += 1
		end
	end
	check(
		"plafond par course : " .. PerkRuntime.EAT.MaxPerRun,
		st.Count == PerkRuntime.EAT.MaxPerRun and not PerkRuntime.tryEat(st, 1e6)
	)
	check("tryEat : horloge invalide refusee", not PerkRuntime.tryEat(PerkRuntime.newEatState(), 0 / 0))
	check(
		"colere reculee, jamais sous 0",
		PerkRuntime.angerAfterEat(10, pl5) == 8
			and PerkRuntime.angerAfterEat(1, pl9) == 0
			and PerkRuntime.angerAfterEat(0 / 0, pl9) == 0
	)
	check(
		"colere : sans perk inchangee",
		PerkRuntime.angerAfterEat(5, nil) == 5 and PerkRuntime.angerAfterEat(5, {}) == 5
	)
	do
		-- manger repousse la prochaine SECOUSSE (colere pleine) : jamais une fin de course
		local lion = Animals.Lion or baseBuf
		local function nextTantrum(eatAt)
			local anger, t = 0, 0
			while t < 120 do
				t += 1 / 60
				if eatAt and math.abs(t - eatAt) < 0.5 / 60 then
					anger = PerkRuntime.angerAfterEat(anger, pl5)
				end
				local fired
				anger, fired = Rules.stepAnger(anger, 1 / 60, lion)
				if fired then
					return t
				end
			end
			return t
		end
		local plain, fed = nextTantrum(nil), nextTantrum(lion.AngerTime * 0.5)
		check(
			"manger : la prochaine secousse arrive plus tard (~ AngerOnEatSeconds / AngerRateMult)",
			fed - plain > 1.5 and fed - plain < 2 / (lion.AngerRateMult or 1) + 0.1
		)
	end
	check(
		"pieces : action Eat > 0 pour le niveau 7, plafond du registre respecte",
		PerkRuntime.actionCoins(PerkRuntime.fromState(stateWith({ Lion = 7 })).Lion, "Eat") > 0
	)
	local ledger = PerkRuntime.newLedger()
	local total = 0
	for _ = 1, PerkRuntime.EAT.MaxPerRun * 100 do
		total += PerkRuntime.grant(ledger, 10)
	end
	check("pieces de repas plafonnees par course", total == Economy.CONFIG.MaxCoinsPerRun)
	local hostile = PerkRuntime.sanitize("Lion", { EatAnything = "oui", EatSameSpecies = 1, AngerOnEatSeconds = 1e9 })
	check(
		"sanitize : booleens stricts et colere bornee",
		hostile.EatAnything == false
			and hostile.EatSameSpecies == false
			and hostile.AngerOnEatSeconds == LIM.AngerOnEatSeconds
	)
	check(
		"non-regression : espece sans Eat (Zebra niv. 9)",
		PerkRuntime.eatRule(PerkRuntime.fromState(stateWith({ Zebra = 9 })).Zebra) == nil
	)
end

print(("habitatruntime : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
