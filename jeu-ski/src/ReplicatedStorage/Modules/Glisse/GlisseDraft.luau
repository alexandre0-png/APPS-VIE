--!strict
-- GlisseDraft : aspiration (drafting) PURE, testée sous Lune. Derrière un autre coureur, dans un cône étroit et à
-- distance courte, la traînée de l'air est réduite (GlissePhysics, entrée `draft`). Effet léger et borné :
--   - jamais de poussée ni de dépassement du plafond de vitesse (world.maxSpeed, contrôlé par AntiExploit côté serveur) ;
--   - en course seulement (attribut de personnage cfg.draft.raceAttr, posé par Compétitions) ;
--   - les deux coureurs doivent aller vite (draft.minSpeed).
-- target(cfg, me, others) -> 0..1 ; me / others = { pos: Vector3, vel: Vector3 }.

local Draft = {}

local function clamp(x: number, a: number, b: number): number
	return if x < a then a elseif x > b then b else x
end

function Draft.target(cfg: any, me: any, others: { any }): number
	local dc = cfg.draft
	if me == nil or me.vel == nil or me.vel.Magnitude < dc.minSpeed then
		return 0
	end
	local best = 0
	for _, o in others do
		local v = o.vel
		local sp = if v then v.Magnitude else 0
		if sp >= dc.minSpeed and sp == sp then
			local u = v / sp -- direction du coureur de tête
			local r = me.pos - o.pos -- de lui vers moi
			local behind = -r:Dot(u) -- distance derrière lui, le long de sa trajectoire
			local d = r.Magnitude
			if behind >= dc.minRange and behind <= dc.range and d > 1e-6 and behind / d >= dc.coneCos then
				-- même sens de marche (pas d'aspiration en croisant un coureur)
				if me.vel:Dot(u) / me.vel.Magnitude >= dc.coneCos then
					local k = 1 - (behind - dc.minRange) / math.max(1e-3, dc.range - dc.minRange)
					best = math.max(best, clamp(0.4 + 0.6 * k, 0, 1))
				end
			end
		end
	end
	return best
end

-- Lissage : montée lente, retombée rapide.
function Draft.smooth(cfg: any, cur: number, target: number, dt: number): number
	local dc = cfg.draft
	local rate = if target > cur then dc.rise else dc.fall
	local step = rate * clamp(if dt == dt then dt else 0, 0, 0.1)
	if target > cur then
		return math.min(target, cur + step)
	end
	return math.max(target, cur - step)
end

return Draft
