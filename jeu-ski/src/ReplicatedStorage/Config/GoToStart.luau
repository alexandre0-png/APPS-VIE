--!strict
-- Config/GoToStart : règles de « Aller au départ » (carte plein écran et panneau « Départs »). Données seules ; logique pure dans
-- Shared/GoToStart, exécution serveur dans ServerScriptService/Glisse/GlisseServer (un seul écrivain, via AntiExploit.reposition).
return {
	cooldownSeconds = 8, -- délai minimal entre deux demandes d'un même joueur (aussi limité à 1 / 8 s par le routeur de remotes)
	radius = 120, -- studs (3D) autour de l'arrivée (sommet) d'une remontée ouverte qui dessert le départ
	serveMaxDistance = 900, -- une remontée dessert un départ s'il est à cette distance horizontale au plus de son arrivée…
	serveMaxDrop = 40, -- …et à cette différence d'altitude au plus (même plateau)
	plateauMargin = 45, -- le plateau de départ d'une piste = plateau (Config/World.plains) contenant son départ, à cette marge près
	plateauYTolerance = 25, -- altitude du joueur sur un plateau : ± cette valeur
	spawnBack = 2.5, -- studs en amont de la porte de départ (s = -spawnBack)
	jitter = 1.2, -- décalage latéral déterministe par joueur (studs) : plusieurs joueurs ne s'empilent pas
}
