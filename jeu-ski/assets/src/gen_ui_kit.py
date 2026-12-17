# Kit d'interface « Hiver » (glace + neige) : panneaux et boutons 9-slice, états, icônes, barres, coeurs. PIL, rendu x4 puis réduction.
# Usage : python3 gen_ui_kit.py ../ui   (écrit des PNG RGBA + ui/slices.json)
import sys, os, math, json, random
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True); K = 4
FB = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
NAVY = (14, 38, 84); WHITE = (250, 253, 255)
SL = {}

def lerp(a, b, t): return tuple(int(a[i] * (1 - t) + b[i] * t) for i in range(3))
def grad(w, h, top, bot):
    a = np.linspace(0, 1, h)[:, None, None]; t = np.array(top)[None, None, :] * (1 - a) + np.array(bot)[None, None, :] * a
    return Image.fromarray(np.repeat(t, w, 1).astype(np.uint8), "RGB")
def noise(w, h, seed, cells, amp):
    r = np.random.default_rng(seed); g = r.random((cells, cells)); im = Image.fromarray((g * 255).astype(np.uint8)).resize((w, h), Image.BICUBIC)
    return np.asarray(im).astype(float) / 255 * amp
def rmask(w, h, r, box=None):
    m = Image.new("L", (w, h), 0); ImageDraw.Draw(m).rounded_rectangle(box or (0, 0, w - 1, h - 1), r, fill=255); return m

def frost_layer(w, h, seed, strength):
    """givre : grain fin + plaques + rayures blanches"""
    base = noise(w, h, seed, 5, 1.0) * 0.5 + noise(w, h, seed + 1, 40, 1.0) * 0.5
    img = (np.clip((base - 0.45) * 2.2, 0, 1) * 255 * strength).astype(np.uint8)
    L = Image.fromarray(img); d = ImageDraw.Draw(L); r = random.Random(seed)
    for _ in range(int(w * h / 18000 * K * 0.5)):
        x, y = r.randrange(w), r.randrange(h); a = r.random() * 6.28; l = r.randrange(20, 90) * K / 4
        d.line((x, y, x + math.cos(a) * l, y + math.sin(a) * l), fill=int(150 * strength), width=max(1, K // 2))
    return L

def snowcap(im, x0, x1, y, depth, seed, drip=True):
    """neige posée sur le bord haut : boules qui se chevauchent, creux bleutés dessous, reflet"""
    r = random.Random(seed); w, h = im.size; layer = Image.new("RGBA", (w, h), (0, 0, 0, 0)); d = ImageDraw.Draw(layer)
    x = x0 - depth * 0.2; blobs = []
    while x < x1 + depth * 0.2:
        rad = depth * (0.55 + 0.55 * r.random()); blobs.append((x, rad)); x += rad * (0.7 + 0.5 * r.random())
    d.rectangle((x0, y - depth * 0.3, x1, y + depth * 0.25), fill=WHITE + (255,))
    for (cx, rad) in blobs:
        cy = y + rad * 0.1 + r.random() * depth * 0.2
        d.ellipse((cx - rad, y - rad * 0.9, cx + rad, cy + rad * 0.9), fill=WHITE + (255,))
    # gouttes / stalactites de neige sur le bord bas
    if drip:
        for (cx, rad) in blobs[::2]:
            if r.random() < 0.55: d.ellipse((cx - rad * 0.35, y + rad * 0.5, cx + rad * 0.35, y + rad * (1.2 + 0.7 * r.random())), fill=WHITE + (255,))
    # ombre bleutée sous la neige
    a = layer.split()[3]; sh = Image.new("RGBA", (w, h), (90, 150, 215, 0)); sh.putalpha(a.point(lambda v: int(v * 0.8))); sh = sh.filter(ImageFilter.GaussianBlur(K * 2))
    im.alpha_composite(ImageChops.offset(sh, 0, K * 3)); im.alpha_composite(layer)
    # reflets : léger dégradé bleuté en bas des boules
    hl = Image.new("RGBA", (w, h), (0, 0, 0, 0)); hd = ImageDraw.Draw(hl)
    for (cx, rad) in blobs: hd.ellipse((cx - rad * 0.6, y - rad * 0.75, cx + rad * 0.1, y - rad * 0.2), fill=(255, 255, 255, 255))
    hl = hl.filter(ImageFilter.GaussianBlur(K)); bl = Image.new("RGBA", (w, h), (185, 215, 245, 0)); bl.putalpha(a.point(lambda v: int(v * 0.45)))
    bl = ImageChops.offset(bl, 0, K * 2); im.alpha_composite(bl)
    return im

def slab(w, h, r, top, bot, edge, thick, seed, cap=0, frost=0.5, glow=None, outline=NAVY):
    """dalle de glace : arête épaisse en bas (relief), dégradé, givre, liseré clair, neige optionnelle (déborde en haut)"""
    W, H = w * K, h * K; pad = int(cap * K * 1.1); H2 = H + pad
    im = Image.new("RGBA", (W, H2), (0, 0, 0, 0)); R = r * K; T = thick * K
    # arête (extrusion)
    ext = Image.new("RGBA", (W, H2), (0, 0, 0, 0)); ImageDraw.Draw(ext).rounded_rectangle((0, pad + T, W - 1, pad + H - 1), R, fill=outline + (255,))
    ImageDraw.Draw(ext).rounded_rectangle((K * 2, pad + T, W - 1 - K * 2, pad + H - 1 - K * 2), R, fill=edge + (255,)); im.alpha_composite(ext)
    bh = H - T; body = Image.new("RGBA", (W, H2), (0, 0, 0, 0))
    bd = Image.new("RGBA", (W, bh), (0, 0, 0, 0)); g = grad(W, bh, top, bot).convert("RGBA"); fr = frost_layer(W, bh, seed, frost)
    g.alpha_composite(Image.merge("RGBA", (Image.new("L", (W, bh), 235), Image.new("L", (W, bh), 248), Image.new("L", (W, bh), 255), fr)))
    m = rmask(W, bh, R); body.paste(g, (0, pad), m)
    od = ImageDraw.Draw(body); od.rounded_rectangle((0, pad, W - 1, pad + bh - 1), R, outline=outline + (255,), width=K * 2)
    od.rounded_rectangle((K * 3, pad + K * 3, W - 1 - K * 3, pad + bh - 1 - K * 3), max(1, R - K * 3), outline=(255, 255, 255, 90), width=K)   # liseré clair
    if glow: od.rounded_rectangle((K, pad + K, W - 1 - K, pad + bh - 1 - K), R, outline=glow + (200,), width=K * 2)
    im.alpha_composite(body)
    if cap: snowcap(im, R * 0.6, W - R * 0.6, pad + K * 2, cap * K, seed + 7)
    return im.resize((w, h + int(pad / K)), Image.LANCZOS), int(pad / K)

def save(name, im, slice_=None, extra=None):
    im.save(os.path.join(OUT, name + ".png"), optimize=True)
    if slice_ or extra: SL[name] = dict(size=list(im.size), slice=slice_, **(extra or {}))

# ---------------- palettes
P = {
 "ice": dict(top=(120, 196, 248), bot=(46, 122, 205), edge=(26, 80, 156)),
 "ice_hover": dict(top=(168, 224, 255), bot=(84, 162, 236), edge=(36, 98, 176)),
 "ice_press": dict(top=(36, 96, 176), bot=(24, 70, 140), edge=(16, 50, 110)),
 "gold": dict(top=(255, 226, 130), bot=(240, 160, 44), edge=(176, 104, 20)),
 "gold_hover": dict(top=(255, 240, 170), bot=(255, 184, 70), edge=(190, 118, 24)),
 "gold_press": dict(top=(214, 150, 40), bot=(184, 108, 20), edge=(130, 76, 14)),
 "red": dict(top=(255, 140, 130), bot=(214, 62, 72), edge=(140, 30, 46)),
 "red_hover": dict(top=(255, 170, 160), bot=(235, 84, 92), edge=(150, 34, 50)),
 "red_press": dict(top=(176, 52, 62), bot=(140, 36, 50), edge=(96, 22, 36)),
}
# ---------------- panneaux
im, pad = slab(256, 256, 34, (150, 214, 252), (62, 138, 214), (28, 84, 160), 12, 11, cap=24, frost=0.55)
save("panel_ice", im, dict(l=44, t=pad + 40, r=44, b=60), dict(padTop=pad))
im, pad = slab(256, 256, 34, (236, 246, 255), (186, 220, 246), (120, 170, 220), 12, 13, cap=24, frost=0.35)
save("panel_frost", im, dict(l=44, t=pad + 40, r=44, b=60), dict(padTop=pad))
im, pad = slab(256, 256, 30, (30, 66, 130), (18, 44, 100), (10, 28, 70), 10, 17, cap=0, frost=0.18)
save("panel_dark", im, dict(l=40, t=40, r=40, b=50))
im, pad = slab(256, 96, 24, (96, 170, 236), (44, 112, 196), (24, 76, 150), 8, 19, cap=14, frost=0.5)
save("toast", im, dict(l=34, t=pad + 24, r=34, b=34), dict(padTop=pad))
# ---------------- boutons : 3 états x 3 teintes
for tint in ("ice", "gold", "red"):
    for st, suf in (("", ""), ("_hover", "_hover"), ("_press", "_press")):
        p = P[tint + st]; thick = 4 if st == "_press" else 12
        im, pad = slab(256, 96, 26, p["top"], p["bot"], p["edge"], thick, 23 + len(st), cap=14 if st != "_press" else 12, frost=0.5 if st != "_hover" else 0.7, glow=(255, 255, 255) if st == "_hover" else None)
        save(f"button_{tint}{suf}", im, dict(l=40, t=pad + 20, r=40, b=34), dict(padTop=pad, pressedOffset=8 if st == "_press" else 0))
# ---------------- champs, onglets, barre de titre
im, pad = slab(256, 72, 26, (232, 246, 255), (204, 230, 250), (130, 180, 226), 6, 29, cap=0, frost=0.4); save("input", im, dict(l=30, t=24, r=30, b=24))
im, pad = slab(160, 64, 22, (96, 170, 236), (50, 120, 204), (28, 84, 158), 6, 31, cap=8, frost=0.45); save("tab_off", im, dict(l=28, t=pad + 18, r=28, b=24), dict(padTop=pad))
im, pad = slab(160, 64, 22, (255, 255, 255), (214, 236, 252), (130, 184, 232), 6, 33, cap=10, frost=0.25); save("tab_on", im, dict(l=28, t=pad + 18, r=28, b=24), dict(padTop=pad))
# bandeau de titre avec stalactites
def title_bar():
    w, h = 512, 120; W, H = w * K, h * K; im = Image.new("RGBA", (W, H + 30 * K), (0, 0, 0, 0)); d = ImageDraw.Draw(im)
    g = grad(W, 84 * K, (120, 200, 250), (40, 112, 200)).convert("RGBA"); fr = frost_layer(W, 84 * K, 41, 0.6)
    g.alpha_composite(Image.merge("RGBA", (Image.new("L", g.size, 235), Image.new("L", g.size, 248), Image.new("L", g.size, 255), fr)))
    m = rmask(W, 84 * K, 30 * K); im.paste(g, (0, 20 * K), m)
    d.rounded_rectangle((0, 20 * K, W - 1, 20 * K + 84 * K - 1), 30 * K, outline=NAVY + (255,), width=K * 2)
    r = random.Random(5); x = 40 * K
    while x < W - 40 * K:        # stalactites sous le bandeau
        l = r.randrange(14, 30) * K; wd = r.randrange(7, 13) * K
        d.polygon([(x - wd, 100 * K), (x + wd, 100 * K), (x, 100 * K + l)], fill=(196, 230, 255, 255), outline=NAVY + (255,)); x += r.randrange(30, 56) * K
    snowcap(im, 26 * K, W - 26 * K, 22 * K, 20 * K, 3, drip=True)
    return im.resize((w, h + 30), Image.LANCZOS)
save("title_bar", title_bar(), dict(l=70, t=40, r=70, b=60), dict(padTop=0))
# ---------------- barres
def pill(w, h, top, bot, outline, frost=0.0, seed=1, shine=True):
    W, H = w * K, h * K; g = grad(W, H, top, bot).convert("RGBA")
    if frost: fr = frost_layer(W, H, seed, frost); g.alpha_composite(Image.merge("RGBA", (Image.new("L", g.size, 240), Image.new("L", g.size, 250), Image.new("L", g.size, 255), fr)))
    im = Image.new("RGBA", (W, H), (0, 0, 0, 0)); im.paste(g, (0, 0), rmask(W, H, H // 2)); d = ImageDraw.Draw(im)
    d.rounded_rectangle((0, 0, W - 1, H - 1), H // 2, outline=outline + (255,), width=K * 2)
    if shine: d.rounded_rectangle((H // 3, K * 4, W - H // 3, K * 4 + H // 5), H // 10, fill=(255, 255, 255, 120))
    return im.resize((w, h), Image.LANCZOS)
save("bar_track", pill(256, 44, (20, 52, 108), (36, 86, 156), NAVY, 0.1, 3, False), dict(l=22, t=22, r=22, b=22))
save("bar_fill", pill(256, 44, (190, 246, 255), (60, 190, 240), (24, 110, 170), 0.5, 4), dict(l=22, t=22, r=22, b=22))
save("bar_fill_gold", pill(256, 44, (255, 238, 150), (246, 176, 50), (170, 104, 20), 0.4, 5), dict(l=22, t=22, r=22, b=22))
save("bar_fill_red", pill(256, 44, (255, 160, 150), (222, 70, 78), (140, 30, 46), 0.3, 6), dict(l=22, t=22, r=22, b=22))
# interrupteur et curseur
for on in (False, True):
    W, H = 160, 80; t = pill(W, H, (30, 70, 130), (50, 100, 170), NAVY, 0.1, 7, False) if not on else pill(W, H, (150, 240, 255), (50, 190, 240), (24, 110, 170), 0.4, 8)
    kn = Image.new("RGBA", (H * K, H * K), (0, 0, 0, 0)); dd = ImageDraw.Draw(kn); dd.ellipse((8 * K, 8 * K, 72 * K, 72 * K), fill=(250, 253, 255, 255), outline=NAVY + (255,), width=K * 2); dd.ellipse((20 * K, 14 * K, 48 * K, 34 * K), fill=(255, 255, 255, 255))
    kn = kn.resize((H, H), Image.LANCZOS); t.alpha_composite(kn, (W - H if on else 0, 0)); save("toggle_on" if on else "toggle_off", t)
kn = Image.new("RGBA", (64 * K, 64 * K), (0, 0, 0, 0)); dd = ImageDraw.Draw(kn); dd.ellipse((4 * K, 4 * K, 60 * K, 60 * K), fill=(250, 253, 255, 255), outline=NAVY + (255,), width=K * 2); dd.ellipse((14 * K, 10 * K, 40 * K, 30 * K), fill=(255, 255, 255, 255)); dd.ellipse((12 * K, 30 * K, 52 * K, 54 * K), fill=(214, 234, 252, 160))
save("slider_knob", kn.resize((64, 64), Image.LANCZOS))
# ---------------- coeurs
def heart_path(cx, cy, s):
    pts = []
    for i in range(0, 361, 3):
        t = math.radians(i); pts.append((cx + s * 16 * math.sin(t) ** 3, cy - s * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))))
    return pts
def heart(kind):
    W = 128 * K; im = Image.new("RGBA", (W, W), (0, 0, 0, 0)); pts = heart_path(W / 2, W / 2 - 4 * K, 3.35 * K); d = ImageDraw.Draw(im)
    def fill(col_top, col_bot, clip=None):
        g = grad(W, W, col_top, col_bot).convert("RGBA"); m = Image.new("L", (W, W), 0); ImageDraw.Draw(m).polygon(pts, fill=255)
        if clip: ImageDraw.Draw(m).rectangle((clip, 0, W, W), fill=0)
        im.paste(g, (0, 0), m)
    if kind == "empty":
        d.polygon(pts, fill=(160, 205, 240, 90)); d.line(pts + [pts[0]], fill=(255, 255, 255, 255), width=K * 5, joint="curve"); d.line(pts + [pts[0]], fill=NAVY + (255,), width=K * 2, joint="curve")
    else:
        d.polygon(pts, fill=(60, 120, 190, 130)); fill((255, 120, 130), (214, 40, 66), None if kind == "full" else W // 2)
        d.line(pts + [pts[0]], fill=NAVY + (255,), width=K * 4, joint="curve")
        d.ellipse((30 * K, 26 * K, 56 * K, 44 * K), fill=(255, 255, 255, 190))
        if kind == "half": d.line((W // 2, 24 * K, W // 2, 108 * K), fill=NAVY + (255,), width=K * 2)
    return im.resize((128, 128), Image.LANCZOS)
for k in ("full", "half", "empty"): save("heart_" + k, heart(k))
# ---------------- boutons ronds + icônes
def round_btn(top, bot, edge, thick, cap, seed, glow=None):
    d = 96; W = d * K; pad = cap * K; H = W + pad; im = Image.new("RGBA", (W, H), (0, 0, 0, 0)); T = thick * K
    dd = ImageDraw.Draw(im); dd.ellipse((0, pad + T, W - 1, pad + W - 1), fill=NAVY + (255,)); dd.ellipse((K * 2, pad + T, W - 1 - K * 2, pad + W - 1 - K * 2), fill=edge + (255,))
    bh = W - T; g = grad(bh, bh, top, bot).convert("RGBA"); fr = frost_layer(bh, bh, seed, 0.5)
    g.alpha_composite(Image.merge("RGBA", (Image.new("L", g.size, 235), Image.new("L", g.size, 248), Image.new("L", g.size, 255), fr)))
    m = Image.new("L", (bh, bh), 0); ImageDraw.Draw(m).ellipse((0, 0, bh - 1, bh - 1), fill=255); body = Image.new("RGBA", (W, H), (0, 0, 0, 0)); body.paste(g, ((W - bh) // 2, pad), m)
    ImageDraw.Draw(body).ellipse(((W - bh) // 2, pad, (W - bh) // 2 + bh - 1, pad + bh - 1), outline=NAVY + (255,), width=K * 2)
    ImageDraw.Draw(body).ellipse(((W - bh) // 2 + K * 4, pad + K * 4, (W - bh) // 2 + bh - 1 - K * 4, pad + bh - 1 - K * 4), outline=(255, 255, 255, 80), width=K)
    if glow: ImageDraw.Draw(body).ellipse(((W - bh) // 2 + K, pad + K, (W - bh) // 2 + bh - 1 - K, pad + bh - 1 - K), outline=glow + (210,), width=K * 2)
    im.alpha_composite(body)
    if cap:
        # calotte de neige sur le dessus du cercle
        sn = Image.new("RGBA", (W, H), (0, 0, 0, 0)); snowcap(sn, W * 0.22, W * 0.78, pad + K * 4, cap * K * 0.85, seed + 2, drip=False)
        mk = Image.new("L", (W, H), 0); ImageDraw.Draw(mk).rectangle((0, 0, W, pad + int(W * 0.32)), fill=255); sn.putalpha(ImageChops.multiply(sn.split()[3], mk)); im.alpha_composite(sn)
    return im.resize((d, d + cap), Image.LANCZOS), cap
for st, (tp, bt, ed, th, cp, gl) in {"": ((120, 196, 248), (46, 122, 205), (26, 80, 156), 10, 14, None), "_hover": ((168, 224, 255), (84, 162, 236), (36, 98, 176), 10, 14, (255, 255, 255)), "_press": ((36, 96, 176), (24, 70, 140), (16, 50, 110), 3, 12, None)}.items():
    im, cp_ = round_btn(tp, bt, ed, th, cp, 61 + len(st), gl); save("round" + st, im, None, dict(padTop=cp_))
def glyph(fn, name, tint=WHITE):
    W = 128 * K; im = Image.new("RGBA", (W, W), (0, 0, 0, 0)); sh = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    fn(ImageDraw.Draw(sh), W, True); a = sh.split()[3].filter(ImageFilter.MaxFilter(K * 4 + 1)); ol = Image.new("RGBA", (W, W), NAVY + (0,)); ol.putalpha(a); im.alpha_composite(ol)
    top = Image.new("RGBA", (W, W), (0, 0, 0, 0)); fn(ImageDraw.Draw(top), W, False); im.alpha_composite(top)
    save("icon_" + name, im.resize((128, 128), Image.LANCZOS))
def c(shadow, col): return (255, 255, 255, 255) if shadow else col
def g_close(d, W, s):
    for sg in (1, -1): d.line((W * .27, W * .5 - sg * W * .23, W * .73, W * .5 + sg * W * .23), fill=c(s, WHITE + (255,)), width=int(W * .12))
def g_check(d, W, s): d.line((W * .24, W * .54, W * .43, W * .72, W * .78, W * .3), fill=c(s, (255, 255, 255, 255)), width=int(W * .13), joint="curve")
def g_gear(d, W, s):
    cx = W / 2; col = c(s, (255, 255, 255, 255)); pts = []
    for i in range(16):
        a = i * math.pi / 8; r = W * (.40 if i % 2 == 0 else .30); a2 = a + math.pi / 16
        pts += [(cx + r * math.cos(a - .12), cx + r * math.sin(a - .12)), (cx + r * math.cos(a + .12), cx + r * math.sin(a + .12))]
    d.polygon(pts, fill=col); d.ellipse((cx - W * .2, cx - W * .2, cx + W * .2, cx + W * .2), fill=(0, 0, 0, 0) if False else (60, 130, 205, 255) if not s else (255, 255, 255, 255))
def g_help(d, W, s):
    f = ImageFont.truetype(FB, int(W * .78)); t = "?"; w = d.textlength(t, font=f); d.text(((W - w) / 2, W * .02), t, font=f, fill=c(s, (255, 255, 255, 255)))
def g_sound(on):
    def f(d, W, s):
        col = c(s, (255, 255, 255, 255)); d.polygon([(W * .18, W * .4), (W * .34, W * .4), (W * .52, W * .24), (W * .52, W * .76), (W * .34, W * .6), (W * .18, W * .6)], fill=col)
        if on:
            for r in (.18, .3): d.arc((W * (.52 - r + .08), W * (.5 - r), W * (.52 + r + .08), W * (.5 + r)), -50, 50, fill=col, width=int(W * .07))
        else:
            d.line((W * .6, W * .4, W * .82, W * .62), fill=c(s, (255, 130, 120, 255)), width=int(W * .08)); d.line((W * .82, W * .4, W * .6, W * .62), fill=c(s, (255, 130, 120, 255)), width=int(W * .08))
    return f
def g_coin(d, W, s):
    d.ellipse((W * .16, W * .16, W * .84, W * .84), fill=c(s, (255, 208, 70, 255)))
    if not s:
        d.ellipse((W * .26, W * .26, W * .74, W * .74), outline=(214, 140, 20, 255), width=int(W * .04)); star(d, W / 2, W / 2, W * .2, (255, 240, 170, 255))
def star(d, cx, cy, r, fill, rot=0):
    d.polygon([(cx + (r if i % 2 == 0 else r * .45) * math.sin(i * math.pi / 5 + rot), cy - (r if i % 2 == 0 else r * .45) * math.cos(i * math.pi / 5 + rot)) for i in range(10)], fill=fill)
def g_star(d, W, s): star(d, W / 2, W * .53, W * .38, c(s, (255, 214, 80, 255)))
def g_trophy(d, W, s):
    col = c(s, (255, 214, 80, 255)); d.polygon([(W * .28, W * .18), (W * .72, W * .18), (W * .66, W * .52), (W * .34, W * .52)], fill=col)
    d.arc((W * .12, W * .2, W * .36, W * .46), 90, 270, fill=col, width=int(W * .06)); d.arc((W * .64, W * .2, W * .88, W * .46), -90, 90, fill=col, width=int(W * .06))
    d.rectangle((W * .45, W * .52, W * .55, W * .7), fill=col); d.rounded_rectangle((W * .3, W * .7, W * .7, W * .82), 8, fill=col)
def g_lift(d, W, s):
    col = c(s, (255, 255, 255, 255)); d.line((W * .08, W * .24, W * .92, W * .12), fill=col, width=int(W * .05)); d.line((W * .55, W * .17, W * .55, W * .34), fill=col, width=int(W * .05))
    d.rounded_rectangle((W * .36, W * .34, W * .74, W * .66), 12, fill=c(s, (255, 120, 110, 255))); d.rectangle((W * .42, W * .4, W * .68, W * .54), fill=c(s, (200, 232, 255, 255)))
def g_board(d, W, s):
    d.polygon([(W * .3, W * .1), (W * .42, W * .06), (W * .74, W * .9), (W * .62, W * .94)], fill=c(s, (255, 255, 255, 255)))
    if not s: d.polygon([(W * .36, W * .3), (W * .44, W * .28), (W * .6, W * .7), (W * .52, W * .72)], fill=(70, 150, 255, 255))
def g_map(d, W, s):
    col = c(s, (255, 255, 255, 255)); d.polygon([(W * .12, W * .26), (W * .36, W * .18), (W * .64, W * .28), (W * .88, W * .2), (W * .88, W * .76), (W * .64, W * .84), (W * .36, W * .74), (W * .12, W * .82)], fill=col)
    if not s: d.ellipse((W * .5, W * .36, W * .66, W * .52), fill=(230, 70, 80, 255))
def g_bag(d, W, s):
    col = c(s, (255, 214, 80, 255)); d.rounded_rectangle((W * .22, W * .34, W * .78, W * .84), 14, fill=col); d.arc((W * .34, W * .12, W * .66, W * .5), 180, 360, fill=col, width=int(W * .07))
    if not s: d.rectangle((W * .22, W * .52, W * .78, W * .58), fill=(214, 140, 20, 255))
def g_crown(d, W, s):
    col = c(s, (255, 214, 80, 255)); d.polygon([(W * .14, W * .74), (W * .18, W * .3), (W * .36, W * .5), (W * .5, W * .22), (W * .64, W * .5), (W * .82, W * .3), (W * .86, W * .74)], fill=col)
    if not s: [d.ellipse((x - 7, W * .6 - 7, x + 7, W * .6 + 7), fill=(230, 70, 80, 255)) for x in (W * .3, W * .5, W * .7)]
def g_flake(d, W, s):
    col = c(s, (255, 255, 255, 255))
    for k in range(6):
        a = k * math.pi / 3; ex, ey = W / 2 + W * .38 * math.cos(a), W / 2 + W * .38 * math.sin(a); d.line((W / 2, W / 2, ex, ey), fill=col, width=int(W * .06))
        bx, by = W / 2 + W * .24 * math.cos(a), W / 2 + W * .24 * math.sin(a)
        for sg in (-1, 1): d.line((bx, by, bx + W * .1 * math.cos(a + sg * .9), by + W * .1 * math.sin(a + sg * .9)), fill=col, width=int(W * .05))
def g_snowball(d, W, s):
    d.ellipse((W * .16, W * .16, W * .84, W * .84), fill=c(s, (255, 255, 255, 255)))
    if not s: d.ellipse((W * .26, W * .24, W * .5, W * .44), fill=(214, 236, 255, 255)); d.arc((W * .2, W * .2, W * .8, W * .8), 20, 130, fill=(150, 195, 235, 255), width=int(W * .04))
def g_clock(d, W, s):
    d.ellipse((W * .14, W * .14, W * .86, W * .86), fill=c(s, (255, 255, 255, 255)))
    if not s: d.line((W / 2, W / 2, W / 2, W * .28), fill=NAVY + (255,), width=int(W * .06)); d.line((W / 2, W / 2, W * .66, W * .58), fill=NAVY + (255,), width=int(W * .05))
def g_arrow(d, W, s): d.polygon([(W * .2, W * .42), (W * .5, W * .42), (W * .5, W * .22), (W * .82, W * .5), (W * .5, W * .78), (W * .5, W * .58), (W * .2, W * .58)], fill=c(s, (255, 255, 255, 255)))
def g_plus(d, W, s): d.rectangle((W * .44, W * .2, W * .56, W * .8), fill=c(s, (255, 255, 255, 255))); d.rectangle((W * .2, W * .44, W * .8, W * .56), fill=c(s, (255, 255, 255, 255)))
def g_lock(d, W, s):
    col = c(s, (255, 214, 80, 255)); d.rounded_rectangle((W * .26, W * .44, W * .74, W * .84), 12, fill=col); d.arc((W * .32, W * .16, W * .68, W * .62), 180, 360, fill=c(s, (255, 255, 255, 255)), width=int(W * .08))
def g_menu(d, W, s):
    for y in (.28, .5, .72): d.rounded_rectangle((W * .2, W * (y - .05), W * .8, W * (y + .05)), 10, fill=c(s, (255, 255, 255, 255)))
def g_bolt(d, W, s): d.polygon([(W * .58, W * .08), (W * .26, W * .54), (W * .46, W * .54), (W * .38, W * .92), (W * .76, W * .4), (W * .54, W * .4)], fill=c(s, (255, 226, 90, 255)))
for n, f in (("close", g_close), ("check", g_check), ("gear", g_gear), ("help", g_help), ("sound_on", g_sound(True)), ("sound_off", g_sound(False)), ("coin", g_coin), ("star", g_star), ("trophy", g_trophy),
             ("lift", g_lift), ("board", g_board), ("map", g_map), ("bag", g_bag), ("crown", g_crown), ("snowflake", g_flake), ("snowball", g_snowball), ("clock", g_clock), ("arrow", g_arrow), ("plus", g_plus), ("lock", g_lock), ("menu", g_menu), ("bolt", g_bolt)):
    glyph(f, n)
json.dump(SL, open(os.path.join(OUT, "slices.json"), "w"), indent=1)
print(len(os.listdir(OUT)), "fichiers")
