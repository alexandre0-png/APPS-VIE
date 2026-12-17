# Icônes 512x512 des produits Robux (rendu 1024 puis réduction). Usage : python3 gen_icones_produits.py ../icones
import sys, os, math, random
from PIL import Image, ImageDraw, ImageFont, ImageFilter
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True); S = 1024
FB = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

def sky(top, bot):
    im = Image.new("RGB", (S, S)); px = im.load()
    for y in range(S):
        t = y / S; c = tuple(int(top[i] * (1 - t) + bot[i] * t) for i in range(3))
        for x in range(S): px[x, y] = c
    return im

def ridge(seed, base, amp, col_far, col_snow, im, rough=0.5):
    rnd = random.Random(seed); pts = []; n = 9; h = [rnd.random() for _ in range(n + 1)]
    for i in range(n * 16 + 1):
        t = i / 16; k = int(t); f = t - k; k2 = min(k + 1, n); s = f * f * (3 - 2 * f)
        y = base - amp * (h[k] * (1 - s) + h[k2] * s) - amp * 0.07 * math.sin(i * 0.33 + seed) * rough
        pts.append((i / (n * 16) * S, y))
    d = ImageDraw.Draw(im, "RGBA")
    d.polygon(pts + [(S, S), (0, S)], fill=col_far)
    # calotte neigeuse sur les crêtes
    snow = [(x, y) for x, y in pts]; d.polygon(snow + [(x, y + 70 + 40 * math.sin(x * 0.012 + seed)) for x, y in reversed(snow)], fill=col_snow)
    return pts

def glow(im, cx, cy, r, col, a=150):
    g = Image.new("RGBA", (S, S), (0, 0, 0, 0)); d = ImageDraw.Draw(g); d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=col + (a,))
    g = g.filter(ImageFilter.GaussianBlur(r * 0.45)); im.paste(g, (0, 0), g)

def shadowed(im, draw_fn, off=(0, 26), blur=22, alpha=110):
    sh = Image.new("RGBA", (S, S), (0, 0, 0, 0)); draw_fn(ImageDraw.Draw(sh), True)
    a = sh.split()[3].point(lambda v: int(v * alpha / 255)); blk = Image.new("RGBA", (S, S), (10, 20, 40, 0)); blk.putalpha(a)
    blk = blk.filter(ImageFilter.GaussianBlur(blur)); im.paste(blk, off, blk)
    top = Image.new("RGBA", (S, S), (0, 0, 0, 0)); draw_fn(ImageDraw.Draw(top), False); im.paste(top, (0, 0), top)

GOLD = (255, 205, 70); GOLD2 = (255, 235, 150); ICE = (190, 230, 255); WHITE = (250, 252, 255); NAVY = (20, 40, 80)

def star(d, cx, cy, r, fill, shadow):
    pts = [(cx + (r if i % 2 == 0 else r * 0.46) * math.sin(i * math.pi / 5), cy - (r if i % 2 == 0 else r * 0.46) * math.cos(i * math.pi / 5)) for i in range(10)]
    d.polygon(pts, fill=fill if not shadow else (0, 0, 0, 255))

def crown(d, shadow):
    c = GOLD if not shadow else (0, 0, 0, 255)
    d.polygon([(250, 640), (290, 380), (420, 520), (512, 330), (604, 520), (734, 380), (774, 640)], fill=c)
    d.rounded_rectangle((250, 620, 774, 700), 26, fill=c if shadow else (240, 170, 40))
    if not shadow:
        for x, col in ((290, (230, 60, 70)), (512, (70, 170, 255)), (734, (230, 60, 70))): d.ellipse((x - 26, 350 if x != 512 else 300, x + 26, 402 if x != 512 else 352), fill=col)
        for x in (360, 512, 664): d.ellipse((x - 22, 645, x + 22, 689), fill=(255, 250, 220))

def chevrons(d, shadow):
    for k, (dx, a) in enumerate(((-200, 255), (0, 255))):
        c = (0, 0, 0, 255) if shadow else (255, 200 + 25 * k, 70 + 60 * k, a)
        d.polygon([(330 + dx, 300), (470 + dx, 300), (590 + dx, 512), (470 + dx, 724), (330 + dx, 724), (450 + dx, 512)], fill=c)
    if not shadow:
        f = ImageFont.truetype(FB, 190); d.text((640, 360), "×2", font=f, fill=(255, 255, 255), stroke_width=8, stroke_fill=(20, 60, 120))

def snowflake(d, shadow):
    c = (0, 0, 0, 255) if shadow else (235, 248, 255)
    for k in range(6):
        a = k * math.pi / 3; ex, ey = 512 + 290 * math.cos(a), 512 + 290 * math.sin(a)
        d.line((512, 512, ex, ey), fill=c, width=34)
        for t in (0.55, 0.8):
            bx, by = 512 + 290 * t * math.cos(a), 512 + 290 * t * math.sin(a)
            for s in (-1, 1): d.line((bx, by, bx + 95 * math.cos(a + s * 0.9), by + 95 * math.sin(a + s * 0.9)), fill=c, width=26)
    d.ellipse((462, 462, 562, 562), fill=c)
    if not shadow:
        d.ellipse((482, 482, 542, 542), fill=GOLD)

def jacket_goggles(d, shadow):
    c = (0, 0, 0, 255)
    d.rounded_rectangle((300, 470, 724, 800), 60, fill=c if shadow else (230, 60, 70))
    d.rounded_rectangle((220, 500, 330, 780), 45, fill=c if shadow else (205, 45, 60)); d.rounded_rectangle((694, 500, 804, 780), 45, fill=c if shadow else (205, 45, 60))
    d.rounded_rectangle((420, 420, 604, 500), 36, fill=c if shadow else (250, 250, 255))
    d.rounded_rectangle((200, 250, 824, 400), 70, fill=c if shadow else (30, 40, 60))
    if not shadow:
        d.rounded_rectangle((235, 275, 495, 375), 45, fill=(255, 150, 60)); d.rounded_rectangle((529, 275, 789, 375), 45, fill=(255, 150, 60))
        d.rectangle((505, 505, 520, 800), fill=(250, 250, 255))

def skis(d, shadow):
    for sgn, col in ((-1, (230, 60, 70)), (1, (70, 150, 255))):
        c = (0, 0, 0, 255) if shadow else col
        cx = 512; ang = sgn * 0.32
        pts = []
        for (x, y) in ((-48, -330), (48, -330), (48, 330), (-48, 330)):
            pts.append((cx + x * math.cos(ang) - y * math.sin(ang), 480 + x * math.sin(ang) + y * math.cos(ang)))
        d.polygon(pts, fill=c)
        if not shadow:
            tip = [(cx + x * math.cos(ang) - y * math.sin(ang), 480 + x * math.sin(ang) + y * math.cos(ang)) for (x, y) in ((-48, -330), (48, -330), (0, -420))]
            d.polygon(tip, fill=col)
    if not shadow:
        d.polygon([(512, 150), (558, 250), (512, 230), (466, 250)], fill=GOLD)

def banner(im, title, sub, accent):
    d = ImageDraw.Draw(im, "RGBA"); d.rounded_rectangle((70, 800, S - 70, 960), 40, fill=(12, 28, 60, 225)); d.rounded_rectangle((70, 800, S - 70, 960), 40, outline=accent + (255,), width=8)
    f = ImageFont.truetype(FB, 78); w = d.textlength(title, font=f)
    while w > S - 190: f = ImageFont.truetype(FB, f.size - 4); w = d.textlength(title, font=f)
    d.text(((S - w) / 2, 818), title, font=f, fill=(255, 255, 255)); f2 = ImageFont.truetype(FB, 44); w2 = d.textlength(sub, font=f2)
    d.text(((S - w2) / 2, 902), sub, font=f2, fill=accent)

def make(name, title, sub, accent, top, bot, glyph, seed):
    im = sky(top, bot).convert("RGBA"); glow(im, 512, 330, 330, accent, 130)
    ridge(seed, 700, 300, (60, 88, 130, 255), (240, 248, 255, 255), im, 0.3)
    ridge(seed + 3, 790, 260, (30, 55, 100, 255), (255, 255, 255, 255), im, 0.5)
    shadowed(im, glyph)
    banner(im, title, sub, accent)
    d = ImageDraw.Draw(im); d.rounded_rectangle((8, 8, S - 8, S - 8), 90, outline=(255, 255, 255, 255), width=14)
    mask = Image.new("L", (S, S), 0); ImageDraw.Draw(mask).rounded_rectangle((0, 0, S, S), 96, fill=255)
    out = Image.new("RGB", (S, S), (255, 255, 255)); out.paste(im.convert("RGB"), (0, 0), mask)
    out.resize((512, 512), Image.LANCZOS).save(os.path.join(OUT, name + ".png"), optimize=True)

make("station_vip", "STATION VIP", "Salon · 6 tenues · Cosmétiques", GOLD, (20, 30, 80), (120, 170, 235), crown, 1)
make("double_progress", "DOUBLE PROGRESSION", "XP ×2 · Pièces ×1,5 en balade", (255, 170, 70), (30, 20, 70), (230, 140, 120), chevrons, 2)
make("season_pass", "SEASON PASS", "Piste premium de la saison", (130, 220, 255), (10, 30, 90), (110, 190, 240), snowflake, 3)
make("starter", "PACK DÉPART", "Veste · Casque · Masque", (255, 120, 100), (40, 60, 120), (160, 210, 250), jacket_goggles, 4)
make("mountain", "PACK MONTAGNE", "Skis · Board · Sac · Effet", (120, 235, 190), (15, 50, 80), (130, 215, 230), skis, 5)
print(sorted(os.listdir(OUT)))
