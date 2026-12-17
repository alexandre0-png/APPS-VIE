-- VariantPalette : recoloration PAR PIECE d'un modele approuve selon la variante (logique PURE, testable sous Lune).
-- Avant : la variante d'une monture se lisait par un Highlight « VariantTint » a FillTransparency 0,82 (teinte a 18 %,
-- quasi invisible : un buffle Dore ressemblait au buffle de base) et les animaux SAUVAGES n'avaient aucune teinte.
-- Maintenant : chaque piece « Nom__RRGGBB » dont la couleur de base figure dans la palette de la variante
-- (VariantPalettes, genere depuis blender/v5_animaux_base.py) prend la couleur de la variante ; les autres (yeux,
-- dents, sabots...) gardent la leur. Les palettes ne valent que pour les modeles V5 (memes couleurs de base) : un ancien
-- modele n'a aucune piece correspondante -> apply renvoie 0 et l'appelant garde son repli (Highlight).
-- Les instances sont lues par « duck typing » (GetDescendants, IsA, Name, Color) ; fromRGB est injecte (Color3.fromRGB).
local Palettes, VariantColor, PartColor
if script and script.Parent then
	Palettes = require(script.Parent:WaitForChild("VariantPalettes"))
	VariantColor = require(script.Parent:WaitForChild("VariantColor"))
	PartColor = require(script.Parent:WaitForChild("PartColor"))
else
	Palettes = require("./VariantPalettes")
	VariantColor = require("./VariantColor")
	PartColor = require("./PartColor")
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

-- Couleur courante d'une piece en hex (« RRGGBB ») ou nil (piece sans Color lisible).
local function colorHex(part): string?
	local ok, c = pcall(function()
		return part.Color
	end)
	if not ok or type(c) ~= "userdata" and type(c) ~= "table" then
		return nil
	end
	local okRgb, r, g, b = pcall(function()
		return c.R, c.G, c.B
	end)
	if not okRgb or type(r) ~= "number" then
		return nil
	end
	local function q(v)
		return math.clamp(math.floor(v * 255 + 0.5), 0, 255)
	end
	return string.format("%02X%02X%02X", q(r), q(g), q(b))
end
VariantPalette.colorHex = colorHex
VariantPalette.MatchTolerance = 10 -- ecart max par canal (0-255) pour reconnaitre une couleur de base sans suffixe

-- Cle de palette reconnue par la COULEUR (repli : piece dont le nom a perdu « __RRGGBB » a l'import, mais qui porte la
-- couleur de base de l'espece). nil si aucune couleur de base n'est assez proche.
local function nearestKey(pal, hex: string?): string?
	if not hex then
		return nil
	end
	if pal[hex] then
		return hex
	end
	local r, g, b = rgb(hex)
	local best, bestD = nil, VariantPalette.MatchTolerance + 1
	for key in pairs(pal) do
		local r2, g2, b2 = rgb(key)
		local d = math.max(math.abs(r - r2), math.abs(g - g2), math.abs(b - b2))
		if d < bestD then
			best, bestD = key, d
		end
	end
	return best
end

-- Applique la palette : retourne le nombre de pieces RECOLOREES (0 = aucune piece du modele ne correspond).
-- Idempotent : la couleur de base est relue dans le NOM de la piece (« __RRGGBB ») ; seulement a defaut de suffixe, dans
-- sa couleur courante (au plus MatchTolerance d'ecart avec une couleur de base de la palette).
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
			if not h then
				local k = nearestKey(pal, colorHex(d))
				to = k and pal[k]
			end
			if to then
				d.Color = fromRGB(rgb(to))
				n += 1
			end
		end
	end
	return n
end

-- RECOLORATION COMPLETE d'une variante (retour v95 R9 « on ne voit que les animaux de base ») : palette V5 par piece
-- quand l'espece en a une et qu'au moins une piece correspond ; sinon recoloration generique (VariantColor.colorFor sur
-- les pieces nommees, teinte de repli VariantColor.fallback sur un modele sans piece nommee). Une variante non Base
-- recolore donc TOUJOURS au moins une piece d'un modele qui a des pieces visibles.
-- Retour : nombre de pieces recolorees, mode ("base" | "palette" | "generic" | "fallback").
function VariantPalette.recolor(model, species: string?, variant, fromRGB): (number, string)
	if not model or type(fromRGB) ~= "function" or VariantColor.isBase(variant) then
		return 0, "base"
	end
	local n = VariantPalette.apply(model, species, variant.Key, fromRGB)
	if n > 0 then
		return n, "palette"
	end
	local parts, named = {}, 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d.Name ~= "WRShadow" and (tonumber(d.Transparency) or 0) < 1 then
			table.insert(parts, d)
			if PartColor.parse(d.Name) then
				named += 1
			end
		end
	end
	for _, d in ipairs(parts) do
		local hex = colorHex(d) or "808080"
		local r, g, b = rgb(hex)
		local nr, ng, nb
		if named > 0 then
			nr, ng, nb = VariantColor.colorFor(variant, PartColor.baseName(d.Name), r, g, b)
		else
			nr, ng, nb = VariantColor.fallback(variant, r, g, b)
		end
		if nr ~= r or ng ~= g or nb ~= b then
			d.Color = fromRGB(nr, ng, nb)
			n += 1
		end
	end
	return n, named > 0 and "generic" or "fallback"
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
