--!nocheck
-- Écran Jouer : modes à plusieurs grisés tant que le serveur n'a pas assez de joueurs, rouverts à l'arrivée du dernier (vrai client, émulateur).
local H = require("./lib/harness")
local B = require("./lib/ui_emu")
local I, P = B.I, B.P
local ctx = B.boot({})
B.floor(ctx)
local pl = B.phone(ctx, 3100, B.PHONES[2])
assert(B.ready(ctx, pl), "interface non construite")
local menu = B.open(ctx, pl, "play")
local function mode(name: string)
	local cell = ctx:findGui(pl, "Mode_" .. name, menu)
	return ctx:findGui(pl, "Battle_" .. name, cell), ctx:findGui(pl, "MinPlayers", cell)
end

H.test("seul : bataille et concours grisés, effectif affiché, un clic n'inscrit pas", function()
	local btn, label = mode("ffa")
	H.eq(P(btn).Active, false)
	H.ok(string.find(P(label).Text, "3", 1, true) and string.find(P(label).Text, "1", 1, true), P(label).Text)
	local states = ctx:listen(pl, "BattleState")
	ctx:click(btn)
	ctx:run(3)
	H.eq(#states, 0, "aucune file ouverte")
	H.eq(P(btn).Active, false, "toujours grisé après l'envoi")
	local join = ctx:findGui(pl, "JoinFreestyle", menu)
	H.ok(join == nil or P(join).Active == false, "concours")
end)

H.test("à trois : la mêlée se rouvre, le mode à quatre reste grisé ; un départ la referme", function()
	local a, b = B.phone(ctx, 3101, B.PHONES[2]), B.phone(ctx, 3102, B.PHONES[2])
	ctx:run(3)
	H.eq(P((mode("ffa"))).Active, true)
	H.eq(P((mode("teams"))).Active, false)
	ctx:leave(b)
	ctx:run(2)
	H.eq(P((mode("ffa"))).Active, false)
	local _ = a
end)
H.finish("jouer_effectif")
