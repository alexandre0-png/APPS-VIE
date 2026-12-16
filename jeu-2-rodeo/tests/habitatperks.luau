-- Tests Lune : HabitatPerks (9 niveaux d'habitat pour les 117 especes, textes, effets cumules, bornes anti-abus,
-- textes reformules des 6 especes a exceptions, niveaux fixes 4 / 8 / 9).
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local Dex = require("../src/ReplicatedStorage/WildRush/Dex")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local Perks = require("../src/ReplicatedStorage/WildRush/HabitatPerks")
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

check("MAX_LEVEL identique a Habitats", Perks.MAX_LEVEL == Habitats.MAX_LEVEL and Perks.MAX_LEVEL == 9)
check("117 especes", #ZooData.Species == 117 and #Dex.Species == 117)

-- LES 9 NIVEAUX POUR CHAQUE ESPECE -------------------------------------------------------------------------------
local lim = Perks.LIMITS
local structure, texts, bounds, fixed, monotone, accords = true, true, true, true, true, true
for _, sp in ipairs(ZooData.Species) do
	local id = sp.Id
	local list = Perks.levels(id)
	if not list or #list ~= 9 then
		structure = false
		print("pas 9 niveaux : " .. id)
		continue
	end
	local slots = {}
	for l, e in ipairs(list) do
		if e.Level ~= l or type(e.Slot) ~= "string" or e.Slot == "" or type(e.Effects) ~= "table" then
			structure = false
			print("entree invalide : " .. id .. " niv. " .. l)
		end
		if type(e.Text) ~= "string" or #e.Text < 8 or string.find(e.Text, "nil", 1, true) then
			texts = false
			print("texte invalide : " .. id .. " niv. " .. l .. " : " .. tostring(e.Text))
		end
		if string.find(e.Text, "{", 1, true) or string.find(e.Text, "%d", 1, true) then
			texts = false
			print("gabarit non resolu : " .. id .. " niv. " .. l .. " : " .. e.Text)
		end
		if
			string.find(e.Text, "un nouveau [aeiouéèêhAEIOUÉ]")
			or string.find(e.Text, "de [aeiouéèêAEIOUÉ]%a+s ")
		then
			accords = false
			print("elision manquante : " .. id .. " : " .. e.Text)
		end
		slots[l] = e.Slot
	end
	-- niveaux fixes : meme Slot et meme structure d'effet pour toutes les especes
	if list[4].Slot ~= "Tickets" or list[4].Effects.TicketMult ~= 1.5 then
		fixed = false
		print("niveau 4 non fixe : " .. id)
	end
	if list[8].Slot ~= "RareMult" or list[8].Effects.RareMult ~= 2 then
		fixed = false
		print("niveau 8 non fixe : " .. id)
	end
	local rare = Perks.firstRareVariant(id)
	if rare then
		if
			list[9].Slot ~= "RareVariant"
			or list[9].Effects.ExtraRareVariants ~= 1
			or list[9].Effects.ExtraRareVariantId ~= rare
		then
			fixed = false
			print("niveau 9 (variante rare) : " .. id)
		end
		local v = Variants.ById[rare]
		if not v or v.Species ~= id then
			fixed = false
		end
	elseif not (list[9].Effects.CoinBonusPerRide and list[9].Effects.CoinBonusPerRide > 0) then
		fixed = false
		print("niveau 9 sans variante rare : bonus de pieces attendu : " .. id)
	end
	-- cumul : valeurs bornees et jamais en baisse d'un niveau a l'autre
	local prev
	for l = 0, 9 do
		local e = Perks.effectsAt(id, l)
		if
			e.SpawnMult < 1
			or e.SpawnMult > lim.SpawnMult
			or e.AngerBonusSeconds < 0
			or e.AngerBonusSeconds > lim.AngerBonusSeconds
			or e.TicketMult < 1
			or e.TicketMult > lim.TicketMult
			or e.RareMult < 1
			or e.RareMult > lim.RareMult
			or e.CrateMult < 1
			or e.CrateMult > lim.CrateMult
			or e.CoinBonusValue < 0
			or e.CoinBonusValue > lim.CoinBonusValue
			or e.CoinBonusPerRide > lim.CoinBonusPerRide
			or e.LassoRangeMult > lim.LassoRangeMult
			or e.JumpDistanceMult > lim.JumpDistanceMult
			or e.ChargeDurationMult > lim.ChargeDurationMult
			or e.WaterSpeedBonus > lim.WaterSpeedBonus
			or e.PowerTier < 0
			or e.PowerTier > 2
			or (e.PowerDuration and e.PowerDuration > lim.PowerDuration)
			or (e.PowerKind and Perks.POWER_CAPS[e.PowerKind] and e.PowerValue > Perks.POWER_CAPS[e.PowerKind] + 1e-9)
		then
			bounds = false
			print("borne depassee : " .. id .. " niv. " .. l)
		end
		if
			prev
			and (
				e.AngerBonusSeconds < prev.AngerBonusSeconds
				or e.TicketMult < prev.TicketMult
				or e.RareMult < prev.RareMult
				or e.PowerValue < prev.PowerValue - 1e-9
				or e.SpawnMult < prev.SpawnMult
			)
		then
			monotone = false
			print("effets en baisse : " .. id .. " niv. " .. l)
		end
		prev = e
	end
end
check("9 entrees { Level, Slot, Text, Effects } pour les 117 especes", structure)
check("textes non vides, sans gabarit non resolu, pour les 117 especes", texts)
check("elisions correctes (nouvel / d')", accords)
check("niveaux fixes 4 (+50 % billets), 8 (rares x2), 9 (variante rare ou pieces)", fixed)
check("effets cumules bornes (SpawnMult <= 3, colere <= 6 s, billets 1,5, rares x2...) sur 117 especes", bounds)
check("effets cumules jamais en baisse", monotone)

-- REGLES GENERIQUES ------------------------------------------------------------------------------------------
local function eff(id, l)
	return Perks.levels(id)[l].Effects
end
check("Lv1 Common/Uncommon x3 (Zebra, Giraffe)", eff("Zebra", 1).SpawnMult == 3 and eff("Giraffe", 1).SpawnMult == 3)
check("Lv1 Rare et plus x2 (Leopard, Tiger)", eff("Leopard", 1).SpawnMult == 2)
check(
	"Lv2 colere +2 s (Commun) / +1 s (Rare+)",
	eff("Zebra", 2).AngerBonusSeconds == 2 and eff("Leopard", 2).AngerBonusSeconds == 1
)
check(
	"Lv3/Lv5 derives de la capacite (Giraffe HighJump)",
	eff("Giraffe", 3).PowerKind == "HighJump"
		and eff("Giraffe", 5).PowerValue > eff("Giraffe", 3).PowerValue
		and eff("Giraffe", 3).PowerTier == 1
		and eff("Giraffe", 5).PowerTier == 2
)
check(
	"Lv5 allonge la duree (Tiger LeapSprint)",
	eff("Tiger", 5).PowerDuration ~= nil
		and eff("Tiger", 5).PowerDuration >= eff("Tiger", 3).PowerDuration
		and eff("Tiger", 5).PowerDuration <= lim.PowerDuration
)
check(
	"repli sans capacite : caisses (Kangaroo)",
	eff("Kangaroo", 3).PowerKind == "CrateMult"
		and eff("Kangaroo", 3).CrateMult == 2
		and eff("Kangaroo", 5).CrateMult == 3
)
-- lot 3 « iles » : l'Aigle est entre au catalogue de course (capacite HighJump) : son action suit sa capacite (Jump) ;
-- le repli par groupe (Flying -> Dive) est verifie sur une espece volante encore hors catalogue (Pteranodon).
check(
	"Lv7 action par capacite / groupe",
	eff("Giraffe", 7).CoinBonusAction == "Jump"
		and eff("Kangaroo", 7).CoinBonusAction == "Hop"
		and eff("Eagle", 7).CoinBonusAction == "Jump"
		and eff("Pteranodon", 7).CoinBonusAction == "Hop" -- IMPL-HABITATS-NIVEAUX : le pique n'existe pas en course
)
check(
	"Lv9 espece a variante unique : pieces a la place",
	eff("Hyena", 9).CoinBonusPerRide > 0 and eff("Hyena", 9).ExtraRareVariantId == nil
)
check("Lv9 Buffalo : variante rare supplementaire", eff("Buffalo", 9).ExtraRareVariantId == "Buffalo_Dore")
local zeroE = Perks.effectsAt("Zebra", 0)
check(
	"niveau 0 : effets neutres",
	zeroE.SpawnMult == 1 and zeroE.TicketMult == 1 and zeroE.AngerBonusSeconds == 0 and zeroE.PowerTier == 0
)
local c9 = Perks.effectsAt("Buffalo", 9)
check(
	"cumul Buffalo niv. 9 : colere 3 s, billets 1,5, rares x2, charge, ruades",
	c9.AngerBonusSeconds == 3
		and c9.TicketMult == 1.5
		and c9.RareMult == 2
		and c9.ChargeOnLand
		and c9.ChargeDurationMult == 2
		and c9.AirMagnet
		and c9.CoinBonusAction == "Buck"
)
check("cumul : SpawnMult de Lv1 conserve jusqu'au niv. 9 (Zebra)", Perks.effectsAt("Zebra", 9).SpawnMult == 3)
check(
	"effectsAt/levels/describe : entrees invalides",
	Perks.levels("Dragonne") == nil
		and Perks.levels(nil) == nil
		and Perks.effectsAt("Zebra", 0 / 0) == nil
		and Perks.effectsAt("Dragonne", 3) == nil
		and Perks.describe("Zebra", 0) == nil
		and Perks.describe("Zebra", 10) == nil
)
check(
	"effectsAt borne le niveau (99 = 9, -4 = 0)",
	Perks.effectsAt("Zebra", 99).Level == 9 and Perks.effectsAt("Zebra", -4).Level == 0
)
local d = Perks.describe("Zebra", 4)
check(
	"describe : Level, Slot, Text, Effects, Cumulative, Fixed",
	d.Level == 4
		and d.Slot == "Tickets"
		and d.Text:find("50 %%") ~= nil
		and d.Effects.TicketMult == 1.5
		and d.Cumulative.Level == 4
		and d.Fixed == true
)

-- LES 5 ESPECES DES CAPTURES : TEXTES EXACTS ------------------------------------------------------------------
local function texts5(id)
	local t = {}
	for l, e in ipairs(Perks.levels(id)) do
		t[l] = e.Text
	end
	return t
end
local function same(id, expect)
	local t = texts5(id)
	for l, text in pairs(expect) do
		if t[l] ~= text then
			print(id .. " niv. " .. l .. " : attendu [" .. text .. "] obtenu [" .. tostring(t[l]) .. "]")
			return false
		end
	end
	return true
end
-- IMPL-HABITATS-NIVEAUX (conformite) : les textes ne reprennent plus ceux du jeu de reference ; ils sont reformules avec
-- nos mots (meme sens). Controle exact conserve sur les nouveaux textes ; les effets controles plus bas sont inchanges, sauf
-- Vautour 2 (lasso au lieu des perchoirs), Vautour 5 (vol plane branche), Elephant 5 (charge au lieu d'une immunite),
-- Vautour / Elephant 6 (avantage de famille) et Vautour 7 (action « saut » declenchee par le serveur).
check(
	"Buffle : textes reformules",
	same("Buffalo", {
		[1] = "En plein saut, les buffles sauvages glissent vers ton lasso",
		[2] = "Tu tiens 2 secondes de plus sur un buffle avant sa colère",
		[3] = "Quand tu atterris sur un buffle, il fonce tout droit et balaie ce qui se trouve devant lui",
		[4] = "Les buffles rapportent 50 % de billets en plus au zoo",
		[5] = "La charge du buffle dure deux fois plus longtemps",
		[7] = "Gagne des pièces bonus en faisant des ruades",
		[8] = "Les buffles rares apparaissent 2x plus souvent",
		[9] = "Fait apparaître un nouveau buffle rare en course",
	})
)
check(
	"Vautour : textes reformules",
	same("Vulture", {
		[1] = "Les vautours apparaissent 2x plus souvent en course",
		[2] = "Ton lasso attrape les vautours en vol de plus loin (×1,2)",
		[3] = "En selle sur un vautour, chaque caisse rapporte 5x plus",
		[4] = "Les vautours rapportent 50 % de billets en plus au zoo",
		[5] = "Quand tu t’élances d’un vautour, ton vol plané dure 15 % de plus",
		[6] = "Tes sauts depuis un vautour portent plus loin (×1,25)",
		[7] = "Gagne des pièces bonus en sautant depuis son dos",
		[8] = "Les vautours rares apparaissent 2x plus souvent",
		[9] = "Fait apparaître un nouveau vautour rare en course",
	})
)
check(
	"Éléphant : textes reformules",
	same("Elephant", {
		[1] = "Les éléphants apparaissent 2x plus souvent en course",
		[2] = "Tu tiens 1 seconde de plus sur un éléphant avant sa colère",
		[3] = "Les éléphants réduisent les rochers en miettes",
		[4] = "Les éléphants rapportent 50 % de billets en plus au zoo",
		[5] = "Quand tu atterris sur un éléphant, il charge un court instant et écarte animaux et obstacles",
		[6] = "En plein saut, les éléphants sauvages glissent vers ton lasso",
		[7] = "Gagne des pièces bonus en pulvérisant des obstacles",
		[8] = "Les éléphants rares apparaissent 2x plus souvent",
		[9] = "Fait apparaître un nouvel éléphant rare en course",
	})
)
check(
	"Gorille : textes reformules",
	same("Gorilla", {
		[1] = "Les gorilles apparaissent 3x plus souvent en course",
		[2] = "Un coup de poing du gorille brise les obstacles fragiles",
		[3] = "Le gorille frappe encore plus fort",
		[4] = "Les gorilles rapportent 50 % de billets en plus au zoo",
		[5] = "Tu tiens 2 secondes de plus sur un gorille avant sa colère",
		[6] = "Après un saut depuis un gorille, ton lasso s’élargit (×1,5)",
		[7] = "Chaque coup du gorille rapporte des pièces",
		[8] = "Les gorilles rares apparaissent 2x plus souvent",
		[9] = "Fait apparaître un nouveau gorille rare en course",
	})
)
check(
	"Autruche : textes reformules (5 : frolement pardonne, jamais une immunite)",
	same("Ostrich", {
		[1] = "Les autruches apparaissent 3x plus souvent en course",
		[2] = "Tu tiens 2 secondes de plus sur une autruche avant sa colère",
		[3] = "En selle sur une autruche, chaque caisse rapporte 3x plus",
		[4] = "Les autruches rapportent 50 % de billets en plus au zoo",
		[5] = "À pleine vitesse sur une autruche, un simple frôlement est pardonné (un choc franc reste mortel)",
		[6] = "Tes sauts depuis une autruche portent plus loin (×1,3)",
		[7] = "Gagne des pièces bonus en te déplaçant à la vitesse max",
		[8] = "Les autruches rares apparaissent 2x plus souvent",
		[9] = "Fait apparaître une nouvelle autruche rare en course",
	})
)
check(
	"Autruche niv. 5 : jamais la contrainte negative d'origine",
	not texts5("Ostrich")[5]:find("éjecteront") and eff("Ostrich", 5).SafeCollision == true
)
check(
	"5 especes : exceptions declarees",
	Perks.Exceptions.Buffalo
		and Perks.Exceptions.Vulture
		and Perks.Exceptions.Elephant
		and Perks.Exceptions.Gorilla
		and Perks.Exceptions.Ostrich
)
check(
	"Buffle niv. 1 : pas de multiplicateur de frequence (aimant)",
	eff("Buffalo", 1).SpawnMult == nil
		and eff("Buffalo", 1).AirMagnet == true
		and Perks.effectsAt("Buffalo", 1).SpawnMult == 1
)
check(
	"Vautour caisses x5, Autruche caisses x3",
	Perks.effectsAt("Vulture", 3).CrateMult == 5 and Perks.effectsAt("Ostrich", 3).CrateMult == 3
)

-- LION : regles exactes de la capture « Habitat des Lion » -------------------------------------------------------
check(
	"Lion : textes reformules",
	same("Lion", {
		[1] = "Les lions apparaissent 3x plus souvent en course",
		[2] = "Chaque animal dévoré calme le lion plus longtemps",
		[3] = "Le lion peut dévorer les autres lions",
		[4] = "Les lions rapportent 50 % de billets en plus au zoo",
		[5] = "Le lion peut dévorer n’importe quel animal",
		[6] = "Les repas calment le lion encore plus longtemps",
		[7] = "Gagne des pièces bonus en mangeant d’autres animaux",
	})
)
check("Lion : pas la faute de gabarit « dans lions »", not texts5("Lion")[7]:find("dans lions", 1, true))
check("Lion : exception declaree", Perks.Exceptions.Lion == true)
local l = {}
for i = 0, 9 do
	l[i] = Perks.effectsAt("Lion", i)
end
check(
	"Lion : effets cumules par niveau",
	l[1].SpawnMult == 3
		and l[1].AngerOnEatSeconds == 0
		and l[2].AngerOnEatSeconds == 2
		and not l[2].EatSameSpecies
		and l[3].EatSameSpecies == true
		and not l[3].EatAnything
		and l[4].TicketMult == 1.5
		and l[5].EatAnything == true
		and l[5].EatSameSpecies == true
		and l[5].AngerOnEatSeconds == 2
		and l[6].AngerOnEatSeconds == 4
		and l[7].CoinBonusAction == "Eat"
		and l[7].CoinBonusValue > 0
		and l[7].CoinBonusValue <= lim.CoinBonusValue
		and l[9].EatAnything == true
		and l[9].AngerOnEatSeconds <= lim.AngerOnEatSeconds
)
check(
	"Lion : plus de colere classique ni de pouvoir de capacite",
	l[9].AngerBonusSeconds == 0 and l[9].PowerKind == "EatAnything"
)
local zn = Perks.effectsAt("Zebra", 9)
check(
	"autres especes : valeurs neutres de MANGER",
	zn.EatSameSpecies == false and zn.EatAnything == false and zn.AngerOnEatSeconds == 0
)
check("niveau 0 : MANGER neutre", l[0].EatSameSpecies == false and l[0].AngerOnEatSeconds == 0)

-- NOMS : accords ----------------------------------------------------------------------------------------------------
local f = Perks.nameForms("Elephant")
check(
	"nameForms Elephant",
	f.Singular == "éléphant"
		and f.Plural == "éléphants"
		and f.De == "d’éléphants"
		and f.Un == "un éléphant"
		and f.Feminine == false
)
f = Perks.nameForms("Ostrich")
check("nameForms Ostrich (feminin)", f.Un == "une autruche" and f.Il == "elle" and f.Feminine)
check(
	"pluriels composes",
	Perks.nameForms("Bat").Plural == "chauves-souris"
		and Perks.nameForms("Horse").Plural == "chevaux"
		and Perks.nameForms("SnowOwl").De == "de harfangs des neiges"
		and Perks.nameForms("Hyena").De == "d’hyènes"
)

print(("habitatperks : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
