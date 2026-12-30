#!/usr/bin/env python3
"""Relève les pièces (nom, taille en studs, triangles) des FBX de assets/fbx* et écrit tests/data/model_parts.luau.

Usage : python3 tools/gen_model_parts.py            (depuis jeu-ski/)
Sert aux tests de performance (tests/perf_rendu.luau) : ombres portées, triangles et MeshParts comptés sur les vrais modèles.
La version la plus récente d'un modèle l'emporte (fbx_v6 > fbx_v5 > fbx_v4 > fbx_v3 > fbx_v2 > fbx). Lecture seule, bibliothèque standard seulement.
"""
import glob
import os
import struct
import zlib

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
SCALAR = {"Y": "h", "C": "b", "I": "i", "F": "f", "D": "d", "L": "q"}
ARRAY = {"f": "f", "d": "d", "l": "q", "i": "i", "b": "b", "c": "b"}


def props(d, p, n):
    out = []
    for _ in range(n):
        t = chr(d[p])
        p += 1
        if t in "SR":
            size = struct.unpack_from("<I", d, p)[0]
            out.append(d[p + 4 : p + 4 + size])
            p += 4 + size
        elif t in ARRAY:
            count, enc, clen = struct.unpack_from("<III", d, p)
            raw = d[p + 12 : p + 12 + clen]
            out.append(struct.unpack("<%d%s" % (count, ARRAY[t]), zlib.decompress(raw) if enc else raw))
            p += 12 + clen
        else:
            out.append(struct.unpack_from("<" + SCALAR[t], d, p)[0])
            p += struct.calcsize(SCALAR[t])
    return out


def parts(path):
    d = open(path, "rb").read()
    big = struct.unpack_from("<I", d, 23)[0] >= 7500
    geos, models, conns = {}, {}, []

    def node(p, ctx):
        end, np, pl = struct.unpack_from("<QQQ" if big else "<III", d, p)
        p += 24 if big else 12
        nl = d[p]
        name = d[p + 1 : p + 1 + nl].decode("latin1")
        p += 1 + nl
        if end == 0:
            return None
        pr = props(d, p, np) if name in ("Geometry", "Model", "Vertices", "PolygonVertexIndex", "C") else None
        sub = ctx
        if name == "Geometry":
            sub = geos.setdefault(pr[0], {})
        elif name == "Model":
            models[pr[0]] = pr[1].split(b"\0")[0].decode("latin1")
        elif name == "Vertices" and ctx is not None:
            ctx["v"] = pr[0]
        elif name == "PolygonVertexIndex" and ctx is not None:
            ctx["t"] = len(pr[0]) - 2 * sum(1 for x in pr[0] if x < 0)
        elif name == "C":
            conns.append((pr[1], pr[2]))
        p += pl
        while p < end:
            nxt = node(p, sub)
            if nxt is None:
                break
            p = nxt
        return end

    p = 27
    while p < len(d) - 200:
        nxt = node(p, None)
        if nxt is None:
            break
        p = nxt
    out = []
    for a, b in conns:
        if a in geos and b in models:
            v = geos[a]["v"]
            size = [max(v[i::3]) - min(v[i::3]) for i in range(3)]
            out.append((models[b], size, geos[a]["t"]))
    return sorted(out)


def main():
    best = {}
    for folder in ("fbx", "fbx_v2", "fbx_v3", "fbx_v4", "fbx_v5", "fbx_v6", "fbx_equip"):
        for f in glob.glob(os.path.join(ROOT, "assets", folder, "*.fbx")):
            best[os.path.basename(f)[:-4]] = f
    lines = [
        "-- FICHIER GÉNÉRÉ par tools/gen_model_parts.py : pièces des modèles FBX { nom, x, y, z (studs), triangles }. Ne pas éditer.",
        "return {",
    ]
    for name in sorted(best):
        lines.append("\t%s = {" % name)
        for n, s, t in parts(best[name]):
            # Blender (x, y profondeur, z hauteur) -> Roblox (x, y hauteur, z profondeur)
            lines.append('\t\t{ "%s", %.2f, %.2f, %.2f, %d },' % (n, s[0], s[2], s[1], t))
        lines.append("\t},")
    lines.append("}")
    path = os.path.join(ROOT, "tests", "data", "model_parts.luau")
    with open(path, "w") as out:
        out.write("\n".join(lines) + "\n")
    print("%d modèles -> %s" % (len(best), os.path.normpath(path)))


if __name__ == "__main__":
    main()
