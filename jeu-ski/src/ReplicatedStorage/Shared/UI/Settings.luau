-- Shared/UI/Settings : paramètres joueur (volumes, caméra, assistance, accessibilité, qualité). Pur, partagé client/serveur :
-- le serveur réutilise sanitize()/decode() pour valider ce que le client envoie (jamais de confiance au client).
-- La spécification (Config.UI.Settings) est injectée.

local Settings = {}

local function isFinite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function indexOf(list, value): number?
	for i, v in list do
		if v == value then
			return i
		end
	end
	return nil
end

-- Valeur valide pour `key`, sinon la valeur par défaut (ou `fallback`). Arrondit les curseurs au pas.
function Settings.sanitizeValue(cfg, key: string, value: any, fallback: any?): any
	local spec = cfg.Spec[key]
	if not spec then
		return nil
	end
	local default = if fallback ~= nil then fallback else spec.default
	if spec.kind == "slider" then
		if not isFinite(value) then
			return default
		end
		local clamped = math.clamp(value, spec.min, spec.max)
		local steps = math.floor((clamped - spec.min) / spec.step + 0.5)
		local v = math.clamp(spec.min + steps * spec.step, spec.min, spec.max)
		return math.floor(v * 1e6 + 0.5) / 1e6 -- écarte le bruit flottant (0.9500000000000001)
	elseif spec.kind == "toggle" then
		if type(value) == "boolean" then
			return value
		end
		return default
	elseif spec.kind == "choice" then
		if indexOf(spec.options, value) then
			return value
		end
		return default
	end
	return default
end

function Settings.defaults(cfg, platform: string?)
	local out = {}
	for key, spec in cfg.Spec do
		out[key] = spec.default
	end
	if platform and cfg.QualityDefaultByPlatform[platform] then
		out.graphics_quality = cfg.QualityDefaultByPlatform[platform]
	end
	return out
end

-- Valeurs complètes et valides à partir d'une table partielle ou corrompue.
function Settings.sanitize(cfg, raw: any, platform: string?)
	local out = Settings.defaults(cfg, platform)
	if type(raw) == "table" then
		for key in cfg.Spec do
			if raw[key] ~= nil then
				out[key] = Settings.sanitizeValue(cfg, key, raw[key], out[key])
			end
		end
	end
	return out
end

-- Modifie une valeur : retourne (nouvelles valeurs, valeur retenue). `current` n'est pas modifié.
function Settings.set(cfg, current, key: string, value: any)
	local spec = cfg.Spec[key]
	if not spec then
		return current, nil
	end
	local out = table.clone(current)
	local accepted = Settings.sanitizeValue(cfg, key, value, current[key])
	out[key] = accepted
	return out, accepted
end

-- Encodage numérique pour la remote SetSetting(key, number) : booléen 0/1, choix = indice (1..n), curseur = valeur.
function Settings.encode(cfg, key: string, value: any): number?
	local spec = cfg.Spec[key]
	if not spec then
		return nil
	end
	if spec.kind == "toggle" then
		return if value == true then 1 else 0
	elseif spec.kind == "choice" then
		return indexOf(spec.options, value)
	end
	return if isFinite(value) then value else nil
end

function Settings.decode(cfg, key: string, number: any): any
	local spec = cfg.Spec[key]
	if not spec or not isFinite(number) then
		return nil
	end
	if spec.kind == "toggle" then
		if number == 0 then
			return false
		elseif number == 1 then
			return true
		end
		return nil
	elseif spec.kind == "choice" then
		if number % 1 ~= 0 then
			return nil
		end
		return spec.options[number]
	end
	return Settings.sanitizeValue(cfg, key, number)
end

-- Pas d'un curseur pour une action « plus / moins » (manette, clavier).
function Settings.nudge(cfg, current, key: string, direction: number)
	local spec = cfg.Spec[key]
	if not spec or spec.kind ~= "slider" then
		return current, nil
	end
	return Settings.set(cfg, current, key, current[key] + spec.step * direction)
end

-- Choix suivant/précédent (cyclique) d'un réglage de type choice.
function Settings.cycle(cfg, current, key: string, direction: number)
	local spec = cfg.Spec[key]
	if not spec or spec.kind ~= "choice" then
		return current, nil
	end
	local i = indexOf(spec.options, current[key]) or 1
	local n = #spec.options
	local nextIndex = ((i - 1 + direction) % n) + 1
	return Settings.set(cfg, current, key, spec.options[nextIndex])
end

-- Facteur de particules effectif (qualité + « réduire les effets »).
function Settings.particleScale(uiCfg, values): number
	local q = uiCfg.Quality[values.graphics_quality] or uiCfg.Quality[3]
	local scale = q.particleScale
	if values.reduce_effects then
		scale *= uiCfg.ReduceEffectsParticleFactor
	end
	return scale
end

-- Effets de post-traitement autorisés (qualité + « réduire les effets »).
function Settings.postEffectsEnabled(uiCfg, values): boolean
	local q = uiCfg.Quality[values.graphics_quality] or uiCfg.Quality[3]
	return q.postEffects and not values.reduce_effects
end

return Settings
