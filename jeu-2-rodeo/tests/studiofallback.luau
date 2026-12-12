-- Tests Lune : StudioFallback (mode test Studio sans API) : detection, jamais hors Studio, profil temporaire jamais ecrit.
local process = require("@lune/process")
local SF = require("../src/ReplicatedStorage/WildRush/StudioFallback")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function fakeRun(value: any)
	return {
		IsStudio = function()
			return value
		end,
	}
end

-- erreurs reconnues
check(
	"erreur : StudioAccessToApisNotAllowed",
	SF.isApiDenied(
		"DataStoreService: StudioAccessToApisNotAllowed: Studio access to APIs is not allowed. API: GetAsync"
	)
)
check("erreur : libelle seul", SF.isApiDenied("Studio access to APIs is not allowed."))
check("erreur : casse ignoree", SF.isApiDenied("STUDIOACCESSTOAPISNOTALLOWED"))
check(
	"erreur : autre panne non reconnue",
	not SF.isApiDenied("DataStore request was added to queue") and not SF.isApiDenied(nil)
)

-- JAMAIS hors Studio
check("hors Studio (IsStudio=false) : mode inactif", SF.shouldUse(fakeRun(false)) == false)
check("sans RunService : mode inactif", SF.shouldUse(nil) == false)
check("IsStudio absent : mode inactif", SF.shouldUse({}) == false)
check("IsStudio leve une erreur : mode inactif", SF.shouldUse({
	IsStudio = function()
		error("boom")
	end,
}) == false)
check("IsStudio renvoie nil : mode inactif", SF.shouldUse(fakeRun(nil)) == false)
check("IsStudio renvoie 'true' (texte) : mode inactif", SF.shouldUse(fakeRun("true")) == false)
check("IsStudio renvoie 1 : mode inactif", SF.shouldUse(fakeRun(1)) == false)
check("Studio (IsStudio=true) : mode actif", SF.shouldUse(fakeRun(true)) == true)

-- profil temporaire
local profile: any =
	{ Data = {}, Status = "new", Loaded = true, Failed = true, Reason = "lecture impossible", Dirty = true }
check("profil en echec : jamais ecrit", SF.canWrite(profile) == false)
SF.apply(profile)
check(
	"apply : plus en echec, Ephemeral, sans raison, propre",
	profile.Failed == false and profile.Ephemeral == true and profile.Reason == nil and profile.Dirty == false
)
check("profil temporaire : jamais ecrit (canWrite faux)", SF.canWrite(profile) == false)
check("profil normal charge : ecrivable", SF.canWrite({ Loaded = true, Failed = false }) == true)
check("profil de test (NoSave) : jamais ecrit", SF.canWrite({ Loaded = true, Failed = false, NoSave = true }) == false)
check("profil non charge : jamais ecrit", SF.canWrite({ Loaded = false }) == false and SF.canWrite(nil) == false)
check("banniere", SF.BANNER == "Mode test Studio : rien n'est sauvegardé")

print(("studiofallback : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
