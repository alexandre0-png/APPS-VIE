-- PassVerify : verification serveur d'un Game Pass accorde « provisoirement » (logique pure, tout est injecte).
-- PromptGamePassPurchaseFinished peut etre declenche par un client : l'evenement seul n'est jamais une preuve.
-- On accorde donc provisoirement, puis on relit la possession aupres du serveur Roblox (UserOwnsGamePassAsync) :
-- a +3 s puis toutes les 10 s pendant ~60 s. Possession confirmee -> definitif ; toujours fausse a la fin -> retire.

local PassVerify = {}

PassVerify.DELAYS = { 3, 10, 10, 10, 10, 10, 10 } -- attentes avant chaque lecture (cumul : 3, 13, 23... 63 s)

-- opts :
--   check() -> ok, owns      lecture de la possession (ok=false : erreur du service, aucune reponse)
--   wait(secondes)           attente (task.wait en prod)
--   isGone() -> bool         le joueur est parti : on s'arrete sans rien toucher
--   isConfirmed() -> bool    la cle est confirmee par ailleurs (relecture a la connexion) : jamais retiree ici
--   onConfirm()              possession confirmee par le serveur
--   onRevoke()               aucune confirmation : retirer le droit
--   delays                   (optionnel) tableau d'attentes
-- Retour : "confirmed", "kept" (deja confirmee par la connexion), "gone", "revoked" ou "unknown"
-- (le service n'a jamais repondu : le droit provisoire est conserve, un achat reel ne doit pas etre perdu sur une panne).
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
	opts.onRevoke()
	return "revoked"
end

return PassVerify
