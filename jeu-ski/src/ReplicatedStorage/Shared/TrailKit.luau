-- Shared/TrailKit : règles pures de la traînée de glisse cosmétique (objets du slot « trail »). Aucune Instance : testé sous Lune.
-- Le serveur ne décrit que la couleur et un débit de base (AvatarRenderer : attributs BoutiqueTrailColor / BoutiqueTrailRate) ;
-- chaque client construit SES émetteurs (TrailFx) avec SES réglages : plafond de particules selon Ski_ParticleScale / qualité /
-- réduction d'effets (AmbientKit.effectScale), au plus MaxOthers traînées d'autres joueurs. Aucun effet sur la glisse.

local TrailKit = {}

TrailKit.MaxRate = 14 -- particules/s, plafond absolu quelle que soit la rareté
TrailKit.MinSpeed = 6 -- studs/s : en dessous (à l'arrêt, au village) l'émetteur est coupé
TrailKit.MaxOthers = 6 -- traînées des autres joueurs rendues en même temps (les plus proches)
TrailKit.OthersMinScale = 0.3 -- sous cette échelle d'effets, seules les traînées du joueur local sont rendues
TrailKit.MinScale = 0.1 -- sous cette échelle, plus aucune particule
TrailKit.Lifetime = 1.1 -- secondes : au plus MaxRate x Lifetime particules vivantes par émetteur

local function finite(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- Débit à appliquer à un émetteur (0 = coupé). baseRate vient du serveur (donnée non fiable côté client : bornée ici).
function TrailKit.rate(baseRate: any, effectScale: any, speed: any): number
	if not finite(baseRate) or not finite(effectScale) or not finite(speed) then
		return 0
	end
	if effectScale < TrailKit.MinScale or speed < TrailKit.MinSpeed or baseRate <= 0 then
		return 0
	end
	local scale = math.clamp(effectScale, 0, 1)
	return math.floor(math.min(baseRate, TrailKit.MaxRate) * scale)
end

-- Les traînées des autres joueurs sont-elles rendues ? (réduction d'effets ou échelle basse : non)
function TrailKit.showOthers(effectScale: any, reduceEffects: any): boolean
	return reduceEffects ~= true and finite(effectScale) and effectScale >= TrailKit.OthersMinScale
end

-- Couleur valide (composantes 0..1 finies) ; `color` = { r, g, b } extrait d'un Color3 par l'appelant.
function TrailKit.validColor(r: any, g: any, b: any): boolean
	return finite(r) and finite(g) and finite(b) and r >= 0 and r <= 1 and g >= 0 and g <= 1 and b >= 0 and b <= 1
end

-- entries : { { id = <clé>, dist = <distance> } } des autres joueurs porteurs d'une traînée -> ensemble { [id] = true } des
-- MaxOthers plus proches (égalités départagées par id : résultat stable, pas de clignotement).
function TrailKit.pickOthers(entries: any, maxCount: number?): { [any]: boolean }
	local limit = maxCount or TrailKit.MaxOthers
	local list = {}
	if type(entries) ~= "table" then
		return list
	end
	for _, e in entries do
		if type(e) == "table" and finite(e.dist) then
			table.insert(list, e)
		end
	end
	table.sort(list, function(a, b)
		if a.dist ~= b.dist then
			return a.dist < b.dist
		end
		return tostring(a.id) < tostring(b.id)
	end)
	local out = {}
	for i = 1, math.min(#list, limit) do
		out[list[i].id] = true
	end
	return out
end

return TrailKit
