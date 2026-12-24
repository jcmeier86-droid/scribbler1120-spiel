#!/usr/bin/env python3
"""Lageplan 1:500 (PDF mit Vektordaten) -> Gebäude für den Ortsteil.

Aufruf:
  python3 lageplan_to_json.py grundkarte.pdf luftbild.png ../Geographic_Data/dorfmitte.json

grundkarte.pdf  "Adorf Ortskern Grundkarte A1 M500": graue Flächen = Gebäude, Maßstab 1:500
luftbild.png    "Adorf Ortskern Luftbild A1 M500" als Bild mit 60 dpi: Ziegel oder dunkles Dach

Die Pläne selbst gehören nicht ins Repo. In die Spieldaten kommen nur Umriss, Bauart und Dachfarbe,
keine Hausnummern, Flurstücke oder Namen.
"""
import json
import math
import sys

M = 0.3528 * 0.5                       # Meter je PDF-Punkt bei 1:500
KIRCHE_PT = (639 * 1.2, 637 * 1.2)     # Mitte der Kirche im Plan
KIRCHE_XZ = (-46.3, 3.6)               # Mitte der Kirche im Spiel
# Gebäude mit Hausnummer im Plan, also Wohnhäuser (Bildpunkte bei 60 dpi). Nur die Lage, nicht die Nummer.
WOHNEN_PX = [
    (262, 50), (380, 87), (466, 168), (573, 100), (720, 80), (828, 32), (930, 120), (1080, 127), (1440, 121), (125, 524),
    (232, 330), (276, 368), (312, 290), (463, 290), (586, 298), (500, 387), (430, 450), (527, 524), (640, 512), (805, 534),
    (715, 227), (820, 170), (979, 202), (1272, 177), (1318, 192), (1380, 220), (1430, 250), (1190, 294), (1248, 380), (1482, 350),
    (1535, 387), (1620, 494), (1636, 543), (1713, 590), (1603, 228), (1612, 310), (1716, 482), (1806, 542), (946, 474), (1309, 520),
    (1367, 688), (1912, 646), (1926, 744), (1825, 766), (1917, 944), (1452, 835), (1418, 929), (1476, 956), (1437, 1006), (1556, 1079),
    (1594, 1166), (1436, 1146), (1460, 1249), (1370, 1167), (1226, 1250), (1317, 1004), (1327, 923), (1136, 633), (993, 788), (1078, 787),
    (1155, 876), (1068, 860), (1104, 1016), (923, 946), (840, 1077), (848, 1183), (940, 1233), (985, 1303), (697, 1077), (813, 970),
    (873, 847), (821, 768), (862, 691), (502, 714), (538, 817), (652, 798), (616, 914), (349, 641), (337, 717), (343, 800),
    (403, 838), (399, 910), (467, 990), (453, 1086), (462, 1153), (636, 1125), (711, 1193), (765, 1212), (480, 1290), (584, 1288),
    (210, 697), (170, 756), (70, 631), (55, 756),
]


def world(p):
    return ((p[0] - KIRCHE_PT[0]) * M + KIRCHE_XZ[0], (p[1] - KIRCHE_PT[1]) * M + KIRCHE_XZ[1])


def area(poly):
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(poly, poly[1:] + poly[:1]))) / 2


def inside(p, poly):
    hit = False
    for (x0, y0), (x1, y1) in zip(poly, poly[1:] + poly[:1]):
        if (y0 > p[1]) != (y1 > p[1]) and p[0] < (x1 - x0) * (p[1] - y0) / (y1 - y0) + x0:
            hit = not hit
    return hit


def turn(p, a):
    c, s = math.cos(a), math.sin(a)
    return (p[0] * c - p[1] * s, p[0] * s + p[1] * c)


def rectangles(poly):
    """Grundriss in ein bis drei Rechtecke zerlegen; die Hauptrichtung gibt die längste Kante vor."""
    e = max(zip(poly, poly[1:] + poly[:1]), key=lambda s: math.dist(*s))
    ang = math.atan2(e[1][1] - e[0][1], e[1][0] - e[0][0])
    q = [turn(p, -ang) for p in poly]
    total = area(poly)
    x0, x1 = min(p[0] for p in q), max(p[0] for p in q)
    y0, y1 = min(p[1] for p in q), max(p[1] for p in q)
    n = 0.5
    nx, ny = max(1, round((x1 - x0) / n)), max(1, round((y1 - y0) / n))
    dx, dy = (x1 - x0) / nx, (y1 - y0) / ny
    cell = [[inside((x0 + (i + .5) * dx, y0 + (j + .5) * dy), q) for i in range(nx)] for j in range(ny)]
    fresh = [r[:] for r in cell]
    out = []
    for _ in range(3):
        best = (0, None)
        for top in range(ny):
            ok = [True] * nx
            new = [0] * nx
            for bot in range(top, ny):
                for i in range(nx):
                    ok[i] = ok[i] and cell[bot][i]
                    new[i] += fresh[bot][i]
                i = 0
                while i < nx:
                    if not ok[i]:
                        i += 1
                        continue
                    k = i
                    gain = 0
                    while k < nx and ok[k]:
                        gain += new[k]
                        k += 1
                    # neue Fläche zählt, bei gleichem Gewinn das größere Rechteck
                    score = gain + 0.05 * (k - i) * (bot - top + 1)
                    if gain and score > best[0]:
                        best = (score, (i, top, k, bot + 1, gain))
                    i = k
        if best[1] is None:
            break
        i, j, k, l, gain = best[1]
        w, h = (k - i) * dx, (l - j) * dy
        if out and (gain * dx * dy < max(12.0, total * 0.09) or min(w, h) < 3.0):
            break
        for r in range(j, l):
            for c in range(i, k):
                fresh[r][c] = False
        a, b, c, d = x0 + i * dx, y0 + j * dy, x0 + k * dx, y0 + l * dy
        out.append([turn(p, ang) for p in [(a, b), (c, b), (c, d), (a, d)]])
    return out


def main():
    import pdfplumber
    from PIL import Image

    grund, luft, ziel = sys.argv[1:4]
    page = pdfplumber.open(grund).pages[0]
    house_pts = [world((x * 1.2, y * 1.2)) for x, y in WOHNEN_PX]
    photo = Image.open(luft).convert("RGB")
    res = []
    seen = set()
    for o in page.curves + page.rects:
        c = o.get("non_stroking_color")
        if not o.get("fill") or not c or not 0.85 < c[0] < 0.92:
            continue
        poly = [world(p) for p in o["pts"]]
        if math.dist(poly[0], poly[-1]) < 0.05:
            poly = poly[:-1]
        if len(poly) < 3 or area(poly) < 14.0:
            continue
        key = tuple(sorted((round(p[0], 1), round(p[1], 1)) for p in poly))
        if key in seen:
            continue
        seen.add(key)
        cx = sum(p[0] for p in poly) / len(poly)
        cz = sum(p[1] for p in poly) / len(poly)
        if math.dist((cx, cz), KIRCHE_XZ) < 12:
            continue                     # die Kirche baut kirche.gd
        a = area(poly)
        home = any(inside(p, poly) for p in house_pts)
        parts = [r for r in rectangles(poly) if min(math.dist(r[0], r[1]), math.dist(r[1], r[2])) >= 1.8]
        for k, fp in enumerate(parts):
            # Dachfarbe aus dem Luftbild: rötlich = Ziegel, sonst dunkles Dach
            red = n = 0
            for i in range(1, 8):
                for j in range(1, 8):
                    s, t = i / 8, j / 8
                    x = fp[0][0] + (fp[1][0] - fp[0][0]) * s + (fp[3][0] - fp[0][0]) * t
                    z = fp[0][1] + (fp[1][1] - fp[0][1]) * s + (fp[3][1] - fp[0][1]) * t
                    px = ((x - KIRCHE_XZ[0]) / M + KIRCHE_PT[0]) / 1.2
                    py = ((z - KIRCHE_XZ[1]) / M + KIRCHE_PT[1]) / 1.2
                    if 48 < px < 1962 and 20 < py < 1313:
                        r, g, b = photo.getpixel((int(px), int(py)))
                        red += r > 1.18 * b and r > 90
                        n += 1
            res.append({"poly": len(seen), "teil": k, "fp": fp, "a": a, "home": home, "ziegel": n == 0 or red / n > 0.45})
    res.sort(key=lambda r: (-r["a"], r["teil"]))
    buildings = []
    number = {}
    for r in res:
        nr = number.setdefault(r["poly"], len(number) + 1)
        l = max(math.dist(r["fp"][0], r["fp"][1]), math.dist(r["fp"][1], r["fp"][2]))
        s = min(math.dist(r["fp"][0], r["fp"][1]), math.dist(r["fp"][1], r["fp"][2]))
        h = (nr * 37 % 100) / 100
        if r["home"]:
            art, height = "wohnhaus", (6.0 + h * 1.2) if s > 5 else 3.0
        elif r["a"] > 70:
            art, height = "scheune", 5.6 + h if s > 6 else 3.2
        else:
            art, height = "anbau", 2.7 + h * 0.4
        fach = art == "scheune" or nr * 53 % 100 < (78 if art == "wohnhaus" else 60)
        buildings.append({
            "id": "plan_%d%s" % (nr, "abc"[r["teil"]]), "name": art.capitalize(), "art": art,
            "style": "fachwerk" if fach else "putz",
            "footprint": [[round(p[0], 2), round(p[1], 2)] for p in r["fp"]],
            "height": round(height, 2), "roof": "gable",
            "roof_color": "#7A2B30" if r["ziegel"] else "#3A3B40"})
    data = json.load(open(ziel))
    data["buildings"] = [b for b in data["buildings"] if b["id"] == "kirche"] + buildings
    json.dump(data, open(ziel, "w"), ensure_ascii=False, indent=1)
    print(len(number), "Gebäude,", len(buildings), "Baukörper,", sum(b["art"] == "wohnhaus" for b in buildings), "Wohnteile")


if __name__ == "__main__":
    main()
