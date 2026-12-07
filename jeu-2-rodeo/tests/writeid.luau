-- Jeton d'ecriture : UpdateAsync valide l'ecriture puis leve une erreur -> SaveRetry rejoue le meme instantane ;
-- le delta ne doit pas etre compte deux fois (stocke 100, +500 -> 600, jamais 1100).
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

-- Faux store : commit puis leve une erreur sur les `failAfterCommit` premiers essais.
local function run(withWriteId: boolean, failAfterCommit: number)
	local storedRef = { value = Profile.sanitize({ Coins = 100 }) :: any }
	local session: any = { Data = Profile.sanitize(copy(storedRef.value)) }
	session.Data._Base = SaveMerge.baseOf(session.Data)
	session.Data.Coins += 500
	local calls = 0
	local writer = {
		save = function(_, _key: string, data: any)
			calls += 1
			local committed = SaveMerge.merge(Profile, data, copy(storedRef.value))
			storedRef.value = copy(committed)
			if calls <= failAfterCommit then
				error("timeout apres validation")
			end
		end,
	}
	local snapshot = Profile.sanitize(session.Data)
	snapshot._Base = session.Data._Base
	if withWriteId then
		snapshot._WriteId = "job:1700000000:1"
	end
	local result = SaveRetry.save(writer, "k", snapshot, {})
	return storedRef.value, result, calls
end

local stored, result, calls = run(true, 1)
check("avec jeton : reessai reussi", result.ok and calls == 2)
check("avec jeton : le delta n'est compte qu'une fois (600)", stored.Coins == 600)
check("avec jeton : WriteId conserve dans le stocke", stored.WriteId == "job:1700000000:1")

local stored3 = run(true, 3)
check("avec jeton : trois rejeux -> toujours 600", stored3.Coins == 600)

local storedOld = run(false, 1)
check("sonde sans jeton : le defaut existait (1100)", storedOld.Coins == 1100)

-- sauvegarde suivante avec un nouveau jeton : le delta suivant s'applique normalement
local base = Profile.sanitize({ Coins = 600, WriteId = "a:1:1" })
local mine: any = Profile.sanitize({ Coins = 650 })
mine._Base = { Coins = 600, Revives = 0, ZooNameCredits = 0, Gems = 0 }
mine._WriteId = "a:2:2"
local merged = SaveMerge.merge(Profile, mine, base)
check("nouveau jeton : delta applique (650)", merged.Coins == 650 and merged.WriteId == "a:2:2")

-- ancien profil sans WriteId : se charge, fusionne, recoit le jeton
local oldProfile = { Version = 2, Coins = 10 }
local migrated = Profile.migrate(oldProfile)
check("ancien profil : pas de WriteId", migrated.WriteId == nil)
local m2: any = Profile.sanitize({ Coins = 15 })
m2._Base = { Coins = 10, Revives = 0, ZooNameCredits = 0, Gems = 0 }
m2._WriteId = "b:1:1"
local merged2 = SaveMerge.merge(Profile, m2, oldProfile)
check("ancien profil : fusion normale + jeton", merged2.Coins == 15 and merged2.WriteId == "b:1:1")

-- premiere ecriture (rien de stocke)
local first: any = Profile.sanitize({ Coins = 5 })
first._WriteId = "c:1:1"
check("premiere ecriture : jeton pose", SaveMerge.merge(Profile, first, nil).WriteId == "c:1:1")

-- jeton trop long ou mal type : ignore
check("WriteId trop long ignore", Profile.sanitize({ WriteId = string.rep("x", 65) }).WriteId == nil)
check("WriteId non texte ignore", Profile.sanitize({ WriteId = 12 }).WriteId == nil)
check("WriteId valide conserve", Profile.sanitize({ WriteId = "ok" }).WriteId == "ok")

print(("writeid : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
