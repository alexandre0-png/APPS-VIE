--!strict
-- Shared/UI/HintModel : file d'indices contextuels au premier usage d'une mécanique (freestyle, remontée, carte, course).
-- Pur : horloge et config injectées. Règles : un indice par id et par session (ou selon `seen` restauré), un seul à l'écran,
-- jamais pendant le tutoriel, jamais menu ouvert sauf indice `inMenu`, délai minimal entre deux indices, file bornée.

local HintModel = {}

export type Config = { ShowSeconds: number, MinGapSeconds: number, MaxQueue: number, Defs: { [string]: { key: string, icon: string?, inMenu: boolean? } } }
export type Model = {
	cfg: Config,
	seen: { [string]: boolean },
	queue: { string },
	current: string?,
	shownAt: number,
	lastEndedAt: number,
}

function HintModel.new(cfg: Config, seen: { [string]: boolean }?): Model
	local copy: { [string]: boolean } = {}
	if seen then
		for id, v in seen do
			if v == true and cfg.Defs[id] then
				copy[id] = true
			end
		end
	end
	return { cfg = cfg, seen = copy, queue = {}, current = nil, shownAt = -math.huge, lastEndedAt = -math.huge }
end

-- Signale la première utilisation d'une mécanique. Retourne true si l'indice est accepté (affiché maintenant ou en file).
function HintModel.trigger(m: Model, id: string): boolean
	if not m.cfg.Defs[id] or m.seen[id] or m.current == id then
		return false
	end
	if table.find(m.queue, id) then
		return false
	end
	if #m.queue >= m.cfg.MaxQueue then
		return false
	end
	table.insert(m.queue, id)
	return true
end

-- État du contexte : { tutorialActive, menuOpen }. Retourne l'id à afficher maintenant (et le marque vu) ou nil.
function HintModel.tick(m: Model, now: number, ctx: { tutorialActive: boolean, menuOpen: boolean }): string?
	-- fin de l'indice courant
	if m.current and now - m.shownAt >= m.cfg.ShowSeconds then
		m.current = nil
		m.lastEndedAt = now
	end
	if m.current or ctx.tutorialActive or now - m.lastEndedAt < m.cfg.MinGapSeconds then
		return nil
	end
	for i, id in m.queue do
		local def = m.cfg.Defs[id]
		if def and (def.inMenu == true or not ctx.menuOpen) then
			table.remove(m.queue, i)
			m.seen[id] = true
			m.current = id
			m.shownAt = now
			return id
		end
	end
	return nil
end

-- Ferme l'indice courant (tap du joueur).
function HintModel.dismiss(m: Model, now: number)
	if m.current then
		m.current = nil
		m.lastEndedAt = now
	end
end

function HintModel.hasSeen(m: Model, id: string): boolean
	return m.seen[id] == true
end

return HintModel
