-- VariantSeen : variantes « vues » par le joueur (D2, enclos cliquables ; logique PURE, Lune). Une variante POSSEDEE mais
-- pas encore vue porte l'etiquette rouge « NOUVEAU » dans son enclos du bateau, sur l'ecran « Habitat des X » et dans
-- l'album, jusqu'a ce que le joueur ouvre cet enclos (clic / toucher / A), son ecran d'habitat ou sa fiche d'album.
-- ETAT DE SESSION (memoire du client), sans sauvegarde : le profil n'a pas de place pour une liste de variantes vues
-- (Tutorial.Flags = 8 drapeaux booleens d'une liste blanche serveur, 32 caracteres ; pas de nouveau champ ni DataStore).
-- Reference de depart : TOUTES les variantes possedees a la premiere vue Progress de la session sont vues (jamais de faux
-- « NOUVEAU » au chargement) ; ensuite, chaque variante capturee pendant la session est nouvelle jusqu'a son ouverture.
-- Aucune variante non possedee n'est jamais citee (regle : rien de rare revele pour une espece non debloquee).
local Variants
if script and script.Parent then
	Variants = require(script.Parent:WaitForChild("Variants"))
else
	Variants = require("./Variants")
end

local VariantSeen = {}

function VariantSeen.new()
	return { Ready = false, Seen = {} }
end

local function setOf(list)
	local out = {}
	for _, id in ipairs(type(list) == "table" and list or {}) do
		if type(id) == "string" then
			out[id] = true
		end
	end
	return out
end
VariantSeen.setOf = setOf

-- Vue Progress recue : la premiere fixe la reference (tout ce qui est possede est vu). Retourne vrai si c'etait la premiere.
function VariantSeen.observe(state, owned): boolean
	if type(state) ~= "table" or state.Ready then
		return false
	end
	state.Ready = true
	for id in pairs(setOf(owned)) do
		state.Seen[id] = true
	end
	return true
end

-- Variante nouvelle (possedee, pas encore vue) ? Faux tant que la reference n'est pas posee.
function VariantSeen.isNew(state, ownedSet, id): boolean
	return type(state) == "table"
		and state.Ready == true
		and type(id) == "string"
		and type(ownedSet) == "table"
		and ownedSet[id] == true
		and state.Seen[id] ~= true
end

-- Variantes nouvelles d'une espece (ordre de l'enclos, Variants.herdOrder).
function VariantSeen.unseen(state, owned, species): { string }
	local out = {}
	if type(state) ~= "table" or not state.Ready or type(species) ~= "string" then
		return out
	end
	local have = setOf(owned)
	for _, id in ipairs(Variants.herdOrder(owned, species)) do
		if VariantSeen.isNew(state, have, id) then
			table.insert(out, id)
		end
	end
	return out
end

-- L'espece a-t-elle au moins une variante nouvelle ?
function VariantSeen.hasNew(state, owned, species): boolean
	return #VariantSeen.unseen(state, owned, species) > 0
end

-- Ouverture d'un enclos / d'un habitat / d'une fiche : les variantes nouvelles de l'espece deviennent vues. Retourne la
-- liste qui ETAIT nouvelle (l'ecran ouvert l'affiche encore une fois, puis plus jamais).
function VariantSeen.consume(state, owned, species): { string }
	local fresh = VariantSeen.unseen(state, owned, species)
	for _, id in ipairs(fresh) do
		state.Seen[id] = true
	end
	return fresh
end

-- Etat partage du client (un seul par joueur : tous les modules qui le requierent voient la meme table).
VariantSeen.shared = VariantSeen.new()

return VariantSeen
