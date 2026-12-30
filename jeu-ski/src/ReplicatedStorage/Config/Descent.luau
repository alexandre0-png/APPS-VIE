--!strict
-- Config/Descent : paramètres du service Descent (exploration et prise en main des descentes mesurées par la Glisse).
-- Aucun montant ici : les récompenses viennent de Config/Rewards (activités `descent` et `exploration`).
-- La mesure de la descente (distance, temps, validité) est définie par Config Glisse (`descent`), pas ici.
local Descent = {}

Descent.SampleInterval = 0.5 -- secondes entre deux échantillons de position serveur (exploration)

-- Exploration : validation d'une découverte (position serveur uniquement).
Descent.ConfirmSamples = 2 -- échantillons consécutifs dans le rayon après une entrée plausible
Descent.SpeedTolerance = 1.5 -- facteur sur la vitesse de glisse maximale (GlisseConfig.world.maxSpeed) avant « téléportation »
Descent.RetrySeconds = 30 -- délai avant de retenter le rapport d'un point dont le versement a échoué

-- Records de descente : la référence d'un 1er passage est plafonnée au temps de référence lent de la piste, et une
-- amélioration doit dépasser ce seuil (secondes) pour compter comme record (évite les records en série).
Descent.MinImprovementSeconds = 0.5

-- Notification du joueur (DescentResult) : intervalle minimal entre deux envois du même type, par joueur.
Descent.NotifyMinInterval = 1

-- « Descente trop courte » : silence si la descente n'a pas vraiment été entamée (traverser le haut d'une piste à skis, glisser de
-- quelques mètres près d'un départ). Il faut dépasser LES DEUX seuils pour que l'avis parte. Affichage seulement : la mesure et la
-- récompense ne lisent pas ces valeurs.
Descent.TooShortNotice = { minStuds = 40, minFraction = 0.15 }

return Descent
