-- PassVerify : verification serveur d'un Game Pass (logique pure, tout est injecte).
-- PromptGamePassPurchaseFinished peut etre declenche par un client : l'evenement seul n'est jamais une preuve.
-- RIEN n'est accorde sur l'evenement : on lit la possession aupres du serveur Roblox (UserOwnsGamePassAsync) a +3 s puis
-- toutes les 10 s pendant ~60 s, et le droit n'est accorde (onConfirm) QUE sur une reponse « vrai ». Reponse « faux » ou
-- service muet : rien n'est accorde ; le muet est reessaye plus tard (runRetrying). Delai minimal entre deux declenchements.

local PassVerify = {}

PassVerify.DELAYS = { 3, 10, 10, 10, 10, 10, 10 } -- attentes avant chaque lecture (cumul : 3, 13, 23... 63 s)

-- opts :
--   check() -> ok, owns      lecture de la possession (ok=false : erreur du service, aucune reponse)
--   wait(secondes)           attente (task.wait en prod)
--   isGone() -> bool         le joueur est parti : on s'arrete sans rien toucher
--   isConfirmed() -> bool    la cle est confirmee par ailleurs (relecture a la connexion) : jamais retiree ici
--   onConfirm()              possession confirmee par le serveur
--   onRevoke()               (optionnel) le service a repondu « non » partout : rien n'avait ete accorde, simple trace
--   delays                   (optionnel) tableau d'attentes
-- Retour : "confirmed", "kept" (deja confirmee par la connexion), "gone", "revoked" (refus definitif : rien accorde)
-- ou "unknown" (le service n'a jamais repondu : rien accorde, a reessayer plus tard ; la relecture a la connexion rattrape aussi).
function PassVerify.run(opts)
	local delays = opts.delays or PassVerify.DELAYS
	local answered = false -- au moins une reponse definitive « non »
	for _, delay in ipairs(delays) do
		opts.wait(delay)
		if opts.isGone() then
			return "gone"
		end
		if opts.isConfirmed() then
			return "kept"
		end
		local ok, owns = opts.check()
		if opts.isGone() then
			return "gone"
		end
		if ok then
			if owns == true then
				opts.onConfirm()
				return "confirmed"
			end
			answered = true
		end
	end
	if opts.isConfirmed() then
		return "kept"
	end
	if not answered then
		return "unknown"
	end
	if opts.onRevoke then
		opts.onRevoke()
	end
	return "revoked"
end

PassVerify.MIN_GAP = 30 -- secondes minimales entre deux declenchements de la verification pour un meme joueur
PassVerify.RETRY_ROUNDS = 5 -- series de lectures reessayees apres un silence total du service
PassVerify.RETRY_PAUSE = 120 -- pause entre deux series

-- Un nouveau declenchement est-il autorise ? last : horloge du dernier declenchement accepte (nil : jamais).
function PassVerify.allowTrigger(last, now)
	return last == nil or now - last >= PassVerify.MIN_GAP
end

-- Rejoue run tant que le service reste muet ("unknown"), avec une pause entre les series (opts.rounds / opts.pause).
function PassVerify.runRetrying(opts)
	local rounds = opts.rounds or PassVerify.RETRY_ROUNDS
	local outcome = "unknown"
	for round = 1, rounds do
		outcome = PassVerify.run(opts)
		if outcome ~= "unknown" then
			return outcome
		end
		if round < rounds then
			opts.wait(opts.pause or PassVerify.RETRY_PAUSE)
			if opts.isGone() then
				return "gone"
			end
		end
	end
	return outcome
end

return PassVerify
