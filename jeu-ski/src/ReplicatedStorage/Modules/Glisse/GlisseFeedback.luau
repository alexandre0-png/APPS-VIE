--!strict
-- GlisseFeedback : retours sensoriels PURS de la glisse, calés sur la vitesse et la carre (lot 3 du ressenti).
--   budget(PerfBudget, qualité, tactile)     -> plafonds de la qualité (appareil tactile : plafonné à GlisseMobileMax)
--   spray(fc, st, neige, skidMax)            -> intensité 0..1 de la gerbe : carre × vitesse, angle de dérapage × vitesse
--   rates(budget, gerbe, nuage)              -> débits des deux émetteurs, somme bornée par maxRate
--   burst(budget, n) / others(budget, liste) -> gerbe de réception bornée ; skieurs voisins gardés (les plus proches)
--   audio(fc, st, boucles, skidMax)          -> complète GlisseAudioMix : dérapage proportionnel à l'angle (des deux côtés),
--                                               crissement de carre plus aigu quand la carre est forte
--   limitLoops / allowOneShot                -> plafond de sons simultanés
--   haptic*                                  -> vibration : chocs (réception, chute) sur le grand moteur, texture (carre,
--                                               dérapage) sur le petit ; cadence d'ordres bornée
-- Complète GlisseAudioMix (volumes et hauteurs selon la vitesse) et GlisseEffects sans les remplacer. Cosmétique, local.
-- Réglages : Config/GlisseLink.feedback ; plafonds : Config/PerfBudget.Glisse. Tests : tests/glisse_feedback.luau.
local Feedback = {}

local function num(x: any): number
	return if type(x) == "number" and x == x and x ~= math.huge and x ~= -math.huge then x else 0
end

local function clamp(x: number, a: number, b: number): number
	return if x < a then a elseif x > b then b else x
end

function Feedback.budget(PerfBudget: any, quality: any, touch: boolean?): any
	local q = clamp(math.floor(num(tonumber(quality) or PerfBudget.GlisseDefault)), 1, 4)
	if q < 1 then
		q = PerfBudget.GlisseDefault
	end
	if touch then
		q = math.min(q, PerfBudget.GlisseMobileMax)
	end
	return PerfBudget.Glisse[q], q
end

local function skidFactor(st: any, skidMax: number): number
	return if skidMax > 0 then clamp(math.abs(num(st.skid)) / skidMax, 0, 1) else 0
end

-- Intensité de la gerbe (0..1). snowSpray : snowTypes.<neige>.spray.
function Feedback.spray(fc: any, st: any, snowSpray: number, skidMax: number): number
	if st == nil or st.grounded == false or st.crashed or st.grinding then
		return 0
	end
	local k = clamp(num(st.speed) / fc.sprayRefSpeed, 0, 1.5)
	local carve = fc.carveGain * clamp(math.abs(num(st.edge)), 0, 1)
	local skid = fc.skidGain * skidFactor(st, skidMax)
	local plow = if st.plowing then fc.plowGain else 0
	return clamp(num(snowSpray) * k * math.max(fc.idleGain, carve, skid, plow), 0, 1)
end

-- Débits (particules/s) des émetteurs du joueur local : réduits ensemble pour tenir sous budget.maxRate.
function Feedback.rates(budget: any, spray: number, powder: number): (number, number)
	spray, powder = math.max(0, num(spray)), math.max(0, num(powder))
	local total = spray + powder
	if total > budget.maxRate and total > 0 then
		local k = budget.maxRate / total
		return spray * k, powder * k
	end
	return spray, powder
end

function Feedback.burst(budget: any, count: number): number
	return math.floor(clamp(num(count), 0, budget.maxBurst))
end

-- cands : { { id, dist } } ; garde les plus proches dans la limite des émetteurs restants (2 sont au joueur local).
function Feedback.others(budget: any, cands: { any }): { [any]: boolean }
	local keep = {}
	local room = math.max(0, budget.maxEmitters - 2)
	table.sort(cands, function(a, b)
		return a.dist < b.dist
	end)
	for i = 1, math.min(room, #cands) do
		keep[cands[i].id] = true
	end
	return keep
end

-- Complète les boucles de GlisseAudioMix.loops (sur place).
function Feedback.audio(fc: any, st: any, loops: any, skidMax: number)
	if st == nil or st.grounded == false or st.crashed then
		return
	end
	local frac = clamp(num(st.speed) / fc.refSpeed, 0, 1)
	if (st.skidding or st.plowing) and loops.skid.volume > 0 then
		-- volume selon l'angle de dérapage, identique à gauche et à droite (l'angle est signé)
		loops.skid.volume = clamp(math.max(skidFactor(st, skidMax), 0.35) * (0.5 + 0.5 * frac), 0, 1)
	end
	if st.carving and not st.grinding then
		-- crissement : plus aigu quand la carre est forte et la vitesse élevée
		loops.carve.pitch += 0.15 * clamp(math.abs(num(st.edge)), 0, 1) * frac
	end
end

-- Ne garde que les `maxLoops` boucles les plus fortes (les autres sont mises à 0 ; le lissage de GlisseAudio fait le fondu).
function Feedback.limitLoops(budget: any, loops: any, names: { string })
	local order = {}
	for _, name in names do
		if loops[name].volume > 0 then
			table.insert(order, name)
		end
	end
	table.sort(order, function(a, b)
		return loops[a].volume > loops[b].volume
	end)
	for i = budget.maxLoops + 1, #order do
		loops[order[i]].volume = 0
	end
end

local PRIORITY = { crash = true, land = true, gateStart = true, gateSplit = true, gateFinish = true }

-- Son ponctuel autorisé ? playing : sons de glisse en cours (boucles comprises). Chocs et portes passent toujours.
function Feedback.allowOneShot(budget: any, playing: number, role: string): boolean
	return PRIORITY[role] == true or playing < budget.maxSounds
end

-- Vibration ---------------------------------------------------------------------------------------------------------------
function Feedback.newHaptic(): any
	return { large = 0, small = 0, sentLarge = 0, sentSmall = 0, clock = 0 }
end

-- Force d'un choc (0..1) : réception selon l'impact (studs/s), chute.
local function shockOf(hc: any, e: any): number
	if type(e) ~= "table" then
		return 0
	elseif e.type == "land" then
		return clamp((num(e.impact) - hc.landMin) * hc.landGain, 0, 1)
	elseif e.type == "crash" then
		return hc.crashLevel
	end
	return 0
end

-- Événement physique (land, crash) -> choc sur le grand moteur.
function Feedback.hapticEvent(mem: any, fc: any, e: any)
	mem.large = math.max(mem.large, shockOf(fc.haptic, e))
end

-- Téléphone (HapticEffect) : ce choc mérite-t-il un effet ? Chocs marqués seulement, au plus un par phoneGap secondes.
function Feedback.phoneShock(mem: any, fc: any, e: any, now: number): boolean
	local hc = fc.haptic
	if shockOf(hc, e) < hc.phoneMin or now - (mem.phoneAt or -math.huge) < hc.phoneGap then
		return false
	end
	mem.phoneAt = now
	return true
end

-- Avance la vibration : retourne (grand moteur, petit moteur) dans 0..1. enabled = false : tout à zéro.
function Feedback.haptic(mem: any, fc: any, st: any, skidMax: number, dt: number, enabled: boolean): (number, number)
	local hc = fc.haptic
	dt = clamp(num(dt), 0, 0.1)
	mem.large *= math.exp(-hc.decay * dt)
	if mem.large < 0.02 then
		mem.large = 0
	end
	local target = 0
	if st ~= nil and st.grounded ~= false and not st.crashed and num(st.speed) >= hc.carveMinSpeed then
		local k = clamp(num(st.speed) / fc.refSpeed, 0, 1)
		target = hc.carveGain * clamp(math.abs(num(st.edge)), 0, 1) * k + hc.skidGain * skidFactor(st, skidMax) * k
	end
	mem.small += (clamp(target, 0, hc.smallMax) - mem.small) * (1 - math.exp(-12 * dt))
	if mem.small < 0.01 then
		mem.small = 0
	end
	if not enabled then
		mem.large, mem.small = 0, 0
	end
	return clamp(mem.large, 0, 1), mem.small
end

-- Faut-il envoyer un ordre aux moteurs ? Au plus budget.hapticHz ordres par seconde, et seulement si la valeur a changé
-- (un retour à zéro est toujours envoyé à l'échéance suivante : jamais de moteur laissé en marche).
function Feedback.hapticDue(mem: any, budget: any, large: number, small: number, dt: number): boolean
	mem.clock += dt
	if mem.clock < 1 / budget.hapticHz then
		return false
	end
	if math.abs(large - mem.sentLarge) < 0.03 and math.abs(small - mem.sentSmall) < 0.03 and not ((large == 0 and mem.sentLarge ~= 0) or (small == 0 and mem.sentSmall ~= 0)) then
		return false
	end
	mem.clock = 0
	mem.sentLarge, mem.sentSmall = large, small
	return true
end

return Feedback
