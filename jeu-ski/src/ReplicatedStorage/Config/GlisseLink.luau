--!strict
-- Config/GlisseLink : réglages de la liaison animation <-> physique de la glisse (Modules/Glisse/GlisseAnimLink), des fondus entre
-- systèmes d'animation (Shared/AnimHandoff) et des retours sensoriels (Modules/Glisse/GlisseFeedback).
-- Cosmétique et local : rien ici n'est lu par la physique ni par le serveur. Budgets par qualité : Config/PerfBudget.Glisse.
-- Mesures hors ligne : tools/banc_anim.luau, docs/RESSENTI_GLISSE.md (lot 3). RIEN n'a été vu dans Studio.
local GlisseLink = {}

-- Inclinaison visuelle du corps (roulis de la racine) : suit l'inclinaison physique `s.bank`, lissée et à vitesse bornée, pour
-- qu'un changement d'état (début de dérapage, réception) ne fasse jamais sauter le corps d'une image à l'autre.
GlisseLink.body = {
	bankMax = 1.0, -- rad : borne de l'inclinaison visuelle (la physique borne à 1,2)
	bankRate = 14, -- 1/s : lissage exponentiel vers la cible
	bankSlew = 4.5, -- rad/s : vitesse maximale de l'inclinaison
	normalSlew = 8, -- rad/s : au sol, vitesse à laquelle la racine rejoint la normale du terrain (réception, cassure de pente)
	airSlew = 12, -- rad/s : en l'air, rattrapage de l'inclinaison physique (exact pendant un salto)
}

-- Angle des skis par rapport à la neige (roulis de carre autour de l'axe du ski, lacet du chasse-neige).
GlisseLink.skis = {
	edgeFollow = 0.8, -- part de l'inclinaison du corps reprise par la carre des skis
	edgeMax = math.rad(35),
	skidFlatten = 0.5, -- en dérapage complet, la carre est réduite de cette part (skis plus à plat)
	tuckFlatten = 0.4, -- en schuss, skis plus à plat
	plowEdge = math.rad(9), -- chasse-neige : chaque ski sur sa carre intérieure
	plowYaw = math.rad(4), -- chasse-neige : pointes rapprochées, en plus du clip ski_plow
	weightRate = 10, -- 1/s : lissage des poids (dérapage, chasse-neige, schuss)
	weightSlew = 6, -- 1/s : vitesse maximale d'un poids
	tiltSlew = 12, -- rad/s : vitesse maximale de tangage et de roulis d'un ski imposés par le terrain, par rapport au corps (bosses prises vite)
	slew = 4.5, -- rad/s : vitesse maximale de la carre d'un ski
}

-- Pieds sur la neige : cinématique inverse à deux os (Shared/AnimIK).
GlisseLink.ik = {
	weightIn = 0.06, -- s : montée du poids à la prise de contact (réception)
	weightOut = 0.12, -- s : descente au décollage, à la chute, sur un rail
	minReach = 0.3, -- part de la longueur de jambe : flexion maximale du genou (≈ 145°)
	maxReach = 0.995, -- part de la longueur de jambe : jamais d'hyper-extension
	pelvisMax = 0.8, -- studs : déplacement maximal du bassin (vers le bas : un pied n'atteint pas la neige ; vers le haut : genou à fond)
	airReach = 1.2, -- studs : en descente, à moins de cette hauteur de la neige, les jambes vont chercher le sol
	pelvisRelease = 2.5, -- studs/s : remontée du bassin
	liftFade = 0.15, -- s : fondu de la levée de pied gardée pendant la poussée (pas de patineur)
	liftDead = 0.04, -- studs : en dessous, un pied « levé » par le clip est considéré posé
	minNormalDot = 0.4, -- normale du sol · haut du corps : en dessous (mur, flanc de rocher, plan retourné), le pied n'y prend pas appui
	sinkMax = 1, -- studs : enfoncement de la racine sous la neige, en l'air, compensé par le bassin (la physique force la réception à 0,5)
	stepRelease = 8, -- studs/s : après la réception, vitesse à laquelle cette limite revient à maxStep
	airStep = 0.8, -- studs : en l'air, descente maximale du pied sous sa position du clip pour aller chercher la neige
	maxStep = 1.6, -- studs : écart vertical maximal entre le pied du clip et le sol suivi (au-delà : marche, falaise -> borné)
	-- skis : pièce de 6,2 studs soudée au pied par GlisseEquipment (0,4 stud en avant, 0,12 d'épaisseur)
	ski = { half = 3.1, fwd = 0.4, drop = 0.12 },
	-- planche : soudée à la racine ; les pieds se posent sur son dessus (0,18 au-dessus du point de contact)
	board = { half = 0, fwd = 0, drop = 0, top = 0.18 },
}

-- Saut : anticipation de la lèvre, réception, compression des bosses. Valeurs en studs de descente du bassin (les genoux plient
-- par cinématique inverse, les pieds restent sur la neige).
GlisseLink.jump = {
	lipMinSpeed = 12, -- studs/s : pas de recherche de lèvre en dessous
	lipSamples = 10, -- points de sol lus devant (un rayon chacun dans Roblox, plus 4 de bordure)
	lipStep = 0.05, -- s entre deux points
	lipAgree = 0.15, -- s : deux recherches consécutives doivent annoncer la même lèvre à cet écart près avant de fléchir
	lipEvery = 0.1, -- s : cadence de la recherche dans Roblox (10 Hz)
	lipWindow = 0.5, -- s avant la lèvre : début de la flexion
	lipPeak = 0.18, -- s avant la lèvre : flexion maximale, puis extension
	lipDrop = 0.45, -- studs : flexion maximale
	lipExtend = 0.15, -- studs : extension (bassin relevé) à la lèvre
	landGain = 0.022, -- studs de flexion par stud/s de vitesse d'impact (normale au sol)
	landMax = 0.75, -- studs
	landRelease = 1.6, -- studs/s : détente après la réception
	freq = 26, -- rad/s : ressort critique de la flexion (aucun à-coup, ~0,12 s pour s'établir)
}

-- Chute : le corps s'allonge dans le sens de la glissade, le roulé-boulé dépend de la vitesse.
GlisseLink.fall = {
	refSpeed = 50, -- studs/s : roulé-boulé à pleine amplitude
	yawMinSpeed = 2, -- studs/s de vitesse HORIZONTALE : en dessous, la direction n'est pas lisible, le lacet est gelé
	yawRate = 6, -- rad/s : vitesse d'alignement sur la direction de la vitesse
	rockPitch = 0.3, -- rad : amplitude du tangage à pleine intensité
	rockRoll = 0.6, -- rad
	tumbleRate = 0.08, -- rad de phase par stud parcouru
	lift = 1.4, -- studs : centre du corps au-dessus de la neige
}

-- Fondus entre systèmes d'animation (à pied, glisse, scène, emote). Durées en secondes ; "a>b", "*>b", "a>*" puis `default`.
GlisseLink.handoff = {
	default = 0.2,
	pairs = {
		["foot>glisse"] = 0.25,
		["glisse>foot"] = 0.3,
		["glisse>scene"] = 0.25,
		["scene>glisse"] = 0.3,
		["*>emote"] = 0.18,
		["emote>*"] = 0.22,
	},
	-- arbitrage : le système de priorité la plus haute écrit ; un système moins prioritaire est refusé tant que l'autre est actif
	priority = { foot = 1, glisse = 2, scene = 3, emote = 4 },
	activeFor = 0.1, -- s : un système qui n'a plus écrit depuis ce délai n'est plus actif
	staleAfter = 0.25, -- s : une pose plus ancienne n'est plus un point de départ valable (Animate a repris entre-temps)
}

-- Retours sensoriels (GlisseFeedback) : courbes ; les plafonds sont dans Config/PerfBudget.Glisse.
GlisseLink.feedback = {
	refSpeed = 100, -- studs/s : vitesse de référence (= audio.windRefSpeed)
	-- gerbe de carre : proportionnelle à carre × vitesse ; dérapage : angle de dérapage × vitesse
	carveGain = 0.75,
	skidGain = 1.0,
	plowGain = 0.4,
	idleGain = 0.08, -- glisse à plat
	sprayRefSpeed = 50,
	-- vibration (0..1 par moteur) : grand moteur = chocs, petit moteur = texture (carre, dérapage)
	haptic = {
		landGain = 1 / 45, -- par stud/s d'impact
		phoneMin = 0.3, -- téléphone : force de choc (0..1) à partir de laquelle un effet bref est joué
		phoneGap = 0.4, -- s entre deux effets
		landMin = 6, -- studs/s : en dessous, pas de vibration de réception
		crashLevel = 1.0,
		carveGain = 0.35, -- petit moteur à carre × vitesse = 1
		skidGain = 0.5,
		carveMinSpeed = 12,
		smallMax = 0.6, -- plafond du petit moteur (texture)
		decay = 9, -- 1/s : extinction des chocs (≈ 0,25 s pour une réception forte)
	},
}

return GlisseLink
