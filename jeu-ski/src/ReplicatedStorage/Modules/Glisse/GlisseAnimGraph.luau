--!strict
-- GlisseAnimGraph : traduit l'état PHYSIQUE de la glisse (lecture seule) en état/paramètres du graphe d'animation.
-- Pur et testé (tests/animkit.luau) ; l'animation est cosmétique : aucune écriture dans la physique ni le serveur.
-- s : { speed, grounded, crashed, skidding, plowing, carving, grinding, tuck, bank, jumpCharge, flipRate, spin?, lastImpact }
local GlisseAnimGraph = {}

local function num(x: any): number
	if type(x) ~= "number" or x ~= x or x == math.huge or x == -math.huge then
		return 0
	end
	return x
end

function GlisseAnimGraph.new(): any
	return { state = "idle", landT = 0, crashT = 0, getupT = 0, wasCrashed = false, wasGrounded = true }
end

-- Retourne (état, params, événement?) ; `mem` est mis à jour. leanMax (rad) normalise bank vers -1..1 ; leanSign : voir AnimGraphs.
function GlisseAnimGraph.decide(mem: any, s: any, discipline: string, dt: number, leanMax: number, leanSign: number): (string, { [string]: number })
	local board = discipline == "snowboard"
	local speed = num(s.speed)
	local grounded = s.grounded ~= false
	local params: { [string]: number } = {}
	local bank = num(s.bank) * leanSign
	local lean = math.clamp(bank / math.max(leanMax, 0.01), -1, 1)
	if board then
		-- regular : lean > 0 = virage à gauche = carre de talons (GlisseAnimator inverse quand l'autre bout mène)
		params.toe = math.clamp(-lean, 0, 1)
		params.heel = math.clamp(lean, 0, 1)
	else
		params.lean = lean
	end
	params.tuck = math.clamp(num(s.tuck), 0, 1)

	mem.landT = math.max(0, mem.landT - dt)
	mem.getupT = math.max(0, mem.getupT - dt)
	if mem.wasCrashed and not s.crashed then
		mem.getupT = 2.2
	end
	if not mem.wasGrounded and grounded and not s.crashed then
		mem.landT = 0.55
	end
	mem.wasCrashed = s.crashed == true
	mem.wasGrounded = grounded

	local state
	if s.crashed then
		state = if speed > 6 then "crash" else "slide"
	elseif mem.getupT > 0 then
		state = "getup"
	elseif s.grinding then
		state = "grind"
	elseif not grounded then
		if math.abs(num(s.flipRate)) > 1 then
			state = "flip"
		elseif math.abs(num(s.spin)) > 0.3 then
			state = "spin"
		else
			state = "air"
		end
	elseif mem.landT > 0 then
		state = "land"
	elseif num(s.jumpCharge) > 0.05 then
		state = "prep"
	elseif s.plowing and not board then
		state = "plow"
	elseif s.skidding then
		state = "skid"
	elseif speed < 1.2 then
		state = "idle"
	elseif speed < 9 and not board and num(s.tuck) < 0.1 and not s.carving then
		state = "push"
	else
		state = "ride"
	end
	mem.state = state
	return state, params
end

return GlisseAnimGraph
