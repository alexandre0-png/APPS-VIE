import math, os, sys
sys.path.insert(0, "/home/user/APPS-VIE/jeu-2-rodeo/blender")
from v8_kit_publication import box, dust, ground, hex_lin, lasso, load, render, reset, rider, setup, sphere
reset()
ground(hex_lin("C9B25E"))
box((0, 20, 0.02), (30, 120, 0.04), hex_lin("E2BE7E"))
load("decor/decor_baobab", (-15, 24, 0), 20, 1.5)
load("decor/decor_acacia_a", (24, 30, 0), 0, 1.1)
load("decor/decor_rock_big", (22, 14, 0), 40, 1.0)
load("decor/decor_rock_small", (-6.5, 3, 0), 10, 0.8)
load("animaux_base/animal_zebra", (-4.5, 14, 0), 160, 1.1)
load("animaux_base/animal_zebra", (4.2, 18, 0), 200, 1.1)
load("animaux_base/animal_buffalo", (0, 0, 0), 26, 1.25, tilt=(0, 0))
rider((0.1, 0.25, 1.35), 26, 0.5)
dust((0, 2.4, 0.1), n=8, spread=1.1, size=0.34, seed=7)
dust((-0.6, -0.4, 0.1), n=4, spread=0.5, size=0.22, seed=3)
setup(res=(1024, 1024), cam_loc=(-2.9, -6.0, 0.42), target=(0.0, 0.0, -0.05), lens=36, sun_rot=(62, 0, -48),
      sun_e=5.5, sun_col=(1.0, 0.78, 0.52), sky_e=0.8, sky_col=(0.75, 0.8, 1.0), samples=64)
print(render(sys.argv[1]))
