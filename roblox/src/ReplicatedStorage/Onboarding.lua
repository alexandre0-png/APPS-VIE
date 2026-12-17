-- ModuleScript : ReplicatedStorage/Shared/Onboarding
-- TUTORIEL UNIFIÉ (v3, refonte « début de jeu sans friction » : 5 étapes au lieu de 7) : logique PURE (aucun service Roblox, aucun os.time : le SERVEUR passe `now`).
-- Usage : local O = Onboarding.new(Config.ONBOARDING)   (cfg facultative : les valeurs absentes ou invalides prennent Onboarding.DEFAULTS)
-- Séquence FIXE de 5 étapes, une seule action attendue par étape, chacune VALIDÉE TOUTE SEULE par un fait lu côté serveur (aucun bouton « J'ai compris ») :
--   1 harvest : « chiper un œuf »        : validée quand le profil compte au moins 1 œuf chipé (fait `stolen`)
--   2 egg     : « l'œuf à la base »      : validée quand le SERVEUR voit le joueur dans sa base (fait `near`)
--   3 hatch   : « éclosion »             : validée quand le profil a au moins 1 éclosion (fait `hatched`)
--   4 economy : « premières pièces »     : validée quand le revenu réellement versé atteint earnGoal pièces (événement `earn`)
--   5 arena   : « premier combat »       : validée quand le serveur démarre un combat de tour (événement `arena`)
-- Les anciennes étapes « Collection » (accusé client) et « maison niveau 2 » (trop longue) sont retirées : elles bloquaient les débutants.
-- Chaque étape est PASSABLE seule (`next`, bouton « Passer › » de la carte, un appui) ; le tutoriel entier se coupe avec `skip` (menu Plus).
-- Garde-fous : une étape ne se valide QUE par le type d'événement qui lui correspond, avec des valeurs numériques saines ; une étape reste affichée au moins minDwell
-- secondes ; le client n'envoie jamais de fait : seuls « Passer l'étape » (onbNext), « Arrêter » (onbSkip), « Rejouer » (onbReplay) existent côté client, et ils ne
-- font qu'avancer / terminer / rejouer le tutoriel (aucune récompense).
-- Après stepSeconds sans progrès, l'étape affiche son texte d'aide (jamais de validation automatique).
-- Champ de profil `onb` = { v, step, at, prog, skip, done } : step 1..5 = étape en cours, 6 = terminé ; at = début de l'étape (secondes, 0 = pas encore démarrée) ;
-- prog = pièces de revenu comptées pour l'étape 4 ; skip = passé par le joueur ; done = nombre de fois où la séquence a été menée à son terme ou passée.
-- Un tutoriel terminé ou passé ne repart QUE sur demande explicite du joueur (`replay`), jamais tout seul (rebirth compris : le serveur reporte `onb`).
-- Migration : `migrate(saved)` est idempotente. Profil sans `onb` : un profil neuf (0 éclosion et moins de legacyPlayedSeconds de jeu) démarre la séquence ;
-- tout autre profil existant est marqué terminé (legacy), SANS rien modifier d'autre. Un `onb` v1 (5 étapes) ou v2 (7 étapes) est converti par identifiant
-- d'étape (Collection et maison -> premières pièces), un `onb` v3 est seulement assaini, jamais réinitialisé.
-- Style : pas de `+=`, pas de `continue`, valeurs douteuses gardées par type avant toute comparaison.
local Onboarding = {}

Onboarding.VERSION = 3
Onboarding.TEXT_MAX = 52 -- caractères au plus par consigne : la carte d'objectif (196 px, 2 lignes) ne déborde jamais

Onboarding.DEFAULTS = {
	enabled = true,
	stepSeconds = 45, -- durée visée par étape : au-delà, le texte d'aide remplace le texte normal
	minDwell = 3, -- secondes minimales d'affichage d'une étape avant qu'elle puisse être validée (le texte est lu, pas d'enchaînement instantané)
	earnGoal = 10, -- étape 4 : pièces de revenu à voir tomber
	houseLevel = 2, -- (v2, gardé pour compatibilité de la configuration : plus d'étape « maison »)
	legacyPlayedSeconds = 120, -- profil sans `onb`, 0 éclosion et moins de temps de jeu que ça : considéré neuf
}

-- Étapes : kind = type d'événement accepté, text = consigne, hint = aide après stepSeconds, target = cible du guidage client (nest / home / arena).
-- `nest` = le nid libre le plus proche d'un domaine OUVERT (Gus) ; ex-`wild` (enclos sauvage, retiré le 2026-12-17 : seule la cible change, pas le
-- nombre ni l'ordre des étapes, donc un `onb` v3 sauvegardé reste valable tel quel).
-- `old` = identifiants équivalents des anciennes séquences (v1 et v2) pour la migration.
Onboarding.STEPS = {
	{ id = "harvest", kind = "tick", target = "nest", old = { "harvest" }, text = "🥚 Chipe un œuf : maintiens le bouton devant lui.", hint = "🌾 Suis le rayon jaune jusqu'aux champs de Gus." },
	{ id = "egg", kind = "tick", target = "home", old = { "egg", "gift" }, text = "🏠 Rapporte ton œuf dans ta base.", hint = "🏠 Suis le rayon jaune : ta base t'attend." },
	{ id = "hatch", kind = "tick", target = "home", old = { "hatch" }, text = "🐣 Ton œuf éclot : touche-le pour l'aider !", hint = "🐣 Reste près de ton œuf : il éclot bientôt." },
	{ id = "economy", kind = "earn", target = "home", old = { "economy", "income", "dex", "house" }, text = "🪙 Tes pets gagnent des pièces : bouge un peu.", hint = "💤 Les pièces tombent si tu es actif : bouge !" },
	{ id = "arena", kind = "arena", target = "arena", old = { "arena" }, text = "⚔️ Touche Combat dans le menu, lance l'étage 1.", hint = "⚔️ Bouton ⚔️ : choisis un pet puis Combattre." },
}

-- Lisibilité des messages d'aide (retour Studio : « le texte passe trop vite ») : durée d'affichage minimale d'un message = 1,5 s + 0,06 s par caractère,
-- plafonnée à 9 s. Le client affiche UN message à la fois (file d'attente) pendant au moins cette durée. Pur : testable hors de Roblox.
Onboarding.READ = { base = 1.5, perChar = 0.06, max = 9 }
function Onboarding.readSeconds(text)
	local n = 0
	if type(text) == "string" then
		n = utf8.len(text) or #text
	end
	local R = Onboarding.READ
	return math.min(R.max, R.base + R.perChar * n)
end

-- Mini-tutoriel du TOUT PREMIER combat (retour Studio : « Combattre » ne marchait pas sans équipe, aucun guide). 3 étapes affichées par BattleUi à l'ouverture
-- du sélecteur d'équipe, passables, jamais bloquantes ; vu une fois par profil (d.cine.fightTuto, action cineSeen « fightTuto »).
Onboarding.FIGHT_TUTO_ID = "fightTuto"
Onboarding.FIGHT_STEPS = {
	{ id = "pick", text = "1/3 · Choisis jusqu'à 3 pets pour ton équipe (touche-les dans la liste)." },
	{ id = "validate", text = "2/3 · Valide ton équipe." },
	{ id = "fight", text = "3/3 · Combattre ! Touche le bouton « ⚔️ Combattre »." },
}
-- Étape suivante du mini-tutoriel de combat : `step` (1..3), `teamSize` = pets choisis, `action` = "next" | "validate" | "fight" | "skip".
-- Retourne la nouvelle étape (4 = terminé). On ne valide pas une équipe vide ; « Passer » termine tout ; rien ne bloque le combat.
function Onboarding.fightStep(step, teamSize, action)
	local st = (type(step) == "number" and step == step and step >= 1 and step <= 3) and math.floor(step) or 1
	local n = (type(teamSize) == "number" and teamSize == teamSize) and teamSize or 0
	if action == "skip" or action == "fight" then
		return 4
	end
	if st == 1 and (action == "next" or action == "pick") and n >= 1 then
		return 2
	end
	if st <= 2 and action == "validate" and n >= 1 then
		return 3
	end
	return st
end

-- Accusés acceptés pour l'événement « seen » (liste blanche : id d'écran -> id d'étape qu'il valide). v3 : plus aucune étape n'attend un accusé client.
Onboarding.SEEN = {}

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

	-- Conversion d'un `onb` d'une ancienne séquence (v1 : 5 étapes, v2 : 7 étapes) vers la séquence v3 : l'étape en cours est retrouvée par identifiant (STEPS[i].old).
	-- Terminé reste terminé, passé reste passé ; une étape retirée (Collection, maison) devient « premières pièces » ; les faits déjà acquis valideront aussitôt.
	local OLD = {
		[1] = { "gift", "hatch", "income", "house", "arena" },
		[2] = { "harvest", "egg", "hatch", "dex", "house", "economy", "arena" },
	}
	function O.fromOld(old, ver)
		local list = OLD[ver] or OLD[1]
		local raw = O.sanitize(old)
		if not raw then
			return O.default()
		end
		local oldStep = int(old.step, 1, #list + 1, 1)
		if oldStep > #list then
			return finished(raw.done > 0 and raw.done or 1)
		end
		local want = list[oldStep]
		local idx = 1
		for i, st in ipairs(Onboarding.STEPS) do
			for _, id in ipairs(st.old) do
				if id == want then
					idx = i
				end
			end
		end
		local done = raw.done
		if ver ~= 2 then
			done = raw.skip and 1 or 0
		end
		return { v = Onboarding.VERSION, step = idx, at = raw.at, prog = idx == 4 and raw.prog or 0, skip = raw.skip, done = done }
	end
	O.fromV1 = function(old)
		return O.fromOld(old, 1)
	end

	-- Migration idempotente depuis un profil sauvegardé (nil ou table). Retourne le champ `onb` à poser ; ne touche à rien d'autre.
	function O.migrate(saved)
		if type(saved) == "table" and type(saved.onb) == "table" then
			if saved.onb.v == Onboarding.VERSION then
				return O.sanitize(saved.onb)
			end
			return O.fromOld(saved.onb, saved.onb.v == 2 and 2 or 1)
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

	-- « Passer › » : le joueur saute l'étape en cours (une seule), sans récompense. La dernière étape passée termine la séquence (done + 1).
	-- Retourne (avancé, info) : info = "step" | "done", ou "inactive".
	function O.next(st, now)
		if not O.active(st) then
			return false, "inactive"
		end
		st.step = int(st.step, 1, N, 1) + 1
		st.at = isnum(now) and now >= 0 and math.floor(now) or 0
		st.prog = 0
		if st.step > N then
			st.done = int(st.done, 0, 1000, 0) + 1
			return true, "done"
		end
		return true, "step"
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

	-- Événement serveur. kind : "tick" (arg = faits { near, hatched, stolen }), "earn" (arg = pièces versées), "seen" (arg = id d'écran de Onboarding.SEEN,
	-- facts = faits { hatched } lus côté serveur ; v3 : aucune étape ne l'attend), "arena" (arg ignoré).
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
