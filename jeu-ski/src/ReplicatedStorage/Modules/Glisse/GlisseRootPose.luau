--!strict
-- GlisseRootPose : CFrame de la HumanoidRootPart d'un glisseur, composée à partir de l'état physique et de la liaison
-- d'animation (GlisseAnimLink). Une seule définition, utilisée par GlisseClient et rejouée hors ligne contre le validateur
-- freestyle du serveur (tests/glisse_anim_validateur.luau), qui lit le lacet et le salto sur cette CFrame :
--   base(avant, haut incliné) * décalage * Angles(salto, 0, 0) * Angles(0, bodyYaw, 0)
-- Les types CFrame et Vector3 sont injectés (Roblox en jeu, @lune/roblox en test).
local RootPose = {}

-- T : { CFrame = type CFrame, Vector3 = type Vector3, up = Vector3 vertical }. Physics, Link : modules. lc : Config/GlisseLink.
-- link : mémoire de liaison déjà avancée par Link.drive pour cette image (link.bank = inclinaison visuelle).
-- Retourne la CFrame de la racine.
function RootPose.compose(T: any, Physics: any, Link: any, lc: any, ctx: any, st: any, link: any, rootOffset: number, bodyYaw: number, dt: number): any
	local CF = T.CFrame
	local fwd, up, right = Physics.frame(ctx, st)
	-- normale portée par la racine : elle rejoint celle du terrain (au sol) ou la verticale (en l'air) à vitesse bornée ;
	-- dès qu'un salto commence elle vaut exactement la verticale (le serveur lit le salto sur cette CFrame)
	local n0 = if st.grounded then st.normal else T.up
	local nx, ny, nz = Link.rootNormal(link, lc, n0.X, n0.Y, n0.Z, Link.rootFiltered(st), dt)
	if not st.crashed then
		local gn = T.Vector3.new(nx, ny, nz)
		local r0 = fwd:Cross(gn)
		r0 = if r0.Magnitude > 1e-6 then r0.Unit else right
		up = gn * math.cos(link.bank) + r0 * math.sin(link.bank)
		-- pendant le rattrapage de la normale, fwd n'est plus perpendiculaire à up : l'axe droit est renormé pour que
		-- la CFrame écrite dans la racine reste une rotation rigide
		local r1 = fwd:Cross(up)
		right = if r1.Magnitude > 1e-6 then r1.Unit else r0
	end
	local base = CF.fromMatrix(st.pos, right, up)
	-- chute : corps allongé dans le sens de la glissade, roulé-boulé selon la vitesse (0 hors chute : remise à zéro)
	local pitch, fallYaw, roll = Link.fall(link, lc, st.crashed, st.vel:Dot(fwd), st.vel:Dot(right), st.speed, dt)
	if st.crashed then
		return base * CF.new(0, lc.fall.lift, 0) * CF.Angles(0, fallYaw, 0) * CF.Angles(pitch, 0, roll)
	end
	-- salto autour de l'axe droit de la trajectoire (même composition que FreestyleValidator.orientation)
	return base * CF.new(0, rootOffset, 0) * CF.Angles(st.flip or 0, 0, 0) * CF.Angles(0, bodyYaw, 0)
end

return RootPose
