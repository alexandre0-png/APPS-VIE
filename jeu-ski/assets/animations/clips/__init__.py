"""Définitions de clips. Chaque module expose une liste CLIPS (objets author.Clip). L'ordre de COLLECTION fixe l'index généré."""
import importlib
MODULES = ["ski", "jump", "board", "fall", "foot", "lift", "race", "battle", "emotes"]

def collect():
    out = []
    for m in MODULES:
        try:
            mod = importlib.import_module(f"clips.{m}")
        except ModuleNotFoundError as e:
            if e.name == f"clips.{m}":
                continue
            raise
        out.extend(mod.CLIPS)
    names = [c.name for c in out]
    assert len(names) == len(set(names)), "noms de clips en double"
    return out
