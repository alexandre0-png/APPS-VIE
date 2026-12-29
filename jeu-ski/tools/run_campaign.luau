--!nocheck
-- Lance UNE campagne de l'émulateur (tools/emu/campaigns/<id>.luau) : un monde, plusieurs scénarios, une ligne par scénario.
-- Usage : lune run tools/run_campaign.luau -- <id> [--verbose] [--perf] [--root <autre révision>] [--loadasset-fail] [--deferred]
-- Code de sortie : 0 si tout est OK, 1 sinon. Voir docs/EXECUTION-REELLE.md.
local process = require("@lune/process")
local Kit = require("./emu/kit")
local Perf = Kit.Perf

local id = nil
local opts = {}
local verbose, perfPrint = false, false
local i = 1
while i <= #process.args do
	local a = process.args[i]
	if a == "--root" then
		i += 1
		opts.root = process.args[i]
	elseif a == "--verbose" then
		verbose = true
	elseif a == "--perf" then
		perfPrint = true
	elseif a == "--loadasset-fail" then
		opts.loadAsset = "fail"
	elseif a == "--deferred" then
		opts.signalBehavior = "Deferred"
	elseif string.sub(a, 1, 2) ~= "--" then
		id = a
	end
	i += 1
end
if not id then
	print("usage : lune run tools/run_campaign.luau -- <id> [--verbose] [--perf]")
	process.exit(2)
end

local campaign = require("./emu/campaigns/" .. id)
for k, v in campaign.boot or {} do
	if opts[k] == nil then
		opts[k] = v
	end
end
opts.verbose = verbose
local ctx = Kit.new(opts)
local ok, err = xpcall(function()
	campaign.run(ctx)
end, function(m)
	return tostring(m) .. "\n" .. debug.traceback()
end)
if not ok then
	ctx:step("campagne interrompue (erreur de la campagne elle-même)", false, err)
end
local report = ctx:finish()
Kit.print(id, report, verbose)

-- Budget par comptage : pics et fuites (croissance monotone après l'état stable), par côté.
local leakCount = 0
local function perfBlock(series)
	if #series.rows == 0 then
		return
	end
	local pk = Perf.peaks(series)
	print(
		("     [Compte] %-12s pics : inst=%d pièces=%d mesh=%d tris≈%d lum=%d émet=%d gui=%d conn=%d tâches=%d retenues=%d luaMo=%.0f, %d instances créées (%d relevés)"):format(
			series.label,
			pk.instances or 0,
			pk.parts or 0,
			pk.meshes or 0,
			pk.tris or 0,
			pk.lights or 0,
			pk.emitters or 0,
			pk.gui or 0,
			pk.connLive or 0,
			pk.tasks or 0,
			pk.held or 0,
			pk.luaMb or 0,
			series.rows[#series.rows].made or 0,
			#series.rows
		)
	)
	if perfPrint then
		for idx, r in series.rows do
			print("       " .. Perf.formatRow(series.t[idx], series.label, r))
		end
	end
	if campaign.leakCheck then
		local leaks = Perf.leaks(series, { from = (report.steadyAt or 0) + (campaign.leakCheck.settle or 30), minAbs = campaign.leakCheck.minAbs, minRel = campaign.leakCheck.minRel })
		for _, l in leaks do
			leakCount += 1
			print(("     [FUITE ?] %-12s %s : %d → %d en %.1f min simulées (+%.1f / min)"):format(series.label, l.metric, l.first, l.last, l.minutes, l.perMinute))
		end
	end
end
perfBlock(report.perf.server)
local names = {}
for name in report.perf.clients do
	table.insert(names, name)
end
table.sort(names)
for _, name in names do
	perfBlock(report.perf.clients[name])
end
if campaign.leakCheck then
	print(("[%s] %s/fuites — croissance monotone sur l'état stable : %d métrique(s) suspecte(s)"):format(if leakCount == 0 or campaign.leakCheck.report then "OK " else "KO ", id, leakCount))
	if leakCount > 0 and not campaign.leakCheck.report then
		report.ok = false
	end
end
process.exit(if report.ok then 0 else 1)
