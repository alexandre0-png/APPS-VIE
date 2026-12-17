-- VariantPalette : recoloration PAR PIECE d'un modele d'animal selon sa variante (regle R23 ; logique PURE, Lune).
-- Le serveur tire la variante (Variants.pick, rarete croissante avec la distance) puis colore le modele (AssetLoader.applyVariant -> VariantPalette.recolor) ;
-- le modele colore est replique au client (attributs VariantId / VariantPalette / VariantGlow pour les effets locaux).
-- Regles par piece (nom Blender sans suffixe, PartColor.baseName) :
--   * variante de base (cle « Base ») : couleurs d'origine du modele, rien ne change ;
--   * Keep (yeux, dents, langue...) : jamais recolores ;
--   * Accent (cornes, sabots, criniere, rayures, taches, bec, queue) : couleur Dark de la variante ;
--   * autres pieces : couleur Main de la variante, ombree comme la piece d'origine (piece sombre => plus sombre) ;
--   * Overrides[variantId][piece] = { r, g, b } : palettes fournies par les ateliers d'art (prioritaires).
-- Repli (modele sans aucune piece nommee « __RRGGBB ») : teinte visible = melange 60 % vers Main (Fallback).
local VariantPalette = {}

VariantPalette.Keep = { "eye", "oeil", "pupil", "pupille", "teeth", "dent", "tongue", "langue", "nostril", "narine" }
VariantPalette.Accent = {
	"horn",
	"corne",
	"hoof",
	"sabot",
	"mane",
	"criniere",
	"stripe",
	"rayure",
	"spot",
	"tache",
	"beak",
	"bec",
	"tail",
	"queue",
}
VariantPalette.Fallback = 0.6
-- Palettes des ateliers d'art (vides tant qu'ils ne les ont pas livrees) : { [variantId] = { [piece] = { r, g, b } } }.
VariantPalette.Overrides = {}
-- Variantes qui brillent legerement (eclat dore) en plus de leur couleur.
VariantPalette.Glow = { Buffalo_Dore = true }

local function has(list, name: string): boolean
	local low = string.lower(name)
	for _, k in ipairs(list) do
		if string.find(low, k, 1, true) then
			return true
		end
	end
	return false
end

local function lum(r: number, g: number, b: number): number
	return (0.299 * r + 0.587 * g + 0.114 * b) / 255
end

function VariantPalette.isBase(variant): boolean
	return type(variant) ~= "table" or variant.Key == "Base" or variant.Colors == nil
end

-- Eclat (lumiere doree) : variantes listees et toutes les Legendaires.
function VariantPalette.glows(variant): boolean
	return type(variant) == "table" and (VariantPalette.Glow[variant.Id] == true or variant.Rarity == "Legendary")
end

-- Couleur d'une piece. baseName : nom sans suffixe ; r, g, b : couleur d'origine (0-255). Renvoie r, g, b.
function VariantPalette.colorFor(variant, baseName: string, r: number, g: number, b: number): (number, number, number)
	if VariantPalette.isBase(variant) then
		return r, g, b
	end
	local ov = VariantPalette.Overrides[variant.Id]
	if ov and ov[baseName] then
		local c = ov[baseName]
		return c[1], c[2], c[3]
	end
	if has(VariantPalette.Keep, baseName or "") then
		return r, g, b
	end
	local main, dark = variant.Colors.Main or variant.Colors[1], variant.Colors.Dark or variant.Colors[2]
	if has(VariantPalette.Accent, baseName or "") then
		return dark[1], dark[2], dark[3]
	end
	-- ombre de la piece d'origine conservee : une piece sombre reste plus sombre que le corps
	local shade = math.clamp(0.55 + lum(r, g, b) * 0.9, 0.55, 1.15)
	return math.clamp(math.floor(main[1] * shade + 0.5), 0, 255),
		math.clamp(math.floor(main[2] * shade + 0.5), 0, 255),
		math.clamp(math.floor(main[3] * shade + 0.5), 0, 255)
end

-- Teinte de repli (modele sans pieces nommees) : melange vers Main.
function VariantPalette.fallback(variant, r: number, g: number, b: number): (number, number, number)
	if VariantPalette.isBase(variant) then
		return r, g, b
	end
	local main = variant.Colors.Main or variant.Colors[1]
	local t = VariantPalette.Fallback
	return math.floor(r + (main[1] - r) * t + 0.5),
		math.floor(g + (main[2] - g) * t + 0.5),
		math.floor(b + (main[3] - b) * t + 0.5)
end

-- Palette compacte (attribut replique « r,g,b|r,g,b ») : Main puis Dark.
function VariantPalette.encode(variant): string
	if VariantPalette.isBase(variant) then
		return ""
	end
	local m, d = variant.Colors.Main or variant.Colors[1], variant.Colors.Dark or variant.Colors[2]
	return string.format("%d,%d,%d|%d,%d,%d", m[1], m[2], m[3], d[1], d[2], d[3])
end

return VariantPalette
