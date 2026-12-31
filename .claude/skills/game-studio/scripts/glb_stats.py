#!/usr/bin/env python3
"""Kennzahlen von glTF-Binärdateien (.glb): Dreiecke, Materialien, UV-Sätze, Texturen, Animationen.
Aufruf: glb_stats.py modell.glb [weitere.glb …]   (nur Standardbibliothek)"""
import json, struct, sys, os


def read_json(path):
    with open(path, "rb") as f:
        magic, version, length = struct.unpack("<4sII", f.read(12))
        if magic != b"glTF":
            raise ValueError("keine GLB-Datei")
        clen, ctype = struct.unpack("<I4s", f.read(8))
        if ctype != b"JSON":
            raise ValueError("erster Block ist nicht JSON")
        return json.loads(f.read(clen))


def stats(path):
    g = read_json(path)
    acc = g.get("accessors", [])
    tris = verts = 0
    uvsets = 0
    for m in g.get("meshes", []):
        for p in m.get("primitives", []):
            mode = p.get("mode", 4)
            a = p.get("attributes", {})
            n = acc[a["POSITION"]]["count"] if "POSITION" in a else 0
            verts += n
            idx = acc[p["indices"]]["count"] if "indices" in p else n
            if mode == 4:
                tris += idx // 3
            elif mode in (5, 6):
                tris += max(0, idx - 2)
            uvsets = max(uvsets, sum(1 for k in a if k.startswith("TEXCOORD_")))
    return dict(datei=os.path.basename(path), kb=os.path.getsize(path) // 1024, dreiecke=tris, ecken=verts,
                meshes=len(g.get("meshes", [])), materialien=len(g.get("materials", [])), uv=uvsets,
                texturen=len(g.get("images", [])), animationen=len(g.get("animations", [])),
                skins=len(g.get("skins", [])))


def main():
    rows = []
    for p in sys.argv[1:]:
        try:
            rows.append(stats(p))
        except Exception as e:  # eine kaputte Datei soll die Übersicht nicht verhindern
            print(f"{os.path.basename(p)}: FEHLER {e}")
    if not rows:
        return
    keys = list(rows[0])
    w = {k: max(len(k), *(len(str(r[k])) for r in rows)) for k in keys}
    print("  ".join(k.ljust(w[k]) for k in keys))
    for r in rows:
        print("  ".join(str(r[k]).ljust(w[k]) for k in keys))
    print(f"Summe Dreiecke: {sum(r['dreiecke'] for r in rows)}")


main()
