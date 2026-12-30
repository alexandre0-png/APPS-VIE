--!nocheck
-- Campagne « debut » : première session d'un débutant, du point d'apparition à la fin de sa première descente, guidé par le tutoriel et par
-- le repère de la boussole : Commencer, Suivant, discipline, marche en SUIVANT la flèche (Config/Village.beginnerRoute), tapis « Le Petit
-- Pas », descente au clavier, récapitulatif, prime. Vérifie aussi l'écran Jouer (pistes verrouillées, menu fermé à l'acceptation).
-- La marche de l'émulateur pose le personnage au sol à 16 studs/s : elle prouve le chemin et l'interface, pas le ressenti de la montée.
local Kit = require("../kit")
local J = require("../lib/joueur")
local Pilote = require("../lib/pilote")
local E, I, P = Kit.E, Kit.I, Kit.P

return {
	id = "debut",
	title = "première session : tutoriel, repère, tapis, première descente, récapitulatif, écran Jouer",
	boot = { clockSansCpu = true },
	run = function(ctx)
		local pl = ctx:join(2701, "Debutant", table.clone(J.PROFILES.clavier.copts))
		ctx:ready()
		local lp = pl.peer.localPlayer
		local function guiOf(name: string)
			local g = ctx:gui(pl)
			return g and I.FindFirstChild(g, name)
		end
		local function shown(inst): boolean
			return inst ~= nil and E.Layout.shown(inst)
		end
		local function tutoButton(name: string)
			return ctx:findGui(pl, name, guiOf("SkiTutorial"))
		end
		local function stepText(): string
			local label = ctx:findGui(pl, "Progress", guiOf("SkiTutorial"))
			return if label then P(label).Text else "?"
		end
		local function atStep(n: number, what: string)
			ctx:step(("étape %d : %s"):format(n, what), string.find(stepText(), "%s" .. n .. "/12") ~= nil, stepText())
		end
		local function compass()
			return ctx:findGui(pl, "Compass", guiOf("SkiHud"))
		end

		local skiing = 0
		-- à pied : marche ; skis aux pieds (traversée de l'arrivée de la Veillée) : touches avancer et virer, vers le même point
		local function goTo(x: number, z: number): boolean
			local limit = ctx.w.now + 60
			while ctx.w.now < limit do
				local pos = ctx:pos(pl)
				local dx, dz = x - pos.X, z - pos.Z
				if dx * dx + dz * dz < (if I.GetAttribute(lp, "Ski_Riding") == true then 144 else 16) then
					Pilote.releaseAll(ctx, pl)
					return true
				end
				local st = if I.GetAttribute(lp, "Ski_Riding") == true then Pilote.rideState(ctx, pl) else nil
				if st then
					local err = Pilote.wrap(Pilote.yawOf(dx, dz) - st.yaw)
					ctx:key(pl, "W", math.abs(err) < 1 and (st.speed or 0) < 22)
					ctx:key(pl, "S", (st.speed or 0) > 30)
					ctx:key(pl, "A", err > 0.1)
					ctx:key(pl, "D", err < -0.1)
					ctx:run(0.1)
					skiing += 0.1
				else
					Pilote.releaseAll(ctx, pl)
					ctx:walk(pl, x, z, 16, 0.1)
				end
			end
			Pilote.releaseAll(ctx, pl)
			return false
		end

		J.section(ctx, "village", "Commencer, Suivant, discipline, repère", function()
			ctx:step("repère visible dès l'arrivée", shown(compass()))
			ctx:step("« Commencer »", J.press(ctx, pl, tutoButton("Start")))
			ctx:run(0.5)
			atStep(1, "village")
			ctx:step("« Suivant »", J.press(ctx, pl, tutoButton("Next")))
			ctx:run(0.5)
			atStep(2, "discipline")
			ctx:step("discipline choisie", J.press(ctx, pl, tutoButton("Discipline_ski")))
			ctx:run(0.5)
			atStep(3, "rejoindre Le Petit Pas")
			local label = ctx:findGui(pl, "Guide", compass())
			ctx:step("nom du tapis et distance affichés", label ~= nil and string.find(P(label).Text, "%d+ m") ~= nil, label and P(label).Text or "absent")
		end)

		J.section(ctx, "marche", "du village au tapis en suivant le repère", function()
			local mark = ctx:mark()
			local route = ctx:smod("ReplicatedStorage", "Config", "Village").beginnerRoute.points
			local arrived = true
			for i = 2, #route do
				arrived = arrived and goTo(route[i][1], route[i][2])
			end
			ctx:step("pied du tapis atteint", arrived, tostring(ctx:pos(pl)))
			ctx:step("presque tout le chemin se fait à pied (≤ 15 s à skis)", skiing <= 15, ("%.1f s à skis"):format(skiing))
			ctx:run(0.6)
			atStep(4, "prendre le tapis")
			ctx:step("la marche n'a pas validé « accélérer »", string.find(stepText(), "%s5/12") == nil)
			local lifts = Kit.child(ctx.server.services.Workspace, "Lifts", "tapis_petitpas")
			local pad = lifts and I.FindFirstChild(lifts, "StationBottom")
			local prompt = pad and I.FindFirstChildOfClass(pad, "ProximityPrompt")
			local ok, why = ctx:prompt(pl, prompt)
			ctx:step("« Monter » accepté sans niveau", ok, why)
			ctx:run(0.6)
			atStep(5, "accélérer")
			ctx:step("repère masqué à l'embarquement", not shown(compass()))
			local top = ctx:waitFor(function()
				return I.GetAttribute(lp, "LiftStatus") == "idle"
			end, 90)
			ctx:run(1)
			ctx:step("arrivé en haut du tapis", top, tostring(ctx:pos(pl)))
			ctx:step("repère toujours masqué en haut", not shown(compass()))
			local flagged = ctx:warningsSince(mark, "AntiExploit")
			ctx:step("aucune alerte AntiExploit", #flagged == 0, flagged[1] or "")
		end)

		J.section(ctx, "descente", "première descente au Petit Pas et récapitulatif", function()
			local mark = ctx:mark()
			local def = J.pickTrack(ctx, nil, "verte_petitpas")
			local TrackKit = ctx:smod("ReplicatedStorage", "Shared", "TrackKit")
			local prep = TrackKit.prepare(def, 2)
			-- aire de départ de la nursery (Config/World) : le haut du tapis est à une centaine de studs du départ de la piste
			ctx:step("du haut du tapis au départ de la piste", goTo(2590, 3532) and goTo(def.trace[2].x + 2, def.trace[2].z - 2), tostring(ctx:pos(pl)))
			ctx:run(1)
			local results = ctx:listen(pl, "DescentResult")
			local helpSeen = false
			Pilote.descend(ctx, pl, TrackKit, prep, function()
				helpSeen = helpSeen or shown(ctx:findGui(pl, "Aide", guiOf("GlisseHud")))
				return #results > 0
			end, 60)
			Pilote.releaseAll(ctx, pl)
			ctx:step("aide des touches visible pendant la première descente", helpSeen)
			ctx:step("descente finie, résultat reçu", #results > 0)
			ctx:run(0.5)
			local recap = ctx:findGui(pl, "Recap", guiOf("SkiRecap"))
			ctx:step("récapitulatif affiché pendant le tutoriel", shown(recap))
			ctx:step("carte du tutoriel masquée pendant le récapitulatif", not shown(ctx:findGui(pl, "Card", guiOf("SkiTutorial"))))
			ctx:run(7)
			ctx:step("récapitulatif refermé, carte du tutoriel revenue", shown(ctx:findGui(pl, "Card", guiOf("SkiTutorial"))))
			-- leçons pas encore lues (2,5 s chacune au plus) : elles passent seules
			local n
			ctx:waitFor(function()
				n = tonumber(string.match(stepText(), "(%d+)/12"))
				return n ~= nil and n >= 9
			end, 8)
			ctx:step("tutoriel après la descente (étape ≥ 9)", n ~= nil and n >= 9, stepText())
			ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0)
		end)

		J.section(ctx, "fin", "« Suivant » de secours jusqu'au bout, prime versée", function()
			for _ = 1, 8 do
				if not shown(ctx:findGui(pl, "Card", guiOf("SkiTutorial"))) then
					break
				end
				ctx:waitFor(function()
					return shown(tutoButton("Next"))
				end, 35)
				J.press(ctx, pl, tutoButton("Next"))
				ctx:run(0.5)
			end
			ctx:step("tutoriel terminé sans blocage", not shown(ctx:findGui(pl, "Card", guiOf("SkiTutorial"))))
			ctx:run(3)
			local ok, section = ctx:onServer(function()
				return ctx:smod("ServerScriptService", "PlayerData").get(pl.sp, "progression")
			end)
			ctx:step("prime de tutoriel versée", ok and type(section) == "table" and section.tutorialRewarded == true)
		end)

		J.section(ctx, "jouer", "écran Jouer : tri, verrous, menu fermé à l'acceptation", function()
			J.keyTap(ctx, pl, "M")
			ctx:run(1.2)
			local menu = guiOf("SkiMenu")
			local badge = ctx:findGui(pl, "Badge", ctx:findGui(pl, "Nav_missions", menu))
			ctx:step("pastille sur Missions (récompense du jour)", shown(badge))
			local locked = ctx:findGui(pl, "LevelRequired", menu)
			ctx:step("piste verrouillée avec son niveau", locked ~= nil and string.find(P(locked).Text, "%d") ~= nil, locked and P(locked).Text or "absent")
			local first = ctx:findGui(pl, "Join_time_trial", menu)
			ctx:step("première piste accessible jouable", first ~= nil)
			local states = ctx:listen(pl, "RaceState")
			J.press(ctx, pl, first)
			ctx:waitFor(function()
				return #states > 0
			end, 5)
			ctx:run(0.6)
			ctx:step("inscription acceptée : le menu se ferme", #states > 0 and I.GetAttribute(lp, "Ski_MenuOpen") ~= true)
		end)
	end,
}
