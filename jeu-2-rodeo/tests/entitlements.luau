-- Tests Lune : avantages des Game Passes, nom du zoo, seuil de confirmation, 5e skin.
local process = require("@lune/process")
local Entitlements = require("../src/ReplicatedStorage/WildRush/Entitlements")
local ZooName = require("../src/ReplicatedStorage/WildRush/ZooName")
local ShopCatalog = require("../src/ReplicatedStorage/WildRush/ShopCatalog")
local BossSkins = require("../src/ReplicatedStorage/WildRush/BossSkins")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local function near(a: number, b: number): boolean
	return math.abs(a - b) < 1e-9
end

local none = Entitlements.fromOwned({})
check(
	"sans Game Pass : multiplicateurs neutres",
	none.CoinsMult == 1 and none.XPMult == 1 and none.ExtraMounts == 0 and not none.Season
)
local vip = Entitlements.fromOwned({ VIP = true, DoubleXP = true, MountSlot = true, SeasonPremium = true })
check(
	"VIP +5 % pieces, double XP, +1 monture, pass premium",
	near(vip.CoinsMult, 1.05) and vip.XPMult == 2 and vip.ExtraMounts == 1 and vip.Season
)
check("double pieces du zoo x2", Entitlements.fromOwned({ DoubleZoo = true }).ZooMult == 2)
check("bonus quotidien +10 %", near(Entitlements.fromOwned({ DailyBonus = true }).DailyMult, 1.10))

check("nom du zoo valide", ZooName.validate("Zoo des Lions") == true)
check("nom du zoo trop long refuse", (ZooName.validate(string.rep("a", 21))) == false)
check("nom du zoo vide refuse", ZooName.validate("   ") == false)
check("nom du zoo : mot interdit refuse", ZooName.validate("le zoo de merde") == false)
check("nom du zoo : non-texte refuse", ZooName.validate(42) == false)

check(
	"confirmation au-dessus de 100 R$",
	ShopCatalog.needsConfirm({ PriceHint = 199 }) and not ShopCatalog.needsConfirm({ PriceHint = 99 })
)
check(
	"pass premium present, id branche",
	(function()
		local p = ShopCatalog.byKey("SeasonPremium")
		return p ~= nil and p.Kind == "GamePass" and p.Id == 2110436759
	end)()
)
check("5e skin de boss : mythique a 399 R$", #BossSkins.List == 5 and BossSkins.find("mythique").Price == 399)

print(("entitlements : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
