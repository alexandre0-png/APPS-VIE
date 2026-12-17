-- Lot ART BIBLE V3 « animaux autres » : manifeste, limites AssetGauge, nommage Nom__RRGGBB, pieces minimales du rig,
-- ids de Assets.lua presents dans ids_animaux_autres.json avec « Approved », archetype volant du vautour.
-- Lancer : lune run tests/art_animaux_autres.luau (depuis jeu-2-rodeo/)
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local AssetGauge = require("../src/ReplicatedStorage/WildRush/AssetGauge")
local AnimGroups = require("../src/ReplicatedStorage/WildRush/AnimGroups")
local AnimProfiles = require("../src/ReplicatedStorage/WildRush/AnimProfiles")

local passed, failed = 0, 0
local function check(name: string, ok: boolean)
	if ok then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DIR = "art/out/animaux_autres"
local manifest = serde.decode("json", fs.readFile(DIR .. "/manifest_animaux_autres.json"))
local ids = serde.decode("json", fs.readFile(DIR .. "/ids_animaux_autres.json"))

-- modele -> espece (cle de Assets.Animals) ; ambient_bird -> Assets.Ambient.Bird
local SPECIES = {
	animal_panda = "Panda",
	animal_wolf = "Wolf",
	animal_fox = "Fox",
	animal_vulture = "Vulture",
	animal_oryx = "Oryx",
	animal_bison = "Bison",
	animal_kingpenguin = "KingPenguin",
	animal_emperorpenguin = "EmperorPenguin",
	animal_flamingo = "Flamingo",
	animal_polarbear = "PolarBear",
	animal_bear = "Bear",
	animal_camel = "Camel",
	animal_goat = "Goat",
	animal_mouflon = "Mouflon",
	animal_reindeer = "Reindeer",
	animal_deer = "Deer",
	animal_moose = "Moose",
	animal_yak = "Yak",
	animal_monkey = "Monkey",
	animal_eagle = "Eagle",
	animal_jaguar = "Jaguar",
	animal_lynx = "Lynx",
	animal_llama = "Llama",
	animal_boar = "Boar",
	animal_parrot = "Parrot",
	animal_toucan = "Toucan",
	animal_anaconda = "Anaconda",
}

local fam = AssetGauge.Families.Animal
local nModels = 0
for model, species in pairs(SPECIES) do
	local m = manifest[model]
	check(model .. " : present dans le manifeste", m ~= nil)
	if not m then
		continue
	end
	nModels += 1
	check(model .. " : <= 80 pieces", m.parts <= fam.MaxParts)
	check(model .. " : <= 3500 triangles", m.tris <= 3500)
	check(model .. " : liste des pieces = nombre de pieces", #m.pieces == m.parts)
	local groups = {}
	local badName = {}
	local biped = AnimGroups.Biped[species] == true
	for _, piece in ipairs(m.pieces) do
		if not piece:match("^[%w_]+__%x%x%x%x%x%x$") then
			table.insert(badName, piece)
		end
		-- cote : suffixe _G = +X (gauche), _D = -X
		local base = piece:match("^(.-)__") or piece
		local x = (base:match("G$") or base:match("G_")) and 0.3
			or ((base:match("D$") or base:match("D_")) and -0.3 or 0)
		local z = piece:match("Av") and -0.3 or 0.3
		groups[AnimGroups.classify(piece, x, z, species)] = true
	end
	check(model .. " : noms Nom__RRGGBB (" .. table.concat(badName, ",") .. ")", #badName == 0)
	check(model .. " : groupe Body", groups.Body == true)
	check(model .. " : groupe Head", groups.Head == true)
	if species ~= "Anaconda" then
		if biped then
			check(model .. " : jambes LegL/LegR", groups.LegL == true and groups.LegR == true)
		else
			check(
				model .. " : 4 pattes",
				groups.LegFL == true and groups.LegFR == true and groups.LegBL == true and groups.LegBR == true
			)
		end
		check(model .. " : queue", groups.Tail == true)
	else
		check("anaconda : cou et queue animables", groups.Neck == true and groups.Tail == true)
	end
	if (AnimProfiles.Species[species] or {}).wing then
		check(model .. " : ailes WingL/WingR", groups.WingL == true and groups.WingR == true)
	end
	-- longueur a la hauteur de jeu (hauteur normalisee a 1)
	local h = Assets.AnimalHeight[species]
	check(model .. " : hauteur de jeu definie (>= 2,8)", type(h) == "number" and h >= Assets.MinAnimalHeight)
	if h then
		local len = (m.max[2] - m.min[2]) / m.height
		local wid = (m.max[1] - m.min[1]) / m.height
		local f = AssetGauge.fitFactor("Animal", { X = wid, Y = 1, Z = len }, { Target = h })
		check(
			string.format("%s : longueur <= 11,5 apres gabarit (%.1f)", model, math.max(len, wid) * f),
			math.max(len, wid) * f <= fam.MaxLen + 1e-6
		)
		check(string.format("%s : hauteur reelle >= 2,8 (%.2f)", model, f), f >= Assets.MinAnimalHeight - 1e-6)
	end
	-- palettes de variantes fournies (au moins Base + 2)
	check(model .. " : palettes de variantes", type(m.variants) == "table" and #m.variants >= 3)
	-- v7 : chaque variante (hors Base) recolore au moins une piece reelle du modele (table recolor hexBase -> hexVariante)
	local idle = {}
	for i, v in ipairs(m.variants or {}) do
		if i > 1 then
			local n = 0
			for _, piece in ipairs(m.pieces) do
				local hex = piece:match("__(%x%x%x%x%x%x)$")
				local to = hex and v.recolor and v.recolor[hex]
				if to and to ~= hex then
					n += 1
				end
			end
			if n < 1 then
				table.insert(idle, tostring(v.key))
			end
		end
	end
	check(model .. " : chaque variante recolore >= 1 piece (" .. table.concat(idle, ",") .. ")", #idle == 0)
	-- id branche = id Approved du lot
	local entry = ids[model]
	check(model .. " : Approved", entry ~= nil and entry.moderation == "Approved")
	if entry then
		check(model .. " : Assets.Animals branche", Assets.Animals[species] == tonumber(entry.assetId))
	end
end
check("27 modeles d'animaux dans le lot", nModels == 27)

-- Oiseau d'ambiance : decor <= 8 pieces, branche si approuve
local bird = manifest.ambient_bird
check(
	"oiseau d'ambiance : <= 8 pieces (famille Decor)",
	bird ~= nil and bird.parts <= AssetGauge.Families.Decor.MaxParts
)
local be = ids.ambient_bird
check(
	"oiseau d'ambiance : Assets.Ambient.Bird = id Approved",
	be ~= nil and be.moderation == "Approved" and Assets.Ambient and Assets.Ambient.Bird == tonumber(be.assetId)
)

-- Anciens ids conserves pour revenir en arriere
check("Assets.Legacy present", type(Assets.Legacy) == "table" and Assets.Legacy.Panda ~= nil)
for species, old in pairs(Assets.Legacy or {}) do
	check("legacy " .. species .. " : ancien id different du nouveau", Assets.Animals[species] ~= old)
end

-- Archetype volant : le vautour bat des ailes meme a l'arret (en l'air), pattes repliees, oscillation tete/queue
local idle1 = AnimProfiles.pose("Vulture", "idle", 0, 0, 0)
local idle2 = AnimProfiles.pose("Vulture", "idle", 0.15, 0, 0)
check(
	"vautour volant : ailes en mouvement au repos",
	idle1.WingL and idle2.WingL and math.abs(idle1.WingL.rz - idle2.WingL.rz) > 0.2
)
check(
	"vautour volant : ailes symetriques",
	idle1.WingL and idle1.WingR and math.abs(idle1.WingL.rz + idle1.WingR.rz) < 1e-9
)
check("vautour volant : pattes repliees", idle1.LegL and idle1.LegL.rx < -0.3)
local run = AnimProfiles.pose("Vulture", "run", 0.3, 1, 0)
check("vautour volant : pas de foulee en course", run.LegL and math.abs(run.LegL.rx + 0.5) < 1e-9)
local eagle = AnimProfiles.pose("Eagle", "idle", 0.1, 0, 0)
check("aigle (non volant) : ailes presque immobiles au repos", eagle.WingL == nil or math.abs(eagle.WingL.rz) < 0.15)

print(string.format("art_animaux_autres : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
