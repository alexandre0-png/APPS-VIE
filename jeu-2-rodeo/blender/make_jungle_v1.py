# Rodeo modeles Jungle v2 (refonte voxel / low-poly) : hippopotame, jaguar, perroquet, sanglier, toucan, anaconda.
# Conventions : devant = -Y, origine au sol, hauteur normalisee a 1, <= 40 pieces, noms Nom__RRGGBB, sans animation (voir rodeo_kit.py).
# Couleur principale = colonne Color de obsidian-studio/Jeux/Jeu-2-Rodeo-PROPOSITION-JUNGLE-GAMEPLAY.md.
# Usage : python make_jungle_v1.py <dossier_sortie> [--preview <dossier>] [animal_hippopotamus ...]   (bpy requis)
from rodeo_kit import *

@animal
def animal_hippopotamus():          # 787887 (120,120,135)
    c, d, pk, wh = "787887", "5C5C6A", "D69A9A", "F4F0E6"
    blk("Corps", c, (0, 0.25, 0.62), (1.05, 1.5, 0.9), bevel=0.3)
    blk("Ventre", d, (0, 0.25, 0.3), (0.95, 1.3, 0.2), bevel=0.3)
    blk("Tete", c, (0, -0.8, 0.72), (0.85, 0.7, 0.66), bevel=0.3)
    blk("Museau", c, (0, -1.28, 0.62), (0.95, 0.5, 0.46), bevel=0.3)
    blk("Machoire", pk, (0, -1.3, 0.42), (0.85, 0.46, 0.1), bevel=0.2)
    for k in (-1, 1):
        sph("Bosse", c, (k * 0.3, -0.8, 1.06), 0.14, (1, 1, 0.8))
        blk("Narine" + G(k), "2C2C38", (k * 0.2, -1.5, 0.82), (0.1, 0.05, 0.06), bevel=0.2)
        blk("Oreille" + G(k), d, (k * 0.46, -0.58, 1.02), (0.14, 0.1, 0.18), bevel=0.3)
        blk("Defense" + G(k), wh, (k * 0.3, -1.52, 0.44), (0.07, 0.06, 0.12), bevel=0.2)
        leg("PatteAv" + G(k), d, k * 0.36, -0.28, 0.34, 0.32, 0.34, "3F3F4C", 0.06)
        leg("PatteAr" + G(k), d, k * 0.36, 0.72, 0.34, 0.32, 0.34, "3F3F4C", 0.06)
    eyes(0, -0.78, 1.1, 0.42, 0.14, 0.0, s=0.1, mood="sly", side=0.72, up=0)
    blk("Queue", d, (0, 1.05, 0.8), (0.1, 0.16, 0.3), (0.5, 0, 0), bevel=0.3)

@animal
def animal_jaguar():                # BE9646 (190,150,70)
    c, sp, cr, dk = "BE9646", "2A1C10", "F1E2BE", "8E6A2C"
    blk("Corps", c, (0, 0.1, 0.62), (0.52, 1.25, 0.5), bevel=0.35)
    blk("Epaule", c, (0, -0.3, 0.66), (0.58, 0.5, 0.58), bevel=0.35)
    blk("Hanche", c, (0, 0.55, 0.64), (0.54, 0.5, 0.54), bevel=0.35)
    blk("Ventre", cr, (0, 0.1, 0.4), (0.38, 1.0, 0.1), bevel=0.3)
    blk("Tete", c, (0, -0.78, 0.82), (0.5, 0.46, 0.44), bevel=0.35)
    blk("Museau", cr, (0, -1.06, 0.74), (0.3, 0.2, 0.2), bevel=0.3)
    blk("Nez", "3A2418", (0, -1.17, 0.8), (0.12, 0.05, 0.07), bevel=0.2)
    for k in (-1, 1):
        blk("Oreille" + G(k), c, (k * 0.22, -0.68, 1.1), (0.14, 0.1, 0.16), bevel=0.3)
        leg("PatteAv" + G(k), c, k * 0.19, -0.32, 0.5, 0.17, 0.2, dk, 0.07)
        leg("PatteAr" + G(k), c, k * 0.19, 0.58, 0.5, 0.18, 0.22, dk, 0.07)
        blk("Rosette" + G(k), sp, (k * 0.275, -0.25, 0.7), (0.03, 0.14, 0.14), bevel=0.3)
        blk("Rosette" + G(k) + "2", sp, (k * 0.265, 0.2, 0.72), (0.03, 0.15, 0.13), bevel=0.3)
        blk("Rosette" + G(k) + "3", sp, (k * 0.28, 0.58, 0.7), (0.03, 0.14, 0.14), bevel=0.3)
        blk("Rosette" + G(k) + "4", sp, (k * 0.2, 0.05, 0.88), (0.14, 0.14, 0.03), bevel=0.3)
    eyes(0, -0.78, 0.82, 0.25, 0.23, 0.22, s=0.085, mood="angry", side=0.62, up=0.28, white="F2E64A", pupil="111111")
    p = [(0, 0.82, 0.7), (0, 1.15, 0.85), (0, 1.45, 0.78), (0, 1.62, 0.95)]
    for i in range(3):
        prism("Queue", c if i < 2 else sp, p[i], p[i + 1], 0.08, 0.075, 6)
        if i < 2: sph("QueueJoint", c, p[i + 1], 0.085, seg=6, rings=4)

@animal
def animal_parrot():                # 3CAA50 (60,170,80)
    g, b, r, y, dg = "3CAA50", "2B6CC4", "D73A2E", "F2C230", "2E8A40"
    blk("Corps", g, (0, 0.04, 0.56), (0.42, 0.4, 0.62), bevel=0.35)
    blk("Ventre", y, (0, -0.1, 0.5), (0.3, 0.14, 0.34), bevel=0.3)
    blk("Tete", r, (0, -0.06, 1.0), (0.4, 0.38, 0.34), bevel=0.4)
    blk("BecHaut", "F4EBD0", (0, -0.3, 0.98), (0.16, 0.22, 0.18), bevel=0.3)
    blk("BecCrochet", "F4EBD0", (0, -0.4, 0.88), (0.12, 0.1, 0.14), bevel=0.3)
    blk("Huppe", r, (0, 0.06, 1.2), (0.14, 0.2, 0.12), (0.4, 0, 0), bevel=0.3)
    for k in (-1, 1):
        blk("Aile" + G(k), b, (k * 0.27, 0.12, 0.6), (0.1, 0.34, 0.5), (0.1, 0, k * 0.1), bevel=0.3)
        blk("AileBout" + G(k), dg, (k * 0.29, 0.22, 0.28), (0.07, 0.2, 0.2), bevel=0.3)
        blk("Patte" + G(k), "E0A030", (k * 0.1, -0.02, 0.12), (0.06, 0.06, 0.24), bevel=0.2)
        blk("Pied" + G(k), "E0A030", (k * 0.1, -0.08, 0.02), (0.14, 0.2, 0.04), bevel=0.2)
    eyes_side(0, -0.16, 1.04, 0.2, s=0.12, mood="angry", white="FFFFFF")
    blk("Queue", b, (0, 0.36, 0.22), (0.16, 0.12, 0.7), (-0.45, 0, 0), bevel=0.3)
    blk("QueueRouge", r, (0, 0.34, 0.2), (0.07, 0.1, 0.76), (-0.45, 0, 0), bevel=0.3)

@animal
def animal_boar():                  # 5A4637 (90,70,55)
    c, d, w, pk = "5A4637", "3A2D22", "F4F0E6", "A8786A"
    blk("Corps", c, (0, 0.15, 0.56), (0.7, 1.15, 0.62), bevel=0.35)
    blk("Epaule", c, (0, -0.28, 0.62), (0.76, 0.55, 0.7), bevel=0.35)
    blk("Crinière", d, (0, -0.05, 0.98), (0.2, 1.0, 0.16), bevel=0.4)
    blk("Tete", c, (0, -0.8, 0.52), (0.52, 0.5, 0.5), bevel=0.35)
    blk("Groin", pk, (0, -1.12, 0.46), (0.3, 0.18, 0.26), bevel=0.3)
    blk("Narines", d, (0, -1.22, 0.47), (0.2, 0.04, 0.1), bevel=0.2)
    for k in (-1, 1):
        blk("Defense" + G(k), w, (k * 0.18, -1.12, 0.3), (0.07, 0.22, 0.07), (0, 0, k * 0.25), bevel=0.3)
        blk("DefenseHaut" + G(k), w, (k * 0.2, -1.2, 0.38), (0.07, 0.08, 0.14), bevel=0.3)
        blk("Oreille" + G(k), d, (k * 0.2, -0.68, 0.84), (0.15, 0.1, 0.22), (0, k * 0.3, 0), bevel=0.3)
        leg("PatteAv" + G(k), d, k * 0.24, -0.38, 0.34, 0.2, 0.22, "1E1710", 0.05)
        leg("PatteAr" + G(k), d, k * 0.24, 0.62, 0.34, 0.2, 0.22, "1E1710", 0.05)
    eyes(0, -0.8, 0.52, 0.26, 0.25, 0.25, s=0.085, mood="angry", side=0.62, up=0.3)
    prism("Queue", d, (0, 0.72, 0.76), (0, 0.92, 0.94), 0.05, 0.03, 6)

@animal
def animal_toucan():                # 1E1E1E (30,30,30)
    n, o, wh, bk, rd = "1E1E1E", "F59A23", "F4F0E6", "111111", "D73A2E"
    blk("Corps", n, (0, 0.06, 0.56), (0.46, 0.5, 0.66), bevel=0.35)
    blk("Poitrine", wh, (0, -0.16, 0.7), (0.32, 0.14, 0.3), bevel=0.3)
    blk("Tete", n, (0, -0.1, 1.0), (0.4, 0.4, 0.36), bevel=0.4)
    blk("BecHaut", o, (0, -0.52, 1.0), (0.18, 0.56, 0.18), (0.08, 0, 0), bevel=0.3)
    blk("BecBas", "E87A1E", (0, -0.5, 0.88), (0.15, 0.5, 0.1), (-0.04, 0, 0), bevel=0.3)
    blk("BecPointe", bk, (0, -0.8, 0.97), (0.13, 0.08, 0.14), bevel=0.3)
    blk("BecBase", "F2D030", (0, -0.26, 1.0), (0.2, 0.06, 0.2), bevel=0.3)
    blk("Croupion", rd, (0, 0.34, 0.3), (0.16, 0.1, 0.1), bevel=0.3)
    for k in (-1, 1):
        blk("Aile" + G(k), n, (k * 0.27, 0.12, 0.6), (0.09, 0.42, 0.5), (0.1, 0, k * 0.08), bevel=0.3)
        blk("Patte" + G(k), "5A7AA0", (k * 0.1, 0.0, 0.12), (0.06, 0.06, 0.24), bevel=0.2)
        blk("Pied" + G(k), "5A7AA0", (k * 0.1, -0.06, 0.02), (0.14, 0.2, 0.04), bevel=0.2)
    eyes_side(0, -0.22, 1.05, 0.2, s=0.12, mood="happy", white="FFFFFF")
    blk("Queue", n, (0, 0.4, 0.26), (0.2, 0.12, 0.6), (-0.5, 0, 0), bevel=0.3)

@animal
def animal_anaconda():              # 466E32 (70,110,50)
    c, sp, bl, t = "466E32", "27401C", "C7D08A", "E0D060"
    # serpent en S bas, tete dressee en avant (hauteur 1 = sommet de la tete)
    pts = [(-0.55, 1.9, 0.16), (-0.5, 1.4, 0.18), (-0.1, 0.9, 0.2), (0.35, 0.45, 0.2), (0.3, 0.0, 0.2), (-0.1, -0.35, 0.22), (-0.15, -0.65, 0.35), (-0.05, -0.85, 0.6)]
    rr = [0.08, 0.18, 0.24, 0.26, 0.26, 0.25, 0.22, 0.2]
    for i in range(len(pts) - 1):
        prism("Corps%d" % i, c, pts[i], pts[i + 1], rr[i], rr[i + 1], 8)
        sph("Joint%d" % i, c, pts[i + 1], rr[i + 1], seg=8, rings=5)
    for i, j in enumerate((2, 3, 4, 5)):
        p = pts[j]; sph("Tache%d" % i, sp, (p[0], p[1], p[2] + rr[j] * 0.85), 0.11, (1.0, 1.0, 0.5))
    sph("Ventre", bl, (0.3, 0.1, 0.06), 0.12, (1.2, 2.6, 0.4))
    h = pts[-1]
    blk("Tete", c, (h[0], h[1] - 0.1, 0.84), (0.56, 0.6, 0.38), bevel=0.4)
    blk("Museau", c, (h[0], h[1] - 0.5, 0.78), (0.4, 0.34, 0.26), bevel=0.4)
    blk("Langue", "D73A2E", (h[0], h[1] - 0.76, 0.76), (0.05, 0.2, 0.02), bevel=0.2)
    eyes(h[0], h[1] - 0.1, 0.86, 0.28, 0.3, 0.19, s=0.1, mood="sly", side=0.72, up=0.45, white=t, pupil="111111")
    for k in (-1, 1): blk("Joue" + G(k), sp, (h[0] + k * 0.29, h[1] - 0.1, 0.8), (0.04, 0.4, 0.14), bevel=0.3)

finish("manifest_jungle_v1")
