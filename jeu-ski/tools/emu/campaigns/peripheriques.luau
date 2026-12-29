--!nocheck
-- Campagne « peripheriques » : clavier-souris, téléphone en portrait, téléphone en paysage, manette. Pour chacun : tutoriel,
-- HUD, menu et ses 10 écrans (aucun bouton hors écran, recouvert ou trop petit au doigt), puis une vraie descente avec SES
-- commandes (touches, joystick tactile, gâchette et stick).
-- La mise en page de l'émulateur est minimale (listes, grilles, contraintes) : elle trouve les boutons injoignables, pas les
-- textes coupés ni l'esthétique, à regarder dans l'émulateur d'appareils de Studio.
local Kit = require("../kit")
local J = require("../lib/joueur")
local E, I, P = Kit.E, Kit.I, Kit.P

local ORDER = { "clavier", "tel_portrait", "tel_paysage", "manette" }
local SCREENS = { "play", "map", "equipment", "shop", "missions", "events", "season", "leaderboards", "profile", "settings" }
local MIN_TOUCH = 44 -- px : cible tactile minimale (recommandation usuelle des plateformes mobiles)

return {
	id = "peripheriques",
	title = "clavier, tactile portrait et paysage, manette : interface et glisse",
	boot = { clockSansCpu = true },
	run = function(ctx)
		local pls = {}
		for i, id in ORDER do
			pls[id] = ctx:join(2600 + i, id, table.clone(J.PROFILES[id].copts))
		end
		ctx:ready()

		local function audit(pl, id: string, what: string, under)
			local touch = pl.peer.touch
			local r = J.audit(ctx, pl, under, if touch then MIN_TOUCH else nil)
			ctx:step(("%s : %d bouton(s), aucun hors écran"):format(what, r.buttons), #r.offscreen == 0, J.short(r.offscreen))
			ctx:step(("%s : aucun bouton recouvert"):format(what), #r.covered == 0, J.short(r.covered))
			if touch then
				ctx:step(("%s : cibles tactiles ≥ %d px"):format(what, MIN_TOUCH), #r.small == 0, J.short(r.small, 6))
			end
			local _ = id
			return r
		end
		local function menuOpen(pl): boolean
			return I.GetAttribute(pl.peer.localPlayer, "Ski_MenuOpen") == true
		end
		local function guiOf(pl, name: string)
			local g = ctx:gui(pl)
			return g and I.FindFirstChild(g, name)
		end

		for _, id in ORDER do
			local pl = pls[id]
			local label = J.PROFILES[id].label

			J.section(ctx, id .. "_interface", label .. " : HUD, menu, 10 écrans", function()
				local mark = ctx:mark()
				local tuto = guiOf(pl, "SkiTutorial")
				if tuto then
					audit(pl, id, "tutoriel", tuto)
					local compass = ctx:findGui(pl, "Compass", guiOf(pl, "SkiHud"))
					ctx:step("repère du débutant visible au village", compass ~= nil and E.Layout.shown(compass))
					if id == "manette" then
						J.padTap(ctx, pl, "ButtonB")
						ctx:run(0.3)
						tuto = guiOf(pl, "SkiTutorial") -- première touche de manette : l'interface est reconstruite pour ce périphérique
						local card = tuto and ctx:findGui(pl, "Card", tuto)
						ctx:step("B ne passe pas le tutoriel (prime conservée)", card ~= nil and E.Layout.shown(card))
					end
				end
				-- passer le tutoriel par SON bouton
				local buttons = tuto and ctx:findGui(pl, "Buttons", tuto)
				local skipped = false
				for _, d in if buttons then table.clone(rawget(buttons, "_ch")) else {} do
					if E.isA(d, "GuiButton") and E.Layout.shown(d) and string.find(string.lower(P(d).Name), "skip") then
						local ok, why = J.press(ctx, pl, d)
						ctx:step("« Passer » le tutoriel", ok, why)
						skipped = ok
						break
					end
				end
				ctx:run(1)
				ctx:step("tutoriel passé", skipped or tuto == nil)
				audit(pl, id, "écran de jeu (menu fermé)")

				-- ouverture par le périphérique
				if id == "manette" then
					J.padTap(ctx, pl, "ButtonStart")
					ctx:run(0.4)
					ctx:step("Start reste au menu Roblox (jamais reçu par le jeu)", not menuOpen(pl))
					J.padTap(ctx, pl, "DPadDown")
				elseif id == "clavier" then
					J.keyTap(ctx, pl, "M")
				else
					local ok, why = J.press(ctx, pl, ctx:findGui(pl, "OpenMenu"))
					ctx:step("bouton MENU touché", ok, why)
				end
				ctx:run(0.6)
				ctx:step("le menu s'ouvre", menuOpen(pl))
				if not menuOpen(pl) then
					return
				end
				local menu = guiOf(pl, "SkiMenu")
				for i, screen in SCREENS do
					ctx:run(1.2)
					audit(pl, id, ("menu, écran %d (%s)"):format(i, screen), menu)
					if id == "clavier" then
						J.keyTap(ctx, pl, "E")
					elseif id == "manette" then
						J.padTap(ctx, pl, "ButtonR1")
					else
						-- au doigt : bouton de navigation suivant (nom Nav_<id> ou texte : premier bouton nommé comme l'écran)
						local nextId = SCREENS[i + 1]
						local target = nextId and (ctx:findGui(pl, "Nav_" .. nextId, menu) or ctx:findGui(pl, nextId, menu))
						if target then
							local ok, why = J.press(ctx, pl, target)
							ctx:step("navigation vers " .. nextId, ok or (why ~= nil and string.find(why, "hors écran") ~= nil), why)
							if not ok then
								ctx:click(target)
							end
						end
					end
				end
				-- fermeture
				if id == "clavier" then
					J.keyTap(ctx, pl, "M")
				elseif id == "manette" then
					for _ = 1, 12 do
						if menuOpen(pl) then
							J.padTap(ctx, pl, "ButtonB")
							ctx:run(0.2)
						end
					end
				else
					local close = ctx:findGui(pl, "CloseMenu", menu) or ctx:findGui(pl, "Close", menu)
					local ok, why = J.press(ctx, pl, close)
					ctx:step("bouton de fermeture touché", ok, why)
				end
				ctx:run(0.6)
				ctx:step("le menu se ferme", not menuOpen(pl))
				ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0)
			end)

			J.section(ctx, id .. "_glisse", label .. " : descente avec ses commandes", function()
				local mark = ctx:mark()
				local def = J.pickTrack(ctx, nil, "verte_sousbois")
				local okG, why = J.goToStart(ctx, pl, def)
				ctx:step("au départ de la piste", okG, why)
				if I.GetAttribute(pl.peer.localPlayer, "Ski_Riding") ~= true then
					ctx:run(1)
				end
				audit(pl, id, "HUD de glisse")
				local p0 = ctx:pos(pl)
				local touch
				if id == "manette" then
					J.trigger(pl, "ButtonR2", 1)
					J.stick(pl, "Thumbstick1", 0, 1)
				elseif id == "clavier" then
					J.key(pl, "W", true)
				else
					local vp = pl.peer.viewport
					touch = E.Input.touchBegin(pl.peer, vp.X * 0.2, vp.Y * 0.6)
					ctx:run(0.1)
					E.Input.touchMove(pl.peer, touch, vp.X * 0.2, vp.Y * 0.6 - 60)
				end
				ctx:run(6)
				-- saut par le périphérique
				local jumped = false
				local function jump(down: boolean)
					if id == "manette" then
						J.pad(pl, "ButtonA", down)
					elseif id == "clavier" then
						J.key(pl, "Space", down)
					else
						local b = ctx:findGui(pl, "Saut", guiOf(pl, "GlisseHud"))
						if down and b then
							local x, y = J.center(b)
							pl._jump = E.Input.touchBegin(pl.peer, x, y)
							ctx:step("le doigt atteint le bouton Saut", pl._jump.target == b, pl._jump.target and E.fullName(pl._jump.target) or "rien")
						elseif pl._jump then
							E.Input.touchEnd(pl.peer, pl._jump)
							pl._jump = nil
						end
					end
				end
				jump(true)
				ctx:run(0.4)
				jump(false)
				for _ = 1, 20 do
					ctx:run(0.05)
					local gap = J.groundGap(ctx, pl)
					if gap and gap > 0.8 then
						jumped = true
					end
				end
				if touch then
					E.Input.touchEnd(pl.peer, touch)
				elseif id == "manette" then
					J.trigger(pl, "ButtonR2", 0)
					J.stick(pl, "Thumbstick1", 0, 0)
				else
					J.key(pl, "W", false)
				end
				local p1 = ctx:pos(pl)
				local d = if p0 and p1 then Kit.dist2(p0, p1) else 0
				ctx:step("la glisse avance avec ces commandes (≥ 40 studs)", d >= 40, ("%.0f studs"):format(d))
				ctx:step("le saut décolle", jumped)
				local flagged = ctx:warningsSince(mark, "AntiExploit")
				ctx:step("aucune alerte AntiExploit", #flagged == 0, flagged[1] or "")
				ctx:step("aucune erreur", #ctx:errorsSince(mark) == 0)
			end)
		end
	end,
}
