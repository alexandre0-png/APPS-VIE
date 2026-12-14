--!strict
-- GlissePolicy : règles serveur de la glisse, en logique pure (testées sous Lune, tests/glisse_securite.luau).
-- 1. Groupes de collision : le skieur reste VISIBLE des requêtes spatiales par défaut (raycasts, overlaps, Touched)
--    et ne traverse pas le décor ; il ne heurte pas les autres skieurs.
-- 2. Discipline au spawn : « none » (marche, groupe Default). Le client demande ski/snowboard ensuite.
-- 3. Retour au départ : destination imposée par le serveur, pas de prolongation de fenêtre, délai minimal entre
--    deux demandes, refus si mort ou à pied, vérification d'arrivée à la fin de la fenêtre.

local GlissePolicy = {}

GlissePolicy.RIDER_GROUP = "GlisseRider"
GlissePolicy.DEFAULT_GROUP = "Default"

-- Paires explicites ; toute paire absente est collidable (comportement Roblox par défaut).
GlissePolicy.collisions = {
	{ "GlisseRider", "Default", true }, -- visible des raycasts/overlaps par défaut, ne passe pas à travers le sol
	{ "GlisseRider", "GlisseRider", false }, -- pas de bousculade physique entre skieurs
}

function GlissePolicy.collidable(a: string, b: string): boolean
	for _, pair in GlissePolicy.collisions do
		if (pair[1] == a and pair[2] == b) or (pair[1] == b and pair[2] == a) then
			return pair[3]
		end
	end
	return true
end

-- Une requête spatiale Roblox (RaycastParams, OverlapParams) utilise le groupe "Default" par défaut et ignore les
-- pièces d'un groupe non collidable avec lui.
function GlissePolicy.visibleToDefaultQueries(group: string): boolean
	return GlissePolicy.collidable(group, GlissePolicy.DEFAULT_GROUP)
end

function GlissePolicy.isRiding(discipline: any): boolean
	return discipline == "ski" or discipline == "snowboard"
end

function GlissePolicy.groupFor(discipline: any): string
	return if GlissePolicy.isRiding(discipline) then GlissePolicy.RIDER_GROUP else GlissePolicy.DEFAULT_GROUP
end

function GlissePolicy.spawnDiscipline(): string
	return "none"
end

-- Retour au départ ----------------------------------------------------------------------------------------------
-- net : GlisseConfig.net (restartAllowSeconds, restartCooldown, restartArriveRadius)

function GlissePolicy.newRestartState(): any
	return { nextAllowed = -math.huge, pending = nil :: any }
end

-- info = { alive: boolean, discipline: string?, hasStart: boolean }. Retour : ok, raison du refus.
function GlissePolicy.requestRestart(st: any, now: number, info: any, net: any): (boolean, string?)
	if type(now) ~= "number" or now ~= now then
		return false, "invalid"
	end
	if not info.alive then
		return false, "dead"
	end
	if not GlissePolicy.isRiding(info.discipline) then
		return false, "not_riding"
	end
	if not info.hasStart then
		return false, "no_start"
	end
	if st.pending ~= nil then
		return false, "pending" -- jamais de prolongation d'une fenêtre ouverte
	end
	if now < st.nextAllowed then
		return false, "cooldown"
	end
	st.pending = { deadline = now + net.restartAllowSeconds }
	st.nextAllowed = now + math.max(net.restartCooldown, net.restartAllowSeconds)
	return true, nil
end

-- À appeler périodiquement pendant la fenêtre. Retour : nil (rien en cours) | "waiting" | "arrived" | "missed".
-- distance = écart (studs) entre la position du joueur et le départ imposé.
function GlissePolicy.checkArrival(st: any, now: number, distance: number, net: any): string?
	local p = st.pending
	if not p then
		return nil
	end
	if distance == distance and distance <= net.restartArriveRadius then
		st.pending = nil
		return "arrived"
	end
	if now >= p.deadline then
		st.pending = nil
		return "missed"
	end
	return "waiting"
end

-- Le joueur meurt ou change de personnage : la demande en cours est abandonnée (pas de fenêtre résiduelle).
function GlissePolicy.cancelRestart(st: any)
	st.pending = nil
end

return GlissePolicy
