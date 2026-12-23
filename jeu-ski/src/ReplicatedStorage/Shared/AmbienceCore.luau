--!strict
-- Shared/AmbienceCore : logique pure des ambiances (aucune API Roblox, testée sous Lune).
--  - validate(cfg) -> { erreurs } : champs connus, types, bornes, rotation, profils ;
--  - resolve(cfg, id, quality, reduceEffects) -> ambiance résolue (preset + profil qualité + accessibilité) ;
--  - blend(a, b, t) -> interpolation entre deux ambiances résolues (nombres et couleurs ; booléens basculent à mi-course) ;
--  - scheduleAt(cfg, t) -> id, début, fin de l'ambiance de la rotation à l'instant t (même résultat sur tous les serveurs) ;
--  - snowBudget(...) -> débit de flocons borné (rate x durée de vie <= plafond), robuste NaN / négatif / infini ;
--  - selectNearest(distances, n) -> quels éclairages allumer (les n plus proches) ; stepToward / isNight : fondu et état de nuit.
local AmbienceCore = {}

local POST_GROUPS = { "bloom", "colorCorrection", "sunRays", "depthOfField" }
AmbienceCore.PostGroups = POST_GROUPS
local ALL_GROUPS = { "lighting", "atmosphere", "sky", "clouds", "bloom", "colorCorrection", "sunRays", "depthOfField", "snow" }
AmbienceCore.Groups = ALL_GROUPS
-- Propriétés de Sky acceptées pour les textures (ids "rbxassetid://<nombre>" fournis par l'utilisateur ; aucun par défaut).
AmbienceCore.SkyTextureFields = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp", "SunTextureId", "MoonTextureId" }

local function finite(v: any, default: number): number
	if type(v) ~= "number" or v ~= v or v == math.huge or v == -math.huge then
		return default
	end
	return v
end

local function isColor(v: any): boolean
	if type(v) ~= "table" or #v ~= 3 then
		return false
	end
	for i = 1, 3 do
		local c = v[i]
		if type(c) ~= "number" or c ~= c or c < 0 or c > 255 then
			return false
		end
	end
	return true
end
AmbienceCore.isColor = isColor

-- Bornes : clé « groupe.champ » prioritaire (ex. colorCorrection.Brightness), sinon « champ ».
local function bounds(cfg, group: string, field: string)
	return cfg.Bounds[group .. "." .. field] or cfg.Bounds[field]
end

local function clamp(cfg, group: string, field: string, v: number): number
	local b = bounds(cfg, group, field)
	if not b then
		return v
	end
	return math.clamp(v, b[1], b[2])
end

local function inRange(v: any, lo: number, hi: number): boolean
	return type(v) == "number" and v == v and v >= lo and v <= hi
end

-- Validation de la météo, du vent, de l'intérieur, de la brume basse, du scintillement, du givre, de l'aurore et des sons.
AmbienceCore.AudioLayerNames = { "montagne", "nuit", "ventLeger", "ventFort" } -- couches que mixSounds sait pondérer

local function validateWeatherConfig(cfg, err: (string) -> (), catalog: any)
	local W = cfg.Weather
	if type(W) ~= "table" or type(W.Profiles) ~= "table" then
		err("Weather absent")
	else
		if not inRange(W.SmoothSeconds, 0.1, 120) then
			err("Weather.SmoothSeconds hors 0.1..120")
		end
		local fr = W.FogRange
		if type(fr) ~= "table" or not inRange(fr[1], 0.1, 1) or not inRange(fr[2], 1, 3) then
			err("Weather.FogRange : { 0.1..1, 1..3 } attendu")
		end
		local specs = {
			snow = { amplitude = { 0, 1 }, periodSeconds = { 30, 86400 }, phase = { 0, 1 } },
			wind = { base = { 0, 1 }, gust = { 0, 1 }, gustPeriod = { 5, 3600 }, directionDeg = { 0, 360 }, directionSwing = { 0, 180 }, directionPeriod = { 60, 86400 } },
			fog = { amplitude = { 0, 0.6 }, periodSeconds = { 30, 86400 }, phase = { 0, 1 } },
			clearing = { periodSeconds = { 60, 86400 }, durationSeconds = { 0, 86400 }, rampSeconds = { 1, 3600 }, depth = { 0, 1 }, cloudDepth = { 0, 1 }, offsetSeconds = { 0, 86400 } },
		}
		for id in cfg.Presets do
			local prof = W.Profiles[id]
			if type(prof) ~= "table" then
				err("Weather.Profiles." .. id .. " absent")
				continue
			end
			for group, fields in specs do
				local g = prof[group]
				if type(g) ~= "table" then
					err("Weather." .. id .. "." .. group .. " absent")
					continue
				end
				for field, b in fields do
					if not inRange(g[field], b[1], b[2]) then
						err("Weather." .. id .. "." .. group .. "." .. field .. " hors " .. b[1] .. ".." .. b[2])
					end
				end
			end
			local c = prof.clearing
			if type(c) == "table" and type(c.periodSeconds) == "number" and type(c.durationSeconds) == "number" and c.durationSeconds > c.periodSeconds then
				err("Weather." .. id .. ".clearing : durationSeconds > periodSeconds")
			end
		end
		for id in W.Profiles do
			if not cfg.Presets[id] then
				err("Weather.Profiles." .. tostring(id) .. " : ambiance inconnue")
			end
		end
	end
	local function section(name: string, spec: { [string]: { number } })
		local t = cfg[name]
		if type(t) ~= "table" then
			err(name .. " absent")
			return
		end
		for field, b in spec do
			if not inRange(t[field], b[1], b[2]) then
				err(name .. "." .. field .. " hors " .. b[1] .. ".." .. b[2])
			end
		end
	end
	section("Wind", { MaxAccel = { 0, 100 }, CanopyShift = { 0, 100 } })
	section("Interior", { Hz = { 0.5, 4 }, RayLength = { 1, 200 }, RoofDistance = { 1, 200 }, FloorHeight = { 1, 200 }, MaxCasts = { 1, 5 }, Confirm = { 1, 10 }, FadeSeconds = { 0.1, 30 } })
	section("LowFog", { LowHeight = { 0, 100 }, HighHeight = { 1, 500 }, HazeGain = { 0, 3 }, DensityGain = { 0, 1 }, RayLength = { 1, 500 } })
	section("Sparkle", { MaxBloom = { 0, 0.3 }, MinElevation = { 0, 90 }, FullElevation = { 1, 90 }, SnowCutoff = { 1, 400 } })
	section("Frost", { MaxOpacity = { 0, 0.6 }, FadeSeconds = { 0.5, 60 }, WindThreshold = { 0, 1 }, SnowRef = { 0.001, 1 }, EdgeFraction = { 0.02, 0.4 } })
	section("Aurora", { Strength = { 0, 0.25 }, PeriodSeconds = { 10, 3600 } })
	section("Audio", { FadeSeconds = { 0.5, 30 }, InteriorGain = { 0, 1 }, StrongFrom = { 0, 1 }, StrongFull = { 0, 1 }, LightFull = { 0.01, 1 } })
	if type(cfg.Interior) == "table" and (type(cfg.Interior.Tag) ~= "string" or cfg.Interior.Tag == "") then
		err("Interior.Tag : nom de tag attendu")
	end
	if type(cfg.Interior) == "table" and inRange(cfg.Interior.RoofDistance, 1, 200) and inRange(cfg.Interior.RayLength, 1, 200) and cfg.Interior.RoofDistance > cfg.Interior.RayLength then
		err("Interior.RoofDistance > RayLength")
	end
	if type(cfg.LowFog) == "table" and inRange(cfg.LowFog.LowHeight, 0, 100) and inRange(cfg.LowFog.HighHeight, 1, 500) and cfg.LowFog.HighHeight <= cfg.LowFog.LowHeight then
		err("LowFog.HighHeight doit dépasser LowHeight")
	end
	if type(cfg.Sparkle) == "table" and inRange(cfg.Sparkle.MinElevation, 0, 90) and inRange(cfg.Sparkle.FullElevation, 1, 90) and cfg.Sparkle.FullElevation <= cfg.Sparkle.MinElevation then
		err("Sparkle.FullElevation doit dépasser MinElevation")
	end
	if type(cfg.Frost) == "table" and not isColor(cfg.Frost.Color) then
		err("Frost.Color : couleur attendue")
	end
	if type(cfg.Aurora) == "table" and (not isColor(cfg.Aurora.ColorA) or not isColor(cfg.Aurora.ColorB)) then
		err("Aurora : ColorA / ColorB couleurs attendues")
	end
	local A = cfg.Audio
	if type(A) == "table" then
		if type(A.Group) ~= "string" or A.Group == "" then
			err("Audio.Group : nom de SoundGroup attendu")
		end
		if inRange(A.StrongFrom, 0, 1) and inRange(A.StrongFull, 0, 1) and A.StrongFull <= A.StrongFrom then
			err("Audio.StrongFull doit dépasser StrongFrom")
		end
		if type(A.Layers) ~= "table" then
			err("Audio.Layers absent")
		else
			local usedKeys = {}
			for name, layer in A.Layers do
				if not table.find(AmbienceCore.AudioLayerNames, name) then
					err("Audio.Layers." .. tostring(name) .. " : nom de couche inconnu (couche muette), attendu " .. table.concat(AmbienceCore.AudioLayerNames, "/"))
				end
				if type(layer) ~= "table" or type(layer.key) ~= "string" or layer.key == "" then
					err("Audio.Layers." .. tostring(name) .. ".key : clé de Config/Sounds attendue")
				else
					if usedKeys[layer.key] then
						err("Audio.Layers." .. tostring(name) .. ".key : clé de son déjà utilisée par " .. usedKeys[layer.key] .. " (volume écrasé)")
					end
					usedKeys[layer.key] = tostring(name)
					-- catalogue fourni : la clé doit exister ; id 0 = silence autorisé, sinon entier > 0 (NaN, fraction, négatif refusés)
					if catalog ~= nil then
						local entry = if type(catalog) == "table" then catalog[layer.key] else nil
						if type(entry) ~= "table" then
							err("Audio.Layers." .. tostring(name) .. ".key : clé absente de Config/Sounds : " .. layer.key)
						else
							if not (entry.id == 0 or AmbienceCore.soundId(catalog, layer.key) ~= nil) then
								err("Config/Sounds." .. layer.key .. ".id : entier > 0 (ou 0 = silence) attendu")
							end
							if not inRange(entry.vol, 0, 1) then
								err("Config/Sounds." .. layer.key .. ".vol hors 0..1")
							end
						end
					end
				end
			end
		end
		if type(A.Weights) ~= "table" then
			err("Audio.Weights absent")
		else
			for id in cfg.Presets do
				local w = A.Weights[id]
				if type(w) ~= "table" then
					err("Audio.Weights." .. id .. " absent")
				else
					for name in A.Layers or {} do
						if w[name] ~= nil and not inRange(w[name], 0, 1) then
							err("Audio.Weights." .. id .. "." .. tostring(name) .. " hors 0..1")
						end
					end
					if not inRange(w.wind, 0, 1) then
						err("Audio.Weights." .. id .. ".wind hors 0..1")
					end
				end
			end
		end
	end
	-- cycle réglable et événements d'ambiance
	if not inRange(cfg.CycleMinutes, 10, 240) then
		err("CycleMinutes hors 10..240")
	end
	local E = cfg.Events
	if type(E) ~= "table" then
		err("Events absent")
	else
		for _, key in { "Sunrise", "Sunset" } do
			local ev = E[key]
			if type(ev) ~= "table" or type(ev.ambience) ~= "string" or not cfg.Presets[ev.ambience] then
				err("Events." .. key .. ".ambience : ambiance connue attendue")
			elseif not inRange(ev.transitionSeconds, 1, 300) then
				err("Events." .. key .. ".transitionSeconds hors 1..300")
			end
		end
		local st = E.Storm
		if type(st) ~= "table" or type(st.ambience) ~= "string" or not cfg.Presets[st.ambience] then
			err("Events.Storm.ambience : ambiance connue attendue")
		else
			for field, b in { warningSeconds = { 0, 600 }, rampSeconds = { 1, 300 }, clearingSeconds = { 1, 600 }, wind = { 0, 1 }, fogBoost = { 0, 1 } } do
				if not inRange(st[field], b[1], b[2]) then
					err("Events.Storm." .. field .. " hors " .. b[1] .. ".." .. b[2])
				end
			end
			if type(st.noticeKey) ~= "string" or st.noticeKey == "" then
				err("Events.Storm.noticeKey : clé de Locale attendue")
			end
			-- durée réelle de l'étape de tempête après mise à l'échelle du cycle : rampe + éclaircie doivent y tenir
			local sum = 0
			for _, step in if type(cfg.Rotation) == "table" then cfg.Rotation else {} do
				sum += if type(step.minutes) == "number" then step.minutes else 0
			end
			local k = if sum > 0 and inRange(cfg.CycleMinutes, 10, 240) then cfg.CycleMinutes / sum else 1
			for _, step in if type(cfg.Rotation) == "table" then cfg.Rotation else {} do
				local seconds = if type(step.minutes) == "number" then step.minutes * 60 * k else 0
				if seconds < 60 then
					err("Rotation : l'étape " .. tostring(step.id) .. " dure moins de 60 s avec CycleMinutes")
				end
				if step.id == st.ambience and type(st.warningSeconds) == "number" then
					-- préavis : doit tenir dans l'étape qui précède la tempête (même instant d'annonce pour le toast et Ski_Storm)
					local rot = cfg.Rotation
					local idx = table.find(rot, step) :: number
					local prev = rot[if idx > 1 then idx - 1 else #rot]
					local prevSeconds = if type(prev.minutes) == "number" then prev.minutes * 60 * k else 0
					if st.warningSeconds > prevSeconds then
						err("Events.Storm.warningSeconds (" .. st.warningSeconds .. " s) dépasse l'étape précédente " .. tostring(prev.id) .. " (" .. math.floor(prevSeconds) .. " s)")
					end
				end
				if step.id == st.ambience and inRange(st.rampSeconds, 1, 300) and inRange(st.clearingSeconds, 1, 600) and seconds < st.rampSeconds + st.clearingSeconds + 10 then
					err("Events.Storm : l'étape " .. st.ambience .. " (" .. math.floor(seconds) .. " s) est trop courte pour rampSeconds + clearingSeconds")
				end
			end
		end
		local h = E.Halo
		if type(h) ~= "table" or not isColor(h.Tint) then
			err("Events.Halo : Tint couleur attendue")
		else
			for field, b in { MaxSunRays = { 0, 0.3 }, MaxBloom = { 0, 0.2 }, MaxSaturation = { 0, 0.2 }, TintMix = { 0, 1 }, CloudLift = { 0, 1 } } do
				if not inRange(h[field], b[1], b[2]) then
					err("Events.Halo." .. field .. " hors " .. b[1] .. ".." .. b[2])
				end
			end
		end
	end
	-- points faibles du lot précédent
	local snow = cfg.Snow
	if type(snow) ~= "table" or not inRange(snow.HeightAbove, 0, 200) then
		err("Snow.HeightAbove hors 0..200")
	end
	local tags = if type(cfg.Night) == "table" then cfg.Night.Tags else nil
	if type(tags) ~= "table" then
		err("Night.Tags absent")
	else
		local seen = {}
		for _, key in { "lamp", "window", "sign" } do
			local v = tags[key]
			if type(v) ~= "string" or v == "" then
				err("Night.Tags." .. key .. " : nom de tag attendu")
			elseif seen[v] then
				err("Night.Tags." .. key .. " : tag en double " .. v)
			else
				seen[v] = true
			end
		end
	end
	local disable = if type(cfg.ReduceEffects) == "table" then cfg.ReduceEffects.disable else nil
	if type(disable) ~= "table" then
		err("ReduceEffects.disable absent")
	else
		for group, v in disable do
			if not table.find(POST_GROUPS, group) or type(v) ~= "boolean" then
				err("ReduceEffects.disable." .. tostring(group) .. " : groupe de post-traitement booléen attendu")
			end
		end
	end
end

function AmbienceCore.validate(cfg, catalog: any?): { string }
	local errors = {}
	local function err(msg: string)
		table.insert(errors, msg)
	end
	if type(cfg.Presets) ~= "table" then
		err("Presets absent")
		return errors
	end
	if not cfg.Presets[cfg.Default] then
		err("Default inconnu : " .. tostring(cfg.Default))
	end
	for id, preset in cfg.Presets do
		for _, group in ALL_GROUPS do
			local fields = cfg.Fields[group]
			local values = preset[group]
			if type(values) ~= "table" then
				err(id .. "." .. group .. " absent")
				continue
			end
			for field, value in values do
				local kind = fields[field]
				if not kind then
					err(id .. "." .. group .. "." .. tostring(field) .. " : champ inconnu")
				elseif kind == "color" then
					if not isColor(value) then
						err(id .. "." .. group .. "." .. field .. " : couleur { r, g, b } 0..255 attendue")
					end
				elseif kind == "bool" then
					if type(value) ~= "boolean" then
						err(id .. "." .. group .. "." .. field .. " : booléen attendu")
					end
				elseif type(value) ~= "number" or value ~= value then
					err(id .. "." .. group .. "." .. field .. " : nombre attendu")
				else
					local b = bounds(cfg, group, field)
					if b and (value < b[1] or value > b[2]) then
						err(id .. "." .. group .. "." .. field .. " hors bornes")
					end
				end
			end
			for field in fields do
				if values[field] == nil then
					err(id .. "." .. group .. "." .. field .. " manquant")
				end
			end
		end
	end
	for id, preset in cfg.Presets do
		local l = preset.lamps
		if type(l) ~= "number" or l ~= l or l < 0 or l > 1 then
			err(id .. ".lamps : nombre 0..1 attendu")
		end
		if not inRange(preset.aurora, 0, 1) then
			err(id .. ".aurora : nombre 0..1 attendu")
		end
	end
	if cfg.SkyTextures ~= nil then
		for id, set in cfg.SkyTextures do
			if not cfg.Presets[id] then
				err("SkyTextures." .. tostring(id) .. " : ambiance inconnue")
			elseif type(set) ~= "table" then
				err("SkyTextures." .. id .. " : table attendue")
			else
				for field, value in set do
					if not table.find(AmbienceCore.SkyTextureFields, field) then
						err("SkyTextures." .. id .. "." .. tostring(field) .. " : champ inconnu")
					elseif type(value) ~= "string" or not string.match(value, "^rbxassetid://%d+$") then
						err("SkyTextures." .. id .. "." .. tostring(field) .. " : format rbxassetid://<nombre> attendu")
					end
				end
			end
		end
	end
	local total = 0
	if type(cfg.Rotation) ~= "table" then
		err("Rotation absente")
	end
	for i, step in (if type(cfg.Rotation) == "table" then cfg.Rotation else {}) do
		if not cfg.Presets[step.id] then
			err("Rotation[" .. i .. "] : ambiance inconnue " .. tostring(step.id))
		end
		if type(step.minutes) ~= "number" or step.minutes ~= step.minutes or step.minutes <= 0 or step.minutes == math.huge then
			err("Rotation[" .. i .. "] : durée invalide")
		else
			total += step.minutes
		end
	end
	if total <= 0 then
		err("Rotation vide")
	end
	for q = 1, 4 do
		local p = if type(cfg.QualityProfiles) == "table" then cfg.QualityProfiles[q] else nil
		if not p then
			err("QualityProfiles[" .. q .. "] absent")
		else
			if type(p.post) ~= "table" then
				err("QualityProfiles[" .. q .. "].post : table attendue")
			end
			for group in (if type(p.post) == "table" then p.post else {}) do
				if not table.find(POST_GROUPS, group) then
					err("QualityProfiles[" .. q .. "].post." .. tostring(group) .. " inconnu")
				end
			end
			for _, k in { "specular", "diffuse", "snowScale", "haze" } do
				local v = p[k]
				if type(v) ~= "number" or v ~= v or v < 0 or v > 1 then
					err("QualityProfiles[" .. q .. "]." .. k .. " hors 0..1")
				end
			end
			for _, k in { "clouds", "frost", "sparkle", "halo", "aurora" } do
				if type(p[k]) ~= "boolean" then
					err("QualityProfiles[" .. q .. "]." .. k .. " : booléen attendu")
				end
			end
			if not inRange(p.weatherHz, 0.5, 4) then
				err("QualityProfiles[" .. q .. "].weatherHz hors 0.5..4")
			end
			if not inRange(p.soundLayers, 1, 4) or p.soundLayers % 1 ~= 0 then
				err("QualityProfiles[" .. q .. "].soundLayers : entier 1..4 attendu")
			end
			if not inRange(p.lowFog, 0, 1) then
				err("QualityProfiles[" .. q .. "].lowFog hors 0..1")
			end
			for k, max in { snowMaxParticles = 5000, snowRadius = 200, nightLightsMax = 200, nightEmissiveMax = 1000 } do
				local v = p[k]
				if type(v) ~= "number" or v ~= v or v < 0 or v > max then
					err("QualityProfiles[" .. q .. "]." .. k .. " hors 0.." .. max)
				end
			end
		end
	end
	if type(cfg.TransitionSeconds) ~= "number" or cfg.TransitionSeconds ~= cfg.TransitionSeconds or cfg.TransitionSeconds < 0 or cfg.TransitionSeconds == math.huge then
		err("TransitionSeconds invalide")
	end
	validateWeatherConfig(cfg, err, catalog)
	local re = cfg.ReduceEffects
	if type(re) ~= "table" or type(re.snowScale) ~= "number" or re.snowScale ~= re.snowScale or re.snowScale < 0 or re.snowScale > 1 then
		err("ReduceEffects.snowScale hors 0..1")
	end
	local snow, night = cfg.Snow, cfg.Night
	if type(snow) ~= "table" or finite(snow.LifetimeMin, -1) <= 0 or finite(snow.LifetimeMax, -1) < finite(snow.LifetimeMin, 1) then
		err("Snow : durées de vie invalides")
	elseif type(snow.Texture) ~= "string" or not string.match(snow.Texture, "^rbxasset://") then
		err("Snow.Texture : texture intégrée rbxasset:// attendue (aucun asset inventé)")
	end
	if type(night) ~= "table" or finite(night.UpdateHz, 0) <= 0 or finite(night.UpdateHz, 99) > 4 then
		err("Night.UpdateHz : 0 < Hz <= 4 attendu")
	elseif finite(night.FadeSeconds, -1) <= 0 or not isColor(night.WarmColor) or finite(night.MaxDistance, -1) <= 0 then
		err("Night : FadeSeconds, WarmColor ou MaxDistance invalide")
	elseif not (finite(night.OffThreshold, 2) < finite(night.OnThreshold, -1)) then
		err("Night : OffThreshold doit être < OnThreshold")
	elseif night.OffThreshold < 0 or night.OnThreshold > 1 then
		err("Night : seuils dans 0..1 attendus")
	elseif type(night.MaxRecords) ~= "number" or night.MaxRecords ~= night.MaxRecords or night.MaxRecords < 1 or night.MaxRecords > 5000 then
		err("Night.MaxRecords : 1..5000 attendu")
	end
	return errors
end

local function copyGroup(values: { [string]: any }): { [string]: any }
	local out = {}
	for k, v in values do
		out[k] = if type(v) == "table" then { v[1], v[2], v[3] } else v
	end
	return out
end

-- Ambiance résolue : { id, lighting, atmosphere, sky, snow, post = { [group] = { enabled, values } } }.
-- Un id inconnu retombe sur cfg.Default ; une qualité inconnue sur le niveau 2 (prudent pour le mobile).
-- Budget de neige : débit (flocons/s) borné pour que le nombre de flocons simultanés (~ rate x durée de vie maximale)
-- ne dépasse JAMAIS maxParticles. Toute valeur NaN / négative / infinie est ramenée à une valeur sûre (débit 0 si invalide,
-- échelle 0..1, durée de vie par défaut 6 s, plafond 0 si invalide). Le résultat est un entier arrondi vers le bas.
function AmbienceCore.snowBudget(rate: any, scale: any, lifetimeMax: any, maxParticles: any): number
	local r = if type(rate) == "number" and rate == math.huge then 1e9 else finite(rate, 0)
	r = math.clamp(r, 0, 1e9)
	local sc = math.clamp(finite(scale, 1), 0, 1)
	local life = math.max(finite(lifetimeMax, 6), 0.1)
	local cap = math.clamp(if type(maxParticles) == "number" and maxParticles == math.huge then 1e9 else finite(maxParticles, 0), 0, 1e9)
	return math.floor(math.min(r * sc, cap / life))
end

-- Sélection des éclairages à allumer : distances[i] = distance de l'élément i à la caméra (NaN / négatif / infini = jamais
-- allumé). Renvoie lit[i] = true pour les n plus proches (n entier >= 0 ; NaN ou négatif = 0), égalités départagées par l'index.
function AmbienceCore.selectNearest(distances: { number }, n: any): { boolean }
	local count = math.floor(math.max(finite(n, 0), 0))
	local lit = table.create(#distances, false)
	if count <= 0 then
		return lit
	end
	count = math.min(count, #distances)
	-- sélection partielle : on ne garde que les `count` plus proches (insertion bornée), sans trier toute la liste
	local best: { number } = {}
	for i, d in distances do
		if type(d) == "number" and d == d and d >= 0 and d ~= math.huge then
			local nb = #best
			if nb < count or d < distances[best[nb]] then
				if nb >= count then
					table.remove(best)
					nb -= 1
				end
				local pos = nb + 1
				-- i croît : à distance égale l'index le plus petit reste devant (comparaison stricte)
				while pos > 1 and d < distances[best[pos - 1]] do
					pos -= 1
				end
				table.insert(best, pos, i)
			end
		end
	end
	for _, i in best do
		lit[i] = true
	end
	return lit
end

-- Plafond d'éléments suivis : vrai tant que count < max (max invalide = refus).
function AmbienceCore.canRegister(count: number, max: any): boolean
	return count < finite(max, 0)
end

-- Part de teinte chaude d'une fenêtre allumée pour un niveau d'éclairage 0..1 : monte vite (0,6 -> ~0,9) pour que le coucher
-- donne déjà une fenêtre chaude, reste continue (0 -> 0, 1 -> 1) pour les fondus.
function AmbienceCore.windowWarmth(level: number): number
	local l = math.clamp(level, 0, 1)
	return 1 - (1 - l) ^ 2.5
end

-- Restauration de Material/Color : seulement si NOUS avons posé le Neon et que la part l'est toujours
-- (un autre script a pu changer le matériau entre-temps : on ne l'écrase pas).
function AmbienceCore.shouldRestoreNeon(appliedByUs: boolean, isNeonNow: boolean): boolean
	return appliedByUs and isNeonNow
end

-- Plaque de neige à (re)créer : neige active et plaque absente ou parentée à une ancienne caméra.
function AmbienceCore.snowNeedsRebuild(active: boolean, hasCamera: boolean, partParentIsCamera: boolean): boolean
	return active and hasCamera and not partParentIsCamera
end

-- Fondu : rapproche current de target d'au plus maxDelta (>= 0). Valeurs invalides -> 0 ; résultat dans 0..1.
function AmbienceCore.stepToward(current: any, target: any, maxDelta: any): number
	local c = math.clamp(finite(current, 0), 0, 1)
	local t = math.clamp(finite(target, 0), 0, 1)
	local d = if maxDelta == math.huge then 1 else math.max(finite(maxDelta, 0), 0)
	if c < t then
		return math.min(c + d, t)
	end
	return math.max(c - d, t)
end

-- État « nuit » avec hystérésis : vrai au-dessus de onThreshold, faux en dessous de offThreshold, sinon inchangé.
function AmbienceCore.isNight(level: any, previous: boolean, onThreshold: number, offThreshold: number): boolean
	local l = if level == math.huge then 1 else finite(level, 0)
	if l >= onThreshold then
		return true
	elseif l <= offThreshold then
		return false
	end
	return previous
end

local TWO_PI = math.pi * 2

local function smoothstep(x: number): number
	local c = math.clamp(x, 0, 1)
	return c * c * (3 - 2 * c)
end

local function wave(t: number, period: number, phase: number): number
	return 0.5 + 0.5 * math.sin(TWO_PI * (t / period + phase))
end

-- Élévation du soleil (degrés) déduite de ClockTime (lever 6 h, coucher 18 h, latitude ignorée) : sert aux détails d'ambiance.
function AmbienceCore.sunElevationDeg(clockTime: any): number
	local c = finite(clockTime, 12) % 24
	return 90 * math.sin(math.pi * (c - 6) / 12)
end

-- Météo vivante : fonction pure de (configuration, ambiance, instant). Aucun hasard : même résultat chez tous les joueurs.
-- Renvoie { snowFactor 0..1, cloudFactor 0..1, windIntensity 0..1, windDirection 0..360, fogFactor FogRange, clearing 0..1 }.
-- t NaN / infini / négatif est ramené à une valeur finie ; id inconnu = profil de l'ambiance par défaut.
function AmbienceCore.weatherAt(cfg, ambienceId: string?, t: any, storm: any?, halo: any?)
	local time = math.clamp(finite(t, 0), -1e12, 1e12)
	local profiles = cfg.Weather.Profiles
	local p = (ambienceId and profiles[ambienceId]) or profiles[cfg.Default]
	local sn, wd, fg, cl = p.snow, p.wind, p.fog, p.clearing
	-- neige : baisse lente de la densité (jamais au-dessus du débit du preset)
	local snowBase = 1 - sn.amplitude * (1 - wave(time, sn.periodSeconds, sn.phase))
	-- éclaircie : fenêtre périodique avec rampes douces à l'entrée et à la sortie
	local c = (time + cl.offsetSeconds) % cl.periodSeconds
	local clearing = 0
	if c < cl.durationSeconds then
		local ramp = math.max(cl.rampSeconds, 1e-3)
		clearing = smoothstep(c / ramp) * smoothstep((cl.durationSeconds - c) / ramp)
	end
	-- vent : base + rafales (moitié haute de deux ondes lentes combinées), donc intensité >= base
	local g = 0.6 * wave(time, wd.gustPeriod, 0) + 0.4 * wave(time, wd.gustPeriod * 0.37, 0.3)
	local gust = math.clamp((g - 0.5) * 2, 0, 1)
	gust = gust * gust * (3 - 2 * gust)
	local direction = (wd.directionDeg + wd.directionSwing * math.sin(TWO_PI * time / wd.directionPeriod)) % 360
	local fogRange = cfg.Weather.FogRange
	-- tempête (Events.Storm) : neige pleine, vent fort, brouillard renforcé, plus d'éclaircies périodiques ; halo en fin de tempête
	local E = cfg.Events
	local st = math.clamp(finite(storm, 0), 0, 1)
	local ha = math.clamp(finite(halo, 0), 0, 1)
	local wind = math.clamp(wd.base + wd.gust * gust, 0, 1)
	local snowFactor = math.clamp(snowBase * (1 - clearing * cl.depth), 0, 1)
	local cloudFactor = math.clamp(1 - clearing * cl.cloudDepth, 0, 1)
	local fogFactor = 1 + fg.amplitude * (2 * wave(time, fg.periodSeconds, fg.phase) - 1)
	return {
		snowFactor = snowFactor + (1 - snowFactor) * st,
		cloudFactor = math.clamp((cloudFactor + (1 - cloudFactor) * st) * (1 - E.Halo.CloudLift * ha), 0, 1),
		windIntensity = math.clamp(wind + (math.max(wind, E.Storm.wind) - wind) * st, 0, 1),
		windDirection = direction,
		fogFactor = math.clamp(fogFactor * (1 + E.Storm.fogBoost * st), fogRange[1], fogRange[2]),
		clearing = clearing * (1 - st),
		storm = st,
		halo = ha,
	}
end

-- Lissage exponentiel de la météo côté client (dt secondes, constante de temps tau) : pas de saut quand l'ambiance change.
-- Modifie `current` en place (aucune allocation) ; current == nil renvoie une copie de target. La direction suit le plus court arc.
function AmbienceCore.smoothWeather(current: any, target: any, dt: any, tau: any)
	if current == nil then
		return table.clone(target)
	end
	local k = 1 - math.exp(-math.max(finite(dt, 0), 0) / math.max(finite(tau, 1), 1e-3))
	for key, goal in target do
		local now = current[key]
		if type(now) ~= "number" or now ~= now then
			current[key] = goal
		elseif key == "windDirection" then
			local d = (goal - now + 180) % 360 - 180
			current[key] = (now + d * k) % 360
		else
			current[key] = now + (goal - now) * k
		end
	end
	return current
end

-- Vecteur de vent horizontal (x, z) en studs/s^2 : direction en degrés (0 = -Z, sens horaire), intensité 0..1.
function AmbienceCore.windVector(intensity: any, directionDeg: any, maxAccel: any): (number, number)
	local i = math.clamp(finite(intensity, 0), 0, 1)
	local a = math.max(finite(maxAccel, 0), 0)
	local r = math.rad(finite(directionDeg, 0))
	return math.sin(r) * i * a, -math.cos(r) * i * a
end

-- Facteur de brume basse : 1 au ras du sol (<= LowHeight), 0 au-delà de HighHeight (hauteur de la caméra au-dessus du sol).
function AmbienceCore.lowFogFactor(cfg, height: any): number
	local lf = cfg.LowFog
	if type(height) ~= "number" or height ~= height then
		return 0
	end
	return 1 - smoothstep((math.clamp(height, -1e9, 1e9) - lf.LowHeight) / (lf.HighHeight - lf.LowHeight))
end

-- Décision d'intérieur à partir du raycast vertical : hitDistance (nil = rien au-dessus), tagged = pièce « Interior ».
function AmbienceCore.interiorCovered(cfg, hitDistance: any, tagged: boolean, floorTaggedDistance: any?): boolean
	local i = cfg.Interior
	-- sol d'une zone taguée Interior (gare couverte, tapis couvert) sous la caméra
	if type(floorTaggedDistance) == "number" and floorTaggedDistance == floorTaggedDistance and floorTaggedDistance >= 0 and floorTaggedDistance <= i.FloorHeight then
		return true
	end
	if type(hitDistance) ~= "number" or hitDistance ~= hitDistance or hitDistance < 0 then
		return false
	end
	return hitDistance <= (if tagged then i.RayLength else math.min(i.RoofDistance, i.RayLength))
end

-- Hystérésis : l'état confirmé ne change qu'après `confirm` lectures identiques consécutives. state = { covered, streak }.
function AmbienceCore.interiorUpdate(state: { covered: boolean, streak: number }, reading: boolean, confirm: any)
	if reading == state.covered then
		state.streak = 0
	else
		state.streak += 1
		if state.streak >= math.max(finite(confirm, 1), 1) then
			state.covered = reading
			state.streak = 0
		end
	end
	return state.covered
end

-- Scintillement 0..1 : jour dégagé, soleil haut, pas de neige qui tombe, qualité autorisée.
function AmbienceCore.sparkleLevel(cfg, clockTime: any, cover: any, snowRate: any, enabled: boolean): number
	if not enabled then
		return 0
	end
	local sp = cfg.Sparkle
	local elevation = AmbienceCore.sunElevationDeg(clockTime)
	local sun = smoothstep((elevation - sp.MinElevation) / (sp.FullElevation - sp.MinElevation))
	local clear = 1 - math.clamp(finite(cover, 1), 0, 1)
	local noSnow = 1 - math.clamp(finite(snowRate, 0) / sp.SnowCutoff, 0, 1)
	return sun * clear * noSnow
end

-- Givre d'écran 0..1 = neige x vent x (1 - intérieur) ; snowRate / snowCap = densité relative, SnowRef = valeur pleine.
function AmbienceCore.frostLevel(cfg, snowRate: any, snowCap: any, wind: any, interior: any): number
	local f = cfg.Frost
	local cap = math.max(finite(snowCap, 0), 1)
	local snow = math.clamp(finite(snowRate, 0) / cap / f.SnowRef, 0, 1)
	local w = math.clamp((finite(wind, 0) - f.WindThreshold) / math.max(1 - f.WindThreshold, 1e-3), 0, 1)
	return snow * w * (1 - math.clamp(finite(interior, 0), 0, 1))
end

-- Aurore : couleur courante (oscille lentement entre ColorA et ColorB) ; renvoie { r, g, b } 0..255.
function AmbienceCore.auroraColor(cfg, t: any): { number }
	local a = cfg.Aurora
	local k = 0.5 + 0.5 * math.sin(TWO_PI * math.clamp(finite(t, 0), -1e12, 1e12) / a.PeriodSeconds)
	return {
		a.ColorA[1] + (a.ColorB[1] - a.ColorA[1]) * k,
		a.ColorA[2] + (a.ColorB[2] - a.ColorA[2]) * k,
		a.ColorA[3] + (a.ColorB[3] - a.ColorA[3]) * k,
	}
end

-- Id de son utilisable : entier > 0, sinon nil (clé absente, id 0, NaN : silence sans erreur).
function AmbienceCore.soundId(catalog: any, key: any): number?
	if type(catalog) ~= "table" or type(key) ~= "string" then
		return nil
	end
	local entry = catalog[key]
	if type(entry) ~= "table" or type(entry.id) ~= "number" or entry.id ~= entry.id or entry.id <= 0 or entry.id % 1 ~= 0 or entry.id == math.huge then
		return nil
	end
	return entry.id
end

-- Mixage : volumes cibles des couches audibles { [clé de Config/Sounds] = volume 0..1 }.
-- weather = { windIntensity }, interior 0..1, maxLayers = soundLayers du profil (les plus fortes couches seulement).
-- Une couche dont la clé est absente ou d'id 0 n'apparaît pas (silence). Retour { volumes = {...}, keys = { clés des couches valides } }.
function AmbienceCore.mixSounds(cfg, catalog: any, ambienceId: string?, weather: any, interior: any, maxLayers: any)
	local A = cfg.Audio
	local weights = (ambienceId and A.Weights[ambienceId]) or A.Weights[cfg.Default]
	local wind = math.clamp(finite(weather and weather.windIntensity, 0), 0, 1)
	local strong = smoothstep((wind - A.StrongFrom) / (A.StrongFull - A.StrongFrom))
	local light = (1 - strong) * math.clamp(wind / A.LightFull, 0, 1)
	local indoor = math.clamp(finite(interior, 0), 0, 1)
	local muffle = 1 - indoor * (1 - A.InteriorGain)
	local weightOf = {
		montagne = weights.montagne or 0,
		nuit = weights.nuit or 0,
		ventLeger = light * weights.wind,
		ventFort = strong * weights.wind,
	}
	local out = { volumes = {}, keys = {} }
	local entries = {}
	for name, layer in A.Layers do
		local id = AmbienceCore.soundId(catalog, layer.key)
		table.insert(out.keys, layer.key)
		if id then
			local base = catalog[layer.key].vol
			base = if type(base) == "number" and base == base then math.clamp(base, 0, 1) else 0.5
			table.insert(entries, { key = layer.key, volume = math.clamp(base * math.clamp(weightOf[name] or 0, 0, 1) * muffle, 0, 1) })
		end
	end
	table.sort(entries, function(a, b)
		if a.volume ~= b.volume then
			return a.volume > b.volume
		end
		return a.key < b.key
	end)
	local limit = math.floor(math.max(finite(maxLayers, 1), 0))
	for i, e in entries do
		out.volumes[e.key] = if i <= limit then e.volume else 0
	end
	table.sort(out.keys)
	return out
end

-- Fondu de volume : approche `target` de `current` d'au plus dt / fadeSeconds de la pleine échelle par appel.
function AmbienceCore.fadeVolume(current: any, target: any, dt: any, fadeSeconds: any): number
	local c = math.clamp(finite(current, 0), 0, 1)
	local t = math.clamp(finite(target, 0), 0, 1)
	local step = math.max(finite(dt, 0), 0) / math.max(finite(fadeSeconds, 1), 1e-3)
	if c < t then
		return math.min(c + step, t)
	end
	return math.max(c - step, t)
end

-- Applique la météo et l'environnement local à une ambiance résolue (copie : `state` n'est jamais modifié).
-- env = { interior 0..1, mist 0..1 } ; t = temps serveur (aurore). Le débit de neige repasse par le plafond dur.
function AmbienceCore.applyWeather(cfg, state, weather, env, t: any)
	local limits = state.limits
	local interior = math.clamp(finite(env and env.interior, 0), 0, 1)
	local mist = math.clamp(finite(env and env.mist, 0), 0, 1) * limits.lowFog
	local out = table.clone(state)
	out.snow = table.clone(state.snow)
	out.snow.rate = AmbienceCore.snowBudget(state.snow.rate * math.clamp(finite(weather.snowFactor, 1), 0, 1) * (1 - interior), 1, cfg.Snow.LifetimeMax, limits.snowMaxParticles)
	local fog = math.clamp(finite(weather.fogFactor, 1), cfg.Weather.FogRange[1], cfg.Weather.FogRange[2])
	out.atmosphere = table.clone(state.atmosphere)
	out.atmosphere.Density = math.clamp(state.atmosphere.Density * fog * (1 + mist * cfg.LowFog.DensityGain), cfg.Bounds.Density[1], cfg.Bounds.Density[2])
	out.atmosphere.Haze = math.clamp(state.atmosphere.Haze * fog * (1 + mist * cfg.LowFog.HazeGain), cfg.Bounds.Haze[1], cfg.Bounds.Haze[2])
	out.clouds = table.clone(state.clouds)
	out.clouds.Cover = math.clamp(state.clouds.Cover * math.clamp(finite(weather.cloudFactor, 1), 0, 1), 0, 1)
	-- aurore : glissement discret du Decay vers vert/violet (nuit, qualité autorisée)
	local aurora = math.clamp(finite(state.aurora, 0), 0, 1)
	if limits.aurora and aurora > 0 then
		local col, amount = AmbienceCore.auroraColor(cfg, t), cfg.Aurora.Strength * aurora
		local d = state.atmosphere.Decay
		out.atmosphere.Decay = { d[1] + (col[1] - d[1]) * amount, d[2] + (col[2] - d[2]) * amount, d[3] + (col[3] - d[3]) * amount }
	end
	-- scintillement : petit supplément de Bloom (le Bloom n'existe qu'aux qualités 3-4)
	local bloom = state.post.bloom
	local sparkle = AmbienceCore.sparkleLevel(cfg, state.lighting.ClockTime, out.clouds.Cover, out.snow.rate, limits.sparkle and bloom.enabled)
	out.sparkle = sparkle
	-- halo de l'éclaircie après tempête : très léger supplément de rayons, de bloom, de saturation et de teinte chaude (qualités 3-4)
	local halo = if limits.halo then math.clamp(finite(weather.halo, 0), 0, 1) else 0
	out.halo = halo
	if sparkle > 0 or halo > 0 then
		out.post = {}
		for group, p in state.post do
			out.post[group] = { enabled = p.enabled, values = table.clone(p.values) }
		end
		local I = cfg.Bounds.Intensity
		if sparkle > 0 then
			out.post.bloom.values.Intensity = math.clamp(bloom.values.Intensity + cfg.Sparkle.MaxBloom * sparkle, I[1], I[2])
		end
		if halo > 0 then
			local H = cfg.Events.Halo
			local rays, cc = out.post.sunRays, out.post.colorCorrection
			if rays.enabled then
				rays.values.Intensity = math.clamp(rays.values.Intensity + H.MaxSunRays * halo, I[1], I[2])
			end
			if out.post.bloom.enabled then
				out.post.bloom.values.Intensity = math.clamp(out.post.bloom.values.Intensity + H.MaxBloom * halo, I[1], I[2])
			end
			if cc.enabled then
				local sat = cfg.Bounds.Saturation
				cc.values.Saturation = math.clamp(cc.values.Saturation + H.MaxSaturation * halo, sat[1], sat[2])
				local tint, mix = cc.values.TintColor, H.TintMix * halo
				cc.values.TintColor = { tint[1] + (H.Tint[1] - tint[1]) * mix, tint[2] + (H.Tint[2] - tint[2]) * mix, tint[3] + (H.Tint[3] - tint[3]) * mix }
			end
		end
	end
	out.weather = weather
	return out
end

function AmbienceCore.resolve(cfg, id: string?, quality: number?, reduceEffects: boolean?, particleScale: number?)
	local presetId = if id and cfg.Presets[id] then id else cfg.Default
	local preset = cfg.Presets[presetId]
	local profile = cfg.QualityProfiles[quality or 2] or cfg.QualityProfiles[2]
	local out = {
		id = presetId,
		lighting = copyGroup(preset.lighting),
		atmosphere = copyGroup(preset.atmosphere),
		sky = copyGroup(preset.sky),
		clouds = copyGroup(preset.clouds),
		snow = copyGroup(preset.snow),
		lamps = math.clamp(finite(preset.lamps, 0), 0, 1),
		aurora = if profile.aurora then math.clamp(finite(preset.aurora, 0), 0, 1) else 0,
		limits = {
			frost = profile.frost,
			sparkle = profile.sparkle,
			halo = profile.halo,
			aurora = profile.aurora,
			weatherHz = profile.weatherHz,
			soundLayers = profile.soundLayers,
			lowFog = profile.lowFog,
			nightLightsMax = profile.nightLightsMax,
			nightEmissiveMax = profile.nightEmissiveMax,
			snowMaxParticles = profile.snowMaxParticles,
			snowRadius = profile.snowRadius,
		},
		post = {},
	}
	local textures = if cfg.SkyTextures then cfg.SkyTextures[presetId] else nil
	if textures then
		out.skyTextures = table.clone(textures)
	end
	out.atmosphere.Haze = out.atmosphere.Haze * profile.haze
	out.clouds.Enabled = out.clouds.Enabled and profile.clouds
	out.lighting.EnvironmentSpecularScale = clamp(cfg, "lighting", "EnvironmentSpecularScale", out.lighting.EnvironmentSpecularScale * profile.specular)
	out.lighting.EnvironmentDiffuseScale = clamp(cfg, "lighting", "EnvironmentDiffuseScale", out.lighting.EnvironmentDiffuseScale * profile.diffuse)
	local snowScale = profile.snowScale
	-- ne jamais cumuler deux réductions : l'échelle la plus basse entre le profil et Ski_ParticleScale s'applique
	if particleScale ~= nil then
		snowScale = math.min(snowScale, math.clamp(finite(particleScale, 1), 0, 1))
	end
	out.snow.rate = AmbienceCore.snowBudget(clamp(cfg, "snow", "rate", out.snow.rate), snowScale, cfg.Snow.LifetimeMax, profile.snowMaxParticles)
	for _, group in POST_GROUPS do
		local enabled = profile.post[group] == true and not (reduceEffects and cfg.ReduceEffects.disable[group])
		out.post[group] = { enabled = enabled, values = copyGroup(preset[group]) }
	end
	if reduceEffects then
		local reduce = math.clamp(finite(cfg.ReduceEffects.snowScale, 1), 0, 1)
		out.snow.rate = math.floor(out.snow.rate * reduce)
	end
	-- plafond dur de flocons simultanés, revérifié après toute réduction (config éditée ou échelle > 1)
	out.snow.rate = AmbienceCore.snowBudget(out.snow.rate, 1, cfg.Snow.LifetimeMax, profile.snowMaxParticles)
	-- bornes appliquées à tout (défense en profondeur si un preset est édité sans relancer les tests)
	for _, group in { "lighting", "atmosphere", "sky", "clouds", "snow" } do
		for k, v in out[group] do
			if type(v) == "number" then
				out[group][k] = clamp(cfg, group, k, v)
			end
		end
	end
	return out
end

local function lerpNumber(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- ClockTime : le soleil avance (nuit -> jour passe par l'aube), sauf petit recul (13 h -> 11,5 h recule de 1,5 h
-- au lieu de traverser une nuit entière) : avance si l'écart vers l'avant est <= 16 h, sinon recule.
local function lerpClock(a: number, b: number, t: number): number
	local d = (b - a) % 24
	if d > 16 then
		d -= 24
	end
	return (a + d * t) % 24
end

local function blendGroup(a, b, t: number)
	local out = {}
	for k, va in a do
		local vb = b[k]
		if vb == nil then
			out[k] = va
		elseif type(va) == "table" then
			out[k] = { lerpNumber(va[1], vb[1], t), lerpNumber(va[2], vb[2], t), lerpNumber(va[3], vb[3], t) }
		elseif type(va) == "boolean" then
			out[k] = if t < 0.5 then va else vb
		elseif k == "ClockTime" then
			out[k] = lerpClock(va, vb, t)
		else
			out[k] = lerpNumber(va, vb, t)
		end
	end
	return out
end

function AmbienceCore.blend(a, b, t: number)
	t = if t ~= t then 0 else math.clamp(t, 0, 1)
	local out = {
		id = if t < 0.5 then a.id else b.id,
		lighting = blendGroup(a.lighting, b.lighting, t),
		atmosphere = blendGroup(a.atmosphere, b.atmosphere, t),
		sky = blendGroup(a.sky, b.sky, t),
		clouds = blendGroup(a.clouds, b.clouds, t),
		snow = blendGroup(a.snow, b.snow, t),
		lamps = lerpNumber(a.lamps, b.lamps, t),
		aurora = lerpNumber(a.aurora, b.aurora, t),
		limits = if t < 0.5 then a.limits else b.limits,
		skyTextures = if t < 0.5 then a.skyTextures else b.skyTextures,
		post = {},
	}
	out.snow.rate = math.floor(out.snow.rate + 0.5)
	out.sky.StarCount = math.floor(out.sky.StarCount + 0.5)
	for _, group in POST_GROUPS do
		local pa, pb = a.post[group], b.post[group]
		-- un effet présent d'un seul côté s'estompe (intensité vers 0) plutôt que de disparaître d'un coup
		out.post[group] = { enabled = pa.enabled or pb.enabled, values = blendGroup(pa.values, pb.values, t) }
		if pa.enabled ~= pb.enabled then
			local w = if pa.enabled then 1 - t else t
			local v = out.post[group].values
			for _, k in { "Intensity", "FarIntensity", "NearIntensity" } do
				if v[k] ~= nil then
					v[k] *= w
				end
			end
			if t >= 1 then
				out.post[group].enabled = pb.enabled
			end
		end
	end
	return out
end

-- Échelle du cycle : CycleMinutes / somme des minutes de la rotation (1 si CycleMinutes est absent ou hors 10..240).
function AmbienceCore.cycleScale(cfg): number
	local sum = 0
	for _, step in cfg.Rotation do
		sum += step.minutes
	end
	local target = cfg.CycleMinutes
	if sum > 0 and type(target) == "number" and target == target and target >= 10 and target <= 240 then
		return target / sum
	end
	return 1
end

-- Rotation déterministe : l'ambiance ne dépend que de l'heure serveur (GetServerTimeNow ou os.time),
-- donc tous les serveurs et un serveur relancé montrent la même ambiance au même instant.
function AmbienceCore.scheduleAt(cfg, t: number): (string, number, number)
	local k = AmbienceCore.cycleScale(cfg)
	local total = 0
	for _, step in cfg.Rotation do
		total += step.minutes * 60 * k
	end
	if total <= 0 then
		return cfg.Default, t, math.huge
	end
	local cycleStart = t - (t % total)
	local acc = cycleStart
	for _, step in cfg.Rotation do
		local stop = acc + step.minutes * 60 * k
		if t < stop then
			return step.id, acc, stop
		end
		acc = stop
	end
	local last = cfg.Rotation[#cfg.Rotation]
	return last.id, acc - last.minutes * 60 * k, acc
end

-- Planificateur d'événements (pur, dérivé de l'heure serveur) -------------------------------------------------------
-- Événements : sunrise / sunset (début des ambiances Events.Sunrise / Sunset), storm_warning (warningSeconds avant la tempête),
-- storm_start, clearing_start (clearingSeconds avant la fin de la tempête). Renvoie ceux dont l'instant est dans ]t0, t1].
-- Même résultat chez tous les serveurs ; un appelant qui mémorise t1 d'un appel à l'autre n'annonce chaque événement qu'une fois.
function AmbienceCore.eventsBetween(cfg, t0: any, t1: any): { { id: string, at: number } }
	local a, b = finite(t0, 0), finite(t1, 0)
	local out = {}
	if b <= a or b - a > 86400 then
		return out
	end
	local k = AmbienceCore.cycleScale(cfg)
	local total = 0
	for _, step in cfg.Rotation do
		total += step.minutes * 60 * k
	end
	if total <= 0 then
		return out
	end
	local E = cfg.Events
	local firstCycle = math.floor(a / total) - 1
	local lastCycle = math.floor(b / total) + 1
	for c = firstCycle, lastCycle do
		local acc = c * total
		for _, step in cfg.Rotation do
			local start, stop = acc, acc + step.minutes * 60 * k
			acc = stop
			local function add(id: string, at: number)
				if at > a and at <= b then
					table.insert(out, { id = id, at = at })
				end
			end
			if step.id == E.Sunrise.ambience then
				add("sunrise", start)
			end
			if step.id == E.Sunset.ambience then
				add("sunset", start)
			end
			if step.id == E.Storm.ambience then
				add("storm_warning", start - E.Storm.warningSeconds)
				add("storm_start", start)
				add("clearing_start", stop - E.Storm.clearingSeconds)
			end
		end
	end
	table.sort(out, function(x, y)
		if x.at ~= y.at then
			return x.at < y.at
		end
		return x.id < y.id
	end)
	return out
end

-- Phase de tempête à l'instant t : "none" | "warning" | "storm" | "clearing", début et fin de l'étape de tempête (0 si aucune).
function AmbienceCore.stormPhaseAt(cfg, t: any): (string, number, number)
	local now = finite(t, 0)
	local E = cfg.Events.Storm
	local id, s, e = AmbienceCore.scheduleAt(cfg, now)
	if id == E.ambience then
		return (if now >= e - E.clearingSeconds then "clearing" else "storm"), s, e
	end
	-- préavis : l'étape de tempête commence dans warningSeconds au plus, même si ce préavis dépasse l'étape précédente
	local nid, ns, ne = AmbienceCore.scheduleAt(cfg, now + E.warningSeconds)
	if nid == E.ambience and ns > now then
		return "warning", ns, ne
	end
	return "none", 0, 0
end

-- Intensité de la tempête 0..1 : monte en rampSeconds au début, redescend pendant l'éclaircie. warning / none = 0.
function AmbienceCore.stormLevel(cfg, phase: any, t: any, startT: any, untilT: any): number
	local E = cfg.Events.Storm
	local now, s, u = finite(t, 0), finite(startT, 0), finite(untilT, 0)
	if phase == "storm" then
		return smoothstep((now - s) / E.rampSeconds)
	elseif phase == "clearing" then
		return 1 - smoothstep((now - (u - E.clearingSeconds)) / E.clearingSeconds)
	end
	return 0
end

-- Halo de l'éclaircie 0..1 (en cloche : 0 au début et à la fin de l'éclaircie, maximal au milieu) ; 0 hors éclaircie.
function AmbienceCore.haloLevel(cfg, phase: any, t: any, untilT: any): number
	if phase ~= "clearing" then
		return 0
	end
	local C = cfg.Events.Storm.clearingSeconds
	local x = math.clamp((finite(t, 0) - (finite(untilT, 0) - C)) / C, 0, 1)
	return math.sin(math.pi * x)
end

-- Durée de la transition vers l'ambiance toId : dédiée pour le lever et le coucher du soleil, sinon TransitionSeconds.
function AmbienceCore.transitionSeconds(cfg, fromId: any, toId: any): number
	local E = cfg.Events
	if toId == E.Sunrise.ambience and fromId ~= toId then
		return E.Sunrise.transitionSeconds
	elseif toId == E.Sunset.ambience and fromId ~= toId then
		return E.Sunset.transitionSeconds
	end
	return cfg.TransitionSeconds
end

-- Reprise à l'arrivée ou à la reconnexion : état courant et avancement de la transition en cours, sans saut brutal.
-- publishedId = Ski_Ambience. Si l'ambiance publiée diffère de la rotation (override serveur) : état direct (elapsed infini).
-- Renvoie { id, prevId (nil si aucune transition), elapsed, duration }.
function AmbienceCore.resume(cfg, publishedId: any, now: any)
	local t = finite(now, 0)
	local id, s = AmbienceCore.scheduleAt(cfg, t)
	if type(publishedId) == "string" and cfg.Presets[publishedId] and publishedId ~= id then
		return { id = publishedId, prevId = nil, elapsed = math.huge, duration = cfg.TransitionSeconds }
	end
	local prevId = AmbienceCore.scheduleAt(cfg, s - 0.001)
	local duration = AmbienceCore.transitionSeconds(cfg, prevId, id)
	local elapsed = math.max(t - s, 0)
	if prevId == id or elapsed >= duration then
		return { id = id, prevId = nil, elapsed = math.huge, duration = duration }
	end
	return { id = id, prevId = prevId, elapsed = elapsed, duration = duration }
end

return AmbienceCore
