# arena_gate : arche large 16x12, pivot au sol, face -Y (=-Z Roblox). Pieces Arche, Lanterne (Neon), Pancarte.
import sys, os
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from lib_tex2 import *
import lib_tex2
reset(); lib_tex2._m.clear()
P = "8C8A86"; PD = "6E6C68"; R = "B04030"
for sx in (-1, 1):
    B("Arche", P, (sx * 6.5, 0, 4.5), (3, 3, 9), "pierre"); B("Arche", PD, (sx * 6.5, 0, 0.25), (3.6, 3.6, .5), "pierre"); B("Arche", PD, (sx * 6.5, 0, 9.2), (3.6, 3.6, .4), "pierre")
    for i in range(3): B("Arche", PD, (sx * 6.5, -1.55, 1.5 + i * 3), (3.2, .15, .3), "pierre")
    S("Lanterne", "FFC850", (sx * 6.5, -1.9, 7.2), .5, (1, 1, 1.3))
    CN("Arche", R, (sx * 6.5, 0, 10.2), 2.2, .1, 2, "tuile", v=4, rot=(0, 0, .785))
B("Arche", P, (0, 0, 10.2), (16, 3, 1.6), "pierre"); B("Arche", PD, (0, -1.6, 9.2), (16.4, .3, .5), "pierre")
for i in range(5): B("Arche", PD, (-6 + i * 3, 0, 11.3), (1.6, 3.2, .9), "pierre")
B("Pancarte", "3A2A1C", (0, -1.65, 10.2), (9, .25, 1.2), "bois")
B("Arche", "3A2A1C", (0, 0, 9.0), (10, .4, .4), "bois")
for sx in (-1, 1):
    B("Arche", PD, (sx * 2.4, -.2, 0.1), (1.6, 3, .2), "pierre")
finish(sys.argv[-1])
