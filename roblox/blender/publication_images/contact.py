import sys, glob, os
from PIL import Image, ImageDraw
d, out, cell = sys.argv[1], sys.argv[2], int(sys.argv[3]); names = sys.argv[4:] or sorted(os.path.basename(p)[:-4] for p in glob.glob(d + '/*.png'))
cols = min(len(names), 6 if cell <= 256 else 4); rows = (len(names) + cols - 1) // cols
sh = Image.new('RGB', (cols * cell, rows * (cell + 16)), 'white'); dr = ImageDraw.Draw(sh)
for i, n in enumerate(names):
    im = Image.open(f'{d}/{n}.png').convert('RGB').resize((cell, cell), Image.LANCZOS); x, y = (i % cols) * cell, (i // cols) * (cell + 16)
    sh.paste(im, (x, y + 16)); dr.text((x + 2, y + 2), n, fill='black')
sh.save(out)
