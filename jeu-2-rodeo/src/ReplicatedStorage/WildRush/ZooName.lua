-- ZooName : validation du nom du zoo (logique pure, cote serveur). 1 a 20 caracteres (UTF-8), alphabet restreint,
-- filtre de mots interdits insensible a la casse, aux accents, aux chiffres-lettres (l33t) et aux separateurs.
-- Le filtre Roblox (TextService) s'ajoute cote serveur dans ZooService : un nom visible des autres joueurs doit passer par lui.
local ZooName = {}

ZooName.MIN = 1
ZooName.MAX = 20
ZooName.DEFAULT = "Mon zoo"

-- Mots non ambigus : refuses meme au milieu d'un mot ou separes par des symboles ("n.a.z.i", "fuuuck").
ZooName.BANNED = {
	"merde",
	"putain",
	"salope",
	"connard",
	"connasse",
	"encule",
	"nazi",
	"hitler",
	"fuck",
	"bitch",
	"cunt",
	"nigg",
	"nigga",
}

-- Mots courts ou ambigus : refuses seulement comme mot entier (evite de bannir "concert", "computer", "violette", "drapeau").
ZooName.BANNED_WHOLE = {
	"con",
	"cul",
	"pd",
	"fdp",
	"ntm",
	"sex",
	"sexe",
	"porn",
	"porno",
	"ass",
	"dick",
	"cock",
	"pute",
	"shit",
	"rape",
	"viol",
	"pedo",
}

-- Mots entiers legitimes qui contiennent une sous-chaine interdite (probleme de Scunthorpe). Appliquee AVANT le
-- compactage : le mot est retire du texte analyse. Mots entiers seulement ("scunthorpes" ou "xscunthorpe" restent refuses).
ZooName.ALLOWED_WORDS = {
	scunthorpe = true,
	bananazi = true,
	bananazis = true,
}

-- Expression "mer de/des <mot>" (Mer de glace, Mer des dunes) : "mer de" contient "merde" une fois compacte.
-- Autorisee seulement suivie d'un mot d'au moins 3 lettres, lui-meme controle ; "mer de" seul, "merde", "m e r d e" restent refuses.
local MER_NEXT = { de = true, des = true }
local MER_MIN_NEXT = 3

local ACCENTS = {
	["à"] = "a",
	["á"] = "a",
	["â"] = "a",
	["ä"] = "a",
	["ã"] = "a",
	["å"] = "a",
	["ç"] = "c",
	["è"] = "e",
	["é"] = "e",
	["ê"] = "e",
	["ë"] = "e",
	["ì"] = "i",
	["í"] = "i",
	["î"] = "i",
	["ï"] = "i",
	["ñ"] = "n",
	["ò"] = "o",
	["ó"] = "o",
	["ô"] = "o",
	["ö"] = "o",
	["õ"] = "o",
	["œ"] = "oe",
	["ù"] = "u",
	["ú"] = "u",
	["û"] = "u",
	["ü"] = "u",
	["ý"] = "y",
	["ÿ"] = "y",
	["À"] = "a",
	["Á"] = "a",
	["Â"] = "a",
	["Ä"] = "a",
	["Ã"] = "a",
	["Å"] = "a",
	["Ç"] = "c",
	["È"] = "e",
	["É"] = "e",
	["Ê"] = "e",
	["Ë"] = "e",
	["Ì"] = "i",
	["Í"] = "i",
	["Î"] = "i",
	["Ï"] = "i",
	["Ñ"] = "n",
	["Ò"] = "o",
	["Ó"] = "o",
	["Ô"] = "o",
	["Ö"] = "o",
	["Õ"] = "o",
	["Œ"] = "oe",
	["Ù"] = "u",
	["Ú"] = "u",
	["Û"] = "u",
	["Ü"] = "u",
	["Ý"] = "y",
}

local LEET = { ["0"] = "o", ["1"] = "i", ["3"] = "e", ["4"] = "a", ["5"] = "s", ["7"] = "t", ["@"] = "a", ["$"] = "s" }

-- Texte comparable : minuscules, accents retires, l33t converti. Les separateurs restent (ils servent aux mots entiers).
local function fold(text: string): string
	local lower = string.lower(text)
	local out = {}
	for _, cp in utf8.codes(lower) do
		local ch = utf8.char(cp)
		ch = ACCENTS[ch] or ch
		out[#out + 1] = LEET[ch] or ch
	end
	return table.concat(out)
end

-- Caracteres autorises : lettres (ASCII et accents francais), chiffres, espace, tiret, apostrophe, point, point d'exclamation.
local function allowedCodepoint(cp: number): boolean
	if (cp >= 48 and cp <= 57) or (cp >= 65 and cp <= 90) or (cp >= 97 and cp <= 122) then
		return true
	end
	if cp == 32 or cp == 45 or cp == 39 or cp == 46 or cp == 33 then
		return true
	end
	return ACCENTS[utf8.char(cp)] ~= nil
end

-- Forme canonique : espaces de bord retires, espaces internes reduits a un seul. Renvoie nil si ce n'est pas du texte.
function ZooName.normalize(name): string?
	if type(name) ~= "string" then
		return nil
	end
	local s = string.gsub(name, "%s+", " ")
	s = string.gsub(s, "^ ", "")
	s = string.gsub(s, " $", "")
	return s
end

-- Renvoie true + nom canonique, ou false + raison.
function ZooName.validate(name): (boolean, string?)
	if type(name) == "string" and #name > 120 then
		return false, "name_length" -- borne d'entree avant tout traitement
	end
	local s = ZooName.normalize(name)
	if s == nil then
		return false, "name_invalid"
	end
	local len = utf8.len(s)
	if len == nil then
		return false, "name_invalid"
	end
	if len < ZooName.MIN or len > ZooName.MAX then
		return false, "name_length"
	end
	for _, cp in utf8.codes(s) do
		if not allowedCodepoint(cp) then
			return false, "name_chars"
		end
	end
	local folded = fold(s)
	-- mots entiers : decoupe sur tout ce qui n'est pas une lettre
	for word in string.gmatch(folded, "[a-z]+") do
		for _, banned in ipairs(ZooName.BANNED_WHOLE) do
			if word == banned then
				return false, "name_banned"
			end
		end
	end
	-- mots longs : sur le texte compact (sans separateurs, lettres repetees reduites) pour battre "n a z i" et "fuuuck"
	-- Avant le compactage : retrait des mots legitimes et des expressions "mer de/des <mot>" (le reste est controle).
	local words = {}
	for word in string.gmatch(folded, "[a-z]+") do
		table.insert(words, word)
	end
	local kept, i = {}, 1
	while i <= #words do
		local w = words[i]
		if ZooName.ALLOWED_WORDS[w] then
			i += 1
		elseif
			(w == "mer" or w == "mers")
			and MER_NEXT[words[i + 1] or ""]
			and #(words[i + 2] or "") >= MER_MIN_NEXT
		then
			i += 2
		else
			table.insert(kept, w)
			i += 1
		end
	end
	local compact = table.concat(kept)
	local squeezed = {}
	for i = 1, #compact do
		local ch = string.sub(compact, i, i)
		if ch ~= squeezed[#squeezed] then
			squeezed[#squeezed + 1] = ch
		end
	end
	local squeezedText = table.concat(squeezed)
	-- series de 3 lettres ou plus ramenees a 2 : bat "connnard" sans rendre "Niger" suspect
	local capped, run = {}, 0
	for i = 1, #compact do
		local ch = string.sub(compact, i, i)
		run = (ch == string.sub(compact, i - 1, i - 1)) and run + 1 or 1
		if run <= 2 then
			capped[#capped + 1] = ch
		end
	end
	local cappedText = table.concat(capped)
	for _, banned in ipairs(ZooName.BANNED) do
		if
			#banned >= 4
			and (
				string.find(compact, banned, 1, true)
				or string.find(cappedText, banned, 1, true)
				or string.find(squeezedText, banned, 1, true)
			)
		then
			return false, "name_banned"
		end
	end
	return true, s
end

return ZooName
