--!strict
-- Shared/UI/SkinModel : calculs purs du kit d'interface « Hiver » (9-slice, échelle, variantes, contrôle de cohérence).
-- Aucun accès à Roblox : les définitions d'images (Config/UIAssets.Images) sont injectées.

local SkinModel = {}

export type Def = { id: number, size: { number }?, slice: { l: number, t: number, r: number, b: number }?, padTop: number?, pressedOffset: number? }

-- Rectangle SliceCenter (en pixels de l'image) : { left, top, right, bottom }.
function SkinModel.sliceRect(def: Def): { number }?
	local size, s = def.size, def.slice
	if not size or not s then
		return nil
	end
	return { s.l, s.t, size[1] - s.r, size[2] - s.b }
end

-- Hauteur du corps (sans la neige qui déborde au-dessus) en pixels de l'image.
function SkinModel.bodyHeight(def: Def): number
	local size = def.size
	return if size then size[2] - (def.padTop or 0) else 0
end

-- Échelle à appliquer pour qu'un corps de `bodyPx` pixels écran corresponde exactement au corps de l'image (pas de déformation verticale).
function SkinModel.scaleForBody(def: Def, bodyPx: number): number
	local body = SkinModel.bodyHeight(def)
	if body <= 0 then
		return 1
	end
	return bodyPx / body
end

-- Décalage vertical (px écran, négatif) de l'image au-dessus du cadre logique pour la neige débordante.
function SkinModel.topOverflow(def: Def, scale: number): number
	return -(def.padTop or 0) * scale
end

-- Marges intérieures conseillées (px écran) d'un panneau : fraction `factor` des marges de découpe, neige exclue en haut.
function SkinModel.insets(def: Def, scale: number, factor: number): { left: number, top: number, right: number, bottom: number }
	local s = def.slice
	if not s then
		return { left = 0, top = 0, right = 0, bottom = 0 }
	end
	return {
		left = s.l * scale * factor,
		top = math.max(0, s.t - (def.padTop or 0)) * scale * factor,
		right = s.r * scale * factor,
		bottom = s.b * scale * factor,
	}
end

-- Taille minimale (px écran) d'une zone 9-slice : au-dessous, les bords se recouvrent.
function SkinModel.minSize(def: Def, scale: number): (number, number)
	local s = def.slice
	if not s then
		return 0, 0
	end
	return (s.l + s.r) * scale, (s.t + s.b - (def.padTop or 0)) * scale
end

-- Décalage du contenu (px écran) d'un bouton enfoncé.
function SkinModel.pressOffset(def: Def?, scale: number): number
	return if def and def.pressedOffset then def.pressedOffset * scale else 0
end

-- Largeur (px) des images en 1x : les écrans dimensionnent leurs découpes pour cette densité. Une révision 2x du kit double les tailles
-- dans Config/UIAssets : density() renvoie 2 et l'échelle réelle de découpe est divisée d'autant (mêmes bords à l'écran).
local V1_WIDTH: { [string]: number } = {
	panel_ice = 256,
	panel_frost = 256,
	panel_dark = 256,
	toast = 256,
	title_bar = 512,
	input = 256,
	tab_off = 160,
	tab_on = 160,
	bar_track = 256,
	bar_fill = 256,
	bar_fill_gold = 256,
	bar_fill_red = 256,
	round = 96,
	round_hover = 96,
	round_press = 96,
}

function SkinModel.density(name: string, def: Def?): number
	local base = V1_WIDTH[name] or 256
	local size = def and def.size
	if not size or size[1] <= 0 then
		return 1
	end
	return math.max(size[1] / base, 0.25)
end

-- Échelle réelle de découpe pour une échelle exprimée en 1x.
function SkinModel.actualScale(name: string, def: Def?, v1Scale: number): number
	return v1Scale / SkinModel.density(name, def)
end

-- Variante visuelle d'un bouton selon le type demandé par l'écran : kind = flat | primary | toggleOn | gold | danger | ice.
local KIND_VARIANT: { [string]: string } = {
	flat = "ice",
	ice = "ice",
	primary = "gold",
	gold = "gold",
	toggleOn = "gold",
	danger = "red",
	red = "red",
}

function SkinModel.variantOf(kind: string?): string
	return KIND_VARIANT[kind or "flat"] or "ice"
end

-- Nom d'image d'un bouton : button_<variante>[_hover|_press].
function SkinModel.buttonImage(variant: string, state: string?): string
	local base = "button_" .. variant
	if state == "hover" then
		return base .. "_hover"
	elseif state == "press" then
		return base .. "_press"
	end
	return base
end

-- Remplissage de barre selon la variante.
function SkinModel.barFillImage(variant: string?): string
	if variant == "gold" then
		return "bar_fill_gold"
	elseif variant == "red" then
		return "bar_fill_red"
	end
	return "bar_fill"
end

-- Cœurs (demi-cœurs) : value et max en demi-cœurs. Retourne la liste d'images, une par cœur.
function SkinModel.hearts(maxHalves: number, valueHalves: number): { string }
	local count = math.max(0, math.ceil(maxHalves / 2))
	local value = math.clamp(math.floor(valueHalves), 0, math.max(0, maxHalves))
	local out = {}
	for i = 1, count do
		local left = value - (i - 1) * 2
		out[i] = if left >= 2 then "heart_full" elseif left == 1 then "heart_half" else "heart_empty"
	end
	return out
end

-- Fraction 0..1 d'une jauge (bornée, NaN et division par zéro neutralisés).
function SkinModel.fraction(value: number, maxValue: number): number
	if maxValue ~= maxValue or value ~= value or maxValue <= 0 then
		return 0
	end
	return math.clamp(value / maxValue, 0, 1)
end

-- Valeur affichée d'un compteur animé à l'instant t (0..1) : interpolation à décélération, entière.
function SkinModel.countValue(from: number, to: number, t: number): number
	local k = math.clamp(t, 0, 1)
	local eased = 1 - (1 - k) * (1 - k)
	return math.floor(from + (to - from) * eased + 0.5)
end

-- Vérifie un jeu d'images : ids numériques, découpes à l'intérieur de l'image, états hover/press présents pour chaque bouton.
-- Retourne la liste des défauts (vide si tout est cohérent).
function SkinModel.validate(images: { [string]: Def }): { string }
	local problems = {}
	for name, def in images do
		if type(def.id) ~= "number" or def.id <= 0 then
			table.insert(problems, name .. " : id invalide")
		end
		if def.slice then
			local size = def.size
			if not size then
				table.insert(problems, name .. " : slice sans size")
			else
				local s = def.slice
				if s.l + s.r > size[1] + 2 or s.t + s.b > size[2] + 2 then -- tolérance 2 px (arrondis de découpe)
					table.insert(problems, name .. " : découpe hors de l'image")
				end
				if (def.padTop or 0) >= size[2] then
					table.insert(problems, name .. " : padTop >= hauteur")
				end
			end
		end
	end
	for _, variant in { "ice", "gold", "red" } do
		for _, state in { "default", "hover", "press" } do
			local name = SkinModel.buttonImage(variant, if state == "default" then nil else state)
			if not images[name] then
				table.insert(problems, name .. " : image de bouton manquante")
			end
		end
		local pressed = images[SkinModel.buttonImage(variant, "press")]
		if pressed and not pressed.pressedOffset then
			table.insert(problems, "button_" .. variant .. "_press : pressedOffset manquant")
		end
	end
	return problems
end

return SkinModel
