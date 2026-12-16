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

-- Textes de la boutique, de l'inventaire et du Season Pass (session Boutique).
local function T(fr, en, es, de, pt, it)
	return { fr = fr, en = en, es = es, de = de, pt = pt, it = it }
end

Locale.Strings["slot.skis"] = T("Skis", "Skis", "Esquís", "Ski", "Esquis", "Sci")
Locale.Strings["slot.snowboard"] = T("Snowboard", "Snowboard", "Snowboard", "Snowboard", "Snowboard", "Snowboard")
Locale.Strings["slot.poles"] = T("Bâtons", "Poles", "Bastones", "Stöcke", "Bastões", "Bastoncini")
Locale.Strings["slot.bindings_ski"] = T("Fixations de ski", "Ski bindings", "Fijaciones de esquí", "Skibindung", "Fixações de esqui", "Attacchi sci")
Locale.Strings["slot.bindings_board"] = T("Fixations de snowboard", "Snowboard bindings", "Fijaciones de snowboard", "Snowboardbindung", "Fixações de snowboard", "Attacchi snowboard")
Locale.Strings["slot.boots_ski"] = T("Chaussures de ski", "Ski boots", "Botas de esquí", "Skischuhe", "Botas de esqui", "Scarponi da sci")
Locale.Strings["slot.boots_board"] = T("Chaussures de snowboard", "Snowboard boots", "Botas de snowboard", "Snowboardschuhe", "Botas de snowboard", "Scarponi da snowboard")
Locale.Strings["slot.helmet"] = T("Casque", "Helmet", "Casco", "Helm", "Capacete", "Casco")
Locale.Strings["slot.goggles"] = T("Masque", "Goggles", "Gafas", "Skibrille", "Máscara", "Maschera")
Locale.Strings["slot.gloves"] = T("Gants", "Gloves", "Guantes", "Handschuhe", "Luvas", "Guanti")
Locale.Strings["slot.jacket"] = T("Veste", "Jacket", "Chaqueta", "Jacke", "Casaco", "Giacca")
Locale.Strings["slot.pants"] = T("Pantalon", "Pants", "Pantalón", "Hose", "Calças", "Pantaloni")
Locale.Strings["slot.bag"] = T("Sac", "Bag", "Mochila", "Rucksack", "Mochila", "Zaino")
Locale.Strings["slot.accessory"] = T("Accessoire", "Accessory", "Accesorio", "Accessoire", "Acessório", "Accessorio")
Locale.Strings["slot.trail"] = T("Effet de glisse", "Slide effect", "Efecto de deslizamiento", "Gleiteffekt", "Efeito de deslize", "Effetto di scivolata")
Locale.Strings["slot.emote"] = T("Emote", "Emote", "Emote", "Emote", "Emote", "Emote")
Locale.Strings["slot.title"] = T("Titre", "Title", "Título", "Titel", "Título", "Titolo")
Locale.Strings["slot.badge"] = T("Badge", "Badge", "Insignia", "Abzeichen", "Distintivo", "Distintivo")
Locale.Strings["rarity.common"] = T("Commun", "Common", "Común", "Gewöhnlich", "Comum", "Comune")
Locale.Strings["rarity.uncommon"] = T("Peu commun", "Uncommon", "Poco común", "Ungewöhnlich", "Incomum", "Non comune")
Locale.Strings["rarity.rare"] = T("Rare", "Rare", "Raro", "Selten", "Raro", "Raro")
Locale.Strings["rarity.epic"] = T("Épique", "Epic", "Épico", "Episch", "Épico", "Epico")
Locale.Strings["rarity.legendary"] = T("Légendaire", "Legendary", "Legendario", "Legendär", "Lendário", "Leggendario")
Locale.Strings["emote.wave"] = T("Salut", "Wave", "Saludo", "Winken", "Aceno", "Saluto")
Locale.Strings["emote.cheer"] = T("Victoire", "Cheer", "Celebración", "Jubeln", "Comemoração", "Esultanza")
Locale.Strings["emote.bow"] = T("Révérence", "Bow", "Reverencia", "Verbeugung", "Vénia", "Inchino")
Locale.Strings["emote.snowangel"] = T("Ange des neiges", "Snow angel", "Ángel de nieve", "Schneeengel", "Anjo da neve", "Angelo di neve")
Locale.Strings["emote.dance"] = T("Danse", "Dance", "Baile", "Tanz", "Dança", "Ballo")
Locale.Strings["emote.flip"] = T("Salto", "Flip", "Voltereta", "Salto", "Cambalhota", "Capriola")
Locale.Strings["emote.toast"] = T("Toast", "Toast", "Brindis", "Anstoßen", "Brinde", "Brindisi")
Locale.Strings["emote.toast_vip"] = T("Toast de la station", "Resort toast", "Brindis de la estación", "Stations-Toast", "Brinde da estação", "Brindisi della stazione")
Locale.Strings["title.rookie"] = T("Recrue", "Rookie", "Novato", "Neuling", "Novato", "Recluta")
Locale.Strings["title.racer"] = T("Rider de course", "Racer", "Corredor", "Rennfahrer", "Corredor", "Corridore")
Locale.Strings["title.freestyler"] = T("Freestyler", "Freestyler", "Freestyler", "Freestyler", "Freestyler", "Freestyler")
Locale.Strings["title.explorer"] = T("Explorateur", "Explorer", "Explorador", "Entdecker", "Explorador", "Esploratore")
Locale.Strings["title.s1"] = T("Saison Un", "Season One", "Temporada Uno", "Saison Eins", "Temporada Um", "Stagione Uno")
Locale.Strings["season.s1.name"] = T("Saison 1", "Season 1", "Temporada 1", "Saison 1", "Temporada 1", "Stagione 1")
-- Repli du client quand une clé de Notify n'existe pas (aucune erreur silencieuse ; la clé manquante est journalisée).
Locale.Strings["notify.generic"] = T(
	"Action impossible pour le moment.",
	"That action isn't possible right now.",
	"No es posible hacer eso ahora.",
	"Das ist gerade nicht möglich.",
	"Não é possível fazer isso agora.",
	"Non è possibile farlo adesso."
)
Locale.Strings["shop.err.unknown_item"] = T("Objet inconnu.", "Unknown item.", "Objeto desconocido.", "Unbekannter Gegenstand.", "Item desconhecido.", "Oggetto sconosciuto.")
Locale.Strings["shop.err.not_for_sale"] = T(
	"Cet objet ne s'achète pas avec des pièces.",
	"This item can't be bought with coins.",
	"Este objeto no se compra con monedas.",
	"Dieser Gegenstand kann nicht mit Münzen gekauft werden.",
	"Este item não se compra com moedas.",
	"Questo oggetto non si compra con le monete."
)
Locale.Strings["shop.err.already_owned"] =
	T("Tu possèdes déjà cet objet.", "You already own this item.", "Ya tienes este objeto.", "Du besitzt diesen Gegenstand bereits.", "Já tens este item.", "Possiedi già questo oggetto.")
Locale.Strings["shop.err.insufficient_funds"] =
	T("Pas assez de pièces.", "Not enough coins.", "No tienes suficientes monedas.", "Nicht genug Münzen.", "Moedas insuficientes.", "Monete insufficienti.")
Locale.Strings["shop.err.busy"] =
	T("Un instant, réessaie.", "One moment, try again.", "Un momento, inténtalo de nuevo.", "Einen Moment, versuche es erneut.", "Um momento, tenta novamente.", "Un momento, riprova.")
Locale.Strings["shop.err.not_loaded"] =
	T("Données pas encore chargées.", "Data not loaded yet.", "Datos aún no cargados.", "Daten noch nicht geladen.", "Dados ainda não carregados.", "Dati non ancora caricati.")
Locale.Strings["shop.bought"] = T("Objet acheté.", "Item purchased.", "Objeto comprado.", "Gegenstand gekauft.", "Item comprado.", "Oggetto acquistato.")
Locale.Strings["shop.err.not_owned"] =
	T("Tu ne possèdes pas cet objet.", "You don't own this item.", "No tienes este objeto.", "Du besitzt diesen Gegenstand nicht.", "Não tens este item.", "Non possiedi questo oggetto.")
Locale.Strings["shop.err.bad_slot"] = T(
	"Cet objet ne va pas à cet emplacement.",
	"This item doesn't fit that slot.",
	"Este objeto no encaja en esa ranura.",
	"Dieser Gegenstand passt nicht in diesen Platz.",
	"Este item não cabe nesse espaço.",
	"Questo oggetto non entra in quello slot."
)
Locale.Strings["shop.err.outfit_slot"] = T(
	"Emplacement de tenue indisponible.",
	"Outfit slot unavailable.",
	"Ranura de atuendo no disponible.",
	"Outfit-Platz nicht verfügbar.",
	"Espaço de visual indisponível.",
	"Slot outfit non disponibile."
)
Locale.Strings["shop.err.not_on_sale"] = T(
	"Ce produit n'est pas en vente.",
	"This product is not on sale.",
	"Este producto no está a la venta.",
	"Dieses Produkt ist nicht im Verkauf.",
	"Este produto não está à venda.",
	"Questo prodotto non è in vendita."
)
Locale.Strings["shop.err.already_have"] =
	T("Tu as déjà cet achat.", "You already have this purchase.", "Ya tienes esta compra.", "Du hast diesen Kauf bereits.", "Já tens esta compra.", "Hai già questo acquisto.")
Locale.Strings["season.err.locked"] = T("Palier non atteint.", "Tier not reached.", "Nivel no alcanzado.", "Stufe nicht erreicht.", "Nível não alcançado.", "Livello non raggiunto.")
Locale.Strings["season.err.premium"] = T(
	"Piste premium non débloquée.",
	"Premium track not unlocked.",
	"Pista premium no desbloqueada.",
	"Premium-Pfad nicht freigeschaltet.",
	"Faixa premium não desbloqueada.",
	"Percorso premium non sbloccato."
)
Locale.Strings["season.err.claimed"] =
	T("Récompense déjà récupérée.", "Reward already claimed.", "Recompensa ya reclamada.", "Belohnung bereits abgeholt.", "Recompensa já recebida.", "Ricompensa già riscattata.")
Locale.Strings["season.claimed"] = T("Récompense récupérée.", "Reward claimed.", "Recompensa reclamada.", "Belohnung abgeholt.", "Recompensa recebida.", "Ricompensa riscattata.")
Locale.Strings["shop.in_progress"] = T("En cours…", "In progress…", "En curso…", "Wird verarbeitet…", "Em curso…", "In corso…")
Locale.Strings["shop.err.unavailable"] = T(
	"Indisponible pour le moment, réessaie.",
	"Unavailable right now, please try again.",
	"No disponible ahora, inténtalo de nuevo.",
	"Gerade nicht verfügbar, versuche es erneut.",
	"Indisponível de momento, tenta novamente.",
	"Non disponibile al momento, riprova."
)
Locale.Strings["shop.err.over_max_balance"] = T(
	"Ton solde de pièces serait trop élevé.",
	"Your coin balance would be too high.",
	"Tu saldo de monedas sería demasiado alto.",
	"Dein Münzguthaben wäre zu hoch.",
	"O teu saldo de moedas ficaria demasiado alto.",
	"Il tuo saldo di monete sarebbe troppo alto."
)
Locale.Strings["season.err.bad_tier"] = T(
	"Ce palier n'a pas de récompense.",
	"This tier has no reward.",
	"Este nivel no tiene recompensa.",
	"Diese Stufe hat keine Belohnung.",
	"Este nível não tem recompensa.",
	"Questo livello non ha ricompense."
)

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

-- Noms du monde (session Montagne) : pistes, remontées, lieux de carte.
local okWorld, worldStrings = pcall(function()
	return require(script.Parent.LocaleWorld)
end)
if okWorld then
	Locale.merge(worldStrings)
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
