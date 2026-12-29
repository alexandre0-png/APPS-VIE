# Lot « village 2 » : Boutique_A, Boutique_B, Garderie, Remisage_Dameuses, Gare_Remontee et Salon_VIP (peau
# extérieure du salon creux).
# Usage : <python avec bpy> assets/src/make_village2.py [--rendu [dossier]] [nom...]
# Repère : 1 unité = 1 stud, origine au sol au centre de l'emprise, façade vers -Y. Étapes par modèle : maillage (lib_ski / bld_lib),
# FBX brut dans un dossier temporaire, neige de toit partielle et stalactites (retouche_neige_toits), FBX final dans assets/fbx/.
# Noms de pièces : clés connues de Shared/DecorMaterials (Soubassement = pierre, Murs clairs = enduit, Murs bruns = bardage...).
import os, sys, tempfile
from pathlib import Path
import bpy
from bld_lib import *
import lib_ski
import retouche_neige_toits as neige

FINAL = Path(FBXDIR)
BRUT = Path(tempfile.mkdtemp(prefix="village2_"))
OLD, DARK, PIERRE, PIERRE_D = "7A5A40", "5A4130", "948D84", "7C766E"
ENDUIT, ACIER = "E6DFD2", "6E747A"

def bx(name, hexc, key, x0, x1, y0, y1, z0, z1, bev=0.0, rot=(0, 0, 0)):
    return box(name, hexc, key, ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), (x1 - x0, y1 - y0, z1 - z0), bev=bev, rot=rot)

def sans(o, *dirs):
    """retire les faces cachées (plaquées contre un mur, bouts masqués) dont la normale suit une des directions données"""
    bm = bmesh.new(); bm.from_mesh(o.data); bm.normal_update()
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if any(f.normal.dot(V(d)) > 0.99 for d in dirs)], context="FACES"); bm.to_mesh(o.data); bm.free(); return o

def coussin(x0, x1, y0, y1, z0, z1, r=0.12):
    """petit bourrelet de neige : tronc de pyramide lissé, sans dessous"""
    a = [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)]; b = [(x0 + r, y0 + r, z1), (x1 - r, y0 + r, z1), (x1 - r, y1 - r * 0.5, z1), (x0 + r, y1 - r * 0.5, z1)]
    return mesh_raw("Neige", "FAFAFA", "neige", a + b, [(4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)], smooth=60, recalc=False)

def toit_y(name, hexc, hw, y0, y1, ze, zr, t=0.7, xc=0.0, neige_ep=0.9, seed=1, cell=2.2, deb=0.25):
    """toit à deux pans, faîtage parallèle à Y (pignon en façade) ; ze = dessus du toit à l'égout"""
    prism_y(name, hexc, "bardeaux", [(xc - hw, ze), (xc, zr), (xc + hw, ze), (xc + hw, ze - t), (xc, zr - t), (xc - hw, ze - t)], y0, y1, smooth=30)
    a = math.atan2(zr - ze, hw); c, s = math.cos(a), math.sin(a); L = math.hypot(hw, zr - ze)
    for sg in (-1, 1):
        snow_slab("Neige", (xc + sg * hw / 2, (y0 + y1) / 2, (ze + zr) / 2 + 0.05), (0, 1, 0), (-sg * c, 0, s), y1 - y0, L + deb, thick=neige_ep, seed=seed + sg, cell=cell, sink=0.3, edge=0.55)
    rod("Faitage", DARK, "bois", (xc, y0 - 0.05, zr + 0.05), (xc, y1 + 0.05, zr + 0.05), 0.24, seg=6)

def rives_y(hw, y, ze, zr, t, xc=0.0, h=0.95, ep=0.22, hexc=DARK):
    """planches de rive d'un pignon en façade (deux planches superposées)"""
    for sg in (-1, 1):
        pts = [(xc, zr + 0.06), (xc + sg * (hw + 0.05), ze + 0.06), (xc + sg * (hw + 0.05), ze - t - h + 0.5), (xc, zr - t - h + 0.35)]
        prism_y("Linteau", hexc, "bois", pts if sg > 0 else pts[::-1], y - ep, y, smooth=30)

def pannes_y(hw, ys, ze, zr, t, n=2, xc=0.0, s=0.5, ends=True):
    """pannes : bouts de poutres apparents sous le toit, de ys[0] à ys[1]"""
    for k in range(-n, n + 1):
        x = k * (hw - 1.4) / (n + 0.0001) * 0.98; z = zr - (zr - ze) * abs(x) / hw - t - s * 0.75
        bx("Chevrons", OLD, "bois", xc + x - s / 2, xc + x + s / 2, ys[0], ys[1], z - s * 0.6, z + s * 0.6)

def chevrons_x(x0, x1, y0, y1, ze_in, ze_out, n, w=0.35, h=0.5):
    """chevrons débordants sous un égout parallèle à X : de (y0, ze_in) à (y1, ze_out)"""
    for i in range(n):
        x = x0 + (x1 - x0) * i / (n - 1)
        a = [(y0, ze_in), (y1, ze_out), (y1, ze_out - h), (y0, ze_in - h)]
        prism_x("Chevrons", OLD, "bois", a, x - w / 2, x + w / 2, smooth=30)

def chevrons_y(y0, y1, x0, x1, z0, z1, n, w=0.35, h=0.5):
    """chevrons débordants sous un égout parallèle à Y : de (x0, z0) à (x1, z1)"""
    for i in range(n):
        y = y0 + (y1 - y0) * i / (n - 1)
        pts = [(x0, z0), (x1, z1), (x1, z1 - h), (x0, z0 - h)]
        sans(prism_y("Chevrons", OLD, "bois", pts if x1 > x0 else pts[::-1], y - w / 2, y + w / 2, smooth=30), (-1 if x1 > x0 else 1, 0, 0))

def fen(x, y, z, w, h, face=-1, axis="x", volets=None, croix=(1, 1), appui=True, cadre=OLD, neige_appui=True):
    """fenêtre : vitrage en retrait dans un cadre épais, croisillons fins, appui enneigé, volets à barres"""
    def b(name, hx, key, u0, u1, d0, d1, z0, z1, bev=0.0):
        d0, d1 = sorted((face * d0, face * d1))
        if name == "Neige": return coussin(x + u0, x + u1, y + d0, y + d1, z0, z1) if axis == "x" else coussin(x + d0, x + d1, y + u0, y + u1, z0, z1)
        n = (0, -face, 0) if axis == "x" else (-face, 0, 0); cache = [n]; w_ = (1, 0, 0) if axis == "x" else (0, 1, 0)
        if name == "Croisillon": cache += [(0, 0, 1), (0, 0, -1)] if z1 - z0 > 1 else [w_, tuple(-c for c in w_)]
        elif name == "Fenetres": cache += [(0, 0, 1), (0, 0, -1), w_, tuple(-c for c in w_)]
        elif name == "Cadre" and u1 - u0 > 0.5: cache += [w_, tuple(-c for c in w_)]
        elif name == "Cadre": cache += [(0, 0, 1), (0, 0, -1)]
        return sans(bx(name, hx, key, x + u0, x + u1, y + d0, y + d1, z0, z1, bev) if axis == "x" else bx(name, hx, key, x + d0, x + d1, y + u0, y + u1, z0, z1, bev), *cache)
    f = 0.32; z0, z1 = z - h / 2, z + h / 2
    b("Fenetres", GLOW, None, -w / 2, w / 2, 0.0, 0.08, z0, z1)
    b("Cadre", cadre, "bois", -w / 2 - f, -w / 2 + 0.05, -0.1, 0.34, z0 - f, z1 + f); b("Cadre", cadre, "bois", w / 2 - 0.05, w / 2 + f, -0.1, 0.34, z0 - f, z1 + f)
    b("Cadre", cadre, "bois", -w / 2, w / 2, -0.1, 0.34, z1 - 0.05, z1 + f); b("Cadre", cadre, "bois", -w / 2, w / 2, -0.1, 0.34, z0 - f, z0 + 0.05)
    for i in range(croix[0]):
        u = -w / 2 + w * (i + 1) / (croix[0] + 1); b("Croisillon", cadre, "bois", u - 0.09, u + 0.09, 0.05, 0.2, z0, z1)
    for i in range(croix[1]):
        v = z0 + h * (i + 1) / (croix[1] + 1); b("Croisillon", cadre, "bois", -w / 2, w / 2, 0.05, 0.19, v - 0.08, v + 0.08)
    if appui:
        b("Appui", cadre, "bois", -w / 2 - 0.55, w / 2 + 0.55, -0.05, 0.75, z0 - f - 0.22, z0 - f)
        if neige_appui: b("Neige", "FAFAFA", "neige", -w / 2 - 0.4, w / 2 + 0.3, 0.1, 0.7, z0 - f - 0.02, z0 - f + 0.16, 0.06)
    if volets:
        vw = w / 2 * 0.92
        for sg in (-1, 1):
            a, c = sorted((sg * (w / 2 + f + 0.06), sg * (w / 2 + f + 0.06 + vw)))
            b("Volets", volets, "bois", a, c, 0.02, 0.2, z0 - 0.15, z1 + 0.15)
            for v in (0.2, 0.8): b("Croisillon", cadre, "bois", a + 0.06, c - 0.06, 0.18, 0.28, z0 + h * v - 0.14, z0 + h * v + 0.14)

def porte(x, y, z0, w, h, col="6B4A32", vitree=True, cadre=OLD):
    """porte à cadre, panneaux et oculus vitré, en façade (-Y)"""
    for sg in (-1, 1): bx("Cadre", cadre, "bois", *sorted((x + sg * w / 2, x + sg * (w / 2 + 0.42))), y - 0.35, y + 0.2, z0, z0 + h + 0.42)
    bx("Cadre", cadre, "bois", x - w / 2, x + w / 2, y - 0.35, y + 0.2, z0 + h, z0 + h + 0.42)
    bx("Porte", col, "bois", x - w / 2, x + w / 2, y - 0.08, y + 0.1, z0, z0 + h)
    zb = z0 + h * (0.42 if vitree else 0.52)
    for a, b in ((z0 + 0.35, zb - 0.3),): bx("Porte", col, "bois", x - w / 2 + 0.45, x + w / 2 - 0.45, y - 0.2, y, a, b, 0.05)
    if vitree:
        bx("Fenetres", GLOW, None, x - w / 2 + 0.5, x + w / 2 - 0.5, y - 0.14, y, zb, z0 + h - 0.5)
        bx("Croisillon", cadre, "bois", x - 0.07, x + 0.07, y - 0.22, y, zb, z0 + h - 0.5)
    else: bx("Porte", col, "bois", x - w / 2 + 0.45, x + w / 2 - 0.45, y - 0.2, y, zb, z0 + h - 0.4, 0.05)
    rod("Poignee", "B8A98C", "metal", (x + w / 2 - 0.28, y - 0.28, z0 + h * 0.38), (x + w / 2 - 0.28, y - 0.28, z0 + h * 0.52), 0.06, seg=6)

def vitrine(x0, x1, y, z0, z1, prof, skis_col, pulls=True, meneaux=1, cadre=DARK):
    """vitrine creuse : fond bois, tablette, skis debout et textiles pliés derrière une vitre transparente, rampe lumineuse en haut"""
    bx("Plancher", "A98660", "bois", x0 - 0.05, x1 + 0.05, y + prof - 0.15, y + prof, z0, z1)
    bx("Plancher", "A98660", "bois", x0, x1, y + 0.1, y + prof, z0 - 0.05, z0 + 0.18)
    bx("Lueur", GLOW, None, x0 + 0.4, x1 - 0.4, y + 0.55, y + 0.8, z1 - 0.18, z1 - 0.02)
    n = len(skis_col); w = x1 - x0
    for i, c in enumerate(skis_col):
        xx = x0 + 0.55 + i * 0.62
        bx("Skis", c, None, xx, xx + 0.26, y + prof - 0.42, y + prof - 0.3, z0 + 0.2, z1 - 0.55); bx("Skis", c, None, xx + 0.31, xx + 0.5, y + prof - 0.36, y + prof - 0.24, z0 + 0.2, z1 - 0.7)
    xs = x0 + 0.7 + n * 0.62
    if pulls and x1 - xs > 1.2:
        for k, zt in enumerate((z0 + 0.18, z0 + (z1 - z0) * 0.42, z0 + (z1 - z0) * 0.7)):
            if k: bx("Rack", OLD, "bois", xs, x1 - 0.2, y + 0.5, y + prof - 0.1, zt - 0.12, zt)
            m = max(1, int((x1 - xs - 0.2) / 0.95))
            for i in range(m):
                for j in range(2 + (i + k) % 2):
                    bx("Toile", ("8C3A30", "39506B", "C9BEA8")[(i + j + k) % 3], "toile", xs + 0.1 + i * 0.95, xs + 0.85 + i * 0.95, y + 0.6, y + prof - 0.2, zt + j * 0.2, zt + 0.17 + j * 0.2)
    bx("Vitre", "C4D2D8", None, x0, x1, y + 0.08, y + 0.14, z0, z1)
    f = 0.3
    bx("Cadre", cadre, "bois", x0 - f, x0 + 0.06, y - 0.16, y + 0.3, z0 - f, z1 + f); bx("Cadre", cadre, "bois", x1 - 0.06, x1 + f, y - 0.16, y + 0.3, z0 - f, z1 + f)
    bx("Cadre", cadre, "bois", x0, x1, y - 0.16, y + 0.3, z1 - 0.06, z1 + f); bx("Cadre", cadre, "bois", x0 - f - 0.1, x1 + f + 0.1, y - 0.4, y + 0.3, z0 - f, z0 + 0.04)
    for i in range(meneaux):
        xx = x0 + w * (i + 1) / (meneaux + 1); bx("Cadre", cadre, "bois", xx - 0.1, xx + 0.1, y - 0.08, y + 0.2, z0, z1)
    bx("Cadre", cadre, "bois", x0, x1, y - 0.06, y + 0.18, z1 - 1.35, z1 - 1.2)

def chem(x, y, z0, z1, w=1.8, d=None):
    d = d or w
    bx("Cheminee", PIERRE, "pierre", x - w / 2, x + w / 2, y - d / 2, y + d / 2, z0, z1 - 0.9)
    bx("Cheminee", PIERRE_D, "pierre", x - w / 2 - 0.22, x + w / 2 + 0.22, y - d / 2 - 0.22, y + d / 2 + 0.22, z1 - 1.0, z1 - 0.72, 0.05)
    for sx in (-1, 1):
        for sy in (-1, 1): bx("Cheminee", PIERRE_D, "pierre", *sorted((x + sx * (w / 2), x + sx * (w / 2 - 0.3))), *sorted((y + sy * (d / 2), y + sy * (d / 2 - 0.3))), z1 - 0.75, z1 - 0.3)
    bx("Cheminee", PIERRE_D, "pierre", x - w / 2 - 0.25, x + w / 2 + 0.25, y - d / 2 - 0.25, y + d / 2 + 0.25, z1 - 0.32, z1 - 0.14)
    snow_slab("Neige", (x, y, z1 - 0.2), (1, 0, 0), (0, 1, 0), w + 0.4, d + 0.4, thick=0.2, cell=0.9, sink=0.05, edge=0.6, lump=0.3)

def congere(x0, x1, y0, y1, cote, h=0.9, seed=1, pas=1.5):
    """neige accumulée au pied d'un mur ; cote = direction qui descend (ex. '-y')"""
    dx, dy = {"-y": (0, -1), "+y": (0, 1), "-x": (-1, 0), "+x": (1, 0)}[cote]
    nl = max(4, int((abs(x1 - x0) if dy else abs(y1 - y0)) / pas)); bm = bmesh.new(); rows = []
    prof = [(0.0, 1.0), (0.3, 0.72), (0.65, 0.3), (1.0, 0.0)]
    for i in range(nl + 1):
        t = i / nl; row = []
        for d, k in prof:
            px, py = (x0 + (x1 - x0) * t, (y1 if dy < 0 else y0) + dy * d * (y1 - y0)) if dy else ((x1 if dx < 0 else x0) + dx * d * (x1 - x0), y0 + (y1 - y0) * t)
            m = min(1.0, 4 * t + 0.02, 4 * (1 - t) + 0.02); zz = h * k * m * (0.8 + 0.45 * noise.noise(V((px * 0.45 + seed, py * 0.45, seed))))
            row.append(bm.verts.new((px, py, max(0.0, zz))))
        rows.append(row)
    for i in range(nl):
        for j in range(len(prof) - 1):
            f = bm.faces.new((rows[i][j], rows[i + 1][j], rows[i + 1][j + 1], rows[i][j + 1])); f.normal_update()
            if f.normal.z < 0: f.normal_flip()
    reg(bm, "Neige", "FAFAFA", "neige", 60, None, recalc=False)

def garde_corps(x0, x1, yf, yw, z, h=2.2, n=None):
    """garde-corps savoyard : planches ajourées, lisse et plancher"""
    n = n or int((x1 - x0) / 0.62); w = (x1 - x0) / n
    for i in range(n):
        a = x0 + w * i; e = 0.10
        pts = [(a + e, z), (a + w - e, z), (a + w - e, z + h * 0.38), (a + w - e - 0.11, z + h * 0.5), (a + w - e, z + h * 0.62), (a + w - e, z + h), (a + e, z + h), (a + e, z + h * 0.62), (a + e + 0.11, z + h * 0.5), (a + e, z + h * 0.38)]
        o = prism_y("Balustre", OLD, "bois", pts, yf, yf + 0.14, smooth=None)
        bm = bmesh.new(); bm.from_mesh(o.data); bm.normal_update(); bmesh.ops.delete(bm, geom=[f for f in bm.faces if abs(f.normal.y) < 0.9], context="FACES"); bm.to_mesh(o.data); bm.free()
    bx("Lisse", DARK, "bois", x0 - 0.1, x1 + 0.1, yf - 0.14, yf + 0.3, z + h, z + h + 0.22); bx("Lisse", DARK, "bois", x0, x1, yf + 0.1, yf + 0.3, z + 0.2, z + 0.42)
    for xx in (x0, x1):
        m = max(2, int((yw - yf) / 0.7))
        for i in range(m): bx("Balustre", OLD, "bois", xx - 0.07, xx + 0.07, yf + (yw - yf) * i / m + 0.12, yf + (yw - yf) * (i + 1) / m - 0.06, z, z + h)
        bx("Lisse", DARK, "bois", xx - 0.2, xx + 0.2, yf, yw, z + h, z + h + 0.22)

# ------------------------------------------------------------------------------------------------------------------ boutiques

def mur_facade(x0, x1, y, prof, z0, z1, trous, hexc, key="crepi", name="MursBas"):
    """mur de façade d'épaisseur `prof` percé de `trous` [(xa, xb, za, zb)] triés, sans recouvrement en x"""
    x = x0
    for xa, xb, za, zb in trous:
        if xa > x: bx(name, hexc, key, x, xa, y, y + prof, z0, z1)
        if za > z0: bx(name, hexc, key, xa, xb, y, y + prof, z0, za)
        if zb < z1: bx(name, hexc, key, xa, xb, y, y + prof, zb, z1)
        x = xb
    if x < x1: bx(name, hexc, key, x, x1, y, y + prof, z0, z1)

def boutique_a():
    reset(); X = 8.7; fy, by = -8.0, 10.2; fz, z1 = 0.9, 8.9; hw, ze, zr, t = 11.0, 9.7, 17.0, 0.6
    bx("Soubassement", PIERRE, "pierre", -X - 0.25, X + 0.25, fy - 0.2, by + 0.25, 0, fz, 0.06)
    bx("Soubassement", PIERRE, "pierre", -X - 0.12, X + 0.12, fy + 1.5, by + 0.12, fz, 2.4)
    v = (2.75, 7.7)
    mur_facade(-X, X, fy, 1.7, fz, z1, [(-v[1], -v[0], 2.5, 7.3), (-1.75, 1.75, fz, 7.4), (v[0], v[1], 2.5, 7.3)], ENDUIT)
    bx("MursBas", ENDUIT, "crepi", -X, X, fy + 1.7, by, fz, z1)
    for s in (-1, 1): bx("Soubassement", PIERRE, "pierre", *sorted((s * 2.3, s * (X + 0.12))), fy - 0.14, fy + 0.2, fz, 2.15)
    vitrine(-v[1], -v[0], fy, 2.5, 7.3, 1.5, ["A33A2E", "2F5F8F", "D8D4CA", "2B2D31"])
    vitrine(v[0], v[1], fy, 2.5, 7.3, 1.5, ["2F5F8F", "C98A2B", "A33A2E"])
    porte(0, fy + 0.8, fz, 3.3, 6.3, "4E3A2B"); bx("Marche", PIERRE, "pierre", -2.6, 2.6, fy - 2.2, fy + 0.6, 0, 0.45, 0.05); bx("Marche", PIERRE, "pierre", -2.1, 2.1, fy - 1.1, fy + 1.0, 0.4, 0.94, 0.05)
    # étage : bardage, sablière, pignon
    bx("MursHaut", "8F6B4A", "rondins", -X - 0.2, X + 0.2, fy - 0.2, by + 0.2, z1, 10.4)
    zi = lambda x: zr - (zr - ze) * abs(x) / hw - t
    prism_y("Pignon", "8F6B4A", "rondins", [(-X - 0.2, 10.4), (X + 0.2, 10.4), (X + 0.2, zi(X + 0.2)), (0, zi(0)), (-X - 0.2, zi(X + 0.2))], fy - 0.2, by + 0.2, smooth=30)
    bx("Linteau", DARK, "bois", -X - 0.45, X + 0.45, fy - 0.5, fy, z1 - 0.35, z1 + 0.3)
    for s in (-1, 1): bx("Poteau", OLD, "bois", *sorted((s * (X - 0.25), s * (X + 0.32))), fy - 0.36, fy + 0.4, z1 + 0.3, 10.3)
    y0, y1 = -10.8, 11.9
    toit_y("Toit", "6A5140", hw, y0, y1, ze, zr, t, seed=5); rives_y(hw, y0, ze, zr, t); pannes_y(hw, (y0 + 0.15, fy), ze, zr, t, 2); pannes_y(hw, (by, y1 - 0.15), ze, zr, t, 1)
    for s in (-1, 1): chevrons_y(fy, by, s * X, s * (hw - 0.25), zi(X) + 0.05, zi(hw - 0.25) + 0.05, 9)
    # store de toile, consoles, enseigne sans texte
    prism_x("Toile", "39503F", "toile", [(fy - 0.15, 8.55), (fy - 2.7, 7.5), (fy - 2.7, 7.05), (fy - 2.62, 7.05), (fy - 2.62, 7.4), (fy - 0.15, 8.4)], -8.3, 8.3, smooth=None)
    for x in (-8.1, -2.6, 2.6, 8.1): rod("Bras", "3A3D42", "metal", (x, fy, 6.5), (x, fy - 2.55, 7.35), 0.07, seg=6)
    snow_slab("Neige", (-3.2, fy - 1.3, 8.0), (1, 0, 0), (0, 0.925, 0.38), 6.4, 1.9, thick=0.26, seed=4, cell=0.9, sink=0.05, edge=0.35, lump=0.6)
    bx("Cadre", DARK, "bois", -5.2, 5.2, fy - 0.5, fy - 0.15, 9.45, 11.05, 0.05); bx("Enseigne", "2C4A3A", None, -4.9, 4.9, fy - 0.6, fy - 0.4, 9.7, 10.8)
    for x in (-3, 3):
        rod("Bras", "3A3D42", "metal", (x, fy - 0.3, 11.35), (x, fy - 1.3, 11.5), 0.05, seg=5); cyl("Bras", "3A3D42", "metal", (x, fy - 1.3, 11.35), 0.32, 0.3, seg=10, r2=0.1)
    fen(0, fy - 0.2, 13.2, 2.4, 2.5, volets="6B3A2C");
    for s in (-1, 1):
        for y in (-3.2, 5.2): fen(s * X, y, 5.6, 2.4, 3.2, face=s, axis="y", volets="6B3A2C")
    fen(-4.2, by, 5.6, 2.4, 3.0, face=1); fen(0, by + 0.2, 12.6, 2.4, 2.4, face=1)
    bx("Cadre", OLD, "bois", 2.0, 5.6, by, by + 0.3, fz, 7.7); bx("Porte", "6B4A32", "bois", 2.4, 5.2, by + 0.1, by + 0.42, fz, 7.3)
    chem(-4.6, 4.5, 12.6, 17.95, 1.9)
    congere(-X, X, by, 11.9, "+y", 1.0, 3); congere(X + 0.1, 10.9, -5.5, by, "+x", 1.1, 5); congere(-10.9, -X - 0.1, -6.5, by, "-x", 0.9, 8); congere(3.2, 9.4, -10.6, fy - 0.2, "-y", 0.55, 9)
    return "Boutique_A", (22, 18, 24)

def boutique_b():
    reset(); X = 8.6; fy, by = -7.6, 10.0; fz, z1 = 1.2, 9.2; hw, ze, zr, t = 11.0, 8.6, 16.9, 0.6; BAR = "6F5038"
    bx("Soubassement", "8C867E", "pierre", -X - 0.3, X + 0.3, fy - 0.3, by + 0.3, 0, fz, 0.06)
    # vitrine triple à droite, entrée à gauche sous le balcon
    mur_facade(-X, X, fy, 1.8, fz, z1, [(-6.6, -3.0, fz, 7.7), (-1.3, 7.6, 2.7, 7.6)], BAR, "rondins", "Murs")
    bx("Murs", BAR, "rondins", -X, X, fy + 1.8, by, fz, z1)
    bx("Soubassement", "8C867E", "pierre", -1.7, X + 0.12, fy - 0.2, fy + 0.3, fz, 2.4); bx("Soubassement", "8C867E", "pierre", -X - 0.12, -7.2, fy - 0.2, fy + 0.3, fz, 2.4)
    for s in (-1, 1): bx("Soubassement", "8C867E", "pierre", *sorted((s * X, s * (X + 0.2))), fy, by + 0.1, fz, 2.6)
    vitrine(-1.3, 7.6, fy, 2.7, 7.6, 1.6, ["2F5F8F", "D8D4CA", "A33A2E", "2B2D31", "C98A2B"], meneaux=2)
    porte(-4.8, fy + 0.9, fz, 3.4, 6.1, "2F4A5A"); bx("Marche", PIERRE, "pierre", -7.6, -2.2, fy - 2.4, fy + 0.6, 0, 0.6, 0.05); bx("Marche", PIERRE, "pierre", -7.0, -2.8, fy - 1.2, fy + 0.8, 0.55, 1.2, 0.05)
    zi = lambda x: zr - (zr - ze) * abs(x) / hw - t
    prism_y("Pignon", BAR, "rondins", [(-X, z1), (X, z1), (X, zi(X)), (0, zi(0)), (-X, zi(X))], fy, by, smooth=30)
    y0, y1 = -11.2, 11.8
    toit_y("Toit", "64666B", hw, y0, y1, ze, zr, t, seed=11); rives_y(hw, y0, ze, zr, t); pannes_y(hw, (y0 + 0.15, fy), ze, zr, t, 2, s=0.55); pannes_y(hw, (by, y1 - 0.15), ze, zr, t, 1)
    for s in (-1, 1): chevrons_y(fy, by, s * X, s * (hw - 0.25), zi(X) + 0.05, zi(hw - 0.25) + 0.05, 9)
    # balcon sur toute la façade du pignon, consoles, deux poteaux
    zb = 9.0; yb = fy - 2.7
    bx("Balcon", OLD, "bois", -7.4, 7.4, yb, fy, zb - 0.3, zb); garde_corps(-7.4, 7.4, yb, fy, zb, 1.9)
    for x in (-7.2, -2.4, 2.4, 7.2):
        bx("Chevrons", OLD, "bois", x - 0.2, x + 0.2, yb + 0.1, fy, zb - 0.75, zb - 0.28); prism_x("Contrefiche", OLD, "bois", [(fy, zb - 2.3), (fy, zb - 1.9), (yb + 0.9, zb - 0.72), (yb + 0.4, zb - 0.72)], x - 0.16, x + 0.16, smooth=30)
    coussin(-7.4, 7.4, yb - 0.1, yb + 0.26, zb + 2.08, zb + 2.3)
    # porte-fenêtre et fenêtres du pignon, enseigne sous le balcon
    fen(0, fy, 11.7, 2.8, 4.4, croix=(1, 2), appui=False); 
    for s in (-1, 1): fen(s * 4.4, fy, 11.4, 1.7, 2.1, neige_appui=False)
    bx("Cadre", DARK, "bois", -1.2, 7.5, yb - 0.3, yb - 0.06, zb - 0.95, zb + 0.35, 0.05); bx("Enseigne", "23374C", None, -0.95, 7.25, yb - 0.38, yb - 0.2, zb - 0.72, zb + 0.12)
    bx("Lueur", GLOW, None, -5.05, -4.55, fy - 0.75, fy - 0.3, 7.75, 8.3); bx("Lanterne", "3A3D42", "metal", -5.15, -4.45, fy - 0.85, fy + 0.0, 8.28, 8.4); bx("Lanterne", "3A3D42", "metal", -5.1, -4.5, fy - 0.8, fy - 0.25, 7.66, 7.76)
    for s in (-1, 1):
        for y in (-2.6, 5.4): fen(s * X, y, 5.8, 2.6, 3.0, face=s, axis="y", volets="3F5560")
    fen(3.8, by, 5.8, 2.4, 3.0, face=1); fen(-3.8, by, 5.8, 2.4, 3.0, face=1); fen(0, by, 11.8, 2.4, 2.4, face=1)
    # bûcher adossé et skis en appui à droite de la vitrine
    for r in range(4):
        for i in range(7): sans(rod("PileBois", "A07850", "bois", (X + 0.25, 0.6 + i * 0.62 + (r % 2) * 0.3, 0.35 + r * 0.54), (X + 1.75, 0.6 + i * 0.62 + (r % 2) * 0.3, 0.35 + r * 0.54), 0.3, seg=6), (-1, 0, 0))
    coussin(X + 0.2, X + 1.75, 0.2, 5.2, 2.42, 2.72)
    chem(4.4, 5.0, 11.9, 17.95, 2.0)
    congere(-X, X, by + 0.2, 12.0, "+y", 1.1, 13); congere(-11.0, -X - 0.2, -5.5, by, "-x", 1.2, 15); congere(X + 0.2, 11.0, -7.0, -0.2, "+x", 0.9, 17); congere(-1.0, 8.6, -10.3, fy - 0.2, "-y", 0.6, 19)
    return "Boutique_B", (22, 18, 24)

# ------------------------------------------------------------------------------------------------------------------ garderie

def garderie():
    reset(); X = 10.4; fy, by = -5.0, 10.4; yc = (fy + by) / 2; hd = (by - fy) / 2; fz, z1 = 1.0, 9.8; BOIS, SAUGE = "A57C52", "5E6E5C"
    ze, zr, t = 9.7, 18.0, 0.6; yo = hd + 2.4; zi = lambda y: zr - (zr - ze) * abs(y - yc) / yo - t
    bx("Soubassement", PIERRE, "pierre", -X - 0.3, X + 0.3, fy - 0.3, by + 0.3, 0, fz, 0.06)
    bx("MursBas", ENDUIT, "crepi", -X, X, fy, by, fz, 6.2); bx("MursHaut", BOIS, "rondins", -X - 0.2, X + 0.2, fy - 0.2, by + 0.2, 6.2, z1)
    bx("Linteau", DARK, "bois", -X - 0.4, X + 0.4, fy - 0.42, by + 0.42, 6.0, 6.4)
    prism_x("Pignon", BOIS, "rondins", [(fy - 0.2, z1), (by + 0.2, z1), (by + 0.2, zi(by + 0.2)), (yc, zi(yc)), (fy - 0.2, zi(fy - 0.2))], -X - 0.2, X + 0.2, smooth=30)
    x1 = 12.8; pts = [(yc - yo, ze), (yc, zr), (yc + yo, ze), (yc + yo, ze - t), (yc, zr - t), (yc - yo, ze - t)]
    prism_x("Toit", "6A5140", "bardeaux", pts, -x1, x1, smooth=30)
    a = math.atan2(zr - ze, yo); c, s_ = math.cos(a), math.sin(a)
    for sg in (-1, 1): snow_slab("Neige", (0, yc + sg * yo / 2, (ze + zr) / 2 + 0.05), (1, 0, 0), (0, -sg * c, s_), 2 * x1, math.hypot(yo, zr - ze) + 0.25, thick=0.9, seed=21 + sg, cell=2.2, sink=0.3, edge=0.55)
    rod("Faitage", DARK, "bois", (-x1 - 0.05, yc, zr + 0.05), (x1 + 0.05, yc, zr + 0.05), 0.24, seg=6)
    for sx in (-1, 1):  # planches de rive et pannes des pignons latéraux
        for sg in (-1, 1):
            q = [(yc, zr + 0.06), (yc + sg * yo, ze + 0.06), (yc + sg * yo, ze - t - 0.4), (yc, zr - t - 0.6)]
            prism_x("Linteau", DARK, "bois", q, *sorted((sx * x1, sx * (x1 + 0.2))), smooth=30)
        for y in (yc - 6, yc, yc + 6): z = zi(y) - 0.4; bx("Chevrons", OLD, "bois", *sorted((sx * X, sx * (x1 - 0.1))), y - 0.25, y + 0.25, z - 0.35, z + 0.3)
    chevrons_x(-X, X, fy, yc - yo + 0.25, zi(fy) + 0.05, zi(yc - yo + 0.25) + 0.05, 13); chevrons_x(-X, X, by, yc + yo - 0.25, zi(by) + 0.05, zi(yc + yo - 0.25) + 0.05, 13)
    # porche d'entrée à pignon : poteaux, contrefiches, ferme apparente, plancher
    py = -11.3; pw = 4.6; pe, pr = 7.6, 12.9
    toit_y("ToitAvance", "6A5140", pw + 1.2, py - 0.9, fy + 4.6, pe, pr, 0.5, seed=31, cell=1.6); rives_y(pw + 1.2, py - 0.9, pe, pr, 0.5, h=0.75)
    bx("Terrasse", "8A6A4A", "bois", -pw - 0.4, pw + 0.4, py - 0.3, fy, 0.0, fz, 0.04)
    for k, (d, z) in enumerate(((0.9, 0.62), (1.7, 0.3))): bx("Marche", PIERRE, "pierre", -2.6, 2.6, py - 0.3 - d + 0.0, py - 0.2, 0, z, 0.04)
    for s in (-1, 1):
        bx("Poteau", OLD, "bois", *sorted((s * (pw - 0.35), s * (pw + 0.25))), py, py + 0.6, fz, 7.4, 0.05)
        prism_y("Contrefiche", OLD, "bois", [(s * (pw - 0.3), 5.2), (s * (pw - 0.3), 5.75), (s * (pw - 2.0), 7.35), (s * (pw - 2.5), 7.35)][::s], py + 0.12, py + 0.48, smooth=30)
        bx("Linteau", DARK, "bois", *sorted((s * (pw - 0.3), s * (pw + 0.2))), py, fy, 7.3, 7.9)
        for i in range(8): y = py + 0.9 + i * 0.68; bx("Balustre", OLD, "bois", *sorted((s * (pw - 0.12), s * (pw + 0.04))), y, y + 0.42, fz + 0.1, 3.1)
        bx("Lisse", DARK, "bois", *sorted((s * (pw - 0.25), s * (pw + 0.17))), py + 0.5, fy, 3.1, 3.32)
    bx("Linteau", DARK, "bois", -pw - 0.4, pw + 0.4, py + 0.05, py + 0.55, 7.3, 7.9); bx("Chevrons", OLD, "bois", -0.25, 0.25, py + 0.1, py + 0.5, 7.9, 12.1)
    # motif découpé (flocon) sur la ferme du porche : enseigne sans texte
    for k in range(3):
        an = k * math.pi / 3; dx, dz = math.cos(an) * 1.15, math.sin(an) * 1.15; rod("Symbole", "E9E2D0", None, (-dx, py - 0.05, 9.75 - dz), (dx, py - 0.05, 9.75 + dz), 0.12, seg=6)
        for sg in (-1, 1):
            for da in (-0.5, 0.5): p = V((sg * dx * 0.55, py - 0.05, 9.75 + sg * dz * 0.55)); rod("Symbole", "E9E2D0", None, p, p + V((math.cos(an + da) * sg * 0.42, 0, math.sin(an + da) * sg * 0.42)), 0.08, seg=5)
    porte(-0.95, fy, fz, 3.0, 5.9, "4F5F52"); fen(2.6, fy, 4.1, 1.5, 4.0, croix=(0, 2), appui=False)
    bx("Lueur", GLOW, None, -0.3, 0.3, -8.6, -8.0, 7.4, 8.1); bx("Lanterne", "3A3D42", "metal", -0.4, 0.4, -8.7, -7.9, 8.08, 8.22); rod("Lanterne", "3A3D42", "metal", (0, -8.3, 8.2), (0, -8.3, 12.0), 0.05, seg=5)
    for s in (-1, 1):  # grandes fenêtres basses des salles de jeux, fenêtres de l'étage
        fen(s * 7.9, fy, 3.9, 3.4, 3.5, croix=(2, 1), volets=None)
        fen(s * 7.9, fy - 0.2, 8.0, 2.4, 1.9, volets=SAUGE)
        for y in (-0.9, 6.3): fen(s * X, y, 3.9, 3.0, 3.2, face=s, axis="y", croix=(1, 1), volets=SAUGE)
        fen(s * (X + 0.2), yc, 11.7, 3.0, 3.0, face=s, axis="y", croix=(1, 1), volets=SAUGE)
    for x in (-7, 0, 7): fen(x, by, 3.9, 3.0, 3.2, face=1, volets=SAUGE if x else None)
    chem(5.6, yc + 2.6, 14.2, 19.9, 2.0)
    # clôture basse à lattes, luges en bois appuyées
    for s in (-1, 1):
        xs = [s * (5.6 + i * 0.62) for i in range(12)]
        for i, x in enumerate(xs): prism_y("Piquet", "9A7A58", "bois", [(x - 0.17, 0), (x + 0.17, 0), (x + 0.17, 1.95), (x, 2.25), (x - 0.17, 1.95)], -12.3, -12.18, smooth=None)
        for z in (0.6, 1.55): bx("Piquet", "9A7A58", "bois", *sorted((s * 5.4, s * 12.6)), -12.18, -12.06, z, z + 0.24)
        for i in range(11): y = -11.9 + i * 0.62; prism_x("Piquet", "9A7A58", "bois", [(y - 0.17, 0), (y + 0.17, 0), (y + 0.17, 1.95), (y, 2.25), (y - 0.17, 1.95)], *sorted((s * 12.5, s * 12.62)), smooth=None)
        for z in (0.6, 1.55): bx("Piquet", "9A7A58", "bois", *sorted((s * 12.38, s * 12.5)), -12.1, fy, z, z + 0.24)
    for k, x in enumerate((-9.4, -7.8)):
        for d in (-0.42, 0.42): rod("Rack", "A8794A", "bois", (x + d, fy - 1.5, 0.1), (x + d, fy - 0.3, 3.3), 0.09, seg=6)
        for i in range(5): f = 0.2 + 0.15 * i; bx("Rack", "A8794A", "bois", x - 0.55, x + 0.55, fy - 1.5 + 1.2 * f - 0.1, fy - 1.5 + 1.2 * f + 0.04, 0.1 + 3.2 * f, 0.34 + 3.2 * f)
    congere(-X, X, by + 0.2, 12.9, "+y", 1.2, 23); congere(X + 0.2, 12.9, fy + 0.5, by, "+x", 1.0, 25); congere(-12.9, -X - 0.2, fy + 0.5, by, "-x", 1.1, 27); congere(5.4, 12.2, -8.6, fy - 0.2, "-y", 0.8, 29)
    return "Garderie", (26, 20, 26)

# ------------------------------------------------------------------------------------------------------------------ remisage des dameuses

def remisage():
    reset(); X = 20.4; fy, by = -11.6, 13.0; yc = (fy + by) / 2; fz, z1 = 1.6, 12.4; BAR = "7C5F45"; GR = "5C6A68"
    ze, zr, t = 12.6, 16.7, 0.45; yo = 14.4; zi = lambda y: zr - (zr - ze) * abs(y - yc) / yo - t
    portes = [(-19.0, -7.4), (-5.8, 5.8), (7.4, 19.0)]; hp = 10.2
    bx("Dalle", "A7A49C", "pierre", -21.6, 21.6, -14.9, fy + 0.5, 0, 0.35)
    mur_facade(-X, X, fy, 1.4, 0, z1, [(a, b, 0, hp) for a, b in portes], "B9B4AA", "crepi", "MursBas")
    bx("MursBas", "B9B4AA", "crepi", -X, X, fy + 1.4, by, 0, 4.6); bx("MursHaut", BAR, "rondins", -X - 0.15, X + 0.15, fy + 1.4, by + 0.15, 4.6, z1)
    bx("MursHaut", BAR, "rondins", -X - 0.15, X + 0.15, fy - 0.2, fy + 1.4, hp + 0.55, z1)
    for sx in (-1, 1): bx("MursHaut", BAR, "rondins", *sorted((sx * X, sx * (X + 0.15))), fy, fy + 1.4, 4.6, hp + 0.6)
    prism_x("Pignon", BAR, "rondins", [(fy - 0.2, z1), (by + 0.15, z1), (by + 0.15, zi(by + 0.15)), (yc, zi(yc)), (fy - 0.2, zi(fy - 0.2))], -X - 0.15, X + 0.15, smooth=30)
    # portes sectionnelles : panneaux nervurés, ligne de hublots, rails et joint
    for i, (a, b) in enumerate(portes):
        n = 6; h = hp / n; y = fy + 0.75
        for k in range(n):
            if k == 3:
                bx("Peint", GR, None, a, b, y, y + 0.2, k * h, (k + 1) * h); m = 5; w = (b - a) / m
                for j in range(m): bx("Fenetres", GLOW, None, a + j * w + 0.35, a + (j + 1) * w - 0.35, y - 0.1, y + 0.05, k * h + 0.35, (k + 1) * h - 0.3); bx("Joint", "26282B", "caoutchouc", a + j * w + 0.25, a + (j + 1) * w - 0.25, y - 0.05, y + 0.05, k * h + 0.25, (k + 1) * h - 0.2)
            else:
                prism_x("Peint", GR, None, [(y, k * h + 0.05), (y - 0.14, k * h + 0.16), (y - 0.14, k * h + h * 0.46), (y - 0.04, k * h + h * 0.5), (y - 0.14, k * h + h * 0.54), (y - 0.14, (k + 1) * h - 0.16), (y, (k + 1) * h - 0.05), (y + 0.2, (k + 1) * h - 0.05), (y + 0.2, k * h + 0.05)], a, b, smooth=None)
        for x, s in ((a, 1), (b, -1)): bx("Montant", ACIER, "metal", *sorted((x - s * 0.35, x + s * 0.22)), fy - 0.18, fy + 0.8, 0, hp)
        bx("Montant", ACIER, "metal", a - 0.35, b + 0.35, fy - 0.18, fy + 0.8, hp, hp + 0.35)
        bx("Joint", "26282B", "caoutchouc", a, b, y - 0.1, y + 0.1, 0.33, 0.5)
        for x in (a - 0.75, b + 0.75):  # bornes de protection
            if abs(x) < X: cyl("Barre", "C79A2B", None, (x, fy - 0.9, 1.7), 0.26, 3.0, seg=10); cyl("Barre", "2A2C30", None, (x, fy - 0.9, 2.35), 0.275, 0.4, seg=10)
        bx("Lanterne", "3A3D42", "metal", (a + b) / 2 - 0.7, (a + b) / 2 + 0.7, fy - 1.0, fy - 0.2, 11.55, 11.8); bx("Lueur", GLOW, None, (a + b) / 2 - 0.55, (a + b) / 2 + 0.55, fy - 0.9, fy - 0.35, 11.42, 11.56)
    # structure bois lamellé : poteaux et sablière
    for x in (-19.9, -6.6, 6.6, 19.9): bx("Poteau", OLD, "bois", x - 0.42, x + 0.42, fy - 0.45, fy + 0.1, 0.9, z1 - 0.1, 0.05); bx("Socle", PIERRE, "pierre", x - 0.6, x + 0.6, fy - 0.65, fy + 0.1, 0, 0.95, 0.05); prism_x("Contrefiche", OLD, "bois", [(fy - 0.4, 9.7), (fy - 0.4, 10.4), (fy - 1.9, 12.0), (fy - 2.4, 12.0)], x - 0.2, x + 0.2, smooth=30)
    # toit en bac acier : nervures debout, gouttière, faîtière, sorties d'air
    x1 = 21.9; prism_x("Toit", "6A5A50", "bardeaux", [(yc - yo, ze), (yc, zr), (yc + yo, ze), (yc + yo, ze - t), (yc, zr - t), (yc - yo, ze - t)], -x1, x1, smooth=30)
    a = math.atan2(zr - ze, yo); c, s_ = math.cos(a), math.sin(a)
    for sg in (-1, 1): snow_slab("Neige", (0, yc + sg * yo / 2, (ze + zr) / 2 + 0.05), (1, 0, 0), (0, -sg * c, s_), 2 * x1, math.hypot(yo, zr - ze) + 0.25, thick=1.0, seed=41 + sg, cell=3.0, sink=0.3, edge=0.55)
    prism_x("Tole", ACIER, "metal", [(yc - 0.8, zr - 0.18), (yc, zr + 0.16), (yc + 0.8, zr - 0.18), (yc, zr + 0.02)], -x1 - 0.05, x1 + 0.05, smooth=30)
    for sg in (-1, 1): y = yc + sg * (yo + 0.12); rod("Tole", ACIER, "metal", (-x1, y, ze - t - 0.05), (x1, y, ze - t - 0.05), 0.24, seg=8)
    for sx in (-1, 1):
        for sg in (-1, 1): rod("Tuyau", ACIER, "metal", (sx * (X + 0.4), yc + sg * (yo - 2.0), 0.3), (sx * (X + 0.4), yc + sg * (yo - 2.0), 12.2), 0.17, seg=7)
        for sg in (-1, 1): prism_x("Linteau", DARK, "bois", [(yc, zr + 0.04), (yc + sg * yo, ze + 0.04), (yc + sg * yo, ze - t - 0.45), (yc, zr - t - 0.5)], *sorted((sx * x1, sx * (x1 + 0.1))), smooth=30)
        for y in (yc - 9.5, yc - 4.7, yc, yc + 4.7, yc + 9.5): z = zi(y) - 0.4; bx("Chevrons", OLD, "bois", *sorted((sx * X, sx * (x1 - 0.1))), y - 0.25, y + 0.25, z - 0.4, z + 0.35)
    chevrons_x(-19.9, 19.9, fy, yc - yo + 0.3, zi(fy) + 0.05, zi(yc - yo + 0.3) + 0.05, 13); chevrons_x(-19.9, 19.9, by, yc + yo - 0.3, zi(by) + 0.05, zi(yc + yo - 0.3) + 0.05, 13)
    for x in (-11, 11): cyl("Tuyau", ACIER, "metal", (x, yc + 3.4, 16.5), 0.62, 2.4, seg=12); cyl("Tuyau", ACIER, "metal", (x, yc + 3.4, 17.82), 0.98, 0.36, seg=12, r2=0.35)
    # côtés : fenêtres hautes, porte de service, cuve ; arrière : bandeau de fenêtres
    for s in (-1, 1):
        for y in (-3.5, 2.5, 8.5): fen(s * (X + 0.15), y, 8.2, 3.6, 2.0, face=s, axis="y", croix=(2, 0))
    bx("Cadre", OLD, "bois", -X - 0.35, -X, -9.0, -5.2, 0, 7.4); bx("Porte", "5A4A3C", "bois", -X - 0.48, -X - 0.2, -8.6, -5.6, 0.2, 7.0)
    for x in (-13.5, -4.5, 4.5, 13.5): fen(x, by + 0.15, 8.2, 4.4, 2.0, face=1, croix=(2, 0))
    congere(-X, X, by + 0.2, 14.9, "+y", 1.8, 43); congere(X + 0.2, 21.9, -8.5, by, "+x", 1.6, 45); congere(-21.9, -X - 0.2, -4.6, by, "-x", 1.5, 47)
    return "Remisage_Dameuses", (44, 18, 30)

# ------------------------------------------------------------------------------------------------------------------ peau du salon VIP

def salon_vip():
    """Peau extérieure seulement : murs du salon (VillageBuilder.buildLounge) = 60 x 44 studs, 30 de haut, 2 d'épaisseur. Rien sous le
    toit entre les murs (|x| < 30, |y| < 22, z < 30). Percements laissés libres : porte |x| < 4, z < 11 ; baie du fond |x| < 26, 8 < z < 24."""
    reset(); X, Y, H = 30.0, 22.0, 30.0; e = 0.55; BAR, PI, LAU = "6B4C35", "9A938A", "5F6166"
    hw, zr, t = 34.4, 44.4, 1.0; pente = 0.40; ze = zr - pente * hw; y1 = 26.0; zi = lambda x: zr - pente * abs(x) - t - 0.35  # sous-face de la volige
    # --- façade : socle de pierre percé de la porte, bardage au-dessus
    def paroi_y(s, trous, z0, z1, name, hexc, key, ep):
        y0, y2 = sorted((s * Y, s * (Y + ep))); x = -X
        for xa, xb, za, zb in trous:
            bx(name, hexc, key, x, xa, y0, y2, z0, z1)
            if za > z0: bx(name, hexc, key, xa, xb, y0, y2, z0, za)
            if zb < z1: bx(name, hexc, key, xa, xb, y0, y2, zb, z1)
            x = xb
        bx(name, hexc, key, x, X, y0, y2, z0, z1)
    paroi_y(-1, [(-4.0, 4.0, 0, 11.0)], 0, 12.2, "Soubassement", PI, "pierre", 0.8); paroi_y(-1, [], 12.2, H, "MursHaut", BAR, "rondins", e)
    bx("Soubassement", PI, "pierre", -X, X, Y, Y + 0.8, 0, 7.6)
    paroi_y(1, [(-26.0, 26.0, 7.6, 24.0)], 7.6, H, "MursHaut", BAR, "rondins", e)
    for s in (-1, 1):
        bx("Soubassement", PI, "pierre", *sorted((s * X, s * (X + 0.8))), -Y - 0.8, Y + 0.8, 0, 9.4); bx("MursHaut", BAR, "rondins", *sorted((s * X, s * (X + e))), -Y - e, Y + e, 9.4, zi(X + e) + 0.1)
        bx("Linteau", DARK, "bois", *sorted((s * X, s * (X + 1.0))), -Y - 1.0, Y + 1.0, 9.2, 9.8)
    bx("Linteau", DARK, "bois", -X - 1.0, X + 1.0, -Y - 1.05, -Y, 12.0, 12.6)
    for sx in (-1, 1):
        for sy in (-1, 1): bx("Poteau", OLD, "bois", *sorted((sx * (X - 0.5), sx * (X + 0.85))), *sorted((sy * (Y - 0.0), sy * (Y + 0.85))), 12.6 if sy < 0 else 9.8, H)
    # --- pignons (au-dessus des murs) et charpente apparente
    for s in (-1, 1):
        y0, y2 = sorted((s * (Y - 0.6), s * (Y + e))); prism_y("Pignon", BAR, "rondins", [(-X, H), (X, H), (X, zi(X)), (0, zi(0)), (-X, zi(X))], y0, y2, smooth=30)
        ys = s * (y1 - 0.9)  # ferme décorative sous le débord
        y0, y2 = sorted((ys, ys - s * 0.6))
        bx("Linteau", DARK, "bois", -15.2, 15.2, y0, y2, 36.3, 37.1); bx("Linteau", DARK, "bois", -0.4, 0.4, y0, y2, 37.0, 42.6)
        for sg in (-1, 1): prism_y("Contrefiche", OLD, "bois", [(sg * 0.3, 37.4), (sg * 0.3, 38.4), (sg * 6.4, 40.5), (sg * 7.6, 40.0)][::sg], y0 + 0.08, y2 - 0.08, smooth=30)
        for x in (-29.4, -19.6, -9.8, 0, 9.8, 19.6, 29.4): z = zi(x) - (0.0 if x == 0 else 0.2); bx("Chevrons", OLD, "bois", x - 0.42, x + 0.42, *sorted((s * Y, s * (y1 - 0.2))), z - 1.15, z)
    # --- toit : lauzes, sous-face en volige (visible de l'intérieur : plafond cathédrale), rives
    toit_y("Toit", LAU, hw, -y1, y1, ze, zr, t, neige_ep=1.1, seed=51, cell=6.0, deb=0.1)
    for sg in (-1, 1): prism_y("Plancher", "9A7652", "bois", [(0, zr - t), (sg * (hw - 0.15), ze - t + 0.06), (sg * (hw - 0.15), ze - t - 0.29), (0, zr - t - 0.35)][::sg], -y1 + 0.1, y1 - 0.1, smooth=30)
    for s in (-1, 1): rives_y(hw, s * y1 + (0 if s < 0 else 0.3), ze, zr, t, h=1.3, ep=0.3)
    for s in (-1, 1): chevrons_y(-Y, Y, s * (X + 0.3), s * (hw - 0.3), zi(X + 0.3) + 0.05, zi(hw - 0.3) + 0.05, 13, 0.5, 0.7); rod("Tole", ACIER, "metal", (s * (hw + 0.2), -y1, ze - t + 0.05), (s * (hw + 0.2), y1, ze - t + 0.05), 0.3, seg=8)
    # --- porte : encadrement hors du passage, lanternes, porche de poteaux
    fy = -Y - 0.8
    for s in (-1, 1):
        bx("Cadre", OLD, "bois", *sorted((s * 4.0, s * 4.9)), fy - 0.35, fy + 0.3, 1.0, 11.0)
        bx("Colonne", PI, "pierre", *sorted((s * 8.6, s * 10.2)), -Y - 4.0, -Y - 2.4, 0, 3.6, 0.08)
        bx("Poteau", OLD, "bois", *sorted((s * 8.9, s * 9.9)), -Y - 3.7, -Y - 2.7, 3.6, 12.9, 0.06)
        prism_y("Contrefiche", OLD, "bois", [(s * 8.9, 9.6), (s * 8.9, 10.5), (s * 6.6, 12.8), (s * 5.7, 12.8)][::-s], -Y - 3.4, -Y - 3.0, smooth=30)
        bx("Lueur", GLOW, None, *sorted((s * 5.7, s * 6.3)), fy - 0.8, fy - 0.2, 7.6, 8.7); bx("Lanterne", "3A3D42", "metal", *sorted((s * 5.6, s * 6.4)), fy - 0.9, fy + 0.0, 8.7, 8.9); bx("Lanterne", "3A3D42", "metal", *sorted((s * 5.6, s * 6.4)), fy - 0.9, fy - 0.1, 7.45, 7.6)
    bx("Cadre", OLD, "bois", -5.3, 5.3, fy - 0.45, fy + 0.3, 11.0, 11.9)
    # --- balcon du premier étage (au-dessus de la porte), garde-corps ajouré
    zb = 13.6; yb = -Y - 3.9
    bx("Balcon", OLD, "bois", -23.0, 23.0, yb, -Y, zb - 0.4, zb); garde_corps(-23.0, 23.0, yb, -Y - e, zb, 2.6, n=38)
    for x in (-22.4, -16, -9.4, -3.2, 3.2, 9.4, 16, 22.4): bx("Chevrons", OLD, "bois", x - 0.3, x + 0.3, yb + 0.1, -Y, zb - 1.1, zb - 0.38)
    for x in (-22.4, -16, 16, 22.4): prism_x("Contrefiche", OLD, "bois", [(-Y - 0.7, zb - 4.0), (-Y - 0.7, zb - 3.3), (yb + 1.2, zb - 1.05), (yb + 0.6, zb - 1.05)], x - 0.22, x + 0.22, smooth=30)
    for a, b in ((-23, -13.5), (-9, 4), (8, 22)): coussin(a, b, yb - 0.16, yb + 0.32, zb + 2.78, zb + 3.08)
    # --- baies de façade (murs pleins à l'intérieur) : rez-de-chaussée, étage, pignon vitré
    for x in (-23.5, -14.8, 14.8, 23.5): fen(x, fy, 6.4, 3.8, 5.0, croix=(1, 2), cadre=OLD)
    for x in (-18.5, -7.6, 7.6, 18.5): fen(x, -Y - e, 17.6, 4.4, 7.4, croix=(1, 2), appui=False, volets="7A3A2C" if abs(x) > 10 else None)
    fen(0, -Y - e, 17.6, 5.4, 7.4, croix=(2, 2), appui=False)
    for x in (-18.5, -9.2, 0, 9.2, 18.5): fen(x, -Y - e, 26.6, 3.4, 3.8, volets="7A3A2C")
    for s in (-1, 1):  # vitrage triangulaire du pignon, suit la pente
        for a, b in ((0.35, 3.6), (4.1, 7.4)):
            q = [(s * a, 32.2), (s * b, 32.2), (s * b, 35.9), (s * a, 35.9)]
            prism_y("Fenetres", GLOW, None, q[::s], -Y - e - 0.1, -Y - e, smooth=None)
            bx("Cadre", OLD, "bois", *sorted((s * (a - 0.35), s * a)), -Y - e - 0.35, -Y - e, 31.9, 36.2); bx("Cadre", OLD, "bois", *sorted((s * b, s * (b + 0.35))), -Y - e - 0.35, -Y - e, 31.9, 36.2); bx("Cadre", OLD, "bois", *sorted((s * a, s * b)), -Y - e - 0.35, -Y - e, 31.85, 32.2); bx("Cadre", OLD, "bois", *sorted((s * a, s * b)), -Y - e - 0.35, -Y - e, 35.9, 36.25)
    # --- côtés : fenêtres 6 x 6 alignées sur celles de l'intérieur (y = -10 et 10, z = 14), petites baies à l'étage
    for s in (-1, 1):
        for y in (-10, 10): fen(s * (X + e), y, 14.0, 6.0, 6.0, face=s, axis="y", croix=(2, 1), volets="7A3A2C")
        for y in (-13.5, 0, 13.5): fen(s * (X + e), y, 24.0, 3.2, 3.8, face=s, axis="y")
        congere(*((X + 0.8, hw) if s > 0 else (-hw, -X - 0.8)), -Y, Y, "+x" if s > 0 else "-x", 2.0, 60 + s, 2.6)
    # --- fond : encadrement et meneaux fins de la baie panoramique, neige au pied
    yb2 = Y + 0.8
    for s in (-1, 1): bx("Cadre", OLD, "bois", *sorted((s * 26.0, s * 27.0)), Y, yb2 + 0.2, 7.6, 24.8)
    bx("Cadre", OLD, "bois", -27.0, 27.0, Y, yb2 + 0.2, 24.0, 25.0); bx("Appui", OLD, "bois", -27.2, 27.2, Y, yb2 + 0.8, 7.5, 8.0)
    for x in (-13, 0, 13): bx("Croisillon", OLD, "bois", x - 0.2, x + 0.2, Y - 0.4, Y + 0.3, 8.0, 24.0)
    for x in (-16, 0, 16): fen(x, Y + e, 32.6 if x == 0 else 27.6, 3.4, 3.2 if x == 0 else 2.6, face=1, neige_appui=False)
    congere(-X, X, Y + 0.8, y1 - 0.1, "+y", 2.2, 71, 2.6); congere(11.5, 29.5, -y1 + 0.1, -Y - 0.8, "-y", 1.2, 73); congere(-29.5, -11.5, -y1 + 0.1, -Y - 0.8, "-y", 1.4, 75)
    # --- cheminée au-dessus du foyer intérieur (x = 26, y = 2), sortie de toit ; souche décorative symétrique
    chem(26.0, 2.0, 33.4, 46.0, 4.2, 5.0); chem(-14.0, 6.0, 38.3, 47.4, 3.0)
    return "Salon_VIP", None

# ------------------------------------------------------------------------------------------------------------------ gare des remontées

def gare():
    """Abri de gare traversant (tapis, téléskis, télésièges), bas et haut. Ligne le long de Y (+Y = amont). Porteurs montants à x = 0,
    retour à x = +8 : tout est porté par une potence côté -X, passage libre pour x > -6 sous z = 10. Roue centrée entre les deux voies.
    Les 3 studs du bas sont enterrés (DecorFit.STATION_DEPTH) : niveau de la neige à z = 3 dans le FBX."""
    reset(); AC, AC_D, BOIS = "6E747A", "4A4F55", "8A6240"; xp = -7.5
    bx("Quai", "A7A49C", "pierre", -7.0, 7.0, -7.0, 7.0, -3.0, 1.0, 0.05); bx("Tapis", "2B2D30", "caoutchouc", -2.6, 2.6, -6.6, 6.6, 0.98, 1.05)
    for s in (-1, 1): bx("Peint", "C79A2B", None, -6.9, 6.9, *sorted((s * 6.95, s * 6.6)), 0.99, 1.03)
    # potence : poteaux en H, consoles effilées, longerons en lamellé
    for y in (-8.2, 8.2):
        bx("Beton", "9C998F", "pierre", xp - 1.1, xp + 1.1, y - 1.1, y + 1.1, -3.0, 0.9, 0.06)
        for d in (-0.42, 0.42): bx("Montant", AC, "metal", xp + d - 0.08, xp + d + 0.08, y - 0.42, y + 0.42, 0.9, 11.4)
        bx("Montant", AC, "metal", xp - 0.4, xp + 0.4, y - 0.06, y + 0.06, 0.9, 11.4); bx("Platine", AC_D, "metal", xp - 0.75, xp + 0.75, y - 0.75, y + 0.75, 0.88, 1.02)
        for a in (-0.55, 0.55):
            for b in (-0.55, 0.55): cyl("Boulon", AC_D, "metal", (xp + a, y + b, 1.1), 0.1, 0.2, seg=6)
        prism_y("Bras", AC, "metal", [(-8.3, 10.35), (-6.2, 10.35), (8.4, 11.15), (8.4, 11.55), (-8.3, 11.55)], y - 0.07, y + 0.07, smooth=30)
        for za, zb in ((11.5, 11.64),): bx("Bras", AC, "metal", -8.4, 8.5, y - 0.4, y + 0.4, za, zb)
        prism_y("Bras", AC, "metal", [(-8.4, 10.25), (-6.2, 10.25), (8.45, 11.05), (8.45, 11.17), (-6.2, 10.37), (-8.4, 10.37)], y - 0.38, y + 0.38, smooth=30)
        prism_y("Bras", AC, "metal", [(xp + 0.4, 8.3), (-6.15, 10.3), (xp + 0.4, 10.3)], y - 0.06, y + 0.06, smooth=30)
        for x in (-4.6, -1.8, 1.0, 3.8, 6.6): bx("Bras", AC, "metal", x - 0.05, x + 0.05, y - 0.36, y + 0.36, 10.4 + (x + 6.2) * 0.0548, 11.55)
    # toit bas à deux pans, faîtage dans l'axe : chevrons apparents, volige, tôle, neige, planches de rive
    hw, ze, zr, t, y1 = 8.85, 12.35, 13.75, 0.22, 10.75; zi = lambda x: zr - (zr - ze) * abs(x) / hw - t - 0.16
    toit_y("Toit", "4C5158", hw, -y1, y1, ze, zr, t, neige_ep=0.7, seed=81, cell=2.4, deb=0.1)
    for sg in (-1, 1):
        prism_y("Plancher", BOIS, "bois", [(0, zr - t), (sg * hw, ze - t), (sg * hw, ze - t - 0.16), (0, zr - t - 0.16)][::sg], -y1 + 0.05, y1 - 0.05, smooth=30)
        rod("Tole", AC, "metal", (sg * (hw + 0.0), -y1, ze - t), (sg * (hw + 0.0), y1, ze - t), 0.14, seg=8)
        for s in (-1, 1): prism_y("Linteau", DARK, "bois", [(0, zr + 0.05), (sg * hw, ze + 0.05), (sg * hw, ze - 0.62), (0, zr - 0.62)][::sg], *sorted((s * y1, s * (y1 + 0.2))), smooth=30)
        for i in range(9): y = -10.0 + i * 2.5; prism_y("Chevrons", BOIS, "bois", [(0, zi(0)), (sg * (hw - 0.2), zi(hw - 0.2)), (sg * (hw - 0.2), zi(hw - 0.2) - 0.34), (0, zi(0) - 0.34)][::sg], y - 0.13, y + 0.13, smooth=30)
    for x in (-7.5, 0.0, 7.6): zz = zi(x) - 0.34; bx("Chevrons", BOIS, "bois", x - 0.25, x + 0.25, -10.4, 10.4, max(11.64, zz - 0.72), zz + 0.02)
    # roue de renvoi horizontale entre les deux voies (x = 4), rayons, moyeu, bandage, axe et motoréducteur
    lathe("Roue", AC, "metal", [(3.45, 10.36), (3.85, 10.36), (3.96, 10.42), (3.88, 10.56), (3.96, 10.7), (3.85, 10.76), (3.45, 10.76), (3.45, 10.36)], seg=32, loc=(4.0, 0, 0)); lathe("Joint", "26282B", "caoutchouc", [(3.86, 10.47), (3.93, 10.56), (3.86, 10.65)], seg=32, loc=(4.0, 0, 0))
    for k in range(8): a = k * math.pi / 4 + 0.2; rod("Rayons", AC_D, "metal", (4.0 + 0.5 * math.cos(a), 0.5 * math.sin(a), 10.56), (4.0 + 3.5 * math.cos(a), 3.5 * math.sin(a), 10.56), 0.11, seg=6)
    cyl("Moyeu", AC_D, "metal", (4.0, 0, 10.6), 0.62, 0.56, seg=14); cyl("Axe", AC, "metal", (4.0, 0, 11.3), 0.26, 1.2, seg=10); bx("Traverse", AC, "metal", 3.7, 4.3, -8.2, 8.2, 11.62, 11.98); cyl("Capot", "50606A", None, (4.0, 0, 11.35), 0.95, 0.5, seg=14); bx("Capot", "50606A", None, 2.2, 3.2, -0.5, 0.5, 11.1, 11.62, 0.06)
    for y in (-6.4, -5.6, 5.6, 6.4): cyl("Galet", "2A2C2F", "caoutchouc", (-0.42, y, 10.75), 0.3, 0.3, seg=12, rot=(0, math.pi / 2, 0))
    for y in (-6.0, 6.0): bx("Balancier", AC, "metal", -0.72, -0.58, y - 0.85, y + 0.85, 10.62, 10.92); bx("Balancier", AC, "metal", -0.72, -0.58, y - 0.1, y + 0.1, 10.9, 12.0)
    # cabine d'opérateur vitrée, à gauche de la montée
    x0, x1, yc = -8.9, -6.15, 3.3; bx("Beton", "9C998F", "pierre", x0, x1, -yc, yc, -3.0, 0.5)
    bx("MursBas", BOIS, "rondins", x0 + 0.05, x0 + 0.25, -yc + 0.05, yc - 0.05, 0.5, 3.9); bx("MursBas", BOIS, "rondins", x1 - 0.25, x1 - 0.05, -yc + 0.05, yc - 0.05, 0.5, 3.9); bx("MursBas", BOIS, "rondins", x0 + 0.25, x1 - 0.25, yc - 0.25, yc - 0.05, 0.5, 3.9)
    bx("Plancher", BOIS, "bois", x0 + 0.2, x1 - 0.2, -yc + 0.1, yc - 0.2, 0.5, 0.8)
    for x in (x0 + 0.2, x1 - 0.2):
        for y in (-yc + 0.2, -1.05, 1.15, yc - 0.2): bx("Poteau", OLD, "bois", x - 0.17, x + 0.17, y - 0.17, y + 0.17, 0.5, 7.7)
        bx("Vitre", "B9CCD4", None, x - 0.03, x + 0.03, -yc + 0.3, yc - 0.3, 3.95, 7.5); bx("Appui", OLD, "bois", x - 0.24, x + 0.24, -yc, yc, 3.82, 4.0); bx("Cadre", OLD, "bois", x - 0.2, x + 0.2, -yc, yc, 7.45, 7.75)
    bx("Vitre", "B9CCD4", None, x0 + 0.3, x1 - 0.3, yc - 0.2, yc - 0.14, 3.95, 7.5); bx("Appui", OLD, "bois", x0 + 0.44, x1 - 0.44, yc - 0.4, yc, 3.82, 4.0)
    for y in (-yc + 0.2, yc - 0.2): bx("Cadre", OLD, "bois", x0 + 0.4, x1 - 0.4, y - 0.2, y + 0.2, 7.45, 7.75)
    bx("Porte", "5B4634", "bois", x0 + 0.38, x1 - 0.38, -yc + 0.12, -yc + 0.26, 0.55, 3.95); bx("Vitre", "B9CCD4", None, x0 + 0.5, x1 - 0.5, -yc + 0.16, -yc + 0.22, 3.95, 7.4); rod("Poignee", "B8A98C", "metal", (x1 - 0.55, -yc + 0.02, 3.2), (x1 - 0.55, -yc + 0.02, 3.8), 0.06, seg=6)
    prism_y("ToitAppentis", "4C5158", "bardeaux", [(x0 - 0.08, 7.75), (x1 + 0.12, 7.75), (x1 + 0.12, 8.2), (x0 - 0.08, 7.95)], -yc - 0.35, yc + 0.35, smooth=30); coussin(x0 + 0.0, x1 - 0.2, -yc - 0.1, yc + 0.2, 7.98, 8.5, 0.3)
    bx("Boitier", "3A3D42", "metal", x1 - 1.1, x1 - 0.42, -0.9, 1.4, 0.8, 3.7, 0.05); prism_y("Boitier", "3A3D42", "metal", [(x1 - 1.25, 3.7), (x1 - 0.42, 3.7), (x1 - 0.42, 4.35), (x1 - 0.55, 4.35)], -0.9, 1.4, smooth=30); cyl("Assise", "2A2C30", "toile", (x0 + 0.95, 0.3, 2.5), 0.55, 0.22, seg=12); rod("Pied", AC, "metal", (x0 + 0.95, 0.3, 0.8), (x0 + 0.95, 0.3, 2.4), 0.09, seg=6)
    # garde-corps côté cabine, éclairage sous le longeron, feu, neige au pied
    for s in (-1, 1):
        for i in range(3): y = s * (4.2 + i * 1.35); rod("Garde-corps", AC, "metal", (-6.6, y, 0.95), (-6.6, y, 3.6), 0.09, seg=6)
        for z in (2.3, 3.6): rod("Garde-corps", AC, "metal", (-6.6, s * 4.2, z), (-6.6, s * 6.9, z), 0.08, seg=6)
    bx("Lanterne", "3A3D42", "metal", -4.4, -4.0, -2.6, 2.6, 10.9, 11.08); bx("Lueur", GLOW, None, -4.34, -4.06, -2.4, 2.4, 10.8, 10.92)
    for y in (-2.0, 2.0): rod("Lanterne", "3A3D42", "metal", (-4.2, y, 11.05), (-4.2, y, zi(4.2)), 0.04, seg=5)
    congere(-8.95, -6.3, 3.5, 6.9, "+y", 1.1, 83)
    return "Gare_Remontee", (18, 17, 22)

MODELES = {"Gare_Remontee": gare, "Boutique_A": boutique_a, "Boutique_B": boutique_b, "Garderie": garderie, "Remisage_Dameuses": remisage, "Salon_VIP": salon_vip}

LIMITE = {}  # triangles au plus par modèle, défaut 5 955 (make_gare_haute.py : 4 950)

def construire(nom):
    name, dims = MODELES[nom]()
    prune()
    for o in PARTS: o["smooth"] = 60 if o["pname"] == "Neige" else 35  # un seul lissage par matière : une pièce par (nom, teinte)
    objs = finalize(dims, center=dims is not None); n, tris, d, lo, hi = stats()
    if "--detail" in sys.argv:
        for o in sorted(objs, key=lambda o: o.name): print("  ", o.name, sum(len(p.vertices) - 2 for p in o.data.polygons))
    print(name, "brut :", n, "pièces", tris, "triangles", flush=True)
    if dims is None: assert max(abs(lo.x + hi.x), abs(lo.y + hi.y)) < 0.4 and abs(lo.z) < 1e-3, (tuple(lo), tuple(hi))
    lim = [max(abs(lo.x), hi.x), max(abs(lo.y), hi.y)]
    bpy.ops.object.select_all(action="SELECT"); brut = BRUT / f"{name}.fbx"
    bpy.ops.export_scene.fbx(filepath=str(brut), use_selection=True, apply_unit_scale=True, mesh_smooth_type="FACE", add_leaf_bones=False, bake_anim=False)
    # la neige retouchée ne sort jamais de l'emprise : le centre de la boîte (pivot Roblox) reste sur l'origine
    brut_mesh = neige.vers_mesh
    def borne(nm, verts, faces): return brut_mesh(nm, [(min(max(v[0], -lim[0]), lim[0]), min(max(v[1], -lim[1]), lim[1]), v[2]) for v in verts], faces)
    neige.vers_mesh = borne; neige.TRIS_PLUS = min(600, LIMITE.get(nom, 5955) - tris)
    try: ok = neige.retoucher(brut, FINAL)
    finally: neige.vers_mesh = brut_mesh
    assert ok, name
    pieces, a, b, tf = neige.mesurer(neige.importer(FINAL / f"{name}.fbx"))
    print(f"{name}: brut {n} pièces {tris} tris -> {len(pieces)} pièces, {tf} triangles, boîte ({b[0]-a[0]:.2f}, {b[2]-a[2]:.2f}, {b[1]-a[1]:.2f}) centre ({(a[0]+b[0])/2:.2f}, {(a[1]+b[1])/2:.2f}) sol {a[2]:.3f}", flush=True)
    assert len(pieces) <= 40 and tf < LIMITE.get(nom, 5955) + 45, (name, len(pieces), tf)

# Volumes que le modèle ne doit jamais traverser : (nom, x0, x1, y0, y1, z0, z1), pièces tolérées
LIBRES = {
    "Salon_VIP": [("intérieur", -29.95, 29.95, -21.95, 21.95, 0.01, 29.95, ("Croisillon",)), ("porte", -3.98, 3.98, -26.3, -21.9, 0.01, 10.98, ()), ("baie du fond", -25.98, 25.98, 21.9, 26.3, 8.02, 23.98, ("Croisillon",))],
    "Gare_Remontee": [("passage des sièges", -6.0, 9.5, -11.0, 11.0, 4.1, 13.05, ())],
}

def controler(nom):
    from mathutils.bvhtree import BVHTree
    objs = neige.importer(FINAL / f"{nom}.fbx")
    for libelle, x0, x1, y0, y1, z0, z1, tolere in LIBRES.get(nom, []):
        c = [(x, y, z) for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)]
        # faces de la boîte et tranches intérieures : une pièce entièrement contenue est vue aussi
        dedans = lambda p: x0 < p[0] < x1 and y0 < p[1] < y1 and z0 < p[2] < z1
        boite = BVHTree.FromPolygons(c, [(0, 1, 3, 2), (4, 5, 7, 6), (0, 1, 5, 4), (2, 3, 7, 6), (0, 2, 6, 4), (1, 3, 7, 5)])
        for o in objs:
            co = [tuple(v) for v in neige.sommets_monde(o)]; bvh = BVHTree.FromPolygons(co, [tuple(p.vertices) for p in o.data.polygons])
            gene = any(dedans(p) for p in co) or bool(bvh.overlap(boite))
            assert not gene or o.name.split("__")[0] in tolere, (nom, libelle, o.name)
        print(f"   {nom} : {libelle} libre", flush=True)

DECOR = {}  # nom -> fonction(scène, sol) : relief réel et objets voisins ajoutés au rendu, hors cadrage
VUES = {}  # vues supplémentaires : nom -> (azimut, élévation)
POSES = {}  # ou caméra libre : nom -> (position, cible, focale)

def rendre(nom, dossier, vues):
    """rendu Cycles 3/4 avec les matériaux PBR du jeu (apercu_realisme, vrai DecorMaterials) ; THREADS fils au plus"""
    import apercu_realisme as ap
    from mathutils import Vector
    sc, cam, sol = ap.setup_scene(int(os.environ.get("SAMPLES", "40"))); sc.render.threads = int(os.environ.get("THREADS", "2")); avant = set(sc.objects)
    bpy.ops.import_scene.fbx(filepath=str(FINAL / f"{nom}.fbx")); objs = [o for o in sc.objects if o not in avant and o.type == "MESH"]
    parts = {o: ap.game_part_name(o.name) for o in objs}; looks, var = ap.resolve_all(sorted({(nom, p) for p in parts.values()}))
    for o in objs:
        lk = looks[(nom, parts[o])]
        if lk is None and not parts[o].startswith("Lueur"): print("   NON RÉSOLUE", parts[o])
        o.data.materials.clear(); o.data.materials.append(ap.mat_after(lk, ap.name_color(parts[o]), var))
    pts = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]; flat = [x for p in pts for x in p]
    if nom in DECOR: DECOR[nom](sc, sol)
    for k in vues:
        az, el = {"avant": (-34, 11), "arriere": (146, 14), "porte": (0, 3), "dessous": (28, -6), "dedans": (180, 4), **VUES}.get(k, (0, 0)); a, e = math.radians(az), math.radians(el)
        vue = Vector((-math.sin(a) * math.cos(e), math.cos(a) * math.cos(e), -math.sin(e))); cam.rotation_euler = (-vue).to_track_quat("Z", "Y").to_euler()
        sc.render.resolution_x, sc.render.resolution_y = 1100, 800; bpy.context.view_layer.update()
        if k == "dedans":  # depuis l'intérieur du salon, vers le toit et la façade
            cam.location = (0, 15, 6); cam.rotation_euler = Vector((0, 1, -0.75)).to_track_quat("Z", "Y").to_euler(); cam.data.lens = 18
        elif k in POSES: cam.location, cam.rotation_euler, cam.data.lens = POSES[k][0], (Vector(POSES[k][1]) - Vector(POSES[k][0])).to_track_quat("-Z", "Y").to_euler(), POSES[k][2]
        else: cam.location = Vector(cam.camera_fit_coords(bpy.context.evaluated_depsgraph_get(), flat)[0]) - vue * 2
        sc.render.filepath = os.path.join(dossier, nom + ("" if k == "avant" else "_" + k) + ".png"); bpy.ops.render.render(write_still=True); print("   ", sc.render.filepath, flush=True)

if __name__ == "__main__":
    args = sys.argv[1:]; rendu = None; vues = os.environ.get("VUES", "avant").split(",")
    if "--rendu" in args:
        i = args.index("--rendu"); rendu = args[i + 1]; del args[i:i + 2]; os.makedirs(rendu, exist_ok=True)
    seul = "--sans-fbx" in args; args = [a for a in args if a not in ("--sans-fbx", "--detail")]
    for k in args or MODELES:
        if not seul: construire(k)
        controler(k)
        if rendu: rendre(k, rendu, vues)
