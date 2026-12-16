-- Capture : apprivoisement par MAINTIEN sur la monture (regle R21 ; logique PURE, Lune).
-- Monter un animal ne le capture pas : il faut RESTER dessus TameTime secondes (par espece, AnimalConfig.TameTime). Un cercle
-- de chargement autour de la monture (client : TameRing) montre la progression. Sauter / lacher, mourir ou changer de monture
-- avant la fin ANNULE. Une fois complete : « capture » (le serveur ajoute au zoo selon Progress/Dex). Aucune capture instantanee.
-- Boss (R22) : meme anneau, plus long (BossTime >= 8 s).
local Capture = {}

Capture.CONFIG = {
	MinTime = 2, -- s : plancher (aucune capture instantanee, meme avec une donnee fausse)
	MaxTime = 12,
	DefaultTime = 3,
	BossTime = 10, -- s : capture d'un boss (>= 8)
}

local function finite(v): boolean
	return type(v) == "number" and v == v and v > -math.huge and v < math.huge
end

-- Duree de capture d'une espece (s), bornee.
function Capture.tameTime(animal): number
	local t = type(animal) == "table" and animal.TameTime or nil
	if not finite(t) then
		t = Capture.CONFIG.DefaultTime
	end
	return math.clamp(t, Capture.CONFIG.MinTime, Capture.CONFIG.MaxTime)
end

-- Nouvelle capture en cours. info = { Species, Variant, Spec, Serial (identifiant de la monture), Boss? }.
function Capture.start(info, duration: number)
	local need = finite(duration) and duration or Capture.CONFIG.DefaultTime
	local floor = info and info.Boss and math.max(8, Capture.CONFIG.MinTime) or Capture.CONFIG.MinTime
	return {
		Species = info and info.Species,
		Variant = info and info.Variant,
		Spec = info and info.Spec,
		Serial = info and info.Serial,
		Boss = info and info.Boss == true,
		T = 0,
		Need = math.max(need, floor),
		State = "taming", -- taming | done | cancelled
		Reason = nil,
	}
end

function Capture.ratio(st): number
	if type(st) ~= "table" or not finite(st.T) or not finite(st.Need) or st.Need <= 0 then
		return 0
	end
	return math.clamp(st.T / st.Need, 0, 1)
end

-- Avance d'un pas. ctx = { Mounted (sur une monture, au sol), Serial (identifiant de la monture courante), Dead }.
-- Renvoie "done" (capture complete, une seule fois), "cancelled" (avec st.Reason) ou nil (en cours / deja termine).
function Capture.step(st, dt: number, ctx)
	if type(st) ~= "table" or st.State ~= "taming" then
		return nil
	end
	ctx = ctx or {}
	local reason = nil
	if ctx.Dead then
		reason = "death"
	elseif not ctx.Mounted then
		reason = "released"
	elseif ctx.Serial ~= st.Serial then
		reason = "switched"
	end
	if reason then
		st.State, st.Reason = "cancelled", reason
		return "cancelled"
	end
	if finite(dt) and dt > 0 then
		st.T += math.min(dt, 0.25)
	end
	if st.T >= st.Need then
		st.State = "done"
		return "done"
	end
	return nil
end

-- Annulation explicite (saut, mort, revive) : renvoie true si une capture en cours a ete annulee.
function Capture.cancel(st, reason: string): boolean
	if type(st) == "table" and st.State == "taming" then
		st.State, st.Reason = "cancelled", reason
		return true
	end
	return false
end

-- Cercle de capture DESSINE ? (decision v110) : pour une NOUVEAUTE = espece OU variante jamais capturee (une variante
-- compte comme une espece a part, comme dans le jeu d'origine) ; boss : toujours. Un animal deja possede (espece ET
-- variante) se monte sans cercle ; la regle serveur ne change pas (minuterie TameTime silencieuse : missions
-- « Capturer N », annulation au saut). data : message Mounted (New = variante jamais capturee, NewSpecies, calcules par
-- le serveur). owned (optionnel) : especes deja capturees cote client (NewBadge), repli si le serveur n'a pas envoye
-- New. Sans information : cercle dessine.
function Capture.showRing(data, owned): boolean
	if type(data) ~= "table" or data.Boss == true then
		return true
	end
	if data.New == true or data.NewSpecies == true then
		return true
	end
	if data.New == false then
		return false
	end
	if type(owned) == "table" and type(data.Animal) == "string" and owned[data.Animal] then
		return false
	end
	return true
end

-- Couleur du cercle selon la progression : rouge -> jaune -> vert (r, g, b 0-255).
function Capture.ringColor(ratio: number): (number, number, number)
	local u = math.clamp(finite(ratio) and ratio or 0, 0, 1)
	if u < 0.5 then
		local k = u / 0.5
		return 235, math.floor(70 + (200 - 70) * k), 50
	end
	local k = (u - 0.5) / 0.5
	return math.floor(235 - (235 - 80) * k), math.floor(200 + (215 - 200) * k), math.floor(50 + (90 - 50) * k)
end

return Capture
