# Maquette de controle (Pillow) : compose un ecran « Missions » avec les images du lot identite aux tailles reelles
# (SliceScale 0,5) pour juger l'ensemble SANS Studio. Ce n'est PAS une capture du jeu (polices et mise en page approchees).
import os
from PIL import Image, ImageDraw, ImageFont
D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "art", "out", "identite")
F = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
def im(n): return Image.open(os.path.join(D, n + ".png")).convert("RGBA")
def nine(img, W, H, sx, sy, scale=0.5):
    w, h = img.size
    img = img.resize((int(w * scale), int(h * scale)), Image.LANCZOS)
    sx, sy = int(sx * scale), int(sy * scale); w, h = img.size
    out = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    xs = [0, sx, w - sx, w]; ys = [0, sy, h - sy, h]; xd = [0, sx, W - sx, W]; yd = [0, sy, H - sy, H]
    for i in range(3):
        for j in range(3):
            p = img.crop((xs[i], ys[j], xs[i + 1], ys[j + 1])).resize((max(1, xd[i + 1] - xd[i]), max(1, yd[j + 1] - yd[j])), Image.LANCZOS)
            out.alpha_composite(p, (xd[i], yd[j]))
    return out
def tile(img, W, H, t):
    img = img.resize((t, t), Image.LANCZOS); out = Image.new("RGBA", (W, H))
    for x in range(0, W, t):
        for y in range(0, H, t): out.alpha_composite(img, (x, y))
    return out
def fnt(s): return ImageFont.truetype(F, s)
W, H = 900, 560
bg = Image.new("RGBA", (W, H), (120, 170, 210, 255))
panel = Image.new("RGBA", (860, 520), (96, 62, 40, 255))
panel.alpha_composite(tile(im("id_planches_fond"), 850, 510, 128), (5, 5))
panel.alpha_composite(tile(im("id_motif_bandana"), 850, 510, 64), (5, 5))
panel.alpha_composite(nine(im("id_cadre_planche"), 860, 520, 56, 56))
d = ImageDraw.Draw(panel)
rib = nine(im("id_ruban_titre"), 300, 52, 90, 36); panel.alpha_composite(rib, (30, 14))
d = ImageDraw.Draw(panel); d.text((180, 40), "MISSIONS", font=fnt(24), fill=(255, 240, 200), anchor="mm", stroke_width=2, stroke_fill=(40, 22, 14))
med = im("id_medaillon_fer")
rows = [("Capturer 3 animaux", "2/3", "EN COURS", (214, 140, 40), False), ("Courir 2 000 m", "2000/2000", "PRÊT", (62, 128, 66), True), ("Ouvrir 1 caisse", "0/1", "NOUVEAU", (178, 52, 40), False), ("Améliorer un habitat", "1/1", "FAIT", (62, 128, 66), False)]
y = 84
for title, cnt, st, col, ready in rows:
    card = Image.new("RGBA", (800, 88), (246, 232, 200, 255) if not ready else (226, 238, 196, 255))
    card.alpha_composite(nine(im("id_papier_carte"), 800, 88, 24, 24))
    panel.alpha_composite(card, (30, y))
    m = med.resize((72, 72), Image.LANCZOS); panel.alpha_composite(m, (42, y + 8))
    star = im("id_etoile_sherif").resize((36, 36), Image.LANCZOS); panel.alpha_composite(star, (60, y + 28))
    d = ImageDraw.Draw(panel)
    d.text((130, y + 26), title, font=fnt(20), fill=(58, 36, 22), anchor="lm")
    # barre segments laiton
    for i in range(10):
        on = i < int(10 * (0.66 if st == "EN COURS" else 1.0 if st in ("PRÊT", "FAIT") else 0))
        d.rounded_rectangle((130 + i * 26, y + 50, 130 + i * 26 + 22, y + 66), 4, fill=(244, 190, 64) if on else (52, 34, 22))
    d.text((400, y + 58), cnt, font=fnt(15), fill=(58, 36, 22), anchor="lm")
    stamp = Image.new("RGBA", (150, 40), col + (255,)); stamp.alpha_composite(nine(im("id_tampon_etat"), 150, 40, 22, 22))
    panel.alpha_composite(stamp, (480, y + 24))
    d = ImageDraw.Draw(panel); d.text((555, y + 44), st, font=fnt(16), fill=(255, 255, 255), anchor="mm", stroke_width=2, stroke_fill=(30, 18, 12))
    face = (96, 160, 72) if ready else (122, 108, 92)
    b = Image.new("RGBA", (130, 52), face + (255,)); b.alpha_composite(nine(im("id_bouton_planche"), 130, 52, 30, 30))
    panel.alpha_composite(b, (650, y + 18))
    d = ImageDraw.Draw(panel); d.text((715, y + 42), "RÉCLAMER" if ready else "…", font=fnt(15), fill=(255, 255, 255), anchor="mm", stroke_width=2, stroke_fill=(30, 18, 12))
    y += 100
bg.alpha_composite(panel, (20, 20))
bg.convert("RGB").save(os.path.join(D, "id_maquette_missions.png"))
