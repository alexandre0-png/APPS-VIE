# Ciels (skybox) photoréalistes alpins de « Ski & Snow Battle » : 6 ambiances x 6 faces 1024x1024 JPEG.
#
# Usage (Blender 5.3 en module Python : bpy, numpy, pillow) :
#   python make_sky.py render   # rendus Cycles -> fichiers .npy dans TMP (ciels + anneau de montagnes)
#   python make_sky.py post     # composition, projection cube, contrôles, planche-contact  (défaut : les deux)
#
# CONVENTION DES FACES (repère Roblox : X droite, Y haut, Z vers l'arrière ; faces vues de l'INTÉRIEUR, non miroir)
# Pour un pixel (u, v) de la face, u de -1 (gauche) à +1 (droite), v de -1 (haut de l'image) à +1 (bas) :
#   Ft : regarde -Z, direction = ( u, -v, -1)   droite de l'image = +X, haut = +Y
#   Bk : regarde +Z, direction = (-u, -v, +1)   droite de l'image = -X, haut = +Y
#   Rt : regarde +X, direction = (+1, -v,  u)   droite de l'image = +Z, haut = +Y
#   Lf : regarde -X, direction = (-1, -v, -u)   droite de l'image = -Z, haut = +Y
#   Up : regarde +Y, direction = ( u, +1, -v)   droite = +X, BAS de l'image adjacent à Ft (-Z)
#   Dn : regarde -Y, direction = ( u, -1,  v)   droite = +X, HAUT de l'image adjacent à Ft (-Z)
# Azimut (repère Roblox) : angle depuis -Z vers +X (0° = Ft, 90° = Rt, 180° = Bk, 270° = Lf).
# Panorama équirectangulaire intermédiaire : colonne = azimut de -180° à +180° (centre = Ft), ligne = élévation +90° -> -90°.
# Correspondance Blender : X_bl = X_rbx, Y_bl = -Z_rbx, Z_bl = Y_rbx (caméra panoramique regardant +Y_bl ;
# vérifié par rendu d'étalonnage : sun_rotation du nœud Sky Texture = azimut ci-dessus).
# Chaîne de montagnes continue sur 360° (3 plans, perspective aérienne), aucune trouée : la continuité aux arêtes
# vient uniquement du fait que les 6 faces sont rééchantillonnées dans la même image équirectangulaire, sur
# laquelle toutes les retouches (saturation, brume, dégradés, tramage) sont faites AVANT la projection.
# Au-dessus de 35° d'élévation (et sous -12°) l'image est symétrique en azimut : Up et Dn sont invariantes par
# rotation de 90°, et un miroir gauche/droite éventuel se rattrape par un lacet du ciel (SkyboxOrientation).
import os, sys, math, json
import numpy as np

# ---------------------------------------------------------------- paramètres nommés
SUN_AZIMUTH = {"day": 200.0, "high_altitude": 180.0, "sunset": 270.0}   # degrés, repère Roblox (-Z vers +X)
SUN_ELEVATION = {"day": 50.0, "high_altitude": 55.0, "sunset": 3.0}
MOON_AZIMUTH, MOON_ELEVATION = 130.0, 32.0        # éclairage des montagnes de nuit (la lune de Roblox reste libre)
OBS_ALTITUDE = {"day": 2000.0, "high_altitude": 3000.0, "sunset": 2000.0}
AEROSOL = {"day": 0.55, "high_altitude": 0.12, "sunset": 0.9}
TERRAIN_YAW = 0.0            # lacet (degrés) de l'anneau de montagnes
MAX_PEAK_DEG = 8.0           # élévation maximale des sommets
AMBIANCES = ["day", "high_altitude", "sunset", "night", "fog", "snowfall"]
FACES = ["Bk", "Dn", "Ft", "Lf", "Rt", "Up"]
FACE_PX, JPEG_Q = 1024, 92
PW, PH = 4096, 2048          # panorama (une seule image équirectangulaire par ambiance, projetée ensuite en 6 faces)
BAND_Y0, BAND_Y1 = 928, 1136  # lignes (depuis le bas) de la bande rendue avec les montagnes (~ -8.4° .. +9.8°)
SAMPLES = int(os.environ.get("SKY_SAMPLES", 160))

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "sky"))
TMP = os.environ.get("SKY_TMP", "/tmp/claude-0/s/584654430422/scratchpad/sky")

# ---------------------------------------------------------------- bruit fractal (numpy)
def _hash(ix, iy, seed):
    h = (ix * 374761393 + iy * 668265263 + seed * 1442695041) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return (h ^ (h >> 16)) & 0xFFFFFFFF

def perlin(x, y, seed=0):
    x0 = np.floor(x).astype(np.int64); y0 = np.floor(y).astype(np.int64)
    fx = (x - x0).astype(np.float32); fy = (y - y0).astype(np.float32)
    sx = fx * fx * fx * (fx * (fx * 6 - 15) + 10); sy = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
    def g(ix, iy, dx, dy):
        a = _hash(ix, iy, seed).astype(np.float32) * np.float32(2 * math.pi / 4294967296.0)
        return np.cos(a) * dx + np.sin(a) * dy
    n00 = g(x0, y0, fx, fy); n10 = g(x0 + 1, y0, fx - 1, fy)
    n01 = g(x0, y0 + 1, fx, fy - 1); n11 = g(x0 + 1, y0 + 1, fx - 1, fy - 1)
    return ((n00 + (n10 - n00) * sx) * (1 - sy) + (n01 + (n11 - n01) * sx) * sy) * np.float32(1.5)

def fbm(x, y, octaves, seed, lac=2.0, gain=0.5):
    s = np.zeros(x.shape, np.float32); a = 1.0; tot = 0.0
    for i in range(octaves):
        s += a * perlin(x, y, seed + i); tot += a; x = x * lac; y = y * lac; a *= gain
    return s / tot

def ridged(x, y, octaves, seed, lac=2.07, gain=0.47):
    s = np.zeros(x.shape, np.float32); a = 1.0; w = np.ones(x.shape, np.float32); tot = 0.0
    for i in range(octaves):
        n = 1.0 - np.abs(perlin(x, y, seed + i)); n = n * n
        s += a * n * w; tot += a
        w = np.clip(n * 1.6, 0, 1); x = x * lac + 13.7; y = y * lac - 7.3; a *= gain
    return s / tot

def smoothstep(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1); return t * t * (3 - 2 * t)

def terrain(NA=6144, NR=800, r0=9000.0, r1=82000.0):
    """Chaîne continue sur 360° en 3 plans (12-20 km, 24-38 km, 45-70 km) : grille polaire (NR x NA),
    hauteurs en mètres relatives à l'observateur. Aucune trouée, aucun bord : la hauteur apparente varie
    de ~1,5° (seul le plan lointain) à ~7° (massifs proches)."""
    th = (np.arange(NA, dtype=np.float64) / NA) * 2 * math.pi + math.radians(TERRAIN_YAW)
    r = r0 * (r1 / r0) ** (np.arange(NR, dtype=np.float64) / (NR - 1))
    R, T = np.meshgrid(r, th, indexing="ij")
    X = R * np.sin(T); Y = R * np.cos(T)          # azimut 0 = +Y Blender (= -Z Roblox), sens vers +X
    wx = X + 2800 * fbm(X / 10000, Y / 10000, 3, 11); wy = Y + 2800 * fbm(X / 10000 + 5.2, Y / 10000 - 3.1, 3, 23)
    rg = ridged(wx / 9500, wy / 9500, 9, 41, gain=0.42)            # arêtes larges, détail décroissant (sinon : aiguilles)
    q = np.clip(rg / np.percentile(rg, 99.7), 0, 1.15)               # aucun plafond dans la plage utile : un plafond coupe les sommets à plat
    big = 0.62 + 0.38 * smoothstep(-0.35, 0.45, fbm(X / 9000 - 3.3, Y / 9000 + 8.8, 3, 131))   # sommets inégaux
    shape = (0.10 + 0.98 * q ** 1.9) * big                           # pics (~1) rares et pointus, épaules, cols (~0.2)
    det = fbm(wx / 600, wy / 600, 4, 77)                             # détail de roche
    lr = np.log(R)
    def win(c, lo, hi):                                              # fenêtre radiale lisse d'un plan
        return smoothstep(math.log(lo), math.log(c), lr) * smoothstep(math.log(hi), math.log(c), lr)
    m1 = smoothstep(-0.12, 0.3, fbm(X / 26000, Y / 26000, 3, 5))     # massifs proches présents / absents
    m2 = 0.45 + 0.55 * smoothstep(-0.3, 0.3, fbm(X / 40000 + 9.1, Y / 40000, 3, 6))
    m3 = 0.6 + 0.4 * smoothstep(-0.3, 0.3, fbm(X / 60000, Y / 60000 + 4.4, 2, 7))
    curv = R * R / (2 * 6371000.0)
    tan = lambda d: math.tan(math.radians(d))
    h = -900.0 + shape * (win(15500, 10500, 23000) * (900 + R * tan(7.6)) * m1
                          + win(30000, 21000, 43000) * (900 + R * tan(5.0)) * m2
                          + win(56000, 40000, 80000) * (900 + curv + R * tan(3.3)) * m3) + 28 * det
    h -= curv                                                        # courbure terrestre
    el = np.degrees(np.arctan2(h, R)); top = float(el.max())         # jamais > MAX_PEAK_DEG ; courbe strictement croissante : aucun sommet aplati
    u = np.maximum(el, 0) / top; g = 1.45 * MAX_PEAK_DEG / top       # pente continue à l'horizon (sinon : une ligne nette)
    h = np.where(el > 0, R * np.tan(np.radians(MAX_PEAK_DEG * u * (1.45 - 0.45 * u))), h * g)
    # pente -> neige / roche
    dr = np.gradient(h, axis=0) / np.gradient(R, axis=0)
    dt = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * R * (2 * math.pi / NA))
    slope = np.sqrt(dr * dr + dt * dt)
    nz = fbm(wx / 240, wy / 240, 3, 91); nl = fbm(wx / 2200, wy / 2200, 3, 3)
    rock = smoothstep(0.80, 1.35, slope + 0.3 * nz + 0.18 * nl)
    snow = np.array([0.84, 0.86, 0.9], np.float32); rk = np.array([0.085, 0.075, 0.07], np.float32)
    sv = (0.86 + 0.14 * np.clip(nl * 2 + 0.5, 0, 1) - 0.1 * smoothstep(0.35, 0.62, slope))[..., None]   # neige non uniforme (soufflée, pentes)
    col = snow[None, None] * sv * (1 - rock[..., None]) + rk[None, None] * (0.7 + 0.6 * nz[..., None]) * rock[..., None]
    return X.astype(np.float32), Y.astype(np.float32), h.astype(np.float32), col.astype(np.float32)

# ---------------------------------------------------------------- rendus Blender
def render_all():
    import bpy
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene; sc.render.engine = "CYCLES"; sc.cycles.device = "CPU"
    sc.render.threads_mode = "FIXED"; sc.render.threads = 4
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = PW, PH, 100
    sc.render.image_settings.file_format = "OPEN_EXR"; sc.render.image_settings.color_depth = "32"
    sc.cycles.max_bounces = 3; sc.cycles.caustics_reflective = False; sc.cycles.caustics_refractive = False
    sc.cycles.use_adaptive_sampling = False; sc.render.use_persistent_data = True
    sc.cycles.sample_clamp_indirect = 8.0
    cam = bpy.data.cameras.new("pano"); cam.type = "PANO"; cam.panorama_type = "EQUIRECTANGULAR"
    cam.clip_start = 10; cam.clip_end = 500000
    co = bpy.data.objects.new("pano", cam); sc.collection.objects.link(co); sc.camera = co
    co.rotation_euler = (math.pi / 2, 0, 0)
    w = bpy.data.worlds.new("sky"); sc.world = w; w.use_nodes = True; nt = w.node_tree
    bg = nt.nodes["Background"]; sky = nt.nodes.new("ShaderNodeTexSky"); sky.sky_type = "MULTIPLE_SCATTERING"
    w.cycles.sampling_method = "MANUAL"; w.cycles.sample_map_resolution = 4096

    def set_sky(elev, az, alt, aer, disc):
        sky.sun_elevation = math.radians(elev); sky.sun_rotation = math.radians(az)
        sky.altitude = alt; sky.air_density = 1.0; sky.aerosol_density = aer; sky.ozone_density = 1.0
        sky.sun_disc = disc; sky.sun_size = math.radians(1.5 if disc else 0.545)
        sky.sun_intensity = 1.0                                     # disque élargi (moins de bruit) ; Cycles conserve l'éclairement
        for l in list(bg.inputs[0].links): nt.links.remove(l)
        nt.links.new(sky.outputs[0], bg.inputs[0])

    def read_exr(path, h):
        im = bpy.data.images.load(path); a = np.empty(PW * h * 4, np.float32); im.pixels.foreach_get(a)
        bpy.data.images.remove(im); return a.reshape(h, PW, 4)[::-1].copy()

    def render(name, h):
        sc.render.filepath = os.path.join(TMP, name + ".exr"); bpy.ops.render.render(write_still=True)
        np.save(os.path.join(TMP, name + ".npy"), read_exr(sc.render.filepath, h).astype(np.float16 if name.startswith("sky") else np.float32))
        os.remove(sc.render.filepath); print("rendu", name, flush=True)

    # 1) ciels seuls (disque solaire désactivé), panorama complet, 1 échantillon (ciel lisse)
    sc.cycles.samples = 1; sc.cycles.use_denoising = False; sc.render.film_transparent = False
    for a in SUN_AZIMUTH:
        set_sky(SUN_ELEVATION[a], SUN_AZIMUTH[a], OBS_ALTITUDE[a], AEROSOL[a], False); render("sky_" + a, PH)

    # 2) anneau de montagnes
    X, Y, H, C = terrain(); NR, NA = H.shape
    me = bpy.data.meshes.new("mnt"); me.vertices.add(NR * NA)
    me.vertices.foreach_set("co", np.stack([X, Y, H], -1).ravel())
    i = np.arange(NR - 1)[:, None] * NA; j = np.arange(NA)[None, :]; jn = (j + 1) % NA
    quads = np.stack([i + j, i + NA + j, i + NA + jn, i + jn], -1).reshape(-1, 4).astype(np.int32)
    me.loops.add(quads.size); me.loops.foreach_set("vertex_index", quads.ravel())
    me.polygons.add(len(quads)); me.polygons.foreach_set("loop_start", np.arange(len(quads), dtype=np.int32) * 4)
    me.polygons.foreach_set("loop_total", np.full(len(quads), 4, np.int32))
    me.update(calc_edges=True); me.shade_smooth()
    ca = me.color_attributes.new("col", "FLOAT_COLOR", "POINT")
    ca.data.foreach_set("color", np.concatenate([C, np.ones(C.shape[:2] + (1,), np.float32)], -1).ravel())
    ob = bpy.data.objects.new("mnt", me); sc.collection.objects.link(ob)
    mat = bpy.data.materials.new("mnt"); mat.use_nodes = True; n = mat.node_tree; n.nodes.clear()
    out = n.nodes.new("ShaderNodeOutputMaterial"); at = n.nodes.new("ShaderNodeAttribute"); at.attribute_name = "col"
    pb = n.nodes.new("ShaderNodeBsdfPrincipled"); pb.inputs["Roughness"].default_value = 0.75
    pb.inputs["Specular IOR Level"].default_value = 0.25
    n.links.new(at.outputs["Color"], pb.inputs["Base Color"])
    em = n.nodes.new("ShaderNodeEmission"); geo = n.nodes.new("ShaderNodeNewGeometry"); ln = n.nodes.new("ShaderNodeVectorMath"); ln.operation = "LENGTH"
    n.links.new(geo.outputs["Position"], ln.inputs[0]); n.links.new(ln.outputs["Value"], em.inputs["Strength"])
    me.materials.append(mat)
    sc.render.film_transparent = True; sc.render.use_border = True; sc.render.use_crop_to_border = True
    sc.render.border_min_x, sc.render.border_max_x = 0.0, 1.0
    sc.render.border_min_y, sc.render.border_max_y = BAND_Y0 / PH, BAND_Y1 / PH
    bh = BAND_Y1 - BAND_Y0
    # distance (m) : matériau émissif = longueur du rayon
    n.links.new(em.outputs[0], out.inputs[0]); set_sky(50, 200, 2000, 0.5, False); bg.inputs[1].default_value = 0.0
    sc.cycles.samples = 8; sc.cycles.use_denoising = False; render("dist", bh); bg.inputs[1].default_value = 1.0
    # beauté, éclairée par le ciel physique AVEC son disque solaire (lumière seulement : film transparent)
    n.links.new(pb.outputs[0], out.inputs[0]); sc.cycles.samples = SAMPLES
    try:
        sc.cycles.use_denoising = True; sc.cycles.denoiser = "OPENIMAGEDENOISE"
    except Exception as e:
        print("débruiteur indisponible :", e); sc.cycles.use_denoising = False
    for a in SUN_AZIMUTH:
        set_sky(SUN_ELEVATION[a], SUN_AZIMUTH[a], OBS_ALTITUDE[a], AEROSOL[a], True); render("mnt_" + a, bh)
    if os.environ.get("SKY_ESSAI"): return                        # essai rapide : ambiances ensoleillées seulement
    set_sky(MOON_ELEVATION, MOON_AZIMUTH, 2000, 0.3, True); render("mnt_moon", bh)
    for l in list(bg.inputs[0].links): nt.links.remove(l)
    bg.inputs[0].default_value = (1, 1, 1, 1); render("mnt_overcast", bh)        # ciel couvert : lumière diffuse uniforme

# ---------------------------------------------------------------- post-traitement
def srgb(x):
    x = np.clip(x, 0, 1); return np.where(x <= 0.0031308, 12.92 * x, 1.055 * np.power(x, 1 / 2.4) - 0.055)

LUMA = np.array([0.2126, 0.7152, 0.0722], np.float32)
def saturate(x, s):
    l = (x * LUMA).sum(-1, keepdims=True); return np.maximum(l + (x - l) * s, 0)

def tonemap(x, exposure, shoulder=1.0):
    x = np.maximum(x, 0) * exposure                     # épaule exponentielle sur le canal max (teinte conservée), puis sRGB
    m = np.maximum(x.max(-1, keepdims=True), 1e-6); m2 = 1 - np.exp(-m * shoulder)
    return srgb(x * (m2 / m))

def hexc(s): return np.array([int(s[i:i + 2], 16) for i in (1, 3, 5)], np.float32) / 255.0

def blur_wrap(a, n):
    """moyenne glissante circulaire le long de l'axe 0"""
    k = np.ones(n, np.float32) / n; pad = np.concatenate([a[-n:], a, a[:n]], 0)
    return np.stack([np.convolve(pad[:, c], k, "same") for c in range(a.shape[1])], 1)[n:-n]

ELEV = (90.0 - (np.arange(PH, dtype=np.float32) + 0.5) / PH * 180.0)       # élévation de chaque ligne
AZ = ((np.arange(PW, dtype=np.float32) + 0.5) / PW * 360.0 - 180.0)        # azimut de chaque colonne

def compose(amb):
    r0, r1 = PH - BAND_Y1, PH - BAND_Y0                                     # lignes (depuis le haut) de la bande
    dist = np.load(os.path.join(TMP, "dist.npy")); alpha = np.clip(dist[..., 3:4], 0, 1)
    d = dist[..., 0:1] / np.maximum(alpha, 1e-4)
    rng = np.random.default_rng(7)
    if amb in SUN_AZIMUTH:
        sky = np.load(os.path.join(TMP, f"sky_{amb}.npy"))[..., :3].astype(np.float32)
        mnt = np.load(os.path.join(TMP, f"mnt_{amb}.npy"))
        expo = {"day": 0.125, "high_altitude": 0.12, "sunset": 0.40}[amb]
        sky = saturate(sky, {"day": 1.28, "high_altitude": 1.42, "sunset": 1.3}[amb])        # rendu « photo » du bleu
        if amb == "high_altitude":                                          # ciel d'altitude : plus sombre vers le zénith
            sky *= (1 - 0.3 * smoothstep(8.0, 60.0, ELEV))[:, None, None]
        L = {"day": 42000.0, "high_altitude": 75000.0, "sunset": 62000.0}[amb]
        mgain = {"day": 0.36, "high_altitude": 0.36, "sunset": 0.8}[amb]   # compression des hautes lumières de la neige
        e1 = np.searchsorted(-ELEV, -2.6); e0 = np.searchsorted(-ELEV, -0.6)
        hz = saturate(blur_wrap(sky[e1:e0].mean(0), 96), 0.55)              # couleur de brume par azimut
        if amb == "sunset":                                                 # ceinture de Vénus (rose) à l'opposé du soleil
            anti = 0.5 - 0.5 * np.cos(np.radians(AZ - SUN_AZIMUTH[amb]))    # 0 côté soleil, 1 à l'opposé
            band = np.exp(-((ELEV - 7.0) / 6.0) ** 2)[:, None] * (anti ** 1.5)[None, :]
            lum = sky.mean(-1, keepdims=True)
            sky = sky * (1 - 0.55 * band[..., None]) + 0.55 * band[..., None] * lum * np.array([1.38, 0.86, 0.95], np.float32)
            low = smoothstep(5.0, 0.0, ELEV)[:, None] * (anti ** 1.5)[None, :]   # ombre de la Terre : bleu-gris sous la ceinture
            sky = sky * (1 - 0.35 * low[..., None]) + 0.35 * low[..., None] * lum * np.array([0.78, 0.9, 1.25], np.float32)
            hz = saturate(blur_wrap(sky[e1:e0].mean(0), 96), 0.42) * 0.72   # brume du couchant : sobre, plus sombre que le ciel
        f = 1 - np.exp(-d / L)
        band = mgain * saturate(mnt[..., :3] / np.maximum(mnt[..., 3:4], 1e-4), 0.8 if amb != "sunset" else 1.15) * (1 - f) + hz[None] * f
        pano = sky; pano[r0:r1] = pano[r0:r1] * (1 - alpha) + band * alpha
        ground = saturate(hz, 0.5) * (np.array([0.62, 0.68, 0.8], np.float32) if amb == "sunset" else 0.9)
        tm = lambda x: tonemap(x, expo)
    else:
        if amb == "night":
            zen, hor = hexc("#05070f"), hexc("#131c33"); L = 55000.0
            mnt = np.load(os.path.join(TMP, "mnt_moon.npy")); gain, tint = 0.016, np.array([0.62, 0.78, 1.25], np.float32)
        elif amb == "fog":
            zen, hor = np.array([0.855, 0.865, 0.875], np.float32), np.array([0.775, 0.79, 0.805], np.float32); L = 2300.0
            mnt = np.load(os.path.join(TMP, "mnt_overcast.npy")); gain, tint = 0.62, np.array([0.97, 1.0, 1.04], np.float32)
        else:
            zen, hor = np.array([0.555, 0.585, 0.635], np.float32), np.array([0.475, 0.505, 0.56], np.float32); L = 3200.0
            mnt = np.load(os.path.join(TMP, "mnt_overcast.npy")); gain, tint = 0.42, np.array([0.94, 1.0, 1.08], np.float32)
        t = np.clip(ELEV / 90.0, 0, 1); t = 1 - (1 - t) ** (2.2 if amb == "night" else 1.6)      # dégradé horizon -> zénith (sRGB)
        col = hor[None] * (1 - t[:, None]) + zen[None] * t[:, None]
        pano = np.repeat(col[:, None, :], PW, 1).astype(np.float32)
        if amb != "night":                                                  # couvert : très légères nappes basses fréquences
            a = np.radians(AZ)[None, :]; e = ELEV[:, None]
            x, y = np.cos(a) * 2.2 + e * 0.035, np.sin(a) * 2.2 + e * 0.11          # nappes étirées horizontalement
            cl = fbm(x, y, 3, 303) * (0.03 if amb == "fog" else 0.05)
            pano *= (1 + cl * smoothstep(-5, 8, e))[..., None]
        m = mnt[..., :3] / np.maximum(mnt[..., 3:4], 1e-4)
        m = srgb(m * gain / (1 + m * gain) * 1.0) * tint[None, None] if amb != "night" else np.power(np.clip(m * gain, 0, None) / (1 + m * gain), 0.8) * tint[None, None]
        hzc = hor * (1.12 if amb == "night" else 1.0)
        f = 1 - np.exp(-d / L)
        band = m * (1 - f) + hzc[None, None] * f
        pano[r0:r1] = pano[r0:r1] * (1 - alpha) + band * alpha
        ground = np.repeat((hzc if amb != "night" else hexc("#161b29"))[None], PW, 0)       # nuit : sol gris-bleu peu saturé
        tm = lambda x: x
    # sous l'horizon : sol brumeux uni
    gmean = ground.mean(0, keepdims=True)
    wg = smoothstep(-0.6, -5.5, ELEV)[:, None, None]                         # terrain -> brume
    wu = smoothstep(-3.0, -12.0, ELEV)[:, None, None]                        # brume par azimut -> couleur unie
    gcol = ground[None] * (1 - wu) + gmean[None] * wu
    pano = pano * (1 - wg) + gcol * wg
    # haut du ciel : symétrie en azimut (fondu 20° -> 35°)
    ws = smoothstep(20.0, 35.0, ELEV)[:, None, None]
    pano = pano * (1 - ws) + pano.mean(1, keepdims=True) * ws
    out = tm(pano)
    if amb == "sunset": out = np.clip(out, 0, 1)
    out = out * 255.0 + (rng.random(out.shape, dtype=np.float32) - rng.random(out.shape, dtype=np.float32)) * 0.7   # tramage anti-banding
    return np.clip(out, 0, 255).astype(np.float32)

def face_dirs(face, n):
    c = (np.arange(n, dtype=np.float32) + 0.5) / n * 2 - 1; u, v = np.meshgrid(c, c); o = np.ones_like(u)
    return {"Ft": (u, -v, -o), "Bk": (-u, -v, o), "Rt": (o, -v, u), "Lf": (-o, -v, -u), "Up": (u, o, -v), "Dn": (u, -o, v)}[face]

def sample(pano, x, y, z):
    az = np.arctan2(x, -z); el = np.arctan2(y, np.sqrt(x * x + z * z))
    px = (az / (2 * math.pi) + 0.5) * PW - 0.5; py = (0.5 - el / math.pi) * PH - 0.5
    x0 = np.floor(px).astype(np.int64); y0 = np.floor(py).astype(np.int64); fx = (px - x0)[..., None]; fy = (py - y0)[..., None]
    xa, xb = x0 % PW, (x0 + 1) % PW; ya, yb = np.clip(y0, 0, PH - 1), np.clip(y0 + 1, 0, PH - 1)
    return (pano[ya, xa] * (1 - fx) + pano[ya, xb] * fx) * (1 - fy) + (pano[yb, xa] * (1 - fx) + pano[yb, xb] * fx) * fy

def make_faces(amb, pano):
    from PIL import Image
    ss = 2; n = FACE_PX * ss
    for face in FACES:
        img = sample(pano, *face_dirs(face, n)).reshape(FACE_PX, ss, FACE_PX, ss, 3).mean((1, 3))
        if face in ("Up", "Dn"):                                            # symétrie exacte par rotation de 90°
            img = (img + np.rot90(img, 1) + np.rot90(img, 2) + np.rot90(img, 3)) / 4
        p = os.path.join(OUT, f"{amb}_{face}.jpg"); q = JPEG_Q
        while True:
            Image.fromarray(np.clip(img + 0.5, 0, 255).astype(np.uint8)).save(p, quality=q, subsampling=0, optimize=True)
            if os.path.getsize(p) <= 200_000 or q <= 80: break
            q -= 2

# ---------------------------------------------------------------- contrôles
def edge_points(face, side, n):
    """directions exactes le long d'une arête de la face (side : T, B, L, R), dans l'ordre des pixels"""
    c = (np.arange(n, dtype=np.float32) + 0.5) / n * 2 - 1; e = np.ones(n, np.float32)
    u, v = {"T": (c, -e), "B": (c, e), "L": (-e, c), "R": (e, c)}[side]; o = e
    d = {"Ft": (u, -v, -o), "Bk": (-u, -v, o), "Rt": (o, -v, u), "Lf": (-o, -v, -u), "Up": (u, o, -v), "Dn": (u, -o, v)}[face]
    return np.stack(d, -1)

def edge_pixels(img, side):
    return {"T": img[0], "B": img[-1], "L": img[:, 0], "R": img[:, -1]}[side].astype(np.float32)

def checks():
    from PIL import Image
    rep = {}; ok = True; n = FACE_PX
    pairs = []
    keys = [(f, s) for f in FACES for s in "TBLR"]
    for i, (f1, s1) in enumerate(keys):
        for (f2, s2) in keys[i + 1:]:
            if f1 == f2: continue
            a, b = edge_points(f1, s1, n), edge_points(f2, s2, n)
            if np.abs(a - b).max() < 1e-4: pairs.append((f1, s1, f2, s2, False))
            elif np.abs(a - b[::-1]).max() < 1e-4: pairs.append((f1, s1, f2, s2, True))
    assert len(pairs) == 12, len(pairs)
    total = 0
    for amb in AMBIANCES:
        im = {f: np.asarray(Image.open(os.path.join(OUT, f"{amb}_{f}.jpg")).convert("RGB")) for f in FACES}
        em, ex, worst = 0.0, 0.0, None
        for f1, s1, f2, s2, rev in pairs:
            a, b = edge_pixels(im[f1], s1), edge_pixels(im[f2], s2)
            if rev: b = b[::-1]
            dd = np.abs(a - b); em = max(em, float(dd.mean()))
            if dd.max() > ex: ex = float(dd.max()); worst = f"{f1}{s1}-{f2}{s2}"
        rot = {f: float(np.abs(im[f].astype(np.float32) - np.rot90(im[f]).astype(np.float32)).mean()) for f in ("Up", "Dn")}
        dn = float(im["Dn"].mean()); mins = {f: float(im[f].mean()) for f in FACES}
        sizes = {f: os.path.getsize(os.path.join(OUT, f"{amb}_{f}.jpg")) for f in FACES}; total += sum(sizes.values())
        # `ex` : un pixel de silhouette (crête sur ciel) diffère d'une face à l'autre d'un demi-pixel de décalage ; la couture se juge sur la moyenne
        good = em < 3 and ex < 45 and max(rot.values()) < 2 and dn > (6 if amb == "night" else 25) and max(sizes.values()) <= 200_000
        ok &= good
        rep[amb] = {"a_arete_moy_max": round(em, 2), "a_arete_max": round(ex, 1), "a_pire_arete": worst, "b_rot90_Up": round(rot["Up"], 3), "b_rot90_Dn": round(rot["Dn"], 3),
                    "c_moy_Dn": round(dn, 1), "c_moy_min_face": round(min(mins.values()), 1), "d_max_ko": round(max(sizes.values()) / 1000, 1), "d_total_ko": round(sum(sizes.values()) / 1000, 1), "ok": bool(good)}
        print(amb, rep[amb], flush=True)
    ok &= total <= 6_000_000
    print("TOTAL %.2f Mo ; 12 arêtes appariées ; %s" % (total / 1e6, "TOUS LES CONTRÔLES PASSENT" if ok else "ÉCHEC"))
    json.dump(rep, open(os.path.join(TMP, "controles.json"), "w"), indent=1)
    return ok

def contact_sheet():
    from PIL import Image, ImageDraw
    s = 256; sheet = Image.new("RGB", (4 * s + 110, len(AMBIANCES) * (s + 4)), (24, 24, 28)); dr = ImageDraw.Draw(sheet)
    for i, amb in enumerate(AMBIANCES):
        dr.text((6, i * (s + 4) + s // 2), amb, fill=(235, 235, 235))
        for j, f in enumerate(["Lf", "Ft", "Rt", "Bk"]):
            sheet.paste(Image.open(os.path.join(OUT, f"{amb}_{f}.jpg")).resize((s, s), Image.LANCZOS), (110 + j * s, i * (s + 4)))
    q = 86
    while True:
        p = os.path.join(OUT, "apercu_ciels.jpg"); sheet.save(p, quality=q, optimize=True)
        if os.path.getsize(p) <= 150_000: break
        q -= 4
    print("planche", os.path.getsize(p))

if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True); os.makedirs(TMP, exist_ok=True)
    what = sys.argv[1:] or ["render", "post"]
    if "render" in what: render_all()
    if "post" in what or "check" in what:
        if "post" in what:
            for amb in (AMBIANCES if len(what) < 2 or what[-1] not in AMBIANCES else [what[-1]]):
                pano = compose(amb)
                if os.environ.get("SKY_PANO"):
                    from PIL import Image
                    Image.fromarray(pano[880:1160, ::2].astype(np.uint8)).save(os.path.join(TMP, f"pano_{amb}.jpg"), quality=88)
                make_faces(amb, pano); print("faces", amb, flush=True)
            contact_sheet()
        sys.exit(0 if checks() else 1)
