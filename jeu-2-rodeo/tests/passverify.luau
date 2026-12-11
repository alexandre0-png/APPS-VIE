-- PassVerify : accord provisoire d'un Game Pass puis verification serveur (confirme / retire / joueur parti / panne).
local process = require("@lune/process")
local PassVerify = require("../src/ServerScriptService/Services/PassVerify")

local passed, failed = 0, 0
local function check(name: string, cond: boolean)
	if cond then
		passed += 1
	else
		failed += 1
		print("ECHEC : " .. name)
	end
end

local function make(answers: { any }, opts: any)
	local o: any = opts or {}
	local ctx: any = { t = 0, reads = 0, confirmed = 0, revoked = 0, gone = false, login = false, waits = {} }
	local run = PassVerify.run({
		wait = function(s)
			ctx.t += s
			table.insert(ctx.waits, s)
			if o.leaveAt and ctx.t >= o.leaveAt then
				ctx.gone = true
			end
			if o.loginAt and ctx.t >= o.loginAt then
				ctx.login = true
			end
		end,
		check = function()
			ctx.reads += 1
			local a = answers[ctx.reads]
			if a == nil then
				a = answers[#answers]
			end
			if a == "error" then
				return false, nil
			end
			return true, a
		end,
		isGone = function()
			return ctx.gone
		end,
		isConfirmed = function()
			return ctx.login
		end,
		onConfirm = function()
			ctx.confirmed += 1
		end,
		onRevoke = function()
			ctx.revoked += 1
		end,
	})
	return run, ctx
end

-- achat reel : possession confirmee a la 1re lecture (+3 s)
local r, c = make({ true })
check(
	"confirme des la 1re lecture",
	r == "confirmed" and c.confirmed == 1 and c.revoked == 0 and c.t == 3 and c.reads == 1
)

-- cache : faux deux fois puis vrai
r, c = make({ false, false, true })
check("confirme apres 2 faux", r == "confirmed" and c.t == 23 and c.reads == 3)

-- evenement forge : toujours faux -> retire apres ~60 s
r, c = make({ false })
check("forge : retire", r == "revoked" and c.revoked == 1 and c.confirmed == 0)
check(
	"forge : lectures a +3 s puis toutes les 10 s",
	c.reads == 7 and c.waits[1] == 3 and c.waits[2] == 10 and c.t >= 60 and c.t <= 70
)

-- panne permanente du service : aucun retrait (un achat reel ne se perd pas sur une panne)
r, c = make({ "error" })
check("panne : droit conserve", r == "unknown" and c.revoked == 0 and c.confirmed == 0)

-- panne puis faux : retire
r, c = make({ "error", false })
check("panne puis faux : retire", r == "revoked" and c.revoked == 1)

-- joueur parti en cours de route : rien n'est touche
r, c = make({ false }, { leaveAt = 13 })
check("joueur parti : arret sans retrait", r == "gone" and c.revoked == 0 and c.confirmed == 0)

-- confirmee par la relecture de connexion : jamais retiree par le mecanisme
r, c = make({ false }, { loginAt = 3 })
check("confirmee par la connexion : conservee", r == "kept" and c.revoked == 0)
r, c = make({ false }, { loginAt = 60 })
check("confirmee tard par la connexion : conservee", r == "kept" and c.revoked == 0)

print(("passverify : %d OK, %d echec(s)"):format(passed, failed))
if failed > 0 then
	process.exit(1)
end
