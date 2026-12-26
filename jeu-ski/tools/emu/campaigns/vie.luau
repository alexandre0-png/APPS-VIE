--!nocheck
-- Campagne « vie » : ce qui arrive à un personnage pendant une session. Emotes par la vraie barre (V puis 1), emote coupée par
-- la marche, vue par un autre joueur ; mort à pied, mort en pleine glisse, chute hors du monde ; réapparition jouable à chaque
-- fois (interface, glisse, emotes) ; déconnexion en pleine glisse puis retour.
-- Ce qu'elle ne prouve pas : l'aspect des emotes et la durée ressentie de la réapparition (à juger dans Studio).
local Kit = require("../kit")
local J = require("../lib/joueur")
local I = Kit.I

return {
	id = "vie",
	title = "emotes, mort, réapparition, reconnexion",
	boot = { clockSansCpu = true },
	run = function(ctx)
		local a = ctx:join(2501, "Alice")
		local b = ctx:join(2502, "Bruno")
		ctx:ready()

		local function emoteOf(char): string
			local id = char and I.GetAttribute(char, "SkiEmote")
			return if type(id) == "string" then id else ""
		end
		local function riding(pl): boolean
			return I.GetAttribute(pl.peer.localPlayer, "Ski_Riding") == true
		end
		-- Tutoriel de première connexion : passé par son bouton (comme le ferait un joueur pressé) pour libérer la barre d'emotes.
		local function skipTutorial(pl)
			local gui = ctx:gui(pl)
			local tuto = gui and I.FindFirstChild(gui, "SkiTutorial")
			local buttons = tuto and ctx:findGui(pl, "Buttons", tuto)
			if buttons then
				for _, d in table.clone(rawget(buttons, "_ch")) do
					if Kit.E.isA(d, "GuiButton") and Kit.E.Layout.shown(d) then
						local skip = string.find(string.lower(tostring(Kit.P(d).Name)), "skip")
						if skip then
							J.press(ctx, pl, d)
							ctx:run(1)
							return
						end
					end
				end
			end
		end
		local function kill(pl): any
			local old = ctx:character(pl)
			local hum = ctx:humanoid(pl)
			ctx:onServer(function()
				hum.Health = 0
			end)
			return old
		end
		local function respawned(pl, old, label: string)
			local back = ctx:waitFor(function()
				local c = ctx:character(pl)
				return c ~= nil and c ~= old and ctx:pos(pl) ~= nil and ctx:grounded(pl)
			end, 25)
			ctx:step(label .. " : réapparition au sol en moins de 25 s", back)
			ctx:run(4)
			ctx:step(label .. " : ancien personnage détruit", rawget(old, "_destroyed") == true or rawget(old, "_par") == nil)
			local gui = ctx:gui(pl)
			ctx:step(label .. " : interface conservée", gui ~= nil and I.FindFirstChild(gui, "SkiMenu") ~= nil and I.FindFirstChild(gui, "SkiHud") ~= nil)
			local p = ctx:pos(pl)
			ctx:step(label .. " : le nouveau personnage marche", p ~= nil and ctx:walk(pl, p.X + 8, p.Z + 5, 16, 10))
			local d = J.poseDefects(ctx, pl)
			ctx:step(label .. " : pose sans défaut", #d == 0, J.short(d))
		end
		local function glide(pl, seconds: number): number
			local p0 = ctx:pos(pl)
			J.key(pl, "W", true)
			ctx:run(seconds)
			J.key(pl, "W", false)
			local p1 = ctx:pos(pl)
			return if p0 and p1 then Kit.dist2(p0, p1) else 0
		end

		J.section(ctx, "emotes", "barre d'emotes au clavier : V, puis 1 ; vue par un autre joueur ; coupée par la marche", function()
			local mark = ctx:mark()
			skipTutorial(a)
			skipTutorial(b)
			ctx:run(1)
			J.keyTap(ctx, a, "V")
			ctx:run(0.3)
			J.keyTap(ctx, a, "One")
			local char = ctx:character(a)
			local played = ctx:waitFor(function()
				return emoteOf(char) ~= ""
			end, 3)
			ctx:step("la barre lance l'emote", played, emoteOf(char))
			local seen = b.client.map[char]
			local seenOk = ctx:waitFor(function()
				return emoteOf(seen) ~= ""
			end, 2)
			ctx:step("Bruno reçoit l'emote d'Alice", seenOk)
			ctx:run(0.6)
			ctx:step("le corps d'Alice est animé", (J.maxTransform(ctx, a)) > 0.05)
			local p = ctx:pos(a)
			ctx:walk(a, p.X + 12, p.Z, 16, 4)
			ctx:run(0.6)
			ctx:step("marcher coupe l'emote", emoteOf(char) == "", emoteOf(char))
			ctx:run(4)
			-- rafale de demandes : le délai de 3 s ne laisse passer qu'un emote
			local seq0 = I.GetAttribute(char, "SkiEmoteSeq") or 0
			for _ = 1, 6 do
				ctx:fire(a, "PlayEmote", 1)
				ctx:run(0.1)
			end
			ctx:run(0.5)
			local seq1 = I.GetAttribute(char, "SkiEmoteSeq") or 0
			ctx:step("6 demandes en 0,6 s : un seul emote", seq1 - seq0 == 1, tostring(seq1 - seq0))
			ctx:run(6)
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0)
		end)

		J.section(ctx, "mort_emote", "mort pendant un emote : rien ne reste sur le nouveau personnage", function()
			local mark = ctx:mark()
			ctx:fire(a, "PlayEmote", 1)
			ctx:run(0.5)
			local old = kill(a)
			respawned(a, old, "Alice")
			ctx:step("nouveau personnage sans emote", emoteOf(ctx:character(a)) == "")
			ctx:fire(a, "PlayEmote", 1)
			ctx:run(1)
			ctx:step("un emote se joue encore après la réapparition", emoteOf(ctx:character(a)) ~= "")
			ctx:run(5)
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0)
		end)

		J.section(ctx, "mort_glisse", "mort en pleine descente : réapparition, puis la glisse remarche", function()
			local mark = ctx:mark()
			local def = J.pickTrack(ctx, nil, "verte_sousbois")
			ctx:step("Alice au départ", (J.goToStart(ctx, a, def)))
			J.keyTap(ctx, a, "One")
			ctx:step("Alice glisse", glide(a, 6) > 30)
			local old = kill(a)
			respawned(a, old, "Alice")
			ctx:run(5)
			ctx:step("Alice de nouveau au départ", (J.goToStart(ctx, a, def)))
			J.keyTap(ctx, a, "One")
			local d = glide(a, 6)
			ctx:step("la glisse remarche après la mort", d > 30, ("%.0f studs, chaussé %s"):format(d, tostring(riding(a))))
			local flagged = ctx:warningsSince(mark, "AntiExploit")
			ctx:step("aucune alerte AntiExploit", #flagged == 0, flagged[1] or "")
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0)
		end)

		J.section(ctx, "retour", "déconnexion en pleine glisse, retour : profil et personnage sains", function()
			local mark = ctx:mark()
			J.key(a, "W", true)
			ctx:run(2)
			ctx:leave(a)
			ctx:run(8)
			local a2 = ctx:join(2501, "Alice")
			local ok = ctx:waitFor(function()
				return ctx:pos(a2) ~= nil and ctx:grounded(a2)
			end, 60)
			ctx:step("personnage posé après le retour", ok)
			ctx:run(10)
			local def = J.pickTrack(ctx, nil, "verte_sousbois")
			ctx:step("Alice au départ", (J.goToStart(ctx, a2, def)))
			J.keyTap(ctx, a2, "One")
			local d = glide(a2, 6)
			ctx:step("la glisse marche après le retour", d > 30, ("%.0f studs"):format(d))
			ctx:step("aucun WaitForChild bloqué", #Kit.M.blockedWaits(ctx.w) == 0, table.concat(Kit.M.blockedWaits(ctx.w), " | "))
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0)
		end)
	end,
}
