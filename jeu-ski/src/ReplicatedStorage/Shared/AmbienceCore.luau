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

function AmbienceCore.validate(cfg): { string }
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
			if type(p.clouds) ~= "boolean" then
				err("QualityProfiles[" .. q .. "].clouds : booléen attendu")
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
		limits = {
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

-- Rotation déterministe : l'ambiance ne dépend que de l'heure serveur (GetServerTimeNow ou os.time),
-- donc tous les serveurs et un serveur relancé montrent la même ambiance au même instant.
function AmbienceCore.scheduleAt(cfg, t: number): (string, number, number)
	local total = 0
	for _, step in cfg.Rotation do
		total += step.minutes * 60
	end
	if total <= 0 then
		return cfg.Default, t, math.huge
	end
	local cycleStart = t - (t % total)
	local acc = cycleStart
	for _, step in cfg.Rotation do
		local stop = acc + step.minutes * 60
		if t < stop then
			return step.id, acc, stop
		end
		acc = stop
	end
	local last = cfg.Rotation[#cfg.Rotation]
	return last.id, acc - last.minutes * 60, acc
end

return AmbienceCore
