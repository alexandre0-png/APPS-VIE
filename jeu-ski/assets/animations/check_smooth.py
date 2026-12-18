"""Contrôle de continuité : angle max par pas de 1/120 s et par articulation, pour chaque clip (seuil du test Lune : 6°)."""
import sys, numpy as np
sys.path.insert(0, '.')
import author as A, clips
bad = []
for c in clips.collect():
    times = np.arange(0, c.dur + 1e-9, 1 / 120)
    N = int(round(c.dur * A.FPS))
    nfr, q, p = c.solve()
    # échantillonne les clés exportées (comme le moteur) plutôt que la FK brute
    d = A.build(c)
    import build as B, r15
    worst = (0, None, 0)
    prev = None
    for t in times:
        fi = (t * A.FPS) % N if c.loop else min(t * A.FPS, N)
        Q = {n: (np.array([0, 0, 0, 1.0]) if d["tracks"].get(n) is None else B.interp(d["tracks"][n], fi)) for n in r15.JOINTS}
        if prev is not None:
            for n in r15.JOINTS:
                ang = 2 * np.degrees(np.arccos(min(1, abs(float(np.dot(Q[n], prev[n]))))))
                if ang > worst[0]:
                    worst = (ang, n, t)
        prev = Q
    if worst[0] > float(sys.argv[1] if len(sys.argv) > 1 else 6):
        bad.append((c.name, round(worst[0], 1), worst[1], round(worst[2], 3)))
for b in bad: print(b)
print(len(bad), "clips au-dessus du seuil")
