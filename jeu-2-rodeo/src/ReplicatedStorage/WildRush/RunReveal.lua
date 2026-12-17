-- RunReveal : voile de transition zoo / fin de course -> course (retours v95, R8 « il y a toujours une zone grise quand on
-- veut rejouer rapidement »). Logique PURE (Lune) ; le client (HubZoo) ne fait qu'appliquer.
-- Deux regles :
--   1. DEPART : au message RunStarted, la scene reste couverte jusqu'a ce que la NOUVELLE piste soit la (sol sous le
--      cavalier, monture) ; au plus MaxWait s, puis le voile s'efface quoi qu'il arrive (jamais d'attente infinie).
--   2. CHIEN DE GARDE : aucun voile plein ecran ne reste pose. Chaque pose du voile annonce sa duree maximale (Hold) ;
--      passe cette echeance, le voile est retire de force (et le client le journalise). Un nouveau voile remplace l'echeance.
-- Etats : "idle" (voile retire) -> "covered" (pose, echeance) -> "gate" (depart : attente de la piste) -> "idle".
local RunReveal = {}

RunReveal.MaxWait = 1.5 -- s : attente maximale de la piste au depart
RunReveal.MinCover = 0.1 -- s : voile minimal au depart (masque la coupure camera bateau / fin -> course)
RunReveal.CoverHold = 5 -- s : duree maximale d'un voile pose par la sequence du canon (WaitTimeout 4 s + marge)
RunReveal.FadeTime = 0.45 -- s : effacement du voile

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

function RunReveal.new()
	return { Phase = "idle", Since = 0, Deadline = math.huge, Forced = 0 }
end

-- Voile pose (sequence du canon, transition) jusqu'a now + hold au plus.
function RunReveal.cover(st, now: number, hold: number?)
	st.Phase = "covered"
	st.Since = finite(now) and now or 0
	st.Deadline = st.Since + (finite(hold) and math.max(hold :: number, 0) or RunReveal.CoverHold)
	return st
end

-- Depart de course (RunStarted) : couvert jusqu'a ce que la piste soit prete (ou MaxWait).
function RunReveal.gate(st, now: number)
	st.Phase = "gate"
	st.Since = finite(now) and now or 0
	st.Deadline = st.Since + RunReveal.MaxWait
	return st
end

-- Voile retire normalement (fondu termine, retour au zoo). now (facultatif) : debut de l'etat « idle » (voir settle).
function RunReveal.clear(st, now: number?)
	st.Phase, st.Deadline = "idle", math.huge
	st.IdleSince = finite(now) and now or nil
	return st
end

-- ETAT FINAL FORCE (retour v98 S3 « zone grise avant de relancer ») : voile retire (idle) mais encore partiellement
-- visible (alpha < 1, fondu annule par un tween plus recent ou jamais joue) depuis SettleAfter s : il faut le poser a 1.
-- Retourne true quand le client doit forcer BackgroundTransparency = 1. Sans date connue, la mesure demarre maintenant.
RunReveal.SettleAfter = 1.2 -- s : plus long que tout fondu normal (FadeTime 0,45 s, fondu du zoo 0,45 s)
function RunReveal.settle(st, now: number, alpha: number?): boolean
	if type(st) ~= "table" or st.Phase ~= "idle" or not finite(now) then
		return false
	end
	if not finite(alpha) or (alpha :: number) >= 1 then
		return false
	end
	if not finite(st.IdleSince) then
		st.IdleSince = now
		return false
	end
	return now - st.IdleSince >= RunReveal.SettleAfter
end

-- Decision a chaque image. ready : piste du nouveau run presente (sol sous le cavalier + monture).
-- Renvoie nil (rien a faire), "reveal" (depart : piste prete, effacer) ou "force" (echeance depassee : effacer et journaliser).
function RunReveal.step(st, now: number, ready: boolean?): string?
	if type(st) ~= "table" or st.Phase == "idle" or not finite(now) then
		return nil
	end
	if st.Phase == "gate" and ready == true and now - st.Since >= RunReveal.MinCover then
		RunReveal.clear(st, now)
		return "reveal"
	end
	if now >= st.Deadline then
		RunReveal.clear(st, now)
		st.Forced += 1
		return "force"
	end
	return nil
end

-- Sol de la piste sous un point (pur) : grounds = liste { cx, cz, hx, hz } (centre et demi-tailles en X/Z des pieces
-- « Ground » du dossier de piste du joueur), x, z = position du cavalier.
function RunReveal.groundUnder(grounds, x: number, z: number): boolean
	if not (finite(x) and finite(z)) or type(grounds) ~= "table" then
		return false
	end
	for _, g in ipairs(grounds) do
		if math.abs(x - g.cx) <= g.hx and math.abs(z - g.cz) <= g.hz then
			return true
		end
	end
	return false
end

return RunReveal
