# Sons synthétiques du Jeu 3 (numpy + ffmpeg -> OGG). Usage : python3 audio_synth_ski.py ../audio
# Boucles = bruit filtré par FFT sur une période entière, donc sans raccord. Aucun échantillon externe (aucun droit à vérifier).
import sys, os, subprocess, numpy as np, wave
SR = 44100
OUT = sys.argv[1]; os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)
t_ = lambda d: np.arange(int(SR * d)) / SR

def shaped_noise(d, f_lo, f_hi, slope=0.0, seed=0):
    """bruit periodique de duree d, bande [f_lo,f_hi], pente spectrale (0 blanc, -1 rose...)"""
    n = int(SR * d); r = np.random.default_rng(seed); spec = np.fft.rfft(r.standard_normal(n)); f = np.fft.rfftfreq(n, 1 / SR)
    mask = ((f >= f_lo) & (f <= f_hi)).astype(float)
    w = np.where(f > 0, (f / 1000.0 + 1e-3) ** (slope), 0.0)
    # bords doux
    k = max(1, int(len(f) * 0.004)); mask = np.convolve(mask, np.ones(k) / k, mode="same")
    x = np.fft.irfft(spec * mask * w, n); return x / (np.max(np.abs(x)) + 1e-9)

def lfo(d, hz, depth, base=1.0, phase=0.0):
    return base + depth * np.sin(2 * np.pi * hz * t_(d) + phase)

def env(n, a=0.005, r=0.1, curve=2.0):
    e = np.ones(n); na = max(1, int(SR * a)); nr = max(1, int(SR * r))
    e[:na] = np.linspace(0, 1, na); e[-nr:] = np.linspace(1, 0, nr) ** curve; return e

def sine(f, d, ph=0.0):
    t = t_(d); return np.sin(2 * np.pi * (f(t) if callable(f) else f) * t + ph) if not callable(f) else np.sin(2 * np.pi * np.cumsum(f(t)) / SR + ph)

def tone(freq, d, a=0.005, r=0.2, harm=(1.0, 0.3, 0.1)):
    t = t_(d); y = sum(h * np.sin(2 * np.pi * freq * (i + 1) * t) for i, h in enumerate(harm)); return y * env(len(t), a, r) / sum(harm)

def mix(*parts):
    n = max(len(p[0]) + int(SR * p[1]) for p in parts); y = np.zeros(n)
    for x, off in parts: s = int(SR * off); y[s:s + len(x)] += x
    return y

def save(name, y, gain=0.85):
    y = y / (np.max(np.abs(y)) + 1e-9) * gain; wav = os.path.join(OUT, name + ".wav")
    with wave.open(wav, "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes((y * 32767).astype(np.int16).tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", wav, "-c:a", "libvorbis", "-q:a", "5", os.path.join(OUT, name + ".ogg")], check=True); os.remove(wav)

# ---- vent (boucles)
save("vent_leger_loop", shaped_noise(8, 150, 2500, -1.0, 1) * lfo(8, 0.25, 0.25, 0.75), 0.6)
save("vent_fort_loop", shaped_noise(8, 250, 6000, -0.6, 2) * lfo(8, 0.375, 0.2, 0.8), 0.8)
# ---- glisse sur neige (boucles) : crissement aigu, carre (bande moyenne + grain), derapage (plus bas, plus gros)
save("glisse_loop", shaped_noise(4, 2500, 9000, -0.3, 3) * lfo(4, 0.5, 0.1, 0.8), 0.55)
save("carre_loop", shaped_noise(4, 900, 5000, -0.5, 4) * (0.8 + 0.2 * np.sign(np.sin(2 * np.pi * 14 * t_(4))) * 0.3), 0.7)
save("derapage_loop", shaped_noise(4, 300, 3500, -0.4, 5) * lfo(4, 0.75, 0.15, 0.85), 0.8)
# ---- sauts et chutes
d = 0.5; t = t_(d); whoosh = shaped_noise(d, 400, 6000, -0.5, 6) * np.sin(np.pi * t / d) ** 1.5
save("decollage", whoosh, 0.6)
land = tone(70, 0.35, 0.002, 0.3, (1, 0.5, 0.2)) + 0.6 * shaped_noise(0.35, 300, 4000, -0.5, 7) * env(int(SR * 0.35), 0.001, 0.3)
save("reception", land, 0.9)
crash = mix((tone(55, 0.8, 0.002, 0.7, (1, 0.6, 0.3)) * 1.0, 0), (shaped_noise(0.9, 150, 5000, -0.4, 8) * env(int(SR * 0.9), 0.001, 0.8), 0), (shaped_noise(0.5, 2000, 9000, -0.2, 9) * env(int(SR * 0.5), 0.02, 0.4) * 0.4, 0.05))
save("chute", crash, 0.95)
# ---- depart, arrivee
for i in range(3): save(f"compte_{3 - i}", tone(880, 0.18, 0.004, 0.12), 0.8)
save("depart_go", tone(1320, 0.5, 0.004, 0.25, (1, 0.4, 0.2)), 0.9)
save("arrivee", mix(*[(tone(f, 0.5, 0.005, 0.35, (1, 0.35, 0.15)), i * 0.11) for i, f in enumerate((523.25, 659.25, 783.99, 1046.5))]), 0.9)
save("checkpoint", mix((tone(988, 0.12, 0.003, 0.1), 0), (tone(1319, 0.2, 0.003, 0.15), 0.1)), 0.7)
# ---- interface
save("ui_click", tone(1400, 0.06, 0.001, 0.05, (1, 0.2)), 0.6)
save("ui_hover", tone(1800, 0.035, 0.001, 0.03, (1, 0.1)), 0.35)
save("ui_open", mix((tone(520, 0.1, 0.004, 0.08), 0), (tone(780, 0.14, 0.004, 0.1), 0.07)), 0.6)
save("ui_close", mix((tone(780, 0.1, 0.004, 0.08), 0), (tone(520, 0.14, 0.004, 0.1), 0.07)), 0.6)
save("ui_erreur", mix((tone(220, 0.14, 0.003, 0.1, (1, 0.7, 0.4)), 0), (tone(185, 0.2, 0.003, 0.15, (1, 0.7, 0.4)), 0.12)), 0.7)
save("toast", tone(1047, 0.18, 0.004, 0.14), 0.55)
# ---- recompenses
save("piece", mix((tone(1568, 0.08, 0.001, 0.06, (1, 0.5, 0.25)), 0), (tone(2093, 0.28, 0.001, 0.24, (1, 0.5, 0.25)), 0.07)), 0.7)
save("niveau", mix(*[(tone(f, 0.45, 0.01, 0.3, (1, 0.4, 0.2)), i * 0.13) for i, f in enumerate((392, 523.25, 659.25, 783.99, 1046.5))]), 0.9)
# ---- bataille de boules de neige
save("boule_lancer", shaped_noise(0.3, 500, 7000, -0.5, 10) * np.sin(np.pi * t_(0.3) / 0.3) ** 1.2, 0.5)
save("boule_impact", mix((tone(110, 0.2, 0.001, 0.18, (1, 0.5)), 0), (shaped_noise(0.25, 1000, 8000, -0.2, 11) * env(int(SR * 0.25), 0.001, 0.2), 0)), 0.85)
save("elimination", sine(lambda t: 520 * np.exp(-t * 2.2), 0.7) * env(int(SR * 0.7), 0.01, 0.5), 0.8)
# ---- remontees et village
hum = sum(np.sin(2 * np.pi * f * t_(6) + p) * a for f, a, p in ((48, 1.0, 0), (96, 0.5, 1), (144, 0.25, 2), (192, 0.12, 3))) + 0.35 * shaped_noise(6, 40, 600, -1.0, 12)
save("remontee_moteur_loop", hum * lfo(6, 1 / 6, 0.05), 0.6)
save("pylone_passage", mix((shaped_noise(0.07, 600, 4000, 0, 13) * env(int(SR * 0.07), 0.001, 0.06), 0), (shaped_noise(0.09, 400, 3000, 0, 14) * env(int(SR * 0.09), 0.001, 0.08) * 0.8, 0.16)), 0.7)
save("gare_ambiance_loop", shaped_noise(10, 30, 500, -1.2, 15) * 0.8 + 0.25 * shaped_noise(10, 300, 3000, -1.0, 16), 0.5)
save("embarquement", mix((tone(660, 0.12, 0.004, 0.1), 0), (tone(880, 0.2, 0.004, 0.16), 0.1)), 0.65)
bell = sum(np.sin(2 * np.pi * f * t_(2.2)) * a * np.exp(-t_(2.2) * dcy) for f, a, dcy in ((523, 1, 1.8), (1308, 0.5, 2.6), (1568, 0.3, 3.2), (2093, 0.15, 4.0)))
save("cloche", bell, 0.8)
for i in range(3): save(f"pas_neige_{i + 1}", shaped_noise(0.22, 800 + i * 150, 6000, -0.3, 20 + i) * env(int(SR * 0.22), 0.004, 0.18) * (0.8 + 0.1 * i), 0.5)
save("ambiance_montagne_loop", shaped_noise(20, 80, 2500, -1.1, 30) * lfo(20, 0.05, 0.3, 0.7) * lfo(20, 0.15, 0.15, 0.85), 0.5)
save("ambiance_nuit_loop", shaped_noise(20, 60, 1200, -1.4, 31) * lfo(20, 0.1, 0.25, 0.7), 0.4)
print(sorted(f for f in os.listdir(OUT) if f.endswith(".ogg")))
