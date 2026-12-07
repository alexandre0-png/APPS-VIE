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
check("hors mission ignore", s.progress.p_habitat == before and (s.progress.d_distance or 0) == 0)

-- plafond par événement
Missions.applyEvent(s, { type = "distance", amount = 999999 }, t0)
check("plafond par evenement", (s.progress.d_distance or 0) <= 1000)

-- réclamation
local ok, reason = Missions.claim(s, "p_habitat", t0)
check("claim incomplete refusee", not ok and reason == "incomplete")
ok, reason = Missions.claim(s, "p_rare", t0)
check("claim ok", ok and reason.coins == 300 and reason.gems == 2)
ok, reason = Missions.claim(s, "p_rare", t0)
check("double claim refuse", not ok and reason == "deja_reclamee")
ok = Missions.claim(s, "inexistante", t0)
check("claim inconnue refusee", not ok)

-- reset au changement de jour UTC
Missions.applyEvent(s, { type = "distance", amount = 500 }, t0)
local rolled = Missions.rollover(s, t0 + 3600)
check("meme jour : pas de reset", not rolled)
local nextDay = DAY * 20001 + 5
rolled = Missions.rollover(s, nextDay)
check("jour suivant : reset", rolled and s.dayKey == 20001)
check("progression quotidienne remise a zero", (s.progress.d_distance or 0) == 0)
check("permanentes conservees", s.progress.p_rare == 1 and s.claimed.p_rare == true)
check("claim permanente toujours refusee apres reset", not (Missions.claim(s, "p_rare", nextDay)))
check("horloge en arriere ignoree", not Missions.rollover(s, t0) and s.dayKey == 20001)
check("trois quotidiennes actives", #s.daily == 3)

-- reclamation quotidienne reset : re-réclamable le lendemain
local s2 = Missions.newState(t0)
local id = s2.daily[1]
local target
for _, v in Missions.view(s2, t0) do
	if v.id == id then
		target = v
	end
end
local ev = ({
	d_distance = "distance",
	d_capture = "capture",
	d_coins = "coins",
	d_obstacles = "obstacle",
	d_tiger_run = "finish_run",
})[id]
Missions.applyEvent(s2, { type = ev, amount = target.target, animal = "Tiger" }, t0)
for _ = 1, target.target do
	Missions.applyEvent(s2, { type = ev, animal = "Tiger" }, t0)
end
check("quotidienne reclamable", (Missions.claim(s2, id, t0)))
check("quotidienne double refusee", not (Missions.claim(s2, id, t0)))

-- fromSaved
local loaded = Missions.fromSaved(
	{ dayKey = 20000, progress = { p_rare = 1, faux = 9, d_coins = -4 }, claimed = { p_rare = true } },
	t0
)
check("fromSaved filtre", loaded.progress.faux == nil and loaded.progress.d_coins == nil and loaded.claimed.p_rare)
check("fromSaved nil ok", Missions.fromSaved(nil, t0).version == 1)

print(string.format("missions : %d reussis, %d echecs", passed, failed))
if failed > 0 then
	error("tests missions en echec")
end
