#!/usr/bin/env python3
"""Courbes du banc de ressenti (avant / après superposés).

Lit les CSV écrits par `lune run tools/banc_ressenti.luau` dans build/ressenti/ et écrit des PNG dans
assets/apercu/ressenti/. Usage (depuis jeu-ski/) : python3 tools/plot_ressenti.py
Tout vient de la simulation sous Lune (joueurs simulés) : rien n'est mesuré dans Roblox Studio.
"""
import csv
import os
import sys
from collections import defaultdict

import matplotlib

matplotlib.use("Agg")
import matplotlib.pyplot as plt  # noqa: E402

SRC = "build/ressenti"
OUT = "assets/apercu/ressenti"
INK, INK2, GRID = "#191919", "#666666", "#e6e6e6"
# Couleur = réglage (identité), jamais le rang : origine en orange pointillé, actuel en bleu plein.
STYLE = {
    "origine": dict(color="#f47230", linestyle=(0, (4, 2)), linewidth=2, label="origine (avant)"),
    "actuel": dict(color="#257de0", linestyle="-", linewidth=2, label="actuel (après)"),
}
PILOTES = ["debutant", "moyen_off", "moyen_light", "expert", "tactile", "tactile_aide"]
PILOTE_FR = {
    "debutant": "débutant (aide forte)",
    "moyen_off": "moyen clavier, sans aide",
    "moyen_light": "moyen clavier, aide légère",
    "expert": "expert clavier, sans aide",
    "tactile": "tactile imprécis",
    "tactile_aide": "tactile + aide au virage",
}
COULEURS = ["green", "blue", "red", "black", "freeride", "snowpark"]
COULEUR_FR = {"green": "verte", "blue": "bleue", "red": "rouge", "black": "noire", "freeride": "freeride", "snowpark": "snowpark"}
DISC_FR = {"ski": "ski", "snowboard": "snowboard"}
NOTE = "Simulation hors Studio (physique réelle du jeu, joueurs simulés)"

plt.rcParams.update({
    "font.size": 9, "axes.edgecolor": GRID, "axes.labelcolor": INK2, "xtick.color": INK2, "ytick.color": INK2,
    "axes.titlesize": 9.5, "axes.titlecolor": INK, "axes.spines.top": False, "axes.spines.right": False,
    "axes.grid": True, "grid.color": GRID, "grid.linewidth": 0.6, "figure.facecolor": "white", "axes.facecolor": "white",
    "legend.frameon": False,
})


def lire(nom):
    chemin = os.path.join(SRC, nom + ".csv")
    if not os.path.exists(chemin):
        sys.exit("fichier manquant : %s (lancer d'abord : lune run tools/banc_ressenti.luau)" % chemin)
    with open(chemin, newline="", encoding="utf-8") as f:
        return list(csv.DictReader(f))


def num(x):
    try:
        return float(x)
    except (TypeError, ValueError):
        return None


def finir(fig, titre, nom, legende_ax=None):
    fig.suptitle(titre, x=0.01, ha="left", fontsize=12, color=INK, fontweight="bold")
    if legende_ax is not None:
        h, l = legende_ax.get_legend_handles_labels()
        seen, hh, ll = set(), [], []
        for a, b in zip(h, l):
            if b not in seen:
                seen.add(b)
                hh.append(a)
                ll.append(b)
        fig.legend(hh, ll, loc="upper right", ncol=len(ll), fontsize=9)
    fig.text(0.01, 0.005, NOTE, fontsize=7.5, color=INK2, ha="left", va="bottom")
    fig.tight_layout(rect=(0, 0.025, 1, 0.94))
    fig.savefig(os.path.join(OUT, nom), dpi=130)
    plt.close(fig)
    print("écrit", os.path.join(OUT, nom))


def configs(rows):
    return [c for c in ("origine", "actuel") if any(r["config"] == c for r in rows)]


def schuss():
    rows = lire("schuss")
    pentes = sorted({float(r["pente_deg"]) for r in rows})
    for disc in ("ski", "snowboard"):
        fig, axes = plt.subplots(1, len(pentes), figsize=(3.0 * len(pentes), 3.4), sharey=True)
        for ax, p in zip(axes, pentes):
            for c in configs(rows):
                pts = [(float(r["t"]), float(r["vitesse"])) for r in rows if r["config"] == c and r["discipline"] == disc and float(r["pente_deg"]) == p]
                ax.plot([a for a, _ in pts], [b for _, b in pts], **STYLE[c])
            ax.axhline(75, color=INK2, linewidth=0.8, linestyle=":")
            ax.axhline(30, color=INK2, linewidth=0.8, linestyle=":")
            ax.set_title("pente %d°" % p)
            ax.set_xlabel("temps (s)")
            ax.set_ylim(0, 130)
        axes[0].set_ylabel("vitesse (studs/s)")
        axes[0].text(0.3, 77, "60 % de la vitesse max", fontsize=7.5, color=INK2)
        axes[0].text(6, 32, "30 studs/s", fontsize=7.5, color=INK2)
        finir(fig, "Schuss depuis l'arrêt, recherche de vitesse tenue (%s)" % DISC_FR[disc], "schuss_%s.png" % disc, axes[0])


def rayon():
    rows = lire("rayon")
    geo = lire("pistes_geo")
    rmin = min(float(r["rayon_mini"]) for r in geo)
    fig, axes = plt.subplots(1, 2, figsize=(9.5, 3.8), sharey=True)
    for ax, disc in zip(axes, ("ski", "snowboard")):
        for c in configs(rows):
            sel = [r for r in rows if r["config"] == c and r["discipline"] == disc]
            ax.plot([float(r["vitesse"]) for r in sel], [float(r["rayon_fond"]) for r in sel], marker="o", markersize=5, **STYLE[c])
        ax.axhline(rmin, color=INK2, linewidth=0.8, linestyle=":")
        ax.text(21, rmin + 1.5, "rayon de courbure mini des pistes (%.0f studs)" % rmin, fontsize=7.5, color=INK2)
        ax.set_title(DISC_FR[disc])
        ax.set_xlabel("vitesse (studs/s)")
    axes[0].set_ylabel("rayon de virage, braquage à fond (studs)")
    finir(fig, "Rayon de virage établi selon la vitesse", "rayon_virage.png", axes[0])


def arret():
    rows = lire("arret")
    cas = [("10", "damee", "pente 10°, damée"), ("20", "damee", "pente 20°, damée"), ("10", "glacee", "pente 10°, glacée")]
    for disc in ("ski", "snowboard"):
        fig, axes = plt.subplots(1, len(cas), figsize=(3.6 * len(cas), 3.6), sharey=True)
        for ax, (deg, neige, titre) in zip(axes, cas):
            for c in configs(rows):
                sel = [r for r in rows if r["config"] == c and r["discipline"] == disc and float(r["pente_deg"]) == float(deg) and r["neige"] == neige]
                ok = [r for r in sel if r["arrete"] == "1"]
                ax.plot([float(r["v0"]) for r in ok], [float(r["distance"]) for r in ok], marker="o", markersize=5, **STYLE[c])
                if len(ok) < len(sel):
                    ax.text(0.04, 0.9 if c == "origine" else 0.82, "%s : ne s'arrête pas (%d cas sur %d)" % (c, len(sel) - len(ok), len(sel)),
                            transform=ax.transAxes, fontsize=7.5, color=INK)
            ax.set_title(titre)
            ax.set_xlabel("vitesse de départ (studs/s)")
        axes[0].set_ylabel("distance d'arrêt, frein tenu (studs)")
        finir(fig, "Distance d'arrêt (%s)" % DISC_FR[disc], "arret_%s.png" % disc, axes[0])


def reponse():
    rows = lire("reponse")
    perifs = [("keyboard", "clavier"), ("gamepad", "manette"), ("touch", "tactile")]
    for disc in ("ski", "snowboard"):
        fig, axes = plt.subplots(1, 3, figsize=(11, 3.5), sharey=True)
        for ax, (dev, nom) in zip(axes, perifs):
            for c in configs(rows):
                sel = [r for r in rows if r["config"] == c and r["discipline"] == disc and r["peripherique"] == dev]
                ax.plot([float(r["t"]) for r in sel], [float(r["lacet"]) for r in sel], **STYLE[c])
            ax.axvline(1.5, color=INK2, linewidth=0.8, linestyle=":")
            ax.set_title(nom)
            ax.set_xlabel("temps (s)")
        axes[0].text(1.53, 0.2, "inversion", fontsize=7.5, color=INK2)
        axes[0].set_ylabel("taux de lacet (rad/s)")
        finir(fig, "Réponse du braquage : entrée à fond à t = 0, inversée à 1,5 s, à 40 studs/s (%s)" % DISC_FR[disc], "reponse_braquage_%s.png" % disc, axes[0])


def profils():
    rows = lire("profil")
    pistes = sorted({r["piste"] for r in rows})
    for piste in pistes:
        for disc in ("ski", "snowboard"):
            fig, axes = plt.subplots(2, 3, figsize=(11, 5.6), sharex=True, sharey=True)
            for ax, p in zip(axes.flat, PILOTES):
                for c in configs(rows):
                    sel = [r for r in rows if r["config"] == c and r["discipline"] == disc and r["piste"] == piste and r["pilote"] == p]
                    ax.plot([float(r["s"]) for r in sel], [float(r["vitesse"]) for r in sel], **STYLE[c])
                ax.set_title(PILOTE_FR[p])
            for ax in axes[1]:
                ax.set_xlabel("distance le long de la piste (studs)")
            for ax in axes[:, 0]:
                ax.set_ylabel("vitesse (studs/s)")
            finir(fig, "Profil de vitesse le long de %s (%s)" % (piste, DISC_FR[disc]), "profil_%s_%s.png" % (piste, disc), axes[0][0])


def chutes():
    rows = lire("couleurs")
    cs = configs(rows)
    for champ, titre, nom, fmt, mult in (
        ("chutes", "Chutes involontaires par descente (pilote × couleur de piste, ski et snowboard confondus)", "chutes.png", "%.2f", 1),
        ("hors_piste", "Part du temps passée hors de la piste (%), ski et snowboard confondus", "hors_piste.png", "%.0f", 100),
    ):
        fig, axes = plt.subplots(1, len(cs), figsize=(5.6 * len(cs), 3.8))
        if len(cs) == 1:
            axes = [axes]
        table = {}
        vmax = 0.0
        for c in cs:
            for p in PILOTES:
                for col in COULEURS:
                    v = [float(r[champ]) * mult for r in rows if r["config"] == c and r["pilote"] == p and r["couleur"] == col]
                    table[(c, p, col)] = sum(v) / len(v) if v else None
                    if v:
                        vmax = max(vmax, table[(c, p, col)])
        vmax = max(vmax, 1e-9)
        for ax, c in zip(axes, cs):
            data = [[table[(c, p, col)] or 0 for col in COULEURS] for p in PILOTES]
            ax.imshow(data, cmap="Blues", vmin=0, vmax=vmax * 1.25, aspect="auto")
            ax.grid(False)
            ax.set_xticks(range(len(COULEURS)), [COULEUR_FR[x] for x in COULEURS])
            ax.set_yticks(range(len(PILOTES)), [PILOTE_FR[p] for p in PILOTES] if c == cs[0] else [""] * len(PILOTES))
            ax.tick_params(length=0)
            for i, p in enumerate(PILOTES):
                for j, col in enumerate(COULEURS):
                    v = table[(c, p, col)]
                    if v is not None:
                        ax.text(j, i, fmt % v, ha="center", va="center", fontsize=8.5, color="white" if v > vmax * 0.7 else INK)
            ax.set_title(STYLE[c]["label"])
            for s in ax.spines.values():
                s.set_visible(False)
        finir(fig, titre, nom)


def durees():
    rows = lire("pistes")
    pistes = []
    for r in rows:
        if r["piste"] not in pistes:
            pistes.append(r["piste"])
    choix = ["debutant", "moyen_off", "expert"]
    for disc in ("ski", "snowboard"):
        fig, axes = plt.subplots(1, 3, figsize=(12, 0.3 * len(pistes) + 1.8), sharey=True, sharex=True)
        for ax, p in zip(axes, choix):
            for c in configs(rows):
                d = {r["piste"]: float(r["temps"]) for r in rows if r["config"] == c and r["discipline"] == disc and r["pilote"] == p}
                ys = [i for i, t in enumerate(pistes) if t in d]
                st = STYLE[c]
                ax.scatter([d[pistes[i]] for i in ys], ys, s=34, color=st["color"], label=st["label"],
                           marker="o" if c == "actuel" else "D", zorder=3, edgecolors="white", linewidths=0.8)
            ax.set_title(PILOTE_FR[p])
            ax.set_xlabel("durée de la descente (s)")
            ax.set_yticks(range(len(pistes)), pistes)
            ax.set_xscale("log")
            ax.set_xticks([10, 20, 30, 50, 100, 200], ["10", "20", "30", "50", "100", "200"])
        axes[0].invert_yaxis()
        finir(fig, "Durée de descente par piste (%s) — échelle logarithmique" % DISC_FR[disc], "durees_%s.png" % disc, axes[0])


def camera():
    """Caméra : stabilité avant / après et série temporelle d'une descente (tools/banc_camera.luau)."""
    if not os.path.exists(os.path.join(SRC, "camera.csv")):
        print("camera.csv absent : lancer lune run tools/banc_camera.luau")
        return
    rows = lire("camera")
    modes = [("origine", "false", "origine (avant)", "#f47230"), ("actuel", "false", "actuel (après)", "#257de0"), ("actuel", "true", "actuel, mode confort", "#2a9d6f")]
    indic = [("alpha_max", "accélération angulaire max (rad/s²)"), ("alpha_p99", "accélération angulaire, 99e centile (rad/s²)"), ("jerk_rms", "à-coup moyen (rad/s³)"), ("garde_min", "garde mini au-dessus du relief (studs)")]
    fig, axes = plt.subplots(1, 4, figsize=(13, 3.6))
    for ax, (cle, titre) in zip(axes, indic):
        for k, (cam, conf, nom, coul) in enumerate(modes):
            vals = []
            for c in COULEURS[:5]:
                v = [num(r[cle]) for r in rows if r["camera"] == cam and r["confort"] == conf and r["couleur"] == c]
                vals.append((min(v) if cle == "garde_min" else max(v) if cle == "alpha_max" else sum(v) / len(v)) if v else 0)
            ax.bar([i + (k - 1) * 0.27 for i in range(5)], vals, width=0.25, color=coul, label=nom)
        ax.set_xticks(range(5))
        ax.set_xticklabels([COULEUR_FR[c] for c in COULEURS[:5]])
        ax.set_title(titre)
    finir(fig, "Caméra de glisse : stabilité et garde au relief par couleur de piste (3 pilotes simulés, ski)", "camera_stabilite.png", axes[0])

    serie = lire("camera_serie")
    fig, axes = plt.subplots(3, 1, figsize=(10, 7), sharex=True)
    noms = [("origine", "origine (avant)", "#f47230", (0, (4, 2))), ("actuel", "actuel (après)", "#257de0", "-"), ("actuel_confort", "actuel, mode confort", "#2a9d6f", "-")]
    for cam, nom, coul, ls in noms:
        r = [x for x in serie if x["camera"] == cam]
        t = [num(x["t"]) for x in r]
        axes[0].plot(t, [num(x["cap_deg"]) for x in r], color=coul, linestyle=ls, linewidth=1.6, label=nom)
        axes[1].plot(t, [num(x["tangage_deg"]) for x in r], color=coul, linestyle=ls, linewidth=1.6)
        axes[2].plot(t, [num(x["garde"]) for x in r], color=coul, linestyle=ls, linewidth=1.6)
    axes[0].set_title("cap de la visée (°, cumulé)")
    axes[1].set_title("tangage de la visée (°)")
    axes[2].set_title("garde de la caméra au-dessus du relief (studs)")
    axes[2].set_xlabel("temps (s)")
    finir(fig, "Caméra sur une descente : Rouge Chamois, expert, ski", "camera_descente.png", axes[0])


def main():
    os.makedirs(OUT, exist_ok=True)
    camera()
    schuss()
    rayon()
    arret()
    reponse()
    profils()
    chutes()
    durees()


if __name__ == "__main__":
    main()
