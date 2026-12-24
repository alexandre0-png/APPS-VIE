--!nocheck
local Kit = require("../kit")
local B = require("../lib/boutique")
local E = Kit.E
return {
	id = "zz_smoke",
	title = "essai",
	boot = B.boot({ skipServerScripts = { MountainBootstrap = true } }),
	run = function(ctx)
		B.seed(ctx, 1001, { wallet = { coins = 5000 } })
		local a = ctx:join(1001, "Alice")
		ctx:run(5)
		ctx:section("profil", "profil", function()
			ctx:step("chargé", B.waitLoaded(ctx, a, 20))
			local w = B.profile(ctx, a, "wallet")
			ctx:step("pièces", w and w.coins == 5000, w and w.coins)
			local ok, r = B.invoke(ctx, a, "ShopBuyItem", "ski_allmountain")
			ctx:step("achat", ok and r and r.ok, ok and r and tostring(r.err) or tostring(r))
			local ok2, st = B.invoke(ctx, a, "ProductsState")
			ctx:step("état produits", ok2 and st ~= nil, ok2 and B.count(st.blocked) or tostring(st))
			local p = B.buy(ctx, a, "product", "starter", "accept")
			ctx:step("invite", p ~= nil, p and p.state)
			ctx:run(5)
			local mk = B.market(ctx)
			ctx:step("reçu confirmé", p and p.receipt and mk:resolved(p.receipt.PurchaseId), p and p.receipt and mk:deliveries(p.receipt.PurchaseId))
			local inv = B.profile(ctx, a, "inventory")
			ctx:step("objets du pack", inv and inv.jacket_pack_start == true)
			local t0 = B.unix(ctx)
			B.jump(ctx, 3 * 86400)
			ctx:step("saut", math.abs(B.unix(ctx) - t0 - 3 * 86400) < 1, B.unix(ctx) - t0)
			local rec = B.stored(ctx, 1001)
			ctx:step("stocké", rec and rec.data.inventory.jacket_pack_start == true)
			print(E.dsControl(ctx.w):stats().calls, E.dsControl(ctx.w):budget("UpdateAsync"))
		end)
	end,
}
