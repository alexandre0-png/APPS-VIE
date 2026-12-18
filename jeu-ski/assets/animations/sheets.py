"""Planches de poses : rend N images d'un clip (vue de profil + de face) avec Blender (Workbench), assemble avec PIL."""
import os, sys, contextlib
import numpy as np
from PIL import Image, ImageDraw
import r15, author as A

@contextlib.contextmanager
def quiet():
    sys.stdout.flush(); sys.stderr.flush()
    a, b = os.dup(1), os.dup(2); dn = os.open(os.devnull, os.O_WRONLY)
    os.dup2(dn, 1); os.dup2(dn, 2)
    try:
        yield
    finally:
        os.dup2(a, 1); os.dup2(b, 2); os.close(a); os.close(b); os.close(dn)

def render_clips(clips, outdir, n=8, views=("side", "front"), cell=(190, 250), props_of=None, tag=None, cols=None):
    import blender_rig as B
    os.makedirs(outdir, exist_ok=True)
    rigs = {}
    # Un seul Rig vivant à la fois (la création réinitialise la scène Blender) : traitement par groupe d'accessoires.
    clips = sorted(clips, key=lambda c: getattr(c, "props", "ski"))
    for clip in clips:
        props = getattr(clip, "props", "ski")
        if props not in rigs:
            rigs.clear()
            rigs[props] = B.Rig(props)
        rig = rigs[props]
        nfr, q, p = clip.solve()
        idx = np.linspace(0, nfr - (1 if clip.loop else 1), n).round().astype(int)
        if clip.loop:
            idx = np.linspace(0, nfr - 2, n).round().astype(int)
        tiles = []
        for fi in idx:
            row = []
            for v in views:
                rig.set_pose(q[fi], p[fi])
                tmp = f"/tmp/_r_{os.getpid()}.png"
                with quiet():
                    rig.render(tmp, v, size=cell)
                row.append(Image.open(tmp).convert("RGB"))
            tiles.append(row)
        W = cell[0] * n; H = cell[1] * len(views) + 22
        sheet = Image.new("RGB", (W, H), (255, 255, 255))
        d = ImageDraw.Draw(sheet)
        d.text((4, 4), f"{clip.name}  {clip.dur:.2f}s {'loop' if clip.loop else ''}", fill=(0, 0, 0))
        for i, row in enumerate(tiles):
            for k, im in enumerate(row):
                sheet.paste(im, (i * cell[0], 22 + k * cell[1]))
            d.text((i * cell[0] + 4, 22), f"{idx[i]/A.FPS:.2f}s", fill=(160, 0, 0))
        sheet.save(os.path.join(outdir, f"{clip.name}.png"))

def combine(files, out, maxw=1900):
    ims = [Image.open(f) for f in files]
    w = max(i.width for i in ims)
    sc = min(1.0, maxw / w)
    ims = [i.resize((int(i.width * sc), int(i.height * sc))) for i in ims]
    h = sum(i.height for i in ims)
    sheet = Image.new("RGB", (max(i.width for i in ims), h), (255, 255, 255))
    y = 0
    for i in ims:
        sheet.paste(i, (0, y)); y += i.height
    sheet.save(out)
