-- Config/Events : horaires des événements automatiques (SQUELETTE DE TEST, en minutes, heure UTC du serveur).
-- La session Compétitions/Événements remplit le calendrier 30 jours ; ce module reste la seule définition.

local Events = {}

Events.Rotation = {
	{ id = "flash_race", everyMinutes = 30, offsetMinutes = 0, durationMinutes = 5, rewardKey = "race" },
	{ id = "snowball_frenzy", everyMinutes = 45, offsetMinutes = 15, durationMinutes = 6, rewardKey = "battle" },
}

-- Multiplicateur de récompense d'événement (doit rester <= Economy.MaxMultiplier une fois combiné aux passes).
Events.RewardMultiplier = 1.5

Events.CalendarDays = 30

return Events
