local Missions = require("../src/ReplicatedStorage/WildRush/Missions")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DAY = 86400
local t0 = DAY * 20000 + 100
local function has(list: { string }, id: string)
	return table.find(list, id) ~= nil
end

-- progression + terminaison
local s = Missions.newState(t0)
local done = Missions.applyEvent(s, { type = "capture", animal = "Zebra", rarity = "Common" }, t0)
check("capture commune ne valide pas rare", s.progress.p_rare == nil)
Missions.applyEvent(s, { type = "capture", animal = "Tiger", rarity = "Rare", rare = true }, t0)
check("capture rare progresse", s.progress.p_rare == 1)
done = Missions.applyEvent(s, { type = "discover" }, t0)
check("decouverte terminee", has(done, "p_discover"))

-- mission boss : filtre sur l'identifiant du boss
do
	local b = Missions.newState(t0)
	Missions.applyEvent(b, { type = "boss", boss = "GorillaAlpha" }, t0)
	check("autre boss ne valide pas le Lion ancestral", (b.progress.p_boss or 0) == 0)
	local d2 = Missions.applyEvent(b, { type = "boss", boss = "LionAncestral" }, t0)
	check("Lion ancestral valide la mission", has(d2, "p_boss"))
	local c = Missions.newState(t0)
	local d3 = Missions.applyEvent(c, { type = "boss" }, t0)
	check("evenement sans champ boss : comportement historique", has(d3, "p_boss"))
end

-- événement hors mission ignoré
local before = s.progress.p_habitat
Missions.applyEvent(s, { type = "n_importe_quoi", amount = 50 }, t0)
Missions.applyEvent(s, { type = "distance", amount = -5 }, t0)
Missions.applyEvent(s, { type = "distance", amount = 0 / 0 }, t0)
Missions.applyEvent(s, "x", t0)
check("hors mission ignore", s.progress.p_habitat == before)

-- plafond par événement (aucun succes ne depend de la distance : rien ne bouge)
Missions.applyEvent(s, { type = "distance", amount = 999999 }, t0)
check("plafond par evenement", Missions.CONFIG.MaxAmountPerEvent.distance == 1000)

-- réclamation
local ok, reason = Missions.claim(s, "p_habitat", t0)
check("claim incomplete refusee", not ok and reason == "incomplete")
ok, reason = Missions.claim(s, "p_rare", t0)
check("claim ok", ok and reason.coins == 300 and reason.gems == 2)
ok, reason = Missions.claim(s, "p_rare", t0)
check("double claim refuse", not ok and reason == "deja_reclamee")
ok = Missions.claim(s, "inexistante", t0)
check("claim inconnue refusee", not ok)

-- succes : jamais renouveles (ni au changement de jour, ni avec le temps) ; l'etat ne porte plus de quotidiennes
check("etat sans champs quotidiens", s.dayKey == nil and s.daily == nil and Missions.rollover == nil)
check("succes reclame : toujours refuse des jours plus tard", not (Missions.claim(s, "p_rare", t0 + 40 * DAY)))
check("progression conservee", s.progress.p_rare == 1 and s.claimed.p_rare == true)
check(
	"aucune quotidienne dans les succes",
	(function()
		for _, v in Missions.view(s, t0) do
			if v.kind ~= "permanent" then
				return false
			end
		end
		-- v98 S4 : 4 succes historiques + 14 succes par paliers (le nombre suit la table, plus de chiffre fige a 4)
		return #Missions.view(s, t0) == #Missions.CONFIG.Defs and #Missions.CONFIG.Defs == 18
	end)()
)

-- v98 S4 : succes par paliers. Records d'UNE course (pas de cumul), taille de collection, rattrapage depuis le profil.
do
	local r = Missions.newState(t0)
	Missions.applyEvent(r, { type = "run", distance = 1500, swaps = 10, distinct = 3 }, t0)
	Missions.applyEvent(r, { type = "run", distance = 1500, swaps = 10, distinct = 3 }, t0)
	check("record de course : deux courses de 1 500 m ne valent pas 2 000 m", r.progress.p_dist_2000 == 1500)
	local d = Missions.applyEvent(r, { type = "run", distance = 2100 }, t0)
	check("record de course : 2 100 m en une course valide 2 000 m", has(d, "p_dist_2000"))
	check("record de course : 5 000 m pas encore", (r.progress.p_dist_5000 or 0) == 2100)
	Missions.applyEvent(r, { type = "run", distance = 0 / 0, swaps = math.huge, distinct = -3 }, t0)
	check("champs invalides ignores", r.progress.p_swaps_25 == 10 and r.progress.p_distinct_6 == 3)
	Missions.applyEvent(r, { type = "collection", species = 8, variants = 9 }, t0)
	check("collection : 8 especes valident p_species_8", r.progress.p_species_8 == 8 and r.progress.p_variants_15 == 9)
	Missions.applyEvent(r, { type = "collection", species = 2, variants = 3 }, t0)
	check("collection : une valeur plus basse ne fait pas reculer", r.progress.p_species_8 == 8)
	for _ = 1, 30 do
		Missions.applyEvent(r, { type = "capture", animal = "Zebra" }, t0)
	end
	check(
		"captures cumulees : 25 atteint, 100 en cours",
		r.progress.p_capture_25 == 25 and r.progress.p_capture_100 == 30
	)
	local okC, rc = Missions.claim(r, "p_capture_25", t0)
	check("succes par palier reclame une fois", okC and rc.coins == 300 and not Missions.claim(r, "p_capture_25", t0))
	-- rattrapage d'un joueur existant : progression = max(progression, statistique du profil), rien n'est verse
	local old = Missions.newState(t0)
	local seeded =
		Missions.seed(old, { captures = 140, species = 12, variants = 20, distance = 5300, swaps = 4, distinct = 7 })
	check(
		"seed : records et compteurs du profil",
		old.progress.p_capture_100 == 100
			and old.progress.p_capture_300 == 140
			and old.progress.p_dist_5000 == 5000
			and old.progress.p_dist_10000 == 5300
			and old.progress.p_species_8 == 8
			and old.progress.p_distinct_6 == 6
			and has(seeded, "p_dist_5000")
			and not has(seeded, "p_swaps_25")
	)
	check("seed : rien n'est reclame d'office", next(old.claimed) == nil)
	check("seed : idempotent", #Missions.seed(old, { captures = 140, distance = 5300 }) == 0)
	check(
		"seed : valeurs invalides ignorees",
		#Missions.seed(Missions.newState(t0), { captures = 0 / 0, distance = -1 }) == 0
	)
	check(
		"seed : succes historiques sans stat non touches",
		old.progress.p_discover == nil and old.progress.p_rare == nil
	)
	local total = 0
	for _, def in Missions.CONFIG.Defs do
		total += (def.reward.coins or 0) + (def.reward.gems or 0) * 100
	end
	-- garde-fou economie : l'ensemble des succes (une seule fois par compte) reste sous ~25 000 pieces, soit moins de 5 %
	-- de ce qu'une progression complete rapporte en course (~830 explorations, economy_sim)
	check("total des succes borne (< 25 000 pieces)", total < 25000)
end

-- fromSaved
local loaded = Missions.fromSaved({
	dayKey = 20000,
	daily = { "d_x" },
	progress = { p_rare = 1, faux = 9, d_coins = -4 },
	claimed = { p_rare = true },
}, t0)
check("fromSaved filtre", loaded.progress.faux == nil and loaded.progress.d_coins == nil and loaded.claimed.p_rare)
check("fromSaved nil ok", Missions.fromSaved(nil, t0).version == 1)
check("fromSaved ignore les anciennes quotidiennes", loaded.daily == nil and loaded.dayKey == nil)

print(string.format("missions : %d reussis, %d echecs", passed, failed))
if failed > 0 then
	error("tests missions en echec")
end
