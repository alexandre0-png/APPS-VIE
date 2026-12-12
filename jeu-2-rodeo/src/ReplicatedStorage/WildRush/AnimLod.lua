-- AnimLod : niveaux de detail des animaux articules (AnimalAnimator), logique PURE (tests Lune : tests/animlod.luau).
-- Audit final E1 : la distance etait mesuree depuis la CAMERA, a ~150 studs du cavalier en portrait (CameraRig) : tout
-- animal a plus de ~5 studs devant le cavalier depassait le seuil de 140 et restait fige sur telephone. On mesure
-- maintenant depuis le CAVALIER (position du joueur), avec des seuils 90 / 160 studs et une cadence qui baisse avec la
-- distance. Budget (audit E6) : au plus MaxActive (30) modeles articules animes en meme temps, les plus proches d'abord ;
-- au-dela de MID (120) studs, ombre coupee et cadence minimale ; au-dela de FAR (160), pose figee et sans ombre.
local AnimLod = {}

AnimLod.NEAR = 90 -- < NEAR : 60 Hz (dans la limite de MaxFull rigs)
AnimLod.MID = 120 -- NEAR..MID : 20 Hz ; MID..FAR : 8 Hz, sans ombre
AnimLod.FAR = 160 -- >= FAR : pose figee, sans ombre
AnimLod.MaxActive = 30 -- modeles articules animes simultanement (les plus proches du cavalier)
AnimLod.MaxFullDesktop = 16
AnimLod.MaxFullMobile = 8
AnimLod.Rates = { Full = 1 / 60, Mid = 1 / 20, Low = 1 / 8 }

function AnimLod.maxFull(mobile: boolean): number
	return mobile and AnimLod.MaxFullMobile or AnimLod.MaxFullDesktop
end

-- Point de reference : le cavalier (racine du personnage) ; a defaut le point vise par la camera, puis la camera.
function AnimLod.focus(rider: any, camFocus: any, camPos: any): any
	return rider or camFocus or camPos
end

-- Plan d'une passe : dists = { distance au cavalier de chaque rig } ; retour (meme ordre) :
-- { Interval = secondes entre deux poses ou nil (fige), Shadow = ombre portee autorisee, Rank = rang par distance }.
function AnimLod.plan(dists: { number }, maxFull: number?, maxActive: number?)
	local order = {}
	for i, d in ipairs(dists) do
		local v = (type(d) == "number" and d == d) and d or math.huge
		table.insert(order, { i = i, d = v })
	end
	table.sort(order, function(a, b)
		if a.d == b.d then
			return a.i < b.i
		end
		return a.d < b.d
	end)
	local out = {}
	local full, cap, active = 0, maxFull or AnimLod.MaxFullDesktop, maxActive or AnimLod.MaxActive
	for rank, e in ipairs(order) do
		local entry = { Rank = rank, Interval = nil, Shadow = false }
		if e.d < AnimLod.FAR and rank <= active then
			if e.d < AnimLod.NEAR and full < cap then
				full += 1
				entry.Interval = AnimLod.Rates.Full
			elseif e.d < AnimLod.MID then
				entry.Interval = AnimLod.Rates.Mid
			else
				entry.Interval = AnimLod.Rates.Low
			end
		end
		entry.Shadow = e.d < AnimLod.MID
		out[e.i] = entry
	end
	return out
end

return AnimLod
