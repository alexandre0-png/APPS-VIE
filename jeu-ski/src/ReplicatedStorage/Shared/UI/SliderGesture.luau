-- Shared/UI/SliderGesture : geste sur un curseur posé dans une liste défilante (pur, testé sous Lune).
-- Au doigt, poser le pouce sur la piste ne change rien : le geste devient un RÉGLAGE quand le mouvement horizontal domine et dépasse
-- `Threshold` px ; il appartient au DÉFILEMENT (abandonné) quand le vertical domine ; relâché sans bouger, c'est un appui (valeur posée).
-- À la souris, le réglage commence tout de suite (la molette défile, aucune ambiguïté).

local SliderGesture = {}

SliderGesture.Threshold = 8 -- px

-- state : "pending" | "drag" | "scroll"
function SliderGesture.begin(x: number, y: number, touch: boolean)
	return { x = x, y = y, state = if touch then "pending" else "drag" }
end

-- Mouvement : retourne vrai si le curseur doit suivre `x`.
function SliderGesture.move(g, x: number, y: number): boolean
	if g.state == "pending" then
		local dx, dy = math.abs(x - g.x), math.abs(y - g.y)
		if math.max(dx, dy) >= SliderGesture.Threshold then
			g.state = if dx > dy then "drag" else "scroll"
		end
	end
	return g.state == "drag"
end

-- Relâchement : retourne vrai si la valeur doit être posée à la position du relâchement (appui simple ou fin de réglage).
function SliderGesture.finish(g, x: number, y: number): boolean
	SliderGesture.move(g, x, y)
	local apply = g.state ~= "scroll"
	g.state = "done"
	return apply
end

return SliderGesture
