-- UIController/GlisseBridge : relie l'API publique de la glisse (GlisseRuntime : état, discipline, événements) au HUD officiel.
-- Vitesse, discipline et chrono viennent de la glisse (lecture seule) ; rien n'est décidé ici : le chrono affiché est cosmétique,
-- les temps officiels et les récompenses restent côté serveur. Tolérant : sans glisse (Studio sans prototype), ne fait rien.
local RunService = game:GetService("RunService")

local GlisseBridge = {}

-- env : { setSpeed(studsPerSecond), setDiscipline(d), startTimer(), finishTimer(seconds), notify(action), trick(figure), isFreeMode() }
function GlisseBridge.start(env)
	task.spawn(function()
		local glisse = script.Parent.Parent:WaitForChild("Glisse", 20)
		local module = glisse and glisse:WaitForChild("GlisseRuntime", 20)
		if not module then
			return
		end
		local ok, Runtime = pcall(require, module)
		if not ok or type(Runtime) ~= "table" or not Runtime.events then
			return
		end
		local startedRun = false
		Runtime.events:connect(function(event: any)
			if type(event) ~= "table" then
				return
			end
			if event.type == "chrono_start" and env.isFreeMode() then
				env.startTimer()
				if not startedRun then
					startedRun = true
					env.notify("start_run")
				end
			elseif event.type == "chrono_finish" and env.isFreeMode() then
				local seconds = tonumber(event.time)
				if seconds and seconds == seconds and seconds >= 0 and seconds < 36000 then
					env.finishTimer(seconds)
				end
				env.notify("finish_run") -- ligne d'arrivée franchie (tutoriel)
			elseif event.type == "jump" then
				env.notify("jump")
			elseif event.type == "trick" and env.trick then
				env.trick(event.trick)
			end
		end)
		local published: any = nil
		-- Lecture de l'état à chaque image : vitesse, discipline. Les gestes du tutoriel (virer, freiner) n'en viennent PAS : une image de
		-- carving en ajustant son cap validait la leçon. GlisseClient les annonce quand la commande est tenue (GlisseClientRules).
		RunService.Heartbeat:Connect(function()
			local state = Runtime.getState()
			if state and type(state.speed) == "number" then
				env.setSpeed(state.speed)
			end
			-- publiée seulement quand elle CHANGE : republier à chaque image effaçait une demande faite en l'air ou à terre, en attente de réception
			local discipline = Runtime.getDiscipline()
			if discipline ~= published and (discipline == "ski" or discipline == "snowboard") then
				published = discipline
				env.setDiscipline(discipline)
			end
		end)
	end)
end

return GlisseBridge
