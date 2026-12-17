-- NewBadgeRules : etiquette « NOUVEAU » au-dessus des animaux sauvages d'une espece PAS ENCORE CAPTUREE (retours v98 S9 ;
-- logique PURE, Lune). Le client connait deja les especes capturees (Progress.Discovered) : aucun echange reseau.
-- Jamais de marqueur « ! » ni « ? » (regle R9, supprimes auparavant) : seulement le mot NOUVEAU, en rouge.
-- Budget : une seule etiquette par animal visible, detruite avec lui (ou des que l'espece est capturee), coupee au-dela de
-- MaxDistance (niveau de detail lointain, aussi applique par BillboardGui.MaxDistance).
-- Enclos cliquables (D2a) : « NOUVELLE VARIANTE » (meme rouge, une seule etiquette par animal) au-dessus d'un animal
-- dont l'espece est deja capturee mais dont la VARIANTE ne l'a jamais ete (Progress.Variants, deja recu).
local Variants
if script and script.Parent then
	Variants = require(script.Parent:WaitForChild("Variants"))
else
	Variants = require("./Variants")
end

local NewBadgeRules = {}

NewBadgeRules.TEXT = "NOUVEAU"
NewBadgeRules.VARIANT_TEXT = "NOUVELLE VARIANTE"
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

-- Variantes possedees : { Ids = { [id] = true }, Species = { [espece] = true } } (especes ayant au moins une variante).
function NewBadgeRules.variantSet(list)
	local out = { Ids = {}, Species = {} }
	if type(list) == "table" then
		for _, id in ipairs(list) do
			local v = type(id) == "string" and Variants.ById[id] or nil
			if v then
				out.Ids[id] = true
				out.Species[v.Species] = true
			end
		end
	end
	return out
end

-- Ajoute une variante capturee (en course, sans attendre la vue Progress).
function NewBadgeRules.addVariant(set, id)
	local v = type(set) == "table" and type(id) == "string" and Variants.ById[id] or nil
	if v then
		set.Ids[id] = true
		set.Species[v.Species] = true
	end
end

-- Texte de l'etiquette d'un animal sauvage : « NOUVEAU » (espece jamais capturee), « NOUVELLE VARIANTE » (espece
-- capturee, variante jamais capturee), nil sinon. Une espece capturee sans aucune variante enregistree (ancienne
-- sauvegarde) possede sa base (comme l'enclos du zoo) : jamais de faux « NOUVELLE VARIANTE » sur la base.
function NewBadgeRules.textFor(species, variantId, owned, variants, ready: boolean, info): string?
	if not NewBadgeRules.wanted(species, owned, ready, info) then
		if not ready or type(species) ~= "string" or (info and (info.Mount or info.Runaway or info.Boss)) then
			return nil
		end
		if not (owned and owned[species]) or type(variantId) ~= "string" or type(variants) ~= "table" then
			return nil
		end
		local v = Variants.ById[variantId]
		if not v or v.Species ~= species then
			return nil
		end
		if variants.Ids and variants.Ids[variantId] then
			return nil
		end
		local anyOwned = variants.Species and variants.Species[species]
		if not anyOwned and v.Key == "Base" then
			return nil
		end
		return NewBadgeRules.VARIANT_TEXT
	end
	return NewBadgeRules.TEXT
end

-- Etiquette affichee a cette distance (niveau de detail) ?
function NewBadgeRules.visibleAt(dist: number?): boolean
	return type(dist) == "number" and dist == dist and dist <= NewBadgeRules.MaxDistance
end

return NewBadgeRules
