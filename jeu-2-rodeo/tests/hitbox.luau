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
	-- retours v98 S6 : l'ancien controle « boites pleines a 0,3 stud = choc » devient un EFFLEUREMENT (zone
	-- d'acceptabilite) ; le choc mortel est verifie ci-dessous par un impact franc (coeur des corps)
	check("animal effleure (bords a 0,3 stud) : pas de choc (S6)", not Rules.animalHit(gap - 0.3, -50, b, spec, z, cfg))
	check("animal touche franchement (moitie du flanc) : choc", Rules.animalHit(gap * 0.5, -50, b, spec, z, cfg))
end

-- S6 (v98) : ZONE D'ACCEPTABILITE animal / animal, sans immunite exploitable
do
	-- equilibrage v112 (« pas trop gentil ») : coeur elargi 72 -> 78 % : borne 70-75 % -> 75-80 % (plus strict ; le flanc
	-- contre flanc reste un effleurement : controles grazeOk ci-dessous inchanges)
	check("coeur des corps : 75-80 % de la largeur", h.AnimalInnerWidth >= 0.75 and h.AnimalInnerWidth <= 0.8)
	check("coeur des corps : 75-85 % de la longueur", h.AnimalInnerLength >= 0.75 and h.AnimalInnerLength <= 0.85)
	local names = { "Buffalo", "Zebra", "Elephant", "Giraffe", "Ostrich", "Lion", "Vulture", "Flamingo" }
	local grazeOk, centerOk, frontOk, sweepOk, shareOk = true, true, true, true, true
	for _, mn in ipairs(names) do
		for _, sn in ipairs(names) do
			local m, a = animals[mn], animals[sn]
			local ms, as = Rules.bodyScale(m, cfg), Rules.bodyScale(a, cfg)
			local visW = h.BodyHalfWidth * ms + h.AnimalHalfWidth * as -- demi-largeur VISUELLE cumulee (corps qui se touchent)
			local visL = h.BodyHalfLength * ms + h.AnimalHalfLength * as
			local spec = { X = 0, Z = -50, Name = sn }
			-- effleurement : flancs qui se chevauchent de 0,5 stud (meme au niveau du centre) => pas de mort
			if Rules.animalHit(visW - 0.5, -50, m, spec, a, cfg) then
				grazeOk = false
				print("  effleurement mortel : " .. mn .. " / " .. sn)
			end
			-- croupe / museau : chevauchement de 0,5 stud en longueur, bien centre => pas de mort
			if Rules.animalHit(0, -50 + visL - 0.5, m, spec, a, cfg) then
				frontOk = false
				print("  contact de bout mortel : " .. mn .. " / " .. sn)
			end
			-- impact central (meme couloir, corps a mi-longueur) => mort
			if not Rules.animalHit(0, -50 + visL * 0.5, m, spec, a, cfg) then
				centerOk = false
				print("  impact central non mortel : " .. mn .. " / " .. sn)
			end
			-- part letale de la largeur de contact : au moins 60 % des decalages lateraux qui font se toucher les corps
			local halfW = Rules.animalHitHalf(m, a, cfg)
			if halfW / visW < 0.6 then
				shareOk = false
				print(("  zone letale trop etroite %s / %s : %.2f"):format(mn, sn, halfW / visW))
			end
			-- PAS DE TRAVERSEE : un cavalier qui fonce droit sur l'animal (decalage lateral dans le coeur), a MaxSpeed
			-- face a un animal a 20 % de cette vitesse, pas de 1/30 s (pire cas serveur), meurt TOUJOURS
			for _, off in ipairs({ 0, halfW * 0.5, halfW * 0.95 }) do
				local rel = cfg.MaxSpeed * 0.8 / 30
				local z, hit = -50 + visL + 4, false
				while z > -50 - visL - 4 do
					z -= rel
					if Rules.animalHit(off, z, m, spec, a, cfg) then
						hit = true
						break
					end
				end
				if not hit then
					sweepOk = false
					print(("  traversee sans mort %s / %s decalage %.2f"):format(mn, sn, off))
				end
			end
		end
	end
	check("S6 : effleurer de flanc (0,5 stud de chevauchement) ne tue pas", grazeOk)
	check("S6 : contact de bout (croupe / museau, 0,5 stud) ne tue pas", frontOk)
	check("S6 : impact central tue toujours", centerOk)
	check("S6 : au moins 60 % de la largeur de contact reste mortelle", shareOk)
	check("S6 : impossible de traverser un animal sans mourir (MaxSpeed, 30 Hz)", sweepOk)
	-- tolerance des obstacles (inchangee, verifiee) : 0,15 stud sur la boite pleine
	check("obstacles : tolerance 0,15 stud, pas de coeur reduit", h.Tolerance == 0.15)
end

print(string.format("hitbox : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
