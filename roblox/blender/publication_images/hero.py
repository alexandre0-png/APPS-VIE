"""Icône du jeu, 5 miniatures 1920x1080, bannière 1500x500 (rendu Cycles, assets du dépôt)."""
import sys, os, math, random
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from props import *
import comp
from PIL import Image

OUT = os.environ.get('OUT', os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..', 'publication', 'images')))
TMP = os.environ.get('TMPD', '/tmp/pubimg'); os.makedirs(TMP, exist_ok=True); os.makedirs(OUT, exist_ok=True)
SC = float(os.environ.get('SCALE', '1')); SAMPLES = int(os.environ.get('SAMPLES', '48'))
SKY_DAY = [(0.0, 'F6D9A0'), (0.1, 'D2E6F0'), (0.45, '7DB8EC'), (1.0, '3F82D4')]
SKY_GOLD = [(0.0, 'FFC070'), (0.1, 'FFDDB0'), (0.4, 'A8C8F0'), (1.0, '4A80CC')]
R = {}
def scene(f): R[f.__name__] = f; return f

def base(w, h, sky=SKY_GOLD, wstr=1.0, sun=4.5, az=-40, el=32):
    reset(); setup_render(int(w * SC), int(h * SC), SAMPLES, transparent=False)
    world(gradient=sky, strength=wstr); sun_at(az, el, sun)
    fl = bpy.data.lights.new('f', 'AREA'); fl.energy = 30000; fl.size = 80; fl.color = (.8, .88, 1)
    o = bpy.data.objects.new('f', fl); bpy.context.collection.objects.link(o); o.location = (60, -80, 80); o.rotation_euler = (math.radians(55), 0, math.radians(35))

def trees(pts, kind='tree_oak_a', sc=1.0, seed=1):
    rnd = random.Random(seed)
    for (x, y) in pts:
        fbx(f'trees_v2/{kind}.fbx', (x, y, 0), (0, 0, rnd.uniform(0, 360)), scale=sc * rnd.uniform(.85, 1.2))

def sparkle_field(box, n, sz=(.6, 1.4), seed=1, col='FFF4B0'):
    rnd = random.Random(seed)
    (x0, x1), (y0, y1), (z0, z1) = box
    for i in range(n):
        s = rnd.uniform(*sz); poly([(0, 1), (.2, .2), (1, 0), (.2, -.2), (0, -1), (-.2, -.2), (-1, 0), (-.2, .2)], .1, col, (rnd.uniform(x0, x1), rnd.uniform(y0, y1), rnd.uniform(z0, z1)), (0, 0, 0), s, bevel=0, emit=4.0)

def finish(name, path_png, w, h):
    render(path_png)

# ------------------------------------------------------------------ icône du jeu
def icon_scene():
    shell((0, 0, -1.5), 1.55, 'bottom', tex='oeuf_r1', col='FFD25A', cut=.28, teeth=.3, sc=(1, 1, 1.05))
    pet('PetPoussin_v2', (0, -.1, -.9), (0, 0, 0), h=2.3)
    shell((-1.6, -.4, 1.0), 1.0, 'top', rot=(0, -45, 20), tex='oeuf_r1', col='FFD25A', cut=.28, teeth=.3, sc=(1, 1, .8))
    shell((1.7, -.3, .6), .85, 'top', rot=(0, 55, -15), tex='oeuf_r1', col='FFD25A', cut=.28, teeth=.3, sc=(1, 1, .8))
    sparkles(0, .2, 2.7, 9, .38, 3)

@scene
def icone_jeu():
    S = int(1024 * SC); reset(); setup_render(S, S, SAMPLES, True); world((.85, .88, .95), 1.0); lights(key=3.6)
    icon_scene(); shadow_floor(); fit_camera((-.2, -1, .3), .8, 70)
    fg = f'{TMP}/icone_fg.png'; render(fg)
    comp.compose(fg, f'{OUT}/icone_jeu.png', 'FF9F2E', 512, rays=14)

# ------------------------------------------------------------------ miniature 1 : hub
@scene
def miniature_1():
    base(1920, 1080, SKY_GOLD, 1.0, 5.0, -50, 28)
    ground(600, '78B85A', 'herbe', 8)
    for i in range(-3, 4): fbx('decor/path_tile.fbx', (i * 4.7, -30 + 0, 0.05), (0, 0, 0), scale=1.0)
    for j in range(-6, 12): fbx('decor/path_tile.fbx', (0, -34 + j * 4.7, .05), (0, 0, 0), scale=1.0)
    fbx('hub/hub_kiosk.fbx', (0, 40, 0), (0, 0, 0), scale=1.0)
    fbx('decor/fountain.fbx', (0, 8, 0), (0, 0, 0), scale=1.0)
    fbx('hub/stall_FFBE3C.fbx', (-24, 22, 0), (0, 0, -20)); fbx('hub/stall_E65050.fbx', (24, 22, 0), (0, 0, 20)); fbx('hub/stall_5AAAF0.fbx', (-30, 4, 0), (0, 0, -35))
    fbx('hub/egg_shop.fbx', (30, 4, 0), (0, 0, 35))
    fbx('hub/egg_display.fbx', (-14, -10, 0), (0, 0, 15), scale=1.5); fbx('hub/egg_display.fbx', (14, -10, 0), (0, 0, -15), scale=1.5)
    for x in (-12, 12): fbx('decor/lantern_post.fbx', (x, 22, 0))
    for x in (-40, 40): fbx('decor/flag_banner.fbx', (x, 16, 0))
    trees([(-60, 30), (-52, 52), (-70, 6), (62, 34), (54, 56), (70, 4), (-36, 66), (38, 70), (0, 80), (-20, 78), (22, 82), (-80, 40), (82, 44)], 'tree_oak_a', 1.5, 3)
    trees([(-44, 38), (46, 40), (-64, -10), (66, -12)], 'tree_round', 1.4, 8)
    fbx('groves/forest_border.fbx', (0, 110, 0), (0, 0, 0), scale=2.2)
    for (x, y) in ((-40, -6), (36, -8), (-6, -16)): fbx('decor/flowerbed.fbx', (x, y, 0), (0, 0, 0), scale=1.3)
    # héros : enfant qui court avec un œuf, garde et chien à ses trousses (tiers gauche)
    fbx('pets_v2/pnj/npc_enfant_v2.fbx', (-17, -12, 0), (0, 0, 28), scale=2.2)
    egg(5, (-14.0, -15.0, 7.4), 3.4, tint='FFE08A', rot=(0, 0, 0))
    fbx('pets_v2/pnj/npc_garde_v2.fbx', (-2, -6, 0), (0, 0, 24), scale=2.3)
    pet('PetChien_v2', (-8, -12, 0), (0, 0, 30), h=4.6)
    for (x, y, z) in ((-2, -6, 15.5), ):
        poly([(-.3, 1.2), (.3, 1.2), (.15, -.1), (-.15, -.1)], .5, 'FFD23A', (x, y, z), scale=1.6, bevel=.05, emit=1.5); sphere((x, y, z - 1.6), .5, 'FFD23A', emit=1.5)
    sparkle_field(((-28, -8), (-40, -20), (2, 14)), 7, (.35, .7), 2)
    co = look_cam((-34, -54, 24), (-2, 16, 6), lens=32); dof(co, 66, 9.0)
    render(f'{OUT}/miniature_1.png')

# ------------------------------------------------------------------ miniature 2 : éclosion / œufs
@scene
def miniature_2():
    base(1920, 1080, SKY_GOLD, 1.0, 4.5, -30, 40)
    ground(400, '78C458', 'herbe', 8)
    # estrade en bois
    cyl((0, 0, .5), 17, 1.0, 'E0BC80', tex='bois', seg=48, rough=.7, bevel=.15)
    cyl((0, 0, 1.2), 15.5, .5, 'D8B070', tex='bois', seg=48, rough=.7, bevel=.1)
    order = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]
    tints = {1: None, 2: None, 3: None, 4: None, 6: None, 7: None, 8: None, 9: None, 10: None}
    n = 9; rad = 11.5
    others = [1, 2, 3, 4, 6, 7, 8, 9, 10]
    for i, m in enumerate(others):
        a = math.radians(-60 + 120 * i / (n - 1) + 180 - 180)  # arc derrière
        x = rad * math.sin(math.radians(-70 + 140 * i / (n - 1))); y = 4 + rad * .55 * math.cos(math.radians(-70 + 140 * i / (n - 1)))
        nest((x, y, 1.3), 1.6)
        egg(m, (x, y, 1.7), 4.6)
    nest((0, -3, 1.3), 3.2)
    egg(5, (0, -3, 2.0), 8.0)
    torus((0, -3, 2.3), 5.6, .22, 'FFE08A', rot=(0, 0, 0), emit=3.0)
    pet('PetPoussin_v2', (-10, -11, 1.3), (0, 0, 20), h=5.2); pet('PetLapin_v2', (10.5, -10, 1.3), (0, 0, -20), h=5.5)
    pet('PetPanda_v2', (-5, -14, 1.3), (0, 0, 8), h=3.4); pet('PetChat_v2', (5.5, -14.5, 1.3), (0, 0, -8), h=3.4)
    shell((-13, -4, 1.3), 1.8, 'bottom', tex='oeuf_r5', col='FFE9A0', cut=.3, teeth=.3)
    shell((13, -5, 1.3), 1.6, 'bottom', tex='oeuf_r7', cut=.3, teeth=.3)
    shell((-2.5, -9, 4.2), 1.2, 'top', rot=(10, 30, 20), tex='oeuf_r5', col='FFE9A0', cut=.3, teeth=.3, sc=(1, 1, .8))
    sparkle_field(((-18, 18), (-12, 8), (6, 20)), 16, (.4, .9), 4)
    trees([(-40, 40), (-24, 52), (30, 46), (46, 34), (0, 60), (-55, 20), (58, 14)], 'tree_oak_a', 2.0, 5)
    co = look_cam((0, -52, 17), (0, 0, 7), lens=40); dof(co, 52, 7.0)
    render(f'{OUT}/miniature_2.png')

# ------------------------------------------------------------------ miniature 3 : créatures mythiques
@scene
def miniature_3():
    base(1920, 1080, [(0.0, 'FFB070'), (0.12, 'F0A0B8'), (0.45, '8A78D0'), (1.0, '3A3E98')], .8, 3.0, -30, 30)
    ground(400, '4E7A52', 'herbe', 8)
    cyl((0, 6, .6), 34, 1.2, 'B8AE98', tex='pierre', seg=64, rough=.8, bevel=.2)
    cyl((0, 6, 1.4), 31, .5, 'D8CEB8', tex='pierre', seg=64, rough=.8, bevel=.1)
    cast = [('pet_dragon_celeste_v2', 'FFFFFF', 11), ('pet_phenix_solaire_v2', 'FFD23A', 9), ('pet_qilin_sacre_v2', 'FF7ADA', 9),
            ('pet_titan_de_l_orage_v2', '5AD8FF', 10), ('pet_seraphin_lion_v2', 'FFE08A', 9), ('pet_renard_a_neuf_queues_v2', 'FF9A4A', 8),
            ('pet_dragon_de_cristal_v2', '7AFFE8', 9), ('pet_pegase_v2', 'C8B0FF', 9), ('PetKraken_v2', 'F2B93A', 8)]
    pos = [(0, 20, 0), (-14, 15, 20), (14, 15, -20), (-27, 8, 40), (27, 8, -40), (-8, 2, 10), (8, 2, -10), (-20, -7, 30), (20, -7, -30)]
    for (nm, col, h), (x, y, rz) in zip(cast, pos):
        torus((x, y, 1.9), h * .55, .28, col, emit=4.0, rough=.3)
        cyl((x, y, 1.75), h * .55, .1, col, emit=1.2, alpha=.5, seg=40)
        pet(nm, (x, y, 1.9), (0, 0, rz), h=h)
    sparkle_field(((-34, 34), (-10, 30), (3, 26)), 26, (.45, 1.0), 6)
    for x in (-30, 30): fbx('decor/lantern_post.fbx', (x, 22, 1.4), scale=1.4)
    trees([(-60, 60), (-35, 70), (40, 68), (65, 54), (0, 82)], 'tree_sakura', 2.4, 3)
    co = look_cam((0, -54, 15), (0, 8, 8), lens=29); dof(co, 60, 10.0)
    render(f'{OUT}/miniature_3.png')

# ------------------------------------------------------------------ miniature 4 : base + château
@scene
def miniature_4():
    base(1920, 1080, SKY_DAY, 1.0, 5.0, -40, 33)
    ground(900, '7CC95E', 'herbe', 8)
    fbx('houses_v2/base_level8_v2.fbx', (0, 70, 0), (0, 0, 0), scale=1.5)
    for j in range(-4, 14): fbx('decor/path_tile.fbx', (0, -10 + j * 4.7, .05), (0, 0, 0), scale=1.4)
    fbx('houses_v2/house_l5_v2.fbx', (-62, 14, 0), (0, 0, 20), scale=.62)
    fbx('houses_v2/house_l7_v2.fbx', (62, 12, 0), (0, 0, -20), scale=.62)
    fbx('houses_v2/house_l4_v2.fbx', (-110, 60, 0), (0, 0, 40), scale=.6); fbx('houses_v2/house_l6_v2.fbx', (112, 54, 0), (0, 0, -40), scale=.6)
    for x in (-14, 14):
        fbx('decor/lantern_post.fbx', (x, 0, 0), scale=1.5); fbx('decor/flag_banner.fbx', (x * 1.8, 40, 0), scale=1.8)
    fbx('decor/fountain.fbx', (0, 36, 0), (0, 0, 0), scale=1.2)
    trees([(-52, 10), (54, 6), (-100, 30), (102, 28), (-136, 20), (136, 30), (-80, 110), (84, 112)], 'tree_oak_a', 2.6, 3)
    trees([(-70, 60), (72, 62)], 'tree_round', 2.2, 4)
    fbx('groves/forest_border.fbx', (0, 220, 0), (0, 0, 0), scale=4.5)
    # hérauts : pets et garde au premier plan
    pet('PetLion_v2', (-9, -26, 0), (0, 0, 20), h=6.5); pet('PetDragon_v2', (9, -28, 0), (0, 0, -20), h=6.5); pet('PetLicorne_v2', (0, -33, 0), (0, 0, 0), h=7.5)
    fbx('pets_v2/pnj/npc_garde_v2.fbx', (-26, -18, 0), (0, 0, 15), scale=2.2)
    sparkle_field(((-22, 22), (-40, -20), (2, 18)), 8, (.6, 1.2), 9)
    co = look_cam((0, -105, 30), (0, 40, 30), lens=32); dof(co, 130, 14.0)
    render(f'{OUT}/miniature_4.png')

# ------------------------------------------------------------------ miniature 5 : combat / arène
@scene
def miniature_5():
    base(1920, 1080, [(0.0, 'FFD9A8'), (0.1, 'FFE6C0'), (0.4, '9CC8F0'), (1.0, '4A86D2')], 1.0, 5.0, -30, 40)
    ground(500, 'D8C08C', 'terre', 8)
    cyl((0, 0, .3), 36, .6, 'E8CF9A', tex='terre', seg=80, rough=.95)
    rnd = random.Random(3)
    # gradins en demi-cercle derrière
    for k in range(4):
        r0 = 38 + k * 6; hh = 4 + k * 4
        n = 40
        for i in range(n):
            a = math.radians(-165 + 150 * i / (n - 1) + 180 - 180)
            a = math.radians(15 + 150 * i / (n - 1))
            x, y = r0 * math.cos(a), r0 * math.sin(a)
            box((x, y, hh / 2), (4.6, 6.6, hh), ['B0A082', 'A09070'][k % 2], rot=(0, 0, math.degrees(a) + 90), bevel=.2, tex='pierre', rough=.85)
            c = rnd.choice(['E8344A', 'FFD23A', '3ABAF0', '5CE07A', 'FF8A3A', 'FFFFFF', 'B05AE8'])
            sphere((x * .985, y * .985, hh + 1.0), 1.05, c, sc=(1, 1, 1.1)); sphere((x * .985, y * .985, hh + 2.45), .62, 'F2C9A0')
    fbx('arena/arena_gate.fbx', (0, 44, .0), (0, 0, 0), scale=2.2)
    for x in (-30, -18, 18, 30): fbx('decor/flag_banner.fbx', (x, 22, 0), scale=2.0)
    # combattants
    pet('pet_dragon_de_lave_v2', (-17, -2, .6), (0, 0, 90), h=12)
    pet('pet_loup_de_glace_v2', (17, -2, .6), (0, 0, -90), h=12)
    for i in range(26):  # étincelles feu / glace
        sphere((-9 + rnd.uniform(-4, 4), -2 + rnd.uniform(-3, 3), rnd.uniform(3, 16)), rnd.uniform(.2, .55), 'FF8A1F', emit=8.0)
        sphere((9 + rnd.uniform(-4, 4), -2 + rnd.uniform(-3, 3), rnd.uniform(3, 16)), rnd.uniform(.2, .55), '7AE8FF', emit=8.0)
    poly([(0, 1.6), (.35, .35), (1.6, 0), (.35, -.35), (0, -1.6), (-.35, -.35), (-1.6, 0), (-.35, .35)], .3, 'FFFFFF', (0, -4, 9), (0, 0, 0), 3.0, bevel=0, emit=6.0)
    co = look_cam((0, -64, 14), (0, 10, 8), lens=32); dof(co, 66, 9.0)
    render(f'{OUT}/miniature_5.png')

# ------------------------------------------------------------------ bannière 1500x500
@scene
def banniere():
    base(1500, 500, [(0.0, 'FFD9A0'), (0.12, 'B8DCF6'), (0.45, '78B4EC'), (1.0, '4A8AD8')], 1.0, 4.5, -35, 35)
    ground(300, '7CC95E', 'herbe', 8, z=-.0)
    # étagère en bois le long du bas
    box((0, 0, 0), (140, 6, 2.6), 'A87C3E', tex='bois', bevel=.3, rough=.7); box((0, -3.2, -.4), (140, .8, 1.2), '7A5224', tex='bois', bevel=.15)
    xs = [-48 + i * 6.6 for i in range(10)]
    ms = [1, 2, 3, 4, 6, 7, 8, 9, 5, 10]
    for x, m in zip(xs, ms):
        nest((x, -.3, 1.3), .85); egg(m, (x, -.3, 1.6), 5.2)
    # grand œuf éclos à droite
    shell((36, -2, 1.3), 4.0, 'bottom', tex='oeuf_r1', col='FFD25A', cut=.28, teeth=.3)
    pet('PetPoussin_v2', (36, -2.2, 2.4), (0, 0, 0), h=8.0)
    shell((30.5, -5, 5), 2.4, 'top', rot=(0, -50, 20), tex='oeuf_r1', col='FFD25A', cut=.28, teeth=.3, sc=(1, 1, .8))
    shell((42, -5, 4), 2.0, 'top', rot=(0, 55, -10), tex='oeuf_r1', col='FFD25A', cut=.28, teeth=.3, sc=(1, 1, .8))
    sparkle_field(((26, 46), (-8, 2), (4, 18)), 10, (.5, 1.0), 5)
    for (x, z, s) in ((-30, 30, 1.0), (-4, 34, .7), (-50, 26, .8)): cloud((x, 60, z), s * 3.2)
    trees([(-90, 60), (-70, 70), (80, 66), (100, 60)], 'tree_oak_a', 2.6, 2)
    sphere((-20, 140, 55), 14, 'FFF3B0', emit=6.0)
    co = look_cam((-2, -60, 11), (-2, 0, 14), lens=22); dof(co, 62, 16.0)
    render(f'{OUT}/banniere.png')

if __name__ == '__main__':
    for k in (sys.argv[1:] or list(R)):
        R[k](); print('OK', k, flush=True)
