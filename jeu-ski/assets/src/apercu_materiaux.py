#!/usr/bin/env python3
"""Planche avant / après des matériaux (docs/REALISME.md) : pour chaque variante, à gauche l'aplat d'origine (couleur de la pièce,
aucune texture : ce que montrait le jeu), à droite les cartes PBR éclairées (albédo x teinte, normale, rugosité) par un soleil rasant.
Rendu numpy des cartes, hors moteur : ce n'est PAS une capture Studio.
Usage (depuis jeu-ski/) : python3 assets/src/apercu_materiaux.py assets/textures_pbr/gen assets/apercu/realisme/materiaux.jpg
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont

SRC, OUT = Path(sys.argv[1]), Path(sys.argv[2])
CELL = 224
ITEMS = [  # (texture, libellé, teinte de la pièce ou du terrain)
    ("poudreuse", "Poudreuse (Snow)", (236, 241, 248)),
    ("damee", "Damée (Limestone)", (231, 237, 246)),
    ("dameedure", "Damée dure (Glacier)", (214, 228, 243)),
    ("glace", "Glace vive (Ice)", (168, 205, 230)),
    ("roche", "Roche (Rock)", (104, 100, 96)),
    ("schiste", "Schiste (Slate)", (66, 68, 74)),
    ("eboulis", "Éboulis (Ground)", (96, 84, 70)),
    ("bardage", "Bardage", (138, 106, 74)),
    ("rondins", "Rondins", (210, 180, 140)),
    ("bardeaux", "Tavaillons", (90, 70, 56)),
    ("boisvieux", "Bois vieilli", (122, 46, 34)),
    ("pierre", "Pierre", (138, 133, 126)),
    ("crepi", "Enduit", (163, 156, 146)),
    ("lauze", "Lauzes", (74, 74, 82)),
    ("tole", "Bac acier", (74, 74, 82)),
    ("beton", "Béton", (167, 164, 156)),
    ("ecorce", "Écorce", (90, 70, 54)),
    ("aiguilles", "Aiguilles", (44, 90, 68)),
    ("acier", "Acier galvanisé", (141, 148, 156)),
    ("peinture", "Laque", (194, 49, 39)),
]
L = np.array([-0.55, 0.62, 0.56])
L = L / np.linalg.norm(L)
V = np.array([0.0, 0.0, 1.0])
Hv = (L + V) / np.linalg.norm(L + V)


def lit(name, tint):
    load = lambda s: np.asarray(Image.open(SRC / f"{name}_{s}.png").convert("RGB").resize((CELL, CELL), Image.LANCZOS), dtype=np.float32) / 255
    alb, nrm, rgh = load("albedo") ** 2.2, load("normal") * 2 - 1, load("roughness")[..., :1]
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    base = alb * (np.array(tint, dtype=np.float32) / 255) ** 2.2
    ndl = np.clip(nrm @ L, 0, 1)[..., None]
    spec = np.clip(nrm @ Hv, 0, 1)[..., None] ** (2 / np.maximum(rgh, 0.08) ** 2) * (1 - rgh) * 0.5
    col = base * (0.32 * np.array([0.75, 0.85, 1.0]) + 1.25 * ndl) + spec
    return Image.fromarray((np.clip(col, 0, 1) ** (1 / 2.2) * 255).astype(np.uint8))


cols = 4
rows = (len(ITEMS) + cols - 1) // cols
W, Hh = cols * (2 * CELL + 14) + 10, rows * (CELL + 30) + 34
sheet = Image.new("RGB", (W, Hh), (22, 24, 28))
d = ImageDraw.Draw(sheet)
try:
    FONT = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", 12)
except OSError:
    FONT = ImageFont.load_default()
d.text((10, 8), "Matériaux : aplat d'origine (gauche) / cartes PBR 1024 px éclairées, soleil rasant (droite). Rendu numpy, pas une capture Studio.", fill=(220, 224, 230), font=FONT)
for i, (name, label, tint) in enumerate(ITEMS):
    x, y = 10 + (i % cols) * (2 * CELL + 14), 30 + (i // cols) * (CELL + 30)
    sheet.paste(Image.new("RGB", (CELL, CELL), tint), (x, y))
    sheet.paste(lit(name, tint), (x + CELL, y))
    d.text((x, y + CELL + 4), label, fill=(200, 205, 212), font=FONT)
OUT.parent.mkdir(parents=True, exist_ok=True)
sheet.save(OUT, quality=82, optimize=True)
print(OUT, OUT.stat().st_size // 1024, "ko")
