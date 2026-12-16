--!strict
-- Shared/AmbienceCore : logique pure des ambiances (aucune API Roblox, testée sous Lune).
--  - validate(cfg) -> { erreurs } : champs connus, types, bornes, rotation, profils ;
--  - resolve(cfg, id, quality, reduceEffects) -> ambiance résolue (preset + profil qualité + accessibilité) ;
--  - blend(a, b, t) -> interpolation entre deux ambiances résolues (nombres et couleurs ; booléens basculent à mi-course) ;
--  - scheduleAt(cfg, t) -> id, début, fin de l'ambiance de la rotation à l'instant t (même résultat sur tous les serveurs).
local AmbienceCore = {}

local POST_GROUPS = { "bloom", "colorCorrection", "sunRays", "depthOfField" }
AmbienceCore.PostGroups = POST_GROUPS
local ALL_GROUPS = { "lighting", "atmosphere", "sky", "bloom", "colorCorrection", "sunRays", "depthOfField", "snow" }
AmbienceCore.Groups = ALL_GROUPS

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
	local total = 0
	for i, step in cfg.Rotation do
		if not cfg.Presets[step.id] then
			err("Rotation[" .. i .. "] : ambiance inconnue " .. tostring(step.id))
		end
		if type(step.minutes) ~= "number" or step.minutes <= 0 then
			err("Rotation[" .. i .. "] : durée invalide")
		else
			total += step.minutes
		end
	end
	if total <= 0 then
		err("Rotation vide")
	end
	for q = 1, 4 do
		local p = cfg.QualityProfiles[q]
		if not p then
			err("QualityProfiles[" .. q .. "] absent")
		else
			for group in p.post do
				if not table.find(POST_GROUPS, group) then
					err("QualityProfiles[" .. q .. "].post." .. tostring(group) .. " inconnu")
				end
			end
			for _, k in { "specular", "diffuse", "snowScale" } do
				local v = p[k]
				if type(v) ~= "number" or v < 0 or v > 1 then
					err("QualityProfiles[" .. q .. "]." .. k .. " hors 0..1")
				end
			end
		end
	end
	if type(cfg.TransitionSeconds) ~= "number" or cfg.TransitionSeconds < 0 then
		err("TransitionSeconds invalide")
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
function AmbienceCore.resolve(cfg, id: string?, quality: number?, reduceEffects: boolean?)
	local presetId = if id and cfg.Presets[id] then id else cfg.Default
	local preset = cfg.Presets[presetId]
	local profile = cfg.QualityProfiles[quality or 2] or cfg.QualityProfiles[2]
	local out = {
		id = presetId,
		lighting = copyGroup(preset.lighting),
		atmosphere = copyGroup(preset.atmosphere),
		sky = copyGroup(preset.sky),
		snow = copyGroup(preset.snow),
		post = {},
	}
	out.lighting.EnvironmentSpecularScale = clamp(cfg, "lighting", "EnvironmentSpecularScale", out.lighting.EnvironmentSpecularScale * profile.specular)
	out.lighting.EnvironmentDiffuseScale = clamp(cfg, "lighting", "EnvironmentDiffuseScale", out.lighting.EnvironmentDiffuseScale * profile.diffuse)
	local snowScale = profile.snowScale
	if reduceEffects then
		snowScale *= cfg.ReduceEffects.snowScale
	end
	out.snow.rate = math.floor(clamp(cfg, "snow", "rate", out.snow.rate * snowScale) + 0.5)
	for _, group in POST_GROUPS do
		local enabled = profile.post[group] == true and not (reduceEffects and cfg.ReduceEffects.disable[group])
		out.post[group] = { enabled = enabled, values = copyGroup(preset[group]) }
	end
	-- bornes appliquées à tout (défense en profondeur si un preset est édité sans relancer les tests)
	for _, group in { "lighting", "atmosphere", "sky", "snow" } do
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
		elseif k == "ClockTime" then
			out[k] = lerpClock(va, vb, t)
		else
			out[k] = lerpNumber(va, vb, t)
		end
	end
	return out
end

function AmbienceCore.blend(a, b, t: number)
	t = math.clamp(t, 0, 1)
	local out = {
		id = if t < 0.5 then a.id else b.id,
		lighting = blendGroup(a.lighting, b.lighting, t),
		atmosphere = blendGroup(a.atmosphere, b.atmosphere, t),
		sky = blendGroup(a.sky, b.sky, t),
		snow = blendGroup(a.snow, b.snow, t),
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
