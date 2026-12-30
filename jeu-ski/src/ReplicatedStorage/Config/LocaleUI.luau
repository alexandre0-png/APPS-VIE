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
k("ui.soon.title", "Bientôt disponible", "Coming soon", "Próximamente", "Demnächst verfügbar", "Em breve", "Prossimamente")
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
k("ui.nav.leaderboards.btn", "Classements", "Rankings", "Clasificación", "Bestenlisten", "Classificações", "Classifiche")
k("ui.nav.profile.btn", "Profil", "Profile", "Perfil", "Profil", "Perfil", "Profilo")
k("ui.nav.settings.btn", "Paramètres", "Settings", "Ajustes", "Einstellungen", "Definições", "Impostazioni")

-- HUD ---------------------------------------------------------------------------------------------
k("ui.hud.discipline_ski.label", "Ski", "Ski", "Esquí", "Ski", "Esqui", "Sci")
k("ui.hud.discipline_snowboard.label", "Snowboard", "Snowboard", "Snowboard", "Snowboard", "Snowboard", "Snowboard")
k("ui.hud.score.label", "Score", "Score", "Puntos", "Punkte", "Pontos", "Punti")
k("ui.hud.combo.label", "Combo", "Combo", "Combo", "Combo", "Combo", "Combo")
k("ui.hud.rank.label", "Position", "Position", "Posición", "Platz", "Posição", "Posizione")
k("ui.hud.checkpoint.label", "Prochain point de contrôle", "Next checkpoint", "Próximo control", "Nächster Kontrollpunkt", "Próximo ponto", "Prossimo checkpoint")

-- Disciplines (choix du tutoriel) -----------------------------------------------------------------
k("ui.discipline.ski.btn", "Ski", "Ski", "Esquí", "Ski", "Esqui", "Sci")
k("ui.discipline.snowboard.btn", "Snowboard", "Snowboard", "Snowboard", "Snowboard", "Snowboard", "Snowboard")
k("ui.settings.discipline.label", "Discipline", "Discipline", "Disciplina", "Disziplin", "Disciplina", "Disciplina")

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
k("track.piste_test.name", "Piste d'essai", "Test slope", "Pista de prueba", "Testpiste", "Pista de teste", "Pista di prova")

-- Carte -------------------------------------------------------------------------------------------
k("ui.map.title", "Carte de la station", "Resort map", "Mapa de la estación", "Stationskarte", "Mapa da estância", "Mappa della stazione")
k("ui.map.filter_all.btn", "Toutes", "All", "Todas", "Alle", "Todas", "Tutte")
k("ui.map.discovered.label", "Zones découvertes", "Discovered areas", "Zonas descubiertas", "Entdeckte Gebiete", "Zonas descobertas", "Aree scoperte")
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
k("ui.map.progress.label", "Découvert : {n}/{total}", "Discovered: {n}/{total}", "Descubierto: {n}/{total}", "Entdeckt: {n}/{total}", "Descoberto: {n}/{total}", "Scoperto: {n}/{total}")

-- Profil ------------------------------------------------------------------------------------------
k("ui.profile.coins.label", "Pièces", "Coins", "Monedas", "Münzen", "Moedas", "Monete")
k("ui.profile.tokens.label", "Jetons", "Tokens", "Fichas", "Marken", "Fichas", "Gettoni")
k("ui.profile.xp.label", "XP", "XP", "XP", "XP", "XP", "XP")
k("ui.profile.discipline.label", "Discipline", "Discipline", "Disciplina", "Disziplin", "Disciplina", "Disciplina")
k("ui.profile.loading.body", "Chargement du profil…", "Loading profile…", "Cargando perfil…", "Profil wird geladen…", "A carregar o perfil…", "Caricamento del profilo…")

-- Paramètres --------------------------------------------------------------------------------------
k("ui.settings.group_audio.title", "Audio", "Audio", "Audio", "Audio", "Áudio", "Audio")
k("ui.settings.group_controls.title", "Commandes", "Controls", "Controles", "Steuerung", "Controlos", "Comandi")
k("ui.settings.group_accessibility.title", "Accessibilité", "Accessibility", "Accesibilidad", "Barrierefreiheit", "Acessibilidade", "Accessibilità")
k("ui.settings.group_graphics.title", "Graphismes", "Graphics", "Gráficos", "Grafik", "Gráficos", "Grafica")
k("ui.settings.group_language.title", "Langue", "Language", "Idioma", "Sprache", "Idioma", "Lingua")
k("ui.settings.volume_music.label", "Musique", "Music", "Música", "Musik", "Música", "Musica")
k("ui.settings.volume_sfx.label", "Effets", "Effects", "Efectos", "Effekte", "Efeitos", "Effetti")
k("ui.settings.volume_ambience.label", "Ambiance", "Ambience", "Ambiente", "Atmosphäre", "Ambiente", "Ambiente")
k("ui.settings.volume_voice.label", "Voix", "Voice", "Voces", "Stimmen", "Vozes", "Voci")
k("ui.settings.volume_announcer.label", "Annonces", "Announcements", "Anuncios", "Ansagen", "Anúncios", "Annunci")
-- Succès (Config/Achievements) : titre et description
k("ach.first_descent.title", "Première descente", "First descent", "Primer descenso", "Erste Abfahrt", "Primeira descida", "Prima discesa")
k(
	"ach.first_descent.desc",
	"Termine ta première descente.",
	"Finish your first descent.",
	"Termina tu primer descenso.",
	"Beende deine erste Abfahrt.",
	"Termina a tua primeira descida.",
	"Completa la tua prima discesa."
)
k("ach.descents_50.title", "Habitué", "Regular", "Habitual", "Stammgast", "Habitual", "Assiduo")
k("ach.descents_50.desc", "Termine 50 descentes.", "Finish 50 descents.", "Termina 50 descensos.", "Beende 50 Abfahrten.", "Termina 50 descidas.", "Completa 50 discese.")
k("ach.descents_250.title", "Légende locale", "Local legend", "Leyenda local", "Lokale Legende", "Lenda local", "Leggenda locale")
k("ach.descents_250.desc", "Termine 250 descentes.", "Finish 250 descents.", "Termina 250 descensos.", "Beende 250 Abfahrten.", "Termina 250 descidas.", "Completa 250 discese.")
k("ach.first_race_win.title", "Premier succès en course", "First race win", "Primera victoria", "Erster Rennsieg", "Primeira vitória", "Prima vittoria")
k(
	"ach.first_race_win.desc",
	"Gagne une course, ou décroche l'or en solo.",
	"Win a race, or take gold solo.",
	"Gana una carrera o logra el oro en solitario.",
	"Gewinne ein Rennen oder hole solo Gold.",
	"Vence uma corrida ou ganha o ouro a solo.",
	"Vinci una gara o conquista l'oro in solo."
)
k("ach.podium_10.title", "Habitué du podium", "Podium regular", "Habitual del podio", "Podium-Stammgast", "Habitual do pódio", "Habitué del podio")
k(
	"ach.podium_10.desc",
	"10 fois : podium, ou argent en solo.",
	"10 times: podium, or silver solo.",
	"10 veces: podio, o plata en solitario.",
	"10 Mal: Podium oder solo Silber.",
	"10 vezes: pódio, ou prata a solo.",
	"10 volte: podio, o argento in solo."
)
k("ach.first_freestyle_combo.title", "Premier gros combo", "First big combo", "Primer gran combo", "Erste große Kombo", "Primeiro grande combo", "Prima grande combo")
k(
	"ach.first_freestyle_combo.desc",
	"Marque 1500 points sur une session freestyle.",
	"Score 1500 points in a freestyle session.",
	"Consigue 1500 puntos en una sesión de freestyle.",
	"Erziele 1500 Punkte in einer Freestyle-Session.",
	"Marca 1500 pontos numa sessão de freestyle.",
	"Segna 1500 punti in una sessione freestyle."
)
k("ach.tricks_10.title", "Acrobate", "Trickster", "Acróbata", "Akrobat", "Acrobata", "Acrobata")
k("ach.tricks_10.desc", "Réussis 10 figures.", "Land 10 tricks.", "Aterriza 10 trucos.", "Lande 10 Tricks.", "Aterra 10 manobras.", "Atterra 10 trick.")
k("ach.tricks_100.title", "Maître du snowpark", "Park master", "Maestro del parque", "Parkmeister", "Mestre do parque", "Maestro dello snowpark")
k("ach.tricks_100.desc", "Réussis 100 figures.", "Land 100 tricks.", "Aterriza 100 trucos.", "Lande 100 Tricks.", "Aterra 100 manobras.", "Atterra 100 trick.")
k("ach.all_greens.title", "Toutes les vertes", "All green runs", "Todas las verdes", "Alle grünen Pisten", "Todas as verdes", "Tutte le verdi")
k(
	"ach.all_greens.desc",
	"Descends chaque piste verte au moins une fois.",
	"Ride every green run at least once.",
	"Baja cada pista verde al menos una vez.",
	"Fahre jede grüne Piste mindestens einmal.",
	"Desce cada pista verde pelo menos uma vez.",
	"Scendi ogni pista verde almeno una volta."
)
k("ach.all_blues.title", "Toutes les bleues", "All blue runs", "Todas las azules", "Alle blauen Pisten", "Todas as azuis", "Tutte le blu")
k(
	"ach.all_blues.desc",
	"Descends chaque piste bleue au moins une fois.",
	"Ride every blue run at least once.",
	"Baja cada pista azul al menos una vez.",
	"Fahre jede blaue Piste mindestens einmal.",
	"Desce cada pista azul pelo menos uma vez.",
	"Scendi ogni pista blu almeno una volta."
)
k("ach.night_run.title", "Oiseau de nuit", "Night owl", "Ave nocturna", "Nachteule", "Ave noturna", "Nottambulo")
k(
	"ach.night_run.desc",
	"Termine une descente de nuit.",
	"Finish a night descent.",
	"Termina un descenso nocturno.",
	"Beende eine Nachtabfahrt.",
	"Termina uma descida noturna.",
	"Completa una discesa notturna."
)
k("ach.freeride_run.title", "Freerider", "Freerider", "Freerider", "Freerider", "Freerider", "Freerider")
k(
	"ach.freeride_run.desc",
	"Termine une descente hors-piste.",
	"Finish a freeride descent.",
	"Termina un descenso freeride.",
	"Beende eine Freeride-Abfahrt.",
	"Termina uma descida freeride.",
	"Completa una discesa freeride."
)
k("ach.lifts_100.title", "Accro aux remontées", "Lift addict", "Adicto a los remontes", "Liftfan", "Viciado em telecadeiras", "Patito degli impianti")
k("ach.lifts_100.desc", "Prends 100 remontées mécaniques.", "Ride 100 lifts.", "Sube a 100 remontes.", "Fahre 100 Lifte.", "Apanha 100 telecadeiras.", "Prendi 100 impianti.")
k("ach.explore_all_zones.title", "Explorateur", "Explorer", "Explorador", "Entdecker", "Explorador", "Esploratore")
k(
	"ach.explore_all_zones.desc",
	"Découvre tous les points d'intérêt de la montagne.",
	"Discover every point of interest on the mountain.",
	"Descubre todos los puntos de interés de la montaña.",
	"Entdecke alle Sehenswürdigkeiten des Berges.",
	"Descobre todos os pontos de interesse da montanha.",
	"Scopri tutti i punti d'interesse della montagna."
)
k("ach.career_level_10.title", "Niveau 10", "Level 10", "Nivel 10", "Stufe 10", "Nível 10", "Livello 10")
k("ach.career_level_10.desc", "Atteins le niveau 10.", "Reach level 10.", "Alcanza el nivel 10.", "Erreiche Stufe 10.", "Atinge o nível 10.", "Raggiungi il livello 10.")
k("ach.career_level_30.title", "Niveau 30", "Level 30", "Nivel 30", "Stufe 30", "Nível 30", "Livello 30")
k("ach.career_level_30.desc", "Atteins le niveau 30.", "Reach level 30.", "Alcanza el nivel 30.", "Erreiche Stufe 30.", "Atinge o nível 30.", "Raggiungi il livello 30.")
k("ach.battle_win_5.title", "Champion de la bataille", "Snowball champion", "Campeón de bolas de nieve", "Schneeball-Champion", "Campeão das bolas de neve", "Campione di palle di neve")
k(
	"ach.battle_win_5.desc",
	"Gagne 5 batailles de neige (3 joueurs minimum).",
	"Win 5 snowball battles (3 players minimum).",
	"Gana 5 batallas de nieve (mínimo 3 jugadores).",
	"Gewinne 5 Schneeballschlachten (ab 3 Spielern).",
	"Vence 5 batalhas de neve (mínimo 3 jogadores).",
	"Vinci 5 battaglie di neve (minimo 3 giocatori)."
)
k("ach.slalom_20.title", "Gardien des portes", "Gate keeper", "Guardián de las puertas", "Torwächter", "Guardião das portas", "Custode dei paletti")
k("ach.slalom_20.desc", "Termine 20 slaloms.", "Finish 20 slaloms.", "Termina 20 eslálones.", "Beende 20 Slaloms.", "Termina 20 slaloms.", "Completa 20 slalom.")
k("ach.both_disciplines.title", "Deux planches", "Two boards", "Dos tablas", "Zwei Bretter", "Duas pranchas", "Due tavole")
k(
	"ach.both_disciplines.desc",
	"Descends à ski et en snowboard.",
	"Ride on both skis and snowboard.",
	"Baja con esquís y con snowboard.",
	"Fahre mit Ski und Snowboard.",
	"Desce de esquis e de snowboard.",
	"Scendi con gli sci e con lo snowboard."
)
k("ach.reputation_1000.title", "Réputation établie", "Well known", "Bien conocido", "Bekannt", "Bem conhecido", "Ben noto")
k(
	"ach.reputation_1000.desc",
	"Gagne 1000 points de réputation.",
	"Earn 1000 reputation points.",
	"Gana 1000 puntos de reputación.",
	"Verdiene 1000 Rufpunkte.",
	"Ganha 1000 pontos de reputação.",
	"Guadagna 1000 punti reputazione."
)
-- Événements en direct (Config/LiveEvents)
k("live.xp_weekend.name", "Week-end double XP", "Double XP weekend", "Fin de semana de XP doble", "Doppel-XP-Wochenende", "Fim de semana de XP a dobrar", "Weekend doppia XP")
k("live.daily_challenge.name", "Défi du jour", "Daily challenge", "Desafío del día", "Tagesherausforderung", "Desafio do dia", "Sfida del giorno")
k("live.weekly_race.name", "Course de la communauté", "Community race", "Carrera de la comunidad", "Community-Rennen", "Corrida da comunidade", "Gara della community")
k("ui.settings.camera_sensitivity.label", "Sensibilité caméra", "Camera sensitivity", "Sensibilidad de cámara", "Kamera: Empfindlichkeit", "Sensibilidade da câmara", "Sensibilità fotocamera")
k("ui.settings.text_scale.label", "Taille du texte", "Text size", "Tamaño del texto", "Textgröße", "Tamanho do texto", "Dimensione del testo")
k("ui.settings.turn_assist.label", "Aide au virage", "Turn assist", "Ayuda en curvas", "Kurvenhilfe", "Ajuda em curvas", "Aiuto in curva")
k("ui.settings.camera_shake.label", "Secousses de caméra", "Camera shake", "Sacudidas de cámara", "Kamerawackeln", "Tremor da câmara", "Scosse della camera")
k("ui.settings.assist.label", "Assistance", "Assist", "Asistencia", "Fahrhilfe", "Assistência", "Assistenza")
k("ui.settings.assist_off.btn", "Aucune", "Off", "Ninguna", "Aus", "Nenhuma", "Nessuna")
k("ui.settings.assist_light.btn", "Légère", "Light", "Ligera", "Leicht", "Ligeira", "Leggera")
k("ui.settings.assist_strong.btn", "Forte", "Strong", "Fuerte", "Stark", "Forte", "Forte")
k("ui.settings.reduce_effects.label", "Réduire les effets", "Reduce effects", "Reducir efectos", "Effekte reduzieren", "Reduzir efeitos", "Riduci gli effetti")
k(
	"ui.perf.auto_down.hint",
	"Qualité réduite automatiquement pour fluidifier le jeu",
	"Quality lowered automatically to keep the game smooth",
	"Calidad reducida automáticamente para mayor fluidez",
	"Qualität automatisch gesenkt für flüssigeres Spiel",
	"Qualidade reduzida automaticamente para maior fluidez",
	"Qualità ridotta automaticamente per maggiore fluidità"
)
k(
	"ui.perf.auto_up.hint",
	"Qualité remontée : le jeu tourne bien",
	"Quality raised again: the game runs well",
	"Calidad restaurada: el juego va bien",
	"Qualität wieder erhöht: das Spiel läuft gut",
	"Qualidade restaurada: o jogo está fluido",
	"Qualità ripristinata: il gioco va bene"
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
k("ui.settings.graphics_quality.label", "Qualité graphique", "Graphics quality", "Calidad gráfica", "Grafikqualität", "Qualidade gráfica", "Qualità grafica")
k("ui.settings.quality_low.btn", "Basse", "Low", "Baja", "Niedrig", "Baixa", "Bassa")
k("ui.settings.quality_medium.btn", "Moyenne", "Medium", "Media", "Mittel", "Média", "Media")
k("ui.settings.quality_high.btn", "Haute", "High", "Alta", "Hoch", "Alta", "Alta")
k("ui.settings.quality_ultra.btn", "Ultra", "Ultra", "Ultra", "Ultra", "Ultra", "Ultra")
k("ui.settings.tutorial_replay.btn", "Revoir le tutoriel", "Replay tutorial", "Repetir tutorial", "Tutorial wiederholen", "Repetir tutorial", "Ripeti il tutorial")

-- Commandes tactiles (utilisées dans les indices du tutoriel) -------------------------------------
k("ui.input.touch_accelerate.label", "Joystick vers le haut", "Joystick up", "Joystick arriba", "Joystick nach oben", "Joystick para cima", "Joystick in alto")
k("ui.input.touch_turn.label", "Joystick gauche/droite", "Joystick left/right", "Joystick izq./der.", "Joystick links/rechts", "Joystick esq./dir.", "Joystick sinistra/destra")
k("ui.input.touch_brake.label", "Joystick vers le bas", "Joystick down", "Joystick abajo", "Joystick nach unten", "Joystick para baixo", "Joystick in basso")
k("ui.input.touch_jump.label", "Bouton Saut", "Jump button", "Botón de salto", "Sprungknopf", "Botão de salto", "Pulsante salto")

-- Tutoriel : chrome -------------------------------------------------------------------------------
k("ui.tuto.offer.title", "Bienvenue à la station", "Welcome to the resort", "Bienvenido a la estación", "Willkommen im Skigebiet", "Bem-vindo à estância", "Benvenuto alla stazione")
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
k("ui.tuto.skip_all.btn", "Passer le tutoriel", "Skip tutorial", "Omitir tutorial", "Tutorial überspringen", "Saltar tutorial", "Salta il tutorial")
k("ui.tuto.progress.label", "Étape {n}/{total}", "Step {n}/{total}", "Paso {n}/{total}", "Schritt {n}/{total}", "Passo {n}/{total}", "Passo {n}/{total}")
k("ui.tuto.done.title", "Tutoriel terminé", "Tutorial complete", "Tutorial completado", "Tutorial abgeschlossen", "Tutorial concluído", "Tutorial completato")
k(
	"ui.tuto.done.body",
	"Tu es prêt. Ouvre le menu à tout moment pour retrouver la carte et les réglages.",
	"You are ready. Open the menu at any time to find the map and settings.",
	"Ya estás listo. Abre el menú en cualquier momento para ver el mapa y los ajustes.",
	"Du bist bereit. Öffne jederzeit das Menü für Karte und Einstellungen.",
	"Estás pronto. Abre o menu a qualquer momento para ver o mapa e as definições.",
	"Sei pronto. Apri il menu in qualsiasi momento per mappa e impostazioni."
)
k("ui.tuto.input.hint", "Commande : {input}", "Control: {input}", "Control: {input}", "Steuerung: {input}", "Comando: {input}", "Comando: {input}")
k("ui.tuto.good.hint", "Bien joué !", "Well done!", "¡Bien hecho!", "Gut gemacht!", "Muito bem!", "Ben fatto!")
k("ui.tuto.try.btn", "Essayer {name}", "Try {name}", "Probar {name}", "{name} testen", "Tentar {name}", "Prova {name}")

-- Tutoriel : 12 étapes ----------------------------------------------------------------------------
k("ui.tuto.village.title", "Bienvenue au village", "Welcome to the village", "Bienvenido al pueblo", "Willkommen im Dorf", "Bem-vindo à aldeia", "Benvenuto al villaggio")
k(
	"ui.tuto.village.body",
	"Le village est ton point de départ. Regarde autour de toi, puis ouvre le menu pour tout retrouver.",
	"The village is your starting point. Look around, then open the menu to find everything.",
	"El pueblo es tu punto de partida. Mira a tu alrededor y abre el menú para encontrarlo todo.",
	"Das Dorf ist dein Startpunkt. Sieh dich um und öffne das Menü, um alles zu finden.",
	"A aldeia é o teu ponto de partida. Olha em redor e abre o menu para encontrares tudo.",
	"Il villaggio è il tuo punto di partenza. Guardati intorno e apri il menu per trovare tutto."
)
k("ui.tuto.discipline.title", "Ski ou snowboard", "Ski or snowboard", "Esquí o snowboard", "Ski oder Snowboard", "Esqui ou snowboard", "Sci o snowboard")
k(
	"ui.tuto.discipline.body",
	"Choisis ta discipline. Tu pourras en changer plus tard.",
	"Pick your discipline. You can change it later.",
	"Elige tu disciplina. Podrás cambiarla más adelante.",
	"Wähle deine Disziplin. Du kannst sie später ändern.",
	"Escolhe a tua disciplina. Podes mudá-la mais tarde.",
	"Scegli la tua disciplina. Potrai cambiarla più tardi."
)
k("ui.tuto.go_lift.title", "Rejoindre Le Petit Pas", "Go to First Steps", "Ve a Primeros Pasos", "Zu Erste Schritte", "Ir a Primeiros Passos", "Raggiungi Primi Passi")
k(
	"ui.tuto.go_lift.body",
	"Suis la flèche en haut de l'écran jusqu'au tapis des débutants, au sud-ouest du village.",
	"Follow the arrow at the top of the screen to the beginners' carpet, south-west of the village.",
	"Sigue la flecha de arriba hasta la cinta de principiantes, al suroeste del pueblo.",
	"Folge dem Pfeil oben im Bild zum Zauberteppich für Anfänger, südwestlich des Dorfs.",
	"Segue a seta no topo do ecrã até ao tapete dos principiantes, a sudoeste da aldeia.",
	"Segui la freccia in alto fino al tappeto dei principianti, a sud-ovest del villaggio."
)
k("ui.tuto.ride_lift.title", "Prendre le tapis", "Ride the carpet", "Sube a la cinta", "Mit dem Teppich hinauf", "Apanhar o tapete", "Prendi il tappeto")
k(
	"ui.tuto.ride_lift.body",
	"Approche-toi du tapis et choisis « Monter ». Il te dépose en haut de la piste verte.",
	'Walk up to the carpet and choose "Board". It takes you to the top of the green run.',
	"Acércate a la cinta y elige «Subir». Te deja en lo alto de la pista verde.",
	"Geh zum Teppich und wähle „Einsteigen“. Er bringt dich an den Start der grünen Piste.",
	"Aproxima-te do tapete e escolhe «Embarcar». Deixa-te no topo da pista verde.",
	"Avvicinati al tappeto e scegli «Sali». Ti porta in cima alla pista verde."
)
k("ui.tuto.accelerate.title", "Accélérer", "Accelerate", "Acelerar", "Beschleunigen", "Acelerar", "Accelerare")
k(
	"ui.tuto.accelerate.body",
	"En haut du tapis, la piste est à gauche. Pousse pour prendre de la vitesse sur la pente.",
	"At the top of the carpet, the run is on your left. Push to pick up speed on the slope.",
	"Al final de la cinta, la pista está a la izquierda. Empuja para ganar velocidad.",
	"Oben am Teppich liegt die Piste links. Stoße dich ab, um am Hang Tempo aufzunehmen.",
	"No topo do tapete, a pista fica à esquerda. Empurra para ganhares velocidade.",
	"In cima al tappeto, la pista è a sinistra. Spingi per prendere velocità sul pendio."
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
k("ui.tuto.finish_run.title", "Finir la descente", "Finish the run", "Termina el descenso", "Abfahrt beenden", "Terminar a descida", "Finisci la discesa")
k(
	"ui.tuto.finish_run.body",
	"Descends jusqu'en bas de la piste : ta première descente sera comptée.",
	"Ride to the bottom of the run: your first descent will count.",
	"Baja hasta el final de la pista: contará tu primer descenso.",
	"Fahre bis ganz nach unten: Deine erste Abfahrt wird gezählt.",
	"Desce até ao fundo da pista: a tua primeira descida vai contar.",
	"Scendi fino in fondo alla pista: la tua prima discesa verrà contata."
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
k("ui.tuto.compete.title", "Défier les autres", "Take on others", "Reta a los demás", "Andere herausfordern", "Desafiar os outros", "Sfida gli altri")
k(
	"ui.tuto.compete.body",
	"Courses, batailles de neige et freestyle se lancent depuis le menu, écran Jouer. Le contre-la-montre se joue seul.",
	"Races, snow battles and freestyle start from the menu, Play screen. Time trials can be played solo.",
	"Carreras, batallas de nieve y freestyle se inician en el menú, pantalla Jugar. La contrarreloj se juega en solitario.",
	"Rennen, Schneeballschlachten und Freestyle startest du im Menü unter „Spielen“. Zeitfahren geht auch allein.",
	"Corridas, batalhas de neve e freestyle começam no menu, ecrã Jogar. O contrarrelógio joga-se sozinho.",
	"Gare, battaglie di neve e freestyle si avviano dal menu, schermata Gioca. La cronometro si gioca da soli."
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
k("ui.tuto.missions_shop.title", "Missions et boutique", "Missions and shop", "Misiones y tienda", "Missionen und Shop", "Missões e loja", "Missioni e negozio")
k(
	"ui.tuto.missions_shop.body",
	"Les missions te donnent des objectifs. Ton matériel de départ est gratuit ; tu en débloqueras d'autres en jouant.",
	"Missions give you goals. Your starter gear is free; you will unlock more by playing.",
	"Las misiones te dan objetivos. Tu equipo inicial es gratis; desbloquearás más jugando.",
	"Missionen geben dir Ziele. Deine Startausrüstung ist kostenlos; weitere schaltest du durchs Spielen frei.",
	"As missões dão-te objetivos. O teu equipamento inicial é grátis; vais desbloquear mais ao jogar.",
	"Le missioni ti danno obiettivi. L'attrezzatura iniziale è gratuita; ne sbloccherai altra giocando."
)

-- Missions (titres des missions de Config/Missions, rangs, sponsors) ------------------------------
k("mission.daily.descents_3.title", "Faire 3 descentes", "Complete 3 descents", "Haz 3 descensos", "3 Abfahrten schaffen", "Faz 3 descidas", "Fai 3 discese")
k("mission.daily.race_2.title", "Terminer 2 courses", "Finish 2 races", "Termina 2 carreras", "2 Rennen beenden", "Termina 2 corridas", "Termina 2 gare")
k("mission.daily.race_podium.title", "Podium ou argent en solo", "Podium or solo silver", "Podio o plata en solitario", "Podium oder Solo-Silber", "Pódio ou prata a solo", "Podio o argento in solo")
k(
	"mission.daily.slalom_clean.title",
	"2 slaloms podium ou argent",
	"2 slaloms: podium/silver",
	"2 eslalon: podio o plata",
	"2 Slaloms: Podium/Silber",
	"2 slaloms: pódio ou prata",
	"2 slalom: podio o argento"
)
k("mission.daily.freestyle_score.title", "Marquer en freestyle", "Score in freestyle", "Puntúa en freestyle", "Im Freestyle punkten", "Pontua em freestyle", "Fai punti nel freestyle")
k("mission.daily.tricks_10.title", "Réussir 10 figures", "Land 10 tricks", "Realiza 10 trucos", "10 Tricks landen", "Faz 10 manobras", "Esegui 10 figure")
k("mission.daily.lifts_5.title", "Prendre 5 remontées", "Ride 5 lifts", "Usa 5 remontes", "5 Lifte nehmen", "Usa 5 remontes", "Prendi 5 impianti")
k("mission.daily.distance_8km.title", "Parcourir {distance}", "Ride {distance}", "Recorre {distance}", "{distance} zurücklegen", "Percorre {distance}", "Percorri {distance}")
k("mission.weekly.races_15.title", "Terminer 15 courses", "Finish 15 races", "Termina 15 carreras", "15 Rennen beenden", "Termina 15 corridas", "Termina 15 gare")
k("mission.weekly.podiums_5.title", "5 podiums ou argents solo", "5 podiums or solo silvers", "5 podios o platas solo", "5x Podium o. Solo-Silber", "5 pódios ou pratas solo", "5 podi o argenti solo")
k("mission.weekly.tricks_100.title", "Réussir 100 figures", "Land 100 tricks", "Realiza 100 trucos", "100 Tricks landen", "Faz 100 manobras", "Esegui 100 figure")
k("mission.weekly.distance_20km.title", "Parcourir {distance}", "Ride {distance}", "Recorre {distance}", "{distance} zurücklegen", "Percorre {distance}", "Percorri {distance}")
k("mission.weekly.lifts_25.title", "Prendre 25 remontées", "Ride 25 lifts", "Toma 25 remontes", "25 Lifte nehmen", "Apanha 25 telecadeiras", "Prendi 25 impianti")
k("mission.weekly.freestyle_5.title", "5 sessions freestyle", "5 freestyle sessions", "5 sesiones freestyle", "5 Freestyle-Runs", "5 sessões freestyle", "5 sessioni freestyle")
k("mission.career.first_win.title", "Victoire ou or en solo", "Win or solo gold", "Victoria u oro solo", "Sieg oder Solo-Gold", "Vitória ou ouro a solo", "Vittoria o oro in solo")
k("mission.career.black_clear.title", "Noire : podium ou argent", "Black: podium or silver", "Negra: podio o plata", "Schwarz: Podium/Silber", "Preta: pódio ou prata", "Nera: podio o argento")
k("mission.career.explorer_9.title", "Explorateur : 9 lieux", "Explorer: 9 places", "Explorador: 9 lugares", "Entdecker: 9 Orte", "Explorador: 9 locais", "Esploratore: 9 luoghi")
k("mission.career.tricks_500.title", "500 figures réussies", "Land 500 tricks", "500 trucos realizados", "500 Tricks gelandet", "500 manobras feitas", "500 figure eseguite")
k("mission.career.rank_amateur.title", "Atteindre le rang Amateur", "Reach Amateur rank", "Rango Aficionado", "Rang Amateur erreichen", "Alcança o rank Amador", "Raggiungi il rango Amatore")
k(
	"mission.career.rank_confirmed.title",
	"Atteindre le rang Confirmé",
	"Reach Confirmed rank",
	"Alcanza el rango Avanzado",
	"Rang Fortgeschritten",
	"Alcança o rank Confirmado",
	"Raggiungi il rango Esperto"
)
k("mission.career.rank_expert.title", "Atteindre le rang Expert", "Reach Expert rank", "Alcanza el rango Experto", "Rang Experte erreichen", "Rank Especialista", "Rango Professionista")
k("mission.career.rank_champion.title", "Atteindre le rang Champion", "Reach Champion rank", "Alcanza el rango Campeón", "Rang Champion erreichen", "Alcança o rank Campeão", "Rango Campione")
k("mission.career.rank_elite.title", "Atteindre le rang Élite", "Reach Elite rank", "Alcanza el rango Élite", "Rang Elite erreichen", "Alcança o rank Elite", "Raggiungi il rango Élite")
k("mission.sponsor.cime.intro.title", "Cime : premier défi", "Cime: first challenge", "Cime: primer reto", "Cime: erste Aufgabe", "Cime: primeiro desafio", "Cime: prima sfida")
k("mission.sponsor.cime.pro.title", "Cime : podium ou argent", "Cime: podium or silver", "Cime: podio o plata", "Cime: Podium oder Silber", "Cime: pódio ou prata", "Cime: podio o argento")
k("mission.sponsor.glacier.intro.title", "Glacier : premier défi", "Glacier: first challenge", "Glacier: primer reto", "Glacier: erste Aufgabe", "Glacier: primeiro desafio", "Glacier: prima sfida")
k("mission.sponsor.aurore.intro.title", "Aurore : premier défi", "Aurore: first challenge", "Aurore: primer reto", "Aurore: erste Aufgabe", "Aurore: primeiro desafio", "Aurore: prima sfida")
k("mission.sponsor.glacier.pro.title", "Glacier : contrat pro", "Glacier: pro contract", "Glacier: contrato pro", "Glacier: Profivertrag", "Glacier: contrato pro", "Glacier: contratto pro")
k("mission.sponsor.aurore.pro.title", "Aurore : ambassadeur", "Aurore: ambassador", "Aurore: embajador", "Aurore: Botschafter", "Aurore: embaixador", "Aurore: ambasciatore")
k("rank.beginner", "Débutant", "Beginner", "Principiante", "Anfänger", "Iniciante", "Principiante")
k("rank.amateur", "Amateur", "Amateur", "Aficionado", "Amateur", "Amador", "Amatore")
k("rank.confirmed", "Confirmé", "Confirmed", "Avanzado", "Fortgeschritten", "Confirmado", "Esperto")
k("rank.expert", "Expert", "Expert", "Experto", "Experte", "Especialista", "Professionista")
k("rank.champion", "Champion", "Champion", "Campeón", "Champion", "Campeão", "Campione")
k("rank.elite", "Élite", "Elite", "Élite", "Elite", "Elite", "Élite")

k("sponsor.cime", "Cime", "Cime", "Cime", "Cime", "Cime", "Cime")
k("sponsor.glacier", "Glacier", "Glacier", "Glacier", "Glacier", "Glacier", "Glacier")
k("sponsor.aurore", "Aurore", "Aurore", "Aurore", "Aurore", "Aurore", "Aurore")

-- Écran Missions ----------------------------------------------------------------------------------
k("ui.missions.daily.title", "Quotidiennes", "Daily", "Diarias", "Täglich", "Diárias", "Giornaliere")
k("ui.missions.weekly.title", "Hebdomadaires", "Weekly", "Semanales", "Wöchentlich", "Semanais", "Settimanali")
k("ui.missions.career.title", "Carrière", "Career", "Carrera", "Karriere", "Carreira", "Carriera")
k("ui.missions.sponsor.title", "Sponsors", "Sponsors", "Patrocinadores", "Sponsoren", "Patrocinadores", "Sponsor")
k("ui.missions.claim.btn", "Récupérer", "Claim", "Reclamar", "Abholen", "Resgatar", "Riscuoti")
k("ui.missions.active.tag", "En cours", "In progress", "En curso", "Läuft", "Em curso", "In corso")
k("ui.missions.step.label", "Étape {n}/{total}", "Step {n}/{total}", "Paso {n}/{total}", "Schritt {n}/{total}", "Passo {n}/{total}", "Passo {n}/{total}")
k(
	"ui.missions.reset_daily.label",
	"Nouvelles quotidiennes dans {time}",
	"New dailies in {time}",
	"Nuevas diarias en {time}",
	"Neue Tagesziele in {time}",
	"Novas diárias em {time}",
	"Nuove giornaliere tra {time}"
)
k(
	"ui.missions.reset_weekly.label",
	"Nouvelles hebdo dans {time}",
	"New weeklies in {time}",
	"Nuevas semanales en {time}",
	"Neue Wochenziele in {time}",
	"Novas semanais em {time}",
	"Nuove settimanali tra {time}"
)
k("ui.missions.reward_reputation.label", "Réputation", "Reputation", "Reputación", "Ruf", "Reputação", "Reputazione")
k("ui.missions.reward_unlock.label", "Déblocage", "Unlock", "Desbloqueo", "Freischaltung", "Desbloqueio", "Sblocco")
k(
	"ui.missions.empty.body",
	"Aucune mission disponible pour le moment.",
	"No missions available right now.",
	"No hay misiones disponibles ahora.",
	"Gerade keine Missionen verfügbar.",
	"Sem missões disponíveis de momento.",
	"Nessuna missione disponibile al momento."
)
k(
	"ui.missions.error.body",
	"Impossible de charger les missions. Réessaie plus tard.",
	"Could not load missions. Try again later.",
	"No se pudieron cargar las misiones. Inténtalo más tarde.",
	"Missionen konnten nicht geladen werden. Versuche es später erneut.",
	"Não foi possível carregar as missões. Tenta mais tarde.",
	"Impossibile caricare le missioni. Riprova più tardi."
)
k("ui.missions.claimed.body", "Récompense récupérée.", "Reward claimed.", "Recompensa reclamada.", "Belohnung abgeholt.", "Recompensa resgatada.", "Ricompensa riscossa.")
k(
	"ui.missions.claim_failed.body",
	"Récompense indisponible pour le moment.",
	"Reward unavailable right now.",
	"Recompensa no disponible ahora.",
	"Belohnung gerade nicht verfügbar.",
	"Recompensa indisponível agora.",
	"Ricompensa non disponibile ora."
)

-- Boutique, équipement, saison --------------------------------------------------------------------
k(
	"ui.common.error.body",
	"Action impossible pour le moment.",
	"Action not possible right now.",
	"Acción no posible ahora.",
	"Aktion gerade nicht möglich.",
	"Ação indisponível de momento.",
	"Azione non possibile al momento."
)
k("ui.shop.buy.btn", "Acheter", "Buy", "Comprar", "Kaufen", "Comprar", "Acquista")
k("ui.shop.owned.tag", "Possédé", "Owned", "Tienes", "Besitzt", "Tens", "Posseduto")
k("ui.shop.all.btn", "Tout", "All", "Todo", "Alle", "Tudo", "Tutto")
k(
	"ui.shop.empty.body",
	"Aucun objet en vente pour le moment.",
	"No items for sale right now.",
	"No hay objetos a la venta ahora.",
	"Gerade keine Gegenstände im Angebot.",
	"Sem itens à venda de momento.",
	"Nessun oggetto in vendita al momento."
)
k(
	"ui.shop.coins_only.hint",
	"Achats en pièces gagnées en jouant. Aucun objet n'améliore la vitesse.",
	"Bought with coins earned by playing. No item improves speed.",
	"Se compra con monedas del juego. Ningún objeto mejora la velocidad.",
	"Kauf mit im Spiel verdienten Münzen. Kein Gegenstand erhöht das Tempo.",
	"Compra com moedas ganhas a jogar. Nenhum item melhora a velocidade.",
	"Acquisti con monete di gioco. Nessun oggetto aumenta la velocità."
)
k("ui.equip.equip.btn", "Équiper", "Equip", "Equipar", "Anlegen", "Equipar", "Equipaggia")
k("ui.equip.unequip.btn", "Retirer", "Remove", "Quitar", "Ablegen", "Remover", "Rimuovi")
k("ui.equip.equipped.tag", "Équipé", "Equipped", "Puesto", "Angelegt", "Equipado", "Equipaggiato")
k(
	"ui.equip.empty.body",
	"Tu ne possèdes aucun objet pour cette discipline.",
	"You own no items for this discipline.",
	"No tienes objetos para esta disciplina.",
	"Du besitzt keine Gegenstände für diese Disziplin.",
	"Não tens itens para esta disciplina.",
	"Non possiedi oggetti per questa disciplina."
)
k("ui.season.tier.label", "Palier {n}/{total}", "Tier {n}/{total}", "Nivel {n}/{total}", "Stufe {n}/{total}", "Nível {n}/{total}", "Livello {n}/{total}")
k(
	"ui.season.next.label",
	"{n} points avant le palier suivant",
	"{n} points to next tier",
	"{n} puntos para el siguiente nivel",
	"{n} Punkte bis zur nächsten Stufe",
	"{n} pontos para o próximo nível",
	"{n} punti al livello successivo"
)
k("ui.season.free.label", "Gratuit", "Free", "Gratis", "Kostenlos", "Grátis", "Gratuito")
k("ui.season.premium.label", "Premium", "Premium", "Premium", "Premium", "Premium", "Premium")
k("ui.season.claim.btn", "Récupérer", "Claim", "Reclamar", "Abholen", "Resgatar", "Riscuoti")
k("ui.season.claimed.tag", "Récupéré", "Claimed", "Reclamado", "Abgeholt", "Resgatado", "Riscosso")
k("ui.season.locked.tag", "Verrouillé", "Locked", "Bloqueado", "Gesperrt", "Bloqueado", "Bloccato")
k(
	"ui.season.error.body",
	"Impossible de charger la saison. Réessaie plus tard.",
	"Could not load the season. Try again later.",
	"No se pudo cargar la temporada. Inténtalo más tarde.",
	"Saison konnte nicht geladen werden. Versuche es später erneut.",
	"Não foi possível carregar a temporada. Tenta mais tarde.",
	"Impossibile caricare la stagione. Riprova più tardi."
)

-- Menus sans friction : boutique, équipement, saison, réglages (états, solde, confirmation inline) ---
k("ui.shop.balance.label", "Tes pièces", "Your coins", "Tus monedas", "Deine Münzen", "As tuas moedas", "Le tue monete")
k("ui.shop.missing.label", "Il te manque {n} pièces", "You need {n} more coins", "Te faltan {n} monedas", "Dir fehlen {n} Münzen", "Faltam-te {n} moedas", "Ti mancano {n} monete")
k("ui.shop.buying.btn", "Achat…", "Buying…", "Comprando…", "Kauf läuft…", "A comprar…", "Acquisto…")
k(
	"ui.shop.slot_empty.body",
	"Rien en vente dans cet emplacement.",
	"Nothing for sale in this slot.",
	"No hay nada a la venta en esta ranura.",
	"In diesem Slot ist nichts im Angebot.",
	"Nada à venda neste espaço.",
	"Niente in vendita in questo slot."
)
k(
	"ui.shop.error.body",
	"Impossible de charger la boutique.",
	"Could not load the shop.",
	"No se pudo cargar la tienda.",
	"Der Shop konnte nicht geladen werden.",
	"Não foi possível carregar a loja.",
	"Impossibile caricare il negozio."
)
k(
	"ui.equip.slot_empty.body",
	"Rien dans cet emplacement. Passe par la Boutique !",
	"Nothing in this slot. Visit the Shop!",
	"Nada en esta ranura. ¡Pasa por la Tienda!",
	"Nichts in diesem Slot. Schau im Shop vorbei!",
	"Nada neste espaço. Passa pela Loja!",
	"Niente in questo slot. Passa dal Negozio!"
)
k(
	"ui.equip.error.body",
	"Impossible de charger ton équipement.",
	"Could not load your equipment.",
	"No se pudo cargar tu equipo.",
	"Deine Ausrüstung konnte nicht geladen werden.",
	"Não foi possível carregar o teu equipamento.",
	"Impossibile caricare il tuo equipaggiamento."
)
k(
	"ui.season.empty.body",
	"Aucune saison en cours pour le moment.",
	"No season running right now.",
	"No hay temporada en curso ahora.",
	"Gerade läuft keine Saison.",
	"Sem temporada em curso de momento.",
	"Nessuna stagione in corso al momento."
)
k("ui.season.premium_only.tag", "Premium requis", "Premium only", "Solo Premium", "Nur Premium", "Só Premium", "Solo Premium")
k("ui.common.cancel.btn", "Annuler", "Cancel", "Cancelar", "Abbrechen", "Cancelar", "Annulla")
k("ui.settings.reset_confirm.btn", "Confirmer", "Confirm", "Confirmar", "Bestätigen", "Confirmar", "Conferma")
k(
	"ui.settings.reset_ask.hint",
	"Remettre tous les réglages par défaut ?",
	"Reset all settings to default?",
	"¿Restablecer todos los ajustes?",
	"Alle Einstellungen zurücksetzen?",
	"Repor todas as definições?",
	"Ripristinare tutte le impostazioni?"
)
k(
	"ui.settings.reset_done.label",
	"Réglages remis par défaut",
	"Settings reset to default",
	"Ajustes restablecidos",
	"Einstellungen zurückgesetzt",
	"Definições repostas",
	"Impostazioni ripristinate"
)
k(
	"ui.settings.pad.hint",
	"Manette : gauche / droite sur un curseur pour le régler.",
	"Gamepad: press left / right on a slider to adjust it.",
	"Mando: izquierda / derecha en un control deslizante para ajustarlo.",
	"Controller: Links / Rechts auf einem Regler zum Einstellen.",
	"Comando: esquerda / direita num cursor para ajustar.",
	"Controller: sinistra / destra su un cursore per regolarlo."
)

-- Ambiance : événements annoncés par le serveur (Notify). Le texte indique la durée de préavis de Config/Ambiences.Events.Storm
-- (120 s = « 2 min ») : un test échoue si le préavis change sans que ce texte soit mis à jour.
k("ambiance.storm_warning", "Tempête dans 2 min", "Storm in 2 min", "Tormenta en 2 min", "Sturm in 2 Min.", "Tempestade em 2 min", "Tempesta tra 2 min")

-- Courses : erreurs serveur (Notify), lobby, résultats ------------------------------------------
k(
	"race.error.cooldown",
	"Attends un instant avant de relancer.",
	"Wait a moment before trying again.",
	"Espera un momento antes de volver a intentarlo.",
	"Warte kurz, bevor du es erneut versuchst.",
	"Espera um momento antes de tentar de novo.",
	"Attendi un momento prima di riprovare."
)
k(
	"race.error.already_in_race",
	"Tu es déjà dans une course.",
	"You are already in a race.",
	"Ya estás en una carrera.",
	"Du bist bereits in einem Rennen.",
	"Já estás numa corrida.",
	"Sei già in una gara."
)
k("race.error.unknown_track", "Piste inconnue.", "Unknown track.", "Pista desconocida.", "Unbekannte Piste.", "Pista desconhecida.", "Pista sconosciuta.")
k("race.error.bad_mode", "Mode de course invalide.", "Invalid race mode.", "Modo de carrera no válido.", "Ungültiger Rennmodus.", "Modo de corrida inválido.", "Modalità di gara non valida.")
k(
	"race.error.mode_unavailable",
	"Ce mode n'est pas disponible sur cette piste.",
	"This mode is not available on this track.",
	"Este modo no está disponible en esta pista.",
	"Dieser Modus ist auf dieser Piste nicht verfügbar.",
	"Este modo não está disponível nesta pista.",
	"Questa modalità non è disponibile su questa pista."
)
k(
	"race.error.too_many_races",
	"Trop de courses en cours. Réessaie bientôt.",
	"Too many races running. Try again soon.",
	"Demasiadas carreras en curso. Inténtalo pronto.",
	"Zu viele Rennen laufen. Versuche es bald erneut.",
	"Demasiadas corridas em curso. Tenta em breve.",
	"Troppe gare in corso. Riprova a breve."
)
k(
	"race.error.not_in_race",
	"Tu n'es dans aucune course.",
	"You are not in a race.",
	"No estás en ninguna carrera.",
	"Du bist in keinem Rennen.",
	"Não estás em nenhuma corrida.",
	"Non sei in nessuna gara."
)
k(
	"race.error.race_not_open",
	"Cette course n'accepte plus de participants.",
	"This race is no longer open.",
	"Esta carrera ya no admite participantes.",
	"Dieses Rennen nimmt keine Teilnehmer mehr an.",
	"Esta corrida já não aceita participantes.",
	"Questa gara non accetta più partecipanti."
)
k("race.error.full", "La course est complète.", "The race is full.", "La carrera está completa.", "Das Rennen ist voll.", "A corrida está cheia.", "La gara è al completo.")
k(
	"race.error.progression_unavailable",
	"Récompenses indisponibles pour le moment.",
	"Rewards unavailable right now.",
	"Recompensas no disponibles ahora.",
	"Belohnungen gerade nicht verfügbar.",
	"Recompensas indisponíveis agora.",
	"Ricompense non disponibili ora."
)
k(
	"race.error.progression_error",
	"Récompenses indisponibles pour le moment.",
	"Rewards unavailable right now.",
	"Recompensas no disponibles ahora.",
	"Belohnungen gerade nicht verfügbar.",
	"Recompensas indisponíveis agora.",
	"Ricompense non disponibili ora."
)
k(
	"battle.error.cooldown",
	"Attends un instant avant de relancer.",
	"Wait a moment before trying again.",
	"Espera un momento antes de volver a intentarlo.",
	"Warte kurz, bevor du es erneut versuchst.",
	"Espera um momento antes de tentar de novo.",
	"Attendi un momento prima di riprovare."
)
k(
	"battle.error.already_in_battle",
	"Tu es déjà dans une bataille.",
	"You are already in a battle.",
	"Ya estás en una batalla.",
	"Du bist bereits in einer Schlacht.",
	"Já estás numa batalha.",
	"Sei già in una battaglia."
)
k(
	"battle.error.bad_mode",
	"Mode de bataille invalide.",
	"Invalid battle mode.",
	"Modo de batalla no válido.",
	"Ungültiger Schlachtmodus.",
	"Modo de batalha inválido.",
	"Modalità di battaglia non valida."
)
k(
	"battle.error.no_arena",
	"Aucune arène libre pour le moment.",
	"No free arena right now.",
	"No hay arena libre ahora.",
	"Gerade keine freie Arena.",
	"Sem arena livre de momento.",
	"Nessuna arena libera al momento."
)
k(
	"battle.error.too_many_matches",
	"Trop de batailles en cours. Réessaie bientôt.",
	"Too many battles running. Try again soon.",
	"Demasiadas batallas en curso. Inténtalo pronto.",
	"Zu viele Schlachten laufen. Versuche es bald erneut.",
	"Demasiadas batalhas em curso. Tenta em breve.",
	"Troppe battaglie in corso. Riprova a breve."
)
k(
	"battle.error.not_in_battle",
	"Tu n'es dans aucune bataille.",
	"You are not in a battle.",
	"No estás en ninguna batalla.",
	"Du bist in keiner Schlacht.",
	"Não estás em nenhuma batalha.",
	"Non sei in nessuna battaglia."
)
k(
	"battle.queue.invite",
	"Quelqu'un cherche une bataille de boules de neige : menu, Jouer pour le rejoindre !",
	"Someone is looking for a snowball battle: Menu, Play to join in!",
	"Alguien busca una batalla de bolas de nieve: ¡Menú, Jugar para unirte!",
	"Jemand sucht eine Schneeballschlacht: Menü, Spielen zum Mitmachen!",
	"Alguém procura uma batalha de bolas de neve: Menu, Jogar para entrar!",
	"Qualcuno cerca una battaglia a palle di neve: Menu, Gioca per unirti!"
)
k(
	"battle.queue.merged",
	"Files réunies pour jouer plus vite : le mode peut avoir changé.",
	"Queues merged to play sooner: the mode may have changed.",
	"Colas unidas para jugar antes: el modo puede haber cambiado.",
	"Warteschlangen zusammengelegt, damit es schneller losgeht: Der Modus kann sich geändert haben.",
	"Filas unidas para jogar mais cedo: o modo pode ter mudado.",
	"Code unite per giocare prima: la modalità può essere cambiata."
)
k(
	"battle.queue.timeout",
	"Pas assez de joueurs pour une bataille. Essaie un contre-la-montre !",
	"Not enough players for a battle. Try a time trial!",
	"No hay jugadores suficientes para una batalla. ¡Prueba una contrarreloj!",
	"Nicht genug Spieler für eine Schlacht. Probier ein Zeitfahren!",
	"Jogadores insuficientes para uma batalha. Experimenta um contrarrelógio!",
	"Giocatori insufficienti per una battaglia. Prova una gara a cronometro!"
)
k(
	"battle.error.progression_unavailable",
	"Récompenses indisponibles pour le moment.",
	"Rewards unavailable right now.",
	"Recompensas no disponibles ahora.",
	"Belohnungen gerade nicht verfügbar.",
	"Recompensas indisponíveis agora.",
	"Ricompense non disponibili ora."
)
k("ui.race.mode_time_trial.btn", "Contre-la-montre", "Time trial", "Contrarreloj", "Zeitfahren", "Contrarrelógio", "A cronometro")
k("ui.race.mode_classic.btn", "Course", "Race", "Carrera", "Rennen", "Corrida", "Gara")
k("ui.race.mode_slalom.btn", "Slalom", "Slalom", "Slalom", "Slalom", "Slalom", "Slalom")
k("ui.race.leave.btn", "Abandonner", "Leave race", "Abandonar", "Aufgeben", "Abandonar", "Abbandona")
k(
	"ui.race.hint",
	"Choisis une piste et un mode de course.",
	"Pick a track and a race mode.",
	"Elige una pista y un modo de carrera.",
	"Wähle eine Piste und einen Rennmodus.",
	"Escolhe uma pista e um modo de corrida.",
	"Scegli una pista e una modalità di gara."
)
k(
	"ui.race.empty.body",
	"Aucune piste disponible pour une course.",
	"No track available for a race.",
	"No hay pistas disponibles para una carrera.",
	"Keine Piste für ein Rennen verfügbar.",
	"Sem pistas disponíveis para uma corrida.",
	"Nessuna pista disponibile per una gara."
)
k("ui.race.lobby.label", "Départ dans {s} s", "Starting in {s} s", "Salida en {s} s", "Start in {s} s", "Partida em {s} s", "Partenza tra {s} s")
k("ui.race.countdown.label", "{s}", "{s}", "{s}", "{s}", "{s}", "{s}")
k("ui.race.go.label", "Partez !", "Go!", "¡Ya!", "Los!", "Já!", "Via!")
k("ui.race.cancelled.label", "Course annulée", "Race cancelled", "Carrera cancelada", "Rennen abgebrochen", "Corrida cancelada", "Gara annullata")
k("ui.race.result.title", "Résultat", "Result", "Resultado", "Ergebnis", "Resultado", "Risultato")
k("ui.race.rank.label", "Place {rank}/{total}", "Place {rank}/{total}", "Puesto {rank}/{total}", "Platz {rank}/{total}", "Lugar {rank}/{total}", "Posto {rank}/{total}")
k("ui.race.time.label", "Temps : {time}", "Time: {time}", "Tiempo: {time}", "Zeit: {time}", "Tempo: {time}", "Tempo: {time}")
k("ui.race.penalty.label", "Pénalité : +{s} s", "Penalty: +{s} s", "Penalización: +{s} s", "Strafe: +{s} s", "Penalização: +{s} s", "Penalità: +{s} s")
k("ui.race.dnf.label", "Non classé", "Did not finish", "No clasificado", "Nicht gewertet", "Não classificado", "Non classificato")
k("ui.race.dq.label", "Disqualifié", "Disqualified", "Descalificado", "Disqualifiziert", "Desqualificado", "Squalificato")
k("ui.race.pb.label", "Record perso", "Personal best", "Mejor marca", "Persönlicher Rekord", "Melhor marca", "Record personale")
k("ui.race.daybest.label", "Record du jour", "Day best", "Récord del día", "Tagesrekord", "Recorde do dia", "Record del giorno")
k("ui.race.weekbest.label", "Record semaine", "Week best", "Récord semanal", "Wochenrekord", "Recorde semanal", "Record settimana")
k("ui.race.reward.label", "Récompense versée", "Reward granted", "Recompensa entregada", "Belohnung erhalten", "Recompensa entregue", "Ricompensa assegnata")
k("ui.race.close.btn", "OK", "OK", "OK", "OK", "OK", "OK")
-- Motifs d'un classement refusé et d'une absence de récompense (Shared/UI/RaceModel.whyKey / rewardLine)
k("ui.race.why.gates.body", "Trop de portes manquées.", "Too many gates missed.", "Demasiadas puertas falladas.", "Zu viele Tore verpasst.", "Demasiadas portas falhadas.", "Troppe porte mancate.")
k(
	"ui.race.why.movement.body",
	"Déplacement ou temps impossible détecté.",
	"Impossible movement or time detected.",
	"Movimiento o tiempo imposible detectado.",
	"Unmögliche Bewegung oder Zeit erkannt.",
	"Movimento ou tempo impossível detetado.",
	"Movimento o tempo impossibile rilevato."
)
k(
	"ui.race.why.connection.body",
	"Connexion trop instable pour valider le temps.",
	"Connection too unstable to validate your time.",
	"Conexión demasiado inestable para validar el tiempo.",
	"Verbindung zu instabil, um die Zeit zu werten.",
	"Ligação demasiado instável para validar o tempo.",
	"Connessione troppo instabile per convalidare il tempo."
)
k(
	"ui.race.why.timeout.body",
	"Temps maximum de la course dépassé.",
	"Maximum race time exceeded.",
	"Tiempo máximo de carrera superado.",
	"Maximale Rennzeit überschritten.",
	"Tempo máximo da corrida ultrapassado.",
	"Tempo massimo di gara superato."
)
k(
	"ui.race.why.window.body",
	"La course s'est fermée avant ton arrivée.",
	"The race closed before you finished.",
	"La carrera se cerró antes de tu llegada.",
	"Das Rennen endete vor deiner Zielankunft.",
	"A corrida fechou antes da tua chegada.",
	"La gara si è chiusa prima del tuo arrivo."
)
k(
	"ui.race.noreward.not_finished.body",
	"Pas de récompense : il faut franchir l'arrivée.",
	"No reward: you must cross the finish line.",
	"Sin recompensa: hay que cruzar la meta.",
	"Keine Belohnung: Du musst ins Ziel kommen.",
	"Sem recompensa: tens de cruzar a meta.",
	"Nessuna ricompensa: devi tagliare il traguardo."
)
k(
	"ui.race.noreward.cooldown.body",
	"Déjà récompensé ici. Prochaine récompense dans {time}, ou en battant ton record.",
	"Already rewarded here. Next reward in {time}, or by beating your best.",
	"Ya recompensado aquí. Próxima recompensa en {time}, o al batir tu récord.",
	"Hier schon belohnt. Nächste Belohnung in {time} oder mit neuer Bestzeit.",
	"Já recompensado aqui. Próxima recompensa em {time}, ou ao bater o teu recorde.",
	"Già premiato qui. Prossima ricompensa tra {time}, o battendo il tuo record."
)
k(
	"ui.race.noreward.too_short.body",
	"Pas de récompense : participation trop courte.",
	"No reward: your run was too short.",
	"Sin recompensa: participación demasiado corta.",
	"Keine Belohnung: Teilnahme zu kurz.",
	"Sem recompensa: participação demasiado curta.",
	"Nessuna ricompensa: partecipazione troppo breve."
)
k(
	"ui.race.noreward.unavailable.body",
	"Récompense indisponible cette fois.",
	"Reward unavailable this time.",
	"Recompensa no disponible esta vez.",
	"Belohnung diesmal nicht verfügbar.",
	"Recompensa indisponível desta vez.",
	"Ricompensa non disponibile questa volta."
)
k(
	"ui.freestyle.why.dq.body",
	"Figures impossibles détectées : ni classement ni récompense.",
	"Impossible tricks detected: no ranking, no reward.",
	"Trucos imposibles detectados: sin clasificación ni recompensa.",
	"Unmögliche Tricks erkannt: keine Wertung, keine Belohnung.",
	"Manobras impossíveis detetadas: sem classificação nem recompensa.",
	"Acrobazie impossibili rilevate: niente classifica né ricompensa."
)
k(
	"ui.freestyle.why.incomplete.body",
	"Aucune descente du parc dans une manche : ni classement ni récompense.",
	"No park run in one of the rounds: no ranking, no reward.",
	"Ninguna bajada del parque en una ronda: sin clasificación ni recompensa.",
	"In einer Runde keine Park-Abfahrt: keine Wertung, keine Belohnung.",
	"Nenhuma descida do parque numa ronda: sem classificação nem recompensa.",
	"Nessuna discesa del parco in una manche: niente classifica né ricompensa."
)
k(
	"ui.freestyle.why.no_score.body",
	"Pas de récompense : aucune figure réussie.",
	"No reward: no trick landed.",
	"Sin recompensa: ningún truco logrado.",
	"Keine Belohnung: kein Trick gestanden.",
	"Sem recompensa: nenhuma manobra conseguida.",
	"Nessuna ricompensa: nessuna acrobazia riuscita."
)

-- Bataille, classements ---------------------------------------------------------------------------
k(
	"race.error.track_locked",
	"Piste verrouillée : niveau ou licence requis.",
	"Track locked: level or licence required.",
	"Pista bloqueada: nivel o licencia requeridos.",
	"Piste gesperrt: Stufe oder Lizenz erforderlich.",
	"Pista bloqueada: nível ou licença necessários.",
	"Pista bloccata: livello o licenza richiesti."
)
k("ui.battle.mode_ffa.btn", "Chacun pour soi", "Free for all", "Todos contra todos", "Jeder gegen jeden", "Todos contra todos", "Tutti contro tutti")
k("ui.battle.mode_teams.btn", "Équipes", "Teams", "Equipos", "Teams", "Equipas", "Squadre")
k("ui.battle.mode_fort_capture.btn", "Capture de fort", "Fort capture", "Captura de fuerte", "Fort erobern", "Captura de forte", "Cattura del forte")
k("ui.battle.mode_koth.btn", "Roi de la colline", "King of the hill", "Rey de la colina", "König des Hügels", "Rei da colina", "Re della collina")
k("ui.play.races.title", "Courses", "Races", "Carreras", "Rennen", "Corridas", "Gare")
k("ui.play.battle.title", "Bataille de neige", "Snow battle", "Batalla de nieve", "Schneeballschlacht", "Batalha de neve", "Battaglia di neve")
k("ui.battle.queued.label", "Recherche d'adversaires…", "Looking for opponents…", "Buscando rivales…", "Gegner werden gesucht…", "À procura de adversários…", "Ricerca avversari…")
k("ui.battle.leave.btn", "Quitter la file", "Leave queue", "Salir de la cola", "Suche abbrechen", "Sair da fila", "Esci dalla coda")
k("ui.battle.result.title", "Bataille terminée", "Battle over", "Batalla terminada", "Schlacht beendet", "Batalha terminada", "Battaglia finita")
k("ui.battle.win.label", "Victoire !", "Victory!", "¡Victoria!", "Sieg!", "Vitória!", "Vittoria!")
k("ui.battle.lose.label", "Défaite", "Defeat", "Derrota", "Niederlage", "Derrota", "Sconfitta")
k("ui.battle.draw.label", "Match nul", "Draw", "Empate", "Unentschieden", "Empate", "Pareggio")
k(
	"ui.battle.hud.eliminated.label",
	"Éliminé · retour dans {s} s",
	"Eliminated · back in {s}s",
	"Eliminado · vuelves en {s} s",
	"Ausgeschieden · zurück in {s} s",
	"Eliminado · voltas em {s} s",
	"Eliminato · rientro tra {s} s"
)
k("ui.battle.hud.ring_out.label", "Hors de la zone !", "Outside the zone!", "¡Fuera de la zona!", "Außerhalb der Zone!", "Fora da zona!", "Fuori dalla zona!")
k("ui.battle.hud.round.label", "Manche {n}/{total}", "Round {n}/{total}", "Ronda {n}/{total}", "Runde {n}/{total}", "Ronda {n}/{total}", "Round {n}/{total}")
k("ui.battle.hud.round_start.label", "Manche {n} !", "Round {n}!", "¡Ronda {n}!", "Runde {n}!", "Ronda {n}!", "Round {n}!")
k("ui.battle.hud.go.label", "C'est parti !", "Go!", "¡Ya!", "Los!", "Já!", "Via!")
k("ui.battle.hud.round_won.label", "Manche remportée", "Round won", "Ronda ganada", "Runde gewonnen", "Ronda ganha", "Round vinto")
k("ui.battle.hud.round_over.label", "Fin de manche", "Round over", "Fin de ronda", "Rundenende", "Fim de ronda", "Fine round")
k("ui.battle.hud.ammo.label", "Boules {n}/{max}", "Snowballs {n}/{max}", "Bolas {n}/{max}", "Schneebälle {n}/{max}", "Bolas {n}/{max}", "Palle {n}/{max}")
k("ui.battle.hud.score.label", "Score {n}", "Score {n}", "Puntos {n}", "Punkte {n}", "Pontos {n}", "Punti {n}")
k("ui.battle.hud.protected.label", "Protégé", "Protected", "Protegido", "Geschützt", "Protegido", "Protetto")
k("ui.battle.hud.throw.btn", "Lancer", "Throw", "Lanzar", "Werfen", "Lançar", "Lancia")
-- camps (batailles d'équipe) : le symbole (● ▲) est ajouté par l'interface, la couleur ne suffit jamais seule
k("ui.battle.hud.team1.label", "Équipe bleue", "Blue team", "Equipo azul", "Team Blau", "Equipa azul", "Squadra blu")
k("ui.battle.hud.team2.label", "Équipe rouge", "Red team", "Equipo rojo", "Team Rot", "Equipa vermelha", "Squadra rossa")
k(
	"ui.battle.hud.teams.hint",
	"Équipe bleue {blue} – {red} rouge / {limit}",
	"Blue team {blue} – {red} Red / {limit}",
	"Equipo azul {blue} – {red} rojo / {limit}",
	"Team Blau {blue} – {red} Rot / {limit}",
	"Equipa azul {blue} – {red} vermelha / {limit}",
	"Squadra blu {blue} – {red} rossa / {limit}"
)
k("ui.battle.hud.your_team.label", "Ton camp : {team}", "Your side: {team}", "Tu bando: {team}", "Deine Seite: {team}", "O teu lado: {team}", "Il tuo lato: {team}")
k("ui.battle.hud.ally.label", "Allié", "Ally", "Aliado", "Verbündeter", "Aliado", "Alleato")
k("ui.battle.hud.neutral.label", "Neutre", "Neutral", "Neutral", "Neutral", "Neutro", "Neutrale")
k("ui.battle.zone.fort_ouest.label", "Fort ouest", "West fort", "Fuerte oeste", "Westfort", "Forte oeste", "Forte ovest")
k("ui.battle.zone.fort_est.label", "Fort est", "East fort", "Fuerte este", "Ostfort", "Forte este", "Forte est")
k("ui.battle.zone.colline.label", "Colline", "Hill", "Colina", "Hügel", "Colina", "Collina")
k("ui.battle.hud.fort.label", "Fort {name}", "Fort {name}", "Fuerte {name}", "Fort {name}", "Forte {name}", "Forte {name}")
k("ui.battle.aborted.label", "Match interrompu", "Match interrupted", "Partida interrumpida", "Match abgebrochen", "Partida interrompida", "Partita interrotta")
k("ui.battle.rank.label", "Place {n}", "Place {n}", "Puesto {n}", "Platz {n}", "Lugar {n}", "Posto {n}")
k("ui.battle.score.label", "Score : {n}", "Score: {n}", "Puntos: {n}", "Punkte: {n}", "Pontos: {n}", "Punti: {n}")
k("ui.battle.elims.label", "Éliminations : {n}", "Eliminations: {n}", "Eliminaciones: {n}", "Eliminierungen: {n}", "Eliminações: {n}", "Eliminazioni: {n}")
k("ui.battle.deaths.label", "Éliminé : {n} fois", "Eliminated: {n} times", "Eliminado: {n} veces", "Ausgeschieden: {n}-mal", "Eliminado: {n} vezes", "Eliminato: {n} volte")
k("ui.boards.race.btn", "Courses", "Races", "Carreras", "Rennen", "Corridas", "Gare")
k("ui.boards.battle.btn", "Batailles", "Battles", "Batallas", "Schlachten", "Batalhas", "Battaglie")
k("ui.boards.day.btn", "Jour", "Day", "Día", "Tag", "Dia", "Giorno")
k("ui.boards.week.btn", "Semaine", "Week", "Semana", "Woche", "Semana", "Settimana")
k("ui.boards.all.btn", "Global", "All time", "Total", "Gesamt", "Total", "Totale")
k("ui.boards.you.tag", "Toi", "You", "Tú", "Du", "Tu", "Tu")
k("ui.boards.wins.label", "{n} victoires", "{n} wins", "{n} victorias", "{n} Siege", "{n} vitórias", "{n} vittorie")
k("ui.boards.empty.body", "Aucun résultat pour l'instant.", "No results yet.", "Aún no hay resultados.", "Noch keine Ergebnisse.", "Ainda sem resultados.", "Ancora nessun risultato.")
k(
	"ui.boards.error.body",
	"Classement indisponible pour le moment.",
	"Leaderboard unavailable right now.",
	"Clasificación no disponible ahora.",
	"Rangliste gerade nicht verfügbar.",
	"Classificação indisponível agora.",
	"Classifica non disponibile al momento."
)
k("ui.boards.loading.body", "Chargement…", "Loading…", "Cargando…", "Wird geladen…", "A carregar…", "Caricamento…")

-- Événements ---------------------------------------------------------------------------------------
k("event.flash_race.name", "Course éclair", "Flash race", "Carrera relámpago", "Blitzrennen", "Corrida relâmpago", "Gara lampo")
k("event.snowball_frenzy.name", "Frénésie de boules de neige", "Snowball frenzy", "Frenesí de bolas de nieve", "Schneeball-Rausch", "Frenesim de bolas de neve", "Frenesia di palle di neve")
k(
	"ui.events.running.label",
	"En cours · fin dans {time}",
	"Live · ends in {time}",
	"En curso · termina en {time}",
	"Läuft · endet in {time}",
	"Em curso · termina em {time}",
	"In corso · termina tra {time}"
)
k("ui.events.upcoming.label", "Commence dans {time}", "Starts in {time}", "Empieza en {time}", "Beginnt in {time}", "Começa em {time}", "Inizia tra {time}")
k(
	"ui.events.empty.body",
	"Aucun événement prévu pour le moment.",
	"No events scheduled right now.",
	"No hay eventos programados ahora.",
	"Gerade keine Events geplant.",
	"Sem eventos agendados de momento.",
	"Nessun evento in programma al momento."
)
k(
	"ui.events.error.body",
	"Calendrier indisponible pour le moment.",
	"Calendar unavailable right now.",
	"Calendario no disponible ahora.",
	"Kalender gerade nicht verfügbar.",
	"Calendário indisponível agora.",
	"Calendario non disponibile al momento."
)
k("ui.missions.done.btn", "Récupérée", "Claimed", "Reclamada", "Abgeholt", "Resgatada", "Riscossa")
k("ui.boards.unranked.label", "Pas encore classé", "Not ranked yet", "Aún sin clasificar", "Noch nicht platziert", "Ainda sem lugar", "Non ancora in classifica")
k("ui.events.live.tag", "En cours", "Live", "En curso", "Läuft", "A decorrer", "In corso")
k("ui.events.soon.tag", "À venir", "Upcoming", "Próximo", "Demnächst", "Em breve", "In arrivo")
k("ui.events.ended.tag", "Terminé", "Ended", "Terminado", "Beendet", "Terminado", "Concluso")
k("ui.events.ended.label", "Événement terminé", "Event ended", "Evento terminado", "Event beendet", "Evento terminado", "Evento concluso")
k("ui.events.announce.label", "{name} dans {n} min", "{name} in {n} min", "{name} en {n} min", "{name} in {n} Min.", "{name} em {n} min", "{name} tra {n} min")
k("ui.events.start.label", "{name} commence !", "{name} is starting!", "¡{name} empieza!", "{name} beginnt!", "{name} começou!", "{name} inizia!")

-- Freestyle ---------------------------------------------------------------------------------------
k(
	"freestyle.error.cooldown",
	"Attends un instant avant de relancer.",
	"Wait a moment before trying again.",
	"Espera un momento antes de volver a intentarlo.",
	"Warte kurz, bevor du es erneut versuchst.",
	"Espera um momento antes de tentar de novo.",
	"Attendi un momento prima di riprovare."
)
k(
	"freestyle.error.already_in_contest",
	"Tu es déjà inscrit à un concours.",
	"You are already in a contest.",
	"Ya estás inscrito en un concurso.",
	"Du nimmst bereits an einem Wettbewerb teil.",
	"Já estás inscrito num concurso.",
	"Sei già iscritto a un concorso."
)
k(
	"freestyle.error.busy_elsewhere",
	"Termine d'abord ta remontée ou ton épreuve en cours.",
	"Finish your lift ride or current event first.",
	"Termina antes tu remonte o tu prueba en curso.",
	"Beende zuerst deine Liftfahrt oder deinen laufenden Wettbewerb.",
	"Termina primeiro a tua subida ou a prova em curso.",
	"Finisci prima la risalita o la prova in corso."
)
k(
	"freestyle.error.no_zone",
	"Aucune zone de freestyle disponible pour le moment.",
	"No freestyle zone available right now.",
	"No hay zona de freestyle disponible ahora.",
	"Gerade keine Freestyle-Zone verfügbar.",
	"Sem zona de freestyle disponível de momento.",
	"Nessuna zona freestyle disponibile al momento."
)
k(
	"freestyle.error.no_license",
	"Ta licence ne donne pas encore accès au parc.",
	"Your licence doesn't give access to the park yet.",
	"Tu licencia aún no da acceso al parque.",
	"Deine Lizenz berechtigt noch nicht zum Park.",
	"A tua licença ainda não dá acesso ao parque.",
	"La tua licenza non dà ancora accesso al parco."
)
k(
	"freestyle.error.too_many_contests",
	"Trop de concours en cours. Réessaie bientôt.",
	"Too many contests running. Try again soon.",
	"Demasiados concursos en curso. Inténtalo pronto.",
	"Zu viele Wettbewerbe laufen. Versuche es bald erneut.",
	"Demasiados concursos em curso. Tenta em breve.",
	"Troppi concorsi in corso. Riprova a breve."
)
k(
	"freestyle.error.not_in_contest",
	"Tu n'es inscrit à aucun concours.",
	"You are not in a contest.",
	"No estás inscrito en ningún concurso.",
	"Du nimmst an keinem Wettbewerb teil.",
	"Não estás inscrito em nenhum concurso.",
	"Non sei iscritto a nessun concorso."
)
k("freestyle.error.full", "Le concours est complet.", "The contest is full.", "El concurso está completo.", "Der Wettbewerb ist voll.", "O concurso está cheio.", "Il concorso è al completo.")
k(
	"freestyle.error.contest_not_open",
	"Ce concours n'accepte plus d'inscriptions.",
	"This contest is no longer open.",
	"Este concurso ya no admite inscripciones.",
	"Dieser Wettbewerb nimmt keine Anmeldungen mehr an.",
	"Este concurso já não aceita inscrições.",
	"Questo concorso non accetta più iscrizioni."
)
k(
	"freestyle.queue.timeout",
	"Pas assez de joueurs pour le concours. Essaie un contre-la-montre !",
	"Not enough players for the contest. Try a time trial!",
	"No hay jugadores suficientes para el concurso. ¡Prueba una contrarreloj!",
	"Nicht genug Spieler für den Wettbewerb. Probier ein Zeitfahren!",
	"Jogadores insuficientes para o concurso. Experimenta um contrarrelógio!",
	"Giocatori insufficienti per il concorso. Prova una gara a cronometro!"
)
k(
	"freestyle.left.busy",
	"Tu étais occupé ailleurs au départ de la manche : tu quittes le concours.",
	"You were busy elsewhere when the round started: you left the contest.",
	"Estabas ocupado al empezar la ronda: sales del concurso.",
	"Du warst beim Start der Runde beschäftigt: Du verlässt den Wettbewerb.",
	"Estavas ocupado no início da ronda: sais do concurso.",
	"Eri occupato all'inizio della manche: esci dal concorso."
)
k("ui.play.freestyle.title", "Freestyle", "Freestyle", "Freestyle", "Freestyle", "Freestyle", "Freestyle")
k("ui.freestyle.join.btn", "Rejoindre le concours", "Join the contest", "Unirse al concurso", "Mitmachen", "Entrar no concurso", "Partecipa al concorso")
k(
	"ui.freestyle.round.label",
	"Manche {round}/{rounds} · {time}",
	"Round {round}/{rounds} · {time}",
	"Ronda {round}/{rounds} · {time}",
	"Runde {round}/{rounds} · {time}",
	"Ronda {round}/{rounds} · {time}",
	"Manche {round}/{rounds} · {time}"
)
k("ui.freestyle.collecting.label", "Calcul des scores…", "Tallying scores…", "Calculando puntos…", "Punkte werden berechnet…", "A calcular pontos…", "Calcolo dei punteggi…")
k("ui.freestyle.result.title", "Concours terminé", "Contest over", "Concurso terminado", "Wettbewerb beendet", "Concurso terminado", "Concorso terminato")
k("ui.freestyle.session.title", "Session freestyle", "Freestyle session", "Sesión freestyle", "Freestyle-Session", "Sessão freestyle", "Sessione freestyle")
k("ui.freestyle.total.label", "Total : {n} points", "Total: {n} points", "Total: {n} puntos", "Gesamt: {n} Punkte", "Total: {n} pontos", "Totale: {n} punti")
k("ui.freestyle.score.label", "Score : {n}", "Score: {n}", "Puntos: {n}", "Punkte: {n}", "Pontos: {n}", "Punti: {n}")
k("ui.freestyle.tricks.label", "Figures : {n}", "Tricks: {n}", "Trucos: {n}", "Tricks: {n}", "Manobras: {n}", "Figure: {n}")
k("ui.freestyle.combos.label", "Combos : {n}", "Combos: {n}", "Combos: {n}", "Combos: {n}", "Combos: {n}", "Combo: {n}")
k("ui.freestyle.bestcombo.label", "Meilleur combo : {n}", "Best combo: {n}", "Mejor combo: {n}", "Bester Combo: {n}", "Melhor combo: {n}", "Miglior combo: {n}")
k(
	"ui.freestyle.livebanner.hint",
	"Manche {round}/{rounds} · {time} · Total {total}",
	"Round {round}/{rounds} · {time} · Total {total}",
	"Ronda {round}/{rounds} · {time} · Total {total}",
	"Runde {round}/{rounds} · {time} · Gesamt {total}",
	"Ronda {round}/{rounds} · {time} · Total {total}",
	"Manche {round}/{rounds} · {time} · Totale {total}"
)

-- Retours de gains, niveau, rang ---------------------------------------------------------------
k("ui.progress.level.label", "Niveau {n} !", "Level {n}!", "¡Nivel {n}!", "Stufe {n}!", "Nível {n}!", "Livello {n}!")
k("ui.progress.rank.label", "Nouveau rang : {rank}", "New rank: {rank}", "Nuevo rango: {rank}", "Neuer Rang: {rank}", "Novo rank: {rank}", "Nuovo rango: {rank}")
k("ui.input.key_space.label", "Espace", "Space", "Espacio", "Leertaste", "Espaço", "Spazio")

k("ui.race.false_start.label", "Faux départ !", "False start!", "¡Salida falsa!", "Fehlstart!", "Falsa partida!", "Falsa partenza!")

-- Fin de descente / découverte (DescentResult) -----------------------------------------------------
k("descent.result.done", "Descente terminée", "Run complete", "Descenso terminado", "Abfahrt beendet", "Descida concluída", "Discesa completata")
k("descent.result.record", "Nouveau record personnel !", "New personal best!", "¡Nuevo récord personal!", "Neuer persönlicher Rekord!", "Novo recorde pessoal!", "Nuovo record personale!")
k("descent.result.reputation", "+{n} réputation", "+{n} reputation", "+{n} reputación", "+{n} Ruf", "+{n} reputação", "+{n} reputazione")
k(
	"descent.result.cooldown",
	"Prochaine récompense dans {s} s",
	"Next reward in {s} s",
	"Próxima recompensa en {s} s",
	"Nächste Belohnung in {s} s",
	"Próxima recompensa em {s} s",
	"Prossima ricompensa tra {s} s"
)
k(
	"descent.result.counted",
	"Descente comptée pour tes missions ! Prochaine prime dans {s} s",
	"Run counted for your missions! Next bonus in {s} s",
	"¡Descenso contado para tus misiones! Próxima prima en {s} s",
	"Abfahrt zählt für deine Missionen! Nächster Bonus in {s} s",
	"Descida contada para as tuas missões! Próximo prémio em {s} s",
	"Discesa contata per le tue missioni! Prossimo premio tra {s} s"
)
k(
	"descent.result.too_short",
	"Descente trop courte : pas de récompense",
	"Run too short: no reward",
	"Descenso demasiado corto: sin recompensa",
	"Abfahrt zu kurz: keine Belohnung",
	"Descida demasiado curta: sem recompensa",
	"Discesa troppo breve: nessuna ricompensa"
)
k(
	"descent.result.daily_cap",
	"Plafond du jour atteint : plus de gains aujourd'hui",
	"Daily limit reached: no more rewards today",
	"Límite diario alcanzado: sin más recompensas hoy",
	"Tageslimit erreicht: heute keine Belohnungen mehr",
	"Limite diário atingido: sem mais recompensas hoje",
	"Limite giornaliero raggiunto: niente più ricompense oggi"
)
k(
	"descent.result.error",
	"Récompense indisponible pour le moment",
	"Reward unavailable right now",
	"Recompensa no disponible ahora",
	"Belohnung gerade nicht verfügbar",
	"Recompensa indisponível agora",
	"Ricompensa non disponibile ora"
)
k("descent.result.poi", "Lieu découvert : {name}", "Place discovered: {name}", "Lugar descubierto: {name}", "Ort entdeckt: {name}", "Local descoberto: {name}", "Luogo scoperto: {name}")
k("descent.result.poi_generic", "Nouveau lieu découvert", "New place discovered", "Nuevo lugar descubierto", "Neuer Ort entdeckt", "Novo local descoberto", "Nuovo luogo scoperto")

k(
	"ui.tuto.select_pad.hint",
	"Manette : A pour valider · Select pour passer",
	"Gamepad: A to confirm · Select to skip",
	"Mando: A para confirmar · Select para omitir",
	"Gamepad: A bestätigen · Select überspringen",
	"Comando: A para confirmar · Select para saltar",
	"Controller: A per confermare · Select per saltare"
)
k(
	"ui.tuto.next_pad.hint",
	"Manette : croix bas = suivant · Select = passer",
	"Gamepad: D-pad down = next · Select = skip",
	"Mando: cruceta abajo = siguiente · Select = omitir",
	"Gamepad: Steuerkreuz unten = weiter · Select = Ende",
	"Comando: direcional baixo = seguinte · Select = saltar",
	"Controller: croce giù = avanti · Select = salta"
)
k("ui.guide.distance.label", "{name} · {m} m", "{name} · {m} m", "{name} · {m} m", "{name} · {m} m", "{name} · {m} m", "{name} · {m} m")
k("ui.level_required.label", "Niveau {n} requis", "Level {n} required", "Nivel {n} requerido", "Stufe {n} erforderlich", "Nível {n} necessário", "Livello {n} richiesto")
k(
	"ui.play.present.label",
	"Il faut {n} joueurs ({count} ici)",
	"Needs {n} players ({count} here)",
	"Faltan jugadores: {count}/{n}",
	"{n} Spieler nötig ({count} hier)",
	"Faltam jogadores: {count}/{n}",
	"Mancano giocatori: {count}/{n}"
)
k("ui.play.min_players.label", "{n}+ joueurs", "{n}+ players", "{n}+ jugadores", "{n}+ Spieler", "{n}+ jogadores", "{n}+ giocatori")
k(
	"ui.play.waiting.label",
	"En attente : {count}/{min} joueurs",
	"Waiting: {count}/{min} players",
	"En espera: {count}/{min} jugadores",
	"Warten: {count}/{min} Spieler",
	"Em espera: {count}/{min} jogadores",
	"In attesa: {count}/{min} giocatori"
)
k(
	"ui.daily.ready.body",
	"Récompense du jour à récupérer : {n} pièces (menu, Missions)",
	"Daily reward to collect: {n} coins (menu, Missions)",
	"Recompensa diaria por recoger: {n} monedas (menú, Misiones)",
	"Tagesbelohnung zum Abholen: {n} Münzen (Menü, Missionen)",
	"Recompensa diária por recolher: {n} moedas (menu, Missões)",
	"Premio del giorno da ritirare: {n} monete (menu, Missioni)"
)
-- Licences qui viennent de s'ouvrir (annonce après un gain de niveau). « pro » n'ouvre aucun contenu : pas de texte, donc pas d'annonce.
k("ui.progress.open_park.label", "Snowpark ouvert !", "Snowpark open!", "¡Snowpark abierto!", "Snowpark offen!", "Snowpark aberto!", "Snowpark aperto!")
k("ui.progress.open_blue.label", "Pistes bleues ouvertes !", "Blue slopes open!", "¡Pistas azules abiertas!", "Blaue Pisten offen!", "Pistas azuis abertas!", "Piste blu aperte!")
k("ui.progress.open_night.label", "Pistes de nuit ouvertes !", "Night slopes open!", "¡Pistas nocturnas abiertas!", "Nachtpisten offen!", "Pistas noturnas abertas!", "Piste notturne aperte!")
k("ui.progress.open_red.label", "Pistes rouges ouvertes !", "Red slopes open!", "¡Pistas rojas abiertas!", "Rote Pisten offen!", "Pistas vermelhas abertas!", "Piste rosse aperte!")
k("ui.progress.open_black.label", "Pistes noires ouvertes !", "Black slopes open!", "¡Pistas negras abiertas!", "Schwarze Pisten offen!", "Pistas pretas abertas!", "Piste nere aperte!")
k("ui.progress.open_freeride.label", "Freeride ouvert !", "Freeride open!", "¡Freeride abierto!", "Freeride offen!", "Freeride aberto!", "Freeride aperto!")
-- Missions terminées d'une période écoulée, versées par le serveur ({gains} = « +900 Pièces  ·  +3 Jetons  ·  +530 XP »).
k(
	"ui.missions.late_yesterday.body",
	"Récompenses d'hier : {gains}",
	"Yesterday's rewards: {gains}",
	"Recompensas de ayer: {gains}",
	"Belohnungen von gestern: {gains}",
	"Recompensas de ontem: {gains}",
	"Ricompense di ieri: {gains}"
)
k(
	"ui.missions.late_week.body",
	"Récompenses de la semaine passée : {gains}",
	"Last week's rewards: {gains}",
	"Recompensas de la semana pasada: {gains}",
	"Belohnungen der letzten Woche: {gains}",
	"Recompensas da semana passada: {gains}",
	"Ricompense della settimana scorsa: {gains}"
)
k(
	"ui.missions.late_past.body",
	"Missions terminées, récompenses versées : {gains}",
	"Completed missions, rewards paid: {gains}",
	"Misiones completadas, recompensas pagadas: {gains}",
	"Erledigte Missionen, Belohnungen gutgeschrieben: {gains}",
	"Missões concluídas, recompensas pagas: {gains}",
	"Missioni completate, ricompense versate: {gains}"
)
k(
	"ui.missions.ready_many.body",
	"{n} missions terminées : à récupérer",
	"{n} missions complete: ready to collect",
	"{n} misiones completadas: por recoger",
	"{n} Missionen geschafft: abholbereit",
	"{n} missões concluídas: por recolher",
	"{n} missioni completate: da ritirare"
)
k("ui.goal.next.label", "Encore {n} XP : {name}", "{n} XP to go: {name}", "Faltan {n} XP: {name}", "Noch {n} XP: {name}", "Faltam {n} XP: {name}", "Ancora {n} XP: {name}")
k(
	"ui.goal.claim.label",
	"Récompense à récupérer : Missions",
	"Reward to claim: Missions",
	"Recompensa por recoger: Misiones",
	"Belohnung abholen: Missionen",
	"Recompensa por recolher: Missões",
	"Premio da ritirare: Missioni"
)
k(
	"ui.goal.track.hint",
	"À essayer : {name} (menu, Jouer)",
	"Try {name} (menu, Play)",
	"Prueba {name} (menú, Jugar)",
	"Probier {name} (Menü, Spielen)",
	"Experimenta {name} (menu, Jogar)",
	"Prova {name} (menu, Gioca)"
)
k(
	"ui.goal.item.hint",
	"À ta portée en boutique : {name}",
	"You can afford: {name}",
	"Ya puedes comprar: {name}",
	"Im Shop für dich drin: {name}",
	"Já podes comprar: {name}",
	"Puoi permetterti: {name}"
)
-- Glisse (session Glisse) : HUD de glisse, retour au départ, aide des commandes --------------------------------------

-- Écran de chargement (ReplicatedFirst/LoadingScreen) ---
k("ui.loading.assets.label", "Chargement des pistes…", "Loading the slopes…", "Cargando las pistas…", "Pisten werden geladen…", "A carregar as pistas…", "Caricamento delle piste…")
k(
	"ui.loading.world.label",
	"La station se prépare…",
	"The resort is getting ready…",
	"La estación se prepara…",
	"Das Skigebiet wird vorbereitet…",
	"A estância está a preparar-se…",
	"La stazione si prepara…"
)
k(
	"ui.loading.profile.label",
	"Récupération de ton profil…",
	"Fetching your profile…",
	"Recuperando tu perfil…",
	"Dein Profil wird geladen…",
	"A obter o teu perfil…",
	"Recupero del tuo profilo…"
)
k("ui.loading.ready.label", "C'est parti !", "Let's go!", "¡Vamos!", "Los geht's!", "Vamos lá!", "Si parte!")
k("ui.loading.tip.title", "Astuce", "Tip", "Consejo", "Tipp", "Dica", "Consiglio")
k(
	"ui.loading.tip_1.hint",
	"Freine avant les virages serrés pour garder le contrôle.",
	"Brake before tight turns to stay in control.",
	"Frena antes de las curvas cerradas para mantener el control.",
	"Bremse vor engen Kurven, um die Kontrolle zu behalten.",
	"Trava antes das curvas fechadas para manteres o controlo.",
	"Frena prima delle curve strette per restare in controllo."
)
k(
	"ui.loading.tip_2.hint",
	"Les remontées te ramènent en haut des pistes.",
	"Lifts take you back to the top of the slopes.",
	"Los remontes te llevan a lo alto de las pistas.",
	"Lifte bringen dich wieder nach oben.",
	"Os teleféricos levam-te ao topo das pistas.",
	"Gli impianti ti riportano in cima alle piste."
)
k(
	"ui.loading.tip_3.hint",
	"Explore la montagne : chaque zone découverte compte.",
	"Explore the mountain: every discovered zone counts.",
	"Explora la montaña: cada zona descubierta cuenta.",
	"Erkunde den Berg: Jede entdeckte Zone zählt.",
	"Explora a montanha: cada zona descoberta conta.",
	"Esplora la montagna: ogni zona scoperta conta."
)
k(
	"ui.loading.tip_4.hint",
	"Passe tous les points de contrôle pour valider ta course.",
	"Pass every checkpoint to validate your race.",
	"Pasa todos los puntos de control para validar tu carrera.",
	"Passiere alle Kontrollpunkte, damit dein Rennen zählt.",
	"Passa todos os pontos de controlo para validar a corrida.",
	"Passa tutti i checkpoint per convalidare la gara."
)
k(
	"ui.loading.tip_5.hint",
	"Attends le signal : un faux départ est sanctionné.",
	"Wait for the signal: a false start is penalised.",
	"Espera la señal: una salida falsa se penaliza.",
	"Warte auf das Signal: Fehlstarts werden bestraft.",
	"Espera pelo sinal: uma falsa partida é penalizada.",
	"Aspetta il segnale: la falsa partenza è penalizzata."
)
k(
	"ui.loading.tip_6.hint",
	"Enchaîne les figures pour faire monter ton combo.",
	"Chain tricks to build up your combo.",
	"Encadena trucos para subir tu combo.",
	"Verkette Tricks, um dein Combo zu steigern.",
	"Encadeia manobras para subir o teu combo.",
	"Concatena le figure per far salire il combo."
)
k(
	"ui.loading.tip_7.hint",
	"Les missions du jour se renouvellent chaque jour.",
	"Daily missions refresh every day.",
	"Las misiones diarias se renuevan cada día.",
	"Tagesmissionen erneuern sich jeden Tag.",
	"As missões diárias renovam-se todos os dias.",
	"Le missioni giornaliere si rinnovano ogni giorno."
)
k(
	"ui.loading.tip_8.hint",
	"En bataille, vise bien : chaque boule de neige compte.",
	"In battle, aim well: every snowball counts.",
	"En batalla, apunta bien: cada bola de nieve cuenta.",
	"Im Kampf gut zielen: Jeder Schneeball zählt.",
	"Na batalha, mira bem: cada bola de neve conta.",
	"In battaglia mira bene: ogni palla di neve conta."
)
k(
	"ui.loading.tip_9.hint",
	"Règle le son et les effets dans les Paramètres.",
	"Adjust sound and effects in Settings.",
	"Ajusta el sonido y los efectos en Ajustes.",
	"Stelle Ton und Effekte in den Einstellungen ein.",
	"Ajusta o som e os efeitos nas Definições.",
	"Regola audio ed effetti nelle Impostazioni."
)
k(
	"ui.loading.tip_10.hint",
	"Tu peux revoir le tutoriel depuis les Paramètres.",
	"You can replay the tutorial from Settings.",
	"Puedes repetir el tutorial desde Ajustes.",
	"Das Tutorial kannst du in den Einstellungen wiederholen.",
	"Podes rever o tutorial nas Definições.",
	"Puoi rivedere il tutorial dalle Impostazioni."
)
k(
	"ui.loading.tip_11.hint",
	"Aucun achat ne donne d'avantage en course.",
	"No purchase gives an advantage in a race.",
	"Ninguna compra da ventaja en carrera.",
	"Kein Kauf verschafft dir einen Vorteil im Rennen.",
	"Nenhuma compra dá vantagem numa corrida.",
	"Nessun acquisto dà vantaggio in gara."
)

-- Indices contextuels, états communs ---
k(
	"ui.hint.freestyle.body",
	"Dans une zone freestyle, saute puis enchaîne les figures. Une bonne réception garde ton combo.",
	"In a freestyle zone, jump and chain tricks. A clean landing keeps your combo.",
	"En una zona freestyle, salta y encadena trucos. Una buena caída mantiene tu combo.",
	"In einer Freestyle-Zone springst du und verkettest Tricks. Eine saubere Landung hält dein Combo.",
	"Numa zona freestyle, salta e encadeia manobras. Uma boa aterragem mantém o teu combo.",
	"In una zona freestyle salta e concatena le figure. Un buon atterraggio mantiene il combo."
)
k(
	"ui.hint.freestyle_kb.body",
	"En l'air : Maj + Q/D pour tourner, Maj + Z/S pour un salto, F pour un grab.",
	"In the air: Shift + A/D to spin, Shift + W/S to flip, F to grab.",
	"En el aire: Mayús + A/D gira, Mayús + W/S da un mortal, F hace un grab.",
	"In der Luft: Umsch + A/D dreht, Umsch + W/S macht einen Salto, F greift.",
	"No ar: Shift + A/D roda, Shift + W/S faz um mortal, F faz um grab.",
	"In aria: Maiusc + A/D per girare, Maiusc + W/S per un salto, F per un grab."
)
k(
	"ui.hint.freestyle_pad.body",
	"En l'air : R1 + stick gauche pour tourner ou un salto, B pour un grab.",
	"In the air: R1 + left stick to spin or flip, B to grab.",
	"En el aire: R1 + stick izq. para girar o dar un mortal, B para un grab.",
	"In der Luft: R1 + linker Stick für Drehung oder Salto, B zum Greifen.",
	"No ar: R1 + stick esq. para rodar ou dar um mortal, B para um grab.",
	"In aria: R1 + stick sinistro per girare o un salto, B per un grab."
)
k(
	"ui.hint.freestyle_touch.body",
	"En l'air : tiens « Figure » et pousse le joystick pour tourner, ou « Grab ».",
	'In the air: hold "Trick" and push the joystick to spin, or "Grab".',
	"En el aire: mantén «Truco» y mueve el joystick para girar, o «Grab».",
	"In der Luft: „Trick“ halten und Joystick bewegen zum Drehen, oder „Grab“.",
	"No ar: segura «Manobra» e move o joystick para rodar, ou «Grab».",
	"In aria: tieni «Trick» e muovi il joystick per girare, oppure «Grab»."
)
k(
	"ui.hint.lift.body",
	"Monte à bord de la remontée pour rejoindre le haut de la montagne, puis redescends.",
	"Board the lift to reach the top of the mountain, then ride back down.",
	"Sube al remonte para llegar a lo alto de la montaña y vuelve a bajar.",
	"Steige in den Lift, um den Gipfel zu erreichen, und fahre wieder hinab.",
	"Sobe ao teleférico para chegar ao topo da montanha e volta a descer.",
	"Sali sull'impianto per raggiungere la cima della montagna, poi scendi."
)
k(
	"ui.hint.map.body",
	"La carte montre les pistes, les remontées et les zones à découvrir. Explore pour les révéler.",
	"The map shows slopes, lifts and zones to discover. Explore to reveal them.",
	"El mapa muestra pistas, remontes y zonas por descubrir. Explora para revelarlas.",
	"Die Karte zeigt Pisten, Lifte und Zonen zum Entdecken. Erkunde, um sie aufzudecken.",
	"O mapa mostra pistas, teleféricos e zonas por descobrir. Explora para as revelar.",
	"La mappa mostra piste, impianti e zone da scoprire. Esplora per rivelarle."
)
k(
	"ui.hint.race.body",
	"Passe les points de contrôle dans l'ordre. Attends le signal de départ pour éviter la pénalité.",
	"Pass the checkpoints in order. Wait for the start signal to avoid a penalty.",
	"Pasa los puntos de control en orden. Espera la señal de salida para evitar la penalización.",
	"Passiere die Kontrollpunkte der Reihe nach. Warte aufs Startsignal, um Strafen zu vermeiden.",
	"Passa os pontos de controlo por ordem. Espera pelo sinal de partida para evitar a penalização.",
	"Passa i checkpoint in ordine. Aspetta il segnale di partenza per evitare la penalità."
)
k("ui.common.retry.btn", "Réessayer", "Retry", "Reintentar", "Erneut versuchen", "Tentar de novo", "Riprova")
k("ui.common.loading.body", "Chargement…", "Loading…", "Cargando…", "Wird geladen…", "A carregar…", "Caricamento…")

-- Menus sans friction : Jouer, Carte, Tutoriel ----------------------------------------------------
k(
	"ui.play.error.body",
	"Impossible d'afficher les pistes.",
	"Couldn't load the runs.",
	"No se pudieron cargar las pistas.",
	"Pisten konnten nicht geladen werden.",
	"Não foi possível carregar as pistas.",
	"Impossibile caricare le piste."
)
k(
	"ui.play.join_failed.body",
	"Inscription impossible, réessaie.",
	"Couldn't join, try again.",
	"No se pudo unir, inténtalo de nuevo.",
	"Beitritt fehlgeschlagen, versuch es erneut.",
	"Não foi possível entrar, tenta de novo.",
	"Iscrizione non riuscita, riprova."
)
k("ui.map.you.label", "Tu es ici", "You are here", "Estás aquí", "Du bist hier", "Estás aqui", "Sei qui")
k(
	"ui.map.error.body",
	"Impossible d'afficher la carte.",
	"Couldn't load the map.",
	"No se pudo cargar el mapa.",
	"Karte konnte nicht geladen werden.",
	"Não foi possível carregar o mapa.",
	"Impossibile caricare la mappa."
)
k("ui.tuto.skip.btn", "Passer", "Skip", "Omitir", "Überspringen", "Saltar", "Salta")
k(
	"ui.tuto.skip_pad.hint",
	"Manette : Select pour passer le tutoriel",
	"Gamepad: Select to skip the tutorial",
	"Mando: Select para omitir el tutorial",
	"Gamepad: Select zum Überspringen",
	"Comando: Select para saltar o tutorial",
	"Controller: Select per saltare il tutorial"
)
-- Glisse (session Glisse) : HUD de glisse, retour au départ, aide des commandes --------------------------------------
k("ui.glisse.restart.btn", "Recommencer", "Restart", "Reiniciar", "Neustart", "Recomeçar", "Ricomincia")
k("ui.glisse.walk.btn", "À pied", "Walk", "A pie", "Zu Fuß", "A pé", "A piedi")
k("ui.glisse.ride.btn", "Chausser", "Gear up", "Equiparse", "Anschnallen", "Equipar", "Calza")
k("ui.glisse.jump.btn", "Saut", "Jump", "Salto", "Sprung", "Salto", "Salto")
k("ui.glisse.trick.btn", "Figure", "Trick", "Truco", "Trick", "Manobra", "Trick")
k("ui.glisse.grab.btn", "Grab", "Grab", "Grab", "Grab", "Grab", "Grab")
k("ui.glisse.best.label", "Meilleur : {time}", "Best: {time}", "Mejor: {time}", "Bestzeit: {time}", "Melhor: {time}", "Migliore: {time}")
k("ui.glisse.start.hint", "Départ !", "Go!", "¡Salida!", "Los!", "Partida!", "Via!")
k("ui.glisse.finish.hint", "Arrivée : {time}", "Finish: {time}", "Llegada: {time}", "Ziel: {time}", "Chegada: {time}", "Arrivo: {time}")
k(
	"ui.glisse.new_best.hint",
	"Arrivée : {time}, meilleur temps !",
	"Finish: {time}, new best!",
	"Llegada: {time}, ¡mejor tiempo!",
	"Ziel: {time}, neue Bestzeit!",
	"Chegada: {time}, melhor tempo!",
	"Arrivo: {time}, miglior tempo!"
)
k(
	"ui.glisse.crash.hint",
	"Chute ! Saut pour te relever",
	"Wipeout! Jump to get up",
	"¡Caída! Salta para levantarte",
	"Sturz! Springen zum Aufstehen",
	"Queda! Salta para te levantares",
	"Caduta! Salta per rialzarti"
)
k("ui.glisse.switch.hint", "Réception switch", "Switch landing", "Aterrizaje switch", "Switch-Landung", "Aterragem switch", "Atterraggio switch")
k("ui.glisse.zone.hint", "Zone piétonne : à pied", "Walking zone: on foot", "Zona peatonal: a pie", "Fußgängerzone: zu Fuß", "Zona pedonal: a pé", "Zona pedonale: a piedi")
k(
	"ui.glisse.zone_ready.hint",
	"Skis prêts : ils se mettent en quittant la zone piétonne",
	"Skis ready: they go on when you leave the walking zone",
	"Esquís listos: se ponen al salir de la zona peatonal",
	"Ski bereit: Sie werden beim Verlassen der Fußgängerzone angelegt",
	"Esquis prontos: colocam-se ao sair da zona pedonal",
	"Sci pronti: si mettono uscendo dalla zona pedonale"
)
k("ui.glisse.walking.label", "À pied ({key} : chausser)", "On foot ({key}: gear up)", "A pie ({key}: equiparse)", "Zu Fuß ({key}: anschnallen)", "A pé ({key}: equipar)", "A piedi ({key}: calza)")
k(
	"ui.glisse.restart_wait.hint",
	"Patiente {s} s avant de recommencer",
	"Wait {s} s before restarting",
	"Espera {s} s para reiniciar",
	"Warte {s} s bis zum Neustart",
	"Espera {s} s para recomeçar",
	"Attendi {s} s per ricominciare"
)
k(
	"ui.glisse.restart_lift.hint",
	"Impossible sur la remontée",
	"Not possible on a lift",
	"No es posible en el remonte",
	"Nicht im Lift möglich",
	"Impossível no teleférico",
	"Impossibile sull'impianto"
)
k(
	"ui.glisse.restart_competition.hint",
	"Impossible pendant une compétition",
	"Not possible during a competition",
	"No es posible durante una competición",
	"Nicht während eines Wettkampfs möglich",
	"Impossível durante uma competição",
	"Impossibile durante una gara"
)
k(
	"ui.glisse.restart_zone.hint",
	"Impossible dans cette zone",
	"Not possible in this area",
	"No es posible en esta zona",
	"In diesem Bereich nicht möglich",
	"Impossível nesta zona",
	"Impossibile in questa zona"
)
k(
	"ui.glisse.restart_offtrack.hint",
	"Rejoins une piste pour recommencer",
	"Reach a slope to restart",
	"Vuelve a una pista para reiniciar",
	"Geh auf eine Piste für den Neustart",
	"Volta a uma pista para recomeçar",
	"Raggiungi una pista per ricominciare"
)
k("ui.glisse.restart_walk.hint", "Chausse d'abord tes skis", "Gear up first", "Equípate primero", "Schnall zuerst an", "Equipa-te primeiro", "Prima calza l'attrezzatura")
k(
	"ui.glisse.restart_denied.hint",
	"Retour au départ impossible pour l'instant",
	"Can't return to the start right now",
	"No puedes volver a la salida ahora",
	"Rückkehr zum Start gerade nicht möglich",
	"Não podes voltar à partida agora",
	"Impossibile tornare alla partenza ora"
)
k(
	"ui.glisse.freestyle.hint",
	"Freestyle : {score} pts ({tricks} figures)",
	"Freestyle: {score} pts ({tricks} tricks)",
	"Freestyle: {score} pts ({tricks} trucos)",
	"Freestyle: {score} Pkt. ({tricks} Tricks)",
	"Freestyle: {score} pts ({tricks} manobras)",
	"Freestyle: {score} pt ({tricks} trick)"
)
k(
	"ui.glisse.freestyle_rewarded.hint",
	"Freestyle : {score} pts ({tricks} figures), récompense versée",
	"Freestyle: {score} pts ({tricks} tricks), reward paid",
	"Freestyle: {score} pts ({tricks} trucos), recompensa pagada",
	"Freestyle: {score} Pkt. ({tricks} Tricks), Belohnung erhalten",
	"Freestyle: {score} pts ({tricks} manobras), recompensa paga",
	"Freestyle: {score} pt ({tricks} trick), ricompensa versata"
)
k(
	"ui.glisse.help_kb.hint",
	"Q/D virer · Z vitesse · S frein · Espace saut · Maj figure · F grab",
	"A/D turn · W speed · S brake · Space jump · Shift trick · F grab",
	"A/D girar · W velocidad · S frenar · Espacio salto · Mayús truco",
	"A/D lenken · W Tempo · S bremsen · Leertaste Sprung · Umsch Trick",
	"A/D virar · W velocidade · S travar · Espaço salto · Shift manobra",
	"A/D curva · W velocità · S freno · Spazio salto · Maiusc trick"
)
k(
	"ui.glisse.help_kb2.hint",
	"R recommencer · G à pied · 1/2 ski ou snowboard",
	"R restart · G walk · 1/2 ski or snowboard",
	"R reiniciar · G a pie · 1/2 esquí o snowboard",
	"R Neustart · G zu Fuß · 1/2 Ski oder Snowboard",
	"R recomeçar · G a pé · 1/2 esqui ou snowboard",
	"R ricomincia · G a piedi · 1/2 sci o snowboard"
)
k(
	"ui.glisse.help_pad.hint",
	"LS virer · RT vitesse · LT frein · A saut · R1 figure · B grab",
	"LS turn · RT speed · LT brake · A jump · R1 trick · B grab",
	"LS girar · RT velocidad · LT frenar · A salto · R1 truco · B grab",
	"LS lenken · RT Tempo · LT bremsen · A Sprung · R1 Trick · B Grab",
	"LS virar · RT velocidade · LT travar · A salto · R1 manobra · B grab",
	"LS curva · RT velocità · LT freno · A salto · R1 trick · B grab"
)
k(
	"ui.glisse.help_pad2.hint",
	"X recommencer · Y discipline · L3 à pied",
	"X restart · Y discipline · L3 walk",
	"X reiniciar · Y disciplina · L3 a pie",
	"X Neustart · Y Disziplin · L3 zu Fuß",
	"X recomeçar · Y disciplina · L3 a pé",
	"X ricomincia · Y disciplina · L3 a piedi"
)
k("ui.glisse.snow_damee.tag", "Damée", "Groomed", "Pisada", "Präpariert", "Batida", "Battuta")
k("ui.glisse.snow_poudreuse.tag", "Poudreuse", "Powder", "Polvo", "Pulver", "Pó", "Polvere")
k("ui.glisse.snow_glacee.tag", "Glacée", "Icy", "Helada", "Vereist", "Gelada", "Ghiacciata")
k("ui.glisse.snow_profonde.tag", "Profonde", "Deep", "Profunda", "Tief", "Funda", "Profonda")
k("ui.glisse.snow_bosselee.tag", "Bosses", "Moguls", "Baches", "Buckel", "Bossas", "Gobbe")
k("ui.glisse.snow_fraiche.tag", "Fraîche", "Fresh", "Fresca", "Neuschnee", "Fresca", "Fresca")
k("ui.glisse.snow_artificielle.tag", "Artificielle", "Man-made", "Artificial", "Kunstschnee", "Artificial", "Artificiale")
k("ui.glisse.mode_crash.tag", "Chute", "Wipeout", "Caída", "Sturz", "Queda", "Caduta")
k("ui.glisse.mode_air.tag", "En l'air", "Airborne", "En el aire", "In der Luft", "No ar", "In aria")
k("ui.glisse.mode_skid.tag", "Dérapage", "Skidding", "Derrape", "Rutschen", "Derrapagem", "Derapata")
k("ui.glisse.mode_carve.tag", "Carving", "Carving", "Carving", "Carving", "Carving", "Carving")
k("ui.glisse.mode_plow.tag", "Chasse-neige", "Snowplough", "Cuña", "Pflug", "Limpa-neves", "Spazzaneve")

-- Récap de descente (DescentResult enrichi) ---
k("ui.recap.title.title", "Descente terminée", "Run complete", "Descenso terminado", "Abfahrt beendet", "Descida concluída", "Discesa completata")
k("ui.recap.distance.label", "Distance", "Distance", "Distancia", "Strecke", "Distância", "Distanza")
k("ui.recap.duration.label", "Durée", "Time", "Duración", "Dauer", "Duração", "Durata")
k("ui.recap.maxspeed.label", "Vitesse max", "Top speed", "Velocidad máx.", "Höchsttempo", "Velocidade máx.", "Velocità max")
k("ui.recap.tricks.label", "Figures", "Tricks", "Trucos", "Tricks", "Manobras", "Figure")
k("ui.recap.bonus_first.label", "Bonus première fois", "First-time bonus", "Bonus primera vez", "Erstmals-Bonus", "Bónus primeira vez", "Bonus prima volta")
k("ui.recap.bonus_record.label", "Bonus record", "Record bonus", "Bonus de récord", "Rekord-Bonus", "Bónus de recorde", "Bonus record")
k("ui.recap.record.tag", "Record !", "Record!", "¡Récord!", "Rekord!", "Recorde!", "Record!")
k(
	"ui.recap.repeat.hint",
	"Piste répétée : gains réduits. Essaie une autre piste !",
	"Repeated slope: reduced gains. Try another slope!",
	"Pista repetida: ganancias reducidas. ¡Prueba otra!",
	"Wiederholte Piste: weniger Gewinn. Probier eine andere!",
	"Pista repetida: ganhos reduzidos. Experimenta outra!",
	"Pista ripetuta: guadagni ridotti. Prova un'altra!"
)
k(
	"ui.recap.repeat_try.hint",
	"Piste répétée : gains réduits. Essaie {name} !",
	"Repeated slope: reduced gains. Try {name}!",
	"Pista repetida: ganancias reducidas. ¡Prueba {name}!",
	"Wiederholte Piste: weniger Gewinn. Probier {name}!",
	"Pista repetida: ganhos reduzidos. Experimenta {name}!",
	"Pista ripetuta: guadagni ridotti. Prova {name}!"
)
k("ui.recap.level.label", "Niveau {n}", "Level {n}", "Nivel {n}", "Level {n}", "Nível {n}", "Livello {n}")
k("ui.recap.levelup.title", "Niveau supérieur !", "Level up!", "¡Subes de nivel!", "Level aufgestiegen!", "Subiste de nível!", "Livello superiore!")
k(
	"ui.recap.license.label",
	"Nouvelle licence : pistes ouvertes",
	"New licence: slopes unlocked",
	"Nueva licencia: pistas abiertas",
	"Neue Lizenz: Pisten freigeschaltet",
	"Nova licença: pistas abertas",
	"Nuova licenza: piste aperte"
)
k("ui.recap.rank.label", "Nouveau rang atteint", "New rank reached", "Nuevo rango alcanzado", "Neuer Rang erreicht", "Novo nível alcançado", "Nuovo grado raggiunto")

-- Boutique : onglet Premium (produits Robux) et aperçu sur le personnage ----------------------------
k("ui.shop.tab_items.btn", "Objets", "Items", "Objetos", "Objekte", "Itens", "Oggetti")
k("ui.shop.tab_premium.btn", "Premium", "Premium", "Premium", "Premium", "Premium", "Premium")
k("ui.shop.tab_outfits.btn", "Tenues", "Outfits", "Conjuntos", "Outfits", "Looks", "Outfit")
k("ui.shop.tab_history.btn", "Historique", "History", "Historial", "Verlauf", "Histórico", "Storico")

-- Boutique : onglet Tenues (emplacements d'équipement) et Historique (achats Robux, lecture seule) ----------------
k(
	"ui.outfits.hint.hint",
	"Enregistre ton équipement actuel dans un emplacement.",
	"Save your current gear in a slot.",
	"Guarda tu equipo actual en un hueco.",
	"Speichere deine aktuelle Ausrüstung in einem Platz.",
	"Guarda o teu equipamento atual numa ranhura.",
	"Salva l'equipaggiamento attuale in uno slot."
)
k("ui.outfits.slot.title", "Tenue {n}", "Outfit {n}", "Conjunto {n}", "Outfit {n}", "Look {n}", "Outfit {n}")
k("ui.outfits.vip.tag", "Bonus VIP", "VIP bonus", "Bonus VIP", "VIP-Bonus", "Bónus VIP", "Bonus VIP")
k("ui.outfits.empty.label", "Emplacement vide", "Empty slot", "Hueco vacío", "Leerer Platz", "Ranhura vazia", "Slot vuoto")
k("ui.outfits.items.label", "{n} objets", "{n} items", "{n} objetos", "{n} Objekte", "{n} itens", "{n} oggetti")
k("ui.outfits.more.tag", "+{n}", "+{n}", "+{n}", "+{n}", "+{n}", "+{n}")
k("ui.outfits.save.btn", "Enregistrer", "Save", "Guardar", "Speichern", "Guardar", "Salva")
k("ui.outfits.saving.btn", "Sauvegarde…", "Saving…", "Guardando…", "Speichert…", "A guardar…", "Salvo…")
k("ui.outfits.apply.btn", "Appliquer", "Apply", "Aplicar", "Anwenden", "Aplicar", "Applica")
k("ui.outfits.applying.btn", "Application…", "Applying…", "Aplicando…", "Wird angewendet…", "A aplicar…", "Applico…")
k(
	"ui.outfits.confirm.label",
	"Écraser cette tenue ?",
	"Overwrite this outfit?",
	"¿Sobrescribir este conjunto?",
	"Diesen Outfit-Platz überschreiben?",
	"Substituir este look?",
	"Sovrascrivere questo outfit?"
)
k("ui.outfits.overwrite.btn", "Écraser", "Overwrite", "Sobrescribir", "Überschreiben", "Substituir", "Sovrascrivi")
k("ui.outfits.saved.body", "Tenue {n} enregistrée.", "Outfit {n} saved.", "Conjunto {n} guardado.", "Outfit {n} gespeichert.", "Look {n} guardado.", "Outfit {n} salvato.")
k("ui.outfits.applied.body", "Tenue {n} appliquée.", "Outfit {n} applied.", "Conjunto {n} aplicado.", "Outfit {n} angewendet.", "Look {n} aplicado.", "Outfit {n} applicato.")
k(
	"ui.outfits.skipped.body",
	"Objets ignorés : {n} (non possédés ou retirés).",
	"Skipped items: {n} (not owned or removed).",
	"Objetos omitidos: {n} (no los tienes o se retiraron).",
	"Übersprungene Objekte: {n} (nicht im Besitz oder entfernt).",
	"Itens ignorados: {n} (não os tens ou foram removidos).",
	"Oggetti ignorati: {n} (non posseduti o rimossi)."
)
k(
	"ui.outfits.error.body",
	"Impossible de charger tes tenues.",
	"Could not load your outfits.",
	"No se pudieron cargar tus conjuntos.",
	"Deine Outfits konnten nicht geladen werden.",
	"Não foi possível carregar os teus looks.",
	"Impossibile caricare i tuoi outfit."
)
-- Couleurs personnalisées (section Tenues, Config/UI.Colors.Enabled)
k("ui.colors.title.title", "Couleurs", "Colors", "Colores", "Farben", "Cores", "Colori")
k(
	"ui.colors.hint.hint",
	"Une teinte par pièce. « Aucune » garde la couleur d'origine.",
	'One shade per piece. "None" keeps the original color.',
	"Un tono por prenda. «Ninguno» deja el color original.",
	"Ein Farbton pro Teil. „Keine“ behält die Originalfarbe.",
	"Um tom por peça. «Nenhuma» mantém a cor original.",
	"Una tinta per capo. «Nessuno» tiene il colore originale."
)
k("ui.colors.slot_jacket.label", "Veste", "Jacket", "Chaqueta", "Jacke", "Casaco", "Giacca")
k("ui.colors.slot_helmet.label", "Casque", "Helmet", "Casco", "Helm", "Capacete", "Casco")
k("ui.colors.slot_pants.label", "Pantalon", "Pants", "Pantalón", "Hose", "Calças", "Pantaloni")
k("ui.colors.none.btn", "Aucune", "None", "Ninguno", "Keine", "Nenhuma", "Nessuno")
k("ui.colors.default.label", "Couleur d'origine", "Original color", "Color original", "Originalfarbe", "Cor original", "Colore originale")
k(
	"ui.colors.error.body",
	"Impossible de charger tes couleurs.",
	"Could not load your colors.",
	"No se pudieron cargar tus colores.",
	"Deine Farben konnten nicht geladen werden.",
	"Não foi possível carregar as tuas cores.",
	"Impossibile caricare i tuoi colori."
)
k(
	"ui.history.hint.hint",
	"Tes 50 derniers achats Robux, du plus récent au plus ancien.",
	"Your last 50 Robux purchases, newest first.",
	"Tus últimas 50 compras con Robux, de más reciente a más antigua.",
	"Deine letzten 50 Robux-Käufe, neueste zuerst.",
	"As tuas últimas 50 compras com Robux, da mais recente.",
	"I tuoi ultimi 50 acquisti con Robux, dal più recente."
)
k("ui.history.price.tag", "R$ {n}", "R$ {n}", "R$ {n}", "R$ {n}", "R$ {n}", "R$ {n}")
k("ui.history.base_price.label", "Prix de base : R$ {n}", "Base price: R$ {n}", "Precio base: R$ {n}", "Grundpreis: R$ {n}", "Preço base: R$ {n}", "Prezzo base: R$ {n}")
k("ui.history.unknown.label", "Achat Robux", "Robux purchase", "Compra con Robux", "Robux-Kauf", "Compra com Robux", "Acquisto con Robux")
k(
	"ui.history.empty.body",
	"Aucun achat Robux pour le moment.",
	"No Robux purchases yet.",
	"Aún no hay compras con Robux.",
	"Noch keine Robux-Käufe.",
	"Ainda sem compras com Robux.",
	"Ancora nessun acquisto con Robux."
)
k(
	"ui.history.error.body",
	"Impossible de charger ton historique.",
	"Could not load your history.",
	"No se pudo cargar tu historial.",
	"Dein Verlauf konnte nicht geladen werden.",
	"Não foi possível carregar o teu histórico.",
	"Impossibile caricare la cronologia."
)
k(
	"ui.products.fair.hint",
	"Cosmétiques et confort : aucun avantage en course.",
	"Cosmetics and comfort: no racing advantage.",
	"Cosméticos y comodidad: sin ventaja en carrera.",
	"Kosmetik und Komfort: kein Vorteil im Rennen.",
	"Cosméticos e conforto: sem vantagem em corrida.",
	"Cosmetici e comfort: nessun vantaggio in gara."
)
k(
	"ui.products.error.body",
	"Impossible de charger tes achats. Réessaie dans un instant.",
	"Couldn't load your purchases. Try again in a moment.",
	"No se pudieron cargar tus compras. Inténtalo de nuevo en un momento.",
	"Deine Käufe konnten nicht geladen werden. Versuche es gleich noch einmal.",
	"Não foi possível carregar as tuas compras. Tenta novamente daqui a pouco.",
	"Impossibile caricare i tuoi acquisti. Riprova tra un attimo."
)
k(
	"ui.products.empty.body",
	"Aucun produit disponible pour le moment.",
	"No products available right now.",
	"No hay productos disponibles por ahora.",
	"Gerade sind keine Produkte verfügbar.",
	"Nenhum produto disponível de momento.",
	"Nessun prodotto disponibile al momento."
)
k("ui.products.equipped.label", "Objets équipés !", "Items equipped!", "¡Objetos equipados!", "Gegenstände ausgerüstet!", "Itens equipados!", "Oggetti equipaggiati!")
k("ui.products.preview.title", "Aperçu", "Preview", "Vista previa", "Vorschau", "Pré-visualização", "Anteprima")
k("ui.products.preview.tried.label", "Essayé : {names}", "Trying: {names}", "Probando: {names}", "Anprobe: {names}", "A experimentar: {names}", "In prova: {names}")
k("ui.products.preview.worn.label", "Déjà équipé : {n}", "Already equipped: {n}", "Ya equipado: {n}", "Bereits ausgerüstet: {n}", "Já equipado: {n}", "Già equipaggiato: {n}")
k(
	"ui.products.preview.skip.hint",
	"{n} objet(s) d'une autre discipline : non montré(s).",
	"{n} item(s) for the other discipline: not shown.",
	"{n} objeto(s) de otra disciplina: no se muestra(n).",
	"{n} Gegenstand/Gegenstände anderer Disziplin: nicht gezeigt.",
	"{n} item(ns) de outra disciplina: não mostrado(s).",
	"{n} oggetto/i di un'altra disciplina: non mostrato/i."
)
k(
	"ui.products.preview.hint",
	"Aperçu seulement : rien n'est acheté ni équipé.",
	"Preview only: nothing is bought or equipped.",
	"Solo vista previa: no se compra ni se equipa nada.",
	"Nur Vorschau: nichts wird gekauft oder ausgerüstet.",
	"Só pré-visualização: nada é comprado nem equipado.",
	"Solo anteprima: nulla viene acquistato né equipaggiato."
)
k(
	"ui.products.preview.model.hint",
	"Rendu 3D des objets bientôt disponible : voici ta tenue d'essai.",
	"3D item rendering is coming soon: here is your try-on outfit.",
	"El modelo 3D de los objetos llegará pronto: esta es tu prueba.",
	"3D-Darstellung der Gegenstände folgt: hier dein Anprobe-Outfit.",
	"A vista 3D dos itens chega em breve: esta é o teu visual de prova.",
	"La resa 3D degli oggetti arriva presto: ecco il tuo outfit di prova."
)
k(
	"ui.products.preview.nochar.body",
	"Ton personnage n'est pas encore prêt. Réessaie dans un instant.",
	"Your character isn't ready yet. Try again in a moment.",
	"Tu personaje aún no está listo. Inténtalo de nuevo en un momento.",
	"Dein Charakter ist noch nicht bereit. Versuche es gleich noch einmal.",
	"A tua personagem ainda não está pronta. Tenta novamente daqui a pouco.",
	"Il tuo personaggio non è ancora pronto. Riprova tra un attimo."
)
k(
	"ui.settings.weather_frost.label",
	"Givre d'écran en tempête",
	"Storm frost on screen",
	"Escarcha de pantalla en tormenta",
	"Frost am Bildschirmrand im Sturm",
	"Gelo no ecrã em tempestade",
	"Brina sullo schermo in tempesta"
)
k("ui.settings.goal_line.label", "Ligne d'objectif", "Goal line", "Línea de objetivo", "Zielzeile", "Linha de objetivo", "Riga obiettivo")
k(
	"ui.battle.hud.round_wins.label",
	"Manches {mine} – {other}",
	"Rounds {mine} – {other}",
	"Rondas {mine} – {other}",
	"Runden {mine} – {other}",
	"Rondas {mine} – {other}",
	"Round {mine} – {other}"
)
k("ui.battle.hud.recovered.label", "Remis sur le terrain", "Back on the field", "De vuelta al campo", "Zurück im Spielfeld", "De volta ao campo", "Di nuovo in campo")
k("ui.comp.split.label", "Point {n}", "Checkpoint {n}", "Punto {n}", "Kontrollpunkt {n}", "Ponto {n}", "Punto {n}")
k("ui.comp.gate_missed.label", "Porte manquée +{s} s", "Gate missed +{s} s", "Puerta fallada +{s} s", "Tor verpasst +{s} s", "Portão perdido +{s} s", "Porta mancata +{s} s")
k("ui.comp.photo.label", "PHOTO-FINISH", "PHOTO FINISH", "FOTO FINAL", "FOTOFINISH", "FOTO-FINISH", "FOTOFINISH")
k(
	"ui.comp.finish.label",
	"Arrivée · {place}ᵉ · {time}",
	"Finish · #{place} · {time}",
	"Meta · {place}.º · {time}",
	"Ziel · Platz {place} · {time}",
	"Chegada · {place}.º · {time}",
	"Arrivo · {place}º · {time}"
)
k("ui.comp.record_pb.label", "Record personnel !", "Personal best!", "¡Récord personal!", "Persönliche Bestzeit!", "Recorde pessoal!", "Record personale!")
k("ui.comp.podium.label", "Podium", "Podium", "Podio", "Podium", "Pódio", "Podio")
k("ui.comp.fs.round.label", "Manche {n}/{total}", "Round {n}/{total}", "Ronda {n}/{total}", "Runde {n}/{total}", "Ronda {n}/{total}", "Round {n}/{total}")
k("ui.comp.fs.score.label", "Score", "Score", "Puntos", "Punkte", "Pontos", "Punti")
k("ui.comp.fs.total.label", "Total", "Total", "Total", "Gesamt", "Total", "Totale")
k("ui.comp.fs.jury.label", "Note du jury {n}/100", "Judges' score {n}/100", "Nota del jurado {n}/100", "Jurynote {n}/100", "Nota do júri {n}/100", "Voto della giuria {n}/100")
k("ui.comp.fs.rank.label", "Rang {n}/{total}", "Rank {n}/{total}", "Puesto {n}/{total}", "Platz {n}/{total}", "Posição {n}/{total}", "Posizione {n}/{total}")
k("ui.comp.fs.record.label", "Nouveau record du parc !", "New park record!", "¡Nuevo récord del parque!", "Neuer Parkrekord!", "Novo recorde do parque!", "Nuovo record del parco!")
k("ui.comp.fs.tricks.label", "{n} figures", "{n} tricks", "{n} trucos", "{n} Tricks", "{n} manobras", "{n} acrobazie")
k(
	"ui.comp.fs.best.label",
	"Meilleure figure : {spin}° {grab}",
	"Best trick: {spin}° {grab}",
	"Mejor truco: {spin}° {grab}",
	"Bester Trick: {spin}° {grab}",
	"Melhor manobra: {spin}° {grab}",
	"Miglior acrobazia: {spin}° {grab}"
)
k("ui.comp.fs.difficulty.label", "Difficulté", "Difficulty", "Dificultad", "Schwierigkeit", "Dificuldade", "Difficoltà")
k("ui.comp.fs.execution.label", "Exécution", "Execution", "Ejecución", "Ausführung", "Execução", "Esecuzione")
k("ui.comp.fs.amplitude.label", "Amplitude", "Amplitude", "Amplitud", "Amplitude", "Amplitude", "Ampiezza")
k("ui.comp.fs.chaining.label", "Enchaînement", "Flow", "Encadenado", "Verkettung", "Encadeamento", "Concatenazione")
k("ui.comp.fs.medal.gold.label", "Or", "Gold", "Oro", "Gold", "Ouro", "Oro")
k("ui.comp.fs.medal.silver.label", "Argent", "Silver", "Plata", "Silber", "Prata", "Argento")
k("ui.comp.fs.medal.bronze.label", "Bronze", "Bronze", "Bronce", "Bronze", "Bronze", "Bronzo")
k("ui.comp.fs.next.label", "Manche suivante dans {s} s", "Next round in {s} s", "Próxima ronda en {s} s", "Nächste Runde in {s} s", "Próxima ronda em {s} s", "Prossimo round tra {s} s")
k("ui.comp.fs.close.label", "Fermer", "Close", "Cerrar", "Schließen", "Fechar", "Chiudi")
k("ui.comp.finish_line.label", "ARRIVÉE", "FINISH", "META", "ZIEL", "CHEGADA", "ARRIVO")
k("ui.comp.board.label", "Records de la piste", "Track records", "Récords de la pista", "Streckenrekorde", "Recordes da pista", "Record della pista")

k("ui.glisse.combo.label", "Combo ×{mult} · {score}", "Combo ×{mult} · {score}", "Combo ×{mult} · {score}", "Kombo ×{mult} · {score}", "Combo ×{mult} · {score}", "Combo ×{mult} · {score}")
k("ui.glisse.combo_banked.hint", "Combo validé : +{score}", "Combo landed: +{score}", "Combo validado: +{score}", "Kombo gestanden: +{score}", "Combo validado: +{score}", "Combo valida: +{score}")
k(
	"ui.glisse.combo_lost.hint",
	"Chute : combo perdu ({score})",
	"Wipeout: combo lost ({score})",
	"Caída: combo perdido ({score})",
	"Sturz: Kombo verloren ({score})",
	"Queda: combo perdido ({score})",
	"Caduta: combo perso ({score})"
)

-- Série de connexion, mission terminée, carnet de découvertes (données d'affichage de l'Économie) ----------------
k("ui.missions.streak.title", "Série de connexion", "Login streak", "Racha de conexión", "Login-Serie", "Série de acessos", "Serie di accessi")
k("ui.missions.streak_count.label", "Jours de suite : {n}", "Day streak: {n}", "Días seguidos: {n}", "Tage in Folge: {n}", "Dias seguidos: {n}", "Giorni di fila: {n}")
k("ui.missions.streak_today.label", "Aujourd'hui : +{n} pièces", "Today: +{n} coins", "Hoy: +{n} monedas", "Heute: +{n} Münzen", "Hoje: +{n} moedas", "Oggi: +{n} monete")
k(
	"ui.missions.streak_reset.label",
	"Prochaine récompense dans {time}",
	"Next reward in {time}",
	"Próxima recompensa en {time}",
	"Nächste Belohnung in {time}",
	"Próxima recompensa em {time}",
	"Prossimo premio tra {time}"
)
k(
	"ui.missions.streak_claimed.body",
	"Série récupérée : +{n} pièces !",
	"Streak reward claimed: +{n} coins!",
	"Racha reclamada: +{n} monedas.",
	"Serie abgeholt: +{n} Münzen!",
	"Série resgatada: +{n} moedas!",
	"Serie riscossa: +{n} monete!"
)
k(
	"ui.missions.streak_already.body",
	"Récompense du jour déjà récupérée.",
	"Today's reward is already claimed.",
	"La recompensa de hoy ya se reclamó.",
	"Heutige Belohnung bereits abgeholt.",
	"A recompensa de hoje já foi resgatada.",
	"Il premio di oggi è già stato riscosso."
)
k(
	"ui.missions.streak_error.body",
	"Impossible de charger la série. Réessaie plus tard.",
	"Could not load the streak. Try again later.",
	"No se pudo cargar la racha. Inténtalo más tarde.",
	"Serie konnte nicht geladen werden. Versuche es später erneut.",
	"Não foi possível carregar a série. Tenta mais tarde.",
	"Impossibile caricare la serie. Riprova più tardi."
)
k(
	"ui.missions.ready.label",
	"Mission terminée : {title}",
	"Mission complete: {title}",
	"Misión completada: {title}",
	"Mission geschafft: {title}",
	"Missão concluída: {title}",
	"Missione completata: {title}"
)

k("ui.map.gostart.btn", "Aller au départ", "Go to start", "Ir a la salida", "Zum Start", "Ir para a partida", "Vai alla partenza")
k("ui.map.gostart.wait.btn", "Patienter…", "Please wait…", "Espera…", "Bitte warten…", "Aguarde…", "Attendi…")
k("ui.map.gostart.ok.body", "En route vers le départ", "Heading to the start", "De camino a la salida", "Auf dem Weg zum Start", "A caminho da partida", "In viaggio verso la partenza")
k(
	"ui.map.gostart.licence.body",
	"Licence ou niveau insuffisant pour cette piste",
	"Licence or level too low for this run",
	"Licencia o nivel insuficiente para esta pista",
	"Lizenz oder Level für diese Piste zu niedrig",
	"Licença ou nível insuficiente para esta pista",
	"Licenza o livello insufficiente per questa pista"
)
k(
	"ui.map.gostart.busy.body",
	"Impossible pendant une course, une remontée, une bataille ou une chute",
	"Not possible during a race, lift ride, battle or fall",
	"No es posible durante una carrera, un remonte, una batalla o una caída",
	"Nicht möglich während Rennen, Liftfahrt, Kampf oder Sturz",
	"Impossível durante corrida, subida, batalha ou queda",
	"Non possibile durante gara, risalita, battaglia o caduta"
)
k(
	"ui.map.gostart.area.body",
	"Monte d'abord jusqu'au départ : rejoins l'arrivée de la remontée",
	"Ride up first: go to the lift's top station",
	"Sube primero: ve a la llegada del remonte",
	"Fahre zuerst hoch: geh zur Bergstation",
	"Suba primeiro: vá à chegada do teleférico",
	"Sali prima: vai all'arrivo della risalita"
)
k(
	"ui.map.gostart.cooldown.body",
	"Un instant avant la prochaine demande",
	"One moment before the next request",
	"Un momento antes de la siguiente solicitud",
	"Einen Moment bis zur nächsten Anfrage",
	"Um instante antes do próximo pedido",
	"Un momento prima della prossima richiesta"
)
k(
	"ui.map.gostart.closed.body",
	"Cette piste n'est pas ouverte",
	"This run is not open",
	"Esta pista no está abierta",
	"Diese Piste ist nicht geöffnet",
	"Esta pista não está aberta",
	"Questa pista non è aperta"
)
k("ui.map.tab_map.btn", "Carte", "Map", "Mapa", "Karte", "Mapa", "Mappa")
k("ui.map.tab_book.btn", "Carnet", "Journal", "Diario", "Notizbuch", "Diário", "Taccuino")
k("ui.map.book.title", "Carnet de découvertes", "Discovery journal", "Diario de descubrimientos", "Entdeckungsbuch", "Diário de descobertas", "Taccuino delle scoperte")
k("ui.map.book_found.label", "Lieu découvert", "Place discovered", "Lugar descubierto", "Ort entdeckt", "Lugar descoberto", "Luogo scoperto")
k("ui.map.book_unknown.label", "???", "???", "???", "???", "???", "???")
k(
	"ui.map.book_empty.body",
	"Aucune découverte à afficher pour le moment.",
	"No discoveries to show yet.",
	"Aún no hay descubrimientos que mostrar.",
	"Noch keine Entdeckungen vorhanden.",
	"Ainda não há descobertas para mostrar.",
	"Ancora nessuna scoperta da mostrare."
)
k(
	"ui.map.book_error.body",
	"Impossible de charger le carnet. Réessaie plus tard.",
	"Could not load the journal. Try again later.",
	"No se pudo cargar el diario. Inténtalo más tarde.",
	"Notizbuch konnte nicht geladen werden. Versuche es später erneut.",
	"Não foi possível carregar o diário. Tenta mais tarde.",
	"Impossibile caricare il taccuino. Riprova più tardi."
)
k("ui.map.sector_debutant.label", "Débutants", "Beginners", "Principiantes", "Anfänger", "Principiantes", "Principianti")
k("ui.map.sector_village.label", "Village", "Village", "Pueblo", "Dorf", "Aldeia", "Villaggio")
k("ui.map.sector_melezes.label", "Les Mélèzes", "The Larches", "Los Alerces", "Die Lärchen", "Os Lariços", "I Larici")
k("ui.map.sector_park.label", "Snowpark", "Snowpark", "Snowpark", "Snowpark", "Snowpark", "Snowpark")
k("ui.map.sector_aiguille.label", "L'Aiguille", "The Needle", "La Aguja", "Die Nadel", "A Agulha", "L'Ago")
k("ui.map.sector_face_est.label", "Face Est", "East Face", "Cara Este", "Ostwand", "Face Este", "Parete Est")
k("ui.map.sector_other.label", "Autres zones", "Other areas", "Otras zonas", "Weitere Gebiete", "Outras zonas", "Altre zone")

k("ui.glisse.grind.label", "Grind +{score}", "Grind +{score}", "Grind +{score}", "Grind +{score}", "Grind +{score}", "Grind +{score}")

-- Season Pass : fin de saison ---
k("ui.products.season_until.label", "Jusqu'au {date}", "Until {date}", "Hasta el {date}", "Bis {date}", "Até {date}", "Fino al {date}")
k(
	"ui.products.season_closed.label",
	"Vente terminée pour cette saison",
	"Sale ended for this season",
	"Venta cerrada esta temporada",
	"Verkauf dieser Saison beendet",
	"Venda terminada nesta temporada",
	"Vendita chiusa per questa stagione"
)

-- Succès, saisons passées, événements en direct (Interface : Screens/ProfileScreen, SeasonScreen, EventsScreen) ------------
k("ui.profile.tab_info.btn", "Profil", "Profile", "Perfil", "Profil", "Perfil", "Profilo")
k("ui.profile.tab_ach.btn", "Succès", "Achievements", "Logros", "Erfolge", "Conquistas", "Obiettivi")
k(
	"ui.ach.count.label",
	"{n}/{total} succès terminés",
	"{n}/{total} achievements done",
	"{n}/{total} logros completados",
	"{n}/{total} Erfolge erreicht",
	"{n}/{total} conquistas feitas",
	"{n}/{total} obiettivi completati"
)
k("ui.ach.done.tag", "Terminé", "Done", "Hecho", "Erledigt", "Concluído", "Fatto")
k("ui.ach.progress.tag", "En cours", "In progress", "En curso", "Läuft", "Em curso", "In corso")
k("ui.ach.reward.label", "Récompense : {name}", "Reward: {name}", "Recompensa: {name}", "Belohnung: {name}", "Recompensa: {name}", "Premio: {name}")
k("ui.ach.unlocked.label", "Succès : {title}", "Achievement: {title}", "Logro: {title}", "Erfolg: {title}", "Conquista: {title}", "Obiettivo: {title}")
k(
	"ui.ach.empty.body",
	"Aucun succès disponible pour le moment.",
	"No achievements available right now.",
	"No hay logros disponibles por ahora.",
	"Im Moment sind keine Erfolge verfügbar.",
	"Não há conquistas disponíveis por agora.",
	"Nessun obiettivo disponibile al momento."
)
k(
	"ui.ach.error.body",
	"Impossible de charger les succès. Réessaie dans un instant.",
	"Could not load achievements. Try again in a moment.",
	"No se pudieron cargar los logros. Inténtalo de nuevo en un momento.",
	"Erfolge konnten nicht geladen werden. Versuche es gleich noch einmal.",
	"Não foi possível carregar as conquistas. Tenta de novo daqui a pouco.",
	"Impossibile caricare gli obiettivi. Riprova tra un momento."
)
k(
	"ui.season.past.label",
	"Récompenses des saisons passées",
	"Rewards from past seasons",
	"Recompensas de temporadas pasadas",
	"Belohnungen früherer Saisons",
	"Recompensas de temporadas passadas",
	"Premi delle stagioni passate"
)
k(
	"ui.season.past_row.label",
	"Saison {season}, palier {tier}",
	"Season {season}, tier {tier}",
	"Temporada {season}, nivel {tier}",
	"Saison {season}, Stufe {tier}",
	"Temporada {season}, nível {tier}",
	"Stagione {season}, livello {tier}"
)
k("ui.live.section.label", "En direct", "Live now", "En directo", "Live", "Ao vivo", "In diretta")
k("ui.live.mult.label", "×{n} XP", "×{n} XP", "×{n} XP", "×{n} XP", "×{n} XP", "×{n} XP")
k("ui.live.active.tag", "Actif", "Active", "Activo", "Aktiv", "Ativo", "Attivo")
k("ui.live.progress.tag", "En cours", "In progress", "En curso", "Läuft", "Em curso", "In corso")
k("ui.live.done.tag", "Terminé", "Done", "Hecho", "Erledigt", "Concluído", "Fatto")
k("ui.live.ends.label", "Fin dans {time}", "Ends in {time}", "Termina en {time}", "Endet in {time}", "Termina em {time}", "Termina tra {time}")
k("ui.live.starts.label", "Début : {date}", "Starts: {date}", "Empieza: {date}", "Beginn: {date}", "Início: {date}", "Inizio: {date}")
k(
	"ui.live.reward.label",
	"Gain : {coins} pièces, {xp} XP",
	"Reward: {coins} coins, {xp} XP",
	"Premio: {coins} monedas, {xp} XP",
	"Preis: {coins} Münzen, {xp} XP",
	"Prémio: {coins} moedas, {xp} XP",
	"Premio: {coins} monete, {xp} XP"
)
k(
	"ui.live.granted.label",
	"Reçu : {coins} pièces, {xp} XP",
	"Received: {coins} coins, {xp} XP",
	"Recibido: {coins} monedas, {xp} XP",
	"Erhalten: {coins} Münzen, {xp} XP",
	"Recebido: {coins} moedas, {xp} XP",
	"Ricevuto: {coins} monete, {xp} XP"
)
k("ui.live.claim.btn", "Réclamer", "Claim", "Reclamar", "Abholen", "Resgatar", "Riscuoti")
k("ui.live.track.label", "Piste : {name}", "Track: {name}", "Pista: {name}", "Piste: {name}", "Pista: {name}", "Pista: {name}")
k("ui.live.best.label", "Ton meilleur temps : {time}", "Your best time: {time}", "Tu mejor tiempo: {time}", "Deine Bestzeit: {time}", "O teu melhor tempo: {time}", "Il tuo miglior tempo: {time}")
k("ui.live.nobest.label", "Aucun temps pour l'instant", "No time yet", "Aún sin tiempo", "Noch keine Zeit", "Ainda sem tempo", "Ancora nessun tempo")
k("ui.live.rank.label", "Ton rang : {n}", "Your rank: {n}", "Tu puesto: {n}", "Dein Rang: {n}", "A tua posição: {n}", "La tua posizione: {n}")
k("ui.live.board.label", "Classement", "Leaderboard", "Clasificación", "Rangliste", "Classificação", "Classifica")
k("ui.live.board_empty.label", "Classement vide pour l'instant", "Leaderboard is empty", "Clasificación vacía", "Rangliste ist leer", "Classificação vazia", "Classifica vuota")
k("ui.live.you.tag", "(Toi)", "(You)", "(Tú)", "(Du)", "(Tu)", "(Tu)")
k(
	"ui.live.empty.body",
	"Aucun événement en direct pour le moment.",
	"No live event right now.",
	"No hay eventos en directo por ahora.",
	"Im Moment gibt es kein Live-Event.",
	"Não há eventos ao vivo por agora.",
	"Nessun evento in diretta al momento."
)
k(
	"ui.live.error.body",
	"Impossible de charger les événements en direct.",
	"Could not load live events.",
	"No se pudieron cargar los eventos en directo.",
	"Live-Events konnten nicht geladen werden.",
	"Não foi possível carregar os eventos ao vivo.",
	"Impossibile caricare gli eventi in diretta."
)
k(
	"ui.live.daily_ready.label",
	"Défi du jour terminé !",
	"Daily challenge done!",
	"¡Desafío del día completado!",
	"Tagesherausforderung geschafft!",
	"Desafio do dia concluído!",
	"Sfida del giorno completata!"
)
k("ui.live.weekly_ready.label", "Nouveau meilleur temps !", "New best time!", "¡Nuevo mejor tiempo!", "Neue Bestzeit!", "Novo melhor tempo!", "Nuovo miglior tempo!")
k(
	"ui.live.err.not_done.body",
	"Le défi n'est pas encore terminé.",
	"The challenge is not finished yet.",
	"El desafío aún no está terminado.",
	"Die Herausforderung ist noch nicht abgeschlossen.",
	"O desafio ainda não está concluído.",
	"La sfida non è ancora completata."
)
k(
	"ui.live.err.claimed.body",
	"Récompense déjà réclamée.",
	"Reward already claimed.",
	"Recompensa ya reclamada.",
	"Belohnung bereits abgeholt.",
	"Recompensa já resgatada.",
	"Premio già riscosso."
)
k(
	"ui.live.err.grant_failed.body",
	"La remise a échoué. Réessaie dans un instant.",
	"Delivery failed. Try again in a moment.",
	"La entrega falló. Inténtalo de nuevo en un momento.",
	"Die Übergabe ist fehlgeschlagen. Versuche es gleich noch einmal.",
	"A entrega falhou. Tenta de novo daqui a pouco.",
	"Consegna non riuscita. Riprova tra un momento."
)
k(
	"ui.live.err.unavailable.body",
	"Cet événement n'est pas disponible.",
	"This event is not available.",
	"Este evento no está disponible.",
	"Dieses Event ist nicht verfügbar.",
	"Este evento não está disponível.",
	"Questo evento non è disponibile."
)
k(
	"ui.live.err.not_loaded.body",
	"Ton profil se charge encore. Réessaie dans un instant.",
	"Your profile is still loading. Try again in a moment.",
	"Tu perfil aún se está cargando. Inténtalo de nuevo en un momento.",
	"Dein Profil lädt noch. Versuche es gleich noch einmal.",
	"O teu perfil ainda está a carregar. Tenta de novo daqui a pouco.",
	"Il tuo profilo si sta ancora caricando. Riprova tra un momento."
)
-- Récompense de rang de la semaine écoulée (carte « Votre rang de la semaine dernière », Événements) ---
k(
	"ui.live.lastweek.label",
	"Ton rang de la semaine dernière",
	"Your rank last week",
	"Tu puesto de la semana pasada",
	"Dein Rang der letzten Woche",
	"A tua posição da semana passada",
	"Posizione della settimana scorsa"
)
k("ui.live.lastweek_old.label", "Semaine du {date}", "Week of {date}", "Semana del {date}", "Woche vom {date}", "Semana de {date}", "Settimana del {date}")
k(
	"ui.live.lastweek_empty.body",
	"Aucun temps la semaine dernière. Un temps sur la course de la semaine donne droit à une récompense de rang la semaine suivante.",
	"No time last week. A time on the weekly race earns a rank reward the following week.",
	"Sin tiempo la semana pasada. Un tiempo en la carrera semanal da una recompensa de puesto la semana siguiente.",
	"Keine Zeit in der letzten Woche. Eine Zeit im Wochenrennen bringt in der Folgewoche eine Rangbelohnung.",
	"Sem tempo na semana passada. Um tempo na corrida semanal dá uma recompensa de posição na semana seguinte.",
	"Nessun tempo la scorsa settimana. Un tempo nella gara settimanale dà un premio di posizione la settimana dopo."
)
k(
	"ui.live.lastweek_settling.body",
	"Rangs définitifs le {date}.",
	"Final ranks on {date}.",
	"Puestos definitivos el {date}.",
	"Endgültige Ränge am {date}.",
	"Posições finais em {date}.",
	"Posizioni definitive il {date}."
)
k(
	"ui.live.lastweek_unavailable.body",
	"Classement partagé indisponible : pas de récompense de rang sans lui. Réessaie plus tard.",
	"Shared leaderboard unavailable: rank rewards need it. Try again later.",
	"Clasificación compartida no disponible: sin ella no hay recompensa de puesto. Inténtalo más tarde.",
	"Gemeinsame Rangliste nicht verfügbar: ohne sie gibt es keine Rangbelohnung. Versuche es später erneut.",
	"Classificação partilhada indisponível: sem ela não há recompensa de posição. Tenta mais tarde.",
	"Classifica condivisa non disponibile: senza non c'è premio di posizione. Riprova più tardi."
)
k(
	"ui.live.lastweek_outside.hint",
	"Hors du top {n} : récompense de participation",
	"Outside the top {n}: participation reward",
	"Fuera del top {n}: recompensa de participación",
	"Außerhalb der Top {n}: Teilnahmebelohnung",
	"Fora do top {n}: recompensa de participação",
	"Fuori dalla top {n}: premio di partecipazione"
)
k(
	"ui.live.lastweek_reward.label",
	"Récompense : {coins} pièces",
	"Reward: {coins} coins",
	"Premio: {coins} monedas",
	"Belohnung: {coins} Münzen",
	"Prémio: {coins} moedas",
	"Premio: {coins} monete"
)
k("ui.live.lastweek_items.label", "Cosmétiques : {items}", "Cosmetics: {items}", "Cosméticos: {items}", "Kosmetik: {items}", "Cosméticos: {items}", "Cosmetici: {items}")
k(
	"ui.live.lastweek_more.label",
	"Autres semaines à réclamer : {n}",
	"More weeks to claim: {n}",
	"Más semanas por reclamar: {n}",
	"Weitere Wochen zum Abholen: {n}",
	"Mais semanas por resgatar: {n}",
	"Altre settimane da riscuotere: {n}"
)
k(
	"ui.live.lastweek_granted.hint",
	"Reçu : {coins} pièces",
	"Received: {coins} coins",
	"Recibido: {coins} monedas",
	"Erhalten: {coins} Münzen",
	"Recebido: {coins} moedas",
	"Ricevuto: {coins} monete"
)
k(
	"ui.live.lastweek_granted_items.hint",
	"Reçu : {coins} pièces et {items}",
	"Received: {coins} coins and {items}",
	"Recibido: {coins} monedas y {items}",
	"Erhalten: {coins} Münzen und {items}",
	"Recebido: {coins} moedas e {items}",
	"Ricevuto: {coins} monete e {items}"
)
k(
	"ui.live.err.no_rank.body",
	"Aucune récompense de rang à réclamer.",
	"No rank reward to claim.",
	"No hay recompensa de puesto por reclamar.",
	"Keine Rangbelohnung zum Abholen.",
	"Nenhuma recompensa de posição para resgatar.",
	"Nessun premio di posizione da riscuotere."
)
k(
	"ui.live.err.settling.body",
	"Les rangs de cette semaine ne sont pas encore définitifs.",
	"This week's ranks are not final yet.",
	"Los puestos de esta semana aún no son definitivos.",
	"Die Ränge dieser Woche sind noch nicht endgültig.",
	"As posições desta semana ainda não são finais.",
	"Le posizioni di questa settimana non sono ancora definitive."
)
k(
	"ui.live.err.rank_unavailable.body",
	"Classement partagé indisponible pour le moment. Réessaie plus tard.",
	"Shared leaderboard unavailable right now. Try again later.",
	"Clasificación compartida no disponible ahora. Inténtalo más tarde.",
	"Gemeinsame Rangliste gerade nicht verfügbar. Versuche es später erneut.",
	"Classificação partilhada indisponível agora. Tenta mais tarde.",
	"Classifica condivisa non disponibile ora. Riprova più tardi."
)
k(
	"ui.live.err.busy.body",
	"Réclamation déjà en cours.",
	"Claim already in progress.",
	"Reclamación ya en curso.",
	"Abholung läuft bereits.",
	"Resgate já em curso.",
	"Riscossione già in corso."
)
k("ui.ach.unknown.label", "Succès", "Achievement", "Logro", "Erfolg", "Conquista", "Traguardo")

-- Emotes (barre d'emotes, UIController/EmoteView) ---
k("ui.emote.empty.tag", "Vide", "Empty", "Vacío", "Leer", "Vazio", "Vuoto")
k("ui.emote.locked.tag", "Bloqué", "Locked", "Bloqueado", "Gesperrt", "Bloqueado", "Bloccato")
k(
	"ui.emote.empty.hint",
	"Équipe un emote dans le menu Équipement.",
	"Equip an emote in the Equipment menu.",
	"Equipa un emote en el menú Equipo.",
	"Rüste im Ausrüstungsmenü ein Emote aus.",
	"Equipa um emote no menu Equipamento.",
	"Equipaggia un'emote nel menu Equipaggiamento."
)
k(
	"ui.emote.locked_event.hint",
	"Pas d'emote pendant une épreuve.",
	"No emotes during a contest.",
	"Sin emotes durante una prueba.",
	"Keine Emotes während eines Wettkampfs.",
	"Sem emotes durante uma prova.",
	"Niente emote durante una gara."
)
k(
	"ui.emote.locked_move.hint",
	"Reste immobile, au sol, pour faire un emote.",
	"Stand still on the ground to emote.",
	"Quédate quieto en el suelo para hacer un emote.",
	"Steh still am Boden, um ein Emote zu machen.",
	"Fica parado no chão para fazer um emote.",
	"Resta fermo a terra per fare un'emote."
)
k(
	"ui.emote.cooldown.hint",
	"Patiente un instant avant le prochain emote.",
	"Wait a moment before the next emote.",
	"Espera un momento antes del siguiente emote.",
	"Warte kurz vor dem nächsten Emote.",
	"Espera um momento antes do próximo emote.",
	"Attendi un attimo prima della prossima emote."
)

return Strings
