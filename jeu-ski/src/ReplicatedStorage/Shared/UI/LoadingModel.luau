--!strict
-- Shared/UI/LoadingModel : état pur de l'écran de chargement (progression pondérée et monotone, conditions de sortie, sortie forcée,
-- rotation des conseils, choix de la langue et de la palette). Aucun accès à Roblox : horloge et config injectées.

local LoadingModel = {}

export type Config = {
	MaxSeconds: number, -- images et profil
	WorldMaxSeconds: number, -- monde
	MinSeconds: number,
	Weights: { assets: number, world: number, profile: number },
	TipSeconds: number,
	DefaultAmbience: string,
	Palettes: { [string]: any },
}

export type Model = {
	cfg: Config,
	startedAt: number,
	assetsDone: number,
	assetsTotal: number,
	assetsFinished: boolean,
	worldLoaded: boolean,
	profileLoaded: boolean,
	shown: number, -- progression affichée (lissée, monotone)
	best: number, -- plus haute progression cible atteinte
}

function LoadingModel.new(cfg: Config, now: number): Model
	return {
		cfg = cfg,
		startedAt = now,
		assetsDone = 0,
		assetsTotal = 0,
		assetsFinished = false,
		worldLoaded = false,
		profileLoaded = false,
		shown = 0,
		best = 0,
	}
end

-- Assets critiques : total connu (>= 0), terminés <= total. Un total de 0 compte pour terminé.
function LoadingModel.setAssets(m: Model, done: number, total: number)
	m.assetsTotal = math.max(0, math.floor(total))
	m.assetsDone = math.clamp(math.floor(done), 0, m.assetsTotal)
end

function LoadingModel.finishAssets(m: Model)
	m.assetsFinished = true
	m.assetsDone = m.assetsTotal
end

function LoadingModel.setWorld(m: Model, loaded: boolean)
	m.worldLoaded = loaded
end

function LoadingModel.setProfile(m: Model, loaded: boolean)
	m.profileLoaded = loaded
end

local function assetsFraction(m: Model): number
	if m.assetsFinished or m.assetsTotal == 0 then
		return 1
	end
	return m.assetsDone / m.assetsTotal
end

-- Progression réelle cible 0..1 (jamais décroissante).
function LoadingModel.target(m: Model): number
	local w = m.cfg.Weights
	local value = w.assets * assetsFraction(m) + (if m.worldLoaded then w.world else 0) + (if m.profileLoaded then w.profile else 0)
	value = math.clamp(value, 0, 1)
	if value > m.best then
		m.best = value
	end
	return m.best
end

-- Progression affichée : rejoint la cible en douceur (vitesse en fraction par seconde), jamais en arrière, jamais au-delà de la cible.
function LoadingModel.step(m: Model, dt: number): number
	local target = LoadingModel.target(m)
	local speed = 1.5
	local advance = math.max(0, dt) * speed
	if m.shown < target then
		m.shown = math.min(target, m.shown + math.max(advance, (target - m.shown) * math.min(1, dt * 6)))
	end
	return m.shown
end

function LoadingModel.ready(m: Model): boolean
	return (m.assetsFinished or m.assetsTotal == 0) and m.worldLoaded and m.profileLoaded
end

-- Sortie : "ready" (tout est chargé et l'affichage minimal écoulé, barre pleine) ou "timeout" (sortie forcée), sinon nil.
-- Monde pas encore construit : on attend jusqu'à WorldMaxSeconds ; monde prêt : images et profil n'ont que MaxSeconds.
function LoadingModel.exitReason(m: Model, now: number): string?
	local elapsed = now - m.startedAt
	if elapsed >= (if m.worldLoaded then m.cfg.MaxSeconds else m.cfg.WorldMaxSeconds) then
		return "timeout"
	end
	if LoadingModel.ready(m) and elapsed >= m.cfg.MinSeconds and m.shown >= 0.999 then
		return "ready"
	end
	return nil
end

-- Phase affichée (clé de texte) : assets -> world -> profile -> ready. Au-delà de MaxSeconds, seul le monde retient encore l'écran.
function LoadingModel.phase(m: Model, now: number?): string
	if not m.worldLoaded and now and now - m.startedAt >= m.cfg.MaxSeconds then
		return "world"
	elseif not (m.assetsFinished or m.assetsTotal == 0) then
		return "assets"
	elseif not m.worldLoaded then
		return "world"
	elseif not m.profileLoaded then
		return "profile"
	end
	return "ready"
end

-- Indice du conseil à afficher (1..count) : tourne toutes les TipSeconds à partir d'un décalage aléatoire `offset` (0..count-1).
function LoadingModel.tipIndex(startedAt: number, now: number, tipSeconds: number, count: number, offset: number): number
	if count <= 0 then
		return 0
	end
	local steps = if tipSeconds > 0 then math.floor(math.max(0, now - startedAt) / tipSeconds) else 0
	return (steps + math.max(0, math.floor(offset))) % count + 1
end

-- Code de langue (parmi `languages`) d'un identifiant de locale Roblox ("fr-fr", "pt_BR", "DE") ; défaut sinon.
function LoadingModel.languageFromLocale(localeId: string?, languages: { string }, default: string): string
	if type(localeId) ~= "string" then
		return default
	end
	local code = string.lower(string.sub(localeId, 1, 2))
	for _, lang in languages do
		if lang == code then
			return lang
		end
	end
	return default
end

-- Palette de l'ambiance (repli sur l'ambiance par défaut ; nil si la config est vide).
function LoadingModel.palette(cfg: Config, ambienceId: any): any
	local id = if type(ambienceId) == "string" then ambienceId else cfg.DefaultAmbience
	return cfg.Palettes[id] or cfg.Palettes[cfg.DefaultAmbience]
end

return LoadingModel
