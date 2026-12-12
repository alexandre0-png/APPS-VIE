-- Canyon : geometrie des falaises laterales de la plaine de course (logique PURE, testable sous Lune ; decor v3).
-- Reference visuelle : plaine large bordee des deux cotes par des falaises en strates empilees, bord interieur sinueux en
-- gradins voxel, terrasse d'herbe au sommet ; gauche et droite non symetriques, largeur de plaine variable.
-- Repere piste (comme Segments) : le joueur court vers -Z ; dist = -Z (studs depuis le depart) ; side = -1 (gauche) / 1 (droite).
--
-- Garanties (verifiees par tests/canyon.luau) :
--   - le bord interieur |x| de chaque bloc reste dans [WallMin, WallMax] : toujours au-dela de FieldHalf + PlayerRadius
--     (le joueur, borne a +-FieldHalf par Rules.stepLateral, n'atteint jamais le mur) et des bornes des animaux
--     (Behaviour.bounds) ; aucune zone des couloirs n'est couverte, aucun coincement possible ;
--   - le profil est une fonction continue de la distance absolue (graine + cote) : aucun raccord entre segments ;
--   - les tranches d'un segment couvrent tout le segment, sans trou ni chevauchement ; meme graine => memes blocs.
local Segments
if script and script.Parent then
	Segments = require(script.Parent:WaitForChild("Segments"))
else
	Segments = require("./Segments")
end

local Canyon = {}

Canyon.CONFIG = {
	WallMin = 29, -- bord interieur le plus proche du centre (= FieldHalf 23 + 6 ; > FieldHalf + PlayerRadius + 2)
	WallMax = 32, -- bord interieur le plus recule
	Mid = 30.5, -- ecart moyen du bord interieur
	A1 = 1.0, -- grande ondulation (amplitude, studs) ...
	L1 = 60, -- ... et longueur caracteristique (longueur d'onde = 2 pi L1, ~377 studs)
	A2 = 0.5, -- petite ondulation
	L2 = 23, -- (~145 studs)
	HMid = 22, -- hauteur moyenne de la falaise
	HAmp = 6,
	HL = 41,
	HMin = 14,
	HMax = 30,
	Outer = 150, -- les blocs s'etendent jusqu'a |x| = Outer (le sommet herbeux couvre l'arriere-plan)
	Base = -0.6, -- pied des blocs, sous le sol de jeu (sol serveur : dessus a y = 0)
	Jitter = 2, -- decalage voxel du bord de chaque strate (vers l'exterieur seulement : jamais sous WallMin)
	SetbackMin = 3, -- recul d'une strate sur la precedente (gradins visibles d'en haut)
	SetbackVar = 3,
	TopStep = 1.4, -- la terrasse d'herbe depasse le sommet des strates de TopStep
	-- course scriptee (tutoriel) : mur transversal qui ferme la plaine apres l'arrivee
	CloseSetback = 6,
}

-- Par qualite : tranches par segment et par cote, strates (hors terrasse d'herbe).
Canyon.Quality = {
	High = { Slices = 6, Tiers = 3 },
	Low = { Slices = 3, Tiers = 2 },
}

local TAU = math.pi * 2

local function mixSeed(seed: number, a: number, b: number): number
	local s = math.floor(math.abs(seed)) % 2147483647
	return (s * 16807 + a * 7919 + b * 104729 + 17) % 2147483647
end

-- Phases deterministes d'un cote (gauche et droite differentes : falaises non symetriques).
function Canyon.phases(seed: number, side: number)
	local rng = Segments.newRng(mixSeed(seed, side > 0 and 2 or 1, 0))
	return rng:NextNumber() * TAU, rng:NextNumber() * TAU, rng:NextNumber() * TAU
end

-- Bord interieur |x| de la falaise a la distance dist (fonction continue, bornee a [WallMin, WallMax]).
function Canyon.edge(seed: number, side: number, dist: number): number
	local c = Canyon.CONFIG
	local p1, p2 = Canyon.phases(seed, side)
	local e = c.Mid + c.A1 * math.sin(dist / c.L1 + p1) + c.A2 * math.sin(dist / c.L2 + p2)
	return math.clamp(e, c.WallMin, c.WallMax)
end

-- Hauteur du sommet des strates (fonction continue, bornee a [HMin, HMax]).
function Canyon.height(seed: number, side: number, dist: number): number
	local c = Canyon.CONFIG
	local _, _, p3 = Canyon.phases(seed, side)
	local h = c.HMid + c.HAmp * math.sin(dist / c.HL + p3)
	return math.clamp(h, c.HMin, c.HMax)
end

-- Blocs des deux falaises d'un segment. Chaque bloc : { Side, Tier (1..Tiers, ou "Top" pour la terrasse d'herbe),
-- Slice, Inner (|x| du bord interieur), Outer (|x| du bord exterieur), D0, D1 (distances couvertes, D0 < D1), Top (y du
-- dessus), Bottom (y du dessous) }.
-- opts.CloseAt (optionnel) : distance a laquelle un mur transversal ferme la plaine (course de tutoriel) ; aucun bloc
-- lateral n'est pose au-dela (le mur transversal les remplace).
function Canyon.segmentBlocks(seed: number, index: number, cfg, quality: string?, opts)
	local c = Canyon.CONFIG
	local q = Canyon.Quality[quality or "High"] or Canyon.Quality.High
	local L = cfg.SegmentLength
	local start = index * L
	local closeAt = opts and opts.CloseAt
	local out = {}
	local per = L / q.Slices
	for _, side in ipairs({ -1, 1 }) do
		for j = 0, q.Slices - 1 do
			local d0, d1 = start + j * per, start + (j + 1) * per
			if closeAt and d0 >= closeAt then
				break
			end
			local mid = (d0 + d1) / 2
			local rng = Segments.newRng(mixSeed(seed, index * 64 + j, side > 0 and 7 or 3))
			local inner = Canyon.edge(seed, side, mid) + rng:NextNumber() * c.Jitter
			local h = Canyon.height(seed, side, mid)
			for t = 1, q.Tiers do
				local top
				if t == q.Tiers then
					top = h
				else
					top = h * t / q.Tiers + (rng:NextNumber() - 0.5) * 2
				end
				table.insert(out, {
					Side = side,
					Tier = t,
					Slice = j,
					Inner = inner,
					Outer = c.Outer,
					D0 = d0,
					D1 = d1,
					Top = top,
					Bottom = c.Base,
				})
				inner += c.SetbackMin + rng:NextNumber() * c.SetbackVar
			end
			-- terrasse d'herbe au sommet, en retrait de la derniere strate
			table.insert(out, {
				Side = side,
				Tier = "Top",
				Slice = j,
				Inner = inner,
				Outer = c.Outer,
				D0 = d0,
				D1 = d1,
				Top = h + c.TopStep,
				Bottom = c.Base,
			})
		end
	end
	return out
end

-- Mur transversal (course de tutoriel) : strates pleine largeur a partir de closeAt, en gradins vers l'avant.
-- Seulement dans le segment qui contient closeAt et les suivants ; meme format que segmentBlocks (Side = 0).
function Canyon.closingBlocks(seed: number, index: number, cfg, quality: string?, closeAt: number?)
	local c = Canyon.CONFIG
	local out = {}
	if not closeAt then
		return out
	end
	local q = Canyon.Quality[quality or "High"] or Canyon.Quality.High
	local L = cfg.SegmentLength
	local start, finish = index * L, (index + 1) * L
	if finish <= closeAt then
		return out
	end
	local h = Canyon.height(seed, 1, closeAt)
	local d = math.max(start, closeAt)
	for t = 1, q.Tiers + 1 do
		if d >= finish then
			break
		end
		local top = t <= q.Tiers and h * t / q.Tiers or h + c.TopStep
		table.insert(out, {
			Side = 0,
			Tier = t <= q.Tiers and t or "Top",
			Slice = 0,
			Inner = 0,
			Outer = c.Outer,
			D0 = d,
			D1 = finish,
			Top = top,
			Bottom = c.Base,
		})
		d += c.CloseSetback
	end
	return out
end

-- Bord interieur effectif (le plus proche du centre) des blocs d'un cote sur [d0, d1] : sert a placer le decor de la plaine.
function Canyon.innerOver(blocks, side: number, d0: number, d1: number): number
	local best = math.huge
	for _, b in ipairs(blocks) do
		if b.Side == side and b.D1 > d0 and b.D0 < d1 then
			best = math.min(best, b.Inner)
		elseif b.Side == 0 and b.D1 > d0 and b.D0 < d1 then
			best = 0 -- mur transversal : rien ne se pose la
		end
	end
	return best
end

return Canyon
