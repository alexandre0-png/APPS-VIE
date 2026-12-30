-- Allègement pour téléphone moyen (2026-12-30) : sapins plantés à LOD, détails et mobilier masqués au loin, temps de forêt plafonné, équipement des
-- autres joueurs, figurants groupés, textes à 10 Hz, pièces de façade détruites, rapport de performance groupé. Les qualités 3 et 4 ne changent pas.
-- Tout est CALCULÉ ou relu : aucune image par seconde n'est mesurée. Exécution des scripts réels : campagne « mobile » de l'émulateur.
local fs = require("@lune/fs")
local H = require("./lib/harness")
local Parts = require("./data/model_parts")
local VillageBench = require("../tools/lib/village_bench")
local Descent = require("../tools/lib/forest_descent")
local AvatarLook = require("../src/ReplicatedStorage/Shared/AvatarLook")
local DecorFit = require("../src/ReplicatedStorage/Shared/DecorFit")
local PerfKit = require("../src/ReplicatedStorage/Shared/PerfKit")
local PerfBudget = require("../src/ReplicatedStorage/Config/PerfBudget")
local Equipment = require("../src/ReplicatedStorage/Config/Equipment")
local Forest = require("../src/ReplicatedStorage/Config/Forest")
local Village = require("../src/ReplicatedStorage/Config/Village")

local ROOT = if fs.isDir("src") then "src" else "jeu-ski/src"
local CLIENT = ROOT .. "/StarterPlayer/StarterPlayerScripts/"
local function has(src: string, needles: { string }, where: string)
	for _, n in needles do
		H.ok(src:find(n, 1, true) ~= nil, where .. " : " .. n)
	end
end

H.test("bilan : au moins 30 % de triangles fixes en moins en qualité 1 et 2, rien ne change en qualité 3 et 4", function()
	for _, s in VillageBench.spots do
		for q = 1, 4 do
			local a, b = VillageBench.scene(s, q, false), VillageBench.scene(s, q, true)
			print(("  [compte] %s q%d : %d -> %d triangles, %d -> %d pièces"):format(s.name, q, a.tris, b.tris, a.parts, b.parts))
			if q <= 2 then
				H.ok(b.tris <= a.tris * 0.7 and b.parts <= a.parts * 0.75, s.name .. " q" .. q)
			else
				H.ok(a.tris == b.tris and a.parts == b.parts, s.name .. " q" .. q .. " : aspect inchangé")
			end
		end
	end
end)

H.test("sapins plantés : posés par le client, variantes livrées, détail complet dès la qualité 3", function()
	H.ok(#Village.plantings == 11)
	for _, p in Village.plantings do
		H.ok(DecorFit.clientSwapped(p.model) and Forest.hasLod[p.model] == true, p.model)
		H.ok(Parts[p.model .. "_LOD1"] ~= nil and Parts[p.model .. "_LOD2"] ~= nil, p.model .. " : variantes")
	end
	H.ok(not DecorFit.clientSwapped("Chalet_A") and not DecorFit.clientSwapped("Banc"))
	H.eq(PerfBudget.Plantings.fullFromQuality, 3)
	local src = fs.readFile(CLIENT .. "World/PlantingVisuals.client.luau")
	has(src, { "RenderFidelity.Precise", "ForestPlan.refreshVariant", "PerfKit.forestCaps", "GetInstanceRemovedSignal", "lod.lod.cull = math.huge" }, "PlantingVisuals")
	local place, drop, hide = src:find("m.Parent = root", 1, true), src:find("w.p.shown:Destroy()", 1, true), src:find("w.part.Transparency = 1", 1, true)
	H.ok(place and drop and hide and place < drop and place < hide, "le nouveau modèle entre avant que l'ancien ou le tronc disparaisse")
	H.ok(src:find("FireServer", 1, true) == nil)
end)

H.test("détails : jamais un mur, un toit, un vitrage, une lueur, de la neige ni un objet utile ; mobilier entier ; triangles exacts", function()
	for name, list in Parts do
		local hidden, all = 0, 0
		for _, p in list do
			all += p[5]
			if DecorFit.isDetail(name, p[1], p[2], p[3], p[4]) then
				hidden += p[5]
				if not DecorFit.FURNITURE[name] then
					H.ok(not DecorFit.castsShadow(p[1], p[2], p[3], p[4]), name .. "." .. p[1])
					for _, keep in { "Fenetres", "Vitre", "Lueur", "Neige", "Murs", "Toit" } do
						H.ok(string.sub(p[1], 1, #keep) ~= keep, name .. "." .. p[1])
					end
				end
			end
		end
		if DecorFit.FURNITURE[name] then
			H.eq(hidden, all, name .. " : masqué en entier, pas de neige qui flotte")
			H.eq(PerfBudget.DetailTris[name], nil)
		else
			H.eq(PerfBudget.DetailTris[name] or 0, hidden, name .. " : PerfBudget.DetailTris")
		end
	end
	for _, name in { "Lampadaire", "Fontaine", "Dameuse", "Net_Fence_8", "Sign_Trail_Red", "Pole_Marker", "Mur_Neige_A", "Pylon_Lift_A", "Rocher_C", "Tree_Fir_A" } do
		for _, p in Parts[name] do
			H.ok(not DecorFit.isDetail(name, p[1], p[2], p[3], p[4]), name)
		end
	end
	has(fs.readFile(ROOT .. "/ServerScriptService/Tracks/DecorSwap.luau"), { "not d.CanCollide", 'FindFirstChildWhichIsA("ProximityPrompt", true) == nil' }, "DecorSwap")
	has(fs.readFile(CLIENT .. "World/DetailClient.client.luau"), { "LocalTransparencyModifier", "PerfKit.decorQuality", "GetInstanceAddedSignal", "GetInstanceRemovedSignal" }, "DetailClient")
end)

H.test("masquage au loin : 120 studs, retour à 100, jamais en qualité 3 ou 4", function()
	local D, G = PerfBudget.Details, PerfBudget.RemoteGear
	H.ok(D.beyond == 120 and D.band == 20 and D.intervalSec == 0.5 and G.beyond == 90)
	H.ok(not PerfKit.hideFar(D, 2, false, 119) and PerfKit.hideFar(D, 2, false, 121))
	H.ok(PerfKit.hideFar(D, 1, true, 101) and not PerfKit.hideFar(D, 1, true, 99))
	H.ok(not PerfKit.hideFar(D, 3, true, 900) and not PerfKit.hideFar(G, 4, true, 900))
end)

H.test("[PerfSys] ne compte pas ce qui est masqué", function()
	local function node(class: string, name: string, over: any?, children: any?)
		local n = { Name = name, Transparency = 0, LocalTransparencyModifier = 0, attrs = {} }
		for k, v in over or {} do
			n[k] = v
		end
		n.IsA = function(_, c)
			return c == class or (c == "BasePart" and class ~= "Model")
		end
		n.GetChildren = function()
			return children or {}
		end
		n.GetAttribute = function(_, k)
			return n.attrs[k]
		end
		return n
	end
	local function tris(n): number
		return PerfKit.treeTris(PerfBudget, n)
	end
	H.eq(tris(node("Model", "Chalet_A")), 4215)
	H.eq(tris(node("Model", "Chalet_A", { attrs = { [PerfKit.HIDDEN] = true } })), 4215 - PerfBudget.DetailTris.Chalet_A)
	H.eq(tris(node("Model", "Banc", { attrs = { [PerfKit.HIDDEN] = true } })), 0, "mobilier masqué en entier")
	H.eq(tris(node("MeshPart", "Masque_Coque", { LocalTransparencyModifier = 1 })), 0)
	H.eq(tris(node("Part", "Repere", { Transparency = 1 })), 0)
	H.eq(tris(node("Part", "Cable")), 12)
	local _, uses = string.gsub(fs.readFile(CLIENT .. "Perf/PerfSys.client.luau"), "PerfKit%.drawn", "")
	H.eq(uses, 3, "systèmes, village et monde")
end)

H.test("temps de forêt : 4 et 10 ms au plus en qualité 1 et 2, inchangé au-dessus ; une descente à 100 studs/s reste servie", function()
	for q = 1, 4 do
		local build, fill = PerfKit.forestTime(PerfBudget, q, "build"), PerfKit.forestTime(PerfBudget, q, "fill")
		H.eq(build.max, if q <= 2 then 4 else 8)
		H.eq(fill.max, if q <= 2 then 10 else 20)
		H.ok(build.min <= build.max and fill.min <= fill.max)
		H.ok(PerfKit.forestTime(PerfBudget, q, "idle") == PerfBudget.ForestTime.idle)
	end
	for _, track in { "noire_couloir", "bleue_vallee" } do
		for q = 1, 2 do
			local opts = {
				quality = q,
				fps = 30,
				speed = 100,
				slow = 3,
				times = function(key)
					return PerfKit.forestTime(PerfBudget, q, key)
				end,
			}
			-- coûts chronométrés sur cette machine : une charge passagère fausse la mesure, elle est refaite trois fois au plus
			local r = Descent.run(track, opts)
			for _ = 1, 2 do
				if r.near < PerfBudget.Forest[q].lod1 then
					Descent.reset()
					r = Descent.run(track, opts)
				end
			end
			print(("  [simulé] %s q%d, 30 i/s, appareil 3 fois plus lent : bloc manquant le plus proche à %.0f studs"):format(track, q, r.near))
			H.ok(r.near >= PerfBudget.Forest[q].lod1, track .. " q" .. q .. " : bloc manquant à " .. r.near)
		end
	end
	has(fs.readFile(CLIENT .. "Forest/ForestClient.client.luau"), { 'PerfKit.forestTime(PerfBudget, currentQuality(), if hurry then "fill" else "build")' }, "ForestClient")
end)

H.test("équipement des autres joueurs : petites pièces seulement ; casque, bottes, skis et planche toujours affichés ; jamais le joueur local", function()
	for _, n in { "Masque_Coque", "Sac_Sangle", "BatonG_Coque", "BatonD", "Accessoire_Coque", "FixationG_Metal", "FixationD" } do
		H.ok(AvatarLook.isSmallGear(n), n)
	end
	for _, n in { "Casque_Coque", "Casque", "BotteG_Coque", "SkiG_Coque", "SkiD", "Planche_Noir", "Head", "UpperTorso", "Sacoche" } do
		H.ok(not AvatarLook.isSmallGear(n), n)
	end
	H.ok(Equipment.Models.Equip_Masque ~= nil)
	has(fs.readFile(CLIENT .. "World/RemoteGearClient.client.luau"), { "p == localPlayer", "AvatarLook.isSmallGear(part.Name)", "PerfKit.hideFar(cfg" }, "RemoteGearClient")
end)

H.test("figurants : un seul déplacement groupé par image, transparence écrite sur changement, pose une image sur deux en qualité 1 et 2", function()
	H.eq(table.concat(PerfBudget.DollPoseEvery, ","), "2,2,1,1")
	for _, f in { "Ambient/NpcSkiers", "Ambient/Pedestrians" } do
		local src = fs.readFile(CLIENT .. f .. ".client.luau")
		local _, flushes = string.gsub(src, "batch:flush%(Workspace%)", "")
		H.eq(flushes, 1, f)
		local step = src:sub((src:find("local function place(", 1, true)))
		H.ok(step:find("%.CFrame = ") == nil, f .. " : plus d'écriture de CFrame pièce par pièce")
	end
	has(fs.readFile(CLIENT .. "Ambient/NpcSkiers.client.luau"), { "if fade == sk.fade then" }, "NpcSkiers")
	has(fs.readFile(CLIENT .. "Ambient/Pedestrians.client.luau"), { "if vis == ped.vis then" }, "Pedestrians")
	local doll = fs.readFile(CLIENT .. "Anim/AnimDoll.luau")
	H.ok(doll:find("self.parts[j].CFrame", 1, true) == nil and doll:find("hrp * self.rel[j]", 1, true) ~= nil, "la poupée avance même quand sa pose attend")
end)

H.test("textes : 10 par seconde et sur changement ; flèche de dégâts et boussole à chaque image ; panneaux de course à 260 studs", function()
	H.ok(PerfBudget.Hud.textHz == 10 and PerfBudget.Hud.chronoFrameFrom == 3)
	local battle = fs.readFile(CLIENT .. "Battle/BattleClient.client.luau")
	local texts = battle:match("local function refreshTexts.-\nend\n") or ""
	H.ok(#texts > 500 and texts:find("%.Text = ") == nil and texts:find("hurtArrow", 1, true) == nil)
	local loop = battle:sub((battle:find("RunService.RenderStepped:Connect(function(dt)", 1, true)))
	H.ok(loop:find("hurtArrow.Rotation = angle", 1, true) ~= nil and loop:find("textAcc >= TEXT_PERIOD", 1, true) ~= nil)
	H.ok(battle:find('put(gui, "Enabled"', 1, true) == nil, "gui.Enabled est aussi coupé en fin de match : jamais mémorisé")
	local hud = fs.readFile(CLIENT .. "UIController/HudView.luau")
	local refresh = hud:match("local function refresh%(dt.-\n\tend\n") or ""
	H.ok(refresh:find("\n\t\trefreshCompass(texts)", 1, true) ~= nil, "boussole hors du plafond de cadence")
	has(fs.readFile(CLIENT .. "Battle/RaceScenery.client.luau"), { "local PANEL_DISTANCE = 260", "sg.MaxDistance = PANEL_DISTANCE", "local function setCounter" }, "RaceScenery")
end)

H.test("pièces de façade : détruites après un remplacement réussi seulement ; corps, cheminée, tags et pavés d'arène gardés", function()
	local swap = fs.readFile(ROOT .. "/ServerScriptService/Tracks/DecorSwap.luau")
	local rule = swap:match("local function spent.-\nend\n") or ""
	has(rule, { "p ~= keep", "PlaceholderBuilding", "not p.CanCollide", "#p:GetChildren() == 0", "#CollectionService:GetTags(p) == 0" }, "règle")
	local failed, destroyed = swap:find("if not ok then\n\t\treturn false\n\tend\n\tplaceholder:SetAttribute", 1, true), swap:find("spent(p, body)", 1, true)
	H.ok(failed and destroyed and failed < destroyed, "après la pose du modèle")
	local wall = swap:match("local function swapWall.-\nend\n") or ""
	H.ok(#wall > 500 and wall:find("slab:Destroy", 1, true) == nil and wall:find("slab.Transparency", 1, true) == nil, "murs d'arène")
end)

H.test("rapport de performance : p10, qualité et décor appliqués, tactile ; groupes bornés, aucun joueur mémorisé", function()
	local fps, p10 = PerfKit.reportFps({ 30, 30, 30, 30, 30, 30, 30, 30, 12, 10 })
	H.ok(math.abs(fps - 26.2) < 1e-6 and p10 == 12)
	H.eq(PerfKit.reportFps({}), nil)
	local client = fs.readFile(CLIENT .. "PerfReporter.client.luau")
	has(client, { '"Ski_Quality"', '"Ski_DecorCap"', '"Ski_PerfReady"', "WindowFocusReleased" }, "PerfReporter")
	for _, word in { "UserId", "DisplayName", "player.Name", "LocaleId" } do
		H.ok(client:find(word, 1, true) == nil, "donnée personnelle : " .. word)
	end
	-- ClientPerf : `script.Parent` remplacé par un faux chargeur
	local src = fs.readFile(ROOT .. "/ServerScriptService/Analytics/ClientPerf.luau"):gsub("require%(script%.Parent%.PerfStats%)", "PERF_STATS")
	local luau = require("@lune/luau")
	local ClientPerf = luau.load(luau.compile(src), { debugName = "ClientPerf", environment = { PERF_STATS = require("../src/ServerScriptService/Analytics/PerfStats") } })()
	local c = ClientPerf.new()
	H.eq(ClientPerf.format(c:summary()), nil)
	for i = 1, 1000 do
		c:push(20 + i % 3, 14, 900, 2, 1, true)
	end
	c:push(60, 55, 2000, 3, 3, false)
	local s = c:summary()
	H.ok(s["tactile q2"].n == ClientPerf.CAPACITY and s["tactile q2"].p10 == 14 and s["tactile q2"].decor == 1 and s["pc q3"].fps == 60)
	H.eq(ClientPerf.format({ ["pc q3"] = s["pc q3"] }), "[Perf] clients | pc q3 : fps 60, p10 55 (pire 55), 2000 Mo, décor 3 (n=1)")
	local groups = 0
	for q = 1, 4 do
		c:push(30, 30, 1, q, q, true)
		c:push(30, 30, 1, q, q, false)
	end
	for _ in c.groups do
		groups += 1
	end
	H.eq(groups, 8)
end)

H.finish("perf_mobile")
