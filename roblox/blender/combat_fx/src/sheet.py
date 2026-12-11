import sys, glob
from PIL import Image
out = sys.argv[1]; files = sys.argv[2:]; cols = 4; n = len(files); rows = (n + cols - 1) // cols
im = Image.new("RGB", (cols * 256, rows * 256), (150, 175, 150))
for i, f in enumerate(files):
    p = Image.open(f).convert("RGBA"); im.paste(p, ((i % cols) * 256, (i // cols) * 256), p)
im.save(out)
