-- Tests Lune de la HITBOX HONNETE (regle R14) : on ne meurt jamais sans toucher. Corps reels (monture + cavalier) en boite,
-- tolerance de 0,15 stud (= 0,15 m affiche) ; aucune mort par un mur invisible.
local process = require("@lune/process")
local cfg = require("../src/ReplicatedStorage/WildRush/GameConfig")
local AnimalConfig = require("../src/ReplicatedStorage/WildRush/AnimalConfig")
local Rules = require("../src/ReplicatedStorage/WildRush/Rules")
local Canyon = require("../src/ReplicatedStorage/WildRush/Canyon")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end
local animals = AnimalConfig.Animals
local h = cfg.Hitbox
local rock = cfg.Obstacles.Savanna.Rock -- termitiere 6 x 5 x 12
local o = { X = 0, Z = -100, W = rock.W, D = rock.D, H = rock.H }

check("tolerance = 0,15", h.Tolerance == 0.15)
check("corps reel plus etroit que l'ancien rayon (2)", h.BodyHalfWidth < cfg.PlayerRadius)

for _, name in ipairs({ "Buffalo", "Zebra", "Elephant", "Giraffe" }) do
	local def = animals[name]
	local s = Rules.bodyScale(def, cfg)
	local halfW, halfL = h.BodyHalfWidth * s, h.BodyHalfLength * s
	local side = o.W / 2 + halfW
	check(
		name .. " : passer a 1 stud a cote d'un obstacle ne tue pas",
		not Rules.obstacleHit(side + 1, -100, 0, o, cfg, def)
	)
	check(name .. " : passer a 0,1 stud a cote ne tue pas", not Rules.obstacleHit(side + 0.1, -100, 0, o, cfg, def))
	check(name .. " : effleurer (< tolerance) ne tue pas", not Rules.obstacleHit(side - 0.1, -100, 0, o, cfg, def))
	check(name .. " : toucher vraiment (0,3 stud) tue", Rules.obstacleHit(side - 0.3, -100, 0, o, cfg, def))
	check(
		name .. " : de face, 1 stud avant : pas de choc",
		not Rules.obstacleHit(0, -100 + o.D / 2 + halfL + 1, 0, o, cfg, def)
	)
	check(name .. " : de face, au contact : choc", Rules.obstacleHit(0, -100 + o.D / 2 + halfL - 0.3, 0, o, cfg, def))
	-- aucun mur invisible : le cavalier est borne a FieldHalf, les falaises commencent apres son corps
	check(name .. " : jamais au contact d'une falaise", cfg.FieldHalf + halfW < Canyon.CONFIG.WallMin)
end
check(
	"au-dessus de l'obstacle (saut) : pas de choc",
	not Rules.obstacleHit(0, -100, o.H + 0.1, o, cfg, animals.Buffalo)
)
check("sans espece : corps du buffle de reference", Rules.obstacleHit(0, -100, 0, o, cfg) == true)
check("entrees NaN : pas de choc ni d'erreur", not Rules.obstacleHit(0 / 0, -100, 0, o, cfg))
-- animal sauvage a 1 stud a cote : pas de choc
do
	local b, z = animals.Buffalo, animals.Zebra
	local gap = h.BodyHalfWidth * Rules.bodyScale(b, cfg) + h.AnimalHalfWidth * Rules.bodyScale(z, cfg)
	local spec = { X = 0, Z = -50, Name = "Zebra" }
	check("animal a 1 stud a cote : pas de choc", not Rules.animalHit(gap + 1, -50, b, spec, z, cfg))
	check("animal touche vraiment : choc", Rules.animalHit(gap - 0.3, -50, b, spec, z, cfg))
end

print(string.format("hitbox : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
