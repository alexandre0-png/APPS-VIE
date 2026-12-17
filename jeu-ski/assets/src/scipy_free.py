import numpy as np
def blur(a, k):
    # flou séparable par noyau gaussien (sans scipy)
    r = np.arange(-3 * k, 3 * k + 1); w = np.exp(-(r ** 2) / (2 * k * k)); w /= w.sum()
    pad = 3 * k; b = np.pad(a, pad, mode="edge")
    b = sum(w[i] * b[:, i:i + a.shape[1]] for i in range(len(w)))[pad:-pad, :] if False else b
    out = np.zeros_like(a, dtype=float)
    pa = np.pad(a, ((0, 0), (pad, pad)), mode="edge")
    for i, wi in enumerate(w): out += wi * pa[:, i:i + a.shape[1]]
    pb = np.pad(out, ((pad, pad), (0, 0)), mode="edge"); out2 = np.zeros_like(a, dtype=float)
    for i, wi in enumerate(w): out2 += wi * pb[i:i + a.shape[0], :]
    return out2
