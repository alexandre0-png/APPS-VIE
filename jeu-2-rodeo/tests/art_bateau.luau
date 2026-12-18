-- Tests Lune du lot « bateau » V5 (art bible V3) : manifeste Blender, limites AssetGauge, nommage Nom__RRGGBB, ids
-- Approved, coherence des mesures avec le plan ZooDeck (pose de la coque et du canon), branchement avec repli procedural.
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Assets = require("../src/ReplicatedStorage/WildRush/Assets")
local AssetGauge = require("../src/ReplicatedStorage/WildRush/AssetGauge")
local ZooDeck = require("../src/ReplicatedStorage/WildRush/ZooDeck")
local LaunchSeq = require("../src/ReplicatedStorage/WildRush/LaunchSeq")

local passed, failed = 0, 0
local function check(name: string, cond: any)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function near(a, b, eps)
	return type(a) == "number" and type(b) == "number" and math.abs(a - b) <= (eps or 1e-3)
end

local DIR = "art/out/bateau"
check("manifeste du lot present", fs.isFile(DIR .. "/manifest_bateau.json"))
check("ids du lot presents", fs.isFile(DIR .. "/ids_bateau.json"))
local M = serde.decode("json", fs.readFile(DIR .. "/manifest_bateau.json"))
local IDS = serde.decode("json", fs.readFile(DIR .. "/ids_bateau.json"))

local MODELS = {
	boat_s1 = "boat",
	boat_s2 = "boat",
	boat_s3 = "boat",
	launch_cannon = "cannon",
	cloud_a = "sky",
	cloud_b = "sky",
	cloud_c = "sky",
	cloud_d = "sky",
	farship_a = "sky",
	farship_b = "sky",
	farship_c = "sky",
}
local LIMIT = { boat = ZooDeck.BoatBudget, cannon = 12, sky = 20 }

-- 1. MANIFESTE : limites, nommage, pieces nommees pour le code -----------------------------------------------------------
for name, kind in pairs(MODELS) do
	local m = M[name]
	check(name .. " : dans le manifeste", m ~= nil)
	if m then
		check(
			string.format(
				"%s : %d pieces <= %d (et <= Structure %d)",
				name,
				m.parts,
				LIMIT[kind],
				AssetGauge.Families.Structure.MaxParts
			),
			m.parts >= 1 and m.parts <= LIMIT[kind] and m.parts <= AssetGauge.Families.Structure.MaxParts
		)
		check(name .. " : <= 10 000 triangles par piece (limite MeshPart)", m.maxPartTris <= 10000)
		local named, helices, tube, affut = true, 0, false, false
		for _, n in ipairs(m.names) do
			named = named and (n:match("^[%a][%w_]*__%x%x%x%x%x%x$") ~= nil)
			if n:sub(1, 6) == "Helice" then
				helices += 1
			end
			tube = tube or n:match("^Tube__") ~= nil
			affut = affut or n:match("^Affut__") ~= nil
		end
		check(name .. " : noms Nom__RRGGBB", named)
		check(name .. " : nombre de noms = nombre de pieces", #m.names == m.parts)
		if kind == "boat" then
			-- T8 (enclos grands) : le plan du pont est a l'echelle ZooDeck.DeckScale ; le manifeste garde les cotes d'origine
			-- (modele Blender inchange, mis a l'echelle a la pose) : cotes du manifeste x DeckScale = plan
			local K = ZooDeck.DeckScale
			local d = ZooDeck.deck(m.rows)
			check(
				name .. " : helices separees (2 pieces Helice_* par dirigeable)",
				helices == 4 * ZooDeck.blimpsPerSide(d.Length / K)
			)
			check(
				name .. " : longueur de pont = plan ZooDeck (x DeckScale)",
				near(m.deckLength * K, d.Length) and near(m.zFront * K, d.ZFront)
			)
		elseif kind == "cannon" then
			check("canon : pieces Tube et Affut separees", tube and affut)
			check("canon : <= 40 pieces (consigne du lot)", m.parts <= 40)
		end
	end
end

-- 2. IDS : chaque id branche est Approved dans ids_bateau.json ------------------------------------------------------------
local approved = {}
for name, r in pairs(IDS) do
	if type(r) == "table" and r.moderation == "Approved" and r.assetId then
		approved[tostring(r.assetId)] = name
	end
end
local function isApproved(id, expect)
	return approved[tostring(id)] ~= nil and (expect == nil or approved[tostring(id)] == expect)
end
for i, stage in ipairs(Assets.Boat) do
	check("Assets.Boat[" .. i .. "] Approved (boat_s" .. i .. ")", isApproved(stage.Id, "boat_s" .. i))
end
check("Assets.Cannon Approved (launch_cannon)", isApproved(Assets.Cannon, "launch_cannon"))
for i, c in ipairs(Assets.Ambient.Clouds) do
	check("Assets.Ambient.Clouds[" .. i .. "] Approved", isApproved(c.Id, "cloud_" .. string.char(96 + i)))
end
for i, c in ipairs(Assets.Ambient.Ships) do
	check("Assets.Ambient.Ships[" .. i .. "] Approved", isApproved(c.Id, "farship_" .. string.char(96 + i)))
end
check("anciens ids gardes (Assets.Legacy)", #Assets.Legacy.Boat == 3 and type(Assets.Legacy.Cannon) == "number")

-- 3. MESURES d'Assets.lua = manifeste ------------------------------------------------------------------------------------
local function sizeOf(m)
	return { m.max[1] - m.min[1], m.max[3] - m.min[3], m.max[2] - m.min[2] }
end
local function sameSize(a, b)
	return near(a[1], b[1], 0.01) and near(a[2], b[2], 0.01) and near(a[3], b[3], 0.01)
end
for i, stage in ipairs(Assets.Boat) do
	local m = M["boat_s" .. i]
	if m then
		check("etape " .. i .. " : Size = manifeste", sameSize(stage.Size, sizeOf(m)))
		check("etape " .. i .. " : DeckUp = -min z", near(stage.DeckUp, -m.min[3], 0.01))
		check("etape " .. i .. " : DeckZ = -centre y", near(stage.DeckZ, -(m.min[2] + m.max[2]) / 2, 0.01))
		check("etape " .. i .. " : Rows = manifeste", stage.Rows == m.rows)
		check("etape " .. i .. " : echelle du modele = Assets.StudsPerM", near(m.studsPerM, Assets.StudsPerM))
	end
end
local mc = M.launch_cannon
check("canon : Size = manifeste", mc and sameSize(Assets.CannonInfo.Size, sizeOf(mc)))
check("canon : OffZ = -centre y", mc and near(Assets.CannonInfo.OffZ, -(mc.min[2] + mc.max[2]) / 2, 0.01))
check("canon : bas de la boite sur le pont (|min z| < 5 cm)", mc and math.abs(mc.min[3]) < 0.05)
for i, c in ipairs(Assets.Ambient.Clouds) do
	local m = M["cloud_" .. string.char(96 + i)]
	check("nuage " .. i .. " : Size = manifeste", m and sameSize(c.Size, sizeOf(m)))
end
for i, c in ipairs(Assets.Ambient.Ships) do
	local m = M["farship_" .. string.char(96 + i)]
	check("dirigeable " .. i .. " : Size = manifeste", m and sameSize(c.Size, sizeOf(m)))
	check("dirigeable " .. i .. " : longueur selon Z (proue -Z)", c.Size[3] > c.Size[1])
end

-- 4. ETAPES ET POSE SUR LE PLAN ZooDeck ----------------------------------------------------------------------------------
check(
	"etapes : 2, 5 puis 8 rangees (derniere = MaxRows)",
	Assets.Boat[1].Rows == 2 and Assets.Boat[2].Rows == 5 and Assets.Boat[3].Rows == ZooDeck.MaxRows
)
for n = 0, ZooDeck.MaxPens do
	local rows = ZooDeck.rows(n)
	local stage = Assets.Boat[Assets.boatStageForRows(rows)]
	local shown = ZooDeck.stageRows(n, stage.Rows)
	if not (stage.Rows >= rows and shown == stage.Rows and shown * #ZooDeck.Columns >= n) then
		check("etape pour " .. n .. " enclos", false)
	end
end
check("etape par rangees : bornes", Assets.boatStageForRows(0) == 1 and Assets.boatStageForRows(99) == 3)
check("stageRows : jamais moins que rows(n)", ZooDeck.stageRows(20, 2) == ZooDeck.rows(20))
check("stageRows : entree invalide", ZooDeck.stageRows(1, 0 / 0) == ZooDeck.MinRows)

local spm = Assets.StudsPerM
-- T8 : la coque est posee a Assets.StudsPerM x ZooDeck.DeckScale studs par metre (BoatFactory.approvedHull) ; tolerances
-- de pose (proue -2, poupe +2) a la meme echelle
local spmBoat = spm * ZooDeck.DeckScale
for i, stage in ipairs(Assets.Boat) do
	local m = M["boat_s" .. i]
	if m then
		local spm = spmBoat
		local d = ZooDeck.deck(stage.Rows)
		local target = ZooDeck.modelTarget(stage.Size, spm)
		local g = ZooDeck.modelGauge(stage.Size, spm)
		-- apres AssetGauge, le modele mesure target (studs) ; l'echelle retrouvee est spm
		local s = ZooDeck.modelScale(stage.Size, spm, target)
		check("etape " .. i .. " : echelle retrouvee = spm", near(s, spm))
		check(
			"etape " .. i .. " : gabarit AssetGauge accepte la taille attendue",
			AssetGauge.check("Structure", {
				X = stage.Size[1] * spm,
				Y = stage.Size[2] * spm,
				Z = stage.Size[3] * spm,
			}, { Gauge = g, Parts = m.parts })
		)
		check("etape " .. i .. " : hors tolerance => repli", ZooDeck.modelScale(stage.Size, spm, target * 1.2) == nil)
		-- pose : pivot centre-bas ; la proue doit tomber a la pointe du plan, la poupe au bout du pont
		local p = ZooDeck.boatPivot(stage, spm)
		local zMin = p[3] - stage.Size[3] * spm / 2
		local zMax = p[3] + stage.Size[3] * spm / 2
		check(
			string.format("etape %d : proue a la pointe du plan (%.1f vs %.1f)", i, zMin, d.ProwTip),
			zMin <= d.ProwTip + 0.05 and zMin >= d.ProwTip - 2 * ZooDeck.DeckScale
		)
		check(
			string.format("etape %d : poupe au bout du pont (%.1f vs %.1f)", i, zMax, d.ZBack),
			zMax >= d.ZBack - 0.05 and zMax <= d.ZBack + 2 * ZooDeck.DeckScale
		)
		check(string.format("etape %d : dessus du pont a y = 0", i), near(p[2] + stage.DeckUp * spm, 0))
		-- T8 : borne de longueur x DeckScale (avant <= Structure.MaxY 200 a l'echelle 1 ; le garde-fou Structure ne
		-- borne que la HAUTEUR) ; et toujours sous le seuil BOAT_GIANT du diagnostic du hub (400, RenderDiag.hubVerdict)
		check(
			string.format("etape %d : longueur %.0f studs", i, zMax - zMin),
			zMax - zMin <= AssetGauge.Families.Structure.MaxY * ZooDeck.DeckScale and zMax - zMin < 400
		)
		check(
			string.format("etape %d : hauteur %.0f <= Structure.MaxY", i, stage.Size[2] * spm),
			stage.Size[2] * spm <= AssetGauge.Families.Structure.MaxY
		)
	end
end
do
	local info = Assets.CannonInfo
	local p = ZooDeck.cannonPivot(4, info, spm)
	check("canon : origine du plan sur ZooDeck.deck().CannonZ", near(p[3] + info.OffZ * spm, ZooDeck.deck(4).CannonZ))
	-- canon V6 (retours v98 S14 « plus grand, plus lisible ») : 12,7 studs ; fourchette relevee de 8-12 a 10-15 studs
	check(
		"canon : longueur ~ plan (10 a 15 studs)",
		ZooDeck.modelTarget(info.Size, spm) >= 10 and ZooDeck.modelTarget(info.Size, spm) <= 15
	)
	-- la bouche du modele (tourillon a y = 3, bouche a CannonMuzzle le long de l'axe) tient dans la boite du modele
	local _, plan = ZooDeck.cannonPlan(4)
	local front = ZooDeck.cannonPivot(4, info, spm)[3] - info.Size[3] * spm / 2
	check(
		string.format("canon : bouche du plan au bout du tube (%.2f vs %.2f)", plan.Muzzle[3], front),
		plan.Muzzle[3] >= front - 0.05 and plan.Muzzle[3] <= front + 1.2
	)
	check("canon : tube vers -Z (boite plus longue en Z)", info.Size[3] > info.Size[1])
end
check("orientation du lot : -Z par defaut", Assets.ModelFront == "-Z" and AssetGauge.frontYaw(Assets.ModelFront) == 0)

-- 5. CIEL : memes ancres que le plan procedural ---------------------------------------------------------------------------
do
	local clouds, ships = ZooDeck.skyAnchors(5, 42)
	local specs = ZooDeck.skyPlan(5, 42)
	check("ciel : 10 nuages, 3 dirigeables", #clouds == ZooDeck.CloudCount and #ships == ZooDeck.FarShips)
	check(
		"ciel : premier nuage du plan sur la premiere ancre",
		specs[1].N == "Cloud" and near(specs[1].P[1], clouds[1].x) and near(specs[1].S[1], clouds[1].w)
	)
	local body
	for _, sp in ipairs(specs) do
		if sp.N == "BlimpBody" then
			body = body or sp
		end
	end
	check(
		"ciel : premier dirigeable du plan sur la premiere ancre",
		body and near(body.P[1], ships[1].x) and near(body.P[2], ships[1].y)
	)
	check(
		"variantes : cycle 1..n",
		ZooDeck.variant(1, 4) == 1 and ZooDeck.variant(5, 4) == 1 and ZooDeck.variant(4, 4) == 4
	)
end

-- 6. RECUL ET MECHE DU CANON (LaunchCannon) ------------------------------------------------------------------------------
check(
	"recul : Tube, Bague, Meche du modele Blender",
	LaunchSeq.recoils("Tube__4E566E")
		and LaunchSeq.recoils("Bague__F2C648.001")
		and LaunchSeq.recoils("TubeAme__1A1C24")
		and LaunchSeq.recoils("MecheBout__F5C446")
)
check(
	"recul : canon procedural inchange",
	LaunchSeq.recoils("Barrel") and LaunchSeq.recoils("Fuse") and LaunchSeq.recoils("Breech")
)
check(
	"recul : affut et roues immobiles",
	not LaunchSeq.recoils("Affut__9C704A")
		and not LaunchSeq.recoils("Roue__A8784C")
		and not LaunchSeq.recoils("Ferrure__343640")
)
check(
	"meche : bout de meche prefere",
	LaunchSeq.fuseRank("MecheBout__F5C446") == 1
		and LaunchSeq.fuseRank("Meche__C8463C") == 2
		and LaunchSeq.fuseRank("Fuse") == 1
		and LaunchSeq.fuseRank("Tube__4E566E") == nil
)

-- 6 bis. ILOTS FLOTTANTS V6 (retours v98 S14) : ids Approved, mesures = manifeste, pieces = ZooDeck.IsletArtParts --------
do
	local n = 0
	for tile, isle in pairs(Assets.Islets or {}) do
		n += 1
		local name = "islet_" .. tile
		local m = M[name]
		check(name .. " : Approved", isApproved(isle.Id, name))
		check(name .. " : dans le manifeste", m ~= nil)
		if m then
			local sx, sz = m.max[1] - m.min[1], m.max[2] - m.min[2]
			check(name .. " : Span = plus grande dimension XZ", near(isle.Span, math.max(sx, sz), 0.01))
			check(name .. " : Top = dessus au-dessus du bas", near(isle.Top, m.isletTop - m.min[3], 0.01))
			check(name .. " : pieces = ZooDeck.IsletArtParts", ZooDeck.IsletArtParts[tile] == m.parts)
			check(name .. " : noms Nom__RRGGBB", #m.names == m.parts)
			-- profondeur a l'echelle du hub : le dessous reste au-dessus des nuages bas (y <= -30, +5,5)
			local depth = ZooDeck.isletArtTop(isle, ZooDeck.IsletSpan)
			check(name .. " : dessous au-dessus des nuages bas", ZooDeck.BackdropTop - depth - 2 > -30 + 5.5)
		end
		check(name .. " : cle de tuile connue (repli Assets.Tiles)", Assets.Tiles[tile] ~= nil)
	end
	check("ilots : 4 tuiles couvertes", n == 4)
	check("ilots : isletArtTop invalide -> 0", ZooDeck.isletArtTop(nil, 18) == 0 and ZooDeck.isletArtTop({}, 18) == 0)
	check("budget total au maximum <= 1200 (" .. ZooDeck.partBudget(24) .. ")", ZooDeck.partBudget(24) <= 1200)
	for zone in pairs(ZooDeck.BackdropOfZone) do
		local _, used = ZooDeck.backdropPlan(8, zone)
		local plan = ZooDeck.backdropPlan(8, zone)
		check(
			zone .. " : deux ilots dans BackdropBudget (" .. used .. ")",
			#plan == 2 and used <= ZooDeck.BackdropBudget
		)
	end
	local boat = fs.readFile("src/ServerScriptService/Services/BoatFactory.lua")
	check(
		"BoatFactory : ilot V6 puis repli tuile",
		boat:find("Assets.Islets[islet.Tile]", 1, true) ~= nil
			and boat:find("BoatFactory.approvedModel(Assets.Tiles and Assets.Tiles[islet.Tile]", 1, true) ~= nil
	)
end

-- 7. BRANCHEMENTS (repli procedural garde) ---------------------------------------------------------------------------------
do
	local boat = fs.readFile("src/ServerScriptService/Services/BoatFactory.lua")
	check("BoatFactory : coque d'etape approuvee", boat:find("BoatFactory.approvedHull(rows)", 1, true) ~= nil)
	check("BoatFactory : repli coque procedurale", boat:find("ZooDeck.boatPlan(rows, tier)", 1, true) ~= nil)
	check(
		"BoatFactory : repli canon procedural",
		boat:find("ZooDeck.cannonPlan(rows)", 1, true) ~= nil
			and boat:find("mountCannon(cannon, rows, base)", 1, true) ~= nil
	)
	check("BoatFactory : repli ciel procedural", boat:find("ZooDeck.skyPlan(rows, skySeed)", 1, true) ~= nil)
	check(
		"BoatFactory : garde-fou Structure avec gabarit et orientation",
		boat:find('"Structure"', 1, true) ~= nil and boat:find("FrontAxis = Assets.ModelFront", 1, true) ~= nil
	)
	check("BoatFactory : helices Helice_* -> Spin", boat:find('startsWith(d.Name, "Helice")', 1, true) ~= nil)
	local zoo = fs.readFile("src/StarterPlayer/StarterPlayerScripts/HubZoo.lua")
	check("HubZoo : helices cherchees dans les descendants", zoo:find("hull:GetDescendants()", 1, true) ~= nil)
	local lc = fs.readFile("src/StarterPlayer/StarterPlayerScripts/LaunchCannon.lua")
	check("LaunchCannon : recul par LaunchSeq.recoils", lc:find("LaunchSeq.recoils(part.Name)", 1, true) ~= nil)
	local server = fs.readFile("src/ServerScriptService/WildRushServer.server.lua")
	check(
		"serveur : cadrage sur les parcelles affichees (PenSlots)",
		server:find('GetAttribute("PenSlots")', 1, true) ~= nil
	)
end

print(string.format("art_bateau : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
