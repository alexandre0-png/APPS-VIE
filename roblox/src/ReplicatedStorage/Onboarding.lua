-- ModuleScript : ReplicatedStorage/Shared/Onboarding
-- TUTORIEL UNIFIÉ (v2, remplace la séquence en 5 étapes du lot 17 et les anciennes chaînes d'astuces Config.TUTORIAL / Config.nextHint côté HUD) : logique PURE
-- (aucun service Roblox, aucun os.time : le SERVEUR passe `now` en secondes).
-- Usage : local O = Onboarding.new(Config.ONBOARDING)   (cfg facultative : les valeurs absentes ou invalides prennent Onboarding.DEFAULTS)
-- Séquence FIXE de 7 étapes, une seule action attendue par étape :
--   1 harvest : « récolter / chiper »  : validée quand le profil compte au moins 1 œuf chipé (fait `stolen`)
--   2 egg     : « l'œuf à la base »    : validée quand le SERVEUR voit le joueur dans sa base (fait `near`)
--   3 hatch   : « éclosion »           : validée quand le profil a au moins 1 éclosion (fait `hatched`)
--   4 dex     : « inventaire / dex »   : validée par l'accusé « seen:dex » (le joueur a ouvert la Collection) ET au moins 1 éclosion côté serveur
--   5 house   : « maison et accueil des pets » : validée quand la maison atteint le niveau houseLevel (fait `level`, lu côté serveur)
--   6 economy : « économie »           : validée quand le revenu réellement versé atteint earnGoal pièces (événement `earn`)
--   7 arena   : « premier pet à l'arène » : validée quand le serveur démarre un combat de tour (événement `arena`)
-- Garde-fous : une étape ne se valide QUE par le type d'événement qui lui correspond (les autres sont ignorés), avec des valeurs numériques saines ; on ne saute jamais
-- d'étape ; une étape reste affichée au moins minDwell secondes ; le client n'envoie jamais de fait : seuls « Passer » (onbSkip), « Rejouer » (onbReplay) et l'accusé
-- d'ouverture de la Collection (onbSeen, liste blanche) existent côté client, et ils ne font qu'avancer / terminer / rejouer le tutoriel (aucune récompense).
-- Après stepSeconds sans progrès, l'étape affiche son texte d'aide (jamais de validation automatique).
-- Champ de profil `onb` = { v, step, at, prog, skip, done } : step 1..7 = étape en cours, 8 = terminé ; at = début de l'étape (secondes, 0 = pas encore démarrée) ;
-- prog = pièces de revenu comptées pour l'étape 6 ; skip = passé par le joueur ; done = nombre de fois où la séquence a été menée à son terme ou passée
-- (mémorisé par joueur). Un tutoriel terminé ou passé ne repart QUE sur demande explicite du joueur (`replay`, bouton « Rejouer le tutoriel »), jamais tout seul
-- (rebirth compris : le serveur reporte `onb`).
-- Migration : `migrate(saved)` est idempotente. Profil sans `onb` (v13 actuel) : un profil neuf (0 éclosion et moins de legacyPlayedSeconds de jeu) démarre la séquence ;
-- tout autre profil existant est marqué terminé (legacy), SANS rien modifier d'autre. Un `onb` v1 (5 étapes) est converti par identifiant d'étape, un `onb` v2 est
-- seulement assaini, jamais réinitialisé.
-- Style : pas de `+=`, pas de `continue`, valeurs douteuses gardées par type avant toute comparaison.
local Onboarding = {}

Onboarding.VERSION = 2

Onboarding.DEFAULTS = {
	enabled = true,
	stepSeconds = 45, -- durée visée par étape : au-delà, le texte d'aide remplace le texte normal
	minDwell = 3, -- secondes minimales d'affichage d'une étape avant qu'elle puisse être validée (le texte est lu, pas d'enchaînement instantané)
	earnGoal = 10, -- étape 3 : pièces de revenu à voir tomber
	houseLevel = 2, -- étape 4 : niveau de maison à atteindre
	legacyPlayedSeconds = 120, -- profil sans `onb`, 0 éclosion et moins de temps de jeu que ça : considéré neuf
}

-- Étapes : kind = type d'événement accepté, text = consigne, hint = aide après stepSeconds, target = cible de la flèche du client (home / arena / wild).
-- `v1` = identifiant de l'étape équivalente de l'ancienne séquence (migration).
Onboarding.STEPS = {
	{
		id = "harvest",
		kind = "tick",
		target = "wild",
		text = "🥚 Récolte : maintiens le bouton devant un œuf pour le chiper (évite le gardien 🐕).",
		hint = "🌿 L'enclos sauvage a des œufs sans gardien : approche d'un œuf et maintiens le bouton.",
	},
	{ id = "egg", kind = "tick", target = "home", v1 = "gift", text = "🏠 Rapporte ton œuf dans ta base : reste près de lui.", hint = "🏠 Retourne dans ta base : ton œuf t'y attend." },
	{ id = "hatch", kind = "tick", target = "home", v1 = "hatch", text = "🐣 Touche l'œuf pour l'aider à éclore : regarde ce que tu obtiens !", hint = "🐣 Patience : l'éclosion arrive dans quelques secondes." },
	{ id = "dex", kind = "seen", target = "home", text = "📖 Ouvre ta Collection (bouton Pets) pour voir ton nouveau pet.", hint = "📖 Touche « Pets » dans la barre du bas pour ouvrir la Collection." },
	{
		id = "house",
		kind = "tick",
		target = "home",
		v1 = "house",
		text = "🏠 Éclos d'autres œufs : tes pets s'installent dans ta maison et la font grandir.",
		hint = "🛒 Achète un œuf au marché et pose-le dans ta base.",
	},
	{
		id = "economy",
		kind = "earn",
		target = "home",
		v1 = "income",
		text = "🪙 Tes pets gagnent des pièces tout seuls : attends d'en voir tomber, puis dépense-les à la Boutique.",
		hint = "💤 Bouge un peu : les pièces ne tombent que si tu es actif.",
	},
	{
		id = "arena",
		kind = "arena",
		target = "arena",
		v1 = "arena",
		text = "⚔️ Envoie ton pet à l'Arène : choisis ton équipe puis lance l'étage 1.",
		hint = "⚔️ Va au portail de l'Arène, compose une équipe et lance l'étage 1.",
	},
}

-- Accusés acceptés pour l'événement « seen » (liste blanche : id d'écran -> id d'étape qu'il valide).
Onboarding.SEEN = { dex = "dex" }

local N = #Onboarding.STEPS
local MAX_TIME = 4e9
local MAX_PROG = 1e6

local function isnum(v)
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function int(v, lo, hi, def)
	if not isnum(v) then
		return def
	end
	v = math.floor(v)
	if v < lo then
		return lo
	elseif v > hi then
		return hi
	end
	return v
end

function Onboarding.new(cfgIn)
	local O = {}
	local cfg = {}
	local src = type(cfgIn) == "table" and cfgIn or {}
	local def = Onboarding.DEFAULTS
	cfg.enabled = src.enabled ~= false
	cfg.stepSeconds = isnum(src.stepSeconds) and src.stepSeconds > 0 and src.stepSeconds or def.stepSeconds
	cfg.minDwell = isnum(src.minDwell) and src.minDwell >= 0 and src.minDwell or def.minDwell
	cfg.earnGoal = isnum(src.earnGoal) and src.earnGoal > 0 and src.earnGoal or def.earnGoal
	cfg.houseLevel = isnum(src.houseLevel) and src.houseLevel >= 2 and math.floor(src.houseLevel) or def.houseLevel
	cfg.legacyPlayedSeconds = isnum(src.legacyPlayedSeconds) and src.legacyPlayedSeconds >= 0 and src.legacyPlayedSeconds or def.legacyPlayedSeconds
	O.cfg = cfg
	O.STEPS = Onboarding.STEPS
	O.TOTAL = N

	-- Séquence neuve : étape 1, pas encore démarrée (at = 0 : le premier appel avec `now` la démarre).
	function O.default()
		return { v = Onboarding.VERSION, step = 1, at = 0, prog = 0, skip = false, done = 0 }
	end

	-- Séquence terminée d'office (profil existant avant le lot 17 : jamais de tutoriel rejoué).
	local function finished(done)
		return { v = Onboarding.VERSION, step = N + 1, at = 0, prog = 0, skip = false, done = done or 0 }
	end

	-- Retourne une copie assainie ; ne modifie jamais `raw`. Une valeur absente ou corrompue prend la valeur neuve, jamais celle d'un autre champ.
	function O.sanitize(raw)
		if type(raw) ~= "table" then
			return nil
		end
		return {
			v = Onboarding.VERSION,
			step = int(raw.step, 1, N + 1, 1),
			at = int(raw.at, 0, MAX_TIME, 0),
			prog = isnum(raw.prog) and math.min(MAX_PROG, math.max(0, raw.prog)) or 0,
			skip = raw.skip == true,
			done = int(raw.done, 0, 1000, 0),
		}
	end

	-- Conversion d'un `onb` de l'ancienne séquence (v1 : gift, hatch, income, house, arena) vers la séquence unifiée : l'étape en cours est retrouvée par identifiant.
	-- Terminé reste terminé, passé reste passé ; une étape en cours est mappée (gift -> egg, income -> economy), les faits déjà acquis la valideront aussitôt.
	local V1 = { "gift", "hatch", "income", "house", "arena" }
	function O.fromV1(old)
		local raw = O.sanitize(old)
		if not raw then
			return O.default()
		end
		local oldStep = int(old.step, 1, 6, 1)
		if oldStep > #V1 then
			return finished(1)
		end
		local want = V1[oldStep]
		local idx = 1
		for i, st in ipairs(Onboarding.STEPS) do
			if st.v1 == want then
				idx = i
			end
		end
		return { v = Onboarding.VERSION, step = idx, at = raw.at, prog = raw.prog, skip = raw.skip, done = raw.skip and 1 or 0 }
	end

	-- Migration idempotente depuis un profil sauvegardé (nil ou table). Retourne le champ `onb` à poser ; ne touche à rien d'autre.
	function O.migrate(saved)
		if type(saved) == "table" and type(saved.onb) == "table" then
			if saved.onb.v == 2 then
				return O.sanitize(saved.onb)
			end
			return O.fromV1(saved.onb)
		end
		if type(saved) ~= "table" then
			return O.default()
		end
		local hatched = isnum(saved.hatched) and saved.hatched or 0
		local played = isnum(saved.played) and saved.played or 0
		if hatched <= 0 and played < cfg.legacyPlayedSeconds then
			return O.default()
		end
		return finished(1)
	end

	-- "active" | "skipped" | "done" (un état absent ou invalide compte pour "done" : on ne rejoue rien).
	function O.status(st)
		if type(st) ~= "table" or not isnum(st.step) then
			return "done"
		end
		if st.step > N then
			return "done"
		end
		if st.skip == true then
			return "skipped"
		end
		return "active"
	end

	function O.active(st)
		return cfg.enabled and O.status(st) == "active"
	end

	-- Reprise à la connexion : l'étape en cours repart de maintenant (aucun texte d'aide immédiat après une absence).
	function O.resume(st, now)
		if O.active(st) and isnum(now) and now >= 0 then
			st.at = math.floor(now)
		end
	end

	-- Le joueur passe le tutoriel : définitif. Retourne vrai si l'état a changé.
	function O.skip(st)
		if not O.active(st) then
			return false
		end
		st.skip = true
		st.done = int(st.done, 0, 1000, 0) + 1
		return true
	end

	-- Rejeu demandé par le joueur (bouton « Rejouer le tutoriel ») : seulement quand la séquence est terminée ou passée ; repart de l'étape 1, `done` est conservé.
	-- Retourne vrai si l'état a changé. `enabled = false` (interrupteur de Config) l'interdit.
	function O.replay(st)
		if not cfg.enabled or type(st) ~= "table" or O.status(st) == "active" then
			return false
		end
		st.step, st.at, st.prog, st.skip = 1, 0, 0, false
		st.done = int(st.done, 0, 1000, 0)
		return true
	end

	-- Vue pour le client (nil si rien à afficher).
	function O.view(st, now)
		if not O.active(st) then
			return nil
		end
		local step = Onboarding.STEPS[st.step]
		if not step then
			return nil
		end
		local stalled = isnum(now) and st.at > 0 and now - st.at > cfg.stepSeconds
		local goal = step.id == "economy" and cfg.earnGoal or 0
		return {
			index = st.step,
			total = N,
			id = step.id,
			text = stalled and step.hint or step.text,
			target = step.target,
			stalled = stalled == true,
			prog = goal > 0 and math.min(goal, math.floor(st.prog)) or 0,
			goal = goal,
			seconds = cfg.stepSeconds,
		}
	end

	-- Événement serveur. kind : "tick" (arg = faits { near, hatched, level, stolen }), "earn" (arg = pièces versées), "seen" (arg = id d'écran de Onboarding.SEEN,
	-- arg2 = faits { hatched } lus côté serveur), "arena" (arg ignoré).
	-- Retourne (avancé, info) : info = "step" | "done" si avancé, sinon la raison ("inactive", "wrong_step", "bad_arg", "bad_now", "dwell", "unmet").
	function O.event(st, kind, arg, now, facts)
		if not O.active(st) then
			return false, "inactive"
		end
		if not isnum(now) or now < 0 then
			return false, "bad_now"
		end
		now = math.floor(now)
		local step = Onboarding.STEPS[st.step]
		if not step or type(kind) ~= "string" or step.kind ~= kind then
			return false, "wrong_step"
		end
		if not isnum(st.at) or st.at <= 0 then
			st.at = now -- première observation : l'étape démarre maintenant
		end
		local met = false
		if kind == "tick" then
			if type(arg) ~= "table" then
				return false, "bad_arg"
			end
			if step.id == "harvest" then
				met = isnum(arg.stolen) and arg.stolen >= 1
			elseif step.id == "egg" then
				met = arg.near == true
			elseif step.id == "hatch" then
				met = isnum(arg.hatched) and arg.hatched >= 1
			elseif step.id == "house" then
				met = isnum(arg.level) and arg.level >= cfg.houseLevel
			end
		elseif kind == "seen" then
			if type(arg) ~= "string" or Onboarding.SEEN[arg] ~= step.id then
				return false, "bad_arg"
			end
			met = type(facts) == "table" and isnum(facts.hatched) and facts.hatched >= 1
		elseif kind == "earn" then
			if not isnum(arg) or arg <= 0 then
				return false, "bad_arg"
			end
			st.prog = math.min(cfg.earnGoal, (isnum(st.prog) and st.prog or 0) + arg)
			met = st.prog >= cfg.earnGoal
		else -- arena : le serveur n'appelle cet événement qu'après avoir accepté le combat
			met = true
		end
		if not met then
			return false, "unmet"
		end
		if now - st.at < cfg.minDwell then
			return false, "dwell"
		end
		st.step = st.step + 1
		st.at = now
		st.prog = 0
		if st.step > N then
			st.done = int(st.done, 0, 1000, 0) + 1
			return true, "done"
		end
		return true, "step"
	end

	return O
end

return Onboarding
