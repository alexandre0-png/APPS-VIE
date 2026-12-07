-- D2 : sauvegardes REPETEES via SaveRetry (copie profonde du snapshot) et un faux DataStore qui copie comme UpdateAsync.
-- Regression : le delta etait recompte a chaque sauvegarde car le resultat fusionne ne remontait pas.
local process = require("@lune/process")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
local SaveRetry = require("../src/ReplicatedStorage/WildRush/SaveRetry")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function copy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in pairs(v) do
		out[k] = copy(x)
	end
	return out
end

-- Faux serveur : meme logique que DataService.save/load.
local function newServer(storedRef: { value: any })
	local mergedByKey: { [string]: any } = {}
	local writer = {
		save = function(_, key: string, data: any)
			local committed = SaveMerge.merge(Profile, data, copy(storedRef.value))
			storedRef.value = copy(committed)
			mergedByKey[key] = committed
		end,
	}
	local session: any = { Data = Profile.sanitize(copy(storedRef.value) or {}) }
	session.Data._Base = SaveMerge.baseOf(session.Data)
	local function save()
		local snapshot = Profile.sanitize(session.Data)
		snapshot._Base = session.Data._Base
		mergedByKey.k = nil
		local result = SaveRetry.save(writer, "k", snapshot, {})
		local merged = mergedByKey.k
		if result.ok and merged then
			SaveMerge.rebase(session.Data, snapshot, merged)
		end
		return result.ok
	end
	return session, save
end

-- Chargement a 100 pieces, +50, puis 4 sauvegardes sans autre changement : le stocke reste a 150.
local stored = { value = Profile.sanitize({ Coins = 100, Revives = 2, ZooNameCredits = 1 }) }
local s, save = newServer(stored)
s.Data.Coins += 50
for i = 1, 4 do
	check("sauvegarde " .. i .. " reussie", save())
	check("sauvegarde " .. i .. " : pieces stockees = 150", stored.value.Coins == 150)
end
check("session inchangee a 150", s.Data.Coins == 150)

-- Depense de 1 resurrection puis 3 sauvegardes : stocke = 1, pas de re-deduction.
s.Data.Revives -= 1
for i = 1, 3 do
	save()
end
check("resurrections stockees = 1 apres 3 sauvegardes", stored.value.Revives == 1)

-- Gemmes : depense ici, gain ailleurs, sauvegardes repetees sans recomptage.
stored.value.Gems = 200
s.Data.Gems = 200
s.Data._Base.Gems = 200
s.Data.Gems -= 50
for i = 1, 3 do
	save()
end
check("gemmes stockees = 150 apres 3 sauvegardes", stored.value.Gems == 150)
stored.value.Gems += 40 -- autre serveur
save()
check("gemmes : autre serveur +40 conserve", stored.value.Gems == 190 and s.Data.Gems == 190)

-- Gain d'un autre serveur entre deux sauvegardes : conserve, et la session le reprend.
stored.value.Coins += 1000
s.Data.Coins += 10
save()
check("autre serveur +1000 et ici +10 : stocke 1160", stored.value.Coins == 1160)
check("la session reprend 1160", s.Data.Coins == 1160)
save()
check("sauvegarde suivante stable a 1160", stored.value.Coins == 1160)

-- Gain survenu PENDANT l'ecriture (apres l'instantane) : garde cote session, ecrit a la sauvegarde suivante.
local snapshotValue = Profile.sanitize(s.Data).Coins
local sessionAfter = s.Data.Coins + 7 -- ramasse pendant le yield
local fakeMerged = { Coins = snapshotValue, Revives = 1, ZooNameCredits = 1 }
local data = { Coins = sessionAfter, Revives = 1, ZooNameCredits = 1, _Base = { Coins = 0, Revives = 0, ZooNameCredits = 0 } }
SaveMerge.rebase(data, { Coins = snapshotValue, Revives = 1, ZooNameCredits = 1 }, fakeMerged)
check("gain pendant l'ecriture conserve", data.Coins == snapshotValue + 7)
check("base = valeur stockee", data._Base.Coins == snapshotValue)

print(("d2repeat : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
