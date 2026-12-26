--!nocheck
-- Campagne « saison_bascule » : la fin de saison. Le serveur principal reste en saison S1 (ancienne version) ; un SECOND serveur
-- démarre sur le même stockage avec la configuration de saison remplacée (S2 courante, S1 archivée, fin annoncée), comme après
-- une mise à jour : Roblox laisse les anciens serveurs en ligne tant qu'ils ne sont pas redémarrés.
-- Ce qu'elle prouve : les récompenses S1 atteintes et non réclamées restent dues, une seule fois, y compris après la date de
-- fin ; le Season Pass S1 ne se reporte pas ; la vente du Season Pass S2 ferme 3 jours avant la fin ; un joueur passé en S2 qui
-- retourne sur un ancien serveur S1 ne perd ni sa saison S2 ni son Season Pass payé.
-- 2 joueurs : Alice (palier 5 en S1, Season Pass S1, paliers gratuits 1 et 5 déjà réclamés), Bob (nouveau, sur le serveur S2).
local Kit = require("../kit")
local B = require("../lib/boutique")
local E = Kit.E

local Season = require("../../../src/ReplicatedStorage/Config/Season")

local PLATFORM = E.newPlatform()
local DAY = 86400

-- Configuration de saison du NOUVEAU serveur : S2 courante (fin annoncée), S1 archivée comme le demande Config/Season.
local function seasonS2(endsAt: number)
	return function(source: string): string
		local patch = ([[
Season.Archive.S1 = { tiers = Season.Current.tiers, pointsPerTier = Season.Current.pointsPerTier, Free = Season.Free, Premium = Season.Premium }
Season.Current = { id = "S2", nameKey = "season.s1.name", endsAt = %d, noSaleDays = 3, tiers = 50, pointsPerTier = 150 }
return Season
]]):format(endsAt)
		local out, n = string.gsub(source, "return Season%s*$", function()
			return patch
		end)
		assert(n == 1, "Config/Season : « return Season » introuvable")
		return out
	end
end

local function pastKeys(preview): string
	local keys = {}
	for _, row in (preview and preview.past) or {} do
		table.insert(keys, row.key)
	end
	table.sort(keys)
	return table.concat(keys, ",")
end

return {
	id = "saison_bascule",
	title = "Fin de saison : bascule S1 → S2 sur un second serveur, récompenses dues, vente fermée, ancien serveur encore en ligne",
	boot = B.boot({ platform = PLATFORM }),
	run = function(ctx)
		local day0 = math.floor(B.unix(ctx) / DAY)
		B.seed(ctx, 1001, {
			wallet = { coins = 1000 },
			inventory = { [Season.Free[5].item] = true },
			progression = {
				season = { id = "S1", points = 780, premium = true, claimedFree = { ["1"] = true, ["5"] = true }, claimedPremium = {}, day = day0, dayPoints = 0 },
			},
		})
		local a = ctx:join(1001, "Alice")
		B.ready(ctx)
		ctx:step("démarrage : profil d'Alice chargé sur le serveur S1", B.waitLoaded(ctx, a, 30))

		ctx:section("avant", "Serveur S1 : état de saison d'Alice avant la bascule", function()
			local okP, p = B.invoke(ctx, a, "SeasonPreview")
			ctx:step("aperçu : S1, 780 points = palier 5, Season Pass S1 actif", okP and p.id == "S1" and p.points == 780 and p.tier == 5 and p.premium == true, okP and p.id)
			ctx:step("aucune récompense de saison passée à réclamer", okP and pastKeys(p) == "")
			local okC, rC = B.invoke(ctx, a, "SeasonClaim", "free", 1)
			ctx:step("palier gratuit 1 déjà réclamé : refusé", okC and rC.ok == false, okC and rC.err)
		end)

		local ctx2 = nil
		ctx:section("bascule", "Fin de saison : nouveau serveur en S2 ; les récompenses S1 atteintes et non réclamées restent dues, une seule fois", function()
			local before = B.profile(ctx, a, "progression").season
			ctx:step(
				"avant la bascule (serveur S1) : palier 5, gratuit 3 et premium 1 non réclamés",
				before.id == "S1" and before.points == 780 and before.claimedFree["3"] == nil and before.claimedPremium["1"] == nil and before.premium == true
			)
			local invBefore = B.count(B.profile(ctx, a, "inventory"))
			ctx:leave(a)
			B.wait(ctx, 5)
			local endsAt = math.floor(B.unix(ctx)) + 5 * DAY
			ctx2 = B.secondServer(ctx, { sourcePatches = { ["ReplicatedStorage/Config/Season"] = seasonS2(endsAt) } })
			ctx2:run(6)
			local a2, okJ = B.join(ctx2, 1001, "Alice")
			ctx:step("Alice rejoint le nouveau serveur (saison S2)", okJ)
			if not okJ then
				return
			end
			local mk2 = B.market(ctx2)
			local okP, p = B.invoke(ctx2, a2, "SeasonPreview")
			ctx:step(
				"aperçu : saison S2, 0 point, piste premium S2 fermée (le Season Pass S1 ne se reporte pas)",
				okP and p.id == "S2" and p.points == 0 and p.tier == 0 and p.premium == false and p.endsAt == endsAt,
				okP and p.id
			)
			ctx:step("récompenses S1 dues : gratuit 3, premium 1 (ni le gratuit 1, ni le gratuit 5 déjà réclamés)", okP and pastKeys(p) == "S1:free:3,S1:premium:1", okP and pastKeys(p))
			local c0 = B.profile(ctx2, a2, "wallet").coins
			local r1, r2 = B.invokeTwice(ctx2, a2, "SeasonClaimPast", "S1:free:3")
			ctx2:run(0.5)
			local okCount = (type(r1) == "table" and r1.ok and 1 or 0) + (type(r2) == "table" and r2.ok and 1 or 0)
			ctx:step(
				"S1 gratuit 3 : double clic, +" .. Season.Free[3].coins .. " pièces une seule fois",
				okCount == 1 and B.profile(ctx2, a2, "wallet").coins - c0 == Season.Free[3].coins,
				("%d acceptée(s), +%d"):format(okCount, B.profile(ctx2, a2, "wallet").coins - c0)
			)
			local okA, rA = B.invoke(ctx2, a2, "SeasonClaimPast", "S1:free:1")
			ctx:step("S1 gratuit 1 (déjà réclamé pendant la saison) : refusé", okA and rA.ok == false and B.profile(ctx2, a2, "wallet").coins - c0 == Season.Free[3].coins, okA and rA.err)
			local okK, rK = B.invoke(ctx2, a2, "SeasonClaimPast", "S1:free:9")
			local okK2, rK2 = B.invoke(ctx2, a2, "SeasonClaimPast", "S9:free:1")
			ctx:step(
				"palier jamais atteint ou saison inconnue : refusés",
				okK and rK.ok == false and okK2 and rK2.ok == false,
				(okK and tostring(rK.err) or "?") .. " / " .. (okK2 and tostring(rK2.err) or "?")
			)
			-- Vente du Season Pass S2 : ouverte à 5 jours de la fin, fermée pendant les 3 derniers jours.
			local res2 = ctx2:listen(a2, "PurchaseResult")
			local prompt = B.buy(ctx2, a2, "product", "season_pass_premium", "accept")
			local granted = prompt ~= nil and prompt.receipt ~= nil and B.waitUntil(ctx2, function()
				return mk2:resolved(prompt.receipt.PurchaseId)
			end, 30)
			local okP2, p2 = B.invoke(ctx2, a2, "SeasonPreview")
			ctx:step("à 5 jours de la fin : Season Pass S2 achetable, premium S2 actif", granted and okP2 and p2.premium == true and p2.id == "S2")
			ctx:step("la récompense S1 premium 1 reste due après l'achat S2", okP2 and pastKeys(p2) == "S1:premium:1", okP2 and pastKeys(p2))
			-- Alice se déconnecte puis revient : rien n'est rejoué, rien n'est perdu.
			ctx2:leave(a2)
			B.wait(ctx2, 5)
			local stored = B.stored(ctx, 1001).data.progression.season
			ctx:step(
				"DataStore : saison S2, premium, historique S1 (palier 5, premium), 1 récompense en attente",
				stored.id == "S2" and stored.premium == true and stored.history.S1 ~= nil and stored.history.S1.tier == 5 and stored.history.S1.premium == true and B.count(stored.pending) == 1
			)
			local okJ2
			a2, okJ2 = B.join(ctx2, 1001, "Alice")
			res2 = ctx2:listen(a2, "PurchaseResult")
			local okP3, p3 = B.invoke(ctx2, a2, "SeasonPreview")
			ctx:step("retour : même état (S2, premium, S1 premium 1 toujours due, gratuit 3 pas redonné)", okJ2 and okP3 and p3.id == "S2" and p3.premium == true and pastKeys(p3) == "S1:premium:1")
			-- 3 jours avant la fin : plus de vente.
			B.jumpTo(ctx2, endsAt - 2 * DAY, 600)
			local n0 = #res2
			local bob2, okB2 = B.join(ctx2, 2002, "Bob")
			local resB = okB2 and ctx2:listen(bob2, "PurchaseResult") or {}
			ctx2:fire(bob2, "PromptPurchase", "product", "season_pass_premium")
			ctx2:run(1)
			local status = resB[#resB] and resB[#resB].args[3]
			ctx:step(
				"2 jours avant la fin : un nouveau joueur ne peut plus acheter le Season Pass (aucune invite, « failed »)",
				okB2 and mk2:open(2002) == nil and status == "failed",
				tostring(status)
			)
			ctx2:leave(bob2)
			-- Après la fin annoncée : les récompenses dues restent récupérables.
			B.jumpTo(ctx2, endsAt + 3600, 600)
			ctx2:run(11)
			local okC, rC = B.invoke(ctx2, a2, "SeasonClaimPast", "S1:premium:1")
			ctx:step(
				"après la date de fin de S2 : la récompense S1 premium 1 est encore récupérable (aucune récompense n'expire)",
				okC and rC.ok == true and B.profile(ctx2, a2, "inventory")[Season.Premium[1].item] == true,
				okC and tostring(rC.err)
			)
			local okC2, rC2 = B.invoke(ctx2, a2, "SeasonClaimPast", "S1:premium:1")
			ctx:step("… une seule fois", okC2 and rC2.ok == false, okC2 and rC2.err)
			ctx:step(
				"inventaire : exactement 1 objet de plus qu'avant la bascule (premium 1), rien de dupliqué",
				B.count(B.profile(ctx2, a2, "inventory")) == invBefore + 1,
				B.count(B.profile(ctx2, a2, "inventory")) - invBefore
			)
			ctx:step("aucune erreur de script sur le nouveau serveur", #ctx2.w.errors == 0, table.concat(B.errorsOf(ctx2, 0), " | "))
			local _ = n0
		end)

		ctx:section("ancien", "Ancien serveur encore en S1 après la bascule : le joueur y passe puis revient, sa saison S2 payée n'est pas effacée", function()
			if not (ctx2 and ctx2.players[1]) then
				ctx:step("nouveau serveur disponible", false)
				return
			end
			local a2 = ctx2.players[1]
			ctx2:leave(a2)
			B.wait(ctx2, 5)
			-- l'ancien serveur (monde 1) tourne toujours : son horloge murale a continué
			ctx.w.epoch += (ctx2.w.epoch + ctx2.w.now) - (ctx.w.epoch + ctx.w.now)
			B.wait(ctx, 30)
			local e0 = #ctx.w.errors
			local okJ
			a, okJ = B.join(ctx, 1001, "Alice")
			ctx:step("Alice rejoint un ancien serveur (S1) : profil chargé, aucune erreur", okJ and #ctx.w.errors == e0, table.concat(B.errorsOf(ctx, e0), " | "))
			local okP, p = B.invoke(ctx, a, "SeasonPreview")
			ctx:step("l'ancien serveur affiche sa saison (S1)", okP and p.id == "S1", okP and p.id)
			-- une action qui écrit l'état de saison sur l'ancien serveur
			local okC = B.invoke(ctx, a, "SeasonClaim", "free", 1)
			ctx:step("action de saison sur l'ancien serveur traitée sans erreur", okC and #ctx.w.errors == e0)
			ctx:leave(a)
			B.wait(ctx, 5)
			local a3, okJ3 = B.join(ctx2, 1001, "Alice")
			local okP3, p3 = B.invoke(ctx2, a3, "SeasonPreview")
			ctx:step(
				"retour sur le nouveau serveur : saison S2 et Season Pass S2 payé toujours actifs",
				okJ3 and okP3 and p3.id == "S2" and p3.premium == true,
				okP3 and ("%s premium=%s"):format(tostring(p3.id), tostring(p3.premium))
			)
			ctx:step("aucune récompense S1 redevenue réclamable", okP3 and pastKeys(p3) == "", okP3 and pastKeys(p3))
		end)

		ctx:section("fermeture", "Fermeture des deux serveurs : profils écrits, verrous libérés", function()
			if ctx2 then
				Kit.M.close(ctx2.w)
				B.wait(ctx2, 10)
			end
			Kit.M.close(ctx.w)
			B.wait(ctx, 10)
			local ra = B.stored(ctx, 1001)
			local st = ra.data.progression.season
			-- l'état S2 est soit l'état courant, soit mis de côté (« parked ») tant qu'aucune action de saison ne l'a réécrit
			local s2 = if st.id == "S2" then st else (st.parked and st.parked.S2)
			ctx:step(
				"verrou d'Alice libéré ; Season Pass S2 payé présent dans le DataStore",
				ra.lock == nil and type(s2) == "table" and s2.premium == true,
				("saison enregistrée : %s"):format(tostring(st.id))
			)
		end)
	end,
}
