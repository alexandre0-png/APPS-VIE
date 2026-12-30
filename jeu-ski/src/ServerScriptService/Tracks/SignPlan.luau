--!strict
-- SignPlan : emplacement et contenu de la signalétique d'une piste. Module PUR (testé sous Lune).
-- Placement : à l'extérieur du ruban de piste (entre le bord de piste et la limite jouable), tournés vers l'amont (lisibles en descendant).
local SignPlan = {}

SignPlan.DIFFICULTY = {
	green = { label = "Verte", glyph = "●", labelKey = "difficulty.green" },
	blue = { label = "Bleue", glyph = "■", labelKey = "difficulty.blue" },
	red = { label = "Rouge", glyph = "◆", labelKey = "difficulty.red" },
	black = { label = "Noire", glyph = "◆◆", labelKey = "difficulty.black" },
	freeride = { label = "Freeride", glyph = "▲", labelKey = "difficulty.freeride" },
	snowpark = { label = "Snowpark", glyph = "★", labelKey = "difficulty.snowpark" },
}

-- Modèles Blender de panneaux de piste (Config/DecorAssets) ; aucun modèle pour le snowpark (repli procédural).
SignPlan.TRAIL_MODEL = {
	green = "Sign_Trail_Green",
	blue = "Sign_Trail_Blue",
	red = "Sign_Trail_Red",
	black = "Sign_Trail_Black",
	freeride = "Sign_Trail_Freeride",
}
-- Planche des modèles Sign_Trail_* mesurée sur les FBX (origine au sol, 4 × 8 × 1) : 3,58 de large, hauteur 3,09 à 6,07, symbole au-dessus.
-- La plaque de texte (pièce invisible portant les SurfaceGui, double face) est centrée sur la planche ; épaisseur 1,04 après remplacement
-- pour que le texte flotte 0,12 devant la planche quel que soit le sens d'import du modèle (à confirmer dans Studio).
SignPlan.PLATE = { width = 3.4, height = 2.7, centerY = 4.58, thickness = 1.04 }
-- Piquet Pole_Marker (5 pièces) : piquets de limite jouable posés côté client (Shared/PoleKit), un tous les LIMIT_POLE_SPACING studs.
SignPlan.POLE_MODEL = "Pole_Marker"

function SignPlan.trailModel(difficulty: string): string?
	return SignPlan.TRAIL_MODEL[difficulty]
end

local HAZARD_LABEL = {
	bump = { label = "Bosse", labelKey = "sign.bump" },
	tabletop = { label = "Saut", labelKey = "sign.jump" },
	deepSnow = { label = "Neige profonde", labelKey = "sign.deepSnow" },
	avalanche = { label = "Risque d'avalanche", labelKey = "sign.avalanche" },
	moguls = { label = "Bosses", labelKey = "sign.moguls" },
	rocks = { label = "Rochers", labelKey = "sign.rocks" },
}

export type Sign = {
	id: string,
	kind: string, -- "trail" | "finish" | "hazard" | "turn" | "limit"
	s: number,
	lateral: number,
	label: string,
	labelKey: string,
	glyph: string?,
	difficulty: string?,
}

local LEAD = 45 -- studs avant le danger
local TURN_MIN_ANGLE = 0.12 -- rad de changement de cap sur 24 studs (rayon <= 200 studs)
local TURN_SPACING = 110
local LIMIT_SPACING = 300

function SignPlan.forTrack(prep: any, TrackKit: any): { Sign }
	local track = prep.track
	local b = track.bounds
	local out: { Sign } = {}
	local offset = b.pisteHalfWidth + 3 -- juste hors du ruban
	local d = SignPlan.DIFFICULTY[track.difficulty]
	table.insert(out, {
		id = "start",
		kind = "trail",
		s = -6,
		lateral = -offset,
		label = track.name,
		labelKey = track.nameKey,
		glyph = d.glyph,
		difficulty = track.difficulty,
	})
	table.insert(out, {
		id = "finish",
		kind = "finish",
		s = prep.length + 6,
		lateral = -offset,
		label = "Arrivée",
		labelKey = "sign.finish",
	})

	if track.unmarked then
		-- itinéraire freeride : avertissement à l'entrée et sortie de secours à mi-parcours (retour sur une piste balisée)
		table.insert(out, { id = "entry_warning", kind = "hazard", s = 10, lateral = offset, label = "Hors-piste : non balisé, non damé", labelKey = "sign.freerideEntry" })
		table.insert(out, { id = "exit_sign", kind = "hazard", s = math.floor(prep.length * 0.5), lateral = -offset, label = "Sortie de secours →", labelKey = "sign.freerideExit" })
	end
	for _, f in ipairs(track.features) do
		local lo = if f.kind == "bump" then f.s - f.length / 2 else f.s
		local h = HAZARD_LABEL[f.kind]
		table.insert(out, {
			id = "hz_" .. f.id,
			kind = "hazard",
			s = math.max(lo - LEAD, 8),
			lateral = offset,
			label = h.label,
			labelKey = h.labelKey,
		})
	end
	for _, z in ipairs(track.zones) do
		local h = HAZARD_LABEL[z.kind]
		local side = if (z.lat0 + z.lat1) / 2 >= 0 then 1 else -1
		table.insert(out, {
			id = "hz_" .. z.id,
			kind = "hazard",
			s = math.max(z.s0 - LEAD, 8),
			lateral = side * offset,
			label = h.label,
			labelKey = h.labelKey,
		})
		-- Itinéraire freeride : une zone de neige profonde porte une avalanche de signalisation (visuelle) ; panneau d'avertissement en amont.
		if track.unmarked and z.kind == "deepSnow" then
			local av = HAZARD_LABEL.avalanche
			table.insert(out, {
				id = "av_" .. z.id,
				kind = "hazard",
				s = math.max(z.s0 - LEAD - 30, 8),
				lateral = -side * offset,
				label = av.label,
				labelKey = av.labelKey,
			})
		end
	end

	-- Virages marqués : flèche 30 studs avant le point de plus fort changement de cap.
	local lastTurn = -math.huge
	local s = 40.0
	while s < prep.length - 60 do
		local a = TrackKit.pointAt(prep, s)
		local c = TrackKit.pointAt(prep, s + 24)
		local cross = a.tx * c.tz - a.tz * c.tx
		local angle = math.asin(math.clamp(cross, -1, 1))
		if math.abs(angle) >= TURN_MIN_ANGLE and s - lastTurn >= TURN_SPACING then
			local right = angle > 0
			-- panneau côté extérieur du virage
			table.insert(out, {
				id = ("turn_%d"):format(s),
				kind = "turn",
				s = math.max(s - 30, 8),
				lateral = if right then -offset else offset,
				label = if right then "→" else "←",
				labelKey = if right then "sign.turnRight" else "sign.turnLeft",
			})
			lastTurn = s
		end
		s += 8
	end

	-- Limites de zone : rappel espacé, un bord sur deux. Les piquets de limite (Shared/PoleKit) marquent déjà le bord en continu ; un panneau
	-- tous les 150 studs de chaque côté couvrait la montagne de carrés orange.
	local ls, left = 60.0, true
	while ls < prep.length do
		table.insert(out, {
			id = ("limit%s_%d"):format(if left then "L" else "R", ls),
			kind = "limit",
			s = ls,
			lateral = if left then -b.playableHalfWidth else b.playableHalfWidth,
			label = "Limite de zone",
			labelKey = "sign.limit",
		})
		left = not left
		ls += LIMIT_SPACING
	end
	return out
end

-- Lampadaires d'une piste éclairée (track.lit) : un de chaque côté tous les `spacing` studs, juste hors du ruban de piste.
-- Alternés (gauche/droite décalés) pour éclairer toute la largeur ; hors aprons.
function SignPlan.lamps(prep: any, spacing: number): { { s: number, lateral: number } }
	local out = {}
	local offset = prep.track.bounds.pisteHalfWidth + 2
	local s = 20.0
	local left = true
	while s < prep.length - 10 do
		table.insert(out, { s = s, lateral = if left then -offset else offset })
		left = not left
		s += spacing / 2
	end
	return out
end

return SignPlan
