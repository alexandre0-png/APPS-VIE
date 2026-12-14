-- NewBadgeRules : etiquette « NOUVEAU » au-dessus des animaux sauvages d'une espece PAS ENCORE CAPTUREE (retours v98 S9 ;
-- logique PURE, Lune). Le client connait deja les especes capturees (Progress.Discovered) : aucun echange reseau.
-- Jamais de marqueur « ! » ni « ? » (regle R9, supprimes auparavant) : seulement le mot NOUVEAU, en rouge.
-- Budget : une seule etiquette par animal visible, detruite avec lui (ou des que l'espece est capturee), coupee au-dela de
-- MaxDistance (niveau de detail lointain, aussi applique par BillboardGui.MaxDistance).
local NewBadgeRules = {}

NewBadgeRules.TEXT = "NOUVEAU"
NewBadgeRules.COLOR = { 230, 36, 36 } -- rouge franc
NewBadgeRules.MaxDistance = 140 -- studs depuis le cavalier
NewBadgeRules.SCAN_EVERY = 0.25 -- s
NewBadgeRules.Above = 1.6 -- studs au-dessus du haut du modele

-- Ensemble des especes capturees a partir de la liste du profil (valeurs non textuelles ignorees).
function NewBadgeRules.ownedSet(list)
	local set = {}
	if type(list) == "table" then
		for _, name in ipairs(list) do
			if type(name) == "string" then
				set[name] = true
			end
		end
	end
	return set
end

-- Etiquette voulue sur cet animal ? ready = la collection a ete recue au moins une fois (sinon : rien, jamais de faux
-- « NOUVEAU » au chargement). info = { Mount = bool, Runaway = bool, Boss = bool } : ni monture du joueur, ni fantome de
-- la monture quittee, ni boss.
function NewBadgeRules.wanted(species, owned, ready: boolean, info): boolean
	if not ready or type(species) ~= "string" or species == "" then
		return false
	end
	if info and (info.Mount or info.Runaway or info.Boss) then
		return false
	end
	return not (owned and owned[species])
end

-- Etiquette affichee a cette distance (niveau de detail) ?
function NewBadgeRules.visibleAt(dist: number?): boolean
	return type(dist) == "number" and dist == dist and dist <= NewBadgeRules.MaxDistance
end

return NewBadgeRules
