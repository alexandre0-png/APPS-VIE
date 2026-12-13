-- Tests Lune des variantes : donnees, poids selon la progression, bonus des variantes possedees, tirage, deblocage du boss.
local process = require("@lune/process")
local cfg = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- Especes a variante de base seule : les 5 de la Savane v4 + les 17 des iles de course (Jungle, Desert, Canyon violet, Neige).
local BASE_ONLY = {}
for _, id in ipairs({
	"Ostrich",
	"Vulture",
	"Leopard",
	"Hyena",
	"Cheetah",
	"Hippo",
	"Jaguar",
	"Parrot",
	"Boar",
	"Toucan",
	"Anaconda",
	"Fennec",
	"Jackal",
	"Falcon",
	"Oryx",
	"Puma",
	"Bat",
	"Monitor",
	"SnowPanther",
	"Mouflon",
	"Marmot",
	"Ptarmigan",
	-- lot 3 « iles » : les 31 especes originelles des iles 3 a 5 entrent avec leur seule entree de base
	"Goat",
	"Llama",
	"Fox",
	"Wolf",
	"Yak",
	"Moose",
	"Bear",
	"Lynx",
	"Eagle",
	"Seal",
	"ArcticFox",
	"Reindeer",
	"Hare",
	"KingPenguin",
	"Walrus",
	"MuskOx",
	"EmperorPenguin",
	"SnowOwl",
	"PolarBear",
	"Deer",
	"Tortoise",
	"Minotaur",
	"Hydra",
	"Horse",
	"Monkey",
	"Rooster",
	"Crane",
	"Pangolin",
	"Panda",
	"Kirin",
	"ChineseDragon",
	-- atelier felins : especes du lot « animaux autres » entrees au catalogue (variante de base seule)
	"Flamingo",
	"Bison",
	"Camel",
}) do
	BASE_ONLY[id] = true
end

-- donnees : 8 especes de AnimalConfig, 9 variantes chacune, une seule Base Common, noms uniques, couleurs valides
local names, ids, ok = {}, {}, true
for species in pairs(AnimalConfig.Animals) do
	local list = Variants.List[species]
	local baseOnly = BASE_ONLY[species] == true
	if not list or #list ~= (baseOnly and 1 or 9) then
		ok = false
		continue
	end
	check(species .. " : premiere variante = Base commune", list[1].Key == "Base" and list[1].Rarity == "Common")
	local counts = {}
	for _, v in ipairs(list) do
		counts[v.Rarity] = (counts[v.Rarity] or 0) + 1
		if names[v.Name] or ids[v.Id] then
			ok = false
		end
		names[v.Name], ids[v.Id] = true, true
		for _, c in ipairs({ v.Colors.Main, v.Colors.Dark, v.Colors.Light }) do
			for i = 1, 3 do
				if type(c[i]) ~= "number" or c[i] < 0 or c[i] > 255 then
					ok = false
				end
			end
		end
		if not cfg.Variants.RarityBase[v.Rarity] then
			ok = false
		end
	end
	if not baseOnly then
		check(
			species .. " : repartition 1/2/3/2/1",
			counts.Common == 1
				and counts.Uncommon == 2
				and counts.Rare == 3
				and counts.Epic == 2
				and counts.Legendary == 1
		)
	end
end
check("9 especes x 9 variantes, noms et ids uniques, couleurs valides", ok)
check("Variants.Species couvre AnimalConfig (65 especes : 31 + 31 des iles 3 a 5 + 3)", #Variants.Species == 65)
check(
	"get : id inconnu / non texte",
	Variants.get("Dragon_Base") == nil
		and Variants.get(42) == nil
		and Variants.get("Buffalo_Dore").Name == "Buffle Doré"
)

-- poids : au depart les communes dominent ; la progression favorise les rares ; plafonnee
local function share(species, rarity, progress, owned)
	local odds = Variants.odds(species, progress, owned, cfg)
	local s = 0
	for _, v in ipairs(Variants.List[species]) do
		if v.Rarity == rarity then
			s += odds[v.Id]
		end
	end
	return s
end
local base0, base1 = share("Buffalo", "Common", 0), share("Buffalo", "Common", 1)
check("depart : la variante commune domine (> 40 %)", base0 > 0.4)
check("progression : part des communes baisse", base1 < base0)
check(
	"progression : part des legendaires augmente (x2 au moins, gains V2)",
	share("Buffalo", "Legendary", 1) > share("Buffalo", "Legendary", 0) * 2
)
check(
	"progression : part des epiques augmente (x1,5 au moins, gains V2)",
	share("Buffalo", "Epic", 1) > share("Buffalo", "Epic", 0) * 1.5
)
local total = 0
for _, p in pairs(Variants.odds("Zebra", 0.5, nil, cfg)) do
	total += p
end
check("probabilites : somme = 1", math.abs(total - 1) < 1e-9)
check("progression bornee a [0,1]", Variants.progress(1e9, 1e9, cfg) == 1 and Variants.progress(-5, -5, cfg) == 0)
check(
	"progression : le record compte pour une part",
	Variants.progress(0, 4000, cfg) == 4000 * cfg.Variants.ProgressCarry / cfg.Variants.RampDistance
)

-- variantes deja possedees : proposees plus souvent
local owned = { Buffalo_Dore = true }
local without = Variants.odds("Buffalo", 0.3, nil, cfg).Buffalo_Dore
local with = Variants.odds("Buffalo", 0.3, owned, cfg).Buffalo_Dore
check("variante possedee : jamais sur-proposee (OwnedBoost = 1, V2)", with >= without and with <= without * 1.01)

-- tirage : deterministe, couvre les extremes, frequences conformes aux probabilites
check(
	"tirage : roll 0 = premiere variante, roll ~1 = derniere",
	Variants.pick("Tiger", 0, 0, nil, cfg).Key == "Base" and Variants.pick("Tiger", 0.9999999, 0, nil, cfg) ~= nil
)
check(
	"tirage : roll hors bornes tolere",
	Variants.pick("Tiger", -3, 0, nil, cfg) ~= nil and Variants.pick("Tiger", 9, 0, nil, cfg) ~= nil
)
check("tirage : espece inconnue = nil", Variants.pick("Dragon", 0.5, 0, nil, cfg) == nil)
check(
	"roll deterministe",
	Variants.roll(7, 3, 2) == Variants.roll(7, 3, 2) and Variants.roll(7, 3, 2) ~= Variants.roll(7, 3, 3)
)
for _, progress in ipairs({ 0, 1 }) do
	local counts, n = {}, 20000
	for i = 1, n do
		local v = Variants.pick("Buffalo", Variants.roll(99, i, 1), progress, nil, cfg)
		counts[v.Id] = (counts[v.Id] or 0) + 1
	end
	local odds = Variants.odds("Buffalo", progress, nil, cfg)
	local good = true
	for id, p in pairs(odds) do
		if math.abs((counts[id] or 0) / n - p) > 0.02 then
			good = false
		end
	end
	check("frequences observees ~ probabilites (progression " .. progress .. ")", good)
end
local legendarySeen = 0
for i = 1, 20000 do
	if Variants.pick("Buffalo", Variants.roll(5, i, 2), 1, nil, cfg).Rarity == "Legendary" then
		legendarySeen += 1
	end
end
check("legendaire possible en fin de progression (" .. legendarySeen .. "/20000)", legendarySeen > 100)

-- boss : 6 variantes sur 9
check("boss : besoin de 7 sur 9", Variants.bossNeeded("Buffalo", cfg) == 7)
local ownedList = { "Buffalo_Base", "Buffalo_Cendre", "Buffalo_Roux", "Buffalo_Dore", "Buffalo_Nocturne" }
check("boss : 5 variantes = verrouille", not Variants.bossUnlocked(ownedList, "Buffalo", cfg))
table.insert(ownedList, "Buffalo_Sable")
check("boss : 6 variantes = verrouille (7 requises)", not Variants.bossUnlocked(ownedList, "Buffalo", cfg))
table.insert(ownedList, "Buffalo_Braise")
check("boss : 7 variantes = debloque", Variants.bossUnlocked(ownedList, "Buffalo", cfg))
check(
	"boss : variantes d'une autre espece ne comptent pas",
	not Variants.bossUnlocked(
		{ "Zebra_Base", "Zebra_Brun", "Zebra_Gris", "Zebra_Royal", "Zebra_Menthe", "Zebra_Corail" },
		"Buffalo",
		cfg
	)
)
check(
	"boss : doublons et ids inconnus ignores",
	not Variants.bossUnlocked(
		{ "Buffalo_Base", "Buffalo_Base", "Buffalo_Base", "X", 5, "Buffalo_Dore", "Buffalo_Sable", "Buffalo_Roux" },
		"Buffalo",
		cfg
	)
)
check(
	"boss : liste nil/vide tolere",
	not Variants.bossUnlocked(nil, "Buffalo", cfg) and not Variants.bossUnlocked({}, "Buffalo", cfg)
)

print(string.format("variants : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
