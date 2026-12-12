-- Tests Lune : recompense de boss en attente PERSISTEE dans le profil (BossPending), versee une seule fois.
local process = require("@lune/process")
local Profile = require("../src/ReplicatedStorage/WildRush/Profile")
local SaveMerge = require("../src/ReplicatedStorage/WildRush/SaveMerge")
local LionBoss = require("../src/ReplicatedStorage/WildRush/LionBoss")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

-- Profil, champ borne et assaini
check("defaut : BossPending = 0", Profile.default().BossPending == 0 and Profile.SERVER_ONLY.BossPending == true)
check(
	"assainissement : negatif, NaN, texte -> 0 ; plafonne",
	Profile.sanitize({ BossPending = -5 }).BossPending == 0
		and Profile.sanitize({ BossPending = 0 / 0 }).BossPending == 0
		and Profile.sanitize({ BossPending = "9" }).BossPending == 0
		and Profile.sanitize({ BossPending = 1e15 }).BossPending <= Profile.MAX_COINS
		and Profile.sanitize({ BossPending = 300 }).BossPending == 300
)

-- hold / release persistants
local data = Profile.default()
data.Coins = 100
check("hold : 300 en attente", LionBoss.holdSaved(data, 300) == 300 and data.BossPending == 300 and data.Coins == 100)
check("hold : cumul", LionBoss.holdSaved(data, 200) == 200 and data.BossPending == 500)
check(
	"hold : valeurs invalides ignorees",
	LionBoss.holdSaved(data, -5) == 0
		and LionBoss.holdSaved(data, 0 / 0) == 0
		and LionBoss.holdSaved(data, 0) == 0
		and LionBoss.holdSaved(nil, 10) == 0
		and data.BossPending == 500
)
check(
	"release : verse tout et remet a zero",
	LionBoss.releaseSaved(data) == 500 and data.Coins == 600 and data.BossPending == 0
)
check("release : seconde fois = rien (jamais deux fois)", LionBoss.releaseSaved(data) == 0 and data.Coins == 600)
check("release : profil invalide", LionBoss.releaseSaved(nil) == 0)

-- applyVictory gele -> mise en attente dans le profil -> sauvegarde -> nouvelle session -> versement
local function victory(frozen)
	local d = Profile.default()
	local r = LionBoss.applyVictory(d, nil, "LionAncestral", 100, frozen)
	return d, r
end
local d1, r1 = victory(true)
check("victoire gelee : rien de verse, montant differe", r1.Coins == 0 and d1.Coins == 0 and r1.Deferred >= 0)
-- cas ou le differe est > 0 : un boss non final de la Savane (FirstBonus)
local dd = Profile.default()
local rr
for id, boss in pairs(LionBoss.BOSSES) do
	local probe = Profile.default()
	local res = LionBoss.applyVictory(probe, nil, id, 100, true)
	if res.Deferred > 0 then
		rr = res
		dd = Profile.default()
		LionBoss.applyVictory(dd, nil, id, 100, true)
		break
	end
end
check("un boss a un montant differe > 0", rr ~= nil)
LionBoss.holdSaved(dd, rr.Deferred)
dd._Base = SaveMerge.baseOf(Profile.default()) -- session chargee avec 0 pieces / 0 attente
-- le joueur QUITTE pendant le gel : l'ecriture finale emporte BossPending
local stored1 = SaveMerge.merge(Profile, dd, Profile.sanitize({}))
check(
	"depart pendant le gel : l'attente est dans le profil ecrit",
	stored1.BossPending == rr.Deferred and stored1.Coins == 0
)

-- prochaine connexion : profil relu, base prise au chargement, versement une fois
local session = Profile.migrate(stored1)
session._Base = SaveMerge.baseOf(session)
check("reconnexion : l'attente est relue", session.BossPending == rr.Deferred)
local paid = LionBoss.releaseSaved(session)
check("reconnexion : versee", paid == rr.Deferred and session.Coins == rr.Deferred and session.BossPending == 0)
local stored2 = SaveMerge.merge(Profile, session, stored1)
check(
	"ecriture apres versement : pieces credites ET attente soldee ensemble",
	stored2.Coins == rr.Deferred and stored2.BossPending == 0
)
-- une session retardataire qui n'a pas vu le versement ne le rejoue pas (delta) et ne ressuscite pas l'attente
local stale = Profile.migrate(stored1)
stale._Base = SaveMerge.baseOf(stale)
local stored3 = SaveMerge.merge(Profile, stale, stored2)
check(
	"session en retard : ni double paiement ni attente ressuscitee",
	stored3.Coins == rr.Deferred and stored3.BossPending == 0
)
-- ecriture rejouee (reessai avec meme jeton) : delta applique une seule fois
session._WriteId = "w1"
local once = SaveMerge.merge(Profile, session, stored1)
local twice = SaveMerge.merge(Profile, session, once)
check("reessai avec le meme jeton : un seul versement", once.Coins == twice.Coins and twice.BossPending == 0)

-- rebase apres ecriture : la base suit, pas de recomptage
local r = Profile.default()
r._Base = SaveMerge.baseOf(r)
LionBoss.holdSaved(r, 300)
local snap = Profile.sanitize(r)
snap._Base = r._Base
local merged = SaveMerge.merge(Profile, snap, Profile.sanitize({}))
SaveMerge.rebase(r, snap, merged)
check("rebase : session = stocke, base = stocke", r.BossPending == 300 and r._Base.BossPending == 300)
local merged2 = SaveMerge.merge(
	Profile,
	(function()
		local s = Profile.sanitize(r)
		s._Base = r._Base
		return s
	end)(),
	merged
)
check("seconde ecriture sans changement : attente inchangee", merged2.BossPending == 300)

print(string.format("bosspending : %d OK, %d echec(s)", passed, failed))
if failed > 0 then
	process.exit(1)
end
