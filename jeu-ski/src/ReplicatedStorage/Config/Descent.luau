--!strict
-- Config/Descent : paramètres de détection des descentes libres et de l'exploration (service Descent, serveur).
-- Aucun montant ici : les récompenses viennent de Config/Rewards (activités `descent` et `exploration`).
local Descent = {}

Descent.SampleInterval = 0.5 -- secondes entre deux échantillons de position serveur
Descent.StartRadius = 20 -- studs : franchir le départ d'une piste lance la descente
Descent.MaxSeconds = 900 -- au-delà, la descente est abandonnée
Descent.MinSeconds = 20 -- sécurité absolue (Economy.AntiFarm.minRunSeconds s'applique aussi)
Descent.MinTimeFraction = 0.9 -- temps minimal = ce ratio x temps de référence rapide de la piste
Descent.SpeedTolerance = 1.5 -- facteur sur la vitesse maximale de glisse avant de déclarer une téléportation

return Descent
