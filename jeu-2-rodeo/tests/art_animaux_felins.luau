-- Lot ART BIBLE V3 « animaux felins » (Leopard, Hyene, Guepard) : manifeste, limites AssetGauge, nommage Nom__RRGGBB,
-- pieces minimales du rig, ids de Assets.lua presents dans ids_animaux_felins.json avec « Approved », anciens ids v4 dans
-- Assets.Legacy, palettes (manifest = VariantPalettes.lua, cles = Variants.lua), dos mesure = SeatPose.
-- Lancer : lune run tests/art_animaux_felins.luau (depuis jeu-2-rodeo/)
local fs = require("@lune/fs")
local serde = require("@lune/serde")
local process = require("@lune/process")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local AssetGauge = require("../src/ReplicatedStorage/WildRush/AssetGauge")
local AnimGroups = require("../src/ReplicatedStorage/WildRush/AnimGroups")
local AnimProfiles = require("../src/ReplicatedStorage/WildRush/AnimProfiles")
local SeatPose = require("../src/ReplicatedStorage/WildRush/SeatPose")
local Variants = require("../src/ReplicatedStorage/WildRush/Variants")
local VariantPalette = require("../src/ReplicatedStorage/WildRush/VariantPalette")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")

local passed, failed = 0, 0
local function check(name: string, ok: boolean)
	if ok then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DIR = "art/out/animaux_felins"
local manifest = serde.decode("json", fs.readFile(DIR .. "/manifest_animaux_felins.json"))
local ids = serde.decode("json", fs.readFile(DIR .. "/ids_animaux_felins.json"))

local SPECIES = { animal_leopard = "Leopard", animal_hyena = "Hyena", animal_cheetah = "Cheetah" }
-- v7 (detail, test v114) : modeles refaits ; l'id precedent (v6) passe dans Assets.Legacy (v5 126838574805561,
-- 126269467252322, 123225015882002 et v4 75188764422265, 111730150294349, 112290992955780 notes dans Assets.lua / git)
local OLD = { Leopard = 131846042940164, Hyena = 97319816571969, Cheetah = 114972796944772 }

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
	check(model .. " : <= 3500 triangles (" .. m.tris .. ")", m.tris <= 3500)
	check(model .. " : liste des pieces = nombre de pieces", #m.pieces == m.parts)
	local groups, badName = {}, {}
	for _, piece in ipairs(m.pieces) do
		if not piece:match("^[%w_]+__%x%x%x%x%x%x$") then
			table.insert(badName, piece)
		end
		local base = piece:match("^(.-)__") or piece
		local x = (base:match("G$") or base:match("G_")) and 0.3
			or ((base:match("D$") or base:match("D_")) and -0.3 or 0)
		local z = piece:match("Av") and -0.3 or 0.3
		local g = AnimGroups.classify(piece, x, z, species)
		groups[g] = true
		-- les marquages de la tete suivent la tete, ceux de la queue suivent la queue
		if base:match("^Tete") or base:match("^Joue") or base:match("^Larme") or base:match("^Oeil") then
			check(model .. " : " .. base .. " dans le groupe Head", g == "Head")
		end
		if base:match("^Queue") then
			check(model .. " : " .. base .. " dans le groupe Tail", g == "Tail")
		end
	end
	check(model .. " : noms Nom__RRGGBB (" .. table.concat(badName, ",") .. ")", #badName == 0)
	check(model .. " : groupes Body, Neck, Head", groups.Body == true and groups.Neck == true and groups.Head == true)
	check(
		model .. " : 4 pattes",
		groups.LegFL == true and groups.LegFR == true and groups.LegBL == true and groups.LegBR == true
	)
	check(model .. " : queue et 2 oreilles", groups.Tail == true and groups.EarL == true and groups.EarR == true)
	check(model .. " : profil d'animation", AnimProfiles.Species[species] ~= nil)
	-- gabarit de jeu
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
		-- dos mesure = SeatPose (selle sur le dos) et ecart RideHeight - dos raisonnable
		check(
			string.format("%s : SeatPose = dos mesure (%.3f / %.3f)", model, SeatPose.fraction(species), m.back or -1),
			type(m.back) == "number" and math.abs(SeatPose.fraction(species) - m.back) <= 0.011
		)
		local gap = AnimalConfig.Animals[species].RideHeight - SeatPose.backY(species, h)
		check(string.format("%s : RideHeight - dos dans [-0,5 ; 2,5] (%.2f)", model, gap), gap >= -0.5 and gap <= 2.5)
	end
	-- palettes dessinees (Base + 3) et palettes aux cles de Variants.lua, recopiees dans VariantPalettes.lua
	check(model .. " : palettes de variantes dessinees", type(m.variants) == "table" and #m.variants >= 4)
	local pal = m.palettes or {}
	local missing = {}
	for _, v in ipairs(Variants.List[species] or {}) do
		if not pal[v.Key] then
			table.insert(missing, v.Key)
		end
	end
	check(
		model .. " : palette pour chaque variante de Variants.lua (" .. table.concat(missing, ",") .. ")",
		#missing == 0
	)
	local same = VariantPalette.hasSpecies(species)
	for key, mp in pairs(pal) do
		for a, b in pairs(mp) do
			if VariantPalette.colorFor(species, key, a) ~= ((a ~= b) and b or nil) then
				same = false
			end
		end
	end
	check(model .. " : VariantPalettes.lua a jour avec le manifest", same)
	-- v7 : chaque variante (hors Base) recolore au moins une piece reelle du modele
	local idle = {}
	for key in pairs(pal) do
		if key ~= "Base" then
			local n = 0
			for _, piece in ipairs(m.pieces) do
				if VariantPalette.colorFor(species, key, piece:match("__(%x%x%x%x%x%x)$") or "") then
					n += 1
				end
			end
			if n < 1 then
				table.insert(idle, key)
			end
		end
	end
	check(model .. " : chaque variante recolore >= 1 piece (" .. table.concat(idle, ",") .. ")", #idle == 0)
	-- id branche = id Approved du lot ; ancien id v4 garde
	local entry = ids[model]
	check(model .. " : Approved", entry ~= nil and entry.moderation == "Approved")
	if entry then
		check(model .. " : Assets.Animals branche", Assets.Animals[species] == tonumber(entry.assetId))
	end
	check(model .. " : ancien id (v5) dans Assets.Legacy", Assets.Legacy[species] == OLD[species])
	check(model .. " : nouvel id different de l'ancien", Assets.Animals[species] ~= OLD[species])
end
check("3 modeles dans le lot", nModels == 3)

-- Les FBX existent (ceux qui ont ete televerses)
for model in pairs(SPECIES) do
	check(model .. " : FBX present", fs.isFile(DIR .. "/" .. model .. ".fbx"))
end

print(string.format("art_animaux_felins : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
