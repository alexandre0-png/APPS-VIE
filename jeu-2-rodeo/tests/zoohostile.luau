-- Tests Lune QA : entrees hostiles du zoo. CHAQUE test qui echoue ici decrit un defaut reel (voir rapport QA).
local process = require("@lune/process")
local ZooData = require("../src/ReplicatedStorage/WildRush/ZooData")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local Layout = require("../src/ReplicatedStorage/WildRush/ZooLayout")
local ZooSave = require("../src/ReplicatedStorage/WildRush/ZooSave")
local Actions = require("../src/ReplicatedStorage/WildRush/ZooActions")
local Shop = require("../src/ReplicatedStorage/WildRush/ZooShop")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- D1 : un client peut envoyer r = false (OnServerEvent accepte tout type) : ne doit jamais lever d'erreur.
do
	local state = ZooState.new(0)
	Habitats.unlock(state, "Elephant")
	Layout.ensureDefault(state)
	Layout.autoPlaceAll(state)
	local pen = Layout.penOf(state, "Elephant")
	local ok = pcall(
		Actions.handle,
		state,
		{ action = "move", uid = pen.uid, x = pen.x, z = pen.z, r = false },
		{ coins = 0, now = 10, rng = ZooState.rng(1) }
	)
	check("D1 move avec r=false ne leve pas d'erreur", ok)
end

-- D2 : une sauvegarde aux cles de jour non canoniques ("1e3", "5.0") ne doit pas faire planter le chargement.
do
	local ok = pcall(
		ZooSave.deserialize,
		{ version = 1, stats = { days = { ["1e3"] = { visitors = 4 }, ["5.0"] = { visitors = 1 } } } },
		1000
	)
	check("D2 deserialize avec cles de jour '1e3' / '5.0' ne leve pas d'erreur", ok)
	local ok2 = pcall(ZooSave.merge, ZooState.new(0), { version = 1, stats = { days = { ["1e3"] = {} } } }, 1000)
	check("D2 merge avec cle de jour '1e3' ne leve pas d'erreur", ok2)
end

-- D3 : la fusion ne doit jamais depasser le plafond de recus (sinon troncature aleatoire au rechargement).
do
	local key
	for _, d in ipairs(ZooData.Decorations) do
		if d.Robux then
			key = d.ProductKey
		end
	end
	local a, b = ZooState.new(0), ZooState.new(0)
	for i = 1, 200 do
		Shop.grantPurchase(a, key, "a" .. i)
	end
	for i = 1, 150 do
		Shop.grantPurchase(b, key, "b" .. i)
	end
	local merged = ZooSave.merge(a, ZooSave.serialize(b), 10)
	local count = 0
	for _ in pairs(merged.robuxGrants) do
		count += 1
	end
	check("D3 fusion : au plus MAX_RECEIPTS recus ecrits (obtenu " .. count .. ")", count <= Shop.MAX_RECEIPTS)
	check("D3 le 201e achat Robux confirme n'est pas bloque a vie", select(1, Shop.grantPurchase(a, key, "z1")))
end

-- D4 : un uid enorme restaure ne doit pas produire un nextUid egal a un uid existant.
do
	local state = ZooState.new(0)
	Layout.restore(state, { id = "path_basic", x = 1, z = 1, uid = 2 ^ 53 })
	local _, _, uid = Layout.place(state, "path_basic", 3, 3, 0)
	check("D4 uid unique apres restauration d'un uid 2^53", uid ~= 2 ^ 53)
end

-- Securite : un objet hors enclos ne porte jamais d'espece ; encaissement borne par le portefeuille ; entree fixe.
do
	local state = ZooState.new(0)
	Layout.ensureDefault(state)
	state.inventory.lamp = 3
	check(
		"place : espece client refusee sur un objet non-enclos",
		select(2, Layout.place(state, "lamp", 8, 8, 0, { evil = string.rep("x", 100) })) == "bad_args"
	)
	state.cash = 500
	local r = Actions.handle(
		state,
		{ action = "collect" },
		{ coins = ZooState.MAX_COINS - 10, now = 5, rng = ZooState.rng(1) }
	)
	check(
		"collecte : jamais au-dela du plafond de pieces",
		r.ok and r.gained == 10 and r.coins == ZooState.MAX_COINS and math.floor(state.cash) == 490
	)
	check("uid enorme : jamais d'erreur", pcall(Layout.restore, state, { id = "lamp", x = 4, z = 4, uid = 1e300 }))
end

print(("zoohostile : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
