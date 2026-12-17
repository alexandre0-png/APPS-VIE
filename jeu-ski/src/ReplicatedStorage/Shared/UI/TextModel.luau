--!strict
-- Shared/UI/TextModel : calculs purs de typographie (séparateurs de milliers par langue, unités en RichText, majuscules sûres en UTF-8,
-- épaisseur de contour, rebond des compteurs). Aucun accès à Roblox ; la config (Config/UI.Typography) est injectée.

local TextModel = {}

-- Séparateur de milliers par langue. Espace insécable U+00A0 (la fine U+202F manque à certaines polices) pour fr ; point ou virgule sinon.
local NBSP = utf8.char(0x00A0)
local SEPARATORS: { [string]: string } = { fr = NBSP, en = ",", es = ".", de = ".", pt = ".", it = "." }

function TextModel.separator(lang: string): string
	return SEPARATORS[lang] or ","
end

-- Entier arrondi vers le bas, borné (NaN, infini et négatifs deviennent 0).
function TextModel.clampInt(n: number): number
	if n ~= n or n == math.huge or n == -math.huge or n < 0 then
		return 0
	end
	return math.floor(n) + 0 -- + 0 : -0.0 devient 0 (sinon « -0 » à l'affichage)
end

-- 1234567 -> "1 234 567" (fr), "1,234,567" (en), "1.234.567" (de).
function TextModel.number(n: number, lang: string): string
	local int = TextModel.clampInt(n)
	local digits = string.format("%.0f", int)
	local sep = TextModel.separator(lang)
	local out = digits
	while true do
		local replaced, count = string.gsub(out, "^(%d+)(%d%d%d)", "%1" .. sep .. "%2")
		out = replaced
		if count == 0 then
			break
		end
	end
	return out
end

-- Échappe un texte pour RichText (& < > " ').
function TextModel.escapeRich(text: string): string
	local escaped = string.gsub(text, "&", "&amp;")
	escaped = string.gsub(escaped, "<", "&lt;")
	escaped = string.gsub(escaped, ">", "&gt;")
	escaped = string.gsub(escaped, '"', "&quot;")
	escaped = string.gsub(escaped, "'", "&apos;")
	return escaped
end

-- Chiffre suivi d'une unité plus petite : "1 250 <font size="16">pts</font>". baseSize = taille du chiffre (px).
function TextModel.withUnit(numberText: string, unit: string, baseSize: number, ratio: number): string
	if unit == "" then
		return numberText
	end
	local small = math.max(1, math.floor(baseSize * ratio + 0.5))
	return string.format('%s <font size="%d">%s</font>', numberText, small, TextModel.escapeRich(unit))
end

-- Majuscules sûres en UTF-8 : ASCII, Latin-1 accentué (é -> É, ñ -> Ñ, ü -> Ü…), ß -> SS. Autres caractères inchangés.
function TextModel.upper(text: string): string
	local out = {}
	local ok = pcall(function()
		for _, code in utf8.codes(text) do
			if code >= 97 and code <= 122 then
				table.insert(out, string.char(code - 32))
			elseif code == 0xDF then
				table.insert(out, "SS")
			elseif code == 0xFF then
				table.insert(out, utf8.char(0x178))
			elseif code >= 0xE0 and code <= 0xFE and code ~= 0xF7 then
				table.insert(out, utf8.char(code - 32))
			else
				table.insert(out, utf8.char(code))
			end
		end
	end)
	return if ok then table.concat(out) else text
end

-- Épaisseur de contour (px entiers) pour un corps de `size` px : style imposé (échelle conservée) ou ≈ 9 % du corps, entre 2 et 6.
function TextModel.stroke(size: number, styleStroke: number?, styleSize: number?, ratio: number): number
	if styleStroke and styleSize and styleSize > 0 then
		return math.clamp(math.floor(styleStroke * size / styleSize + 0.5), 2, 6)
	end
	return math.clamp(math.floor(size * ratio + 0.5), 2, 6)
end

-- Décalage de l'ombre (px entiers, 0 si absente) pour un corps de `size` px.
function TextModel.shadow(size: number, styleShadow: number?, styleSize: number?): number
	if not styleShadow or styleShadow <= 0 or not styleSize or styleSize <= 0 then
		return 0
	end
	return math.max(1, math.floor(styleShadow * size / styleSize + 0.5))
end

-- Échelle d'un compteur qui arrive à sa valeur : 1 -> pic -> 1 (t de 0 à 1), puis 1 exactement.
function TextModel.bounce(t: number, peak: number): number
	if t <= 0 or t >= 1 then
		return 1
	end
	return 1 + (peak - 1) * math.sin(t * math.pi)
end

-- Largeur du logo (px) : au moins `minWidth`, au plus `maxWidth` si celui-ci le permet ; nil si la place manque (afficher le repli texte).
function TextModel.logoWidth(available: number, minWidth: number, maxWidth: number): number?
	if available < minWidth then
		return nil
	end
	return math.min(available, math.max(minWidth, maxWidth))
end

return TextModel
