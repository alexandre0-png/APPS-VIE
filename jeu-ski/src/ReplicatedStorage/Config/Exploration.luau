--!strict
-- Config/Exploration : points d'intérêt à découvrir (récompense d'exploration unique par point, via Progression).
-- Les positions appartiennent à la session Montagne (monde réel) ; Économie fixe seulement `value`.
-- Entrée : { id, nameKey, pos = { X, Y, Z } (studs), radius, value [0,1] (0 = 100 pièces, 1 = 300 pièces), sector? }.
-- Liste vide tant que Montagne n'a pas posé de point : le service tourne sans rien verser.
local Exploration = {}

Exploration.DefaultRadius = 24 -- studs, découverte quand le joueur est à moins de ce rayon
Exploration.List = {} :: { { id: string, nameKey: string, pos: { X: number, Y: number, Z: number }, radius: number?, value: number, sector: string? } }

return Exploration
