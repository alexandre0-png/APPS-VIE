--!strict
-- Config/Arenas : arènes de bataille de neige (session Montagne). Format attendu par Compétitions (Config/Competitions.Battle.Arenas) :
-- { id, modes, spawns = { {X,Y,Z} }, teamSpawns = { [équipe] = { {X,Y,Z} } }, zones = { { id, pos = {X,Y,Z}, radius?, captureSeconds?, initialOwner? } } }.
-- Champs Montagne en plus : plateau (World.plains[arena.plain]), `walls` (abris de neige), symétrie gauche/droite (équité, testée).
-- Repère monde, studs. Arène posée sur le plateau `arene_neige` (3 800, 120, 3 600), reliée au village par `sentier_arene`.
local C = { x = 3800, y = 120, z = 3600 }

local function P(dx: number, dz: number): { X: number, Y: number, Z: number }
	return { X = C.x + dx, Y = C.y + 3, Z = C.z + dz }
end

-- Tableau PUR (liste d'arènes, aucune fonction) : Compétitions l'itère directement (`for _, a in cfg.Arenas`).
local Arenas = {
	{
		id = "arene_neige",
		name = "Arène de neige",
		nameKey = "arena.arene_neige.name",
		plain = "arene_neige",
		modes = { "ffa", "teams", "fort_capture", "koth" },

		-- Mêlée générale : 8 points répartis en anneau (réutilisés cycliquement au-delà de 8 joueurs).
		spawns = {
			P(-70, -50),
			P(0, -65),
			P(70, -50),
			P(92, 0),
			P(70, 50),
			P(0, 65),
			P(-70, 50),
			P(-92, 0),
		},
		-- Équipes : 1 = fort ouest, 2 = fort est (symétriques).
		teamSpawns = {
			[1] = { P(-92, -30), P(-92, -15), P(-92, 0), P(-92, 15), P(-92, 30), P(-80, 0) },
			[2] = { P(92, -30), P(92, -15), P(92, 0), P(92, 15), P(92, 30), P(80, 0) },
		},
		-- Zones de capture : forts (fort_capture) et colline centrale (koth ; contrôle instantané).
		zones = {
			{ id = "fort_ouest", pos = P(-85, 0), radius = 14, captureSeconds = 12, initialOwner = 1 },
			{ id = "fort_est", pos = P(85, 0), radius = 14, captureSeconds = 12, initialOwner = 2 },
			{ id = "colline", pos = P(0, 0), radius = 16, captureSeconds = 0 },
		},
		-- Abris de neige : { id, dx, dz, sx, sy, sz } (boîtes alignées). Disposition symétrique (miroir dx → -dx).
		walls = {
			-- fort ouest : mur du fond + façade percée
			{ id = "o_fond", dx = -104, dz = 0, sx = 4, sy = 6, sz = 76 },
			{ id = "o_face_n", dx = -66, dz = -30, sx = 4, sy = 5, sz = 26 },
			{ id = "o_face_s", dx = -66, dz = 30, sx = 4, sy = 5, sz = 26 },
			-- fort est
			{ id = "e_fond", dx = 104, dz = 0, sx = 4, sy = 6, sz = 76 },
			{ id = "e_face_n", dx = 66, dz = -30, sx = 4, sy = 5, sz = 26 },
			{ id = "e_face_s", dx = 66, dz = 30, sx = 4, sy = 5, sz = 26 },
			-- abris de la zone centrale
			{ id = "c_no", dx = -30, dz = -24, sx = 12, sy = 4, sz = 4 },
			{ id = "c_ne", dx = 30, dz = -24, sx = 12, sy = 4, sz = 4 },
			{ id = "c_so", dx = -30, dz = 24, sx = 12, sy = 4, sz = 4 },
			{ id = "c_se", dx = 30, dz = 24, sx = 12, sy = 4, sz = 4 },
			-- abris du milieu de terrain
			{ id = "m_n", dx = 0, dz = -48, sx = 4, sy = 4, sz = 14 },
			{ id = "m_s", dx = 0, dz = 48, sx = 4, sy = 4, sz = 14 },
		},
	},
}

return Arenas
