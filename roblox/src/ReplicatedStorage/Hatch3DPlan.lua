-- ModuleScript : ReplicatedStorage/Shared/Hatch3DPlan   (éclosion 3D)
-- PLAN PUR de l'éclosion 3D (exécuté par StarterPlayerScripts/Hatch3D) : aucune dépendance, aucun service Roblox, déterministe (mêmes entrées -> même plan),
-- jamais d'erreur. Testé hors Roblox (tests/hatch3d.luau). Lua 5.x compatible (pas de +=, pas de continue).
--
-- Déroulé (temps en secondes depuis le début de l'éclosion) :
--   appear  : l'œuf de la rareté tombe sur le socle et rebondit
--   shake   : il tremble, de plus en plus fort (amplitude et durée croissent avec la rareté)
--   crack   : il se fige, s'éclaire, une fissure (petit choc)
--   split   : la coquille se sépare : Coquille_haut s'envole en tournant, Coquille_bas s'enfonce et s'efface, 6 Eclat partent en arc
--   reveal  : le pet apparaît à la place de l'œuf (sort du bas de la coquille en tournant) et joue Hatch (0,9 s) puis Happy
--   card    : nom + rareté en PETIT sous le pet ; le pet tourne doucement, grand et net, au centre ; fermeture seule à t.close
-- Retour Studio du 2026-12-13 : le PET est le héros (pas le côté épique). Tremblement <= 1,5 s, éclat court, aucune étincelle d'interface, aucun effet
-- au sol ; durée totale (fermeture comprise) : Rare ≈ 4 s, Épique 5 s, Légendaire et plus 5,5 à 6 s ; toujours passable d'un appui.
-- Passer (tap / clic / Espace / Entrée / bouton A) : Hatch3DPlan.skipTo. File (éclosions multiples / rapides) : Hatch3DPlan.queueMode, Hatch3DPlan.push.
local Hatch3DPlan = {}

Hatch3DPlan.SHARDS = 6
Hatch3DPlan.HATCH_SECONDS = 0.9 -- = PetAnim.HATCH_SECONDS
Hatch3DPlan.MAX_TOTAL = 6 -- secondes maximum avant la carte, toutes raretés (version complète)
Hatch3DPlan.MAX_QUEUE = 24 -- éclosions en attente au plus ; au-delà, les plus anciennes sont résumées sans animation
Hatch3DPlan.FAST_FROM = 2 -- dès 2 éclosions en attente : version courte
Hatch3DPlan.BURST_FROM = 6 -- dès 6 en attente : version éclair (pas de carte, enchaînement automatique)
Hatch3DPlan.SKIP_LOCK = 0.2 -- s : un tap juste après l'ouverture ne passe rien (évite qu'un double clic avale l'éclosion)
Hatch3DPlan.EGG_HEIGHT = 3 -- studs : hauteur de l'œuf dans la scène
Hatch3DPlan.PET_HEIGHT = 2.6 -- studs : hauteur du pet dans la scène (taille « Normal »)
Hatch3DPlan.AUTO_CONTINUE = { normal = 0, fast = 1.2, burst = 0.6 } -- s de carte avant d'enchaîner seul (normal : jusqu'à CLOSE[r])
-- Durée TOTALE de la version complète (fermeture automatique, secondes) par rareté : Commun / Peu commun 3, Rare 4, Épique 5, Légendaire 5,5, au-delà 6.
Hatch3DPlan.CLOSE = { 3, 3, 4, 5, 5.5, 6, 6, 6, 6, 6 }
Hatch3DPlan.SPIN = 0.55 -- rad/s : rotation douce du pet une fois sorti
Hatch3DPlan.PET_MARGIN = 1.35 -- cadrage du pet (1,35 = le pet occupe ~3/4 de la hauteur de l'écran)
Hatch3DPlan.HALO_FROM = 4 -- halo discret de la couleur de rareté dès Épique (rien en dessous)
-- Retours Studio 4 (2026-12-17) : RÉVÉLATION PROGRESSIVE des grandes raretés (Légendaire et au-delà, version complète seulement) : le pet sort en
-- silhouette sombre sur le fond de rareté, puis la lumière monte en SHOWCASE_SECONDS (0,5 s Légendaire -> 0,9 s Divin) avant la carte. Total avant la
-- carte : 2 à 5 s (testé). Passable comme le reste (skipTo saute à la carte : pet pleinement éclairé). Aucune instance en plus (éclairage du viewport).
Hatch3DPlan.SHOWCASE_FROM = 5
Hatch3DPlan.SHOWCASE_SECONDS = { 0.5, 0.9 } -- de SHOWCASE_FROM à 10

local function isNum(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function clampR(r)
	local rr = isNum(r) and math.floor(r) or 1
	if rr < 1 then
		rr = 1
	elseif rr > 10 then
		rr = 10
	end
	return rr
end

-- Générateur pseudo-aléatoire déterministe (LCG) : graine -> fonction qui rend un nombre dans [0, 1[.
local function rng(seed)
	local s = math.floor(math.abs(isNum(seed) and seed or 1)) % 2147483647
	if s == 0 then
		s = 1
	end
	return function()
		s = (s * 16807) % 2147483647
		return s / 2147483647
	end
end
Hatch3DPlan.rng = rng

-- Mode de la file selon le nombre d'éclosions EN ATTENTE derrière celle qui commence : "normal" | "fast" | "burst".
function Hatch3DPlan.queueMode(pending)
	local p = isNum(pending) and pending or 0
	if p >= Hatch3DPlan.BURST_FROM then
		return "burst"
	elseif p >= Hatch3DPlan.FAST_FROM then
		return "fast"
	end
	return "normal"
end

-- Classement d'une pièce du modèle d'éclosion (oeuf_rN_eclosion) d'après son nom : "top" | "bottom" | "shard" | "other". Insensible à la casse.
function Hatch3DPlan.partKind(name)
	if type(name) ~= "string" then
		return "other"
	end
	local n = string.lower(name)
	if string.find(n, "^coquille_haut") or string.find(n, "^coquillehaut") then
		return "top"
	elseif string.find(n, "^coquille_bas") or string.find(n, "^coquillebas") then
		return "bottom"
	elseif string.find(n, "^eclat") or string.find(n, "^éclat") then
		return "shard"
	end
	return "other"
end

-- PLAN d'une éclosion. r = rareté 1..10 ; opts = { mode = "normal"|"fast"|"burst", reduced = bool (mobile), seed = nombre }.
-- Retour : { r, mode, reduced, seed, t = { appear, shake, crack, split, reveal, happy, card }, d = { appear, shake, crack, split, rise },
--   shake = { amp, freq }, top = { up, side, spin, fade }, bottom = { sink, fade }, shards = { {dx, dz, up, dist, spin = {x,y,z}, delay}... },
--   camera = { fov, height, orbit, punch }, light = { flash }, sparks (nombre d'étincelles d'interface), autoContinue, skipLock, total }.
function Hatch3DPlan.plan(r, opts)
	opts = type(opts) == "table" and opts or {}
	r = clampR(r)
	local mode = (opts.mode == "fast" or opts.mode == "burst") and opts.mode or "normal"
	local reduced = opts.reduced == true
	local seed = isNum(opts.seed) and opts.seed or r * 7919
	local rand = rng(seed)
	local k = (r - 1) / 9 -- 0 (Commun) .. 1 (Divin)

	-- durées de base (version complète) : un œuf rare tremble plus longtemps (suspense), le total reste <= MAX_TOTAL avant la carte
	local dAppear, dShake, dCrack, dSplit, dRise = 0.35, 0.6 + 0.6 * k, 0.2, 0.45, 0.5 -- tremblement <= 1,2 s
	if mode == "fast" then
		dAppear, dShake, dCrack, dSplit, dRise = 0.25, 0.4 + 0.4 * k, 0.15, 0.4, 0.3
	elseif mode == "burst" then
		dAppear, dShake, dCrack, dSplit, dRise = 0.12, 0.25, 0.08, 0.3, 0.2
	end
	local t = {}
	t.appear = 0
	t.shake = dAppear
	t.crack = t.shake + dShake
	t.split = t.crack + dCrack
	t.reveal = t.split + 0.1 -- le pet sort dès que la coquille s'ouvre
	t.happy = t.reveal + Hatch3DPlan.HATCH_SECONDS
	t.card = t.reveal + dRise + (mode == "burst" and 0.15 or 0.25)
	local showcase = nil
	if mode == "normal" and r >= Hatch3DPlan.SHOWCASE_FROM then
		local S = Hatch3DPlan.SHOWCASE_SECONDS
		local dShow = S[1] + (S[2] - S[1]) * (r - Hatch3DPlan.SHOWCASE_FROM) / math.max(1, 10 - Hatch3DPlan.SHOWCASE_FROM)
		showcase = { from = t.reveal + dRise, d = dShow }
		t.card = t.card + dShow
	end
	if t.card > Hatch3DPlan.MAX_TOTAL then -- garde-fou (ne se produit pas avec les durées ci-dessus)
		t.card = Hatch3DPlan.MAX_TOTAL
	end
	-- fermeture automatique : version complète à CLOSE[r] (le pet reste au centre, il tourne) ; courte / éclair : quelques instants après la carte
	if mode == "normal" then
		t.close = math.max(t.card + 0.8, math.min(Hatch3DPlan.MAX_TOTAL, Hatch3DPlan.CLOSE[r]))
	else
		t.close = t.card + Hatch3DPlan.AUTO_CONTINUE[mode]
	end

	local plan = {
		r = r,
		mode = mode,
		reduced = reduced,
		seed = seed,
		t = t,
		d = { appear = dAppear, shake = dShake, crack = dCrack, split = dSplit, rise = dRise },
		shake = { amp = 0.06 + 0.16 * k, freq = 18 + 10 * k }, -- radians au maximum, oscillations par seconde (en fin de tremblement)
		top = { up = 2.6 + 1.6 * k, side = (rand() - 0.5) * 1.6, spin = (rand() < 0.5 and -1 or 1) * (2.5 + 2 * k), fade = 0.45 },
		bottom = { sink = 0.8, fade = 0.5 },
		shards = {},
		camera = { fov = 40, height = 0.22, orbit = 0, punch = 0, petMargin = Hatch3DPlan.PET_MARGIN }, -- caméra stable, pet cadré grand
		light = { flash = 0.2 + 0.15 * k }, -- éclat court et doux à la séparation
		spin = Hatch3DPlan.SPIN,
		halo = r >= Hatch3DPlan.HALO_FROM, -- halo discret (couleur de rareté) seulement aux raretés élevées
		fx = false, -- aucun effet livré à la séparation (éclat / poussière au sol) : le pet seul est mis en avant
		sparks = 0,
		autoContinue = Hatch3DPlan.AUTO_CONTINUE[mode],
		skipLock = Hatch3DPlan.SKIP_LOCK,
		showcase = showcase,
	}
	-- 6 éclats : directions réparties sur le cercle (léger désordre), arc balistique, rotation ; ils partent avec un petit décalage
	for i = 1, Hatch3DPlan.SHARDS do
		local a = (i - 1) / Hatch3DPlan.SHARDS * 2 * math.pi + (rand() - 0.5) * 0.6
		plan.shards[i] = {
			dx = math.cos(a),
			dz = math.sin(a),
			up = 2.2 + rand() * 1.6 + 1.2 * k,
			dist = 2.4 + rand() * 1.6 + 1.0 * k,
			spin = { (rand() - 0.5) * 14, (rand() - 0.5) * 14, (rand() - 0.5) * 14 },
			delay = rand() * 0.08,
		}
	end
	-- aucune étincelle d'interface (retour Studio : le pet seul) ; champ gardé à 0 pour le contrôleur
	plan.sparks = 0
	plan.total = t.close
	return plan
end

-- Amplitude du tremblement au temps t (s) : 0 hors de la phase shake ; croissance quadratique jusqu'à plan.shake.amp. Retour : (rx, rz, hop) de l'œuf.
function Hatch3DPlan.shakeAt(plan, t)
	if type(plan) ~= "table" or not isNum(t) then
		return 0, 0, 0
	end
	local t0, t1 = plan.t.shake, plan.t.crack
	if t < t0 or t >= t1 or t1 <= t0 then
		return 0, 0, 0
	end
	local a = (t - t0) / (t1 - t0)
	local amp = plan.shake.amp * a * a
	local w = plan.shake.freq * 2 * math.pi
	local rx = math.sin(t * w) * amp
	local rz = math.sin(t * w * 1.3 + 1.1) * amp * 1.2
	local hop = 0
	if a > 0.6 then -- petits sauts à la fin
		hop = math.abs(math.sin(t * 9)) * 0.12 * (a - 0.6) / 0.4
	end
	return rx, rz, hop
end

-- Hauteur de l'œuf à l'apparition (chute + rebond amorti) : 1 = posé. Retour : décalage vertical en multiples de la hauteur de l'œuf.
function Hatch3DPlan.appearY(plan, t)
	if type(plan) ~= "table" or not isNum(t) then
		return 0
	end
	local d = plan.d.appear
	if t >= d or d <= 0 then
		return 0
	end
	local a = math.max(0, t / d)
	if a < 0.6 then
		local u = a / 0.6
		return (1 - u * u) * 1.2 -- chute
	end
	local u = (a - 0.6) / 0.4
	return math.sin(u * math.pi) * 0.12 -- petit rebond
end

-- Position (dx, dy, dz) et progression (0..1) d'un éclat au temps t ; avant la séparation : (0, 0, 0, 0). Arc : montée puis retombée sous le socle.
function Hatch3DPlan.shardAt(plan, i, t)
	if type(plan) ~= "table" or type(plan.shards) ~= "table" or not plan.shards[i] or not isNum(t) then
		return 0, 0, 0, 0
	end
	local s = plan.shards[i]
	local start = plan.t.split + s.delay
	if t < start then
		return 0, 0, 0, 0
	end
	local a = math.min(1, (t - start) / math.max(0.05, plan.d.split + 0.35))
	local x = s.dx * s.dist * a
	local z = s.dz * s.dist * a
	local y = s.up * (a * 2 - a * a * 2.6) -- monte, culmine vers a = 0,38, puis redescend sous le point de départ
	return x, y, z, a
end

-- Coquille du haut au temps t : (dx, dy, rot, transparence). Elle saute, dérive de côté en tournant, puis s'efface.
function Hatch3DPlan.topAt(plan, t)
	if type(plan) ~= "table" or not isNum(t) or t < plan.t.split then
		return 0, 0, 0, 0
	end
	local a = math.min(1, (t - plan.t.split) / math.max(0.05, plan.d.split + 0.3))
	local e = 1 - (1 - a) * (1 - a)
	local fadeFrom = 1 - plan.top.fade
	local tr = a > fadeFrom and (a - fadeFrom) / plan.top.fade or 0
	if a >= 1 then
		tr = 1 -- exact en fin de course (arrondi flottant)
	end
	return plan.top.side * e, plan.top.up * (e * 1.4 - a * a * 0.6), plan.top.spin * e, math.min(1, tr)
end

-- Coquille du bas au temps t : (dy, transparence). Elle reste pendant la sortie du pet puis s'enfonce et s'efface.
function Hatch3DPlan.bottomAt(plan, t)
	if type(plan) ~= "table" or not isNum(t) then
		return 0, 0
	end
	local t0 = plan.t.reveal + plan.d.rise
	if t < t0 then
		return 0, 0
	end
	local a = math.min(1, (t - t0) / math.max(0.05, plan.bottom.fade))
	return -plan.bottom.sink * a, a
end

-- Sortie du pet au temps t : (dy en multiples de sa hauteur, rotation en radians, visible). Il monte du fond de la coquille en faisant un tour.
function Hatch3DPlan.petAt(plan, t)
	if type(plan) ~= "table" or not isNum(t) or t < plan.t.reveal then
		return -0.6, 0, false
	end
	local a = math.min(1, (t - plan.t.reveal) / math.max(0.05, plan.d.rise))
	local e = 1 - (1 - a) ^ 3
	local overshoot = math.sin(a * math.pi) * 0.25 -- saut au-dessus de la coquille
	return -0.6 * (1 - e) + overshoot, (1 - e) * 2 * math.pi, true
end

-- Distance de caméra pour cadrer un objet de hauteur h (studs) avec le champ vertical fov (degrés) et une marge (1.5 = l'objet occupe 1/1,5 de la hauteur).
function Hatch3DPlan.frameDistance(h, fov, margin)
	h = (isNum(h) and h > 0) and h or 3
	fov = (isNum(fov) and fov > 1 and fov < 179) and fov or 40
	margin = (isNum(margin) and margin > 0) and margin or 1.6
	return (h * margin / 2) / math.tan(math.rad(fov) / 2)
end

-- PASSER : temps vers lequel sauter quand le joueur tape au temps t. Avant la révélation -> la révélation (coquille déjà ouverte) ;
-- pendant la sortie -> la carte ; carte affichée -> "close" ; verrou SKIP_LOCK au tout début -> t (rien).
function Hatch3DPlan.skipTo(plan, t)
	if type(plan) ~= "table" or not isNum(t) then
		return "close"
	end
	if t < (plan.skipLock or 0) then
		return t
	end
	local eps = 1e-4 -- un saut précédent a pu s'arrêter un epsilon avant la cible (arrondi flottant)
	if t < plan.t.reveal - eps then
		return plan.t.reveal
	end
	if t < plan.t.card - eps then
		return plan.t.card
	end
	return "close"
end

-- Révélation progressive : niveau de lumière du pet au temps t (0 = silhouette, 1 = pleinement éclairé, adouci), ou nil si le plan n'en a pas
-- (raretés basses, versions courte et éclair). Avant la sortie du pet : 0 ; après la carte : 1.
function Hatch3DPlan.showcaseAt(plan, t)
	if type(plan) ~= "table" or type(plan.showcase) ~= "table" then
		return nil
	end
	if not isNum(t) then
		return 1
	end
	local sc = plan.showcase
	if t <= sc.from then
		return 0
	end
	local a = math.min(1, (t - sc.from) / math.max(0.05, sc.d))
	return a * a * (3 - 2 * a)
end

-- Rotation douce (radians) du pet après sa sortie : 0 jusqu'à la fin de la sortie, puis plan.spin rad/s.
function Hatch3DPlan.petSpinAt(plan, t)
	if type(plan) ~= "table" or not isNum(t) then
		return 0
	end
	local t0 = plan.t.reveal + plan.d.rise
	if t <= t0 then
		return 0
	end
	return (t - t0) * (isNum(plan.spin) and plan.spin or 0)
end

-- État de l'animation du pet au temps t (pour PetAnim) : nil avant la révélation, "Hatch" puis "Happy".
function Hatch3DPlan.petState(plan, t)
	if type(plan) ~= "table" or not isNum(t) or t < plan.t.reveal then
		return nil
	end
	if t < plan.t.happy then
		return "Hatch"
	end
	return "Happy"
end

-- FILE : ajoute un élément ; au-delà de MAX_QUEUE, les plus anciens sont retirés et rendus (à résumer sans animation). Retour : liste des retirés.
function Hatch3DPlan.push(queue, item, max)
	local dropped = {}
	if type(queue) ~= "table" then
		return dropped
	end
	queue[#queue + 1] = item
	local cap = (isNum(max) and max >= 1) and math.floor(max) or Hatch3DPlan.MAX_QUEUE
	while #queue > cap do
		dropped[#dropped + 1] = table.remove(queue, 1)
	end
	return dropped
end

-- Libellé du bouton de la carte selon le nombre d'éclosions restantes.
function Hatch3DPlan.continueLabel(pending)
	local p = isNum(pending) and math.floor(pending) or 0
	if p <= 0 then
		return "Continuer"
	end
	return "Suivant (" .. p .. ")"
end

-- Lot 19 : effets 3D livrés (ReplicatedStorage.FxModels) d'une éclosion. Rareté 1..10 -> éclat eclat_1..6 (plus de rayons aux raretés hautes ; secret -> 6),
-- poussière à la séparation, aura autour du pet révélé : Doré (mutation 2) -> aura_doree, Néon (3) -> aura_neon, Céleste (6) -> aura_celeste (lot 20), sinon aucune. Pur, jamais d'erreur.
Hatch3DPlan.FX_FADE = 0.9 -- s : durée de vie de l'éclat et de la poussière (grossissent puis s'effacent)
function Hatch3DPlan.fxKeys(r, secret, mut)
	local n = type(r) == "number" and r == r and math.floor(r) or 1
	local idx = math.max(1, math.min(6, math.ceil(n * 6 / 10)))
	if secret == true then
		idx = 6
	end
	local aura = nil
	if mut == 2 then
		aura = "aura_doree"
	elseif mut == 3 then
		aura = "aura_neon"
	elseif mut == 6 then
		aura = "aura_celeste" -- lot 20 : fx_aura_celeste (mutation Céleste)
	end
	return { burst = "eclat_" .. idx, dust = "poussiere_eclosion", aura = aura }
end
-- Échelle (1 -> 1,6) et transparence (0 -> 1) d'un effet éphémère `a` secondes après son apparition ; done = true après FX_FADE.
function Hatch3DPlan.fxAt(a)
	local k = type(a) == "number" and a == a and math.max(0, a / Hatch3DPlan.FX_FADE) or 1
	if k >= 1 then
		return 1.6, 1, true
	end
	local e = 1 - (1 - k) * (1 - k)
	return 1 + 0.6 * e, k * k, false
end

return Hatch3DPlan
