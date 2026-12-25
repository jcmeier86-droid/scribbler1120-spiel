#!/usr/bin/env python3
"""Ganz Adorf rund um den Lageplan: Gelände aus echten Höhendaten, Straßen, Bäche, Häuser und Wald.

Aufruf (nach lageplan_to_json.py):
  python3 dorf_und_hoehen.py <ordner> ../Geographic_Data/dorfmitte.json

Im Ordner liegen (siehe README):
  building.geojson, segment.geojson, water.geojson, land.geojson, land_use.geojson
      Overture Maps, Ausschnitt 8.785,51.352,8.82,51.376 (enthält OpenStreetMap)
  cop.tif         Copernicus-Höhenmodell GLO-30, Kachel N51 E008
  N51E008.hgt     zweites Höhenmodell (SRTM) zum Ausgleichen von Messfehlern

Schreibt Straßen, Bäche, Häuser und Wald in die Ortsteil-Datei und das Gelände nach hoehen.json.
Braucht numpy, rasterio und shapely.
"""
import json
import math
import os
import sys

import numpy as np
import rasterio
from shapely.geometry import LineString, Point, Polygon, box, shape
from shapely.ops import unary_union
from shapely.strtree import STRtree

from lageplan_to_json import rectangles

LAT0, LON0 = 51.36023878112912, 8.805001147152193      # St.-Johannis-Kirche
MX = 111320 * math.cos(math.radians(LAT0)) * 1.0011    # Meter je Grad
MY = 111250
KIRCHE = np.array([-46.3, 3.6])                        # Kirche im Spiel
HALB, RASTER = 960, 12                                 # Gelände: halbe Kantenlänge und Maschenweite in Metern
WELT = box(-955, -760, 800, 430)                       # so weit reichen Häuser und Ortsstraßen
NULL = 340.0                                           # Höhe über dem Meer, die im Spiel 0 ist
BREITE = {"secondary": 6.5, "tertiary": 6.0, "residential": 5.0, "living_street": 4.5, "unclassified": 4.5,
          "service": 3.5, "track": 2.6}


def passung(buildings, plan):
    """Drehung und Versatz zwischen Karte und Lageplan aus den Gebäudemitten (kleinste Quadrate)."""
    pts = np.array([zu_spiel(b.centroid.coords[0]) for b in buildings])
    q = np.array([np.mean(b["footprint"], 0) for b in plan if b.get("art") != "anbau" and b["id"].endswith("a")])
    a, t = np.eye(2), np.zeros(2)
    for it in range(40):
        r = q @ a.T + t
        d = np.linalg.norm(r[:, None] - pts[None], axis=2)
        j, m = d.argmin(1), d.min(1)
        k = m < max(2.5, 25 - it)
        p, s = q[k], pts[j[k]]
        cp, cs = p.mean(0), s.mean(0)
        u, sv, v = np.linalg.svd((p - cp).T @ (s - cs))
        rot = v.T @ u.T
        a = sv.sum() / ((p - cp) ** 2).sum() * rot
        t = cs - a @ cp
    print("Passung: %d Gebäude, mittlere Abweichung %.1f m" % (k.sum(), math.sqrt((m[k] ** 2).mean())))
    return a, t


def zu_spiel(c):
    return np.array([(c[0] - LON0) * MX, -(c[1] - LAT0) * MY]) + KIRCHE


def lese(ordner, name):
    return json.load(open(os.path.join(ordner, name + ".geojson")))["features"]


def name(f):
    return (f["properties"].get("names") or {}).get("primary") or ""


def flaechen(g):
    return [g] if g.geom_type == "Polygon" else [p for p in getattr(g, "geoms", []) if p.geom_type == "Polygon"]


def linien(g):
    if g.is_empty:
        return []
    return [g] if g.geom_type == "LineString" else [p for p in getattr(g, "geoms", []) if p.geom_type == "LineString"]


def runden(coords, n=1):
    return [[round(float(c[0]), n), round(float(c[1]), n)] for c in coords]


def glatt(z, sigma):
    r = int(sigma * 3)
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    for ax in (0, 1):
        z = np.apply_along_axis(lambda v: np.convolve(np.pad(v, r, mode="edge"), k, "valid"), ax, z)
    return z


def hoehen(ordner, a, t, baeche):
    n = 2 * HALB // RASTER + 1
    ax = np.arange(n) * RASTER - HALB
    xx, zz = np.meshgrid(ax, ax)
    p = np.stack([xx, zz], -1) @ a.T + t
    lon = LON0 + (p[..., 0] - KIRCHE[0]) / MX
    lat = LAT0 - (p[..., 1] - KIRCHE[1]) / MY
    modelle = []
    for fn in ("cop.tif", "N51E008.hgt"):
        with rasterio.open(os.path.join(ordner, fn)) as r:
            z = r.read(1).astype(float)
            c, l = ~r.transform * (lon, lat)
        c, l = c - 0.5, l - 0.5
        i, j = np.floor(l).astype(int), np.floor(c).astype(int)
        f, g = l - i, c - j
        modelle.append(z[i, j] * (1 - f) * (1 - g) + z[i, j + 1] * (1 - f) * g + z[i + 1, j] * f * (1 - g) + z[i + 1, j + 1] * f * g)
    print("Unterschied der Modelle: im Mittel %.1f m, Streuung %.1f m" % ((modelle[0] - modelle[1]).mean(), (modelle[0] - modelle[1]).std()))
    # beide Modelle messen Dächer und Baumkronen mit; Mitteln und Glätten nimmt das heraus
    z = glatt(modelle[0] * 0.6 + modelle[1] * 0.4, 1.6)

    def at(x, y):
        u, v = np.clip((x + HALB) / RASTER, 0, n - 1.001), np.clip((y + HALB) / RASTER, 0, n - 1.001)
        i, j = int(v), int(u)
        f, g = v - i, u - j
        return z[i, j] * (1 - f) * (1 - g) + z[i, j + 1] * (1 - f) * g + z[i + 1, j] * f * (1 - g) + z[i + 1, j + 1] * f * g

    # Bäche laufen bergab: Höhe entlang des Bachs stetig fallend machen und die Aue daran angleichen
    ziel, naehe = np.zeros_like(z), np.zeros_like(z)
    for b in baeche:
        s = np.arange(0, b.length, 6.0)
        q = np.array([b.interpolate(d).coords[0] for d in s])
        h = np.array([at(*c) for c in q])
        if h[0] < h[-1]:
            q, h = q[::-1], h[::-1]
        h = (np.minimum.accumulate(h) + np.maximum.accumulate(h[::-1])[::-1]) / 2
        for c, hc in zip(q, h):
            d = np.hypot(xx - c[0], zz - c[1])
            w = np.clip(1 - (d - 8) / 32, 0, 1)
            m = w > naehe
            ziel[m], naehe[m] = hc - 0.3, w[m]
    return z * (1 - naehe) + ziel * naehe


def main():
    ordner, datei = sys.argv[1:3]
    data = json.load(open(datei))
    roh = [shape(f["geometry"]) for f in lese(ordner, "building")]
    roh = [max(flaechen(g), key=lambda p: p.area) for g in roh]
    plan_haus = [b for b in data["buildings"] if not b["id"].startswith("karte_")]
    a, t = passung(roh, [b for b in plan_haus if b["id"] != "kirche"])
    ai = np.linalg.inv(a)

    def um(coords):
        return [tuple(ai @ (zu_spiel(c) - t)) for c in coords]

    plan = box(*data["plan"][0], *data["plan"][1])

    # ---- Häuser: im Plan gilt der Lageplan, am Rand abgeschnittene und fehlende kommen aus der Karte
    karte = [Polygon(um(g.exterior.coords)).buffer(0) for g in roh]
    karte = [g for g in karte if g.geom_type == "Polygon" and g.area >= 14 and WELT.contains(g.centroid)]
    kbaum = STRtree(karte)
    innen = plan.buffer(-1.0)
    bleibt, ersetzt = [], set()
    for b in plan_haus:
        p = Polygon(b["footprint"])
        nah = [int(i) for i in kbaum.query(p) if karte[i].intersection(p).area > 0.25 * p.area]
        if b["id"] != "kirche" and not innen.contains(p) and nah:
            ersetzt.update(nah)
        else:
            bleibt.append(b)
    fest = STRtree([Polygon(b["footprint"]).buffer(0.3) for b in bleibt])
    haeuser = []
    for i, g in enumerate(karte):
        ueber = sum(fest.geometries[k].intersection(g).area for k in fest.query(g))
        if ueber > 0.08 * g.area or (g.centroid.distance(Point(*KIRCHE)) < 25):
            continue
        nr = 1000 + i
        r = nr * 37 % 100 / 100
        art = "wohnhaus" if 68 <= g.area < 330 else ("scheune" if g.area >= 330 else "anbau")
        hoehe = {"wohnhaus": 5.8 + r * 1.2, "scheune": 5.8 + r * 0.8, "anbau": 2.7 + r * 0.4}[art]
        fach = art == "scheune" or nr * 53 % 100 < (62 if art == "scheune" or g.centroid.distance(Point(*KIRCHE)) < 230 else 8)   # außen neuere Putzhäuser
        for k, fp in enumerate(rectangles(list(g.exterior.coords)[:-1])):
            if min(math.dist(fp[0], fp[1]), math.dist(fp[1], fp[2])) < 1.8:
                continue
            haeuser.append({"id": "karte_%d%s" % (nr, "abc"[k]), "name": art.capitalize(), "art": art,
                            "style": "fachwerk" if fach else "putz", "footprint": runden(fp, 2), "height": round(hoehe, 2),
                            "roof": "gable", "roof_color": "#7A2B30" if nr * 71 % 100 < 72 else "#3A3B40"})
    data["buildings"] = bleibt + haeuser
    alle = unary_union([Polygon(b["footprint"]) for b in data["buildings"]])

    # ---- Straßen: innerhalb des Plans die von Hand gesetzten, außerhalb aus der Karte, am Rand verbunden
    hand = []
    for r in data["roads"]:
        if r.get("karte"):
            continue
        for l in linien(LineString(r["points"]).intersection(plan)):
            if l.length > 4:
                hand.append({**r, "points": runden(l.coords, 2)})
    enden = [p for r in hand for p in (r["points"][0], r["points"][-1]) if plan.exterior.distance(Point(p)) < 0.5]
    neu = []
    gehoert = box(-HALB + 5, -HALB + 5, HALB - 5, HALB - 5)
    for f in lese(ordner, "segment"):
        kl = f["properties"]["class"]
        if kl not in BREITE:
            continue
        l = LineString(um(f["geometry"]["coordinates"])).intersection(gehoert).difference(plan)
        for s in linien(l):
            if s.length < 6:
                continue
            pts = runden(s.simplify(0.4).coords, 2)
            for e in (0, -1):
                if plan.exterior.distance(Point(pts[e])) < 0.5 and enden:
                    z = min(enden, key=lambda q: math.dist(q, pts[e]))
                    if math.dist(z, pts[e]) < 14:
                        pts[e] = z
            neu.append({"name": name(f), "width": BREITE[kl], "main": kl == "secondary", "points": pts, "karte": True,
                        **({"feldweg": True} if kl == "track" else {})})
    data["roads"] = hand + neu

    # ---- Bäche: Aue überall, sichtbares Wasser nur, wo der Bach nicht unter Häusern verläuft
    voll, offen = [], []
    for w in data["water"]:
        if not w.get("karte"):
            for l in linien(LineString(w["points"]).intersection(plan)):
                offen.append({"name": w["name"], "points": runden(l.coords, 2)})
    wenden = [p for w in offen for p in (w["points"][0], w["points"][-1]) if plan.exterior.distance(Point(p)) < 0.5]
    for f in lese(ordner, "water"):
        g = shape(f["geometry"])
        if g.geom_type != "LineString":
            continue
        l = LineString(um(g.coords)).intersection(gehoert)
        for s in linien(l):
            voll.append(s)
        for s in linien(l.difference(plan).difference(alle.buffer(2.6))):
            if s.length < 14:
                continue
            pts = runden(s.simplify(0.4).coords, 2)
            for e in (0, -1):
                if wenden and plan.exterior.distance(Point(pts[e])) < 0.5:
                    z = min(wenden, key=lambda q: math.dist(q, pts[e]))
                    if math.dist(z, pts[e]) < 20:
                        pts[e] = z
            offen.append({"name": "Rhene" if name(f) == "Rhene" else ("Wirme" if name(f) else "Bach"), "points": pts, "karte": True})
    data["water"] = offen
    data.pop("valley_extra", None)
    data.pop("wald", None)

    # ---- Wald, Gebüsch und Äcker
    wald, acker = [], []
    for f in lese(ordner, "land") + lese(ordner, "land_use"):
        art = f["properties"]["class"]
        if art in ("forest", "wood", "scrub", "farmland"):
            for p in flaechen(shape(f["geometry"])):
                p = Polygon(um(p.exterior.coords)).buffer(0).intersection(gehoert)
                for q in flaechen(p):
                    if art == "farmland":
                        acker.append(q)
                    elif q.area > 60:
                        wald.append({"art": "busch" if art == "scrub" else "wald", "points": runden(q.simplify(2.0).exterior.coords[:-1])})
    data["waelder"] = wald

    z = hoehen(ordner, a, t, voll)
    n = z.shape[0]
    boden = []
    for i in range(n):
        for j in range(n):
            p = Point(j * RASTER - HALB, i * RASTER - HALB)
            boden.append(next((1 + k % 3 for k, q in enumerate(acker) if q.contains(p)), 0))
    data["source"] = ("Ortskern: Straßen, Wirme und Gebäude nach dem Lageplan 1:500 (Liegenschaftskarte, Hessisches Landesamt für Bodenmanagement "
                      "und Geoinformation, Stand 2011), Dachfarben nach dem Luftbild. Übriges Dorf, Bäche und Wald: © OpenStreetMap-Mitwirkende (ODbL) "
                      "und Microsoft Building Footprints, über Overture Maps. Gelände: Copernicus DEM GLO-30 (© DLR e.V. 2010–2014 und © Airbus Defence and "
                      "Space GmbH 2014–2018, bereitgestellt unter COPERNICUS von der Europäischen Union und der ESA) und SRTM (NASA). Umrisse vereinfacht; "
                      "Fachwerk, Haushöhen und Dächer außerhalb des Ortskerns sind Gestaltung.")
    json.dump(data, open(datei, "w"), ensure_ascii=False, indent=None, separators=(",", ":"))
    json.dump({"halb": HALB, "raster": RASTER, "n": n, "null_ueber_meer": NULL, "dm": [int(round((v - NULL) * 10)) for v in z.ravel()], "boden": "".join(map(str, boden))},
              open(os.path.join(os.path.dirname(datei), "hoehen.json"), "w"), separators=(",", ":"))
    print(len(bleibt), "aus dem Plan,", len(haeuser), "Baukörper aus der Karte,", len(hand), "+", len(neu), "Straßen,", len(offen), "Bachstücke,", len(wald), "Waldstücke")
    for nm, p in (("Kirche", (-46, 4)), ("Wirme am Dorfplatz", (-27, -70)), ("Heimberg", (200, -20)), ("Schöne Aussicht", (0, 290))):
        i, j = round((p[1] + HALB) / RASTER), round((p[0] + HALB) / RASTER)
        print("  %s: %.0f m ü. NHN" % (nm, z[i, j]))


if __name__ == "__main__":
    main()
