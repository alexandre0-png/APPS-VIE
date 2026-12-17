-- AnimLod : niveaux de detail des animaux articules (AnimalAnimator), logique PURE (tests Lune : tests/animlod.luau).
-- Audit final E1 : la distance est mesuree depuis le CAVALIER (position du joueur), pas depuis la camera (~150 studs).
-- FLUIDITE (C, retour v114 « rends le jeu plus fluide lors des courses ») : budgets resserres. Avant : 90 / 120 / 160 studs,
-- 30 rigs animes, 16 a 60 Hz (8 sur mobile). Maintenant :
--   < NEAR (70) : 60 Hz dans la limite de maxFull (14 PC, 6 mobile) ; NEAR..MID (100) : 20 Hz ; MID..FAR (120) : 8 Hz, sans
--   ombre ; >= FAR (120) : pose figee, sans ombre (aucun rig anime au loin) ; HORS CHAMP (derriere la camera, hors ecran) :
--   fige ; au plus maxActive rigs animes (20 PC, 10 mobile), les plus proches d'abord.
-- Budget attendu d'un animal (coordination avec le lot « detail des modeles ») : <= 80 pieces et <= 3 500 triangles par
-- modele ; avec 30 sauvages en scene (Spawner : 6 x 5 emplacements) au plus 2 400 pieces / 105 000 triangles d'animaux,
-- dont au plus 20 (10 mobile) rigs dont on ecrit les articulations.
local AnimLod = {}

AnimLod.NEAR = 70 -- < NEAR : 60 Hz (dans la limite de maxFull rigs)
AnimLod.MID = 100 -- NEAR..MID : 20 Hz ; MID..FAR : 8 Hz, sans ombre
AnimLod.FAR = 120 -- >= FAR : pose figee, sans ombre
AnimLod.MaxActive = 20 -- modeles articules animes simultanement sur PC (les plus proches du cavalier)
AnimLod.MaxActiveMobile = 10
AnimLod.MaxFullDesktop = 14
AnimLod.MaxFullMobile = 6
AnimLod.Rates = { Full = 1 / 60, Mid = 1 / 20, Low = 1 / 8 }
-- budget par modele attendu du lot « detail des animaux » (verifie par tests/fluidite.luau sur les manifestes)
AnimLod.ModelParts = 80
AnimLod.ModelTris = 3500

function AnimLod.maxFull(mobile: boolean): number
	return mobile and AnimLod.MaxFullMobile or AnimLod.MaxFullDesktop
end

function AnimLod.maxActive(mobile: boolean): number
	return mobile and AnimLod.MaxActiveMobile or AnimLod.MaxActive
end

-- Point de reference : le cavalier (racine du personnage) ; a defaut le point vise par la camera, puis la camera.
function AnimLod.focus(rider: any, camFocus: any, camPos: any): any
	return rider or camFocus or camPos
end

-- Plan d'une passe : dists = { distance au cavalier de chaque rig } ; visible (optionnel) = { false si hors champ } ;
-- retour (meme ordre) : { Interval = secondes entre deux poses ou nil (fige), Shadow = ombre portee autorisee, Rank }.
function AnimLod.plan(dists: { number }, maxFull: number?, maxActive: number?, visible: { boolean }?)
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
	local animated = 0
	for rank, e in ipairs(order) do
		local entry = { Rank = rank, Interval = nil, Shadow = false }
		local seen = not visible or visible[e.i] ~= false
		if e.d < AnimLod.FAR and seen and animated < active then
			animated += 1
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
