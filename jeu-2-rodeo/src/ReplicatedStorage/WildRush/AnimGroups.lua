-- AnimGroups : regroupe les pieces d'un modele Blender par membre animable, a partir du nom (+ position locale).
-- Convention : les noms des scripts Blender (blender/make_*.py) restent en francais sans accent (Corps, PatteAvG, Queue, Tete...).
-- Cote : gauche = +X (convention des scripts Blender). Avant = -Z (Roblox).
-- Module pur (aucune dependance) : classify(nom, x, z, espece) -> nom de groupe.
local AnimGroups = {}

AnimGroups.Groups = {
	"Body",
	"Neck",
	"Head",
	"Jaw",
	"EarL",
	"EarR",
	"Tail",
	"Trunk",
	"LegFL",
	"LegFR",
	"LegBL",
	"LegBR",
	"LegL",
	"LegR",
	"ArmL",
	"ArmR",
	"WingL",
	"WingR",
}

-- Parent articulaire de chaque groupe (le parent est present dans le modele, sinon on remonte : voir AnimGroups.parentOf).
AnimGroups.Parent = {
	Neck = "Body",
	Head = "Neck",
	Jaw = "Head",
	EarL = "Head",
	EarR = "Head",
	Tail = "Body",
	Trunk = "Head",
	LegFL = "Body",
	LegFR = "Body",
	LegBL = "Body",
	LegBR = "Body",
	LegL = "Body",
	LegR = "Body",
	ArmL = "Body",
	ArmR = "Body",
	WingL = "Body",
	WingR = "Body",
}

-- Especes bipedes : jambes sans avant/arriere.
-- (oiseaux, pingouins, primates : archetypes Bird, Flyer, Primate ; verifie par tests/animrig.luau).
local BIPED = {
	Ostrich = true,
	Vulture = true,
	Gorilla = true,
	-- iles 1 et 2
	Parrot = true,
	Toucan = true,
	Falcon = true,
	Bat = true,
	Ptarmigan = true,
	-- iles 3 a 5
	Eagle = true,
	SnowOwl = true,
	KingPenguin = true,
	EmperorPenguin = true,
	Rooster = true,
	Crane = true,
	Minotaur = true,
	Monkey = true,
	Flamingo = true, -- lot « animaux autres » (hors catalogue)
}
AnimGroups.Biped = BIPED
-- Especes dont la crinieres suit le cou.
local NECK_MANE = { Giraffe = true, Zebra = true, Horse = true }
-- Exceptions par espece (noms reels des modeles voxel v1, verifies contre blender/make_*_v1.py par tests/animrig.luau) :
-- sous-chaine du nom -> groupe ; « Wing » recoit le cote. Boar : crinieres sur le dos, pas sur la tete ; Hippo : bosses des
-- yeux ; Falcon : moustaches sur la face ; Bat : « Bras » est l'os de l'aile (sinon un bras fige sous l'aile qui bat).
AnimGroups.Override = {
	Boar = { crin = "Body" },
	Hippo = { bosse = "Head" },
	Falcon = { moustache = "Head" },
	Bat = { bras = "Wing" },
}

local function has(s: string, ...: string): boolean
	for _, p in ipairs({ ... }) do
		if string.find(s, p, 1, true) then
			return true
		end
	end
	return false
end

-- name : nom de la piece (avec ou sans __RRGGBB) ; x, z : position locale du centre (X gauche, -Z avant) ; species : Id de l'espece.
-- Nom sans « __RRGGBB » ni doublon Blender « .001 » (meme regle que PartColor.baseName).
local function baseName(name: string): string
	local base = string.match(name, "^(.-)__%x%x%x%x%x%x") or name
	return (string.gsub(base, "%.%d+$", ""))
end

function AnimGroups.classify(name: string, x: number?, z: number?, species: string?): string
	local n = string.lower(baseName(name))
	local side = (x or 0) >= 0 and "L" or "R"
	local over = species and AnimGroups.Override[species]
	if over then
		for key, group in pairs(over) do
			if string.find(n, key, 1, true) then
				return group == "Wing" and ("Wing" .. side) or group
			end
		end
	end
	-- Marquages peints (taches, rayures) : suivent le corps, sauf ceux du cou et des pattes.
	if (has(n, "tache", "rayure")) and not has(n, "cou", "patte") then
		return "Body"
	end
	if
		has(n, "patte", "pied", "sabot", "cuisse", "jambe", "orteil", "serre", "patin", "ongle", "nageoire", "griffe")
	then
		if species and BIPED[species] then
			return "Leg" .. side
		end
		local front
		if string.find(n, "av", 1, true) then
			front = true
		elseif string.find(n, "ar", 1, true) then
			front = false
		else
			front = (z or 0) < 0
		end
		return "Leg" .. (front and "F" or "B") .. side
	end
	if has(n, "bras", "poing") then
		return "Arm" .. side
	end
	if has(n, "queue") then
		return "Tail"
	end
	if has(n, "trompe") then
		return "Trunk"
	end
	if has(n, "machoire") then
		return "Jaw"
	end
	if has(n, "oreille") then
		return "Ear" .. side
	end
	if has(n, "aile", "penne") then
		return "Wing" .. side
	end
	if has(n, "cou") and not has(n, "couvert") then
		return "Neck"
	end
	if has(n, "crin") then
		return (species and NECK_MANE[species]) and "Neck" or "Head"
	end
	if
		has(
			n,
			"tete",
			"museau",
			"oeil",
			"pupille",
			"sourcil",
			"corne",
			"ossicone",
			"narine",
			"front",
			"nez",
			"menton",
			"joue",
			"bec",
			"barbe",
			"meche",
			"larme",
			"cicatrice",
			"dent",
			"arcade",
			"toupet",
			"defense",
			"crete",
			"visage",
			"levre",
			"casque",
			"calotte",
			"huppe",
			"groin",
			"langue",
			"gorge",
			"masque",
			"croc",
			"reflet" -- V5 : reflet blanc des yeux
		)
	then
		return "Head"
	end
	return "Body"
end

-- Groupe parent effectif : remonte la chaine jusqu'a un groupe present (sinon Body).
function AnimGroups.parentOf(group: string, present: { [string]: boolean }): string
	local p = AnimGroups.Parent[group]
	while p and p ~= "Body" and not present[p] do
		p = AnimGroups.Parent[p]
	end
	return p or "Body"
end

return AnimGroups
