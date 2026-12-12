-- Config/Locale : textes (fr, en, es, de, pt, it). Clés internes jamais traduites. Les sessions ajoutent leurs clés.

local Locale = {}

Locale.Languages = { "fr", "en", "es", "de", "pt", "it" }
Locale.Default = "fr"

Locale.Strings = {
	["kick.data_locked"] = {
		fr = "Tes données sont encore ouvertes sur un autre serveur. Réessaie dans une minute.",
		en = "Your data is still open on another server. Please try again in a minute.",
		es = "Tus datos siguen abiertos en otro servidor. Inténtalo de nuevo en un minuto.",
		de = "Deine Daten sind noch auf einem anderen Server geöffnet. Versuche es in einer Minute erneut.",
		pt = "Os teus dados ainda estão abertos noutro servidor. Tenta novamente daqui a um minuto.",
		it = "I tuoi dati sono ancora aperti su un altro server. Riprova tra un minuto.",
	},
	["kick.data_error"] = {
		fr = "Impossible de charger tes données pour le moment. Reviens dans quelques minutes.",
		en = "Your data could not be loaded right now. Please come back in a few minutes.",
		es = "No se pudieron cargar tus datos ahora. Vuelve en unos minutos.",
		de = "Deine Daten konnten gerade nicht geladen werden. Komm in ein paar Minuten wieder.",
		pt = "Não foi possível carregar os teus dados agora. Volta daqui a alguns minutos.",
		it = "Impossibile caricare i tuoi dati ora. Torna tra qualche minuto.",
	},
	["kick.data_future"] = {
		fr = "Ce serveur est plus ancien que tes données. Rejoins un autre serveur.",
		en = "This server is older than your data. Please join another server.",
		es = "Este servidor es más antiguo que tus datos. Únete a otro servidor.",
		de = "Dieser Server ist älter als deine Daten. Bitte tritt einem anderen Server bei.",
		pt = "Este servidor é mais antigo do que os teus dados. Entra noutro servidor.",
		it = "Questo server è più vecchio dei tuoi dati. Entra in un altro server.",
	},
	["kick.abuse"] = {
		fr = "Expulsé : trop de requêtes invalides.",
		en = "Kicked: too many invalid requests.",
		es = "Expulsado: demasiadas solicitudes no válidas.",
		de = "Entfernt: zu viele ungültige Anfragen.",
		pt = "Expulso: demasiados pedidos inválidos.",
		it = "Espulso: troppe richieste non valide.",
	},
	["kick.session_lost"] = {
		fr = "Ta session a été ouverte ailleurs.",
		en = "Your session was opened elsewhere.",
		es = "Tu sesión se abrió en otro lugar.",
		de = "Deine Sitzung wurde woanders geöffnet.",
		pt = "A tua sessão foi aberta noutro lugar.",
		it = "La tua sessione è stata aperta altrove.",
	},
}

-- Fusionne un lot de textes (sans écraser les clés existantes).
function Locale.merge(strings: { [string]: { [string]: string } })
	for key, entry in strings do
		if Locale.Strings[key] == nil then
			Locale.Strings[key] = entry
		end
	end
end

-- Textes de l'interface (session Interface) : fichier séparé, fusionné au chargement dans Roblox.
-- Sous Lune (tests) `script` n'existe pas : le pcall échoue et les tests appellent Locale.merge eux-mêmes.
local okUI, uiStrings = pcall(function()
	return require(script.Parent.LocaleUI)
end)
if okUI then
	Locale.merge(uiStrings)
end

-- Retourne le texte de `key` dans `lang`, sinon dans la langue par défaut, sinon la clé elle-même.
function Locale.get(key: string, lang: string?): string
	local entry = Locale.Strings[key]
	if not entry then
		return key
	end
	return entry[lang or Locale.Default] or entry[Locale.Default] or key
end

return Locale
