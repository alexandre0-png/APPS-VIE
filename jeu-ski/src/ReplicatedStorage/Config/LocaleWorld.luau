--!strict
-- Config/LocaleWorld : noms des lieux du monde (pistes, remontées, points d'intérêt, zones de carte). Session Montagne.
-- Fusionné dans Config/Locale.Strings comme LocaleUI. Forme compacte : k(clé, fr, en, es, de, pt, it). Les noms propres restent identiques.
local Strings: { [string]: { [string]: string } } = {}

local function k(key: string, fr: string, en: string, es: string, de: string, pt: string, it: string)
	Strings[key] = { fr = fr, en = en, es = es, de = de, pt = pt, it = it }
end
local function same(key: string, name: string)
	k(key, name, name, name, name, name, name)
end

-- Pistes (la piste d'essai « track.piste_test.name » est dans LocaleUI).
same("track.verte_ecureuils.name", "Les Écureuils")
k("track.verte_prairie.name", "La Prairie", "The Prairie", "La Pradera", "Die Prärie", "A Pradaria", "La Prateria")
k("track.verte_sousbois.name", "Sous-Bois", "Woodland", "Bajo el Bosque", "Im Unterholz", "Sob a Floresta", "Sottobosco")
k("track.verte_retour.name", "Retour au Village", "Back to Village", "Regreso al Pueblo", "Zurück ins Dorf", "Regresso à Aldeia", "Ritorno al Villaggio")
k("track.verte_petitpas.name", "Le Petit Pas", "First Steps", "Primeros Pasos", "Erste Schritte", "Primeiros Passos", "Primi Passi")
k("track.verte_veillee.name", "Veillée", "Evening Glow", "Velada", "Abendlicht", "Serão", "Serata")

k("track.bleue_meleze.name", "Mélèze Doré", "Golden Larch", "Alerce Dorado", "Goldlärche", "Lariço Dourado", "Larice Dorato")
k("track.bleue_cime.name", "Cime des Mélèzes", "Larch Summit", "Cima de los Alerces", "Lärchengipfel", "Cume dos Lariços", "Cima dei Larici")
k("track.bleue_combe.name", "Combe Blanche", "White Hollow", "Hondonada Blanca", "Weiße Mulde", "Vale Branco", "Conca Bianca")
k("track.bleue_vallee.name", "La Vallée", "The Valley Run", "El Valle", "Talabfahrt", "A Descida do Vale", "La Valle")

same("track.snowpark_lepark.name", "Le Park")
-- Lot 3 : pistes rouges, noires et itinéraires freeride (Mélèzes)
k("track.rouge_panorama.name", "Panorama des Mélèzes", "Larch Panorama", "Panorama de los Alerces", "Lärchenpanorama", "Panorama dos Lariços", "Panorama dei Larici")
k("track.noire_couloir.name", "Couloir de l'Aiguille", "Needle Chute", "Corredor de la Aguja", "Nadelrinne", "Corredor da Agulha", "Canale dell'Aguglia")
k("track.rouge_chamois.name", "Piste du Chamois", "Chamois Run", "Pista del Rebeco", "Gämsenpiste", "Pista do Camurça", "Pista del Camoscio")
k("track.noire_bosses.name", "Mur des Bosses", "Mogul Wall", "Muro de los Baches", "Buckelwand", "Muro das Valas", "Muro delle Gobbe")
k("track.rouge_lac.name", "Descente du Lac", "Lake Descent", "Descenso del Lago", "Seeabfahrt", "Descida do Lago", "Discesa del Lago")
k("track.freeride_combe.name", "Combe Est", "East Hollow", "Hondonada Este", "Ostmulde", "Vale Leste", "Conca Est")
k("track.freeride_marmottes.name", "Couloir des Marmottes", "Marmot Chute", "Corredor de las Marmotas", "Murmeltierrinne", "Corredor das Marmotas", "Canale delle Marmotte")
-- Panneaux de piste et de danger (SignPlan / SignBuilder) : traduits côté client par World/SignLocalizer.
k("difficulty.green", "Verte", "Green", "Verde", "Grün", "Verde", "Verde")
k("difficulty.blue", "Bleue", "Blue", "Azul", "Blau", "Azul", "Blu")
k("difficulty.red", "Rouge", "Red", "Roja", "Rot", "Vermelha", "Rossa")
k("difficulty.black", "Noire", "Black", "Negra", "Schwarz", "Preta", "Nera")
k("difficulty.freeride", "Freeride", "Freeride", "Freeride", "Freeride", "Freeride", "Freeride")
k("difficulty.snowpark", "Snowpark", "Snowpark", "Snowpark", "Snowpark", "Snowpark", "Snowpark")
k("sign.departs", "Départs", "Starts", "Salidas", "Starts", "Partidas", "Partenze")
k("board.departs.action", "Carte des départs", "Start map", "Mapa de salidas", "Startkarte", "Mapa de partidas", "Mappa delle partenze")
k("sign.finish", "Arrivée", "Finish", "Meta", "Ziel", "Chegada", "Arrivo")
k("sign.bump", "Bosse", "Bump", "Bache", "Buckel", "Vala", "Gobba")
k("sign.jump", "Saut", "Jump", "Salto", "Sprung", "Salto", "Salto")
k("sign.deepSnow", "Neige profonde", "Deep snow", "Nieve profunda", "Tiefschnee", "Neve profunda", "Neve profonda")
k("sign.avalanche", "Risque d'avalanche", "Avalanche risk", "Riesgo de avalancha", "Lawinengefahr", "Risco de avalancha", "Rischio valanghe")
same("sign.turnRight", "→")
same("sign.turnLeft", "←")
k("sign.limit", "Limite de zone", "Zone limit", "Límite de zona", "Zonengrenze", "Limite da zona", "Limite della zona")
k("sign.moguls", "Bosses", "Moguls", "Baches", "Buckel", "Valas", "Gobbe")
k("sign.rocks", "Rochers", "Rocks", "Rocas", "Felsen", "Rochas", "Rocce")
k(
	"sign.freerideEntry",
	"Hors-piste : non balisé, non damé",
	"Off-piste: unmarked, ungroomed",
	"Fuera de pista: sin balizar ni pisar",
	"Off-Piste: nicht markiert, nicht präpariert",
	"Fora de pista: sem sinalização nem preparação",
	"Fuoripista: non segnalato, non battuto"
)
k("sign.freerideExit", "Sortie de secours →", "Emergency exit →", "Salida de emergencia →", "Notausgang →", "Saída de emergência →", "Uscita di emergenza →")

-- Salon Station VIP (confort et cosmétique, aucun avantage de puissance)
-- Signalétique du village (Config/Village.signs) : la flèche est ajoutée par VillageBuilder ; {n} = niveau d'accès réel.
k("sign.beginners", "Débutants", "Beginners", "Principiantes", "Anfänger", "Principiantes", "Principianti")
k(
	"sign.beginners.both",
	"Le Petit Pas · Les Écureuils",
	"First Steps · Les Écureuils",
	"Primeros Pasos · Les Écureuils",
	"Erste Schritte · Les Écureuils",
	"Primeiros Passos · Les Écureuils",
	"Primi Passi · Les Écureuils"
)
k("sign.gondola", "Télécabine", "Gondola", "Telecabina", "Gondelbahn", "Telecabina", "Cabinovia")
k("sign.level", "Niveau {n}", "Level {n}", "Nivel {n}", "Stufe {n}", "Nível {n}", "Livello {n}")
k("sign.office", "Office des pistes", "Slopes office", "Oficina de pistas", "Pistenbüro", "Gabinete das pistas", "Ufficio piste")
k("sign.rental", "Location", "Rental", "Alquiler", "Verleih", "Aluguer", "Noleggio")
k("sign.vip", "Salon VIP", "VIP Lounge", "Salón VIP", "VIP-Lounge", "Salão VIP", "Salotto VIP")
k("sign.vipReserved", "Réservé Station VIP", "Station VIP only", "Reservado Station VIP", "Nur für Station VIP", "Reservado Station VIP", "Riservato Station VIP")
k(
	"vip.denied",
	"Salon réservé aux possesseurs de la Station VIP.",
	"Lounge reserved for Station VIP owners.",
	"Salón reservado a los poseedores de Station VIP.",
	"Lounge nur für Station-VIP-Besitzer.",
	"Salão reservado aos donos do Station VIP.",
	"Salone riservato ai possessori di Station VIP."
)
k(
	"vip.welcome",
	"Bienvenue au salon Station VIP.",
	"Welcome to the Station VIP lounge.",
	"Bienvenido al salón Station VIP.",
	"Willkommen in der Station-VIP-Lounge.",
	"Bem-vindo ao salão Station VIP.",
	"Benvenuto nel salone Station VIP."
)
k("vip.prompt", "Station VIP", "Station VIP", "Station VIP", "Station VIP", "Station VIP", "Station VIP")

-- Remontées : prompt, bandeau d'attente, toasts de refus/fin (clés lift.*)
k("lift.board", "Monter", "Board", "Subir", "Einsteigen", "Embarcar", "Sali")
k("lift.hud.next", "Prochain siège dans {n} s", "Next seat in {n} s", "Próximo asiento en {n} s", "Nächster Sitz in {n} s", "Próximo assento em {n} s", "Prossimo posto tra {n} s")
k("lift.cancel.btn", "Annuler", "Cancel", "Cancelar", "Abbrechen", "Cancelar", "Annulla")
k(
	"lift.err.complet",
	"Remontée complète, réessaie dans un instant.",
	"Lift is full, try again in a moment.",
	"Remonte llena, inténtalo en un momento.",
	"Lift voll, versuche es gleich noch einmal.",
	"Remontada cheia, tenta novamente daqui a pouco.",
	"Impianto pieno, riprova tra poco."
)
k(
	"lift.err.licence",
	"Niveau ou licence insuffisant pour cette remontée.",
	"Level or licence too low for this lift.",
	"Nivel o licencia insuficiente para esta remonte.",
	"Level oder Lizenz für diesen Lift zu niedrig.",
	"Nível ou licença insuficiente para esta remontada.",
	"Livello o licenza insufficiente per questo impianto."
)
k(
	"lift.err.left",
	"Tu t'es éloigné de la gare : embarquement annulé.",
	"You moved away from the station: boarding cancelled.",
	"Te alejaste de la estación: embarque cancelado.",
	"Du hast die Station verlassen: Einstieg abgebrochen.",
	"Afastaste-te da estação: embarque cancelado.",
	"Ti sei allontanato dalla stazione: imbarco annullato."
)
k(
	"lift.err.desync",
	"Trajet interrompu : retour à la gare.",
	"Ride interrupted: back to the station.",
	"Trayecto interrumpido: vuelta a la estación.",
	"Fahrt unterbrochen: zurück zur Station.",
	"Trajeto interrompido: volta à estação.",
	"Corsa interrotta: ritorno alla stazione."
)
k("lift.err.closed", "Remontée fermée.", "Lift closed.", "Remonte cerrada.", "Lift geschlossen.", "Remontada fechada.", "Impianto chiuso.")
k("lift.ok.cancelled", "Embarquement annulé.", "Boarding cancelled.", "Embarque cancelado.", "Einstieg abgebrochen.", "Embarque cancelado.", "Imbarco annullato.")

-- Remontées (noms)
k("lift.teleski_test.name", "Téléski d'essai", "Test T-bar", "Telesquí de prueba", "Testlift", "Teleski de teste", "Skilift di prova")
k("lift.tapis_petitpas.name", "Le Petit Pas", "First Steps Carpet", "Cinta Primeros Pasos", "Zauberteppich Erste Schritte", "Tapete Primeiros Passos", "Tappeto Primi Passi")
k("lift.tapis_flocon.name", "Le Flocon", "The Snowflake", "El Copo", "Die Schneeflocke", "O Floco", "Il Fiocco")
same("lift.teleski_ecureuils.name", "Les Écureuils")
k("lift.telecabine_village.name", "Express du Village", "Village Express", "Exprés del Pueblo", "Dorf-Express", "Expresso da Aldeia", "Espresso del Villaggio")
same("lift.telesiege_melezes.name", "Les Mélèzes")
same("lift.telesiege_park.name", "Le Park")
k("lift.telesiege_crete.name", "Crête Blanche", "White Ridge", "Cresta Blanca", "Weißer Grat", "Crista Branca", "Cresta Bianca")
k("lift.teleski_couloir.name", "Le Couloir", "The Couloir", "El Corredor", "Die Rinne", "O Corredor", "Il Canalone")

-- Points d'exploration (Descent/ExplorationPois, serveur)
k("poi.belvedere_prairie.name", "Belvédère de la Prairie", "Prairie Lookout", "Mirador de la Pradera", "Aussichtspunkt Prärie", "Miradouro da Pradaria", "Belvedere della Prateria")
k("poi.clairiere_ecureuils.name", "Clairière des Écureuils", "Squirrel Glade", "Claro de las Ardillas", "Eichhörnchen-Lichtung", "Clareira dos Esquilos", "Radura degli Scoiattoli")
k("poi.sentier_veillee.name", "Sentier de la Veillée", "Evening Trail", "Sendero de la Velada", "Abendpfad", "Trilho do Serão", "Sentiero della Serata")
k("poi.sentier_nursery.name", "Sentier de la nursery", "Nursery Trail", "Sendero de iniciación", "Anfängerpfad", "Trilho de iniciação", "Sentiero dei principianti")
k("poi.arene_neige.name", "Arène de neige", "Snow Arena", "Arena de nieve", "Schneearena", "Arena de neve", "Arena di neve")
k("poi.gare_melezes.name", "Gare des Mélèzes", "Larch Station", "Estación de los Alerces", "Lärchenstation", "Estação dos Lariços", "Stazione dei Larici")
k("poi.cachette_combe.name", "Cachette de la Combe", "Hollow Hideout", "Escondite de la Hondonada", "Versteck der Mulde", "Esconderijo do Vale", "Nascondiglio della Conca")
k("poi.sommet_melezes.name", "Sommet des Mélèzes", "Larch Peak", "Cumbre de los Alerces", "Lärchengipfel", "Pico dos Lariços", "Vetta dei Larici")
k("poi.refuge_sommet.name", "Refuge du Sommet", "Summit Hut", "Refugio de la Cumbre", "Gipfelhütte", "Refúgio do Cume", "Rifugio della Vetta")
k("poi.belvedere_panorama.name", "Belvédère du Panorama", "Panorama Viewpoint", "Mirador del Panorama", "Panoramablick", "Miradouro do Panorama", "Belvedere del Panorama")
k("poi.combe_secrete.name", "Combe Secrète", "Secret Hollow", "Hondonada Secreta", "Geheime Mulde", "Vale Secreto", "Conca Segreta")
k("poi.lac_gele.name", "Lac gelé", "Frozen Lake", "Lago helado", "Gefrorener See", "Lago congelado", "Lago ghiacciato")
k("poi.vallee_belvedere.name", "Belvédère de la Vallée", "Valley Overlook", "Mirador del Valle", "Talblick", "Miradouro do Vale", "Belvedere della Valle")

-- Arènes de bataille de neige
k("arena.arene_neige.name", "Arène de neige", "Snow Arena", "Arena de nieve", "Schneearena", "Arena de neve", "Arena di neve")

-- Carte : lieux et zones
k("map.poi.village.name", "Village", "Village", "Pueblo", "Dorf", "Aldeia", "Villaggio")
k("map.poi.vip.name", "Salon VIP", "VIP Lounge", "Salón VIP", "VIP-Lounge", "Salão VIP", "Salotto VIP")
k("map.zone.village.name", "Village", "Village", "Pueblo", "Dorf", "Aldeia", "Villaggio")
k("map.zone.arene.name", "Arène de neige", "Snow Arena", "Arena de nieve", "Schneearena", "Arena de neve", "Arena di neve")
k("map.zone.melezes.name", "Mélèzes", "The Larches", "Los Alerces", "Die Lärchen", "Os Lariços", "I Larici")
k("map.zone.park.name", "Le Park", "The Park", "El Parque", "Der Park", "O Parque", "Il Parco")
k("map.zone.prairie.name", "Prairie", "The Prairie", "La Pradera", "Die Prärie", "A Pradaria", "La Prateria")

return Strings
