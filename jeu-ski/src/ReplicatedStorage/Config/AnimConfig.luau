--!strict
-- Config/AnimConfig : réglages du moteur d'animation (AnimKit) par qualité graphique (attribut Ski_Quality 1..4).
-- Logique pure : Shared/AnimLod. Mesures : tests/animkit.luau (coût du moteur sous Lune) ; temps réel Studio : NON MESURÉ.
local AnimConfig = {}

-- fullRadius / halfRadius : studs. maxFull : personnages de pleine qualité (HORS joueur local). maxHalf : demi-qualité.
-- halfHz : cadence de la demi-qualité. budgetMs : budget visé par personnage plein ; totalMs : budget par image, tous personnages.
-- Qualité par défaut = 3 (<= 6 pleins) ; qualités 1 et 2 (mobile) <= 3 pleins.
AnimConfig.Quality = {
	[1] = { fullRadius = 35, halfRadius = 90, maxFull = 2, maxHalf = 4, halfHz = 12, hysteresis = 6, budgetMs = 0.3, totalMs = 1.0 },
	[2] = { fullRadius = 45, halfRadius = 110, maxFull = 3, maxHalf = 6, halfHz = 15, hysteresis = 8, budgetMs = 0.3, totalMs = 1.4 },
	[3] = { fullRadius = 60, halfRadius = 150, maxFull = 6, maxHalf = 10, halfHz = 15, hysteresis = 10, budgetMs = 0.3, totalMs = 2.2 },
	[4] = { fullRadius = 70, halfRadius = 160, maxFull = 8, maxHalf = 14, halfHz = 20, hysteresis = 10, budgetMs = 0.3, totalMs = 3.0 },
}
AnimConfig.DefaultQuality = 3
AnimConfig.MobileMaxFull = 3 -- plafond imposé sur appareil tactile, quelle que soit la qualité

-- PNJ articulés (skieurs, piétons) : poupées de 15 pièces, plafond par qualité, repli sur la poupée de 5 pièces au-delà.
AnimConfig.Npc = {
	[1] = { maxRigged = 2, riggedRadius = 40 },
	[2] = { maxRigged = 3, riggedRadius = 55 },
	[3] = { maxRigged = 6, riggedRadius = 80 },
	[4] = { maxRigged = 10, riggedRadius = 100 },
}

AnimConfig.Takeover = {
	-- attribut posé sur le personnage pendant la prise en charge (diagnostic)
	attr = "SkiAnimTakeover",
}

return AnimConfig
