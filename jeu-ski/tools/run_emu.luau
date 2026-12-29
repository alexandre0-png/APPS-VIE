--!nocheck
-- Exécution émulée complète du jeu (voir docs/EXECUTION-REELLE.md).
-- Usage : lune run tools/run_emu.luau [-- --root <dossier d'une autre révision>] [--verbose] [--loadasset-fail] [--no-studio] [--deferred]
local process = require("@lune/process")
local S = require("./emu/scenario")
local opts = {}
local verbose = false
local i = 1
while i <= #process.args do
	local a = process.args[i]
	if a == "--root" then
		i += 1
		opts.root = process.args[i]
	elseif a == "--verbose" then
		verbose = true
	elseif a == "--loadasset-fail" then
		opts.loadAsset = "fail"
	elseif a == "--no-studio" then
		opts.studio = false
	elseif a == "--deferred" then
		opts.signalBehavior = "Deferred"
	elseif a == "--wait" then
		i += 1
		opts.wait = tonumber(process.args[i])
	end
	i += 1
end
local report = S.run(opts)
S.print(report, verbose)
process.exit(if #report.problems == 0 then 0 else 1)
