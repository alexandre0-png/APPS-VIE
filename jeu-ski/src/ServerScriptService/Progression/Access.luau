-- Access : accès aux pistes par niveau, licence, secteur et nocturne (logique pure, config injectée).
-- Aucune valeur ne vient du client : le serveur connaît le niveau (wallet.xp) et la piste (Config/Tracks).
-- track = { difficulty, sector?, night? } ; cfg = { Progression }.

local Access = {}

-- Exigences d'une piste : licences à posséder et niveau minimal (max des seuils de licence et de secteur).
-- Retour : { licenses = { ids }, minLevel } ou nil, raison si la piste est inconnue de la config.
function Access.requirements(cfg, track)
	local P = cfg.Progression
	if type(track) ~= "table" then
		return nil, "unknown_track"
	end
	local licenses = {}
	local license = P.TrackLicense[track.difficulty]
	if license == nil then
		return nil, "unknown_difficulty"
	end
	table.insert(licenses, license)
	if track.night == true then
		table.insert(licenses, "night")
	end
	local minLevel = 1
	for _, id in licenses do
		local lic = P.Licenses[id]
		if lic == nil then
			return nil, "unknown_license"
		end
		minLevel = math.max(minLevel, lic.minLevel)
	end
	local sector = track.sector and P.Sectors[track.sector]
	if sector then
		minLevel = math.max(minLevel, sector.minLevel)
	end
	return { licenses = licenses, minLevel = minLevel }
end

-- Retour : ok, raison ("level" | "license:<id>" | "unknown_*"), niveau requis.
function Access.check(cfg, level: number, track)
	local req, why = Access.requirements(cfg, track)
	if not req then
		return false, why, nil
	end
	for _, id in req.licenses do
		if not cfg.Progression.licenseUnlocked(id, level) then
			return false, "license:" .. id, req.minLevel
		end
	end
	if level < req.minLevel then
		return false, "level", req.minLevel
	end
	return true, nil, req.minLevel
end

return Access
