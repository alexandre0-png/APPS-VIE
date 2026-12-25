#!/usr/bin/env python3
"""Génère le CV de stage et une lettre PDF par entreprise.

Usage : generer.py profil.json entreprises.json dossier_sortie
Aucune donnée personnelle ici : le dépôt est public. Le profil (nom, contact,
photo, textes) et la liste des entreprises sont des fichiers externes.
"""
import base64, html, json, pathlib, re, subprocess, sys, tempfile

CHROME = "/opt/pw-browsers/chromium"
CSS = """
@page{size:A4;margin:0}*{box-sizing:border-box}
body{margin:0;font:10.6pt/1.5 Carlito,Lato,'Open Sans','Liberation Sans',Arial,sans-serif;color:#1f2933}
header{background:#0f2a47;color:#fff;border-bottom:6px solid #1f9e98;padding:26px 56px;display:flex;align-items:center;gap:24px}
header img{width:96px;height:96px;border-radius:50%;object-fit:cover;object-position:top;border:3px solid #fff}
h1{margin:0;font-size:22pt;letter-spacing:.5px;line-height:1.15}header .s{color:#9fe0da;margin-top:4px}
.c{margin-left:auto;text-align:right;font-size:9.4pt;white-space:nowrap}main{padding:26px 56px}
.b{background:#e8f5f4;border-left:4px solid #1f9e98;padding:11px 15px;margin-bottom:16px}
h2{font-size:11.5pt;letter-spacing:1px;text-transform:uppercase;color:#0f2a47;border-bottom:1.5px solid #1f9e98;padding-bottom:4px;margin:18px 0 8px}
.r{display:flex;justify-content:space-between;font-weight:bold;margin-top:7px}.r span{font-weight:normal;color:#5b6875;white-space:nowrap}
ul{margin:3px 0 8px;padding-left:20px}.g ul{columns:2}p{margin:0 0 11px}
.m{display:flex;justify-content:space-between;margin-bottom:20px}
"""
e = html.escape


def page(corps):
    return f"<!doctype html><meta charset=utf-8><style>{CSS}</style>{corps}"


def pdf(source, sortie):
    with tempfile.TemporaryDirectory() as t:
        f = pathlib.Path(t, "p.html")
        f.write_text(source, encoding="utf-8")
        subprocess.run([CHROME, "--headless", "--no-sandbox", "--disable-gpu", "--no-pdf-header-footer",
                        f"--print-to-pdf={sortie}", f.as_uri()], check=True, capture_output=True, timeout=90)


def entete(p, photo=False):
    img = ""
    if photo and p.get("photo"):
        img = f'<img src="data:image/png;base64,{base64.b64encode(pathlib.Path(p["photo"]).read_bytes()).decode()}">'
    return (f'<header>{img}<div><h1>{e(p["nom"])}</h1><div class=s>{e(p["titre"])}</div></div>'
            f'<div class=c>{"<br>".join(map(e, p["contact"]))}</div></header>')


def cv(p):
    s = f'<div class=b>{e(p["objectif"])}</div>'
    for sec in p["sections"]:
        s += f'<section class="{"g" if sec.get("colonnes") else ""}"><h2>{e(sec["titre"])}</h2>'
        for b in sec["blocs"]:
            if b.get("titre"):
                s += f'<div class=r>{e(b["titre"])}<span>{e(b.get("date", ""))}</span></div>'
            if b.get("points"):
                s += "<ul>" + "".join(f"<li>{e(x)}</li>" for x in b["points"]) + "</ul>"
        s += "</section>"
    return page(entete(p, True) + f"<main>{s}</main>")


def lettre(p, x):
    paras = x["lettre"] + p["lettre_commune"]
    return page(entete(p) + f'<main><div class=m><div><b>{e(x["entreprise"])}</b><br>{e(x["lieu"])}</div><div>{e(x["date"])}</div></div>'
                f'<p><b>{e(p["objet_lettre"])}</b></p><p>{e(x.get("appel", "Dear Sir or Madam,"))}</p>'
                + "".join(f"<p>{e(t)}</p>" for t in paras) + f'<p>Yours faithfully,</p><p><b>{e(p["nom"])}</b></p></main>')


def main():
    profil, entreprises, out = sys.argv[1:4]
    p = json.loads(pathlib.Path(profil).read_text(encoding="utf-8"))
    xs = json.loads(pathlib.Path(entreprises).read_text(encoding="utf-8"))
    out = pathlib.Path(out).resolve()
    out.mkdir(parents=True, exist_ok=True)
    nom = re.sub(r"\W+", "_", p["nom"].title())
    pdf(cv(p), out / f"CV_{nom}.pdf")
    vus = set()
    for x in xs:
        if x["email"].lower() in vus:
            sys.exit(f"Adresse en double : {x['email']}")
        vus.add(x["email"].lower())
        pdf(lettre(p, x), out / f"Cover_letter_{nom}_{re.sub(r'[^A-Za-z0-9]+', '_', x['entreprise'])}.pdf")
    print(len(xs), "lettres dans", out)


if __name__ == "__main__":
    main()
