# Variante claire de textures/pierre.png (moyenne ~113 -> ~205) : python3 make_pierre_clair.py. Reste tuilable (transformation par pixel).
import os
from PIL import Image
H = os.path.dirname(os.path.abspath(__file__)); T = os.path.join(H, "..", "textures")
im = Image.open(os.path.join(T, "pierre.png")).convert("RGB")
im = im.point(lambda v: int(255 - (255 - v) * 0.34))
im.save(os.path.join(T, "pierre_clair.png"))
