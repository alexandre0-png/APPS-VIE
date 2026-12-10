# PNJ humains semi-realistes (fermier, marchand, garde, enfant). Hauteur 1.9 studs-adulte normalisee a 5 (enfant 3.7), devant -Y, pivot au sol.
import sys, os, math
from pets_lib import *
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
def human(file, skin, shirt, pants, hair, hat=None, scale=1.0, extra=None, coat=None):
    new()
    ell("Pie", "3A2A1C", "bois", (0, 0, 0), (0, 0, 0)) if False else None
    for sx in (-1, 1):
        ell("Bota", "3A2A1C", "tissu", (sx * .11, -.04, .05), (.085, .17, .07)); seg((sx * .11, 0, .08), (sx * .11, 0, .5), .15, .13, pants, "tissu", "Pierna"); seg((sx * .11, 0, .5), (sx * .105, 0, .88), .14, .17, pants, "tissu", "Muslo")
        seg((sx * .3, 0, 1.36), (sx * .36, -.02, 1.02), .12, .1, coat or shirt, "tissu", "Manga"); seg((sx * .36, -.02, 1.02), (sx * .37, -.05, .78), .1, .08, coat or shirt, "tissu", "Manga"); ell("Mano", skin, None, (sx * .37, -.06, .72), (.05, .045, .07))
    ell("Torso", shirt, "tissu", (0, 0, 1.15), (.26, .15, .32)); ell("Cadera", pants, "tissu", (0, 0, .9), (.24, .14, .14))
    ell("Cinturon", "4A3220", "bois", (0, 0, .96), (.25, .15, .03)); ell("Hombros", coat or shirt, "tissu", (0, 0, 1.38), (.33, .13, .09))
    seg((0, 0, 1.4), (0, 0, 1.5), .13, .11, skin, None, "Cuello"); hc = (0, -.01, 1.66)
    ell("Cabeza", skin, None, hc, (.13, .14, .16)); ell("Nariz", skin, None, (0, -.14, 1.64), (.025, .04, .035)); ell("Mandibula", skin, None, (0, -.04, 1.57), (.1, .1, .08))
    for sx in (-1, 1): ell("Yeux", "1A1A1E", None, (sx * .055, -.125, 1.69), (.02, .012, .02)); ell("Ceja", hair, None, (sx * .055, -.13, 1.73), (.04, .01, .01)); ell("Oreja", skin, None, (sx * .13, 0, 1.66), (.015, .03, .045))
    ell("Boca", "8A4A4A", None, (0, -.135, 1.6), (.04, .01, .008))
    ell("Pelo", hair, None, (0, .03, 1.73), (.14, .15, .13))
    if hat == "paja": ell("Sombrero", "D8B860", "bois", (0, 0, 1.79), (.3, .3, .03)); ell("Copa", "D8B860", "bois", (0, 0, 1.83), (.14, .14, .08))
    elif hat == "casco":
        ell("Casco", "8C8C94", "metal", (0, 0, 1.75), (.15, .16, .12)); ell("Cresta", "B03030", None, (0, 0, 1.88), (.02, .14, .05))
    elif hat == "gorro": ell("Gorro", "B03030", "tissu", (0, 0, 1.79), (.15, .16, .09))
    if extra == "mochila": ell("Mochila", "6A4A2A", "tissu", (0, .2, 1.2), (.2, .1, .26)); ell("Bolsa", "8A6A3A", "tissu", (.25, -.12, .92), (.1, .06, .1))
    if extra == "lanza": seg((.5, -.05, 0), (.5, -.05, 2.0), .05, .04, "5A3A24", "bois", "Lanza"); CN("Punta", "C8D0D8", (.5, -.05, 2.15), .06, .004, .3, "metal", v=5); ell("Escudo", "7A3A2A", "bois", (-.42, -.1, 1.1), (.04, .26, .3))
    if extra == "horca":
        seg((.5, -.05, 0), (.5, -.05, 1.8), .05, .04, "5A3A24", "bois", "Horca"); ell("Travesano", "8A8A90", "metal", (.5, -.05, 1.82), (.14, .02, .02))
        for dx in (-.12, 0, .12): CN("Punta", "B8B8C0", (.5 + dx, -.05, 2.0), .02, .004, .32, "metal", v=5)
    if extra == "delantal": ell("Delantal", "E8E0D0", "tissu", (0, -.12, 1.0), (.2, .03, .3))
    normalise(5.0 * scale); finish(os.path.join(OUT, file + ".fbx"))
human("npc_fermier_v2", "D8A070", "B0482E", "4A5A7A", "5A3A20", hat="paja", extra="horca")
human("npc_marchand_v2", "E0B088", "2E6A5A", "5A4A3A", "3A2A20", hat="gorro", extra="delantal")
human("npc_garde_v2", "C8906A", "6A6A78", "3A3A48", "2A2018", hat="casco", extra="lanza", coat="5A5A68")
human("npc_enfant_v2", "F0C09A", "E0A020", "4A6A9A", "A06A30", scale=.75, extra="mochila")
