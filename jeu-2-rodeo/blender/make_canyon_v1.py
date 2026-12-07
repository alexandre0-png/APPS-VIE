# Rodeo modeles Canyon violet v1 (voxel / low-poly) : puma, chauve-souris, varan.
# Conventions : devant = -Y, origine au sol, hauteur normalisee a 1, <= 40 pieces, noms Nom__RRGGBB, sans animation (voir rodeo_kit.py).
# Couleurs : tableau de obsidian-studio/Jeux/Jeu-2-Rodeo-PROPOSITION-BIOMES.md (section 2, Canyon violet).
# Usage : python make_canyon_v1.py <dossier_sortie> [--preview <dossier>] [animal_puma ...]   (bpy requis)
from rodeo_kit import *

@animal
def animal_puma():                  # AA785A (170,120,90)
    c, cr, dk, bk = "AA785A", "E8D4B8", "6E4A34", "2A1E16"
    blk("Corps", c, (0, 0.1, 0.62), (0.5, 1.3, 0.5), bevel=0.35)
    blk("Epaule", c, (0, -0.32, 0.66), (0.56, 0.5, 0.58), bevel=0.35)
    blk("Hanche", c, (0, 0.56, 0.64), (0.54, 0.5, 0.56), bevel=0.35)
    blk("Ventre", cr, (0, 0.1, 0.4), (0.36, 1.0, 0.1), bevel=0.3)
    blk("Tete", c, (0, -0.8, 0.84), (0.46, 0.44, 0.4), bevel=0.35)
    blk("Museau", cr, (0, -1.07, 0.76), (0.26, 0.2, 0.18), bevel=0.3)
    blk("Nez", "B86A6A", (0, -1.18, 0.81), (0.11, 0.05, 0.07), bevel=0.2)
    blk("Masque", dk, (0, -1.06, 0.84), (0.1, 0.2, 0.06), bevel=0.2)
    for k in (-1, 1):
        blk("Oreille" + G(k), c, (k * 0.2, -0.72, 1.1), (0.13, 0.09, 0.15), bevel=0.3)
        leg("PatteAv" + G(k), c, k * 0.18, -0.34, 0.5, 0.17, 0.2, cr, 0.07)
        leg("PatteAr" + G(k), c, k * 0.18, 0.6, 0.5, 0.18, 0.22, cr, 0.07)
    eyes(0, -0.8, 0.84, 0.23, 0.22, 0.2, s=0.08, mood="sly", side=0.62, up=0.28, white="E8E0A0", pupil="111111")
    chain("Queue", c, [(0, 0.82, 0.68), (0, 1.15, 0.58), (0, 1.45, 0.42), (0, 1.62, 0.2)], 0.09, 0.085, 6, hexc_tip=bk)

@animal
def animal_bat():                   # 6E4696 (110,70,150)
    c, dk, wg, wh, pk = "6E4696", "4A2E6A", "8A62B4", "F4F0E6", "E8A0B8"
    blk("Corps", c, (0, 0.0, 0.5), (0.46, 0.4, 0.56), bevel=0.35)
    blk("Ventre", wg, (0, -0.12, 0.46), (0.32, 0.14, 0.34), bevel=0.3)
    blk("Tete", c, (0, -0.06, 0.92), (0.46, 0.4, 0.34), bevel=0.4)
    blk("Museau", dk, (0, -0.28, 0.84), (0.2, 0.12, 0.14), bevel=0.3)
    for k in (-1, 1):
        blk("Oreille" + G(k), c, (k * 0.17, 0.02, 1.2), (0.14, 0.08, 0.34), (0, k * 0.1, 0), bevel=0.3)
        blk("OreilleInt" + G(k), pk, (k * 0.17, -0.03, 1.18), (0.07, 0.03, 0.22), (0, k * 0.1, 0), bevel=0.3)
        blk("Croc" + G(k), wh, (k * 0.06, -0.33, 0.75), (0.04, 0.04, 0.09), bevel=0.2)
        prism("Bras" + G(k), dk, (k * 0.22, 0.0, 0.76), (k * 1.0, 0.0, 1.0), 0.05, 0.035, 6)
        blk("AileHaute" + G(k), wg, (k * 0.66, 0.02, 0.8), (0.86, 0.04, 0.44), (0, -k * 0.27, 0), bevel=0.2)
        blk("AileBasse" + G(k), c, (k * 0.5, 0.04, 0.44), (0.5, 0.04, 0.34), (0, -k * 0.12, 0), bevel=0.2)
        blk("Patte" + G(k), dk, (k * 0.1, 0.0, 0.12), (0.08, 0.08, 0.24), bevel=0.2)
        blk("Pied" + G(k), dk, (k * 0.1, -0.05, 0.02), (0.14, 0.18, 0.04), bevel=0.2)
    eyes(0, -0.06, 0.92, 0.23, 0.2, 0.17, s=0.09, mood="sly", side=0.62, up=0.2, white="F8E080", pupil="111111")

@animal
def animal_monitor():               # 788C5A (120,140,90)
    c, dk, cr, bk = "788C5A", "4E5E38", "D8D090", "1E1E14"
    blk("Corps", c, (0, 0.2, 0.34), (0.5, 1.2, 0.34), bevel=0.35)
    blk("Dos", dk, (0, 0.2, 0.54), (0.3, 1.1, 0.06), bevel=0.3)
    for i, y in enumerate((-0.2, 0.15, 0.5)):
        blk("Tache%d" % i, cr, (0, y, 0.575), (0.18, 0.1, 0.03), bevel=0.2)
    blk("Cou", c, (0, -0.52, 0.52), (0.3, 0.5, 0.32), (-0.55, 0, 0), bevel=0.35)
    blk("Tete", c, (0, -0.78, 0.74), (0.4, 0.42, 0.28), (0.15, 0, 0), bevel=0.35)
    blk("Museau", c, (0, -1.04, 0.7), (0.28, 0.3, 0.2), (0.15, 0, 0), bevel=0.35)
    blk("Gorge", cr, (0, -0.74, 0.58), (0.3, 0.4, 0.08), bevel=0.3)
    blk("Langue", "D83A3A", (0, -1.28, 0.66), (0.03, 0.22, 0.02), bevel=0.2)
    blk("LangueFourche", "D83A3A", (0, -1.42, 0.66), (0.1, 0.06, 0.02), bevel=0.2)
    for k in (-1, 1):
        blk("CuisseAv" + G(k), dk, (k * 0.38, -0.25, 0.3), (0.26, 0.16, 0.14), (0, 0, k * 0.0), bevel=0.3)
        blk("JambeAv" + G(k), c, (k * 0.5, -0.27, 0.12), (0.12, 0.16, 0.26), bevel=0.3)
        blk("CuisseAr" + G(k), dk, (k * 0.38, 0.65, 0.3), (0.26, 0.18, 0.14), bevel=0.3)
        blk("JambeAr" + G(k), c, (k * 0.5, 0.67, 0.12), (0.12, 0.16, 0.26), bevel=0.3)
    eyes(0, -0.78, 0.76, 0.2, 0.21, 0.14, s=0.075, mood="angry", side=0.78, up=0.5, white="F0D860", pupil="111111")
    chain("Queue", c, [(0, 0.8, 0.34), (0, 1.3, 0.28), (0, 1.8, 0.2), (0, 2.3, 0.14)], 0.17, 0.04, 6, hexc_tip=dk)

finish("manifest_canyon_v1")
