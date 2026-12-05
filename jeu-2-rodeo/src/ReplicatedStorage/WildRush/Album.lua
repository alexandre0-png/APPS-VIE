-- Album : photos du joueur (logique pure). Une photo = { Species, Distance, At } dans data.Album.
-- Seules les especes decouvertes peuvent etre photographiees. 50 photos au plus : la plus ancienne part quand l'album est plein.
local Profile
if script and script.Parent then
	Profile = require(script.Parent:WaitForChild("Profile"))
else
	Profile = require("./Profile")
end

local Album = {}

local function valid(data, species)
	return type(species) == "string" and table.find(data.Discovered or {}, species) ~= nil
end

local function entry(species, distance, at)
	return {
		Species = species,
		Distance = math.clamp(math.floor(tonumber(distance) or 0), 0, Profile.MAX_DISTANCE),
		At = math.floor(tonumber(at) or 0),
	}
end

-- Ajoute une photo. Renvoie true, ou false + raison.
function Album.add(data, species, distance, at): (boolean, string?)
	if not valid(data, species) then
		return false, "espece non decouverte"
	end
	data.Album = data.Album or {}
	table.insert(data.Album, entry(species, distance, at))
	while #data.Album > Profile.MAX_ALBUM do
		table.remove(data.Album, 1)
	end
	return true, nil
end

-- Supprime la photo d'indice index (1 = la plus ancienne).
function Album.remove(data, index): (boolean, string?)
	local album = data.Album or {}
	if type(index) ~= "number" or album[index] == nil then
		return false, "photo introuvable"
	end
	table.remove(album, index)
	return true, nil
end

-- Remplace la photo d'indice index par une nouvelle (espece decouverte exigee).
function Album.replace(data, index, species, distance, at): (boolean, string?)
	local album = data.Album or {}
	if type(index) ~= "number" or album[index] == nil then
		return false, "photo introuvable"
	end
	if not valid(data, species) then
		return false, "espece non decouverte"
	end
	album[index] = entry(species, distance, at)
	return true, nil
end

return Album
