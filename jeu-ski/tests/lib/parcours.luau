--!nocheck
-- Banc de parcours : le VRAI serveur (Main et ses services) et les VRAIS scripts clients dans l'émulateur (tools/emu), sur un monde
-- ALLÉGÉ (sans montagne : démarrage en 2 s). Le test tient la position des joueurs (GlisseClient retiré), clique les vrais boutons,
-- lit les vrais textes. Ce n'est pas un test Studio.
-- EMU_ROOT=<dossier jeu-ski d'une autre révision> : rejoue le même test sur cette révision (montrer qu'un défaut existait).
local process = require("@lune/process")
local H = require("./harness")
local Kit = require("../../tools/emu/kit")
local C = require("../../tools/emu/lib/competitions")
local E, I, P, M = Kit.E, Kit.I, Kit.P, Kit.M
local Vector3, CFrame = Kit.Vector3, Kit.CFrame
local child = Kit.child

local TRACK = "verte_petitpas"

local ctx = Kit.new({
	virtualClock = true,
	perfEvery = 1e9,
	root = process.env.EMU_ROOT,
	skipServerScripts = { MountainBootstrap = true },
	workspaceAttributes = { TerrainReady = true },
})
local w = ctx.w
I.Destroy(child(ctx.server.services.StarterPlayer, "StarterPlayerScripts", "Glisse", "GlisseClient"))

local TrackKit = ctx:smod("ReplicatedStorage", "Shared", "TrackKit")
local Tracks = ctx:smod("ReplicatedStorage", "Config", "Tracks")
local Comp = ctx:smod("ReplicatedStorage", "Config", "Competitions")
local Cfg = Comp.Race
local Text = ctx:smod("ReplicatedStorage", "Config", "Locale").Strings
local prep = TrackKit.prepare(Tracks.get(TRACK))

----------------------------------------------------------------------------------------------------------------------
-- Joueurs : position tenue par le test
----------------------------------------------------------------------------------------------------------------------
local players = {}
local hold = {} -- [pl] = fonction(t) -> CFrame? appelée à chaque image

local function put(pl, x, y, z, yaw)
	M.setCharacterCFrame(w, pl.sp, CFrame.new(x, y, z) * CFrame.Angles(0, yaw or 0, 0))
end

local function step()
	for pl, fn in hold do
		if not pl.left and ctx:character(pl) then
			fn(w.now, pl)
		end
	end
	w:step()
end

local function run(seconds)
	local target = w.now + seconds
	while w.now < target - 1e-9 do
		step()
	end
end

local function waitFor(cond, maxSeconds)
	local target = w.now + maxSeconds
	while w.now < target do
		if cond() then
			return true
		end
		step()
	end
	return cond()
end

local function join(id, name)
	local pl = ctx:join(id, name)
	table.insert(players, pl)
	ctx:waitFor(function()
		return ctx:character(pl) ~= nil
	end, 30)
	rawset(ctx:character(pl), "_emuHeld", true)
	I.SetAttribute(ctx:character(pl), "GlisseDiscipline", "ski")
	local p = TrackKit.worldPoint(prep, 0, #players * 3)
	put(pl, p.x, p.y + 3, p.z)
	return pl
end

local logs = {}
-- Tous arrivés : interfaces construites, journaux de messages ouverts.
local function open()
	run(6)
	for _, pl in players do
		logs[pl] = C.listenAll(ctx, pl, { "RaceState", "RaceResult", "FreestyleState", "FreestyleResult", "Notify", "LiftEnd" })
	end
end

local function clear()
	for _, pl in players do
		ctx:fire(pl, "RaceLeave") -- un test en échec ne doit pas laisser une course ouverte au suivant
	end
	w:step()
	run(0.3)
	for _, pl in players do
		for _, log in logs[pl] do
			table.clear(log)
		end
		hold[pl] = nil
	end
end

local function last(pl, remote, phase)
	local log = logs[pl][remote]
	for i = #log, 1, -1 do
		local p = log[i].args[1]
		if not phase or (type(p) == "table" and p.phase == phase) then
			return p, log[i].t
		end
	end
	return nil
end

-- Descend la piste à `speed` studs/s à partir de l'instant `from` (horloge serveur), sans dépasser l'abscisse `stopAt`.
local function ride(pl, from, speed, stopAt)
	hold[pl] = function()
		local t = w.epoch + w.now
		local s = math.clamp((t - from) * speed, 0, stopAt or prep.length + 4)
		if s > 0 then
			local p = TrackKit.worldPoint(prep, s, 0)
			put(pl, p.x, p.y + 3, p.z)
		end
	end
end

----------------------------------------------------------------------------------------------------------------------
-- Écran du joueur
----------------------------------------------------------------------------------------------------------------------
local function raceGui(pl)
	return I.FindFirstChild(ctx:gui(pl), "SkiRace")
end
local function hudGui(pl)
	return I.FindFirstChild(ctx:gui(pl), "SkiHud")
end
local function shown(pl, name, root)
	local g = ctx:findGui(pl, name, root or raceGui(pl))
	return g ~= nil and P(g).Visible == true
end
local function timer(pl)
	return P(ctx:findGui(pl, "Timer", hudGui(pl))).Text
end
-- Le chrono de l'écran avance-t-il ?
local function timerRuns(pl)
	local before = timer(pl)
	run(0.3)
	return timer(pl) ~= before
end
-- Emotes verrouillées par une épreuve en cours, vues par l'interface (replay.race ~= nil…).
local function emoteLocked(pl)
	return ctx:cmod(pl, "PlayerScripts", "Emotes", "EmoteController").status().block == "competition"
end
-- Textes sous un élément (ombres exclues : copies du même texte).
local function texts(root)
	local out = {}
	if root then
		E.forDescendants(root, function(d)
			if rawget(d, "_c") == "TextLabel" and P(d).Name ~= "Shadow" then
				table.insert(out, P(d).Text)
			end
		end)
	end
	return table.concat(out, " | ")
end
local function has(haystack, key, msg)
	local fr = string.gsub(Text[key] and Text[key].fr or ("clé absente " .. key), "{.-}.*", "")
	H.ok(string.find(haystack, fr, 1, true), (msg or key) .. " : « " .. fr .. " » absent de « " .. haystack .. " »")
end
local function card(pl)
	return texts(ctx:findGui(pl, "Result", raceGui(pl)))
end
local function banner(pl)
	return texts(ctx:findGui(pl, "Banner", raceGui(pl)))
end
local function click(pl, name)
	ctx:click(ctx:findGui(pl, name, raceGui(pl)))
end
local function scenery(pl, name)
	return C.clientWs(pl, "RaceScenery_" .. TRACK, name)
end
local function counter(pl)
	return texts(scenery(pl, "Counter"))
end

return {
	H = H,
	Kit = Kit,
	C = C,
	E = E,
	I = I,
	P = P,
	M = M,
	Vector3 = Vector3,
	CFrame = CFrame,
	child = child,
	TRACK = TRACK,
	ctx = ctx,
	w = w,
	TrackKit = TrackKit,
	Tracks = Tracks,
	Comp = Comp,
	Cfg = Cfg,
	Text = Text,
	prep = prep,
	players = players,
	hold = hold,
	put = put,
	run = run,
	waitFor = waitFor,
	join = join,
	logs = logs,
	open = open,
	clear = clear,
	last = last,
	ride = ride,
	raceGui = raceGui,
	hudGui = hudGui,
	shown = shown,
	timer = timer,
	timerRuns = timerRuns,
	emoteLocked = emoteLocked,
	texts = texts,
	has = has,
	card = card,
	banner = banner,
	click = click,
	scenery = scenery,
	counter = counter,
}
