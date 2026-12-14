-- Shared/UI/Text : accès aux textes localisés avec paramètres {nom}. Pur (la table Locale est injectée).

local Text = {}
Text.__index = Text

-- locale : Config/Locale (Strings, Languages, Default, get).
function Text.new(locale)
	return setmetatable({ locale = locale }, Text)
end

-- Remplace {nom} par params.nom ; un paramètre absent laisse le marqueur visible (détecté par les tests).
function Text.interpolate(str: string, params: { [string]: any }?): string
	if not params then
		return str
	end
	local out = string.gsub(str, "{([%w_]+)}", function(name)
		local v = params[name]
		if v == nil then
			return nil
		end
		return tostring(v)
	end)
	return out
end

-- Liste triée des marqueurs {nom} d'une chaîne.
function Text.placeholders(str: string): { string }
	local seen, list = {}, {}
	for name in string.gmatch(str, "{([%w_]+)}") do
		if not seen[name] then
			seen[name] = true
			table.insert(list, name)
		end
	end
	table.sort(list)
	return list
end

-- Texte de la clé ; une valeur « @clé » est résolue comme clé de Locale ; sinon renvoyée telle quelle (glyphe).
function Text:t(key: string, lang: string?, params: { [string]: any }?): string
	return Text.interpolate(self.locale.get(key, lang), params)
end

function Text:resolve(valueOrKey: string, lang: string?, params: { [string]: any }?): string
	if string.sub(valueOrKey, 1, 1) == "@" then
		return self:t(string.sub(valueOrKey, 2), lang, params)
	end
	return valueOrKey
end

-- Catégorie de longueur d'une clé « ui.* » d'après son suffixe (.btn, .tag, .title, .label, .hint, .body) ou nil.
function Text.category(key: string): string?
	return string.match(key, "%.(%a+)$")
end

-- Langue du joueur : réglage sauvegardé, sinon LocaleId du compte (« fr-fr » -> « fr »), sinon langue par défaut.
function Text:pickLanguage(saved: string?, localeId: string?): string
	local supported = {}
	for _, l in self.locale.Languages do
		supported[l] = true
	end
	if saved and supported[saved] then
		return saved
	end
	if localeId then
		local code = string.lower(string.sub(localeId, 1, 2))
		if supported[code] then
			return code
		end
	end
	return self.locale.Default
end

return Text
