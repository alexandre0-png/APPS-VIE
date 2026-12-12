-- ModuleScript : ServerScriptService/AntiTeleport
-- Règles PURES du contrôle de déplacement (aucun service Roblox) : appelées par fastTick (Main.server.lua, 4 fois par seconde) et testées par
-- tests/antitp.luau. Le serveur compare la position du joueur à celle du tick précédent :
--   - écart horizontal ou MONTÉE au-delà de la limite (vitesse autorisée x dt, avec marge) = anomalie ; trois anomalies rapprochées = recalage ;
--   - écart au-delà de HARD_MUL x la limite = téléportation : recalage IMMÉDIAT (dès la première), le tick ne compte ni dépôt ni vol.
-- Les descentes ne sont pas contrôlées (chutes, sauts depuis un toit : la gravité accélère sans plafond). Les téléportations voulues par le serveur
-- (retour base, portails, réapparition, Château, salon, sauvetage SpawnGuard, recul) posent s.noCheckUntil et/ou vident s.lastPos : jamais contrôlées.
local M = {}

M.MARGIN = 1.4 -- marge multiplicative sur la vitesse (latence, à-coups de réplication)
M.SLACK_H = 3 -- studs ajoutés à la limite horizontale
M.EXTRA_SPEED = 16 -- studs/s ajoutés à la vitesse de marche (élan, pentes)
M.JUMP_UP = 60 -- studs/s de montée tolérés (saut standard : 50) en plus de la vitesse de marche (escaliers, rampes)
M.SLACK_UP = 4 -- studs ajoutés à la limite verticale
M.HARD_MUL = 2 -- au-delà de HARD_MUL x la limite : téléportation, recalage immédiat
M.SOFT_LIMIT = 3 -- anomalies cumulées avant recalage
M.DECAY = 0.5 -- un tick normal retire DECAY anomalie (l'ancien code remettait tout à 0 : une anomalie sur deux n'était jamais corrigée)
M.ACTION_LOCK = 1.5 -- secondes après un recalage pendant lesquelles vols de nid ou de base sont refusés

-- Limites (studs) pour un tick de dt secondes à la vitesse de marche `walk` (studs/s, multiplicateurs de passe et de boost compris).
function M.limits(walk, dt)
	local h = (walk + M.EXTRA_SPEED) * dt * M.MARGIN + M.SLACK_H
	local up = (M.JUMP_UP + walk) * dt * M.MARGIN + M.SLACK_UP
	return h, up
end

-- flags = anomalies cumulées ; dx, dy, dz = déplacement depuis le tick précédent ; lenient = ancien comportement seul (banc de test : téléportations
-- de mise en place). Retourne (verdict, nouveaux flags) ; verdict = "ok" | "soft" (anomalie notée) | "snap" (recaler sur la position précédente).
function M.judge(flags, dx, dy, dz, walk, dt, lenient)
	flags = tonumber(flags) or 0
	if type(dx) ~= "number" or type(dy) ~= "number" or type(dz) ~= "number" or dx ~= dx or dy ~= dy or dz ~= dz then
		return "snap", 0 -- position invalide (NaN) : on recale
	end
	local limH, limUp = M.limits(tonumber(walk) or 16, tonumber(dt) or 0.25)
	local moved = math.sqrt(dx * dx + dz * dz)
	local up = dy
	if lenient then
		up = 0 -- ancien comportement : axe Y ignoré
	end
	local over = moved > limH or up > limUp
	if not over then
		if lenient then
			return "ok", 0
		end
		return "ok", math.max(0, flags - M.DECAY)
	end
	if not lenient and (moved > limH * M.HARD_MUL or up > limUp * M.HARD_MUL) then
		return "snap", 0
	end
	flags = flags + 1
	if flags >= M.SOFT_LIMIT then
		return "snap", 0
	end
	return "soft", flags
end

-- Château : une salle n'est comptée que si elle suit la plus avancée déjà atteinte (pas de saut de salle). Retourne le nouveau maxRoom.
function M.nextRoom(maxRoom, r)
	maxRoom = tonumber(maxRoom) or 1
	if type(r) == "number" and r > maxRoom and r <= maxRoom + 1 then
		return r
	end
	return maxRoom
end

return M
