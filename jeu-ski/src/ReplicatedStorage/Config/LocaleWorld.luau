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

-- Remontées
k("lift.teleski_test.name", "Téléski d'essai", "Test T-bar", "Telesquí de prueba", "Testlift", "Teleski de teste", "Skilift di prova")
k("lift.tapis_petitpas.name", "Le Petit Pas", "First Steps Carpet", "Cinta Primeros Pasos", "Zauberteppich Erste Schritte", "Tapete Primeiros Passos", "Tappeto Primi Passi")
k("lift.tapis_flocon.name", "Le Flocon", "The Snowflake", "El Copo", "Die Schneeflocke", "O Floco", "Il Fiocco")
same("lift.teleski_ecureuils.name", "Les Écureuils")
k("lift.telecabine_village.name", "Express du Village", "Village Express", "Exprés del Pueblo", "Dorf-Express", "Expresso da Aldeia", "Espresso del Villaggio")
same("lift.telesiege_melezes.name", "Les Mélèzes")
same("lift.telesiege_park.name", "Le Park")
k("lift.telesiege_crete.name", "Crête Blanche", "White Ridge", "Cresta Blanca", "Weißer Grat", "Crista Branca", "Cresta Bianca")
k("lift.teleski_couloir.name", "Le Couloir", "The Couloir", "El Corredor", "Die Rinne", "O Corredor", "Il Canalone")

-- Points d'exploration (Config/Exploration)
k("poi.belvedere_prairie.name", "Belvédère de la Prairie", "Prairie Lookout", "Mirador de la Pradera", "Aussichtspunkt Prärie", "Miradouro da Pradaria", "Belvedere della Prateria")
k("poi.clairiere_ecureuils.name", "Clairière des Écureuils", "Squirrel Glade", "Claro de las Ardillas", "Eichhörnchen-Lichtung", "Clareira dos Esquilos", "Radura degli Scoiattoli")
k("poi.sentier_veillee.name", "Sentier de la Veillée", "Evening Trail", "Sendero de la Velada", "Abendpfad", "Trilho do Serão", "Sentiero della Serata")
k("poi.sentier_nursery.name", "Sentier de la nursery", "Nursery Trail", "Sendero de iniciación", "Anfängerpfad", "Trilho de iniciação", "Sentiero dei principianti")
k("poi.arene_neige.name", "Arène de neige", "Snow Arena", "Arena de nieve", "Schneearena", "Arena de neve", "Arena di neve")
k("poi.gare_melezes.name", "Gare des Mélèzes", "Larch Station", "Estación de los Alerces", "Lärchenstation", "Estação dos Lariços", "Stazione dei Larici")
k("poi.cachette_combe.name", "Cachette de la Combe", "Hollow Hideout", "Escondite de la Hondonada", "Versteck der Mulde", "Esconderijo do Vale", "Nascondiglio della Conca")
k("poi.sommet_melezes.name", "Sommet des Mélèzes", "Larch Peak", "Cumbre de los Alerces", "Lärchengipfel", "Pico dos Lariços", "Vetta dei Larici")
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
