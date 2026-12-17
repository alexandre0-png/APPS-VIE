-- TrackChunks : POOL de blocs de piste (regle R13 ; logique PURE, Lune). La piste n'est pas une bande unique : chaque segment
-- de 150 studs est un BLOC tire dans ce pool par la graine de la course (meme graine => memes blocs), puis recycle par
-- l'anneau de segments (Track). Un bloc ne decrit que le STYLE de ses rangees d'obstacles (densite, amas, hauteur) :
-- le chemin libre (couloir garanti, MaxLaneShift) est tenu par le generateur d'un bloc a l'autre, donc le raccord est
-- toujours propre (aucun mur infranchissable a la jointure, aucune rangee coupee).
--   Block   : multiplicateur de la chance de bloquer un couloir (borne par MaxBlockChance) ;
--   Cluster : chance d'ajouter un petit obstacle (amas) a cote d'un obstacle de la rangee, dans le meme couloir ;
--   Tall    : chance qu'un obstacle soit un grand obstacle (termitiere, arbre : on ne le saute pas) plutot qu'un bas.
local TrackChunks = {}

TrackChunks.MaxBlockChance = 0.85
TrackChunks.RowJitter = 3 -- decalage en profondeur d'un obstacle autour de sa rangee (studs) : jamais une ligne droite
TrackChunks.LateralJitter = 1 -- decalage lateral dans son couloir (obstacle de 6 dans un couloir de 8)
TrackChunks.RowBand = 6 -- |o.Z - rangee| maxi (obstacle + amas) : verifie par Segments.validateChain
TrackChunks.StartClear = 30 -- zone de depart (studs) : aucune caisse ni obstacle (premiere rangee : FirstRowStart)
TrackChunks.Companion = { W = 2.5, D = 2.5, H = 2.5 } -- petit obstacle d'amas (bas, se saute)

TrackChunks.Pool = {
	{ Id = "Plaine", Block = 0.8, Cluster = 0.2, Tall = 0.45 },
	{ Id = "Bosquet", Block = 1.0, Cluster = 0.55, Tall = 0.6 },
	{ Id = "Termitieres", Block = 1.0, Cluster = 0.35, Tall = 0.7 },
	{ Id = "Eboulis", Block = 1.0, Cluster = 0.5, Tall = 0.3 },
	{ Id = "Clairiere", Block = 0.6, Cluster = 0.15, Tall = 0.4 },
	{ Id = "Defile", Block = 1.1, Cluster = 0.25, Tall = 0.5 },
}

-- Bloc du segment `index` : tire par un rng propre (graine de course + index), donc independant de l'ordre de generation.
function TrackChunks.pick(seed: number, index: number)
	local s = (math.floor(math.abs(seed)) % 2147483647) * 31 + index * 2654435761
	s = s % 2147483647
	-- melange (xorshift-like en arithmetique exacte)
	s = (s * 48271) % 2147483647
	s = (s * 48271) % 2147483647
	return TrackChunks.Pool[(s % #TrackChunks.Pool) + 1]
end

return TrackChunks
