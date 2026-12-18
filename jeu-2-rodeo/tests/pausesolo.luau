--!nocheck
-- Tests Lune : PAUSE SOLO de la course. (1) regles pures (PauseRules) ; (2) VRAI script serveur sur le faux runtime
-- (tests/lib/fakeserver.luau) : gel de la course pour le seul joueur, refus, compte a rebours, limites, duree de course.
-- Limite : faux runtime (ni replication, ni rendu) ; l'ecran client est verifie sur mocks dans tests/runtime.luau.
local fs = require("@lune/fs")
local process = require("@lune/process")
local PauseRules = require("../src/ReplicatedStorage/WildRush/PauseRules")
local FakeServer = require("./lib/fakeserver")

local passed, failed = 0, 0
local function check(name, cond)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- 1. REGLES PURES -----------------------------------------------------------------------------------------------------
do
	local base = { Active = true, Used = 0, RunClock = 60, LastResume = 0, SinceLand = 5 }
	local function with(k, v)
		local c = table.clone(base)
		c[k] = v
		return c
	end
	check("regles : course calme = pause permise", (PauseRules.canPause(base)))
	local cases = {
		{ "Active", false, "inactive" },
		{ "Tutorial", true, "tutorial" },
		{ "PendingRevive", true, "revive" },
		{ "Paused", true, "paused" },
		{ "Used", PauseRules.MaxPerRun, "limit" },
		{ "Flight", true, "air" },
		{ "Fall", true, "air" },
		{ "JumpT", true, "air" },
		{ "Switch", true, "landing" },
		{ "SinceLand", 0.5, "landing" },
		{ "Protect", true, "protect" },
		{ "Tantrum", true, "anger" },
		{ "AngerWarned", true, "anger" },
		{ "AngerFx", true, "anger" },
		{ "AngerThrow", true, "anger" },
		{ "Boss", true, "boss" },
		{ "RunClock", 10, "wait" },
		{ "Danger", true, "danger" },
	}
	for _, c in ipairs(cases) do
		local ok, reason = PauseRules.canPause(with(c[1], c[2]))
		check("regles : refus " .. c[1] .. " -> " .. c[3], ok == false and reason == c[3])
		check("regles : texte de refus pour " .. c[3], type(PauseRules.Reasons[c[3]]) == "string")
	end
	check("regles : contexte invalide refuse", PauseRules.canPause(nil) == false)
	local c2 = with("LastResume", 50)
	check("regles : MinRunBetween de course apres une reprise", (PauseRules.canPause(c2)) == false)
	-- obstacle devant
	local obs = { { X = 0, Z = -20, W = 4 } }
	check("danger : obstacle a 20 studs devant dans le couloir", PauseRules.dangerAhead(0, 0, 30, obs))
	check("danger : obstacle derriere ignore", not PauseRules.dangerAhead(0, -40, 30, obs))
	check("danger : obstacle dans un autre couloir ignore", not PauseRules.dangerAhead(15, 0, 30, obs))
	check(
		"danger : obstacle detruit ignore",
		not PauseRules.dangerAhead(0, 0, 30, { { X = 0, Z = -20, W = 4, Destroyed = true } })
	)
	check(
		"danger : portee = vitesse x 0,8 s (100 studs/s : 80 studs)",
		PauseRules.dangerAhead(0, 0, 100, { { X = 0, Z = -70, W = 2 } })
	)
	check("danger : loin devant ignore", not PauseRules.dangerAhead(0, 0, 30, { { X = 0, Z = -60, W = 2 } }))
	-- etats
	local p = PauseRules.start(100)
	check("etat : pause sans compte a rebours", PauseRules.step(p, 101) == nil and p.Phase == "paused")
	check("etat : reprise demandee = compte a rebours", PauseRules.requestResume(p, 110) and p.Phase == "countdown")
	check("etat : seconde demande ignoree", PauseRules.requestResume(p, 111) == false and p.ResumeAt == 113)
	check("etat : toujours gele pendant le compte a rebours", PauseRules.step(p, 112.9) == nil)
	check("etat : reprise a la fin du compte a rebours", PauseRules.step(p, 113) == "resume")
	local q = PauseRules.start(0)
	check(
		"etat : reprise automatique au-dela de MaxPause",
		PauseRules.step(q, PauseRules.MaxPause) == "countdown" and q.Phase == "countdown"
	)
	check(
		"chiffres : 3, 2, 1, 0",
		PauseRules.countdownDigit(3) == 3
			and PauseRules.countdownDigit(2.5) == 3
			and PauseRules.countdownDigit(1.2) == 2
			and PauseRules.countdownDigit(0.3) == 1
			and PauseRules.countdownDigit(0) == 0
	)
end

-- 2. SERVEUR REEL (faux runtime) --------------------------------------------------------------------------------------
local w = FakeServer.new()
local Rules = w.module("WildRush/Rules")
-- course longue et calme pour ce banc : obstacles et animaux sauvages ne tuent pas (la regle de mort n'est pas testee ici)
Rules.obstacleHit = function()
	return false
end
w.GameConfig.Hitbox.AnimalHalfWidth = -1e6
-- equilibrage v112 : sans plafond a 2 000 m, la vitesse devient exponentielle ; apres ~2 min de course sans pilotage, la
-- fenetre « obstacle proche » (0,8 s de course) couvre plusieurs rangees et toute pause est refusee (« danger », regle
-- inchangee). Ce banc teste la pause, pas la vitesse : vitesse tenue au milieu de courbe (partie exponentielle coupee).
w.GameConfig.Difficulty.SpeedModel.ExpScale = 0
local Progress = w.module("Services/Progress")
local lastRunEnd = nil
local realOnRunEnd = Progress.onRunEnd
Progress.onRunEnd = function(player, stats)
	lastRunEnd = stats
	return realOnRunEnd(player, stats)
end

local function pauseEvents(p)
	local out = {}
	for _, e in ipairs(w.events(p, "Pause")) do
		table.insert(out, e[3])
	end
	return out
end
local function lastPause(p)
	local ev = pauseEvents(p)
	return ev[#ev]
end
local function hudDistance(p)
	local ev = w.events(p, "Hud")
	return ev[#ev] and ev[#ev][3].Distance or 0
end
local function rootZ(p)
	return p.Character.HumanoidRootPart.Position.Z
end
-- demande la pause ; un refus « danger » ou « anger » (alea de la piste) est retente 0,5 s plus tard
local function askPause(p, tries, waitOk)
	for _ = 1, tries or 40 do
		local n = #pauseEvents(p)
		w.fire(w.Remotes.Pause, p, true)
		w.advance(1 / 60)
		local e = pauseEvents(p)[n + 1]
		if e and e.State == "paused" then
			return e
		end
		if
			e
			and e.State == "refused"
			and e.Reason ~= "danger"
			and e.Reason ~= "anger"
			and e.Reason ~= "landing"
			and e.Reason ~= "air"
			and not (waitOk and e.Reason == "wait")
		then
			return e
		end
		w.advance(0.5)
	end
	return lastPause(p)
end

local a = w.join(7001, "Pia")
local b = w.join(7002, "Tom")
w.advance(1.5)
w.fire(w.Remotes.Run, a)
w.fire(w.Remotes.Run, b)
local startB = w.now()
w.advance(0.5)
check("serveur : remote Pause cree", w.Remotes:FindFirstChild("Pause") ~= nil)
check("serveur : deux courses demarrees", #w.events(a, "RunStarted") == 1 and #w.events(b, "RunStarted") == 1)

-- refus au depart (atterrissage du canon 1 s, protection de 3 s, puis MinRunBetween de course)
w.fire(w.Remotes.Pause, a, true)
w.advance(1 / 60)
local zero = lastPause(a)
check(
	"depart : pause refusee a l'arrivee du canon",
	zero ~= nil and zero.State == "refused" and zero.Reason == "landing"
)
w.advance(1.1)
w.fire(w.Remotes.Pause, a, true)
w.advance(1 / 60)
local first = lastPause(a)
check(
	"depart : pause refusee pendant la protection",
	first ~= nil and first.State == "refused" and first.Reason == "protect"
)
w.advance(3)
w.fire(w.Remotes.Pause, a, true)
w.advance(1 / 60)
local second = lastPause(a)
check(
	"depart : pause refusee avant 20 s de course",
	second ~= nil and second.State == "refused" and second.Reason == "wait"
)
-- arguments invalides ignores
local nBad = #pauseEvents(a)
w.fire(w.Remotes.Pause, a, "oui")
w.fire(w.Remotes.Pause, a, 1)
w.advance(1 / 60)
check("remote : argument non booleen ignore", #pauseEvents(a) == nBad)

w.advance(PauseRules.MinRunBetween)
local p1 = askPause(a)
check(
	"pause : acceptee apres 20 s de course calme",
	p1 ~= nil and p1.State == "paused" and p1.Left == PauseRules.MaxPerRun - 1
)

-- gel : la course de A ne bouge plus, celle de B continue
local zA, zB = rootZ(a), rootZ(b)
local hudA = #w.events(a, "Hud")
w.advance(5)
check("gel : le cavalier de A ne bouge plus (5 s)", math.abs(rootZ(a) - zA) < 1e-6)
check("gel : aucun HUD (distance, pieces) envoye a A pendant la pause", #w.events(a, "Hud") == hudA)
check("gel : la course de B continue (pause SOLO)", rootZ(b) < zB - 20)
-- gestes ignores pendant la pause
local leaps = #w.events(a, "Leap")
w.fire(w.Remotes.Tame, a, true)
w.fire(w.Remotes.Tame, a, false)
w.fire(w.Remotes.Jump, a)
w.advance(0.2)
check("gel : ni saut ni lasso pendant la pause", #w.events(a, "Leap") == leaps and math.abs(rootZ(a) - zA) < 1e-6)
-- une seconde pause ne s'empile pas
w.fire(w.Remotes.Pause, a, true)
w.advance(1 / 60)
check(
	"gel : seconde demande refusee (deja en pause)",
	lastPause(a).State == "refused" and lastPause(a).Reason == "paused"
)

-- reprise : compte a rebours 3 s, toujours gele, puis la course repart SANS protection
w.fire(w.Remotes.Pause, a, false)
w.advance(1 / 60)
check("reprise : compte a rebours de 3 s annonce", lastPause(a).State == "countdown" and lastPause(a).Seconds == 3)
w.fire(w.Remotes.Pause, a, false)
w.advance(1 / 60)
local cdCount = 0
for _, e in ipairs(pauseEvents(a)) do
	if e.State == "countdown" then
		cdCount += 1
	end
end
check("reprise : seconde demande sans nouveau compte a rebours", cdCount == 1)
w.advance(2.8)
check(
	"reprise : toujours gele pendant le compte a rebours",
	math.abs(rootZ(a) - zA) < 1e-6 and lastPause(a).State == "countdown"
)
w.advance(0.3)
check("reprise : course relancee apres 3 s", lastPause(a).State == "running")
w.advance(1)
check("reprise : le cavalier repart", rootZ(a) < zA - 5)
-- aucune protection offerte par la reprise : une pause immediate est refusee pour « wait » (et non « protect »)
w.fire(w.Remotes.Pause, a, true)
w.advance(1 / 60)
check(
	"reprise : nouvelle pause refusee avant 20 s de course (rate-limit)",
	lastPause(a).State == "refused" and lastPause(a).Reason == "wait"
)

-- limite : 3 pauses par course
for i = 2, 3 do
	w.advance(PauseRules.MinRunBetween + 0.5)
	local pi = askPause(a)
	check("limite : pause " .. i .. " acceptee", pi ~= nil and pi.State == "paused")
	w.advance(1)
	w.fire(w.Remotes.Pause, a, false)
	w.advance(3.2)
end
w.advance(PauseRules.MinRunBetween + 0.5)
w.fire(w.Remotes.Pause, a, true)
w.advance(1 / 60)
check("limite : 4e pause refusee", lastPause(a).State == "refused" and lastPause(a).Reason == "limit")

-- reprise automatique d'une pause oubliee (MaxPause) : sur B
w.advance(1)
local pb = askPause(b)
check("auto : pause de B acceptee", pb ~= nil and pb.State == "paused")
w.advance(PauseRules.MaxPause + 0.1)
check("auto : compte a rebours lance seul apres MaxPause", lastPause(b).State == "countdown")
w.advance(3.2)
check("auto : B reprend", lastPause(b).State == "running")

-- duree de course : le temps gele n'est pas du temps de survie (missions « survivre N s »)
w.advance(1)
local pc = askPause(b, 80, true)
-- (B a deja eu sa pause auto : MinRunBetween s'applique depuis la reprise, askPause attend)
local tPause = w.now()
w.advance(30)
w.leave(b) -- fin de course pendant la pause (depart du joueur)
w.advance(1)
check("duree : fin de course pendant la pause sans erreur", w.threadErrors() == 0)
check(
	"duree : la pause n'est pas comptee dans la duree de course",
	pc ~= nil
		and pc.State == "paused"
		and lastRunEnd ~= nil
		and type(lastRunEnd.Duration) == "number"
		-- pause automatique (MaxPause + 3 s) deduite ET pause en cours (30 s) non comptee
		and lastRunEnd.Duration <= (tPause - startB) - PauseRules.MaxPause - 3 + 0.2
		and lastRunEnd.Duration > 0
)

-- 3. SOURCES : cablage serveur
do
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check(
		"sources : cadence limitee (remoteAllowed « Pause »)",
		server:find('remoteAllowed(player, "Pause")', 1, true) ~= nil
	)
	check(
		"sources : temps gele retire de l'horloge des sauvages",
		server:find("os.clock() - (run.PauseTotal or 0)", 1, true) ~= nil
	)
	check(
		"sources : temps gele retire de la duree (FrozenTotal)",
		server:find("run.FrozenTotal = (run.FrozenTotal or 0) + frozen", 1, true) ~= nil
	)
	check("sources : saut refuse pendant la pause (tryLeap)", server:find("or run.Paused\n", 1, true) ~= nil)
end

print(string.format("pausesolo : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
