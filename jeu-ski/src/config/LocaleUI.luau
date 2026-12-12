-- Config/LocaleUI : textes de l'interface (clés « ui.* », « track.* », « map.* »), fusionnés dans Config/Locale.Strings.
-- Forme compacte : k(clé, fr, en, es, de, pt, it). Suffixe de clé = catégorie de longueur (voir Config/UI.LengthLimits) :
-- .btn bouton, .tag étiquette, .title titre, .label libellé, .hint indice, .body paragraphe. {nom} = paramètre.

local Strings = {}

local function k(key: string, fr: string, en: string, es: string, de: string, pt: string, it: string)
	Strings[key] = { fr = fr, en = en, es = es, de = de, pt = pt, it = it }
end

-- Commun ------------------------------------------------------------------------------------------
k("ui.common.close.btn", "Fermer", "Close", "Cerrar", "Schließen", "Fechar", "Chiudi")
k("ui.common.back.btn", "Retour", "Back", "Atrás", "Zurück", "Voltar", "Indietro")
k("ui.common.next.btn", "Suivant", "Next", "Siguiente", "Weiter", "Seguinte", "Avanti")
k("ui.common.on.btn", "Activé", "On", "Activado", "An", "Ativado", "Attivo")
k("ui.common.off.btn", "Désactivé", "Off", "Desactivado", "Aus", "Desativado", "Spento")
k("ui.common.defaults.btn", "Par défaut", "Defaults", "Predeterminado", "Standard", "Predefinição", "Predefiniti")
k("ui.menu.open.btn", "Menu", "Menu", "Menú", "Menü", "Menu", "Menu")
k("ui.soon.tag", "Bientôt", "Soon", "Pronto", "Bald", "Em breve", "Presto")
k(
	"ui.soon.title",
	"Bientôt disponible",
	"Coming soon",
	"Próximamente",
	"Demnächst verfügbar",
	"Em breve",
	"Prossimamente"
)
k(
	"ui.soon.body",
	"Cet écran arrivera dans une prochaine mise à jour. Aucun achat ni action n'est possible pour l'instant.",
	"This screen will arrive in a future update. No purchase or action is possible for now.",
	"Esta pantalla llegará en una próxima actualización. Por ahora no es posible comprar ni actuar.",
	"Dieser Bildschirm kommt in einem späteren Update. Vorerst sind weder Käufe noch Aktionen möglich.",
	"Este ecrã chegará numa próxima atualização. Por agora não é possível comprar nem agir.",
	"Questa schermata arriverà in un prossimo aggiornamento. Per ora non è possibile acquistare né agire."
)

-- Navigation --------------------------------------------------------------------------------------
k("ui.nav.play.btn", "Jouer", "Play", "Jugar", "Spielen", "Jogar", "Gioca")
k("ui.nav.map.btn", "Carte", "Map", "Mapa", "Karte", "Mapa", "Mappa")
k("ui.nav.equipment.btn", "Équipement", "Equipment", "Equipo", "Ausrüstung", "Equipamento", "Attrezzatura")
k("ui.nav.shop.btn", "Boutique", "Shop", "Tienda", "Shop", "Loja", "Negozio")
k("ui.nav.missions.btn", "Missions", "Missions", "Misiones", "Missionen", "Missões", "Missioni")
k("ui.nav.events.btn", "Événements", "Events", "Eventos", "Events", "Eventos", "Eventi")
k("ui.nav.season.btn", "Saison", "Season", "Temporada", "Saison", "Temporada", "Stagione")
k(
	"ui.nav.leaderboards.btn",
	"Classements",
	"Rankings",
	"Clasificación",
	"Bestenlisten",
	"Classificações",
	"Classifiche"
)
k("ui.nav.profile.btn", "Profil", "Profile", "Perfil", "Profil", "Perfil", "Profilo")
k("ui.nav.settings.btn", "Paramètres", "Settings", "Ajustes", "Einstellungen", "Definições", "Impostazioni")

-- HUD ---------------------------------------------------------------------------------------------
k("ui.hud.discipline_ski.label", "Ski", "Ski", "Esquí", "Ski", "Esqui", "Sci")
k("ui.hud.discipline_snowboard.label", "Snowboard", "Snowboard", "Snowboard", "Snowboard", "Snowboard", "Snowboard")
k("ui.hud.time.label", "Temps", "Time", "Tiempo", "Zeit", "Tempo", "Tempo")
k("ui.hud.score.label", "Score", "Score", "Puntos", "Punkte", "Pontos", "Punti")
k("ui.hud.combo.label", "Combo", "Combo", "Combo", "Combo", "Combo", "Combo")
k("ui.hud.rank.label", "Position", "Position", "Posición", "Platz", "Posição", "Posizione")
k(
	"ui.hud.checkpoint.label",
	"Prochain point de contrôle",
	"Next checkpoint",
	"Próximo control",
	"Nächster Kontrollpunkt",
	"Próximo ponto",
	"Prossimo checkpoint"
)

-- Disciplines (choix du tutoriel) -----------------------------------------------------------------
k("ui.discipline.ski.btn", "Ski", "Ski", "Esquí", "Ski", "Esqui", "Sci")
k("ui.discipline.snowboard.btn", "Snowboard", "Snowboard", "Snowboard", "Snowboard", "Snowboard", "Snowboard")

-- Difficultés, remontées, lieux -------------------------------------------------------------------
k("ui.diff.green.label", "Verte", "Green", "Verde", "Grün", "Verde", "Verde")
k("ui.diff.blue.label", "Bleue", "Blue", "Azul", "Blau", "Azul", "Blu")
k("ui.diff.red.label", "Rouge", "Red", "Roja", "Rot", "Vermelha", "Rossa")
k("ui.diff.black.label", "Noire", "Black", "Negra", "Schwarz", "Preta", "Nera")
k("ui.diff.freeride.label", "Freeride", "Freeride", "Freeride", "Freeride", "Freeride", "Freeride")
k("ui.diff.night.label", "Nocturne", "Night", "Nocturna", "Nacht", "Noturna", "Notturna")
k("ui.diff.snowpark.label", "Snowpark", "Snowpark", "Snowpark", "Snowpark", "Snowpark", "Snowpark")
k("ui.lift.chairlift.label", "Télésiège", "Chairlift", "Telesilla", "Sesselbahn", "Telecadeira", "Seggiovia")
k("ui.lift.gondola.label", "Télécabine", "Gondola", "Telecabina", "Gondelbahn", "Telecabina", "Cabinovia")
k("ui.lift.tbar.label", "Téléski", "T-bar", "Telesquí", "Schlepplift", "Teleski", "Skilift")
k("ui.lift.carpet.label", "Tapis roulant", "Magic carpet", "Cinta", "Zauberteppich", "Tapete", "Tappeto")
k("ui.poi.village.label", "Village", "Village", "Pueblo", "Dorf", "Aldeia", "Villaggio")
k("ui.poi.viewpoint.label", "Point de vue", "Viewpoint", "Mirador", "Aussichtspunkt", "Miradouro", "Punto panoramico")
k("ui.poi.lodge.label", "Refuge", "Lodge", "Refugio", "Hütte", "Refúgio", "Rifugio")
k("ui.poi.park.label", "Snowpark", "Snowpark", "Snowpark", "Snowpark", "Snowpark", "Snowpark")
k("track.test_slope", "Piste d'essai", "Test slope", "Pista de prueba", "Testpiste", "Pista de teste", "Pista di prova")

-- Carte -------------------------------------------------------------------------------------------
k(
	"ui.map.title",
	"Carte de la station",
	"Resort map",
	"Mapa de la estación",
	"Stationskarte",
	"Mapa da estância",
	"Mappa della stazione"
)
k("ui.map.filter_all.btn", "Toutes", "All", "Todas", "Alle", "Todas", "Tutte")
k("ui.map.lifts.label", "Remontées", "Lifts", "Remontes", "Lifte", "Remontes", "Impianti")
k(
	"ui.map.pois.label",
	"Points d'intérêt",
	"Points of interest",
	"Puntos de interés",
	"Sehenswürdigkeiten",
	"Pontos de interesse",
	"Punti di interesse"
)
k(
	"ui.map.discovered.label",
	"Zones découvertes",
	"Discovered areas",
	"Zonas descubiertas",
	"Entdeckte Gebiete",
	"Zonas descobertas",
	"Aree scoperte"
)
k(
	"ui.map.undiscovered.label",
	"Zone inconnue",
	"Unknown area",
	"Zona desconocida",
	"Unbekanntes Gebiet",
	"Zona desconhecida",
	"Area sconosciuta"
)
k(
	"ui.map.empty.body",
	"Aucune piste n'est encore cartographiée.",
	"No run has been mapped yet.",
	"Todavía no hay pistas en el mapa.",
	"Noch keine Piste auf der Karte.",
	"Ainda não há pistas no mapa.",
	"Nessuna pista è ancora sulla mappa."
)
k(
	"ui.map.select.hint",
	"Sélectionne une piste ou un lieu.",
	"Select a run or a place.",
	"Selecciona una pista o un lugar.",
	"Wähle eine Piste oder einen Ort.",
	"Seleciona uma pista ou um local.",
	"Seleziona una pista o un luogo."
)
k(
	"ui.map.progress.label",
	"Découvert : {n}/{total}",
	"Discovered: {n}/{total}",
	"Descubierto: {n}/{total}",
	"Entdeckt: {n}/{total}",
	"Descoberto: {n}/{total}",
	"Scoperto: {n}/{total}"
)

-- Profil ------------------------------------------------------------------------------------------
k("ui.profile.coins.label", "Pièces", "Coins", "Monedas", "Münzen", "Moedas", "Monete")
k("ui.profile.tokens.label", "Jetons", "Tokens", "Fichas", "Marken", "Fichas", "Gettoni")
k("ui.profile.xp.label", "XP", "XP", "XP", "XP", "XP", "XP")
k("ui.profile.discipline.label", "Discipline", "Discipline", "Disciplina", "Disziplin", "Disciplina", "Disciplina")
k(
	"ui.profile.loading.body",
	"Chargement du profil…",
	"Loading profile…",
	"Cargando perfil…",
	"Profil wird geladen…",
	"A carregar o perfil…",
	"Caricamento del profilo…"
)

-- Paramètres --------------------------------------------------------------------------------------
k("ui.settings.group_audio.title", "Audio", "Audio", "Audio", "Audio", "Áudio", "Audio")
k("ui.settings.group_controls.title", "Commandes", "Controls", "Controles", "Steuerung", "Controlos", "Comandi")
k(
	"ui.settings.group_accessibility.title",
	"Accessibilité",
	"Accessibility",
	"Accesibilidad",
	"Barrierefreiheit",
	"Acessibilidade",
	"Accessibilità"
)
k("ui.settings.group_graphics.title", "Graphismes", "Graphics", "Gráficos", "Grafik", "Gráficos", "Grafica")
k("ui.settings.group_language.title", "Langue", "Language", "Idioma", "Sprache", "Idioma", "Lingua")
k("ui.settings.volume_music.label", "Musique", "Music", "Música", "Musik", "Música", "Musica")
k("ui.settings.volume_sfx.label", "Effets", "Effects", "Efectos", "Effekte", "Efeitos", "Effetti")
k("ui.settings.volume_ambience.label", "Ambiance", "Ambience", "Ambiente", "Atmosphäre", "Ambiente", "Ambiente")
k("ui.settings.volume_voice.label", "Voix", "Voice", "Voces", "Stimmen", "Vozes", "Voci")
k("ui.settings.volume_announcer.label", "Annonces", "Announcements", "Anuncios", "Ansagen", "Anúncios", "Annunci")
k(
	"ui.settings.camera_sensitivity.label",
	"Sensibilité caméra",
	"Camera sensitivity",
	"Sensibilidad de cámara",
	"Kameraempfindlichkeit",
	"Sensibilidade da câmara",
	"Sensibilità fotocamera"
)
k("ui.settings.assist.label", "Assistance", "Assist", "Asistencia", "Fahrhilfe", "Assistência", "Assistenza")
k("ui.settings.assist_off.btn", "Aucune", "Off", "Ninguna", "Aus", "Nenhuma", "Nessuna")
k("ui.settings.assist_light.btn", "Légère", "Light", "Ligera", "Leicht", "Ligeira", "Leggera")
k("ui.settings.assist_strong.btn", "Forte", "Strong", "Fuerte", "Stark", "Forte", "Forte")
k(
	"ui.settings.reduce_effects.label",
	"Réduire les effets",
	"Reduce effects",
	"Reducir efectos",
	"Effekte reduzieren",
	"Reduzir efeitos",
	"Riduci gli effetti"
)
k(
	"ui.settings.reduce_camera_motion.label",
	"Réduire les mouvements de caméra",
	"Reduce camera motion",
	"Reducir movimiento de cámara",
	"Kamerabewegung reduzieren",
	"Reduzir movimento da câmara",
	"Riduci movimento camera"
)
k(
	"ui.settings.graphics_quality.label",
	"Qualité graphique",
	"Graphics quality",
	"Calidad gráfica",
	"Grafikqualität",
	"Qualidade gráfica",
	"Qualità grafica"
)
k("ui.settings.quality_low.btn", "Basse", "Low", "Baja", "Niedrig", "Baixa", "Bassa")
k("ui.settings.quality_medium.btn", "Moyenne", "Medium", "Media", "Mittel", "Média", "Media")
k("ui.settings.quality_high.btn", "Haute", "High", "Alta", "Hoch", "Alta", "Alta")
k("ui.settings.quality_ultra.btn", "Ultra", "Ultra", "Ultra", "Ultra", "Ultra", "Ultra")
k(
	"ui.settings.tutorial_replay.btn",
	"Revoir le tutoriel",
	"Replay tutorial",
	"Repetir tutorial",
	"Tutorial wiederholen",
	"Repetir tutorial",
	"Ripeti il tutorial"
)

-- Commandes tactiles (utilisées dans les indices du tutoriel) -------------------------------------
k(
	"ui.input.touch_accelerate.label",
	"Joystick vers le haut",
	"Joystick up",
	"Joystick arriba",
	"Joystick nach oben",
	"Joystick para cima",
	"Joystick in alto"
)
k(
	"ui.input.touch_turn.label",
	"Joystick gauche/droite",
	"Joystick left/right",
	"Joystick izq./der.",
	"Joystick links/rechts",
	"Joystick esq./dir.",
	"Joystick sinistra/destra"
)
k(
	"ui.input.touch_brake.label",
	"Bouton Frein",
	"Brake button",
	"Botón de freno",
	"Bremsknopf",
	"Botão de travão",
	"Pulsante freno"
)
k(
	"ui.input.touch_jump.label",
	"Bouton Saut",
	"Jump button",
	"Botón de salto",
	"Sprungknopf",
	"Botão de salto",
	"Pulsante salto"
)

-- Tutoriel : chrome -------------------------------------------------------------------------------
k(
	"ui.tuto.offer.title",
	"Bienvenue à la station",
	"Welcome to the resort",
	"Bienvenido a la estación",
	"Willkommen im Skigebiet",
	"Bem-vindo à estância",
	"Benvenuto alla stazione"
)
k(
	"ui.tuto.offer.body",
	"Un court tutoriel de 12 étapes t'attend. Tu peux le passer à tout moment.",
	"A short 12-step tutorial awaits. You can skip it at any time.",
	"Te espera un tutorial corto de 12 pasos. Puedes omitirlo en cualquier momento.",
	"Ein kurzes Tutorial mit 12 Schritten wartet. Du kannst es jederzeit überspringen.",
	"Um tutorial curto de 12 passos espera-te. Podes saltá-lo a qualquer momento.",
	"Ti aspetta un breve tutorial di 12 passi. Puoi saltarlo in qualsiasi momento."
)
k("ui.tuto.start.btn", "Commencer", "Start", "Empezar", "Starten", "Começar", "Inizia")
k(
	"ui.tuto.skip_all.btn",
	"Passer le tutoriel",
	"Skip tutorial",
	"Omitir tutorial",
	"Tutorial überspringen",
	"Saltar tutorial",
	"Salta il tutorial"
)
k(
	"ui.tuto.progress.label",
	"Étape {n}/{total}",
	"Step {n}/{total}",
	"Paso {n}/{total}",
	"Schritt {n}/{total}",
	"Passo {n}/{total}",
	"Passo {n}/{total}"
)
k(
	"ui.tuto.done.title",
	"Tutoriel terminé",
	"Tutorial complete",
	"Tutorial completado",
	"Tutorial abgeschlossen",
	"Tutorial concluído",
	"Tutorial completato"
)
k(
	"ui.tuto.done.body",
	"Tu es prêt. Ouvre le menu à tout moment pour retrouver la carte et les réglages.",
	"You are ready. Open the menu at any time to find the map and settings.",
	"Ya estás listo. Abre el menú en cualquier momento para ver el mapa y los ajustes.",
	"Du bist bereit. Öffne jederzeit das Menü für Karte und Einstellungen.",
	"Estás pronto. Abre o menu a qualquer momento para ver o mapa e as definições.",
	"Sei pronto. Apri il menu in qualsiasi momento per mappa e impostazioni."
)
k(
	"ui.tuto.input.hint",
	"Commande : {input}",
	"Control: {input}",
	"Control: {input}",
	"Steuerung: {input}",
	"Comando: {input}",
	"Comando: {input}"
)

-- Tutoriel : 12 étapes ----------------------------------------------------------------------------
k(
	"ui.tuto.village.title",
	"Bienvenue au village",
	"Welcome to the village",
	"Bienvenido al pueblo",
	"Willkommen im Dorf",
	"Bem-vindo à aldeia",
	"Benvenuto al villaggio"
)
k(
	"ui.tuto.village.body",
	"Le village est ton point de départ. Regarde autour de toi, puis ouvre le menu pour tout retrouver.",
	"The village is your starting point. Look around, then open the menu to find everything.",
	"El pueblo es tu punto de partida. Mira a tu alrededor y abre el menú para encontrarlo todo.",
	"Das Dorf ist dein Startpunkt. Sieh dich um und öffne das Menü, um alles zu finden.",
	"A aldeia é o teu ponto de partida. Olha em redor e abre o menu para encontrares tudo.",
	"Il villaggio è il tuo punto di partenza. Guardati intorno e apri il menu per trovare tutto."
)
k(
	"ui.tuto.discipline.title",
	"Ski ou snowboard",
	"Ski or snowboard",
	"Esquí o snowboard",
	"Ski oder Snowboard",
	"Esqui ou snowboard",
	"Sci o snowboard"
)
k(
	"ui.tuto.discipline.body",
	"Choisis ta discipline. Tu pourras en changer plus tard.",
	"Pick your discipline. You can change it later.",
	"Elige tu disciplina. Podrás cambiarla más adelante.",
	"Wähle deine Disziplin. Du kannst sie später ändern.",
	"Escolhe a tua disciplina. Podes mudá-la mais tarde.",
	"Scegli la tua disciplina. Potrai cambiarla più tardi."
)
k(
	"ui.tuto.equipment.title",
	"Ton équipement",
	"Your equipment",
	"Tu equipo",
	"Deine Ausrüstung",
	"O teu equipamento",
	"La tua attrezzatura"
)
k(
	"ui.tuto.equipment.body",
	"Ton matériel de départ est gratuit. Tu en débloqueras d'autre en jouant.",
	"Your starter gear is free. You will unlock more by playing.",
	"Tu equipo inicial es gratis. Desbloquearás más jugando.",
	"Deine Startausrüstung ist kostenlos. Weitere schaltest du durchs Spielen frei.",
	"O teu equipamento inicial é grátis. Vais desbloquear mais ao jogar.",
	"L'attrezzatura iniziale è gratuita. Ne sbloccherai altra giocando."
)
k("ui.tuto.accelerate.title", "Accélérer", "Accelerate", "Acelerar", "Beschleunigen", "Acelerar", "Accelerare")
k(
	"ui.tuto.accelerate.body",
	"Pousse pour prendre de la vitesse sur la pente.",
	"Push to pick up speed on the slope.",
	"Empuja para ganar velocidad en la pendiente.",
	"Stoße dich ab, um am Hang Tempo aufzunehmen.",
	"Empurra para ganhares velocidade na encosta.",
	"Spingi per prendere velocità sul pendio."
)
k("ui.tuto.turn.title", "Tourner", "Turn", "Girar", "Kurven", "Virar", "Curvare")
k(
	"ui.tuto.turn.body",
	"Incline ta trajectoire pour tourner et garder le contrôle.",
	"Lean into your line to turn and stay in control.",
	"Inclina tu trayectoria para girar y mantener el control.",
	"Neige deine Linie, um zu kurven und die Kontrolle zu behalten.",
	"Inclina a trajetória para virar e manter o controlo.",
	"Inclina la traiettoria per curvare e restare in controllo."
)
k("ui.tuto.brake.title", "Freiner", "Brake", "Frenar", "Bremsen", "Travar", "Frenare")
k(
	"ui.tuto.brake.body",
	"Freine avant les virages serrés pour rester maître de ta vitesse.",
	"Brake before tight turns to stay in charge of your speed.",
	"Frena antes de las curvas cerradas para controlar tu velocidad.",
	"Bremse vor engen Kurven, um dein Tempo zu beherrschen.",
	"Trava antes das curvas fechadas para controlares a velocidade.",
	"Frena prima delle curve strette per controllare la velocità."
)
k("ui.tuto.jump.title", "Sauter", "Jump", "Saltar", "Springen", "Saltar", "Saltare")
k(
	"ui.tuto.jump.body",
	"Saute les bosses et les tremplins, puis garde ton équilibre à la réception.",
	"Jump bumps and ramps, then keep your balance on landing.",
	"Salta baches y rampas y mantén el equilibrio al aterrizar.",
	"Springe über Buckel und Schanzen und halte bei der Landung das Gleichgewicht.",
	"Salta lombas e rampas e mantém o equilíbrio na aterragem.",
	"Salta dossi e trampolini e mantieni l'equilibrio all'atterraggio."
)
k(
	"ui.tuto.first_run.title",
	"Première piste",
	"First run",
	"Primera pista",
	"Erste Abfahrt",
	"Primeira pista",
	"Prima pista"
)
k(
	"ui.tuto.first_run.body",
	"Prends la piste d'essai et descends jusqu'en bas pour trouver ton rythme.",
	"Take the test slope and ride to the bottom to find your rhythm.",
	"Toma la pista de prueba y baja hasta el final para encontrar tu ritmo.",
	"Nimm die Testpiste und fahre ins Tal, um deinen Rhythmus zu finden.",
	"Apanha a pista de teste e desce até ao fim para encontrares o teu ritmo.",
	"Prendi la pista di prova e scendi fino in fondo per trovare il ritmo."
)
k("ui.tuto.race.title", "Les courses", "Races", "Carreras", "Rennen", "Corridas", "Gare")
k(
	"ui.tuto.race.body",
	"En course, ton temps est chronométré et tu es classé. Franchis chaque point de contrôle.",
	"In a race you are timed and ranked. Pass every checkpoint.",
	"En carrera te cronometran y te clasifican. Pasa por cada control.",
	"Im Rennen wirst du gestoppt und platziert. Passiere jeden Kontrollpunkt.",
	"Numa corrida és cronometrado e classificado. Passa por todos os pontos de controlo.",
	"In gara sei cronometrato e classificato. Supera ogni checkpoint."
)
k(
	"ui.tuto.battle.title",
	"Bataille de neige",
	"Snow battle",
	"Batalla de nieve",
	"Schneeballschlacht",
	"Batalha de neve",
	"Battaglia di neve"
)
k(
	"ui.tuto.battle.body",
	"Affronte d'autres joueurs en lançant des boules de neige dans une arène.",
	"Face other players by throwing snowballs in an arena.",
	"Enfréntate a otros jugadores lanzando bolas de nieve en una arena.",
	"Tritt in einer Arena mit Schneebällen gegen andere Spieler an.",
	"Enfrenta outros jogadores a lançar bolas de neve numa arena.",
	"Sfida altri giocatori lanciando palle di neve in un'arena."
)
k("ui.tuto.map.title", "La carte", "The map", "El mapa", "Die Karte", "O mapa", "La mappa")
k(
	"ui.tuto.map.body",
	"Ouvre la carte pour voir les pistes, les remontées et les zones déjà découvertes.",
	"Open the map to see runs, lifts and the areas you have discovered.",
	"Abre el mapa para ver pistas, remontes y las zonas descubiertas.",
	"Öffne die Karte, um Pisten, Lifte und entdeckte Gebiete zu sehen.",
	"Abre o mapa para veres pistas, remontes e as zonas descobertas.",
	"Apri la mappa per vedere piste, impianti e aree scoperte."
)
k(
	"ui.tuto.missions_shop.title",
	"Missions et boutique",
	"Missions and shop",
	"Misiones y tienda",
	"Missionen und Shop",
	"Missões e loja",
	"Missioni e negozio"
)
k(
	"ui.tuto.missions_shop.body",
	"Les missions te donnent des objectifs. La boutique propose du matériel et des cosmétiques.",
	"Missions give you goals. The shop offers gear and cosmetics.",
	"Las misiones te dan objetivos. La tienda ofrece equipo y cosméticos.",
	"Missionen geben dir Ziele. Der Shop bietet Ausrüstung und Kosmetik.",
	"As missões dão-te objetivos. A loja oferece equipamento e cosméticos.",
	"Le missioni ti danno obiettivi. Il negozio offre attrezzatura e cosmetici."
)

return Strings
