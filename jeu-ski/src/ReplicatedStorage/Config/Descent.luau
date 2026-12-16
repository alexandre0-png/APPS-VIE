--!strict
-- Config/Descent : paramètres du service Descent (exploration et prise en main des descentes mesurées par la Glisse).
-- Aucun montant ici : les récompenses viennent de Config/Rewards (activités `descent` et `exploration`).
-- La mesure de la descente (distance, temps, validité) est définie par Config Glisse (`descent`), pas ici.
local Descent = {}

Descent.SampleInterval = 0.5 -- secondes entre deux échantillons de position serveur (exploration)

return Descent
