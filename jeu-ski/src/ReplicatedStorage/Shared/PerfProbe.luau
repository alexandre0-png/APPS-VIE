--!strict
-- Shared/PerfProbe : sonde de diagnostic partagée par les scripts clients (un module = une instance par client).
-- Inerte tant que PerfProbe.enabled est faux (attribut Workspace PerfDebug, lu par Perf/PerfSys). Voir Shared/PerfKit.
local PerfKit = require(script.Parent:WaitForChild("PerfKit")) :: any
return PerfKit.newProbe(os.clock)
