-- Tests TrailKit : plafond de particules de la traînée selon les réglages du joueur, valeurs hostiles, sélection des plus proches.
local H = require("./lib/harness")
local TrailKit = require("../src/ReplicatedStorage/Shared/TrailKit")
local AmbientKit = require("../src/ReplicatedStorage/Shared/AmbientKit")
local AvatarLook = require("../src/ReplicatedStorage/Shared/AvatarLook")

H.test("plafond cohérent avec le serveur : MaxRate = AvatarLook.TrailMaxRate", function()
	H.eq(TrailKit.MaxRate, AvatarLook.TrailMaxRate)
	for _, r in AvatarLook.TrailRate do
		H.ok(r <= TrailKit.MaxRate)
	end
end)

H.test("débit : réglages au maximum = débit de base plafonné ; échelle basse ou arrêt = coupé", function()
	H.eq(TrailKit.rate(10, 1, 30), 10)
	H.eq(TrailKit.rate(10, 0.5, 30), 5)
	H.eq(TrailKit.rate(500, 1, 30), TrailKit.MaxRate, "valeur serveur hors plafond bornée")
	H.eq(TrailKit.rate(10, 0.05, 30), 0, "échelle sous le minimum")
	H.eq(TrailKit.rate(10, 0, 30), 0)
	H.eq(TrailKit.rate(10, 1, 2), 0, "à l'arrêt : coupé")
	H.eq(TrailKit.rate(0, 1, 30), 0)
	H.eq(TrailKit.rate(-5, 1, 30), 0)
	H.ok(TrailKit.rate(14, 2, 30) <= TrailKit.MaxRate, "échelle > 1 bornée")
end)

H.test("débit : valeurs hostiles (nil, NaN, inf, chaîne) = 0, jamais d'erreur", function()
	local nan = 0 / 0
	for _, bad in { nan, math.huge, -math.huge, "10", {}, true } do
		H.eq(TrailKit.rate(bad, 1, 30), 0)
		H.eq(TrailKit.rate(10, bad, 30), 0)
		H.eq(TrailKit.rate(10, 1, bad), 0)
	end
	H.eq(TrailKit.rate(nil, nil, nil), 0)
end)

H.test("avec les réglages réels : qualité 1 / réduction d'effets / particules à 0 réduisent ou coupent", function()
	local full = AmbientKit.effectScale(4, false, 1)
	local low = AmbientKit.effectScale(1, false, 1)
	local reduced = AmbientKit.effectScale(4, true, 1)
	local off = AmbientKit.effectScale(4, false, 0)
	H.ok(TrailKit.rate(12, full, 30) > TrailKit.rate(12, low, 30))
	H.ok(TrailKit.rate(12, reduced, 30) <= math.floor(12 * 0.3))
	H.eq(TrailKit.rate(12, off, 30), 0)
	-- plafond de particules vivantes par émetteur
	H.ok(TrailKit.MaxRate * TrailKit.Lifetime <= 16)
end)

H.test("traînées des autres : coupées en réduction d'effets ou échelle basse", function()
	H.eq(TrailKit.showOthers(1, false), true)
	H.eq(TrailKit.showOthers(1, true), false)
	H.eq(TrailKit.showOthers(0.2, false), false)
	H.eq(TrailKit.showOthers(nil, false), false)
	H.eq(TrailKit.showOthers(0 / 0, false), false)
end)

H.test("couleur : composantes finies 0..1 seulement", function()
	H.eq(TrailKit.validColor(0, 0.5, 1), true)
	H.eq(TrailKit.validColor(1.2, 0, 0), false)
	H.eq(TrailKit.validColor(-0.1, 0, 0), false)
	H.eq(TrailKit.validColor(0 / 0, 0, 0), false)
	H.eq(TrailKit.validColor("a", 0, 0), false)
	H.eq(TrailKit.validColor(nil, 0, 0), false)
end)

H.test("pickOthers : les plus proches, stable aux égalités, entrées invalides ignorées, au plus MaxOthers", function()
	local entries = {}
	for i = 1, 20 do
		table.insert(entries, { id = "p" .. i, dist = (i % 5) * 10 })
	end
	table.insert(entries, { id = "bad", dist = 0 / 0 })
	table.insert(entries, 7 :: any)
	local pick = TrailKit.pickOthers(entries)
	local n = 0
	for id in pick do
		n += 1
		H.ok(id ~= "bad")
	end
	H.eq(n, TrailKit.MaxOthers)
	H.eq(pick.p5, true, "distance 0")
	H.eq(pick.p1, true, "distance 10 : égalité départagée par id (p1, p11)")
	H.eq(pick.p6, nil, "p6 hors sélection (budget atteint)")
	local again = TrailKit.pickOthers(entries)
	for id in pick do
		H.ok(again[id], "déterministe")
	end
	H.eq(next(TrailKit.pickOthers({})), nil)
	H.eq(next(TrailKit.pickOthers(nil :: any)), nil)
	H.eq(next(TrailKit.pickOthers(entries, 0)), nil)
end)

H.finish("trail_kit")
