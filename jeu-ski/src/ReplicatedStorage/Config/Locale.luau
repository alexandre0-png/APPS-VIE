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
Locale.Strings["title.weekly_champion"] = T("Champion de la semaine", "Weekly champion", "Campeón de la semana", "Wochenchampion", "Campeão da semana", "Campione della settimana")
Locale.Strings["title.elite"] = T("Élite", "Elite", "Élite", "Elite", "Elite", "Élite")
Locale.Strings["title.trickster"] = T("As des figures", "Trick ace", "As de los trucos", "Trick-Ass", "Ás das manobras", "Asso delle figure")
Locale.Strings["title.sponsor_cime"] = T("Rider Cime", "Cime rider", "Rider de Cime", "Cime-Fahrer", "Rider Cime", "Rider Cime")
Locale.Strings["title.sponsor_glacier"] = T("Rider Glacier", "Glacier rider", "Rider de Glacier", "Glacier-Fahrer", "Rider Glacier", "Rider Glacier")
Locale.Strings["title.sponsor_aurore"] = T("Rider Aurore", "Aurore rider", "Rider de Aurore", "Aurore-Fahrer", "Rider Aurore", "Rider Aurore")
Locale.Strings["title.aurore_ambassador"] = T("Ambassadeur Aurore", "Aurore ambassador", "Embajador Aurore", "Aurore-Botschafter", "Embaixador Aurore", "Ambasciatore Aurore")
Locale.Strings["title.apprentice"] = T("Apprenti", "Apprentice", "Aprendiz", "Lehrling", "Aprendiz", "Apprendista")
Locale.Strings["title.skilled"] = T("Aguerri", "Skilled", "Hábil", "Könner", "Hábil", "Abile")
Locale.Strings["title.specialist"] = T("Spécialiste", "Specialist", "Especialista", "Spezialist", "Especialista", "Specialista")
Locale.Strings["title.master"] = T("Maître", "Master", "Maestro", "Meister", "Mestre", "Maestro")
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
Locale.Strings["season.err.bad_key"] = T(
	"Cette récompense n'est plus disponible.",
	"This reward is no longer available.",
	"Esta recompensa ya no está disponible.",
	"Diese Belohnung ist nicht mehr verfügbar.",
	"Esta recompensa já não está disponível.",
	"Questa ricompensa non è più disponibile."
)
Locale.Strings["product.station_vip.name"] = T("Station VIP", "Resort VIP", "Estación VIP", "Station VIP", "Estação VIP", "Stazione VIP")
Locale.Strings["product.station_vip.desc"] = T(
	"Achat unique : 5 objets cosmétiques VIP, 6 emplacements de tenues au lieu de 3, couleurs personnalisées (veste, casque, pantalon) et accès au salon VIP. Aucun avantage de performance.",
	"One-time purchase: 5 VIP cosmetic items, 6 outfit slots instead of 3, custom colors (jacket, helmet, pants) and access to the VIP lounge. No performance advantage.",
	"Compra única: 5 objetos cosméticos VIP, 6 ranuras de atuendo en lugar de 3, colores personalizados (chaqueta, casco, pantalón) y acceso al salón VIP. Sin ventaja de rendimiento.",
	"Einmalkauf: 5 kosmetische VIP-Gegenstände, 6 Outfit-Plätze statt 3, eigene Farben (Jacke, Helm, Hose) und Zugang zur VIP-Lounge. Kein Leistungsvorteil.",
	"Compra única: 5 itens cosméticos VIP, 6 espaços de visual em vez de 3, cores personalizadas (casaco, capacete, calças) e acesso ao salão VIP. Sem vantagem de desempenho.",
	"Acquisto unico: 5 oggetti cosmetici VIP, 6 slot outfit invece di 3, colori personalizzati (giacca, casco, pantaloni) e accesso alla sala VIP. Nessun vantaggio prestazionale."
)
Locale.Strings["product.double_progress.name"] = T("Double progression", "Double progression", "Doble progresión", "Doppelter Fortschritt", "Progressão em dobro", "Progressione doppia")
Locale.Strings["product.double_progress.desc"] = T(
	"Achat unique : XP ×2 et pièces ×1,5 en descente libre et en exploration. Jamais en course, bataille, classement ni record.",
	"One-time purchase: XP ×2 and coins ×1.5 in free descent and exploration. Never in races, battles, rankings or records.",
	"Compra única: XP ×2 y monedas ×1,5 en descenso libre y exploración. Nunca en carreras, batallas, clasificaciones ni récords.",
	"Einmalkauf: XP ×2 und Münzen ×1,5 bei freier Abfahrt und Erkundung. Nie bei Rennen, Kämpfen, Ranglisten oder Rekorden.",
	"Compra única: XP ×2 e moedas ×1,5 em descida livre e exploração. Nunca em corridas, batalhas, classificações ou recordes.",
	"Acquisto unico: XP ×2 e monete ×1,5 in discesa libera ed esplorazione. Mai in gare, battaglie, classifiche o record."
)
Locale.Strings["product.season_pass_premium.name"] =
	T("Season Pass Premium", "Season Pass Premium", "Pase de temporada Premium", "Season Pass Premium", "Passe de temporada Premium", "Season Pass Premium")
Locale.Strings["product.season_pass_premium.desc"] = T(
	"Débloque la piste premium de la saison : les paliers déjà atteints deviennent récupérables. Récompenses visibles avant l'achat ; aucun palier ne s'achète.",
	"Unlocks the season's premium track: tiers you already reached become claimable. Rewards are shown before purchase; no tier can be bought.",
	"Desbloquea la pista premium de la temporada: los niveles ya alcanzados se pueden reclamar. Recompensas visibles antes de comprar; ningún nivel se compra.",
	"Schaltet den Premium-Pfad der Saison frei: bereits erreichte Stufen können abgeholt werden. Belohnungen vor dem Kauf sichtbar; keine Stufe ist käuflich.",
	"Desbloqueia a faixa premium da temporada: os níveis já alcançados podem ser resgatados. Recompensas visíveis antes da compra; nenhum nível é comprável.",
	"Sblocca il percorso premium della stagione: i livelli già raggiunti diventano riscattabili. Ricompense visibili prima dell'acquisto; nessun livello si compra."
)
Locale.Strings["product.starter.name"] = T("Pack Départ", "Starter Pack", "Pack inicial", "Starterpaket", "Pacote inicial", "Pacchetto iniziale")
Locale.Strings["product.starter.desc"] = T(
	"Veste, casque et masque « Pathfinder » : 3 cosmétiques, rien d'autre.",
	"“Pathfinder” jacket, helmet and goggles: 3 cosmetics, nothing else.",
	"Chaqueta, casco y gafas «Pathfinder»: 3 cosméticos, nada más.",
	"„Pathfinder“-Jacke, -Helm und -Brille: 3 Kosmetika, sonst nichts.",
	"Casaco, capacete e máscara «Pathfinder»: 3 cosméticos, nada mais.",
	"Giacca, casco e maschera «Pathfinder»: 3 cosmetici, nient'altro."
)
Locale.Strings["product.mountain.name"] = T("Pack Montagne", "Mountain Pack", "Pack montaña", "Berg-Paket", "Pacote montanha", "Pacchetto montagna")
Locale.Strings["product.mountain.desc"] = T(
	"Skis, snowboard, sac, effet de glisse et badge « Massif » : 5 cosmétiques, mêmes performances que l'équipement de départ.",
	"“Massif” skis, snowboard, bag, slide effect and badge: 5 cosmetics, same performance as starter gear.",
	"Esquís, snowboard, mochila, efecto de deslizamiento e insignia «Massif»: 5 cosméticos, mismo rendimiento que el equipo inicial.",
	"„Massif“-Ski, Snowboard, Rucksack, Gleiteffekt und Abzeichen: 5 Kosmetika, gleiche Leistung wie die Startausrüstung.",
	"Esquis, snowboard, mochila, efeito de deslize e distintivo «Massif»: 5 cosméticos, mesmo desempenho do equipamento inicial.",
	"Sci, snowboard, zaino, effetto di scivolata e distintivo «Massif»: 5 cosmetici, stesse prestazioni dell'attrezzatura iniziale."
)
Locale.Strings["shop.robux.buy"] = T("Acheter", "Buy", "Comprar", "Kaufen", "Comprar", "Acquista")
Locale.Strings["shop.robux.loading"] = T("Achat en cours…", "Purchasing…", "Comprando…", "Kauf läuft…", "A comprar…", "Acquisto in corso…")
Locale.Strings["shop.robux.confirming"] =
	T("Confirmation de l'achat…", "Confirming purchase…", "Confirmando la compra…", "Kauf wird bestätigt…", "A confirmar a compra…", "Conferma dell'acquisto…")
Locale.Strings["shop.robux.success"] =
	T("Merci ! Achat confirmé.", "Thank you! Purchase confirmed.", "¡Gracias! Compra confirmada.", "Danke! Kauf bestätigt.", "Obrigado! Compra confirmada.", "Grazie! Acquisto confermato.")
Locale.Strings["shop.robux.owned"] = T("Déjà possédé", "Already owned", "Ya lo tienes", "Bereits im Besitz", "Já possuis", "Già posseduto")
Locale.Strings["shop.robux.retry"] = T("Réessayer", "Try again", "Reintentar", "Erneut versuchen", "Tentar novamente", "Riprova")
Locale.Strings["shop.robux.error"] = T(
	"Achat non confirmé. Vérifie ta connexion, tu ne seras pas débité deux fois.",
	"Purchase not confirmed. Check your connection; you won't be charged twice.",
	"Compra no confirmada. Revisa tu conexión; no se te cobrará dos veces.",
	"Kauf nicht bestätigt. Prüfe deine Verbindung; du wirst nicht doppelt belastet.",
	"Compra não confirmada. Verifica a ligação; não serás cobrado duas vezes.",
	"Acquisto non confermato. Controlla la connessione; non verrai addebitato due volte."
)
Locale.Strings["shop.robux.unavailable"] =
	T("Indisponible pour le moment.", "Not available right now.", "No disponible por ahora.", "Gerade nicht verfügbar.", "Indisponível de momento.", "Non disponibile al momento.")
Locale.Strings["shop.robux.equip"] = T("Équiper maintenant", "Equip now", "Equipar ahora", "Jetzt ausrüsten", "Equipar agora", "Equipaggia ora")
Locale.Strings["shop.robux.try"] = T("Essayer", "Try on", "Probar", "Anprobieren", "Experimentar", "Prova")
Locale.Strings["shop.robux.contents"] = T("Contenu", "Contents", "Contenido", "Inhalt", "Conteúdo", "Contenuto")
Locale.Strings["shop.err.season_ending"] = T(
	"La saison se termine bientôt : ce pass n'est plus en vente.",
	"The season ends soon: this pass is no longer on sale.",
	"La temporada termina pronto: este pase ya no está a la venta.",
	"Die Saison endet bald: Dieser Pass ist nicht mehr erhältlich.",
	"A temporada termina em breve: este passe já não está à venda.",
	"La stagione sta per finire: questo pass non è più in vendita."
)
Locale.Strings["color.snow"] = T("Blanc neige", "Snow white", "Blanco nieve", "Schneeweiß", "Branco neve", "Bianco neve")
Locale.Strings["color.alpine_red"] = T("Rouge alpin", "Alpine red", "Rojo alpino", "Alpenrot", "Vermelho alpino", "Rosso alpino")
Locale.Strings["color.glacier_blue"] = T("Bleu glacier", "Glacier blue", "Azul glaciar", "Gletscherblau", "Azul glaciar", "Blu ghiacciaio")
Locale.Strings["color.pine_green"] = T("Vert sapin", "Pine green", "Verde abeto", "Tannengrün", "Verde pinheiro", "Verde abete")
Locale.Strings["color.sunset_orange"] = T("Orange couchant", "Sunset orange", "Naranja atardecer", "Abendorange", "Laranja pôr do sol", "Arancio tramonto")
Locale.Strings["color.aurora_violet"] = T("Violet aurore", "Aurora violet", "Violeta aurora", "Polarlicht-Violett", "Violeta aurora", "Viola aurora")
Locale.Strings["color.graphite"] = T("Graphite", "Graphite", "Grafito", "Graphit", "Grafite", "Grafite")
Locale.Strings["color.gold"] = T("Or", "Gold", "Oro", "Gold", "Ouro", "Oro")
Locale.Strings["shop.err.no_pass"] = T(
	"Réservé au passe Station VIP.",
	"Reserved for the Resort VIP pass.",
	"Reservado al pase Estación VIP.",
	"Dem Stations-VIP-Pass vorbehalten.",
	"Reservado ao passe Estação VIP.",
	"Riservato al pass Stazione VIP."
)
Locale.Strings["shop.err.bad_color"] = T("Couleur inconnue.", "Unknown color.", "Color desconocido.", "Unbekannte Farbe.", "Cor desconhecida.", "Colore sconosciuto.")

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
