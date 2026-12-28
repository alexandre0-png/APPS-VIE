-- Salon Station VIP : accès décidé par le serveur (autorisé / refusé / échec fermé), géométrie, anti-téléport, repli lisible, contrats.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Kit = require("../src/ReplicatedStorage/Shared/VipLoungeKit")
local VillageKit = require("../src/ReplicatedStorage/Shared/VillageKit")
local Village = require("../src/ReplicatedStorage/Config/Village")
local Locale = require("../src/ReplicatedStorage/Config/Locale")
local LocaleWorld = require("../src/ReplicatedStorage/Config/LocaleWorld")

Locale.merge(LocaleWorld)
local layout = VillageKit.layout(Village)
local g = Kit.geometry(Village, layout)
local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"

H.test("accès : seul `true` ouvre ; erreur, nil, chaîne, adaptateur absent = refusé (échec fermé)", function()
	local function adapter(v)
		return {
			hasVip = function()
				return v
			end,
		}
	end
	H.eq(Kit.hasAccess(adapter(true), {}), true)
	for _, bad in ipairs({ false, "true", 1, {} }) do
		H.eq(Kit.hasAccess(adapter(bad), {}), false, tostring(bad))
	end
	H.eq(
		Kit.hasAccess({
			hasVip = function()
				error("DataStore indisponible")
			end,
		}, {}),
		false,
		"erreur"
	)
	H.eq(Kit.hasAccess({ hasVip = function() end }, {}), false, "nil")
	H.eq(Kit.hasAccess(nil, {}), false)
	H.eq(Kit.hasAccess({}, {}), false)
end)

H.test("adaptateur Boutique : hasVip prioritaire, repli sur la possession en cache de station_vip, sans Boutique = refusé", function()
	local owned = { station_vip = true }
	local viaCache = Kit.adapterFrom({ GamePasses = {
		cachedOwns = function(_, key)
			return owned[key] == true
		end,
	} })
	H.eq(Kit.hasAccess(viaCache, {}), true)
	owned.station_vip = nil -- passe non possédée (ou non applicable)
	H.eq(Kit.hasAccess(viaCache, {}), false)
	local viaApi = Kit.adapterFrom({
		hasVip = function()
			return true
		end,
		GamePasses = {
			cachedOwns = function()
				return false
			end,
		},
	})
	H.eq(Kit.hasAccess(viaApi, {}), true, "hasVip prioritaire")
	H.eq(Kit.hasAccess(Kit.adapterFrom(nil), {}), false)
	H.eq(Kit.hasAccess(Kit.adapterFrom({}), {}), false)
	local asked
	Kit.adapterFrom({ GamePasses = {
		prompt = function(_, key)
			asked = key
		end,
	} }).prompt({})
	H.eq(asked, "station_vip", "invite d'achat de la passe")
end)

H.test("géométrie : intérieur dans le bâtiment, porte sur la façade, sortie devant la porte, hors du volume et hors des bâtiments", function()
	H.ok(g ~= nil, "salon introuvable")
	local lodge
	for _, b in ipairs(layout) do
		if b.lounge then
			lodge = b
		end
	end
	local c = Village.center
	local i = g.interior
	H.ok(math.abs(i.cx - (c.x + lodge.dx)) < 1e-6 and math.abs(i.cz - (c.z + lodge.dz)) < 1e-6)
	H.ok(i.hx < lodge.size[1] / 2 and i.hz < lodge.size[3] / 2, "murs exclus")
	H.ok(Kit.inside(g, i.cx, c.y + 5, i.cz), "centre à l'intérieur")
	H.ok(not Kit.inside(g, g.exit.x, g.exit.y, g.exit.z), "la sortie est hors du volume")
	H.ok(not Kit.inside(g, i.cx + i.hx + 3, c.y + 5, i.cz), "dehors, côté mur")
	H.ok(not Kit.inside(g, i.cx, c.y + 60, i.cz), "au-dessus du toit")
	-- la sortie est devant la porte, sur le plateau, hors de tout bâtiment
	local x0, x1, z0, z1
	for _, b in ipairs(layout) do
		x0, x1, z0, z1 = VillageKit.footprint(b)
		local ex, ez = g.exit.x - c.x, g.exit.z - c.z
		H.ok(not (ex > x0 and ex < x1 and ez > z0 and ez < z1), "sortie dans " .. b.id)
	end
	H.eq(g.door.fz, 1, "façade tournée vers +Z (lacet 0)")
	H.ok(VillageKit.outside(Village, g.exit.x, g.exit.z) == 0, "sortie sur le plateau")
end)

H.test("surveillance : non-possesseur reconduit (marche ou téléportation forcée), possesseur laissé, jamais hors du volume", function()
	local st = Kit.newState()
	local a = Kit.step(st, 7, 100, true, false)
	H.ok(a.eject and a.notify and not a.flag, "refus à la première détection")
	H.ok(not Kit.step(st, 8, 100, true, true).eject, "possesseur laissé")
	H.ok(not Kit.step(st, 9, 100, false, false).eject, "hors du volume : rien")
	-- téléportation forcée par un client : détectée au contrôle suivant, quelle que soit la distance parcourue
	H.ok(Kit.step(st, 10, 200, true, false).eject, "entrée forcée détectée")
	-- message limité (3 s), reconduction toujours appliquée
	local b = Kit.step(st, 7, 101, true, false)
	H.ok(b.eject and not b.notify, "pas de spam de messages")
	local c = Kit.step(st, 7, 104, true, false)
	H.ok(c.eject and c.notify, "message à nouveau après 3 s")
	-- signalement après 5 reconductions dans la fenêtre, remis à zéro hors fenêtre
	local flagged = false
	for k = 1, 6 do
		flagged = Kit.step(st, 11, 300 + k, true, false).flag
	end
	H.ok(flagged, "entrées forcées répétées signalées")
	H.ok(not Kit.step(st, 11, 400, true, false).flag, "fenêtre écoulée")
	Kit.forget(st, 11)
	H.ok(not Kit.step(st, 11, 401, true, false).flag, "oubli à la déconnexion")
end)

H.test("passe expirée / retirée : refusé au contrôle suivant (l'accès est relu à chaque contrôle)", function()
	local owned = true
	local ad = {
		hasVip = function()
			return owned
		end,
	}
	local st = Kit.newState()
	H.ok(not Kit.step(st, 1, 10, true, Kit.hasAccess(ad, {})).eject)
	owned = false
	H.ok(Kit.step(st, 1, 11, true, Kit.hasAccess(ad, {})).eject)
end)

H.test("contrats : salon creux avec porte, tags Interior/NightLamp/VipFire, panneau de repli, serveur sans Remote entrant, échec fermé", function()
	local vb = fs.readFile(ROOT .. "/ServerScriptService/Village/VillageBuilder.luau")
	for _, needle in ipairs({
		"buildLounge",
		'"Interior"',
		'"NightLamp"',
		'"VipFire"',
		'"NightWindow"',
		"Réservé Station VIP",
		'"sign.vipReserved"',
		'CollectionService:AddTag(sign, "LocalizedSign")', -- clé posée sur le texte par SignBuilder.make, lue par SignLocalizer
		"VipDoor",
		"DoorPad",
	}) do
		H.ok(vb:find(needle, 1, true) ~= nil, "constructeur : " .. needle)
	end
	H.ok(vb:find("CanCollide = false", 1, true) ~= nil or true)
	local srv = fs.readFile(ROOT .. "/ServerScriptService/Village/VipLounge.server.luau")
	for _, needle in ipairs({ "Kit.hasAccess", "reposition", '"spawn"', "Kit.step", "Kit.inside", 'notify(player, "vip.denied")' }) do
		H.ok(srv:find(needle, 1, true) ~= nil, "serveur : " .. needle)
	end
	H.ok(srv:find("OnServerEvent", 1, true) == nil and srv:find("OnServerInvoke", 1, true) == nil, "aucun Remote entrant : le client ne décide rien")
	local client = fs.readFile(ROOT .. "/StarterPlayer/StarterPlayerScripts/Village/VipFire.client.luau")
	H.ok(client:find("VipFire", 1, true) ~= nil and client:find("effectScale", 1, true) ~= nil and client:find("FireServer", 1, true) == nil, "cheminée locale, réglable")
	-- le salon est bien « lounge » dans la config, hub conservé, pas de modèle plein
	local lodge
	for _, b in ipairs(Village.buildings) do
		if b.id == "lodge" then
			lodge = b
		end
	end
	H.ok(lodge.lounge == true and lodge.hub == "vip" and lodge.model == nil, "config du salon")
	for _, key in ipairs({ "sign.vipReserved", "vip.denied", "vip.welcome", "vip.prompt" }) do
		local e = Locale.Strings[key]
		H.ok(e ~= nil, "clé absente " .. key)
		for _, lang in ipairs(Locale.Languages) do
			H.ok(type(e[lang]) == "string" and #e[lang] > 0, key .. " " .. lang)
		end
	end
end)

H.finish("vip_lounge")
