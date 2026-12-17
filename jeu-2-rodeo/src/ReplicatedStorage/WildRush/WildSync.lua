-- WildSync : mouvement des animaux sauvages cote CLIENT a partir d'instantanes serveur (logique PURE, tests Lune).
-- Fluidite (C, retour v114 « rends le jeu plus fluide lors des courses ») : avant, le serveur deplacait chaque animal
-- sauvage par PivotTo a CHAQUE Heartbeat (60 Hz). Roblox replique ces pieces ancrees a ~20 Hz, sans interpolation : le
-- client voyait les animaux avancer par sauts (1 a 2 studs a 30 studs/s) a cote d'un cavalier lisse (RideSmooth), et
-- chaque animal coutait une mise a jour de CFrame (par piece pour un modele non articule) a chaque image serveur.
-- Maintenant : le serveur garde la simulation et l'AUTORITE (WildMotion, collisions et atterrissages par les donnees, jamais
-- par les pieces) mais ne deplace plus les modeles ; il publie un instantane (position + vitesse, 2 attributs Vector3) a
-- Rate Hz (plus tot si la vitesse change de plus de VelDelta : contournement d'obstacle, arret), et le client avance chaque
-- animal a la frequence d'image : extrapolation (vitesse) et correction douce vers l'instantane (Follow), saut net au-dela
-- de SnapDist (reapparition, segment recycle). Aucune regle ne lit la position affichee : elle n'est que visuelle.
local WildSync = {}

WildSync.Rate = 10 -- Hz : instantanes reguliers par animal
WildSync.MaxRate = 30 -- Hz : plafond, meme quand la vitesse change vite
WildSync.VelDelta = 2.5 -- studs/s : un changement de vitesse plus grand envoie un instantane avant l'heure
WildSync.SnapDist = 12 -- studs : au-dela, l'affichage saute (reapparition, segment recycle) au lieu de glisser
WildSync.MaxExtrap = 0.35 -- s : extrapolation maximale sans nouvel instantane (puis l'animal s'arrete en douceur)
WildSync.Follow = 10 -- 1/s : raideur de la correction vers la position extrapolee
WildSync.YawGain, WildSync.YawMax, WildSync.YawRate = 0.06, 0.6, 6 -- orientation = Track (vitesse laterale -> cap)
WildSync.Attr = { Pos = "WS", Vel = "WV" } -- attributs du modele (Vector3, repere MONDE)
WildSync.Tag = "WRWild" -- CollectionService : modeles d'animaux sauvages animes par le client
-- Estimation du cout reseau (octets par mise a jour, ordre de grandeur) : CFrame d'une piece ~ 30 o ; attribut Vector3
-- ~ 20 o (nom court + 12 o de valeur + reference). Utilisee par tests/fluidite.luau pour comparer avant / apres.
WildSync.BytesCFrame, WildSync.BytesAttr = 30, 20

-- SERVEUR -----------------------------------------------------------------------------------------------------------------

-- Faut-il envoyer un instantane ? last = { T, Vx, Vy, Vz } du dernier envoi (nil : jamais envoye).
function WildSync.due(last, now: number, vx: number, vy: number, vz: number): boolean
	if not last then
		return true
	end
	local dt = now - last.T
	if dt < 0 then
		return true -- horloge remise a zero (nouvelle course)
	end
	if dt < 1 / WildSync.MaxRate then
		return false
	end
	if dt >= 1 / WildSync.Rate then
		return true
	end
	local dx, dy, dz = vx - last.Vx, vy - last.Vy, vz - last.Vz
	return dx * dx + dy * dy + dz * dz > WildSync.VelDelta * WildSync.VelDelta
end

function WildSync.sent(last, now: number, vx: number, vy: number, vz: number)
	last = last or {}
	last.T, last.Vx, last.Vy, last.Vz = now, vx, vy, vz
	return last
end

-- CLIENT ------------------------------------------------------------------------------------------------------------------

function WildSync.newView()
	return { Has = false, Yaw = 0 }
end

-- Nouvel instantane (position x, y, z et vitesse vx, vy, vz, repere monde) recu a l'instant now.
function WildSync.observe(v, x: number, y: number, z: number, vx: number, vy: number, vz: number, now: number)
	if x ~= x or y ~= y or z ~= z then
		return
	end
	vx, vy, vz = (vx == vx) and vx or 0, (vy == vy) and vy or 0, (vz == vz) and vz or 0
	if not v.Has then
		v.Has = true
		v.Dx, v.Dy, v.Dz = x, y, z
	else
		local ex, ey, ez = x - v.Dx, y - v.Dy, z - v.Dz
		if ex * ex + ey * ey + ez * ez > WildSync.SnapDist * WildSync.SnapDist then
			v.Dx, v.Dy, v.Dz = x, y, z -- reapparition : saut net
		end
	end
	v.Sx, v.Sy, v.Sz, v.Vx, v.Vy, v.Vz, v.St = x, y, z, vx, vy, vz, now
end

-- Position affichee a l'instant now (dt : duree de l'image) : x, y, z, cap (yaw).
function WildSync.sample(v, now: number, dt: number): (number, number, number, number)
	if not v.Has then
		return 0, 0, 0, 0
	end
	dt = math.clamp(dt, 0, 0.1)
	local age = math.max(now - v.St, 0)
	local ext = math.min(age, WildSync.MaxExtrap)
	local tx, ty, tz = v.Sx + v.Vx * ext, v.Sy + v.Vy * ext, v.Sz + v.Vz * ext
	-- l'affichage avance a la vitesse de l'instantane (aucun retard en regime etabli), puis rattrape l'ecart en douceur
	if age < WildSync.MaxExtrap then
		v.Dx += v.Vx * dt
		v.Dy += v.Vy * dt
		v.Dz += v.Vz * dt
	end
	local k = 1 - math.exp(-dt * WildSync.Follow)
	v.Dx += (tx - v.Dx) * k
	v.Dy += (ty - v.Dy) * k
	v.Dz += (tz - v.Dz) * k
	local targetYaw = -math.clamp(v.Vx * WildSync.YawGain, -WildSync.YawMax, WildSync.YawMax)
	v.Yaw += (targetYaw - v.Yaw) * math.min(1, dt * WildSync.YawRate)
	return v.Dx, v.Dy, v.Dz, v.Yaw
end

-- Tangage d'un oiseau a partir de sa vitesse verticale (WildMotion : alt = base + FlyBob sin(w t), tangage FlyPitch cos(w t)).
function WildSync.pitchFromVy(vy: number, cfg): number
	local w = 2 * math.pi * (cfg.FlyBobHz or 0.6)
	local amp = (cfg.FlyBob or 0.8) * w
	if amp <= 0 or vy ~= vy then
		return 0
	end
	return math.clamp(vy / amp, -1, 1) * (cfg.FlyPitch or 0.12)
end

return WildSync
