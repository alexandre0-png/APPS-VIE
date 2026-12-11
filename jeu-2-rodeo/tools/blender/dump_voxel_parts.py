#!/usr/bin/env python3
# Extrait les NOMS et POSITIONS des pieces des modeles voxel v1 SANS Blender : les scripts blender/make_*_v1.py et
# tools/blender/make_islands_v1.py sont executes contre un faux `bpy` (les primitives ne font qu'enregistrer nom + position).
# Sortie : tests/data/voxel_v1_parts.json  { "<Id espece>": [ [nom_sans_suffixe, x, y], ... ] }  (x gauche = +, y avant = -).
# Lu par tests/animrig.luau pour verifier les profils d'animation contre les vrais noms de pieces.
# Usage : python3 tools/blender/dump_voxel_parts.py [sortie.json]
import json, math, os, runpy, sys, types

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.normpath(os.path.join(HERE, "..", ".."))
OUT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "tests", "data", "voxel_v1_parts.json")


class V:
    def __init__(self, *a):
        if len(a) == 1:
            a = tuple(a[0])
        self.x, self.y, self.z = (float(t) for t in (a if a else (0, 0, 0)))

    def __iter__(self): return iter((self.x, self.y, self.z))
    def __getitem__(self, i): return (self.x, self.y, self.z)[i]
    def __add__(self, o): return V(self.x + o[0], self.y + o[1], self.z + o[2])
    def __sub__(self, o): return V(self.x - o[0], self.y - o[1], self.z - o[2])
    def __mul__(self, k): return V(self.x * k, self.y * k, self.z * k)
    __rmul__ = __mul__
    def __truediv__(self, k): return V(self.x / k, self.y / k, self.z / k)
    @property
    def length(self): return math.sqrt(self.x ** 2 + self.y ** 2 + self.z ** 2)
    def normalized(self):
        n = self.length or 1.0
        return V(self.x / n, self.y / n, self.z / n)
    def to_track_quat(self, *a):
        return types.SimpleNamespace(to_euler=lambda: (0.0, 0.0, 0.0))


class Obj:
    def __init__(self, loc):
        self.location = V(loc)
        self.name = ""
        self.scale = (1, 1, 1)
        self.rotation_euler = (0, 0, 0)
        self.dimensions = (0.1, 0.1, 0.1)
        self.type = "MESH"
        self.data = types.SimpleNamespace(name="", polygons=[])
        self.modifiers = types.SimpleNamespace(new=lambda *a, **k: types.SimpleNamespace())

    def select_set(self, *a): pass


class Scene:
    def __init__(self): self.objects = []


scene = Scene()


class Ops:
    def __getattr__(self, name): return Ops()
    def __call__(self, *a, **k): return None


def make_ops():
    ops = Ops()
    def prim(**kw):
        o = Obj(kw.get("location", (0, 0, 0)))
        scene.objects.append(o)
        ctx.active_object = o
    ctx = types.SimpleNamespace(active_object=None, scene=scene, view_layer=types.SimpleNamespace(objects=types.SimpleNamespace(active=None)))
    for n in ("cube", "uv_sphere", "cylinder", "cone", "torus", "plane"):
        setattr(ops.mesh, "primitive_%s_add" % n, lambda *a, **k: prim(**k)) if False else None
    mesh = types.SimpleNamespace(**{"primitive_%s_add" % n: (lambda *a, **k: prim(**k)) for n in ("cube", "uv_sphere", "cylinder", "cone", "torus", "plane")})
    ops.mesh = mesh
    return ops, ctx


ops, ctx = make_ops()
bpy = types.ModuleType("bpy")
bpy.ops, bpy.context, bpy.data = ops, ctx, types.SimpleNamespace()
mathutils = types.ModuleType("mathutils")
mathutils.Vector = V
sys.modules["bpy"], sys.modules["mathutils"] = bpy, mathutils

tmp = os.path.join(os.environ.get("TMPDIR", "/tmp"), "voxel_dump_unused")
sys.argv = [sys.argv[0], tmp]
sys.path.insert(0, os.path.join(ROOT, "blender"))
sys.path.insert(0, os.path.join(ROOT, "..", "scripts"))
import rodeo_kit

result = {}
current = {"id": None}


def fake_reset():
    scene.objects.clear()


def fake_normalize():
    return 1.0, [(0.0, 0.0, 0.0)]


def fake_export(path):
    cid = os.path.splitext(os.path.basename(path))[0]
    parts = []
    for o in scene.objects:
        base = o.name.split("__")[0].split(".")[0]
        parts.append([base, round(o.location.x, 3), round(o.location.y, 3)])
    result[cid] = parts
    return len(parts), 0


rodeo_kit.reset, rodeo_kit.normalize, rodeo_kit.export = fake_reset, fake_normalize, fake_export
rodeo_kit.finish = lambda *a, **k: None
# les scripts font `from rodeo_kit import *` : les noms reset/export ne servent qu'a `animal`, qui les lit dans rodeo_kit.

SCRIPTS = [
    os.path.join(ROOT, "blender", "make_jungle_v1.py"),
    os.path.join(ROOT, "blender", "make_desert_v1.py"),
    os.path.join(ROOT, "blender", "make_canyon_v1.py"),
    os.path.join(ROOT, "blender", "make_snow_v1.py"),
    os.path.join(ROOT, "tools", "blender", "make_islands_v1.py"),
]
for s in SCRIPTS:
    if os.path.exists(s):
        runpy.run_path(s, run_name="__voxel_dump__")

# id de fichier (animal_hippopotamus) -> Id d'espece du jeu (cles de Assets.Animals)
SPECIES = {"hippopotamus": "Hippo"}
assets = open(os.path.join(ROOT, "src", "ReplicatedStorage", "WildRush", "Assets.lua"), encoding="utf-8").read()
import re
ids = {m.lower(): m for m in re.findall(r"^\t([A-Z][A-Za-z]+) = \d+,", assets, re.M)}
out = {}
for cid, parts in sorted(result.items()):
    key = cid.replace("animal_", "")
    out[SPECIES.get(key) or ids.get(key) or key] = parts
os.makedirs(os.path.dirname(OUT), exist_ok=True)
with open(OUT, "w", encoding="utf-8") as f:
    json.dump(out, f, ensure_ascii=False, indent=0, separators=(",", ":"))
print("%d especes, %d pieces -> %s" % (len(out), sum(len(v) for v in out.values()), OUT))
