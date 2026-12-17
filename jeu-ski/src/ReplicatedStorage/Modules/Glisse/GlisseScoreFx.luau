--!strict
-- GlisseScoreFx : animation PURE des chiffres de score flottants (testée sous Lune). GlisseHud l'applique aux libellés.
--   tierOf(cfg, points)        -> palier 1..n (couleur, taille) selon les seuils de cfg.scoreFx.tiers
--   newPopup(cfg, points, now) -> popup { points, tier, born }
--   popupAt(cfg, p, now)       -> { rise (px), scale, alpha, done } : montée, rebond d'apparition, fondu final
--   comboText(...)             -> paramètres d'affichage du combo en cours (multiplicateur arrondi, valeur)
-- Aucun score n'est envoyé au serveur : ces chiffres illustrent le calcul local (mêmes règles que le serveur), le score
-- qui compte reste celui mesuré par FreestyleService (FreestyleResult).

local ScoreFx = {}

local function clamp(x: number, a: number, b: number): number
	return if x < a then a elseif x > b then b else x
end

local function finite(x: any): boolean
	return type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge
end

function ScoreFx.tierOf(cfg: any, points: any): number
	local tiers = cfg.scoreFx.tiers
	local v = if finite(points) then points else 0
	local tier = 1
	for i, t in tiers do
		if v >= t.min then
			tier = i
		end
	end
	return tier
end

function ScoreFx.newPopup(cfg: any, points: any, now: number): any
	local v = if finite(points) then math.max(0, math.floor(points + 0.5)) else 0
	return { points = v, tier = ScoreFx.tierOf(cfg, v), born = now }
end

-- Rebond amorti : dépasse 1 puis s'y stabilise (overshoot réglable), en `pop` secondes.
local function bounce(t: number, overshoot: number): number
	if t >= 1 then
		return 1
	end
	local s = 1 - (1 - t) ^ 3
	return s + math.sin(t * math.pi) * overshoot * (1 - t)
end

function ScoreFx.popupAt(cfg: any, p: any, now: number): any
	local fx = cfg.scoreFx
	local age = if finite(now) and finite(p.born) then math.max(0, now - p.born) else fx.life
	local tierScale = (fx.tiers[p.tier] or fx.tiers[1]).scale
	local pop = clamp(age / fx.pop, 0, 1)
	local scale = tierScale * (0.5 + 0.5 * bounce(pop, fx.overshoot))
	local rise = fx.rise * (1 - (1 - clamp(age / fx.life, 0, 1)) ^ 2)
	local alpha = 1
	local fadeStart = fx.life - fx.fade
	if age > fadeStart then
		alpha = clamp(1 - (age - fadeStart) / fx.fade, 0, 1)
	end
	return { rise = rise, scale = scale, alpha = alpha, done = age >= fx.life }
end

-- Combo en cours : nombre de figures, multiplicateur arrondi au centième, valeur ; nil s'il n'y a pas de combo.
function ScoreFx.comboText(count: any, mult: any, value: any): any?
	if not finite(count) or count < 1 or not finite(value) or value <= 0 then
		return nil
	end
	local m = if finite(mult) then math.floor(mult * 100 + 0.5) / 100 else 1
	local txt = string.format("%.2f", m)
	txt = string.gsub(txt, "0+$", "") -- « 1.50 » -> « 1.5 », « 2.00 » -> « 2. »
	txt = string.gsub(txt, "%.$", "") -- « 2. » -> « 2 »
	return { count = math.floor(count), mult = txt, value = math.floor(value + 0.5) }
end

return ScoreFx
