"""46 icônes d'achats 512x512 (clé interne = nom de fichier). Usage : python3 icons_achats.py [Clé ...]"""
import sys, os, math
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from props import *
import comp

OUT = os.environ.get('OUT', os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..', 'publication', 'images', 'achats')))
TMP = os.environ.get('TMPD', '/tmp/pubimg'); os.makedirs(TMP, exist_ok=True); os.makedirs(OUT, exist_ok=True)
R = {}
def icon(bg, **cam):
    def d(f): R[f.__name__] = (f, bg, cam); return f
    return d

def eggtint(m, h=2.6, loc=(0, 0, 0), tint=None, rot=(0, 0, 0)): return egg(m, loc, h, tint, rot)

# ---------- pièces et sacs ----------
@icon('F2B93A')
def Coins2x():
    coin((0, 0, 0), 1.5, tilt=(0, 0, 0))
    coin((-1.9, -.3, 1.2), .6, tilt=(0, 10, 15)); coin((1.9, -.3, -.9), .6, tilt=(0, -12, -10))
    arc((0, .3, 0), 2.1, .06, 20, 320, 'FFF3B0', head=False, emit=2.0)
    sparkles(0, 0, 2.3, 7, .3, 4)

@icon('F2B93A')
def CoinPack():
    sack((0, 0, -1.1), 1.0); coins_pile((.2, -1.3, -1.05), .5, 8, 1.6); sparkles(0, .6, 2.0, 5, .3, 2)

@icon('F2B93A')
def CoinPackS():
    sack((0, 0, -.8), .62, col='C29A5A'); coins_pile((.5, -1.0, -.78), .42, 4, 1.0); sparkles(0, .2, 1.3, 4, .22, 5)

@icon('F2B93A')
def DoubleLuck():
    coin_stack((-1.0, 0, -1.2), 1.0, 5); coin_stack((1.0, 0, -1.2), 1.0, 5)
    coin((0, -1.2, .9), 1.1, tilt=(0, 0, 0)); coin((.9, -.3, 1.7), .55, tilt=(0, 20, 20)); sparkles(0, .5, 2.3, 7, .3, 8)

@icon('3FBF5A')
def Lucky():
    coin((-.7, 0, -.4), 1.5)
    arrow_up((1.55, -1.1, .5), 1.25, '2FE86A', (0, 0, 0)); sparkles(0, 0, 2.3, 6, .28, 9)

@icon('F2B93A')
def LuckPotion():
    flask((0, 0, -1.4), 1.0, liquid='F5A01A'); sparkles(0, .3, 2.2, 5, .28, 4)

@icon('F5902E', fill=0.84)
def LuckPotionMini():
    flask((-.5, 0, -1.2), .62, liquid='FF6A1F', coins=False, emit=.4); hourglass((1.1, -.2, -1.2), .55, sand='FFC53A')
    sparkles(0, .2, 1.8, 4, .25, 6)

@icon('7A4FD0')
def Lucky2():
    poly(star_pts(1, .62, 5), .7, 'A06BE8', (0, 0, 0), (0, 0, 0), 2.1, bevel=.28, rough=.7)
    poly(star_pts(1, .62, 5), .1, 'C9A2FF', (0, -.45, 0), (0, 0, 0), 1.55, bevel=.05, rough=.6)
    coin((-.1, -.75, -.1), .8); clock((.95, -.95, -.85), .5)
    sparkles(0, 0, 2.3, 5, .25, 3)

# ---------- éclosion / temps ----------
@icon('F5A623')
def Fast():
    egg(2, (0, 0, -1.4), 2.8, tint='FFFFFF'); bolt((.7, -1.0, .2), 1.5, 'FFE23A'); speed_lines(-2.4, .2, 4, 1.4)

@icon('F2E04A')
def InstantHatch():
    poly(star_pts(1, .55, 9), .1, 'FFFFFF', (0, .8, .1), (0, 0, 0), 2.6, bevel=0, emit=3.0)
    shell((0, 0, -1.0), 1.0, 'bottom', tex='oeuf_r1', sc=(1, 1, 1.15))
    pet('PetPoussin_v2', (0, -.05, -.6), (0, 0, 0), h=1.8)
    shell((-1.4, -.2, .9), .8, 'top', rot=(0, -40, 20), tex='oeuf_r1', sc=(1, 1, .9))
    shell((1.5, -.2, .6), .7, 'top', rot=(0, 50, -10), tex='oeuf_r1', sc=(1, 1, .9))
    bolt((1.7, -.8, 1.5), .5); sparkles(0, .3, 2.3, 6, .3, 2)

@icon('F2A33A')
def CalendarCatchup():
    box((0, 0, 0), (3.0, .3, 3.2), 'FFFFFF', bevel=.1, rough=.5)
    box((0, -.17, 1.2), (3.0, .2, .8), 'E04E4E', bevel=.06, rough=.5)
    for x in (-.8, .8): torus((x, -.25, 1.6), .22, .06, 'D8D8E0', rot=(0, 0, 0), metal=.8, rough=.3); 
    for r in range(3):
        for c in range(4):
            hot = (r == 1 and c == 1)
            box((-1.05 + c * .7, -.2, .45 - r * .7), (.5, .08, .5), 'F7B82E' if hot else 'CFE8E8', bevel=.04, emit=1.2 if hot else 0, rough=.4)
    arc((0.3, -.5, -.7), 1.4, .09, 20, 250, '1FB7A5', rough=.35)
    star((-1.6, -.5, 1.9), .4, GOLD, metal=.5)

@icon('F25A3A', fill=0.8)
def StreakRestore():
    fl = [(0, 1.7), (.55, .9), (.9, .3), (.8, -.6), (.4, -1.2), (-.4, -1.2), (-.85, -.6), (-.9, .2), (-.45, .6), (-.3, 1.0)]
    poly(fl, .6, 'FF8A1F', (0, 0, 0), bevel=.2, emit=1.0, rough=.4)
    poly([(x * .62, z * .62 - .25) for x, z in fl], .5, 'FFD23A', (0, -.15, 0), bevel=.15, emit=1.5, rough=.4)
    heart((0, -.55, -.35), .65, 'FF5A7A')
    box((0, -.95, -.35), (1.5, .12, .36), 'FFFFFF', rot=(0, 30, 0), bevel=.03, rough=.6)
    box((0, -1.0, -.35), (.36, .12, 1.0), 'FFFFFF', rot=(0, 30, 0), bevel=.03, rough=.6)
    sparkles(0, .2, 2.0, 5, .25, 3, col='FFE29A')


def keyhole(loc, s=1.0, col='FFD866'):
    import math as m
    pts = [(.0 + .32 * m.cos(2 * m.pi * i / 20), .38 + .32 * m.sin(2 * m.pi * i / 20)) for i in range(20)]
    poly(pts, .16 * s, col, loc, scale=s, bevel=.02 * s, metal=.8, rough=.3)
    poly([(-.15, .3), (.15, .3), (.28, -.45), (-.28, -.45)], .16 * s, col, loc, scale=s, bevel=.02 * s, metal=.8, rough=.3)

def feather_wing(loc, side=1, s=1.0, col='FFFFFF', rot=(0, 0, 0)):
    with grp(loc, rot, s):
        for i in range(5):
            sphere((side * (.6 + i * .42), 0, .95 - i * .24), 1.0, col, sc=(.95 - i * .08, .13, .26), rot=(0, side * (-8 - i * 7), 0), rough=.5)
            sphere((side * (.5 + i * .4), .03, .78 - i * .24), 1.0, 'FFE9B0', sc=(.85 - i * .08, .1, .22), rot=(0, side * (-8 - i * 7), 0), rough=.5)

def chain_band(z, R, n=14, col='1E1E26', sc=1.0):
    for i in range(n):
        a = 2 * math.pi * i / n
        torus((R * math.cos(a), R * math.sin(a), z), .17 * sc, .05 * sc, col, rot=(90 if i % 2 else 0, 0, math.degrees(a) + 90), metal=.8, rough=.35)

# ---------- passes / collection ----------
@icon('7A4FD0', fill=0.86)
def Collector():
    with grp((0, 0, -.7), (-18, 0, 0)):
        box((-1.35, 0, 0), (2.5, .2, 2.5), 'F5ECD7', rot=(0, 0, 8), bevel=.06, rough=.6)
        box((1.35, 0, 0), (2.5, .2, 2.5), 'F5ECD7', rot=(0, 0, -8), bevel=.06, rough=.6)
        box((0, .08, -.1), (.3, .3, 2.6), '3E2470', bevel=.05)
        box((-1.4, .15, -.05), (2.7, .1, 2.7), '5A3399', rot=(0, 0, 8), bevel=.05, rough=.5)
        box((1.4, .15, -.05), (2.7, .1, 2.7), '5A3399', rot=(0, 0, -8), bevel=.05, rough=.5)
    pet('PetRenard_v2', (-1.6, -.5, -.55), (0, 0, 0), h=1.2)
    pet('PetPanda_v2', (0, -.9, -.8), (0, 0, 0), h=1.35)
    pet('PetHibou_v2', (1.6, -.5, -.55), (0, 0, 0), h=1.2)
    star((0, -.6, 1.7), .55, GOLD, metal=.7); sparkles(0, .5, 2.4, 6, .25, 7)

@icon('F28A2E')
def EggBagPlus():
    with grp((0, 0, -1.4)):
        sphere((0, 0, .9), 1.2, 'A86A32', sc=(1.15, .8, .85), rough=.7)
        box((0, -.85, .8), (1.9, .12, 1.2), '8A5224', bevel=.08, rough=.7)
        box((0, -.95, .95), (.4, .1, .5), GOLD, metal=.8, rough=.3, bevel=.04)
        torus((0, 0, 1.75), 1.0, .08, '6E4C2E', rot=(90, 0, 0), rough=.7)
    egg(3, (-.6, -.1, -.1), 1.6, tint='8FD870'); egg(4, (.35, -.3, -.2), 1.7); egg(1, (.9, .1, -.15), 1.4, tint='FFB070'); egg(7, (-.05, .2, .1), 1.6, tint='7FB0FF')
    plus_badge((1.65, -1.1, 1.5), .6); sparkles(0, 0, 2.3, 5, .25, 11)

@icon('4CB85A')
def ExtraSlots():
    for x in (-1.2, 1.2):
        for z in (-1.9, .3):
            nest((x, 0, z), .95)
    plus_badge((0, -.9, .0), .85, col=GOLD); sparkles(0, 0, 2.5, 6, .25, 4)

@icon('F2B93A', fill=0.88)
def VipBase():
    fbx('houses_v2/house_l3_v2.fbx', (0, 0, -1.9), (0, 0, 0), height=3.6)
    crown((0, -.3, 1.7), .8); sparkles(0, .6, 2.6, 6, .28, 5)
    for sx in (-1, 1):
        egg(5, (sx * 2.3, -1.4, -1.55), 1.4, tint='FFE08A')
        sphere((sx * 2.3, -1.4, -.85), 1.1, 'FFF0A0', rough=.1, alpha=.22, emit=.3)
        torus((sx * 2.3, -1.4, -.85), 1.12, .06, GOLD, rot=(90, 0, 0), metal=.8, rough=.3)

@icon('D8433A', fill=0.88)
def ArenaTickets():
    ticket((-.1, .2, .5), (3.8, 2.0), 'E04040', (0, 0, 20))
    ticket((.1, -.25, -.6), (3.8, 2.0), 'E04040', (0, 0, -14))
    poly(shield_pts(.7), .16, 'FFD866', (.9, -.7, -.7), (0, 0, -14), 1.1, bevel=.04, metal=.7, rough=.3)
    sword((.9, -.95, -.65), .85, (0, 0, -14))
    star((-1.3, -.5, 1.0), .32, 'FFD866'); sparkles(0, 0, 2.4, 5, .25, 6)

@icon('1F3A8A', fill=0.8)
def RemoteSteal():
    pet('pet_corbeau_couronne_v2', (0, 0, -.6), (0, 0, 0), h=2.8)
    egg(2, (0, -.35, -1.45), 1.1, tint='FFE0B0'); sparkles(0, 0, 2.4, 5, .28, 9, col='C9D8FF')

@icon('1F3A8A', fill=0.86)
def RemoteStealPack():
    pet('pet_corbeau_couronne_v2', (0, -1.0, -.8), (0, 0, 0), h=2.2)
    pet('pet_corbeau_couronne_v2', (-2.0, .6, .6), (0, 0, 8), h=1.9); pet('pet_corbeau_couronne_v2', (2.0, .6, .6), (0, 0, -8), h=1.9)
    egg(2, (0, -1.1, -1.45), .95, tint='FFE0B0'); sparkles(0, 0, 2.8, 5, .28, 9, col='C9D8FF')

@icon('2FB45A', fill=0.8)
def Revive():
    poly(shield_pts(1.0), .5, '6C7A94', (0, 0, -.35), bevel=.1, metal=.4, rough=.45, scale=1.45)
    poly(shield_pts(.7), .3, '8B9BB8', (0, -.25, -.35), bevel=.06, metal=.4, rough=.45, scale=1.2)
    poly([(-.05, 1.3), (.2, .6), (-.15, .2), (.15, -.4), (-.2, -1.1), (-.05, -1.2), (.28, -.4), (-.05, .2), (.3, .6)], .2, '2A2F3E', (-.2, -.5, -.3), bevel=0, rough=.6, scale=1.0)
    heart((0, -.6, 1.6), 1.0, 'FF4A66', emit=1.5)
    for (x, z, sz) in ((-1.5, 1.3, .35), (1.5, .6, .3), (-1.2, -.5, .25), (1.3, 1.8, .28)):
        poly(plus_pts(1, .34), .1, '5CFF8A', (x, -.5, z), scale=sz, bevel=0, emit=3.0)

# ---------- poses de victoire (même pet rond) ----------
def _emote_pet(rot=(0, 0, 0), loc=(0, 0, -1.2), h=2.6, name='PetLion_v2'):
    pet(name, loc, rot, h=h)

@icon('F46AA8', fill=0.84)
def EmoteVictory1():
    _emote_pet((0, 0, 8), (0, 0, -.6), name='PetLion_v2')
    import random; rnd = random.Random(2)
    for i in range(22):
        box((rnd.uniform(-2.4, 2.4), rnd.uniform(-.6, .3), rnd.uniform(-.3, 3.0)), (.16, .04, .3), ['FF4A66', 'FFD23A', '3ABAF0', '5CE07A', 'FFFFFF'][i % 5], rot=(rnd.uniform(0, 90), rnd.uniform(0, 90), rnd.uniform(0, 180)), bevel=0, emit=.6)
    sparkles(0, 1, 2.4, 4, .28, 1)

@icon('D23AB8', fill=0.84)
def EmoteVictory2():
    _emote_pet((0, 0, 35), (0, 0, -1.2), name='PetDragon_v2')
    arc((0, 0, 0.2), 2.0, .09, -30, 250, 'FFE7FB', emit=2.0, rough=.4, rot=(0, 0, 0))
    for i in range(5): star((1.9 * math.cos(math.radians(30 + i * 60)), -.4, .2 + 1.9 * math.sin(math.radians(30 + i * 60))), .3 + i * .03, 'FFE23A', emit=1.2)

@icon('3A7AF0', fill=0.84)
def EmoteVictory3():
    _emote_pet((0, 0, -15), (0, 0, -1.2), name='PetLicorne_v2')
    poly([(-.7, 1.2), (.7, 1.2), (1.6, -1.2), (-1.6, -1.2)], .1, 'E8344A', (0, .45, -.1), bevel=.03, rough=.6, tex=None)
    sphere((-.55, -.1, 1.45), .22, GOLD, metal=.8, rough=.3); sphere((.55, -.1, 1.45), .22, GOLD, metal=.8, rough=.3)
    star((0, -.9, 2.5), .45, GOLD, metal=.5); sparkles(0, .6, 2.6, 5, .25, 4)

@icon('F5C72A', fill=0.84)
def EmoteVictory4():
    _emote_pet((0, 0, -20), (0, 0, -1.2), name='pet_pegase_v2')
    for (x, z, s) in ((-2.0, 1.2, .8), (2.0, 1.7, .9), (-1.4, 2.4, .6), (1.6, .3, .6)):
        sphere((x, -.2, z), .28 * s, '2A2A3A', sc=(1.2, 1, .9)); box((x + .24 * s, -.2, z + .5 * s), (.07 * s, .07, 1.0 * s), '2A2A3A', bevel=0)
        poly([(0, 0), (.5, -.15), (.5, -.35), (0, -.2)], .08, '2A2A3A', (x + .27 * s, -.2, z + 1.0 * s), scale=s * 1.0, bevel=0)

@icon('F2B93A', fill=0.84)
def EmoteVictory5():
    _emote_pet((0, 0, 0), (0, 0, -1.6), 2.4, name='pet_phenix_solaire_v2')
    with grp((0, -.5, 1.55)):
        cyl((0, 0, -.35), .13, .6, GOLD, metal=.85, rough=.28); cyl((0, 0, -.7), .42, .12, GOLD_D, metal=.85, rough=.3)
        cyl((0, 0, .25), .5, .6, GOLD, r2=.34, metal=.85, rough=.25)
        for sg in (-1, 1): torus((sg * .5, 0, .35), .22, .045, GOLD, rot=(0, 0, 0), metal=.85, rough=.3)
    sparkles(0, .6, 2.6, 6, .3, 7)

@icon('F5902E', fill=0.84)
def EmoteVictory6():
    poly(star_pts(1, .55, 12), .1, 'FFF0A0', (0, .8, .2), (0, 0, 0), 3.0, bevel=0, emit=2.2)
    _emote_pet((0, 0, 20), (0, 0, -1.3), name='pet_cerbere_v2')
    star((-1.9, -.4, 1.2), .4, 'FFE23A', emit=1.0); star((1.9, -.4, 1.5), .35, 'FFE23A', emit=1.0); star((1.6, -.4, -.5), .25, 'FFFFFF', emit=1.0)

# ---------- œufs ----------
def _halo(col, r=2.0, z=0., y=.6, e=1.2, a=.6):
    sphere((0, y, z), r, col, sc=(1, .15, 1), emit=e, alpha=a, rough=.3)

@icon('E8C25A', fill=0.88)
def EggDivine():
    egg(10, (0, 0, -1.7), 3.4)
    feather_wing((-.5, .15, .2), -1, .95); feather_wing((.5, .15, .2), 1, .95)
    torus((0, 0, 2.0), .8, .12, 'FFE23A', rot=(80, 0, 0), emit=4.0, rough=.3); sparkles(0, .3, 2.7, 7, .3, 3, col='FFFFFF')

@icon('7C7C8A')
def EggExclusive():
    egg(9, (0, 0, -1.6), 3.2)
    crown((0, -.0, 1.65), .55); sparkles(0, 0, 2.5, 5, .26, 5, col='FFFFFF')

@icon('5EC25A')
def EggR2(): egg(1, (0, 0, -1.6), 3.2, tint='A8F08A'); sparkles(0, 0, 2.5, 4, .25, 2)
@icon('3A8AF0')
def EggR3(): egg(7, (0, 0, -1.6), 3.2, tint='7FA8FF'); sparkles(0, 0, 2.5, 4, .25, 2)
@icon('7A3AD0')
def EggR4(): egg(4, (0, 0, -1.6), 3.2); sparkles(0, 0, 2.5, 5, .26, 3, col='FFE9A0')
@icon('F2B93A')
def EggR5():
    egg(5, (0, 0, -1.7), 3.1, tint='FFE9A0'); crown((0, -.0, 1.5), .5); sparkles(0, 0, 2.5, 6, .28, 6)
@icon('25C2D8')
def EggR7():
    egg(7, (0, 0, -1.6), 3.2)
    for (x, y, r) in ((-1.5, -.4, 1.3), (1.5, -.3, 1.0), (-.9, -.9, .8), (1.0, -.9, .7)):
        gl(cone((x, y, -1.6 + r * .5), r * .28, r, 'BFF3FF', rot=(0, 0, 0), seg=6), 'BFF3FF')
    sparkles(0, 0, 2.5, 5, .26, 8, col='E8FFFF')
@icon('7A1F6A')
def EggSecret():
    torus((0, .35, 0), 2.2, .12, 'FF4AD0', rot=(90, 0, 0), emit=3.5, rough=.3)
    torus((0, .4, 0), 2.55, .07, '8AD8FF', rot=(90, 0, 0), emit=3.0, rough=.3); torus((0, .4, 0), 2.35, .06, 'FFE23A', rot=(90, 0, 0), emit=3.0, rough=.3)
    egg(8, (0, 0, -1.6), 3.2, tint='9A3A8A'); keyhole((0, -1.2, .1), .85)
@icon('B0262A')
def ExclusiveEgg():
    egg(6, (0, 0, -1.6), 3.2); chain_band(-.35, 1.25, 14, sc=1.2); chain_band(.45, 1.15, 14, sc=1.1)
    import random; rnd = random.Random(4)
    for i in range(9):
        sphere((rnd.uniform(-1.8, 1.8), rnd.uniform(-.8, .5), rnd.uniform(-1.6, 1.9)), .09, 'FFAA33', emit=5.0)

# ---------- tapis / vitesse / pluie ----------
@icon('F2B93A', fill=0.9)
def GoldenBelt():
    conveyor((0, 0, -1.4), 5.0, 1.0, base='F7B82E')
    egg(1, (-1.5, 0, -.65), 1.6, tint='FFFFFF'); egg(4, (0, 0, -.65), 1.6); egg(3, (1.5, 0, -.65), 1.6, tint='8FD870'); sparkles(0, .2, 2.7, 7, .28, 2)
@icon('2AA7A0', fill=0.86)
def PrivateBelt():
    box((0, .9, -.4), (4.4, .25, 3.0), 'E8D8B8', rough=.8, bevel=.05); box((-2.1, .0, -.4), (.25, 1.8, 3.0), 'E8D8B8', rough=.8, bevel=.05)
    box((0, 0, -1.9), (4.6, 2.2, .2), '8A6A44', rough=.8, bevel=.04, tex='bois')
    conveyor((0, -.1, -1.8), 3.4, 1.0, base='2AA7A0')
    egg(4, (0, -.1, -1.05), 1.5); sparkles(0, 0, 2.5, 4, .25, 5)
@icon('3A8AD8', fill=0.84)
def ServerLuck():
    cloud((0, 0, 1.4), 1.0, col='F4F8FF')
    import random; rnd = random.Random(5)
    for i in range(9): coin((rnd.uniform(-1.9, 1.9), -.4 + rnd.uniform(-.3, .2), rnd.uniform(-1.0, .5)), .45, tilt=(0, rnd.uniform(-30, 30), rnd.uniform(-20, 20)))
    for x, c in ((-1.7, 'FFD23A'), (0, 'FF7A5C'), (1.7, '6BE39A')):
        cone((x, -.3, -2.1), .5, 1.0, c, rot=(0, 0, 0)); sphere((x, -.3, -1.35), .33, c)

@icon('1CC6E8', fill=0.9)
def Speed():
    sneaker((.4, 0, -1.2), 1.2, '33C4F0', (0, 0, 8)); speed_lines(-3.0, .2, 4, 1.0)

# ---------- packs ----------
@icon('F2B93A')
def BundleLegend():
    pet('PetLion_v2', (-2.4, .3, -1.7), (0, 0, -25), h=2.6); pet('PetTigre_v2', (2.4, .3, -1.7), (0, 0, 25), h=2.6)
    pet('PetLicorne_v2', (0, 1.2, -1.7), (0, 0, 0), h=3.4)
    egg(5, (0, -1.0, -2.0), 2.4, tint='FFD060'); sparkles(0, .5, 3.1, 7, .3, 6)

@icon('6A3AC8')
def BundleRoyal():
    chest((0, 0, -1.9), 1.15)
    egg(4, (-.95, -.1, -.6), 1.8); egg(5, (.95, -.1, -.6), 1.8, tint='FFE9A0'); egg(10, (0, .2, -.35), 1.9)
    crown((0, -1.0, 1.9), .5); coins_pile((0, -1.9, -1.9), .35, 6, 1.3, 2); sparkles(0, .6, 2.9, 7, .3, 3)
@icon('3A68C8')
def BundleRoyalNoPass():
    chest((0, 0, -1.9), 1.15, body='2F5FA8', trim='D8DEEA')
    egg(4, (-.95, -.1, -.6), 1.8); egg(7, (.95, -.1, -.6), 1.8); egg(2, (0, .2, -.35), 1.9, tint='C8E0FF')
    coins_pile((0, -1.9, -1.9), .35, 6, 1.3, 2); sparkles(0, .6, 2.9, 6, .3, 3, col='E8F0FF')
@icon('3AA0F0')
def StarterPack():
    gift_crate((0, 0, -1.6), 1.2)
    egg(7, (-1.0, -.2, -.35), 1.7, tint='6FA0FF'); egg(3, (.15, .1, -.35), 1.8, tint='9FC0FF'); egg(7, (.95, -.5, -.35), 1.7, tint='5A90F0')
    coins_pile((1.6, -1.6, -1.75), .35, 6, 1.1, 4); sparkles(0, .6, 2.5, 5, .28, 3)

# ---------- passe de combat ----------
@icon('7A3FD0')
def SeasonPremium():
    banner((0, 0, -.2), 1.25)
    star((0, -.3, -.2), .75, GOLD, metal=.7); crown((0, -.3, 1.1), .5)
    sparkles(0, 0, 2.7, 6, .3, 9)
@icon('7A3FD0', fill=0.88)
def SeasonPremiumPlus():
    steps((.9, .3, -1.6), 10, .3, .17, 1.0, col='9A5AF0', glow='E0C8FF', s=1.0)
    banner((-1.1, -.6, .0), .85, rot=(0, 0, 0)); star((-1.1, -.8, .0), .5, GOLD, metal=.7); crown((-1.1, -.8, 1.0), .35)
    sparkles(0, 0, 2.8, 5, .28, 9)
@icon('3A8AD8', fill=0.88)
def SeasonUpgradePlus():
    steps((0, 0, -1.4), 10, .38, .2, 1.4, col='3A8AD8', glow='AEE8FF')
    arrow_up((-1.5, -.9, 1.4), 1.1, '9FE8FF', (0, 0, 35)); sparkles(0, 0, 2.7, 4, .25, 3, col='E0F8FF')

SZ = int(os.environ.get('SZ', '640')); SAMPLES = int(os.environ.get('SAMPLES', '32'))
def run(keys):
    for k in keys:
        f, bgc, cam = R[k]
        reset(); setup_render(SZ, SZ, SAMPLES); world((.8, .82, .9), .9); lights()
        f(); shadow_floor()
        fit_camera(**{**dict(dirv=(-.22, -1, .32), fill=.74, lens=85), **cam})
        fg = f'{TMP}/{k}_fg.png'; render(fg)
        comp.compose(fg, f'{OUT}/{k}.png', bgc, 512)
        print('OK', k, flush=True)

if __name__ == '__main__':
    ks = sys.argv[1:] or list(R)
    run(ks)
