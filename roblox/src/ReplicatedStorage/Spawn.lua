-- ModuleScript : ReplicatedStorage/Shared/Spawn
-- Décisions PURES du filet anti-chute et de la garantie de personnage (testées hors Roblox). Le module SpawnGuard les applique.
local Spawn = {}

-- Réglages par rôle. floorY : en dessous, le joueur est tombé hors du monde. half : demi-côté de la zone jouable (au-delà : hors zone).
-- freefallSpeed : vitesse verticale (studs/s, négative) au-delà de laquelle une chute au-dessus du sol est anormale.
Spawn.PRESETS = {
	-- pocketSeconds (VAGUE 1) : secondes passées dans une POCHE (sol sans sortie, MapGeo.enclosed) avant d'être ramené au dernier point sûr.
	game = { floorY = -25, half = 590, freefallSpeed = -160, freefallY = 40, noCharTimeout = 10, sky = 400, pocketSeconds = 3 },
	hub = { floorY = -25, half = 205, freefallSpeed = -160, freefallY = 40, noCharTimeout = 10, sky = 140 },
}

-- st = { hasChar, alive, waited, x, y, z, vy, enclosed, enclosedFor, inWater } ; waited = secondes sans personnage ; enclosed = dans une poche
-- (MapGeo.enclosed), enclosedFor = depuis combien de secondes. Retourne nil ou une raison :
-- "nochar" (aucun personnage depuis trop longtemps), "void" (sous le sol), "freefall" (chute libre), "outside" (hors de la zone), "sky" (trop haut),
-- "water" / "pocket" (VAGUE 1 : coincé dans une poche sans sortie, dans l'eau ou non, depuis au moins cfg.pocketSeconds).
function Spawn.rescueReason(st, cfg)
	if not st.hasChar then
		if (st.waited or 0) >= cfg.noCharTimeout then
			return "nochar"
		end
		return nil
	end
	if st.alive == false or st.y == nil then
		return nil
	end
	if st.y ~= st.y or (st.x or 0) ~= (st.x or 0) or (st.z or 0) ~= (st.z or 0) then
		return "void" -- NaN : position corrompue
	end
	if st.y < cfg.floorY then
		return "void"
	end
	if math.abs(st.x or 0) > cfg.half or math.abs(st.z or 0) > cfg.half then
		return "outside"
	end
	if st.y > cfg.sky then
		return "sky"
	end
	if (st.vy or 0) < cfg.freefallSpeed and st.y < cfg.freefallY then
		return "freefall"
	end
	if st.enclosed == true and type(cfg.pocketSeconds) == "number" and type(st.enclosedFor) == "number" and st.enclosedFor >= cfg.pocketSeconds then
		return st.inWater == true and "water" or "pocket"
	end
	return nil
end

-- VAGUE 1 : où replacer le joueur. "lastSafe" (dernier point sûr connu) pour une poche ou l'eau quand ce point existe, sinon "spawn" (point de départ).
function Spawn.rescueTarget(reason, hasLastSafe)
	if (reason == "pocket" or reason == "water") and hasLastSafe == true then
		return "lastSafe"
	end
	return "spawn"
end

-- VAGUE 1 : une position peut-elle devenir le « dernier point sûr » ? Vivant, posé (vitesse verticale faible), hors poche, hors de l'eau, aucune
-- raison de sauvetage. st : même table que rescueReason.
function Spawn.isSafeSpot(st, cfg)
	if not st.hasChar or st.alive == false or type(st.y) ~= "number" then
		return false
	end
	if st.enclosed == true or st.inWater == true then
		return false
	end
	if math.abs(st.vy or 0) > 2 then
		return false
	end
	return Spawn.rescueReason(st, cfg) == nil
end

-- Compteurs de sauvetages : une boucle de sauvetages (> maxPerMinute) est signalée pour ne pas masquer un vrai bug.
function Spawn.newTally()
	local t = { counts = {}, total = 0, times = {} }
	function t.add(kind, now)
		t.counts[kind] = (t.counts[kind] or 0) + 1
		t.total = t.total + 1
		t.times[#t.times + 1] = now
		while #t.times > 0 and now - t.times[1] > 60 do
			table.remove(t.times, 1)
		end
		return #t.times
	end
	return t
end

return Spawn
