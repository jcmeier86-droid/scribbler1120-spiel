#!/usr/bin/env python3
"""Erweitert die Welt nach Norden bis zur Grube Christiane und nach Westen bis zum Gewerbegebiet, trägt Neubauten nach.

Aufruf (einmalig, nach dorf_und_hoehen.py und vor amtliche_daten.py):
  python3 bis_zur_grube.py <ordner> ../Geographic_Data/dorfmitte.json <lod2.zip>

Im Ordner liegen dieselben Overture-Dateien wie bei dorf_und_hoehen.py (building, segment, water, land, land_use).
Neu dazu kommen Straßen, Bäche, Wald und Äcker außerhalb des bisherigen Quadrats von 1920 m sowie alle Gebäude,
die im amtlichen Gebäudemodell fehlen, in der Karte (OpenStreetMap, Microsoft) aber schon stehen: Feld "neubauten".
Braucht numpy, rasterio und shapely.
"""
import json
import math
import os
import sys

import numpy as np
import shapely
from rasterio.warp import transform as umrechnen
from shapely.geometry import Point, Polygon, box, shape
from shapely.ops import unary_union
from shapely.strtree import STRtree

import amtliche_daten as amt
from dorf_und_hoehen import BREITE, flaechen, lese, linien, name, runden

ALT = box(-955, -955, 955, 955)
# in der Karte eingezeichnet, im Luftbild aber kein Haus (Siloplanen, Kuppeln, Container): Mitte im Spiel
KEIN_HAUS = [(-388, -259), (-564, -18), (240, -688), (333, -782), (358, -802), (364, -777), (257, -769), (-489, -795), (-445, -778)]

# von Hand ergänzt, nach dem Luftbild: Mitte im Spiel -> Angaben zum Baukörper
HAND = {(-349, 228): {"flach": True, "traufe": 6.9, "hand": True}, (757, -699): {"traufe": 6.0, "neigung": 0.25}}


def um(g):
    def f(p):
        o, n = umrechnen("EPSG:4326", "EPSG:25832", list(p[:, 0]), list(p[:, 1]))
        return np.stack([np.array(o) - amt.OST, amt.NORD - np.array(n)], 1)
    return shapely.transform(g, f)


def anschliessen(pts, enden):
    """Schnittstelle an der alten Kante auf das vorhandene Ende ziehen"""
    for e in (0, -1):
        if enden and ALT.exterior.distance(Point(pts[e])) < 1.0:
            z = min(enden, key=lambda q: math.dist(q, pts[e]))
            if math.dist(z, pts[e]) < 9:
                pts[e] = z
    return pts


def main():
    ordner, datei, lod2 = sys.argv[1:4]
    data = json.load(open(datei))
    x0, z0, x1, z1 = amt.WELT
    neu = box(x0 + 5, z0 + 5, x1 - 5, z1 - 5).difference(ALT)
    enden = lambda l: [p for r in l for p in (r["points"][0], r["points"][-1]) if ALT.exterior.distance(Point(p)) < 1.0]

    for n in ("roads", "water", "waelder"):
        data[n] = [r for r in data[n] if not r.get("aussen")]
    vorher = enden(data["roads"])
    strassen = []
    for f in lese(ordner, "segment"):
        kl = f["properties"]["class"]
        if kl not in BREITE:
            continue
        for s in linien(um(shape(f["geometry"])).intersection(neu)):
            if s.length > 6:
                strassen.append({"name": name(f), "width": BREITE[kl], "main": kl == "secondary", "points": anschliessen(runden(s.simplify(0.4).coords, 2), vorher),
                                 "karte": True, "aussen": True, **({"feldweg": True} if kl == "track" else {})})
    data["roads"] += strassen

    amt_haus = [b["p"] for b in amt.lies_lod2(lod2)]
    vorher = enden(data["water"])
    baeche = []
    frei = unary_union([p.buffer(2.6) for p in amt_haus])
    for f in lese(ordner, "water"):
        g = shape(f["geometry"])
        if g.geom_type == "LineString":
            for s in linien(um(g).intersection(neu).difference(frei)):
                if s.length > 14:
                    baeche.append({"name": "Rhene" if name(f) == "Rhene" else ("Wirme" if name(f) else "Bach"),
                                   "points": anschliessen(runden(s.simplify(0.4).coords, 2), vorher), "karte": True, "aussen": True})
    data["water"] += baeche

    wald, acker = [], []
    for f in lese(ordner, "land") + lese(ordner, "land_use"):
        art = f["properties"]["class"]
        if art in ("forest", "wood", "scrub", "farmland"):
            for p in flaechen(shape(f["geometry"])):
                for q in flaechen(um(Polygon(p.exterior)).buffer(0).intersection(neu)):
                    if art == "farmland":
                        acker.append(q)
                    elif q.area > 60:
                        wald.append({"art": "busch" if art == "scrub" else "wald", "points": runden(q.simplify(2.0).exterior.coords[:-1]), "aussen": True})
    data["waelder"] += wald

    # Bodenfarben: das alte Feld bleibt, der Rest kommt aus der Karte
    hdatei = os.path.join(os.path.dirname(datei), "hoehen.json")
    h = json.load(open(hdatei))
    s = h.get("boden_raster", h["raster"])
    if "halb" in h:
        k = 2 * h["halb"] // s + 1
        alt = np.array(list(h["boden"])).reshape(k, k)
        nx, nz = (x1 - x0) // s + 1, (z1 - z0) // s + 1
        feld = np.full((nz, nx), "0")
        baum = STRtree(acker)
        for i in range(nz):
            for j in range(nx):
                x, z = x0 + j * s, z0 + i * s
                if max(abs(x), abs(z)) <= h["halb"]:
                    feld[i, j] = alt[(z + h["halb"]) // s, (x + h["halb"]) // s]
                else:
                    t = [int(v) for v in baum.query(Point(x, z), predicate="within")]
                    feld[i, j] = str(1 + t[0] % 3) if t else "0"
        json.dump({"boden": "".join(feld.ravel()), "boden_raster": s, "raster": h["raster"]}, open(hdatei, "w"), separators=(",", ":"))

    # Gebäude, die im amtlichen Modell noch fehlen
    alle = unary_union(amt_haus)
    liste = []
    for f in lese(ordner, "building"):
        for g in flaechen(um(shape(f["geometry"])).buffer(0)):
            c = g.centroid
            if g.area < 18 or not box(x0 + 30, z0 + 30, x1 - 30, z1 - 30).contains(c) or alle.intersection(g).area > 0.25 * g.area:
                continue
            if any(math.dist((c.x, c.y), k) < 4 for k in KEIN_HAUS):
                continue
            von_hand = next((v for k, v in HAND.items() if math.dist((c.x, c.y), k) < 6), {})
            liste.append({"points": runden(g.simplify(0.3).exterior.coords[:-1], 2), **von_hand})
    data["neubauten"] = liste
    json.dump(data, open(datei, "w"), ensure_ascii=False, separators=(",", ":"))
    print(len(strassen), "Straßen,", len(baeche), "Bachstücke,", len(wald), "Waldstücke,", len(acker), "Äcker,", len(liste), "Neubauten")


if __name__ == "__main__":
    main()
