# (c) pont a rampes, barriere d'angle, portillon, cabanes (entree -Y)
from lib8 import *
def bridge_rail():
    L = 18; W = 5.0; dz = 0.9
    for y in (-1.9, 1.9): B("Planches", "6E4C2E", (0, y, dz - 0.35), (L, 0.5, 0.5), "bois")
    n = 12; pw = L / n
    for i in range(n): B("Planches", "96622C" if i % 2 else "A97A44", (-L / 2 + pw * (i + 0.5), 0, dz + 0.0), (pw - 0.08, W, 0.28), "bois")
    for sy in (-1, 1):
        y = sy * 2.7
        for x in (-8.6, 8.6): C("Poteaux", "6E4C2E", (x, y, 1.25), 0.3, 2.5, "ecorce", v=8)   # poteaux d'extremite jusqu'au sol (s'enfoncent dans la rive)
        for x in (-4.3, 0, 4.3): C("Poteaux", "6E4C2E", (x, y, dz + 0.7), 0.22, 1.4, "ecorce", v=8)
        B("Rampes", "96622C", (0, y, 2.2), (L - 0.4, 0.28, 0.3), "bois"); B("Rampes", "96622C", (0, y, 1.55), (L - 0.4, 0.2, 0.22), "bois")
def posts(pts, h, r):
    objs = []
    for (x, y) in pts:
        objs.append(C("Poteaux", "6E4C2E", (x, y, (h - 0.3) / 2), r, h - 0.3, "ecorce", v=8)); objs.append(S("Poteaux", "6E4C2E", (x, y, h - 0.25), r + 0.06, (1, 1, 0.6), "ecorce", 8, 6))
    join(objs, "Poteaux", "6E4C2E", "ecorce")
def fence_corner():
    posts([(0, 0), (4, 0), (0, 4)], 3.0, 0.3)
    ls = []
    for z in (1.0, 2.1):
        ls.append(B("Lisses", "96622C", (2, 0, z), (3.6, 0.22, 0.35), "bois")); ls.append(B("Lisses", "96622C", (0, 2, z), (0.22, 3.6, 0.35), "bois"))
    join(ls, "Lisses", "96622C", "bois")
def fence_gate():
    posts([(-2.3, 0), (2.3, 0)], 3.0, 0.32)
    # vantail : charniere a l'arete x min (-1.8)
    p = [B("Porte", "96622C", (0, 0, z), (3.6, 0.2, 0.36), "bois") for z in (0.85, 2.1)]
    p += [B("Porte", "A97A44", (x, -0.06, 1.5), (0.4, 0.14, 1.9), "bois") for x in (-1.3, -0.45, 0.45, 1.3)]
    p.append(B("Porte", "7A4F22", (0, -0.14, 1.5), (3.5, 0.1, 0.22), "bois", rot=(0, 0.52, 0)))
    join(p, "Porte", "96622C", "bois")
    B("Lisses", "96622C", (0, 0, 0.12), (4.6, 0.3, 0.24), "bois")
def hut(w, d, wh, rh, big):
    """cabane : emprise w (X) x d (Y), murs wh, toit a deux pans de hauteur rh ; entree -Y"""
    hw, hd = w / 2, d / 2
    B("Soubassement", "A8A8B0", (0, 0, 0.35), (w + 0.4, d + 0.4, 0.7), "pierre")
    B("Murs", "C9A66B", (0, 0, 0.7 + (wh - 0.7) / 2), (w, d, wh - 0.7), "crepi")
    # pignons (triangles) en continuite des murs
    prism("Murs", "C9A66B", "crepi", [(-hd, wh), (hd, wh), (0, wh + (rh - wh - 0.4) - 0.5)], -hw + 0.01, hw - 0.01)
    # poutres d'angle
    for sx in (-1, 1):
        for sy in (-1, 1): B("Poteau", "6E4C2E", (sx * hw, sy * hd, 0.7 + (wh - 0.7) / 2), (0.4, 0.4, wh - 0.7), "bois")
    B("Sablière", "6E4C2E", (0, -hd - 0.02, wh - 0.15), (w + 0.2, 0.3, 0.3), "bois")
    # toit : deux pans (prisme)
    ov = 0.9; ro = rh - wh - 0.4
    prism("Toit", "B04A3C", "tuile", [(-hd - ov, wh - 0.35), (0, wh + ro + 0.15), (hd + ov, wh - 0.35), (hd + ov, wh - 0.75), (0, wh + ro - 0.25), (-hd - ov, wh - 0.75)], -hw - 0.7, hw + 0.7)
    B("Faitage", "8A3A2A", (0, 0, wh + ro + 0.2), (w + 1.5, 0.45, 0.35), "tuile")
    # porte (entree -Y), encadrement, marche
    dw = 1.7 if not big else 2.3; dh = 2.9 if not big else 3.9; dx = 0.0 if not big else 1.2
    B("Cadre", "5A3C28", (dx, -hd - 0.05, 0.7 + dh / 2), (dw + 0.5, 0.3, dh + 0.3), "bois")
    B("Porte", "6E4C2E", (dx, -hd - 0.22, 0.7 + dh / 2 - 0.05), (dw, 0.2, dh - 0.1), "bois")
    S("Poignee", "FFCD46", (dx + dw * 0.35, -hd - 0.4, 0.7 + dh * 0.48), 0.16)
    B("Marche", "8E93A0", (dx, -hd - 0.8, 0.2), (dw + 0.8, 1.2, 0.4), "pierre")
    # fenetres
    wx = [-hw * 0.55] if not big else [-hw * 0.6, -hw * 0.1 - 0.3]
    for x in wx:
        z = 0.7 + wh * 0.52
        B("Cadre", "6E4C2E", (x, -hd - 0.05, z), (1.7, 0.3, 1.7), "bois"); B("Vitre", "9CC8E8", (x, -hd - 0.17, z), (1.2, 0.1, 1.2))
        B("Volet", "B04A3C", (x - 1.15, -hd - 0.12, z), (0.55, 0.12, 1.6), "bois"); B("Volet", "B04A3C", (x + 1.15, -hd - 0.12, z), (0.55, 0.12, 1.6), "bois")
        B("Bac", "6E4C2E", (x, -hd - 0.3, z - 1.05), (1.7, 0.45, 0.3), "bois")
        B("Fleurs", "FF789A", (x, -hd - 0.32, z - 0.8), (1.5, 0.3, 0.3))
    # cheminee
    cx = hw * 0.55; cz = wh + ro * 0.45
    top = rh - 0.3; B("Cheminee", "A8A8B0", (cx, hd * 0.2, (wh + top) / 2), (1.3, 1.3, top - wh), "pierre")
    B("Cheminee", "6E6E78", (cx, hd * 0.2, top + 0.15), (1.7, 1.7, 0.3), "pierre")
    if big:  # lucarne, tonneau, pile de bois, 2e fenetre sur pignon
        B("Cadre", "6E4C2E", (hw + 0.05, 0, wh * 0.55), (0.3, 1.7, 1.7), "bois"); B("Vitre", "9CC8E8", (hw + 0.17, 0, wh * 0.55), (0.1, 1.2, 1.2))
        B("Cadre", "6E4C2E", (-hw - 0.05, 0, wh * 0.55), (0.3, 1.7, 1.7), "bois"); B("Vitre", "9CC8E8", (-hw - 0.17, 0, wh * 0.55), (0.1, 1.2, 1.2))
        C("Tonneau", "8A5A30", (-hw + 0.8, -hd - 1.0, 0.8), 0.7, 1.6, "bois", v=12)
        B("Bois", "96622C", (hw - 1.2, hd + 0.8, 0.9), (2.4, 0.9, 1.8), "bois")
        B("Auvent", "B04A3C", (dx, -hd - 1.1, 0.7 + dh + 0.7), (dw + 1.6, 1.8, 0.2), "tuile", rot=(0.25, 0, 0))
        for sx in (-1, 1): C("Poteau", "6E4C2E", (dx + sx * (dw / 2 + 0.7), -hd - 1.8, 0.7 + dh / 2 + 0.2), 0.16, dh + 0.4, "ecorce", v=8)
for n, f in [("bridge_rail", bridge_rail), ("fence_corner", fence_corner), ("fence_gate", fence_gate),
             ("hut_small", lambda: hut(7, 6, 3.6, 7.0, False)), ("hut_big", lambda: hut(11, 9, 6.0, 11.0, True))]:
    item(n, f)
