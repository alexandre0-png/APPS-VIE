-- Tests Lune : ecriture du zoo pendant un gel du verrou de session (ZooSave.merge, frozen) : pas d'argent recree.
local process = require("@lune/process")
local ZooState = require("../src/ReplicatedStorage/WildRush/ZooState")
local Habitats = require("../src/ReplicatedStorage/WildRush/Habitats")
local ZooSave = require("../src/ReplicatedStorage/WildRush/ZooSave")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local DAY = 86400
local T0 = DAY * 300

local function zoo(cash, lastTick, level)
	local s = ZooState.new(T0)
	Habitats.unlock(s, "Buffalo")
	s.cash = cash
	s.lastTick = lastTick
	s.habitats.Buffalo.level = level or 1
	return s
end

-- Un autre serveur a encaisse (caisse 0) puis ecrit ; notre serveur, gele, a une caisse perimee de 500.
local other = zoo(0, T0 - 10, 1)
local stale = zoo(500, T0 - 3600, 2) -- a aussi achete une amelioration pendant le gel
local storedRaw = ZooSave.serialize(other)

local normalRaw = ZooSave.merge(stale, storedRaw, T0)
check(
	"hors gel (comportement inchange) : la session fait foi, caisse 500",
	ZooSave.deserialize(normalRaw, T0).cash == 500
)

local frozenRaw = ZooSave.merge(stale, storedRaw, T0, true)
local frozen = ZooSave.deserialize(frozenRaw, T0)
check("gel : la caisse perimee ne recree pas l'argent encaisse ailleurs", frozen.cash == 0)
check("gel : lastTick = maximum (pas de revenu rejoue)", frozen.lastTick == ZooSave.deserialize(storedRaw, T0).lastTick)
check("gel : l'amelioration achetee pendant le gel est conservee", frozen.habitats.Buffalo.level == 2)

-- caisse stockee plus grande que celle de la session : on garde la plus petite (jamais de gain pendant un gel)
local richStored = ZooSave.serialize(zoo(900, T0 - 10, 1))
check(
	"gel : minimum des deux caisses",
	ZooSave.deserialize(ZooSave.merge(zoo(300, T0 - 10, 1), richStored, T0, true), T0).cash == 300
)

-- rien en stock : ecriture simple, aucun effet du drapeau
check("gel sans stocke : ecriture simple", ZooSave.deserialize((ZooSave.merge(stale, nil, T0, true)), T0).cash == 500)
-- version superieure : toujours refusee
check(
	"gel : version superieure refusee",
	select(2, ZooSave.merge(stale, { version = 50 }, T0, true)) == "version_superieure"
)
-- idempotence
local again = ZooSave.merge(ZooSave.deserialize(frozenRaw, T0), frozenRaw, T0, true)
check("gel : ecriture idempotente", ZooSave.deserialize(again, T0).cash == 0)

print(string.format("zoofrozen : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
