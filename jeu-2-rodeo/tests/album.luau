-- Tests Lune de l'album : ajout (espece decouverte seulement), suppression, remplacement, plafond de 50, fusion.
local process = require("@lune/process")
local Album = require("../src/ReplicatedStorage/WildRush/Album")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function data()
	return { Discovered = { "Buffalo", "Zebra" }, Album = {} }
end

local d = data()
check(
	"ajout d'une espece decouverte",
	Album.add(d, "Buffalo", 1234.7, 100) and #d.Album == 1 and d.Album[1].Distance == 1234
)
check(
	"espece non decouverte refusee",
	(function()
		local ok, reason = Album.add(d, "Lion", 10, 101)
		return ok == false and reason ~= nil and #d.Album == 1
	end)()
)
check("espece non texte refusee", Album.add(d, 5, 10, 101) == false)
check(
	"distance negative bornee a zero",
	(function()
		Album.add(d, "Zebra", -50, 102)
		return d.Album[2].Distance == 0
	end)()
)
check("suppression par indice", Album.remove(d, 1) and #d.Album == 1 and d.Album[1].Species == "Zebra")
check("suppression indice inconnu refusee", Album.remove(d, 9) == false and Album.remove(d, nil) == false)
check(
	"remplacement : nouvelle espece decouverte",
	Album.replace(d, 1, "Buffalo", 500, 200) and d.Album[1].Species == "Buffalo" and d.Album[1].At == 200
)
check("remplacement : espece non decouverte refusee", Album.replace(d, 1, "Lion", 500, 201) == false)
check("remplacement : indice inconnu refuse", Album.replace(d, 7, "Buffalo", 1, 1) == false)

-- plafond : 50 photos, la plus ancienne part
local full = data()
for i = 1, 55 do
	Album.add(full, "Buffalo", i, i)
end
check("plafond de 50 photos", #full.Album == Profile.MAX_ALBUM and full.Album[1].At == 6 and full.Album[50].At == 55)

-- profil : assainissement et fusion
local clean = Profile.sanitize({
	Version = 2,
	Discovered = { "Buffalo" },
	Album = { { Species = "Buffalo", Distance = 9, At = 5 }, { Species = "", Distance = 1, At = 1 }, "x" },
})
check("assainissement : entrees invalides retirees", #clean.Album == 1 and clean.Album[1].Distance == 9)
local a = { Version = 2, Coins = 1, Album = { { Species = "Buffalo", Distance = 1, At = 1 } } }
local b = {
	Version = 2,
	Coins = 1,
	Album = { { Species = "Buffalo", Distance = 1, At = 1 }, { Species = "Zebra", Distance = 2, At = 2 } },
}
local merged = SaveMerge.merge(Profile, a, b)
check(
	"fusion : photos dedoublonnees, ordre chronologique",
	#merged.Album == 2 and merged.Album[1].At == 1 and merged.Album[2].Species == "Zebra"
)

print(("album : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
