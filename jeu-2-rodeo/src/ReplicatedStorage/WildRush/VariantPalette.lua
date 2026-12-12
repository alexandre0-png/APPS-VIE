-- VariantPalette : recoloration PAR PIECE d'un modele approuve selon la variante (logique PURE, testable sous Lune).
-- Avant : la variante d'une monture se lisait par un Highlight « VariantTint » a FillTransparency 0,82 (teinte a 18 %,
-- quasi invisible : un buffle Dore ressemblait au buffle de base) et les animaux SAUVAGES n'avaient aucune teinte.
-- Maintenant : chaque piece « Nom__RRGGBB » dont la couleur de base figure dans la palette de la variante
-- (VariantPalettes, genere depuis blender/v5_animaux_base.py) prend la couleur de la variante ; les autres (yeux,
-- dents, sabots...) gardent la leur. Les palettes ne valent que pour les modeles V5 (memes couleurs de base) : un ancien
-- modele n'a aucune piece correspondante -> apply renvoie 0 et l'appelant garde son repli (Highlight).
-- Les instances sont lues par « duck typing » (GetDescendants, IsA, Name, Color) ; fromRGB est injecte (Color3.fromRGB).
local Palettes
if script and script.Parent then
	Palettes = require(script.Parent:WaitForChild("VariantPalettes"))
else
	Palettes = require("./VariantPalettes")
end

local VariantPalette = {}
VariantPalette.Palettes = Palettes

-- Palette { [hexBase] = hexVariante } d'une variante (nil si l'espece ou la variante n'a pas de palette).
function VariantPalette.get(species: string?, key: string?)
	local sp = species and Palettes[species]
	return sp and key and sp[key] or nil
end

-- L'espece a-t-elle des palettes (modele V5) ?
function VariantPalette.hasSpecies(species: string?): boolean
	return species ~= nil and Palettes[species] ~= nil
end

local function hexOf(name: string): string?
	local h = string.match(name, "__(%x%x%x%x%x%x)")
	return h and string.upper(h) or nil
end
VariantPalette.hexOf = hexOf

-- Couleur (hex) qu'une piece de couleur de base `hex` doit prendre pour la variante (nil = inchangee).
function VariantPalette.colorFor(species: string?, key: string?, hex: string?): string?
	local pal = VariantPalette.get(species, key)
	if not pal or not hex then
		return nil
	end
	return pal[string.upper(hex)]
end

local function rgb(hex: string): (number, number, number)
	return tonumber(string.sub(hex, 1, 2), 16), tonumber(string.sub(hex, 3, 4), 16), tonumber(string.sub(hex, 5, 6), 16)
end
VariantPalette.rgb = rgb

-- Applique la palette : retourne le nombre de pieces RECOLOREES (0 = aucune piece du modele ne correspond).
-- Idempotent : la couleur de base est relue dans le NOM de la piece, jamais dans sa couleur courante.
function VariantPalette.apply(model, species: string?, key: string?, fromRGB): number
	local pal = VariantPalette.get(species, key)
	if not pal or not model or type(fromRGB) ~= "function" then
		return 0
	end
	local n = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local h = hexOf(d.Name)
			local to = h and pal[h]
			if to then
				d.Color = fromRGB(rgb(to))
				n += 1
			end
		end
	end
	return n
end

-- Le modele porte-t-il des pieces aux couleurs de base de l'espece (modele V5) ? Sert a choisir le repli Highlight.
function VariantPalette.matches(model, species: string?): boolean
	local sp = species and Palettes[species]
	if not sp or not model then
		return false
	end
	local known = {}
	for _, pal in pairs(sp) do
		for h in pairs(pal) do
			known[h] = true
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local h = hexOf(d.Name)
			if h and known[h] then
				return true
			end
		end
	end
	return false
end

return VariantPalette
