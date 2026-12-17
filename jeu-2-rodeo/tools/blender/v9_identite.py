# Wild Rush (Jeu 2) : elements graphiques de l'IDENTITE DES MENUS (affiche de rodeo / billet de fete foraine).
# Usage : python3 tools/blender/v9_identite.py   ->  art/out/identite/id_*.png + id_planche.png (planche de controle)
# Chaque PNG est rendu a 2x sa taille affichee (Roblox : SliceScale 0,5 / TileSize moitie). Les images 9-slice ont un
# centre transparent (le remplissage vient du Frame : couleur recoloree par le code) ; les tuiles sont sans couture.
import os, sys, math
import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from v9_kit import *  # noqa

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art", "out", "identite")
os.makedirs(OUT, exist_ok=True)
FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"


def save(img, name):
    img.save(os.path.join(OUT, name + ".png"))
    print(name, img.size)
    return img


def rivet_layer(size, cx, cy, r, base=LAITON, ss=SS):
    """Rivet de laiton (dome) centre en (cx, cy) dans un canevas `size` (coordonnees sur-echantillonnees)."""
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).ellipse((cx - r, cy - r, cx + r, cy + r), fill=255)
    lay = shadow(m, (int(r * 0.15), int(r * 0.3)), r * 0.35, 0.6)
    dome = emboss(m, base, depth=r * 0.55, spec=0.9, spec_pow=14, ambient=0.7, gain=1.2)
    lay.alpha_composite(dome)
    ring = Image.new("L", size, 0)
    ImageDraw.Draw(ring).ellipse((cx - r, cy - r, cx + r, cy + r), outline=255, width=max(1, int(r * 0.12)))
    lay.alpha_composite(tinted(ring, LAITON_SOMBRE, 0.8))
    return lay


# ---------------------------------------------------------------- tuiles
def planches_fond():
    n, h = 256, 256  # affichee 128 : deux planches verticales
    w = n
    base = np.zeros((h, w, 3), np.float32)
    seeds = (11, 23)
    tones = ((100, 66, 40), (114, 76, 46))
    for i in range(2):
        x0, x1 = i * 128, (i + 1) * 128
        g = grain_wood(h, 128, seeds[i], True, tones[i], 0.2)
        base[:, x0:x1] = g
    # joints entre planches (x=0/256 et x=128) : rainure sombre + liseré clair
    for x in (0, 128):
        for dx, k in ((-3, 0.62), (-2, 0.45), (-1, 0.5), (0, 0.5), (1, 0.55), (2, 0.8), (3, 1.12), (4, 1.06)):
            base[:, (x + dx) % w] *= k
    # noeuds
    img = to_img(np.dstack([base, np.full((h, w), 255)]))
    d = ImageDraw.Draw(img, "RGBA")
    for (cx, cy, r) in ((60, 70, 6),):
        for k in range(4, 0, -1):
            d.ellipse((cx - r * k * 0.5, cy - r * k * 0.9, cx + r * k * 0.5, cy + r * k * 0.9), outline=(50, 30, 16, 26), width=2)
        d.ellipse((cx - r * 0.5, cy - r * 0.8, cx + r * 0.5, cy + r * 0.8), fill=(56, 34, 18, 90))
    img = img.filter(ImageFilter.GaussianBlur(0.6))
    return save(img, "id_planches_fond")


def motif_bandana():
    # petites etoiles de shérif espacees en quinconce, creme, tres discretes (motif repete)
    s = 128
    ss = 4
    c = Image.new("L", (s * ss, s * ss), 0)
    d = ImageDraw.Draw(c)

    def star(cx, cy, R, r):
        pts = []
        for i in range(10):
            a = -math.pi / 2 + i * math.pi / 5
            rr = R if i % 2 == 0 else r
            pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
        d.polygon(pts, fill=255)

    for (cx, cy) in ((32, 32), (96, 96)):
        star(cx * ss, cy * ss, 11 * ss, 5 * ss)
    for (cx, cy) in ((96, 32), (32, 96)):
        d.ellipse(((cx - 3) * ss, (cy - 3) * ss, (cx + 3) * ss, (cy + 3) * ss), fill=255)
    m = c.resize((s, s), Image.LANCZOS)
    img = tinted(m, CREME, 0.13)
    return save(img, "id_motif_bandana")


def corde(horizontal=True):
    # corde torsadee de chanvre : periode 32 px de long, 16 px d'epaisseur ; tuile sans couture
    L, T = 64, 16
    ss = 4
    cv = Image.new("RGBA", (L * ss, T * ss), (0, 0, 0, 0))
    mask = Image.new("L", cv.size, 0)
    d = ImageDraw.Draw(mask)
    d.rounded_rectangle((0, 1 * ss, L * ss, (T - 1) * ss), T * ss // 2 - ss, fill=255)
    # brins en diagonale
    strands = Image.new("L", cv.size, 0)
    sd = ImageDraw.Draw(strands)
    period = 16 * ss
    for k in range(-2, L * ss // period + 3):
        x = k * period
        sd.polygon([(x, 0), (x + 7 * ss, 0), (x + 7 * ss + 9 * ss, T * ss), (x + 9 * ss, T * ss)], fill=255)
    chanvre = emboss(strands, (190, 150, 92), depth=2.2 * ss / 2, spec=0.2)
    fond = Image.new("RGBA", cv.size, (92, 64, 36, 255))
    fond.alpha_composite(chanvre)
    # volume du cylindre
    cyl = vgrad(cv.width, cv.height, (1.2, 1.2, 1.2), (0.55, 0.55, 0.55))
    t = np.linspace(0, 1, cv.height)[:, None, None]
    prof = 0.55 + 0.75 * np.sin(np.clip(t, 0, 1) * math.pi)
    rgb = arr(fond)[:, :, :3] * prof
    out = np.dstack([rgb, arr(mask)])
    img = down(to_img(out), ss)
    img = img.resize((L, T), Image.LANCZOS)
    if not horizontal:
        img = img.rotate(90, expand=True)
    return save(img, "id_corde_h" if horizontal else "id_corde_v")


def couture(horizontal=True):
    # fil de couture (points) : tuile 32 x 8
    L, T = 32, 8
    ss = 8
    m = Image.new("L", (L * ss, T * ss), 0)
    d = ImageDraw.Draw(m)
    d.rounded_rectangle((3 * ss, 3 * ss, 21 * ss, 5 * ss), ss, fill=255)
    m = m.resize((L, T), Image.LANCZOS)
    img = Image.new("RGBA", (L, T), (0, 0, 0, 0))
    img.alpha_composite(tinted(m.filter(ImageFilter.GaussianBlur(0.6)), (0, 0, 0), 0.35), (0, 1))
    img.alpha_composite(tinted(m, (232, 196, 120), 0.95))
    if not horizontal:
        img = img.rotate(90, expand=True)
    return save(img, "id_couture_h" if horizontal else "id_couture_v")


# ---------------------------------------------------------------- cadre de planche (panneau)
def cadre_planche():
    W = 192  # 96 affiches
    S = SS
    size = (W * S, W * S)
    pad = 0
    # coque exterieure : cuir sombre, coins en equerre de laiton ; bande de bois ; liseré de laiton ; creux transparent
    outer = rrect_mask(size, (0, 0, W * S - 1, W * S - 1), 10 * S)
    inner_box = (20 * S, 20 * S, (W - 20) * S - 1, (W - 20) * S - 1)
    hole = rrect_mask(size, inner_box, 5 * S)
    band = ImageChops_sub(outer, hole)
    # bois de la bande : veines horizontales (le bord est etire dans les deux sens, ca donne des veines)
    g = grain_wood(W * S // 2, W * S // 2, 7, False, BOIS, 0.22)
    g = np.array(Image.fromarray(np.clip(g, 0, 255).astype(np.uint8)).resize(size, Image.BICUBIC)).astype(np.float32)
    # degrade : plus clair vers le centre (biseau interieur), plus sombre a l'exterieur
    dist_out = distance_inside(outer)
    t = np.clip(dist_out / (20 * S), 0, 1)
    shade = 0.72 + 0.4 * t
    wood = to_img(np.dstack([g * shade[:, :, None], arr(band)]))
    img = canvas(W, W)
    # ombre portee interieure (le creux est en retrait)
    img.alpha_composite(wood)
    # contour cuir 3px
    edge = ImageChops_sub(outer, rrect_mask(size, (3 * S, 3 * S, W * S - 1 - 3 * S, W * S - 1 - 3 * S), 8 * S))
    img.alpha_composite(tinted(edge, CUIR, 0.98))
    # liseré laiton 2px, au ras du creux
    lis_out = rrect_mask(size, (15 * S, 15 * S, (W - 15) * S - 1, (W - 15) * S - 1), 6 * S)
    lis = ImageChops_sub(lis_out, hole)
    lisemb = emboss(lis, LAITON, depth=1.4 * S, spec=0.5)
    img.alpha_composite(lisemb)
    # ombre interne dans le creux (alpha) : degrade du bord vers l'interieur
    din = distance_inside(hole)
    sh = np.clip(1 - din / (9 * S), 0, 1) ** 1.6 * 0.55
    img.alpha_composite(to_img(np.dstack([np.ones(sh.shape + (3,), np.float32) * np.array(CUIR, np.float32), sh * arr(hole) / 255 * 255])))
    # coins : equerres de laiton (L epais) + rivets
    corner = Image.new("L", size, 0)
    cd = ImageDraw.Draw(corner)
    A, Tn = 40, 11
    for (sx, sy) in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        ox = 3 if sx > 0 else W - 3
        oy = 3 if sy > 0 else W - 3
        # bras horizontal et vertical + plaque d'angle
        def rect(ax, ay, bx, by):
            xs = sorted((ox + sx * ax, ox + sx * bx))
            ys = sorted((oy + sy * ay, oy + sy * by))
            cd.rounded_rectangle((xs[0] * S, ys[0] * S, xs[1] * S, ys[1] * S), 3 * S, fill=255)
        rect(0, 0, A, Tn)
        rect(0, 0, Tn, A)
        rect(0, 0, 21, 21)
    corner = ImageChops_mul(corner, outer)
    br = emboss(corner, LAITON, depth=2.4 * S, spec=0.8, spec_pow=12, ambient=0.66, gain=1.1)
    img.alpha_composite(shadow(corner, (S, 2 * S), 2.5 * S, 0.5))
    img.alpha_composite(br)
    cr = Image.new("L", size, 0)
    ImageDraw.Draw(cr).rectangle((0, 0, 0, 0))
    for (sx, sy) in ((1, 1), (-1, 1), (1, -1), (-1, -1)):
        cx = (3 + 10.5) if sx > 0 else W - 3 - 10.5
        cy = (3 + 10.5) if sy > 0 else W - 3 - 10.5
        img.alpha_composite(rivet_layer(size, int(cx * S), int(cy * S), 5.2 * S))
        for k in (30,):
            ax = (3 + k) if sx > 0 else W - 3 - k
            ay = (3 + 5.5) if sy > 0 else W - 3 - 5.5
            img.alpha_composite(rivet_layer(size, int(ax * S), int(ay * S), 2.2 * S))
            bx = (3 + 5.5) if sx > 0 else W - 3 - 5.5
            by = (3 + k) if sy > 0 else W - 3 - k
            img.alpha_composite(rivet_layer(size, int(bx * S), int(by * S), 2.2 * S))
    return save(down(img), "id_cadre_planche")


def ImageChops_sub(a, b):
    from PIL import ImageChops
    return ImageChops.subtract(a, b)


def ImageChops_mul(a, b):
    from PIL import ImageChops
    return ImageChops.multiply(a, b)


def distance_inside(mask):
    """Distance (px) au bord exterieur de la forme, calculee par erosions successives approchees (flou)."""
    m = arr(mask) / 255.0
    # approximation : flou gaussien large, seuillage lineaire -> distance douce
    out = np.zeros_like(m)
    cur = mask
    for k in range(1, 48):
        cur = cur.filter(ImageFilter.MinFilter(3))
        out += arr(cur) / 255.0
    return out * 1.0


# ---------------------------------------------------------------- carte billet (papier)
def papier_carte():
    W = 96  # affichee 48
    S = SS
    size = (W * S, W * S)
    bite = 9 * S
    outer = ticket_mask(size, (1 * S, 1 * S, (W - 1) * S - 1, (W - 1) * S - 1), bite, 0)
    inner = ticket_mask(size, (5 * S, 5 * S, (W - 5) * S - 1, (W - 5) * S - 1), bite - 3 * S, 0)
    img = canvas(W, W)
    # 1) encoches en cuir sombre (les « trous » du billet laissent voir le bois du panneau)
    frame_box = rrect_mask(size, (0, 0, W * S - 1, W * S - 1), 0)
    holes = ImageChops_sub(frame_box, outer)
    corners = Image.new("L", size, 0)
    cdraw = ImageDraw.Draw(corners)
    for (cx, cy) in ((0, 0), (W, 0), (0, W), (W, W)):
        cdraw.rectangle((cx * S - bite - S, cy * S - bite - S, cx * S + bite + S, cy * S + bite + S), fill=255)
    holes = ImageChops_mul(holes, corners)
    img.alpha_composite(tinted(holes, CUIR, 0.95))
    # 2) bord encre (double filet) : contour du billet
    ring = ImageChops_sub(outer, rrect_mask(size, (3 * S, 3 * S, (W - 3) * S - 1, (W - 3) * S - 1), 0))
    ring = ImageChops_mul(ring, outer)
    img.alpha_composite(tinted(ring, ENCRE, 0.95))
    # 3) filet interieur fin, creme sombre, suit l'encoche
    fine_out = ticket_mask(size, (6 * S, 6 * S, (W - 6) * S - 1, (W - 6) * S - 1), bite - 3 * S, 0)
    fine_in = ticket_mask(size, (7 * S, 7 * S, (W - 7) * S - 1, (W - 7) * S - 1), bite - 4 * S, 0)
    fine = ImageChops_sub(fine_out, fine_in)
    img.alpha_composite(tinted(fine, ENCRE, 0.35))
    # 4) grain de papier leger dans le centre (alpha faible, se recolore avec le Frame dessous)
    n = pnoise(W * S // 3, W * S // 3, 2.2, 2.2, 5)
    n = np.array(Image.fromarray(((n * 40) + 128).clip(0, 255).astype(np.uint8)).resize(size, Image.BICUBIC)).astype(np.float32) - 128
    g_a = np.abs(n) / 40 * 7
    g_rgb = np.where(n[:, :, None] > 0, 255, 60) * np.ones((1, 1, 3), np.float32)
    inner_only = ImageChops_mul(inner, Image.new("L", size, 255))
    grain = to_img(np.dstack([g_rgb, g_a * arr(inner_only) / 255]))
    img.alpha_composite(grain)
    # 5) lèvre du bas : ombre sous le billet (relief)
    lip = ImageChops_sub(outer, Image.new("L", size, 0))
    bottom = Image.new("L", size, 0)
    ImageDraw.Draw(bottom).rectangle((0, (W - 7) * S, W * S, W * S), fill=255)
    lipm = ImageChops_mul(ImageChops_mul(outer, bottom), inner.filter(ImageFilter.MaxFilter(1)))
    img.alpha_composite(tinted(ImageChops_mul(lipm, ImageChops_sub(Image.new("L", size, 255), ImageChops_mul(inner, ImageChops_sub(Image.new("L", size, 255), bottom)))), ENCRE, 0.0))
    return save(down(img), "id_papier_carte")


# ---------------------------------------------------------------- ruban de titre
def ruban_titre():
    W, H = 320, 96  # affichee 160 x 48 ; coupure 9-slice : gauche 60, droite 60, haut 36, bas 36 (centre etirable)
    S = SS
    size = (W * S, H * S)
    notch = 20
    body_y0, body_y1 = 12, H - 14
    # corps du ruban : rectangle, queues d'aronde (encoche en V) aux deux bouts
    m = Image.new("L", size, 0)
    d = ImageDraw.Draw(m)
    xl, xr = 4 * S, (W - 4) * S
    yt, yb = body_y0 * S, body_y1 * S
    ym = (yt + yb) // 2
    d.polygon([(xl, yt), (xr, yt), (xr - notch * S, ym), (xr, yb), (xl, yb), (xl + notch * S, ym)], fill=255)
    # bandes de pli (replis plus sombres derriere les bouts)
    fold = Image.new("L", size, 0)
    fd = ImageDraw.Draw(fold)
    # repli gauche et droit : petits triangles sous le corps (effet ruban plie)
    fd.polygon([(xl + 14 * S, yb), (xl + 14 * S, yb + 8 * S), (xl + 30 * S, yb)], fill=255)
    fd.polygon([(xr - 14 * S, yb), (xr - 14 * S, yb + 8 * S), (xr - 30 * S, yb)], fill=255)
    img = canvas(W, H)
    img.alpha_composite(shadow(m, (0, 3 * S), 3 * S, 0.5))
    img.alpha_composite(emboss(fold, ROUGE_SOMBRE, depth=2 * S))
    # tissu : degrade vertical rouge + fines rayures horizontales
    grad = vgrad(W * S, H * S, (206, 70, 52), (152, 38, 30))
    rid = np.sin(np.arange(H * S)[:, None] / (2.4 * S) * math.pi)[:, :, None] * 5
    base = grad + rid
    rib = emboss(m, base, depth=3.2 * S, spec=0.25, ambient=0.78, gain=0.55)
    img.alpha_composite(rib)
    # liserés creme (bord haut et bas du ruban, suivent la forme)
    for (o, a) in ((4, 0.9),):
        mi = Image.new("L", size, 0)
        di = ImageDraw.Draw(mi)
        o_ = o * S
        di.polygon([(xl + o_, yt + o_), (xr - o_, yt + o_), (xr - notch * S - o_ + int(o_ * 0.5), ym), (xr - o_, yb - o_), (xl + o_, yb - o_), (xl + notch * S + o_ - int(o_ * 0.5), ym)], outline=255, fill=0, width=int(1.4 * S))
        img.alpha_composite(tinted(ImageChops_mul(mi, m), (255, 228, 160), a))
    # contour cuir
    ring = Image.new("L", size, 0)
    ImageDraw.Draw(ring).polygon([(xl, yt), (xr, yt), (xr - notch * S, ym), (xr, yb), (xl, yb), (xl + notch * S, ym)], outline=255, width=int(1.8 * S))
    img.alpha_composite(tinted(ring, CUIR, 0.95))
    # rivets aux deux bouts
    img.alpha_composite(rivet_layer(size, int((xl + 22) * 1 if False else 24 * S), (yt + yb) // 2, 4.2 * S))
    img.alpha_composite(rivet_layer(size, int((W - 24) * S), (yt + yb) // 2, 4.2 * S))
    return save(down(img), "id_ruban_titre")


# ---------------------------------------------------------------- bouton planche
def bouton_planche():
    W, H = 128, 96  # affichee 64 x 48 ; coupure 9-slice : 30 px tout autour (centre 68 x 36 etirable)
    S = SS
    size = (W * S, H * S)
    outer = rrect_mask(size, (1 * S, 1 * S, (W - 1) * S - 1, (H - 1) * S - 1), 14 * S)
    img = canvas(W, H)
    # le Frame dessous fournit la couleur (Face) : ici seulement relief, grain, filet, rivets (alpha)
    # bord clair en haut (lumiere), levre sombre en bas
    face = rrect_mask(size, (3 * S, 3 * S, (W - 3) * S - 1, (H - 14) * S), 11 * S)
    lip = ImageChops_sub(outer, face)
    img.alpha_composite(tinted(lip, (0, 0, 0), 0.38))
    # contour sombre
    ring = ImageChops_sub(outer, rrect_mask(size, (3 * S, 3 * S, (W - 3) * S - 1, (H - 3) * S - 1), 12 * S))
    img.alpha_composite(tinted(ring, CUIR, 0.95))
    # reflet haut de la face
    hl = Image.new("L", size, 0)
    ImageDraw.Draw(hl).rounded_rectangle((7 * S, 6 * S, (W - 7) * S, 14 * S), 5 * S, fill=255)
    hl = ImageChops_mul(hl.filter(ImageFilter.GaussianBlur(2 * S)), face)
    img.alpha_composite(tinted(hl, (255, 255, 255), 0.28))
    # veines de bois tres discretes sur la face (alpha)
    v = pnoise(H * S // 2, W * S // 2, 34, 1.2, 3)
    v = np.array(Image.fromarray(((v * 40) + 128).clip(0, 255).astype(np.uint8)).resize(size, Image.BICUBIC)).astype(np.float32) - 128
    va = np.clip(np.abs(v) / 40, 0, 1) * 24 * arr(face) / 255
    vc = np.where(v[:, :, None] > 0, 255, 0) * np.ones((1, 1, 3), np.float32)
    img.alpha_composite(to_img(np.dstack([vc, va])))
    # liseré interieur de la face
    inner = rrect_mask(size, (6 * S, 6 * S, (W - 6) * S - 1, (H - 17) * S), 8 * S)
    ring2 = ImageChops_sub(face, inner)
    img.alpha_composite(tinted(ring2, (0, 0, 0), 0.0))
    return save(down(img), "id_bouton_planche")


# ---------------------------------------------------------------- tampon d'etat
def tampon_etat():
    W, H = 96, 64  # affichee 48 x 32 ; coupure 9-slice 22 px
    S = SS
    size = (W * S, H * S)
    outer = rrect_mask(size, (1 * S, 1 * S, (W - 1) * S - 1, (H - 1) * S - 1), 9 * S)
    img = canvas(W, H)
    ring = ImageChops_sub(outer, rrect_mask(size, (4 * S, 4 * S, (W - 4) * S - 1, (H - 4) * S - 1), 6 * S))
    img.alpha_composite(tinted(ring, CUIR, 0.9))
    # double filet creme interieur (encre du tampon laisse le fond respirer)
    f_out = rrect_mask(size, (7 * S, 7 * S, (W - 7) * S - 1, (H - 7) * S - 1), 4 * S)
    f_in = rrect_mask(size, (8 * S + S // 2, 8 * S + S // 2, (W - 8) * S - S // 2 - 1, (H - 8) * S - S // 2 - 1), 3 * S)
    img.alpha_composite(tinted(ImageChops_sub(f_out, f_in), CREME, 0.75))
    # usure d'encre : petites lacunes irregulieres (trouees dans l'alpha)
    rng = np.random.default_rng(4)
    wear = pnoise(H * S, W * S, 1.6 * S, 1.6 * S, 9)
    lac = (wear > 1.35).astype(np.float32)
    a = arr(img)
    a[:, :, 3] *= (1 - 0.8 * lac)
    img = to_img(a)
    return save(down(img), "id_tampon_etat")


# ---------------------------------------------------------------- etoile de shérif + medaillon fer a cheval
def etoile_sherif(size=128, name="id_etoile_sherif"):
    S = SS * 2
    N = size * S
    sz = (N, N)
    c = N / 2
    m = Image.new("L", sz, 0)
    d = ImageDraw.Draw(m)
    R, r = 0.40 * N, 0.17 * N
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = R if i % 2 == 0 else r
        pts.append((c + rr * math.cos(a), c + rr * math.sin(a)))
    d.polygon(pts, fill=255)
    for i in range(0, 10, 2):
        a = -math.pi / 2 + i * math.pi / 5
        px, py = c + R * math.cos(a), c + R * math.sin(a)
        d.ellipse((px - 0.065 * N, py - 0.065 * N, px + 0.065 * N, py + 0.065 * N), fill=255)
    img = Image.new("RGBA", sz, (0, 0, 0, 0))
    img.alpha_composite(shadow(m, (0, int(0.02 * N)), 0.015 * N, 0.5))
    # contour cuir
    big = m.filter(ImageFilter.MaxFilter(5))
    img.alpha_composite(tinted(big, CUIR, 0.95))
    img.alpha_composite(emboss(m, LAITON, depth=0.022 * N, spec=0.8, ambient=0.7, gain=1.15))
    # cabochon central
    cm = Image.new("L", sz, 0)
    ImageDraw.Draw(cm).ellipse((c - 0.09 * N, c - 0.09 * N, c + 0.09 * N, c + 0.09 * N), fill=255)
    img.alpha_composite(emboss(cm, LAITON_CLAIR, depth=0.04 * N, spec=1.0, spec_pow=10))
    return save(img.resize((size, size), Image.LANCZOS), name)


def medaillon_fer():
    N = 256
    S = SS
    sz = (N * S, N * S)
    c = N * S / 2
    img = canvas(N, N)
    # disque de cuir (fond de l'icone)
    disc = Image.new("L", sz, 0)
    ImageDraw.Draw(disc).ellipse((c - 100 * S, c - 100 * S, c + 100 * S, c + 100 * S), fill=255)
    img.alpha_composite(shadow(disc, (0, 5 * S), 6 * S, 0.55))
    leather = emboss(disc, CUIR_CLAIR, depth=7 * S, ambient=0.9, gain=0.4, spec=0.0)
    img.alpha_composite(leather)
    # fer a cheval : anneau ouvert en haut, epais, avec trous de clous
    shoe = Image.new("L", sz, 0)
    sd = ImageDraw.Draw(shoe)
    R0, R1 = 124 * S, 84 * S
    sd.ellipse((c - R0, c - R0 + 6 * S, c + R0, c + R0 + 6 * S), fill=255)
    sd.ellipse((c - R1, c - R1 + 6 * S, c + R1, c + R1 + 6 * S), fill=0)
    gap = Image.new("L", sz, 0)
    gd = ImageDraw.Draw(gap)
    gd.polygon([(c, c - 8 * S), (c - 70 * S, c - 140 * S), (c + 70 * S, c - 140 * S)], fill=255)
    sh = ImageChops_sub(shoe, gap)
    # bouts arrondis du fer
    for sgn in (-1, 1):
        ang = math.radians(32)
        rm = (R0 + R1) / 2
        ex = c + sgn * rm * math.sin(ang)
        ey = c + 6 * S - rm * math.cos(ang)
        ImageDraw.Draw(sh).ellipse((ex - 20 * S, ey - 20 * S, ex + 20 * S, ey + 20 * S), fill=255)
    # decoupe interieure maintenue
    inner_hole = Image.new("L", sz, 0)
    ImageDraw.Draw(inner_hole).ellipse((c - R1, c - R1 + 6 * S, c + R1, c + R1 + 6 * S), fill=255)
    sh = ImageChops_sub(sh, inner_hole)
    img.alpha_composite(shadow(sh, (S, 3 * S), 4 * S, 0.6))
    img.alpha_composite(tinted(sh.filter(ImageFilter.MaxFilter(5)), CUIR, 0.95))
    img.alpha_composite(emboss(sh, LAITON, depth=6 * S, spec=0.9, spec_pow=12, ambient=0.68, gain=1.15))
    # trous de clous le long du fer
    rm = (R0 + R1) / 2
    for k in range(7):
        a = math.radians(-120 + k * 40)
        # angle depuis le bas (0 = bas) : on place de -110 a +110 deg
        a = math.radians(-105 + k * 35)
        px = c + rm * math.sin(a)
        py = c + 6 * S + rm * math.cos(a)
        hm = Image.new("L", sz, 0)
        ImageDraw.Draw(hm).ellipse((px - 5 * S, py - 5 * S, px + 5 * S, py + 5 * S), fill=255)
        img.alpha_composite(tinted(hm, CUIR, 0.95))
        hl2 = Image.new("L", sz, 0)
        ImageDraw.Draw(hl2).ellipse((px - 2.5 * S, py - 2.5 * S, px + 2.5 * S, py + 2.5 * S), fill=255)
        img.alpha_composite(tinted(hl2, (0, 0, 0), 0.5))
    # liseré clair du disque de cuir (fine couture)
    seam = Image.new("L", sz, 0)
    ImageDraw.Draw(seam).ellipse((c - 78 * S, c - 78 * S + 6 * S, c + 78 * S, c + 78 * S + 6 * S), outline=255, width=int(1.6 * S))
    img.alpha_composite(tinted(seam, (232, 196, 120), 0.45))
    return save(down(img), "id_medaillon_fer")


# ---------------------------------------------------------------- rivet seul
def rivet_seul():
    N = 64
    S = SS * 2
    sz = (N * S, N * S)
    img = Image.new("RGBA", sz, (0, 0, 0, 0))
    img.alpha_composite(rivet_layer(sz, N * S // 2, N * S // 2, 22 * S))
    return save(img.resize((N, N), Image.LANCZOS), "id_rivet")


# ---------------------------------------------------------------- ombre de creux (puits en cuir)
def ombre_creux():
    W = 96
    S = SS
    sz = (W * S, W * S)
    outer = rrect_mask(sz, (0, 0, W * S - 1, W * S - 1), 12 * S)
    img = canvas(W, W)
    din = distance_inside(outer)
    sh = np.clip(1 - din / (10 * S), 0, 1) ** 1.5 * 0.55
    img.alpha_composite(to_img(np.dstack([np.ones(sh.shape + (3,), np.float32) * np.array((14, 8, 4), np.float32), sh * 255])))
    ring = ImageChops_sub(outer, rrect_mask(sz, (2 * S, 2 * S, W * S - 1 - 2 * S, W * S - 1 - 2 * S), 10 * S))
    img.alpha_composite(tinted(ring, CUIR, 0.95))
    return save(down(img), "id_ombre_creux")


# ---------------------------------------------------------------- planche de controle
def planche():
    names = ["id_planches_fond", "id_motif_bandana", "id_corde_h", "id_corde_v", "id_couture_h", "id_couture_v",
             "id_cadre_planche", "id_papier_carte", "id_ruban_titre", "id_bouton_planche", "id_tampon_etat",
             "id_etoile_sherif", "id_medaillon_fer", "id_rivet", "id_ombre_creux"]
    W, H = 1500, 1000
    sheet = Image.new("RGBA", (W, H), (70, 48, 32, 255))
    bg = Image.open(os.path.join(OUT, "id_planches_fond.png"))
    for y in range(0, H, bg.height):
        for x in range(0, W, bg.width):
            sheet.alpha_composite(bg, (x, y))
    d = ImageDraw.Draw(sheet)
    f = ImageFont.truetype(FONT, 14)
    x, y, rowh = 14, 14, 0
    for n in names:
        im = Image.open(os.path.join(OUT, n + ".png")).convert("RGBA")
        if im.width > 300:
            im = im.resize((300, int(im.height * 300 / im.width)))
        if x + im.width > W - 14:
            x, y, rowh = 14, y + rowh + 30, 0
        sheet.alpha_composite(im, (x, y))
        d.text((x, y + im.height + 2), n, font=f, fill=(255, 240, 200, 255))
        x += im.width + 24
        rowh = max(rowh, im.height + 16)
    sheet.convert("RGB").save(os.path.join(OUT, "id_planche_controle.png"))


if __name__ == "__main__":
    planches_fond()
    motif_bandana()
    corde(True)
    corde(False)
    couture(True)
    couture(False)
    cadre_planche()
    papier_carte()
    ruban_titre()
    bouton_planche()
    tampon_etat()
    etoile_sherif()
    medaillon_fer()
    rivet_seul()
    ombre_creux()
    planche()
