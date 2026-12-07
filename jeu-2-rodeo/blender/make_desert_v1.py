# Rodeo modeles Desert v1 (voxel / low-poly) : fennec, chacal, faucon, oryx.
# Conventions : devant = -Y, origine au sol, hauteur normalisee a 1, <= 40 pieces, noms Nom__RRGGBB, sans animation (voir rodeo_kit.py).
# Couleurs : tableau de obsidian-studio/Jeux/Jeu-2-Rodeo-PROPOSITION-BIOMES.md (section 1, Desert).
# Usage : python make_desert_v1.py <dossier_sortie> [--preview <dossier>] [animal_fennec ...]   (bpy requis)
from rodeo_kit import *

@animal
def animal_fennec():                # E1BE82 (225,190,130)
    c, cr, dk, pk = "E1BE82", "F6E8CC", "A8854F", "E8A090"
    blk("Corps", c, (0, 0.15, 0.42), (0.46, 0.9, 0.4), bevel=0.35)
    blk("Poitrine", cr, (0, -0.2, 0.4), (0.4, 0.3, 0.36), bevel=0.35)
    blk("Tete", c, (0, -0.55, 0.62), (0.5, 0.42, 0.4), bevel=0.35)
    blk("Museau", cr, (0, -0.8, 0.54), (0.24, 0.18, 0.16), bevel=0.3)
    blk("Nez", "2A1E16", (0, -0.9, 0.58), (0.09, 0.05, 0.06), bevel=0.2)
    for k in (-1, 1):
        blk("Oreille" + G(k), c, (k * 0.22, -0.5, 1.0), (0.17, 0.09, 0.56), (0, k * 0.12, 0), bevel=0.3)
        blk("OreilleInt" + G(k), pk, (k * 0.22, -0.55, 0.98), (0.09, 0.03, 0.4), (0, k * 0.12, 0), bevel=0.3)
        leg("PatteAv" + G(k), c, k * 0.14, -0.26, 0.4, 0.13, 0.14, dk, 0.05)
        leg("PatteAr" + G(k), c, k * 0.14, 0.52, 0.4, 0.13, 0.14, dk, 0.05)
    eyes(0, -0.55, 0.62, 0.25, 0.21, 0.2, s=0.085, mood="happy", side=0.68, up=0.3, pupil="111111")
    chain("Queue", c, [(0, 0.6, 0.45), (0, 0.95, 0.4), (0, 1.25, 0.3)], 0.1, 0.13, 6)
    sph("QueueBout", dk, (0, 1.32, 0.28), 0.13, (1, 1.2, 1))

@animal
def animal_jackal():                # AA825A (170,130,90)
    c, cr, dk, bk = "AA825A", "E6D2A8", "6E4E30", "2A1E16"
    blk("Corps", c, (0, 0.2, 0.7), (0.42, 1.1, 0.42), bevel=0.35)
    blk("Epaule", c, (0, -0.25, 0.74), (0.44, 0.44, 0.5), bevel=0.35)
    blk("Dos", dk, (0, 0.2, 0.93), (0.2, 1.0, 0.07), bevel=0.3)
    blk("Poitrail", cr, (0, -0.3, 0.55), (0.34, 0.3, 0.2), bevel=0.3)
    blk("Tete", c, (0, -0.72, 0.92), (0.4, 0.4, 0.36), bevel=0.35)
    blk("Museau", cr, (0, -1.0, 0.84), (0.2, 0.34, 0.16), bevel=0.3)
    blk("Nez", bk, (0, -1.19, 0.88), (0.09, 0.05, 0.07), bevel=0.2)
    for k in (-1, 1):
        blk("Oreille" + G(k), c, (k * 0.17, -0.66, 1.22), (0.13, 0.09, 0.3), (0, k * 0.1, 0), bevel=0.3)
        leg("PatteAv" + G(k), c, k * 0.14, -0.3, 0.55, 0.12, 0.14, dk, 0.05)
        leg("PatteAr" + G(k), c, k * 0.14, 0.68, 0.55, 0.13, 0.15, dk, 0.05)
    eyes(0, -0.72, 0.92, 0.2, 0.2, 0.18, s=0.075, mood="sly", side=0.68, up=0.28, white="F2E080")
    chain("Queue", c, [(0, 0.78, 0.7), (0, 1.02, 0.55), (0, 1.2, 0.35)], 0.08, 0.1, 6, hexc_tip=bk)

@animal
def animal_falcon():                # 785F46 (120,95,70)
    c, cr, dk, y, bk = "785F46", "EFE0C4", "4E3C2A", "F0C030", "1A1410"
    blk("Corps", c, (0, 0.08, 0.5), (0.42, 0.5, 0.66), bevel=0.35)
    blk("Poitrine", cr, (0, -0.14, 0.52), (0.3, 0.14, 0.44), bevel=0.3)
    for i, z in enumerate((0.38, 0.52, 0.66)): blk("Barre%d" % i, dk, (0, -0.215, z), (0.3, 0.03, 0.05), bevel=0.2)
    blk("Tete", c, (0, -0.1, 0.96), (0.38, 0.38, 0.32), bevel=0.4)
    blk("Calotte", dk, (0, -0.02, 1.1), (0.36, 0.3, 0.08), bevel=0.3)
    blk("BecHaut", y, (0, -0.32, 0.92), (0.14, 0.14, 0.14), bevel=0.3)
    blk("BecCrochet", bk, (0, -0.4, 0.84), (0.1, 0.08, 0.12), bevel=0.3)
    for k in (-1, 1):
        blk("Aile" + G(k), dk, (k * 0.26, 0.2, 0.56), (0.1, 0.72, 0.5), (0.12, 0, k * 0.06), bevel=0.3)
        blk("Patte" + G(k), y, (k * 0.1, -0.02, 0.12), (0.07, 0.07, 0.24), bevel=0.2)
        blk("Serre" + G(k), bk, (k * 0.1, -0.08, 0.03), (0.13, 0.2, 0.06), bevel=0.2)
    eyes_side(0, -0.2, 0.99, 0.19, s=0.1, mood="angry", white="F2E080")
    blk("Queue", c, (0, 0.5, 0.3), (0.22, 0.14, 0.62), (-0.7, 0, 0), bevel=0.3)
    blk("QueueBout", cr, (0, 0.66, 0.14), (0.2, 0.1, 0.08), (-0.7, 0, 0), bevel=0.3)
    for k in (-1, 1): blk("Moustache" + G(k), bk, (k * 0.19, -0.2, 0.84), (0.03, 0.06, 0.16), bevel=0.2)

@animal
def animal_oryx():                  # EBE1CD (235,225,205)
    c, dk, hn, bk = "EBE1CD", "3A2E26", "4A3A30", "1E1812"
    blk("Corps", c, (0, 0.2, 0.9), (0.55, 1.3, 0.55), bevel=0.35)
    blk("Epaule", c, (0, -0.28, 0.98), (0.6, 0.5, 0.66), bevel=0.35)
    blk("Flanc", dk, (0, 0.2, 0.74), (0.58, 1.0, 0.09), bevel=0.3)
    blk("Cou", c, (0, -0.55, 1.16), (0.3, 0.34, 0.5), (-0.4, 0, 0), bevel=0.35)
    blk("Tete", c, (0, -0.8, 1.32), (0.32, 0.5, 0.3), (0.2, 0, 0), bevel=0.35)
    blk("Museau", "F6EFE0", (0, -1.07, 1.24), (0.22, 0.2, 0.2), (0.2, 0, 0), bevel=0.3)
    blk("Nez", bk, (0, -1.18, 1.25), (0.14, 0.05, 0.1), bevel=0.2)
    blk("MasqueFront", dk, (0, -0.7, 1.46), (0.26, 0.2, 0.05), bevel=0.3)
    for k in (-1, 1):
        blk("Oreille" + G(k), c, (k * 0.2, -0.62, 1.46), (0.1, 0.1, 0.22), (0, k * 0.5, 0), bevel=0.3)
        blk("Joue" + G(k), dk, (k * 0.17, -0.9, 1.3), (0.03, 0.4, 0.08), (0.2, 0, 0), bevel=0.3)
        chain("Corne" + G(k), hn, [(k * 0.1, -0.68, 1.5), (k * 0.14, -0.6, 1.76), (k * 0.17, -0.48, 2.0), (k * 0.19, -0.34, 2.2)], 0.045, 0.012, 6)
        leg("PatteAv" + G(k), c, k * 0.2, -0.38, 0.7, 0.14, 0.16, dk, 0.08)
        leg("PatteAr" + G(k), c, k * 0.2, 0.72, 0.7, 0.15, 0.18, dk, 0.08)
    eyes(0, -0.8, 1.32, 0.17, 0.2, 0.14, s=0.08, mood="calm", side=0.95, up=0.4, pupil="111111")
    chain("Queue", dk, [(0, 0.86, 1.02), (0, 1.0, 0.78), (0, 1.04, 0.5)], 0.05, 0.08, 6)

finish("manifest_desert_v1")
