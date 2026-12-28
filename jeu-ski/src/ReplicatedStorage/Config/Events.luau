-- Config/Events : horaires des événements automatiques (heure UTC du serveur). Cette définition est la seule.
-- AUCUN événement programmé aujourd'hui : une entrée ne doit être ajoutée que si son effet existe réellement dans le jeu
-- (les anciennes « course éclair » et « frénésie de boules de neige » s'annonçaient sans rien changer). Les événements
-- réels (week-end double XP, défi du jour, course hebdomadaire) sont dans Config/LiveEvents.
-- Entrée : { id, everyMinutes, offsetMinutes, durationMinutes, rewardKey } + nom traduit « event.<id>.name ».

local Events = {}

Events.Rotation = {}

Events.CalendarDays = 30

return Events
