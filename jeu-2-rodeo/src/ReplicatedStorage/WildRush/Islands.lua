-- Islands : LA liste des iles de progression (source unique, logique PURE, aucune dependance, testable sous Lune).
-- Decision D1 validee (Jeu-2-Rodeo-ECONOMIE-PROGRESSION-V2.md, « DECISIONS VALIDEES ») :
--   1 Savane = Savanna ; 2 Jungle = Jungle ; 3 Montagne = Glacier (« Montagnes glacees », 9 especes) ;
--   4 Neige = Polar (« Terrains polaires », 10 especes) ; 5 Antique = Olympus + GreatWall (Olympe + Grande Muraille, 12).
-- Vocabulaire :
--   * ile (de progression) : une des 5 entrees de Islands.Order (UnlockedIslands, IslandStats, ProgressionTables, boss) ;
--   * zone (de course) : region du Dex parcourue par la piste (GameConfig.Zones, Catalog.Island, AnimalConfig.Zone). Une ile
--     a une zone, sauf l'Antique qui en a deux (deux decors de piste : temple grec, muraille). Une espece garde sa region
--     du Dex (une espece = une ile) ; Islands.ofZone donne son ile de progression.
-- En SOMMEIL (gele, rien n'est supprime) : Desert, PurpleCanyon, Snow. Plus dans la chaine ni dans les pools de course ;
-- leurs donnees (Catalog, Variants, ZooData, BossDefs, habitats, captures) restent.
local Islands = {}

Islands.Order = { "Savanna", "Jungle", "Glacier", "Polar", "Antique" }

-- Zones de course de chaque ile (regions du Dex).
Islands.Zones = {
	Savanna = { "Savanna" },
	Jungle = { "Jungle" },
	Glacier = { "Glacier" },
	Polar = { "Polar" },
	Antique = { "Olympus", "GreatWall" },
}

-- Noms affiches des iles (carte, quetes). Noms du cahier : Savane, Jungle, Montagne, Neige, Antique.
Islands.Names = {
	Savanna = "Savane",
	Jungle = "Jungle",
	Glacier = "Montagnes glacées",
	Polar = "Terrains polaires",
	Antique = "Antique",
}

-- Iles de course mises en sommeil (ancien ordre : Savanna, Jungle, Desert, PurpleCanyon, Snow).
Islands.Dormant = { "Desert", "PurpleCanyon", "Snow" }
Islands.LegacyOrder = { "Savanna", "Jungle", "Desert", "PurpleCanyon", "Snow" }

-- CONVERSION PAR RANG des sauvegardes (ancien rang n -> nouveau rang n) : UnlockedIslands, HubZones, cles d'IslandStats.
Islands.LegacyRank = { Desert = "Glacier", PurpleCanyon = "Polar", Snow = "Antique" }

-- Trophee du boss final de l'ancienne ile de meme rang : l'avoir vaincu vaut « ile terminee » pour la progression de
-- l'ile convertie (aucun trophee, animal ou piece n'est donne : seulement la position sur le chemin des iles).
Islands.LegacyFinal = { Glacier = "OryxAncestral", Polar = "PumaAncestral", Antique = "SnowPantherAncestral" }

local rankOf = {}
for i, id in ipairs(Islands.Order) do
	rankOf[id] = i
end
local islandOfZone = {}
for _, id in ipairs(Islands.Order) do
	for _, zone in ipairs(Islands.Zones[id]) do
		islandOfZone[zone] = id
	end
end

-- Rang (1 a 5) d'une ile active, nil sinon.
function Islands.rank(id: any): number?
	return rankOf[id]
end

function Islands.isActive(id: any): boolean
	return rankOf[id] ~= nil
end

function Islands.isDormant(id: any): boolean
	return table.find(Islands.Dormant, id) ~= nil
end

-- Ile suivante dans la chaine (nil apres l'Antique, et pour une ile hors chaine).
function Islands.next(id: any): string?
	local r = rankOf[id]
	return r and Islands.Order[r + 1] or nil
end

-- Zones de course d'une ile (liste vide si inconnue).
function Islands.zonesOf(id: any): { string }
	return Islands.Zones[id] or {}
end

-- Toutes les zones de course actives, dans l'ordre de progression (= GameConfig.Zones).
function Islands.allZones(): { string }
	local out = {}
	for _, id in ipairs(Islands.Order) do
		for _, zone in ipairs(Islands.Zones[id]) do
			table.insert(out, zone)
		end
	end
	return out
end

-- Ile de progression d'une zone / region du Dex ; une zone hors chaine (sommeil, iles futures) renvoie son propre id.
function Islands.ofZone(zone: any): any
	return islandOfZone[zone] or zone
end

-- Nom affiche d'une ile.
function Islands.name(id: any): string
	return Islands.Names[id] or tostring(id)
end

-- Liste d'identifiants convertie par rang : chaque ancien id (gardé, rien n'est retire) ajoute son equivalent s'il manque.
-- Idempotent ; `max` borne la taille (les ajouts s'arretent a la borne, l'existant n'est jamais coupe).
function Islands.convertList(list: any, max: number?): { string }
	local out = {}
	if type(list) ~= "table" then
		return out
	end
	for _, v in ipairs(list) do
		table.insert(out, v)
	end
	local limit = max or math.huge
	for _, old in ipairs(Islands.LegacyOrder) do
		local new = Islands.LegacyRank[old]
		if new and table.find(out, old) and not table.find(out, new) and #out < limit then
			table.insert(out, new)
		end
	end
	return out
end

-- Fusion de deux entrees d'IslandStats : maximum par champ (comme SaveMerge) ; jamais d'addition (pas de gain).
local function maxEntry(a, b)
	local out = {}
	for k, v in pairs(a) do
		out[k] = v
	end
	for k, v in pairs(b) do
		if type(v) == "table" then
			out[k] = maxEntry(type(out[k]) == "table" and out[k] or {}, v)
		elseif type(v) == "number" then
			out[k] = math.max(type(out[k]) == "number" and out[k] or 0, v)
		end
	end
	return out
end

-- Compteurs par ile convertis par rang : l'entree de l'ancienne ile reste (archives) et l'ile de meme rang recoit le
-- maximum par champ des deux. Idempotent. Entree non table : renvoyee telle quelle.
function Islands.convertStats(stats: any): any
	if type(stats) ~= "table" then
		return stats
	end
	local out = {}
	for k, v in pairs(stats) do
		out[k] = v
	end
	for _, old in ipairs(Islands.LegacyOrder) do
		local new = Islands.LegacyRank[old]
		if new and type(out[old]) == "table" then
			out[new] = maxEntry(type(out[new]) == "table" and out[new] or {}, out[old])
		end
	end
	return out
end

-- L'ile convertie a-t-elle ete terminee sous son ancien nom (trophee du boss final de l'ancienne ile de meme rang) ?
function Islands.legacyCleared(id: any, trophies: any): boolean
	local trophy = Islands.LegacyFinal[id]
	return trophy ~= nil and type(trophies) == "table" and table.find(trophies, trophy) ~= nil
end

return Islands
