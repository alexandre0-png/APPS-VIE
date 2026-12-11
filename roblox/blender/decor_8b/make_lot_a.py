# (a) moulin props.mill  (b) falaises/escalier/cascade/ilot
from lib8 import *
def mill():
    # tour : tronc de cone 18-gon, crepi clair ; devant -Y
    C("Soubassement", "A8A8B0", (0, 0, 0.6), 5.0, 1.2, "pierre", v=16)
    CN("Tour", "E2D2B2", (0, 0, 6.6), 4.6, 3.3, 11.0, "crepi", v=16)
    C("Corniche", "C8B898", (0, 0, 12.3), 3.7, 0.6, "pierre", v=16)
    CN("Toit", "A04830", (0, 0, 15.2), 4.2, 0.0, 5.4, "tuile", v=16)
    S("Pointe", "FFCD46", (0, 0, 18.0), 0.35)
    B("Porte", "785028", (0, -4.35, 1.9), (1.9, 0.3, 3.4), "bois")
    B("Cadre", "6E4C2E", (0, -4.25, 1.9), (2.5, 0.2, 3.9), "bois")
    S("Linteau", "6E4C2E", (0, -4.3, 3.9), 1.1, (1, 0.25, 0.5), "bois", 12, 6)
    for z in (6.5, 9.2):
        B("Fenetre", "6E4C2E", (0, -3.7, z), (1.1, 0.3, 1.5), "bois"); B("Vitre", "9CC8E8", (0, -3.84, z), (0.7, 0.1, 1.1))
    B("Balcon", "96622C", (0, -4.2, 4.9), (3.2, 0.9, 0.2), "bois")
    # axe + moyeu + pales (devant = -Y, moyeu a z=11, tournent autour de Y)
    C("Axe", "3A3A42", (0, -3.2, 11.0), 0.3, 1.6, "metal", v=10, rot=(math.pi / 2, 0, 0))
    S("Moyeu", "6E4C2E", (0, -4.25, 11.0), 0.8, (1, 0.7, 1), "bois")
    parts_w, parts_c = [], []
    for i in range(2):
        a = math.pi / 4 + i * math.pi / 2; th = math.pi / 2 - a
        parts_w.append(B("Pales", "6E4C2E", (0, -4.7, 11.0), (0.3, 0.3, 14.4), "bois", rot=(0, th, 0)))
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2; th = math.pi / 2 - a; r = 4.6
        px, pz = -math.sin(a) * 0.95, math.cos(a) * 0.95
        parts_c.append(B("Pales", "F5EBD7", (math.cos(a) * r + px, -4.9, 11.0 + math.sin(a) * r + pz), (1.7, 0.12, 6.2), "crepi", rot=(0, th, 0)))
    join(parts_w, "Pales", "6E4C2E", "bois"); join(parts_c, "Pales", "F5EBD7", "crepi")
def cliff_layers(w, d, h, seed, notch):
    """falaise stratifiee : bandes alternees rocher clair/sombre, face avant -Y ; haut herbeux"""
    import random; random.seed(seed)
    layers = 4; lh = (h - 0.9) / layers; y0 = -d / 2
    for i in range(layers):
        inset = [0.0, 0.35, -0.25, 0.2][(i + seed) % 4]
        dd = d + 0.0 - max(inset, 0) - 0.0
        col = "8E93A0" if (i + seed) % 2 == 0 else "6E7280"
        B("Roche", col, (0, y0 + (d - dd) / 2 + dd / 2 - 0.0 + (0.0), i * lh + lh / 2), (w, dd + (-inset if inset < 0 else 0), lh), "rocher")
    # bloc de terre + herbe sur le dessus
    B("Roche", "6E7280", (0, 0.4, 0.6), (w - 0.0, d - 0.8, 1.2), "rocher")
    B("Herbe", "C4B494", (0, 0, h - 0.9 + 0.1), (w + 0.0, d, 0.2), "terre")
    B("Herbe", "5CA052", (0, 0, h - 0.4), (w, d, 0.8), "herbe")
    if notch:  # encoche/saillie ponctuelle pour varier
        B("Roche", "8E93A0", (-w * 0.2, y0 - 0.25, h * 0.35), (w * 0.28, 0.6, h * 0.3), "rocher")
        B("Roche", "6E7280", (w * 0.25, y0 - 0.2, h * 0.65), (w * 0.2, 0.5, h * 0.22), "rocher")
def cliff_a(): cliff_layers(16, 6, 8, 0, True)
def cliff_b(): cliff_layers(16, 6, 8, 1, False); B("Roche", "8E93A0", (3.5, -3.15, 2.4), (4.4, 0.5, 2.6), "rocher"); B("Roche", "6E7280", (-4.0, -3.1, 5.6), (5.0, 0.4, 1.6), "rocher")
def cliff_corner():
    s = 12; h = 8; layers = 4; lh = (h - 0.9) / layers
    for i in range(layers):
        col = "8E93A0" if i % 2 == 0 else "6E7280"
        o = [0.0, 0.3, 0.0, 0.25][i]
        B("Roche", col, (0, 0, i * lh + lh / 2), (s - o * 2 if i else s, s - o * 2 if i else s, lh), "rocher")
    B("Herbe", "C4B494", (0, 0, h - 0.8), (s, s, 0.2), "terre")
    B("Herbe", "5CA052", (0, 0, h - 0.4), (s, s, 0.8), "herbe")
    B("Roche", "8E93A0", (-4.5, -6.0, 3.2), (3.4, 0.5, 2.0), "rocher"); B("Roche", "6E7280", (-6.0, 3.5, 5.2), (0.5, 3.0, 1.8), "rocher")
def stairs():
    n = 8; w = 8; depth = 12; sh = 8; st = depth / n
    for i in range(n):
        top = (i + 1) * sh / n
        col = "C4B494" if i % 2 == 0 else "8E93A0"
        B("Marches", col, (0, -depth / 2 + st * (i + 0.5), top / 2), (w - 1.6, st, top), "terre" if col == "C4B494" else "pierre")
    for sx in (-1, 1):
        B("Marches", "6E7280", (sx * (w / 2 - 0.4), 0, 0.0), (0.8, depth, 0.1), "rocher")  # socle fin sous le mur
    # murets laterales en pente (prisme) : profil (y,z)
    for sx in (-1, 1):
        o = prism("Marches", "8E93A0", "rocher", [(-depth / 2, 0), (depth / 2, 0), (depth / 2, sh), (depth / 2 - 1.5, sh), (-depth / 2, 0.8)], sx * (w / 2 - 0.8) - 0.0 - (0.0 if sx > 0 else 0.0), sx * (w / 2 - 0.8) + 0.8 * sx)
def waterfall():
    h = 10
    B("Roche", "6E7280", (-3.7, 0.7, h / 2 - 0.3), (1.8, 2.2, h - 0.6), "rocher"); B("Roche", "8E93A0", (3.7, 0.7, h / 2 - 0.6), (1.8, 2.2, h - 1.2), "rocher")
    B("Eau", "3C96DC", (0, 0.3, h / 2), (5.6, 0.7, h - 0.2))
    B("Eau", "5CB0EC", (-1.4, -0.12, h / 2 - 0.2), (1.6, 0.18, h - 1.0)); B("Eau", "5CB0EC", (1.6, -0.12, h / 2), (1.4, 0.18, h - 1.4))
    C("Eau", "3C96DC", (0, -1.0, 0.2), 3.9, 0.4, v=20)
    S("Ecume", "FFFFFF", (-1.4, -1.0, 0.7), 1.2, (1.4, 1.0, 0.8), seg=10, rings=6); S("Ecume", "FFFFFF", (1.5, -1.2, 0.6), 1.0, (1.4, 1.0, 0.8), seg=10, rings=6)
    B("Ecume", "FFFFFF", (0, -0.2, h - 0.4), (5.8, 0.5, 0.35))
def islet():
    CN("Roche", "6E7280", (0, 0, 1.6), 12.0, 10.3, 3.2, "rocher", v=24)
    C("Herbe", "C4B494", (0, 0, 3.2), 11.0, 0.3, "terre", v=24)
    C("Herbe", "5CA052", (0, 0, 3.7), 10.7, 0.9, "herbe", v=24)
    C("Tronc", "6E4C2E", (-2.5, 1.5, 6.4), 0.55, 4.0, "ecorce", v=10)
    S("Feuillage", "3E8E44", (-2.5, 1.5, 9.2), 2.8, (1, 1, 0.85), "feuille", 14, 8)
    S("Feuillage", "5CB256", (-3.8, 2.2, 8.4), 1.9, (1, 1, 0.85), "feuille", 12, 6); S("Feuillage", "5CB256", (-1.0, 0.6, 10.3), 1.8, (1, 1, 0.85), "feuille", 12, 6)
    lump("Roche", "8E93A0", "rocher", (4.0, -3.0, 4.6), 1.7, (1.2, 1.0, 0.75), 3, 0.5); lump("Roche", "6E7280", "rocher", (5.2, 0.5, 4.3), 1.1, (1.1, 1.0, 0.75), 4, 0.5)
    S("Herbe", "4B8E45", (3.0, 4.5, 4.3), 1.5, (1.4, 1.0, 0.4), "herbe", 10, 6)
for n, f in [("mill", mill), ("cliff_a", cliff_a), ("cliff_b", cliff_b), ("cliff_corner", cliff_corner), ("stairs", stairs), ("waterfall", waterfall), ("islet", islet)]:
    item(n, f)
