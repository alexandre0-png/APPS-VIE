-- Tests Lune du lot V5 « animaux de base » (ART BIBLE V3) : manifest, limites AssetGauge, nommage Nom__RRGGBB, pieces
-- minimales du rig (classees par AnimGroups contre l'archetype d'AnimProfiles), palettes de variantes VISIBLES et
-- recoloration par piece (VariantPalette), ids approuves branches dans Assets.lua, dos mesure coherent avec SeatPose.
-- Sans Roblox : le rendu reel des FBX et le rig Motor6D restent a verifier en Studio.
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local AssetGauge = require("../src/ReplicatedStorage/WildRush/AssetGauge")
local AnimGroups = require("../src/ReplicatedStorage/WildRush/AnimGroups")
local AnimProfiles = require("../src/ReplicatedStorage/WildRush/AnimProfiles")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local VariantPalette = require("../src/ReplicatedStorage/WildRush/VariantPalette")
local SeatPose = require("../src/ReplicatedStorage/WildRush/SeatPose")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DIR = "art/out/animaux_base"
local SPECIES = {
	animal_buffalo = "Buffalo",
	animal_zebra = "Zebra",
	animal_elephant = "Elephant",
	animal_giraffe = "Giraffe",
	animal_lion = "Lion",
	animal_rhino = "Rhino",
	animal_hippo = "Hippo",
	animal_ostrich = "Ostrich",
	animal_crocodile = "Crocodile",
	animal_gorilla = "Gorilla",
	animal_tiger = "Tiger",
}
-- groupes exiges en plus du corps, de la tete et des jambes de l'archetype
local EXTRA = {
	Zebra = { "Neck", "Tail", "EarL", "EarR" },
	Giraffe = { "Neck", "Tail", "EarL", "EarR" },
	Buffalo = { "Tail", "EarL", "EarR" },
	Elephant = { "Trunk", "Tail", "EarL", "EarR" },
	Lion = { "Tail", "EarL", "EarR" },
	Tiger = { "Tail", "EarL", "EarR" },
	Rhino = { "Tail", "EarL", "EarR" },
	Hippo = { "Tail", "Jaw", "EarL", "EarR" },
	Ostrich = { "Neck", "Tail", "WingL", "WingR" },
	Crocodile = { "Tail", "Jaw" },
	Gorilla = { "ArmL", "ArmR", "EarL", "EarR" },
}

local okMan, raw = pcall(fs.readFile, DIR .. "/manifest_animaux_base.json")
check("manifest_animaux_base.json lisible", okMan)
if not okMan then
	process.exit(1)
end
local man = serde.decode("json", raw)
local okIds, rawIds = pcall(fs.readFile, DIR .. "/ids_animaux_base.json")
check("ids_animaux_base.json lisible", okIds)
local ids = okIds and serde.decode("json", rawIds) or {}

local function dist(a: string, b: string): number
	local r1, g1, b1 = VariantPalette.rgb(a)
	local r2, g2, b2 = VariantPalette.rgb(b)
	return math.sqrt((r1 - r2) ^ 2 + (g1 - g2) ^ 2 + (b1 - b2) ^ 2)
end

for id, species in pairs(SPECIES) do
	local m = man[id]
	check(id .. " : present dans le manifest", m ~= nil)
	if not m then
		continue
	end
	local fam = AssetGauge.Families.Animal
	check(string.format("%s : %d pieces <= %d", id, m.parts, fam.MaxParts), m.parts >= 1 and m.parts <= fam.MaxParts)
	check(string.format("%s : %d triangles <= 3500", id, m.tris), m.tris <= 3500)
	check(
		id .. " : pieds a z = 0, centre en x = y = 0",
		math.abs(m.min[3]) < 1e-3 and math.abs(m.min[1] + m.max[1]) < 1e-2
	)
	check(
		id .. " : avant vers -Y (tete a y < 0)",
		(function()
			for _, p in ipairs(m.pieces) do
				if p[1] == "Tete" then
					return p[3] < 0
				end
			end
			return false
		end)()
	)
	-- longueur a la hauteur de jeu (gabarit AssetGauge : <= 11,5 studs)
	local h = Assets.AnimalHeight[species]
	local len = (m.max[2] - m.min[2]) / m.height
	check(
		string.format("%s : longueur %.1f <= 11,5 a la hauteur de jeu", id, len * (h or 0)),
		h ~= nil and len * h <= 11.5 + 0.05
	)
	-- nommage et classement
	local groups, badName, onBody = {}, {}, {}
	for _, p in ipairs(m.pieces) do
		local name, x, y, hex = p[1], p[2], p[3], p[4]
		if not (type(hex) == "string" and string.match(hex, "^%x%x%x%x%x%x$")) or string.find(name, "__", 1, true) then
			table.insert(badName, name)
		end
		local g = AnimGroups.classify(name .. "__" .. hex, x, y, species)
		groups[g] = (groups[g] or 0) + 1
		local n = string.lower(name)
		if
			g == "Body"
			and (
				string.find(n, "oeil", 1, true)
				or string.find(n, "pupille", 1, true)
				or string.find(n, "reflet", 1, true)
				or string.find(n, "bec", 1, true)
				or string.find(n, "museau", 1, true)
			)
		then
			table.insert(onBody, name)
		end
	end
	check(id .. " : noms Nom__RRGGBB (" .. table.concat(badName, ",") .. ")", #badName == 0)
	check(id .. " : rien du visage sur le corps (" .. table.concat(onBody, ",") .. ")", #onBody == 0)
	local prof = AnimProfiles.Species[species]
	local arch = prof and AnimProfiles.Archetypes[prof.Arch]
	check(id .. " : profil d'animation", arch ~= nil)
	if arch then
		local missing = {}
		for _, g in ipairs({ "Body", "Head" }) do
			if not groups[g] then
				table.insert(missing, g)
			end
		end
		for g in pairs(arch.offs) do
			if string.sub(g, 1, 3) == "Leg" and not groups[g] then
				table.insert(missing, g)
			end
		end
		for _, g in ipairs(EXTRA[species]) do
			if not groups[g] then
				table.insert(missing, g)
			end
		end
		check(id .. " : pieces minimales du rig (" .. table.concat(missing, ",") .. ")", #missing == 0)
		local extraLegs = {}
		for g in pairs(groups) do
			if string.sub(g, 1, 3) == "Leg" and arch.offs[g] == nil then
				table.insert(extraLegs, g)
			end
		end
		check(id .. " : aucune jambe hors archetype (" .. table.concat(extraLegs, ",") .. ")", #extraLegs == 0)
		check(id .. " : bras seulement pour le primate", (groups.ArmL == nil) or prof.Arch == "Primate")
		check(id .. " : ailes => reglage d'aile", (groups.WingL == nil) or (prof.wing or 0) > 0)
		check(id .. " : cou => reglage de cou ou cou rigide", groups.Neck == nil or (prof.neck or 0) >= 0)
	end
	-- dos mesure (haut de la piece Corps) coherent avec SeatPose (ecart <= 0,1 de la hauteur, plafond 0,9)
	-- palettes : une par variante de Variants.lua, chacune visible (couleur du corps eloignee de la base)
	-- grandes surfaces : corps + motif principal (rayures, taches, criniere, bosse, dos argente)
	local corpsHex
	local big = {}
	local BIG = { Corps = true, Rayure = true, Tache = true, Criniere = true, Bosse = true, Dos = true }
	for _, p in ipairs(m.pieces) do
		if p[1] == "Corps" then
			corpsHex = p[4]
		end
		if BIG[p[1]] then
			big[p[4]] = true
		end
	end
	check(id .. " : piece Corps", corpsHex ~= nil)
	local list = Variants.List[species]
	local pal = m.palettes or {}
	local missingPal, faint = {}, {}
	for _, v in ipairs(list) do
		local mp = pal[v.Key]
		if not mp then
			table.insert(missingPal, v.Key)
		elseif v.Key ~= "Base" and corpsHex then
			local d = 0
			for hex in pairs(big) do
				d = math.max(d, dist(VariantPalette.colorFor(species, v.Key, hex) or hex, hex))
			end
			local need = (v.Rarity == "Common" or v.Rarity == "Uncommon") and 20 or 45
			if d < need then
				table.insert(faint, string.format("%s %.0f", v.Key, d))
			end
		end
	end
	check(id .. " : palette pour chaque variante (" .. table.concat(missingPal, ",") .. ")", #missingPal == 0)
	-- v7 : chaque variante (hors Base) recolore au moins une piece REELLE du modele (couleur presente dans le manifest)
	local present = {}
	for _, p in ipairs(m.pieces) do
		present[p[4]] = true
	end
	local idle = {}
	for _, v in ipairs(list) do
		if v.Key ~= "Base" then
			local n = 0
			for hex in pairs(present) do
				if VariantPalette.colorFor(species, v.Key, hex) then
					n += 1
				end
			end
			if n < 1 then
				table.insert(idle, v.Key)
			end
		end
	end
	check(id .. " : chaque variante recolore >= 1 piece (" .. table.concat(idle, ",") .. ")", #idle == 0)
	check(id .. " : variantes visibles (corps recolore) : " .. table.concat(faint, ", "), #faint == 0)
	-- VariantPalettes.lua = manifest (genere par tools/blender/gen_variant_palettes.py)
	local same = true
	for key, mp in pairs(pal) do
		for a, b in pairs(mp) do
			local want = (a ~= b) and b or nil
			if VariantPalette.colorFor(species, key, a) ~= want then
				same = false
			end
		end
	end
	check(id .. " : VariantPalettes.lua a jour avec le manifest", same and VariantPalette.hasSpecies(species))
	-- id approuve branche ; ancien id garde
	local rec = ids[id]
	check(
		id .. " : Assets.Animals = id Approved de ids_animaux_base.json",
		rec ~= nil and rec.moderation == "Approved" and tonumber(rec.assetId) == Assets.Animals[species]
	)
	check(
		id .. " : ancien id dans Assets.Legacy",
		type(Assets.Legacy[species]) == "number" and Assets.Legacy[species] ~= Assets.Animals[species]
	)
end

-- dos mesure : haut de la piece Corps du modele (boite des pieces : centre seulement dans le manifest -> on prend la
-- fraction declaree et on verifie qu'elle reste sous le sommet et au-dessus de la mi-hauteur)
for _, species in ipairs({ "Giraffe", "Zebra", "Lion", "Rhino", "Hippo", "Crocodile", "Elephant", "Ostrich" }) do
	local f = SeatPose.fraction(species)
	check(species .. " : fraction de dos V5 dans [0,45 ; 0,9]", f >= 0.45 and f <= 0.9)
end
-- retours 2 (S8) : le manifest mesure le dos (champ back = haut de la piece Corps / hauteur) ; SeatPose le suit a 0,05 pres
-- (plafond 0,9)
for id, species in pairs(SPECIES) do
	local m = man[id]
	if m then
		check(id .. " : dos mesure (back) dans le manifest", type(m.back) == "number")
		if type(m.back) == "number" then
			local want = math.min(m.back, 0.9)
			local f = SeatPose.fraction(species)
			check(string.format("%s : SeatPose %.2f ~ dos mesure %.2f", species, f, want), math.abs(f - want) <= 0.05)
		end
	end
end

-- VariantPalette.apply sur un faux modele : recolore les pieces de la palette, ignore les autres, idempotent
local function part(name)
	return {
		Name = name,
		IsA = function(_, c)
			return c == "BasePart"
		end,
	}
end
local parts = {
	part("Corps__6E5038"),
	part("Bosse__5C4230"),
	part("Pupille__1B1712"),
	part("CorneG__DCCFB4"),
	part("Truc"),
}
local model = {
	GetDescendants = function()
		return parts
	end,
}
local function fromRGB(r, g, b)
	return { r, g, b }
end
check("matches : modele V5 reconnu", VariantPalette.matches(model, "Buffalo"))
check("matches : ancien modele non reconnu (repli Highlight)", not VariantPalette.matches({
	GetDescendants = function()
		return { part("Corps__694E37") }
	end,
}, "Buffalo"))
local n = VariantPalette.apply(model, "Buffalo", "Soleil", fromRGB)
check("apply Soleil : corps, bosse et cornes recolores (" .. n .. ")", n == 3)
check("apply : la pupille garde sa couleur", parts[3].Color == nil)
check("apply : cornes dorees (Legendary)", parts[4].Color and parts[4].Color[1] == 242 and parts[4].Color[2] == 196)
local c1 = parts[1].Color
VariantPalette.apply(model, "Buffalo", "Soleil", fromRGB)
check("apply idempotent (couleur relue dans le nom)", parts[1].Color[1] == c1[1] and parts[1].Color[3] == c1[3])
check("apply Base : aucune piece changee", VariantPalette.apply(model, "Buffalo", "Base", fromRGB) == 0)
check("apply espece sans palette : 0", VariantPalette.apply(model, "Leopard", "Base", fromRGB) == 0)
local noir = VariantPalette.colorFor("Buffalo", "Nocturne", "6E5038")
check("buffle Nocturne = variante noire (corps tres sombre)", noir ~= nil and dist(noir, "000000") < 90)

-- branchement serveur : la teinte a 18 % n'est plus le seul signe de variante
local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
local track = fs.readFile("src/ServerScriptService/Services/Track.lua")
local loader = fs.readFile("src/ServerScriptService/Services/AssetLoader.lua")
-- retour v95 R9 : point d'entree unique AssetLoader.applyVariant (palette V5 par piece, sinon generique / repli)
check(
	"applyVariant : VariantPalette.recolor (palette par piece puis repli) + markVariant",
	loader:find("VariantPalette.recolor, model, species, variant, Color3.fromRGB", 1, true) ~= nil
		and loader:find("AssetLoader.markVariant, model, variant", 1, true) ~= nil
)
check(
	"monture : variante appliquee par AssetLoader.applyVariant",
	server:find("AssetLoader.applyVariant, approved, name, variant", 1, true) ~= nil
)
check(
	"sauvages : variante appliquee par AssetLoader.applyVariant (Track.addAnimal)",
	track:find("AssetLoader.applyVariant, approved, a.Name, variant", 1, true) ~= nil
)

print(string.format("art_animaux_base : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
