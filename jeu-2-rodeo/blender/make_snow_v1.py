# Rodeo modeles Neige v1 (voxel / low-poly) : panthere des neiges, mouflon, marmotte, lagopede alpin.
# Conventions : devant = -Y, origine au sol, hauteur normalisee a 1, <= 40 pieces, noms Nom__RRGGBB, sans animation (voir rodeo_kit.py).
# Couleurs : tableau de obsidian-studio/Jeux/Jeu-2-Rodeo-PROPOSITION-BIOMES.md (section 3, option B, Neige).
# Usage : python make_snow_v1.py <dossier_sortie> [--preview <dossier>] [animal_snowpanther ...]   (bpy requis)
from rodeo_kit import *

@animal
def animal_snowpanther():           # C8CDD7 (200,205,215)
    c, sp, cr, dk = "C8CDD7", "50566A", "F0F2F6", "8A90A2"
    blk("Corps", c, (0, 0.1, 0.62), (0.54, 1.3, 0.52), bevel=0.35)
    blk("Epaule", c, (0, -0.32, 0.66), (0.6, 0.5, 0.6), bevel=0.35)
    blk("Hanche", c, (0, 0.56, 0.64), (0.58, 0.5, 0.56), bevel=0.35)
    blk("Ventre", cr, (0, 0.1, 0.4), (0.4, 1.0, 0.1), bevel=0.3)
    blk("Tete", c, (0, -0.8, 0.84), (0.5, 0.46, 0.42), bevel=0.35)
    blk("Museau", cr, (0, -1.08, 0.76), (0.28, 0.2, 0.18), bevel=0.3)
    blk("Nez", "C8808A", (0, -1.19, 0.81), (0.11, 0.05, 0.07), bevel=0.2)
    for k in (-1, 1):
        blk("Oreille" + G(k), c, (k * 0.22, -0.72, 1.12), (0.14, 0.09, 0.16), bevel=0.3)
        leg("PatteAv" + G(k), c, k * 0.2, -0.34, 0.5, 0.2, 0.22, cr, 0.08)
        leg("PatteAr" + G(k), c, k * 0.2, 0.6, 0.5, 0.2, 0.24, cr, 0.08)
        blk("Rosette" + G(k), sp, (k * 0.295, -0.2, 0.7), (0.03, 0.15, 0.15), bevel=0.3)
        blk("Rosette" + G(k) + "2", sp, (k * 0.285, 0.25, 0.72), (0.03, 0.16, 0.14), bevel=0.3)
        blk("Rosette" + G(k) + "3", sp, (k * 0.3, 0.6, 0.7), (0.03, 0.14, 0.15), bevel=0.3)
    blk("RosetteDos", sp, (0, 0.1, 0.89), (0.16, 0.16, 0.03), bevel=0.3)
    eyes(0, -0.8, 0.84, 0.25, 0.23, 0.21, s=0.085, mood="calm", side=0.62, up=0.28, white="DCEAF6", pupil="1A2A44")
    chain("Queue", c, [(0, 0.82, 0.68), (0, 1.2, 0.62), (0, 1.55, 0.5), (0, 1.85, 0.4)], 0.14, 0.12, 6, hexc_tip=sp)

@animal
def animal_mouflon():               # 966E50 (150,110,80)
    c, cr, dk, hn = "966E50", "EADBC0", "5E4430", "B8A27A"
    blk("Corps", c, (0, 0.2, 0.6), (0.58, 1.1, 0.58), bevel=0.35)
    blk("Epaule", c, (0, -0.22, 0.64), (0.62, 0.5, 0.66), bevel=0.35)
    blk("Selle", dk, (0, 0.15, 0.9), (0.4, 0.6, 0.06), bevel=0.3)
    blk("Croupe", cr, (0, 0.78, 0.66), (0.4, 0.12, 0.34), bevel=0.3)
    blk("Cou", c, (0, -0.52, 0.86), (0.3, 0.3, 0.4), (-0.4, 0, 0), bevel=0.35)
    blk("Tete", c, (0, -0.74, 0.98), (0.34, 0.42, 0.34), bevel=0.35)
    blk("Museau", cr, (0, -0.98, 0.9), (0.22, 0.2, 0.2), bevel=0.3)
    blk("Nez", "2A1E16", (0, -1.09, 0.93), (0.12, 0.05, 0.08), bevel=0.2)
    for k in (-1, 1):
        blk("Oreille" + G(k), dk, (k * 0.24, -0.66, 1.0), (0.18, 0.1, 0.07), (0, 0, k * 0.2), bevel=0.3)
        chain("Corne" + G(k), hn, [(k * 0.2, -0.68, 1.12), (k * 0.4, -0.7, 1.3), (k * 0.5, -0.5, 1.2), (k * 0.46, -0.4, 0.98), (k * 0.36, -0.52, 0.9)], 0.085, 0.03, 6)
        leg("PatteAv" + G(k), c, k * 0.2, -0.3, 0.46, 0.13, 0.15, dk, 0.07)
        leg("PatteAr" + G(k), c, k * 0.2, 0.62, 0.46, 0.14, 0.16, dk, 0.07)
    eyes(0, -0.74, 0.98, 0.17, 0.21, 0.17, s=0.075, mood="sly", side=0.92, up=0.3, pupil="111111", white="F2E8B0")
    blk("Queue", dk, (0, 0.82, 0.78), (0.1, 0.12, 0.14), bevel=0.3)

@animal
def animal_marmot():                # 967350 (150,115,80)
    c, cr, dk, wh = "967350", "E2C9A0", "5E4630", "F6F0E0"
    blk("Corps", c, (0, 0.15, 0.42), (0.66, 0.9, 0.62), bevel=0.4)
    blk("Ventre", cr, (0, 0.05, 0.3), (0.5, 0.7, 0.2), bevel=0.35)
    blk("Tete", c, (0, -0.52, 0.56), (0.6, 0.5, 0.5), bevel=0.4)
    blk("Museau", cr, (0, -0.8, 0.46), (0.3, 0.16, 0.22), bevel=0.3)
    blk("Nez", "2A1E16", (0, -0.9, 0.52), (0.1, 0.05, 0.07), bevel=0.2)
    blk("Dent", wh, (0, -0.89, 0.37), (0.1, 0.04, 0.1), bevel=0.2)
    blk("Calotte", dk, (0, -0.5, 0.84), (0.46, 0.34, 0.07), bevel=0.3)
    for k in (-1, 1):
        blk("Oreille" + G(k), dk, (k * 0.27, -0.45, 0.84), (0.12, 0.1, 0.12), bevel=0.3)
        leg("PatteAv" + G(k), c, k * 0.22, -0.26, 0.24, 0.17, 0.2, dk, 0.06)
        leg("PatteAr" + G(k), c, k * 0.22, 0.5, 0.24, 0.2, 0.24, dk, 0.06)
    eyes(0, -0.52, 0.56, 0.3, 0.25, 0.25, s=0.09, mood="happy", side=0.62, up=0.3, white="FFFFFF")
    blk("Queue", dk, (0, 0.78, 0.4), (0.18, 0.4, 0.16), (0.3, 0, 0), bevel=0.35)

@animal
def animal_ptarmigan():             # EBEBF0 (235,235,240)
    c, gr, rd, bk = "EBEBF0", "B8BCC8", "D83A3A", "1E1E24"
    blk("Corps", c, (0, 0.06, 0.44), (0.5, 0.62, 0.52), bevel=0.45)
    blk("Poitrine", c, (0, -0.2, 0.42), (0.44, 0.18, 0.4), bevel=0.45)
    blk("Dos", gr, (0, 0.12, 0.7), (0.36, 0.5, 0.06), bevel=0.3)
    blk("Tete", c, (0, -0.22, 0.84), (0.34, 0.32, 0.3), bevel=0.45)
    blk("Bec", bk, (0, -0.42, 0.8), (0.1, 0.12, 0.08), bevel=0.3)
    blk("Queue", gr, (0, 0.42, 0.42), (0.22, 0.22, 0.2), (-0.4, 0, 0), bevel=0.35)
    blk("QueueBout", bk, (0, 0.52, 0.36), (0.2, 0.06, 0.1), (-0.4, 0, 0), bevel=0.3)
    for k in (-1, 1):
        blk("Aile" + G(k), gr, (k * 0.27, 0.1, 0.5), (0.08, 0.4, 0.36), (0.1, 0, k * 0.05), bevel=0.3)
        blk("Crete" + G(k), rd, (k * 0.1, -0.22, 0.99), (0.16, 0.14, 0.06), bevel=0.3)
        blk("Patte" + G(k), c, (k * 0.1, -0.06, 0.1), (0.14, 0.2, 0.2), bevel=0.4)
        blk("Griffes" + G(k), bk, (k * 0.1, -0.18, 0.02), (0.12, 0.08, 0.04), bevel=0.2)
    eyes_side(0, -0.34, 0.88, 0.17, s=0.09, mood="angry", white="FFFFFF")

finish("manifest_snow_v1")
