--!strict
-- SignText : texte affiché sur un panneau du monde selon la langue. Module PUR (testé sous Lune).
-- Le serveur écrit le texte français et l'attribut `LabelKey` ; le client remplace par la traduction (World/SignLocalizer).
local SignText = {}

-- `locale` : module Config/Locale (get(key, lang)). Retourne le texte traduit précédé de `prefix` ; si la clé est inconnue,
-- `fallback` (texte serveur) est conservé.
function SignText.resolve(locale: any, key: any, lang: any, fallback: string, prefix: any): string
	if type(key) ~= "string" or key == "" then
		return fallback
	end
	local text = locale.get(key, if type(lang) == "string" then lang else nil)
	if text == key then
		return fallback
	end
	return (if type(prefix) == "string" then prefix else "") .. text
end

return SignText
