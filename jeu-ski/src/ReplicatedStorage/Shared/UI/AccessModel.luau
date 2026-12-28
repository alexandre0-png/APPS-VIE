-- Shared/UI/AccessModel : niveau requis d'une piste ou d'une remontée, prochain déblocage. Pur, config injectée, AFFICHAGE seulement :
-- le serveur (Progression/Access) reste l'autorité ; tests/onboarding.luau vérifie que les deux règles donnent le même niveau partout.

local AccessModel = {}

-- Niveau minimal d'une piste (licence de couleur, nocturne, secteur) ; nil si la config ne la connaît pas.
function AccessModel.trackMinLevel(P, track): number?
	if type(track) ~= "table" then
		return nil
	end
	local license = P.TrackLicense[track.difficulty]
	local lic = license and P.Licenses[license]
	if not lic then
		return nil
	end
	local level = math.max(1, lic.minLevel)
	if track.night == true then
		if not P.Licenses.night then
			return nil
		end
		level = math.max(level, P.Licenses.night.minLevel)
	end
	local sector = track.sector and P.Sectors[track.sector]
	return if sector then math.max(level, sector.minLevel) else level
end

-- Niveau minimal d'une remontée : piste desservie (`track` = définition de gateTrack, si elle existe) ET licence, ou la plus basse des
-- licences de `anyLicense`.
function AccessModel.liftMinLevel(P, lift, track): number?
	local level = 1
	if lift.gateTrack then
		local gate = AccessModel.trackMinLevel(P, track)
		if not gate then
			return nil
		end
		level = gate
	end
	local lowest = nil
	for _, id in lift.anyLicense or { lift.license } do
		local lic = P.Licenses[id]
		if lic and (lowest == nil or lic.minLevel < lowest) then
			lowest = lic.minLevel
		end
	end
	if (lift.license or lift.anyLicense) and lowest == nil then
		return nil
	end
	return math.max(level, lowest or 1)
end

-- Pistes de l'écran Jouer : accessibles d'abord, puis par niveau requis, puis ordre d'origine (tri stable).
-- Retour : { { track, minLevel, locked } }.
function AccessModel.sortTracks(P, tracks, level: number)
	local out = {}
	for i, track in tracks do
		local minLevel = AccessModel.trackMinLevel(P, track) or 1
		out[i] = { track = track, minLevel = minLevel, locked = level < minLevel, order = i }
	end
	table.sort(out, function(a, b)
		if a.minLevel ~= b.minLevel then
			return a.minLevel < b.minLevel
		end
		return a.order < b.order
	end)
	return out
end

-- Prochain déblocage réel : la remontée ouverte (sinon la piste) au niveau requis le plus proche au-dessus du niveau atteint.
-- Retour : { level, xp (XP manquante), nameKey, liftType? } ou nil (tout est débloqué).
function AccessModel.nextUnlock(P, lifts, tracks, trackOf, totalXp: number)
	local level = P.levelFromXp(totalXp)
	local best = nil
	local function consider(minLevel: number?, nameKey: any, liftType: string?)
		if minLevel and minLevel > level and minLevel <= P.Levels.max and type(nameKey) == "string" and (best == nil or minLevel < best.level) then
			best = { level = minLevel, xp = math.max(1, math.ceil(P.totalXpForLevel(minLevel) - totalXp)), nameKey = nameKey, liftType = liftType }
		end
	end
	for _, lift in lifts do
		if lift.enabled and not lift.devOnly then
			consider(AccessModel.liftMinLevel(P, lift, if lift.gateTrack then trackOf(lift.gateTrack) else nil), lift.nameKey, lift.type)
		end
	end
	for _, track in tracks do
		if not track.devOnly then
			consider(AccessModel.trackMinLevel(P, track), track.nameKey, nil)
		end
	end
	return best
end

return AccessModel
