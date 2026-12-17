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

-- Orientation du corps par rapport à la trajectoire (planche : de profil). Même formule que
-- SnowboardController.bodyYaw (switch exclu) ; sert à construire une CFrame de HumanoidRootPart côté serveur.
function GlissePolicy.bodyYaw(cfg: any, discipline: any): number
	if discipline == "snowboard" then
		local d = cfg.disciplines.snowboard
		return -d.stance * (d.stanceSide or 1)
	end
	return 0
end

function GlissePolicy.spawnDiscipline(): string
	return "none"
end

-- Retour au départ ----------------------------------------------------------------------------------------------
-- net : GlisseConfig.net (restartAllowSeconds, restartCooldown, restartArriveRadius)

function GlissePolicy.newRestartState(): any
	return { nextAllowed = -math.huge, pending = nil :: any }
end

-- Contexte interdisant un retour au départ (raison) ou nil : seated (siège, remontée), onLift (attribut serveur),
-- inMatch (bataille), inCompetition (course ou concours, Competitions/Activity), noGlide (zone), onTrack == false (hors piste). GlisseServer renseigne TOUJOURS ces champs
-- (booléens, vérifié par tests/glisse_securite.luau) ; un champ absent n'est pas bloquant (appels de test).
function GlissePolicy.contextBlock(info: any): string?
	if info.seated then
		return "seated"
	elseif info.onLift then
		return "on_lift"
	elseif info.inMatch then
		return "in_match"
	elseif info.inCompetition then
		return "in_competition"
	elseif info.noGlide then
		return "no_glide_zone"
	elseif info.onTrack == false and not info.inVoid then
		return "off_track" -- chute dans le vide : secours accepté hors piste
	end
	return nil
end

-- Étape 1, réservation. info = { alive: boolean, discipline: string?, hasStart: boolean }.
-- Retour : ok, raison du refus, jeton. La fenêtre n'est PAS encore ouverte (échéance fixée par armRestart).
function GlissePolicy.requestRestart(st: any, now: number, info: any, net: any): (boolean, string?, number?)
	if type(now) ~= "number" or now ~= now or now == math.huge or now == -math.huge then
		return false, "invalid", nil
	end
	if not info.alive then
		return false, "dead", nil
	end
	if not GlissePolicy.isRiding(info.discipline) then
		return false, "not_riding", nil
	end
	if not info.hasStart then
		return false, "no_start", nil
	end
	local blocked = GlissePolicy.contextBlock(info)
	if blocked then
		return false, blocked, nil
	end
	if st.pending ~= nil then
		return false, "pending", nil -- jamais de prolongation d'une fenêtre ouverte
	end
	if now < st.nextAllowed then
		-- chute dans le vide : délai réduit (net.voidCooldown) mais jamais nul (pas de téléporteur en rafale)
		local last = st.lastReservedAt or -math.huge
		if not info.inVoid or now - last < net.voidCooldown then
			return false, "cooldown", nil
		end
	end
	st.token = (st.token or 0) + 1
	st.pending = { token = st.token, deadline = nil :: number?, reservedAt = now }
	st.nextAllowed = now + math.max(net.restartCooldown, net.restartAllowSeconds)
	st.lastReservedAt = now
	return true, nil, st.token
end

-- Étape 2, après le chargement de zone (qui suspend le serveur) : revérifie que la même demande est toujours en
-- cours et que le joueur est toujours le même personnage, vivant, en glisse ; puis fixe l'échéance.
-- info = { alive, discipline, sameCharacter }. Retour : ok, raison. En cas de refus la demande est annulée.
function GlissePolicy.armRestart(st: any, token: number, now: number, info: any, net: any): (boolean, string?)
	local p = st.pending
	if p == nil or p.token ~= token then
		return false, "cancelled"
	end
	local why = nil
	if type(now) == "number" and now - p.reservedAt > net.restartArmTimeout then
		why = "timeout" -- chargement trop long : le client a abandonné, on ne le déplace plus
	elseif not info.sameCharacter then
		why = "respawned"
	elseif not info.alive then
		why = "dead"
	elseif not GlissePolicy.isRiding(info.discipline) then
		why = "not_riding"
	elseif GlissePolicy.contextBlock(info) then
		why = GlissePolicy.contextBlock(info)
	elseif type(now) ~= "number" or now ~= now or now == math.huge or now == -math.huge then
		why = "invalid"
	end
	if why then
		st.pending = nil
		return false, why
	end
	p.deadline = now + net.restartAllowSeconds
	return true, nil
end

-- À appeler périodiquement. Retour : nil (rien en cours) | "waiting" | "arrived" | "missed".
-- distance = écart (studs) entre le joueur et le départ imposé. Une demande non armée ne peut pas être « missed ».
-- Actions serveur attendues : "arrived" -> fermer la fenêtre AntiExploit avec la position actuelle comme référence ;
-- "missed" -> replacer le personnage au départ côté serveur, référence = départ, signaler, PositionCorrected.
function GlissePolicy.checkArrival(st: any, now: number, distance: number, net: any): string?
	local p = st.pending
	if not p then
		return nil
	end
	if type(now) ~= "number" or now ~= now then
		st.pending = nil
		return "missed" -- horloge invalide : verdict terminal (recalage au départ)
	end
	if p.deadline == nil then
		-- jamais armée (chargement de zone bloqué) : abandon après restartArmTimeout, sans fenêtre ouverte
		if now - p.reservedAt >= net.restartArmTimeout then
			st.pending = nil
			return nil
		end
		return "waiting"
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

-- Le joueur meurt ou change de personnage : la demande en cours est abandonnée.
-- Un départ manqué n'est signalé à AntiExploit que s'il est franc (pas un simple retard réseau près du départ).
function GlissePolicy.missedIsSuspicious(distance: number, net: any): boolean
	return distance ~= distance or distance > net.restartArriveRadius * 3
end

-- Délai serveur entre deux récompenses d'une même activité (freestyle, descente) : empêche d'enchaîner des
-- sessions courtes pour farmer jetons, réputation et missions. paid : { [activité] = instant du dernier versement }.
-- Retour : ok, secondes restantes.
function GlissePolicy.rewardAllowed(paid: any, activity: string, now: number, cycleMinutes: number?, fraction: number): (boolean, number)
	if type(now) ~= "number" or now ~= now then
		return false, math.huge
	end
	local cycle = (if type(cycleMinutes) == "number" and cycleMinutes == cycleMinutes then cycleMinutes else 4) * 60 * fraction
	local last = paid[activity]
	if last == nil or now - last >= cycle then
		return true, 0
	end
	return false, cycle - (now - last)
end

function GlissePolicy.markRewarded(paid: any, activity: string, now: number)
	paid[activity] = now
end

function GlissePolicy.cancelRestart(st: any)
	st.pending = nil
end

return GlissePolicy
