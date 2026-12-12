-- Config/MapLayout : disposition de la carte plein écran (PAS de minimap). Coordonnées normalisées 0..1 (x vers la droite,
-- y vers le bas) sur l'image/le schéma de la station. Fourni par la session Montagne (cette session ne définit que le format).
--
-- TrackPaths[trackId]  = { {x, y}, ... }  tracé de la piste (>= 2 points), trackId de Config.Tracks.List
-- Lifts[i]             = { id, type, nameKey, from = {x,y}, to = {x,y} }   type ∈ Config.UI.LiftTypes
-- Pois[i]              = { id, type, nameKey, pos = {x,y} }                type ∈ Config.UI.PoiTypes
-- Zones[i]             = { id, nameKey, rect = { x, y, w, h } }            zone à découvrir (brouillard tant qu'inconnue)
-- Les nameKey doivent exister dans Config.Locale (vérifié par tests/ui_locale.luau).

local MapLayout = {}

-- PLACEHOLDER : tracé provisoire de la piste d'essai, à remplacer par le tracé réel de Montagne.
MapLayout.TrackPaths = {
	piste_test = { { 0.30, 0.15 }, { 0.38, 0.35 }, { 0.30, 0.55 }, { 0.42, 0.80 } },
}

MapLayout.Lifts = {}
MapLayout.Pois = {}
MapLayout.Zones = {}

return MapLayout
