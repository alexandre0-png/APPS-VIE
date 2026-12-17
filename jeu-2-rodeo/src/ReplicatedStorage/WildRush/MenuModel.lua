-- MenuModel : logique PURE commune aux menus du bateau (refonte C2) : pastilles rouges des boutons lateraux et barre de
-- niveau en segments de l'habitat. Aucune API Roblox (testable sous Lune) ; le client dessine.
local MenuModel = {}

-- Pastilles rouges « quelque chose a recuperer » d'apres la vue Progress du serveur :
--   Missions : une mission quotidienne (ou hebdomadaire si le drapeau est allume) est a reclamer ;
--   Map      : une caisse de niveau attend d'etre ouverte (Crates) ;
--   Zoo      : la recette du zoo est a encaisser (somme des Pending des habitats >= 1) ;
--   Calendar : un jour du calendrier de retour est a reclamer (Calendar.Ready >= 1, compte par le serveur) ;
--   Chest    : le coffre gratuit est pret (FreeChest.Ready, horloge serveur ; bouton de la barre du haut, Retention).
-- extra = { missionsDone = true } : annonce serveur « MissionsDone » recue depuis la derniere vue.
function MenuModel.hubBadges(progress, extra, weekly)
	local p = type(progress) == "table" and progress or {}
	local out = {
		Zoo = false,
		Missions = false,
		Collection = false,
		Map = false,
		Shop = false,
		Calendar = false,
		Chest = false,
	}
	local function claimable(list)
		for _, m in ipairs(type(list) == "table" and list or {}) do
			if type(m) == "table" and m.status == "claimable" then
				return true
			end
		end
		return false
	end
	out.Missions = claimable(p.Daily) or (weekly == true and claimable(p.Weekly))
	if type(extra) == "table" and extra.missionsDone == true then
		out.Missions = true
	end
	for _, c in ipairs(type(p.Crates) == "table" and p.Crates or {}) do
		if type(c) == "table" and (tonumber(c.Count) or 0) > 0 then
			out.Map = true
		end
	end
	local cash = 0
	for _, h in pairs(type(p.Zoo) == "table" and p.Zoo or {}) do
		if type(h) == "table" then
			cash += math.max(0, tonumber(h.Pending) or 0)
		end
	end
	out.Zoo = cash >= 1
	out.Calendar = type(p.Calendar) == "table" and (tonumber(p.Calendar.Ready) or 0) >= 1
	out.Chest = type(p.FreeChest) == "table" and p.FreeChest.Ready == true
	return out
end

-- Barre de niveau de l'habitat : `max` segments, les `level` premiers remplis. Retourne { { Index, Filled, X, W } } en
-- fractions de la largeur (0 a 1), avec un ecart constant entre segments (pointes hexagonales comprises).
function MenuModel.segments(level, max)
	local n = math.max(1, math.floor(tonumber(max) or 9))
	local l = math.clamp(math.floor(tonumber(level) or 0), 0, n)
	local gap = 0.012
	local w = (1 - gap * (n + 1)) / n
	local out = {}
	for i = 1, n do
		table.insert(out, { Index = i, Filled = i <= l, X = gap + (i - 1) * (w + gap), W = w })
	end
	return out
end

-- « 3/10 buffle dompté » / « 3/10 buffles domptés » : variantes possedees d'une espece sur le total.
function MenuModel.tamedText(owned, total, singular, plural)
	local o = math.max(0, math.floor(tonumber(owned) or 0))
	local t = math.max(0, math.floor(tonumber(total) or 0))
	local word = (o > 1 and (plural or singular) or singular) or "animal"
	return string.format("%d/%d %s %s", o, t, word, o > 1 and "capturés" or "capturé")
end

return MenuModel
