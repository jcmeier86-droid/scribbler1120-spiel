#!/usr/bin/env python3
"""Adorf aus den offenen Geobasisdaten des Landes Hessen: Gelände, Häuser mit echten Dächern, Bäume.

Aufruf (nach dorf_und_hoehen.py):
  python3 amtliche_daten.py <ordner> ../Geographic_Data/dorfmitte.json

Im Ordner liegen die vier ZIP-Dateien der Gemeinde Diemelsee aus dem Downloadcenter von gds.hessen.de:
  dgm.zip   Digitales Geländemodell (DGM1)          Boden, 1 m
  dom.zip   Digitales Oberflächenmodell (DOM1)      Boden mit Bäumen und Dächern, 1 m
  lod2.zip  3D-Gebäudemodelle LoD2                  Umrisse, Trauf- und Firsthöhen, Dachformen
  dop.zip   Digitale Orthophotos DOP20              nur zum Ablesen, ob ein Dach rot oder dunkel ist

Straßen, Bäche, Wald, Plätze und Stationen bleiben, wie sie sind. Fachwerk, Türen und andere Handeinträge
übernimmt jedes Haus vom bisherigen Haus an derselben Stelle.
Braucht numpy, pillow, rasterio und shapely.
"""
import io
import json
import math
import multiprocessing
import os
import sys
import zipfile
from concurrent.futures import ProcessPoolExecutor
from functools import partial
from xml.etree import ElementTree

import numpy as np
import shapely
from PIL import Image
from rasterio.features import shapes
from rasterio.io import MemoryFile
from rasterio.transform import Affine
from shapely.geometry import LineString, MultiLineString, Point, Polygon, shape
from shapely.ops import unary_union
from shapely.strtree import STRtree

import strassen

B = "{http://www.opengis.net/citygml/building/1.0}"
G = "{http://www.opengis.net/gml}"
# Nullpunkt des Spiels in ETRS89 / UTM 32N, bestimmt aus 213 Gebäuden des Lageplans (Restfehler 0,4 m, keine Drehung)
OST, NORD = 486470.15, 5689909.09
NULL = 340.0                      # Höhe über dem Meer, die im Spiel 0 ist
WELT, GROB = (-1080, -1680, 960, 960), 6   # ganze Welt: x0, z0, x1, z1 (Vielfache von 12) und Maschenweite
KERN, FEIN = (-204, -258, 264, 180), 3     # Ortskern feiner: x0, z0, x1, z1
HAND = ("wand", "giebel", "tuer", "extra", "zur", "geschosse")
FLACH = ("1000",)


def drin(x, z, rand=0):
    """Liegt die Stelle in der Welt, mindestens rand Meter vom Kartenrand entfernt?"""
    return (x > WELT[0] + rand) & (x < WELT[2] - rand) & (z > WELT[1] + rand) & (z < WELT[3] - rand)


class Raster:
    """Kacheln von 1 km als ein Feld in Spielkoordinaten"""

    def __init__(self, datei):
        self.x0, self.y1 = 485000, 5692000
        self.z = np.full((4000, 3000), np.nan, np.float32)
        with zipfile.ZipFile(datei) as f:
            for n in f.namelist():
                if not n.endswith(".tif"):
                    continue
                e, m = (int(v) * 1000 for v in n.split("_")[2:4])
                i, j = self.y1 - 1000 - m, e - self.x0
                if 0 <= i < 4000 and 0 <= j < 3000:
                    with MemoryFile(f.read(n)) as mf, mf.open() as r:
                        a = r.read(1).astype(np.float32)
                    a[a < -999] = np.nan
                    self.z[i:i + 1000, j:j + 1000] = a

    def at(self, x, z, feld=None):
        """Bilinear, Werte gelten für die Pixelmitte"""
        feld = self.z if feld is None else feld
        c = np.asarray(x) + OST - self.x0 - 0.5
        r = self.y1 - (NORD - np.asarray(z)) - 0.5
        i, j = np.floor(r).astype(int), np.floor(c).astype(int)
        f, g = r - i, c - j
        return feld[i, j] * (1 - f) * (1 - g) + feld[i, j + 1] * (1 - f) * g + feld[i + 1, j] * f * (1 - g) + feld[i + 1, j + 1] * f * g


def glatt(z, sigma):
    r = int(math.ceil(sigma * 2.5))
    k = np.exp(-0.5 * (np.arange(-r, r + 1) / sigma) ** 2)
    k /= k.sum()
    for ax in (0, 1):
        z = sum(w * np.roll(z, s, ax) for w, s in zip(k, range(-r, r + 1)))
    return z


# ------------------------------------------------------------------ Gelände
def gelaende(dgm, alt):
    luecken = np.isnan(dgm.z)
    print("Lücken im Geländemodell: %.2f %%" % (100 * luecken.mean()))
    dgm.z[luecken] = np.nanmean(dgm.z)
    grob = glatt(dgm.z, 2.0)
    fein = glatt(dgm.z, 0.9)
    wx, wz = WELT[:2]
    ax, az = np.arange(wx, WELT[2] + 1, GROB), np.arange(wz, WELT[3] + 1, GROB)
    zg = np.round(dgm.at(*np.meshgrid(ax, az), grob) - NULL, 2)
    x0, z0, x1, z1 = KERN
    ex, ez = np.arange(x0, x1 + 1, FEIN), np.arange(z0, z1 + 1, FEIN)
    zf = dgm.at(*np.meshgrid(ex, ez), fein) - NULL
    # Rand des Kerns liegt genau auf dem groben Gitter
    for m in (0, len(ez) - 1):
        g = zg[(ez[m] - wz) // GROB, (x0 - wx) // GROB:(x1 - wx) // GROB + 1]
        zf[m] = np.interp(ex, np.arange(x0, x1 + 1, GROB), g)
    for m in (0, len(ex) - 1):
        g = zg[(z0 - wz) // GROB:(z1 - wz) // GROB + 1, (ex[m] - wx) // GROB]
        zf[:, m] = np.interp(ez, np.arange(z0, z1 + 1, GROB), g)
    cm = lambda a: [int(v) for v in np.round(a * 100).ravel()]
    return {"x": wx, "z": wz, "raster": GROB, "nx": len(ax), "nz": len(az), "null_ueber_meer": NULL, "cm": cm(zg),
            "kern": {"x": x0, "z": z0, "raster": FEIN, "nx": len(ex), "nz": len(ez), "cm": cm(zf)},
            "boden": alt["boden"], "boden_raster": alt.get("boden_raster", alt["raster"])}


# ------------------------------------------------------------------ Häuser
def spiel(p):
    return np.stack([p[:, 0] - OST, NORD - p[:, 1], p[:, 2] - NULL], 1)      # x, z, Höhe


def lies_lod2(datei):
    def flaechen(e):
        for p in e.iter(G + "Polygon"):
            v = [float(t) for t in p.find(G + "exterior").find(".//" + G + "posList").text.split()]
            yield spiel(np.array(v).reshape(-1, 3)[:-1])

    liste = []
    with zipfile.ZipFile(datei) as f:
        name = next(n for n in f.namelist() if n.endswith(".gml"))
        for _, b in ElementTree.iterparse(io.BufferedReader(f.open(name))):
            if b.tag != B + "Building":
                continue
            teile = [t[0] for t in b.findall(B + "consistsOfBuildingPart")]
            for t in [b] + teile:
                grund, dach = [], []
                for s in t.findall(B + "boundedBy"):
                    if s[0].tag == B + "GroundSurface":
                        grund += flaechen(s[0])
                    elif s[0].tag == B + "RoofSurface":
                        dach += flaechen(s[0])
                if grund and drin(*grund[0].mean(0)[:2], 25):
                    p = Polygon(grund[0][:, :2]).buffer(0)
                    if p.geom_type == "Polygon" and p.area > 5:
                        liste.append({"haus": b.get(G + "id"), "nutzung": (t.findtext(B + "function") or b.findtext(B + "function")).split("_")[1],
                                      "form": t.findtext(B + "roofType") or "1000", "p": p, "unten": grund[0][:, 2].min(), "dach": dach})
            b.clear()
    return liste


def neubauten(liste, neu, dgm):
    """Häuser, die im Gebäudemodell noch fehlen: Umriss aus der Karte, Dach als Gestaltung (Satteldach oder flach)"""
    polys = [Polygon(n["points"]).buffer(0) for n in neu]
    baum = STRtree(polys)
    out = [b for b in liste if not any(polys[i].intersection(b["p"]).area > 0.5 * b["p"].area for i in baum.query(b["p"]))]
    for nr, (n, p) in enumerate(zip(neu, polys)):
        r = np.array(p.exterior.coords)[:-1]
        boden = dgm.at(r[:, 0], r[:, 1]) - NULL
        unten = float(boden.min())
        wohnt = 75 < p.area < 330
        e = {"haus": "neu_%d" % nr, "nutzung": "1000" if wohnt else ("3000" if n.get("hand") else "2000"), "form": "3100", "p": p, "unten": unten, "dach": []}
        traufe = float(boden.mean()) + n.get("traufe", 3.4 if wohnt else (4.6 if p.area >= 330 else 2.5))
        if n.get("flach") or p.area < 45:
            e["form"] = "1000"
            e["dach"] = [np.c_[r, np.full(len(r), traufe)]]
        else:
            q = np.array(p.minimum_rotated_rectangle.exterior.coords)[:4]
            if np.linalg.norm(q[1] - q[0]) < np.linalg.norm(q[2] - q[1]):
                q = np.roll(q, -1, 0)                   # q0-q1 ist die lange Seite
            m0, m1 = (q[0] + q[3]) / 2, (q[1] + q[2]) / 2
            steil = n.get("neigung", 0.7 if wohnt else 0.3)
            d = (q[3] - q[0]) / np.linalg.norm(q[3] - q[0])
            halb = np.linalg.norm(q[3] - q[0]) / 2
            for h in (Polygon([q[0], q[1], m1, m0]), Polygon([m0, m1, q[2], q[3]])):
                for t in shapely.get_parts(p.intersection(h)):
                    if t.geom_type == "Polygon" and t.area > 0.5:
                        k = np.array(t.exterior.coords)[:-1]
                        e["dach"].append(np.c_[k, traufe + (halb - np.abs((k - m0) @ d)) * steil])
        out.append(e)
    return out


def ebene(q):
    """Ausgleichsebene h = a x + b z + c"""
    m = q[:, :2].mean(0)
    s, *_ = np.linalg.lstsq(np.c_[q[:, :2] - m, np.ones(len(q))], q[:, 2], rcond=None)
    return s[0], s[1], s[2] - s[0] * m[0] - s[1] * m[1]


def hoehe(e, x, z):
    return e[0] * x + e[1] * z + e[2]


class Doerfchen:
    """Alle Baukörper mit Suchbaum, um Nachbarn und Dachhöhen zu finden"""

    def __init__(self, liste):
        self.l = liste
        for b in liste:
            b["fl"] = []
            for q in b["dach"]:
                p = Polygon(q[:, :2]).buffer(0)
                if p.geom_type == "Polygon" and p.area > 0.4:
                    b["fl"].append((p, ebene(q)))
        self.baum = STRtree([b["p"] for b in liste])

    def dach(self, b, x, z):
        """Dachhöhe eines Baukörpers an einer Stelle (nächste Dachfläche)"""
        pt = Point(x, z)
        d, e = min(((p.distance(pt), i) for i, (p, _) in enumerate(b["fl"])), default=(0, -1))
        return hoehe(b["fl"][e][1], x, z) if e >= 0 else b["unten"] + 3.0

    def nachbar(self, b, x, z):
        """Höchstes Dach eines anderen Baukörpers an dieser Stelle"""
        pt = Point(x, z)
        return max((self.dach(self.l[i], x, z) for i in self.baum.query(pt) if self.l[i] is not b and self.l[i]["p"].contains(pt)), default=-1e9)


def waende(dorf, b):
    p = b["p"].simplify(0.25)
    if p.geom_type != "Polygon" or p.area < 4:
        p = b["p"]
    ring = np.array(p.exterior.coords)[:-1]
    if p.exterior.is_ccw:
        ring = ring[::-1]                    # im Uhrzeigersinn (x, z): außen liegt bei (d_z, -d_x)
    out = []
    for i in range(len(ring)):
        a, c = ring[i], ring[(i + 1) % len(ring)]
        ln = np.linalg.norm(c - a)
        if ln < 0.2:
            continue
        d = (c - a) / ln
        o = np.array([-d[1], d[0]])
        if p.contains(Point(*((a + c) / 2 + o * 0.05))):
            o = -o
        k = max(2, int(ln / 0.4) + 1)
        s = np.linspace(0, ln, k)
        h = np.array([dorf.dach(b, *(a + d * min(max(t, 0.12), ln - 0.12) - o * 0.12)) for t in s])
        # nur das Stück bauen, das nicht vom Nachbarn verdeckt ist
        frei = [dorf.nachbar(b, *(a + d * min(max(t, 0.25), ln - 0.25) + o * 0.35)) < y - 0.3 for t, y in zip(s, h)]
        if sum(frei) < 2:
            continue
        if not all(frei):
            von, bis = max(frei.index(True) - 1, 0), min(k - frei[::-1].index(True), k - 1)
            if s[bis] - s[von] < ln - 1.0:
                a, c, s, h = a + d * s[von], a + d * s[bis], s[von:bis + 1] - s[von], h[von:bis + 1]
        prof = LineString(np.c_[s, h]).simplify(0.18).coords
        out.append([round(float(v), 2) for v in (*a, *c, *o)] + [[round(float(v), 2) for t in prof for v in t]])
    return [[round(float(v), 2) for v in q] for q in ring], out


def dachflaechen(dorf, b):
    """Dachflächen mit Überstand an freien Kanten"""
    klein = b["p"].area < 14
    out = []
    for p, e in b["fl"]:
        q = p.simplify(0.1)
        if q.geom_type != "Polygon" or q.area < 0.4:
            continue
        r = np.array(q.exterior.coords)[:-1]
        if q.exterior.is_ccw:
            r = r[::-1]
        n = len(r)
        neig = math.hypot(e[0], e[1])
        ab, linien = [], []
        for i in range(n):
            a, c = r[i], r[(i + 1) % n]
            ln = np.linalg.norm(c - a)
            d = (c - a) / max(ln, 1e-6)
            o = np.array([d[1], -d[0]])
            m = (a + c) / 2
            if q.contains(Point(*(m + o * 0.03))):
                o = -o
            # frei, wo weder die eigene noch eine etwa gleich hohe Dachfläche des Nachbarn anschließt
            aussen = ln > 0.3 and sum(1 for t in (0.2, 0.5, 0.8) for v in [a + (c - a) * t + o * 0.3]
                                      if not b["p"].contains(Point(*v)) and dorf.nachbar(b, *v) < hoehe(e, *v) - 0.8) >= 2
            wd = 0.0
            if aussen:
                traufe = neig > 0.15 and (e[0] * o[0] + e[1] * o[1]) < -0.7 * neig
                wd = (0.16 if klein or neig < 0.1 else (0.5 if traufe else 0.36))
            ab.append(int(aussen))
            linien.append((a + o * wd, d, o, wd))
        neu = []
        for i in range(n):
            p0, d0, o0, w0 = linien[i - 1]
            p1, d1, o1, w1 = linien[i]
            kr = d0[0] * d1[1] - d0[1] * d1[0]
            if abs(kr) < 0.15:
                v = r[i] + (o0 * w0 if w0 > w1 else o1 * w1)
            else:
                t = ((p1[0] - p0[0]) * d1[1] - (p1[1] - p0[1]) * d1[0]) / kr
                v = p0 + d0 * t
                if np.linalg.norm(v - r[i]) > 1.2:
                    v = r[i] + o0 * w0 + o1 * w1
            neu += [round(float(v[0]), 2), round(float(hoehe(e, *v)), 2), round(float(v[1]), 2)]
        out.append(["".join(map(str, ab)), neu])
    return out


def aufbauten(dorf, b, dom):
    """Gauben und Schornsteine dort, wo das Oberflächenmodell über der glatten Dachfläche liegt"""
    gauben, kamine = [], []
    for p, e in b["fl"]:
        neig = math.hypot(e[0], e[1])
        if not 0.55 < neig < 1.7 or p.area < 28:
            continue
        o = -np.array(e[:2]) / neig                     # hangabwärts
        u = np.array([-o[1], o[0]])
        x0, z0, x1, z1 = p.bounds
        gx, gz = np.meshgrid(np.arange(math.floor(x0), x1 + 1), np.arange(math.floor(z0), z1 + 1))
        rest = dom.at(gx, gz) - NULL - hoehe(e, gx, gz)
        innen = p.buffer(-0.8)
        ok = np.array([[innen.contains(Point(x, z)) for x, z in zip(*r)] for r in zip(gx, gz)])
        rest[~ok] = 0
        rest -= np.median(rest[ok]) if ok.any() else 0
        gesehen = ~(ok & (rest > 0.55))
        for i, j in zip(*np.nonzero(~gesehen)):
            if gesehen[i, j]:
                continue
            stapel, blob = [(i, j)], []
            gesehen[i, j] = True
            while stapel:
                m, k = stapel.pop()
                blob.append((m, k))
                for q, w in ((m + 1, k), (m - 1, k), (m, k + 1), (m, k - 1)):
                    if 0 <= q < ok.shape[0] and 0 <= w < ok.shape[1] and not gesehen[q, w]:
                        gesehen[q, w] = True
                        stapel.append((q, w))
            pts = np.array([[gx[m, k], gz[m, k]] for m, k in blob], float)
            h = max(rest[m, k] for m, k in blob)
            c = pts.mean(0)
            if 3 <= len(blob) <= 26 and h < 3.2:
                br = min(max(np.ptp(pts @ u), 1.2), 5.0)
                vorn = c + o * ((pts @ o).max() - c @ o + 0.3)
                if p.buffer(-0.5).contains(Point(*vorn)):
                    gauben.append([round(float(v), 2) for v in (vorn[0], hoehe(e, *vorn), vorn[1], o[0], o[1], neig, br / 2 + 0.2)])
            elif len(blob) <= 2 and h > 0.7:
                kamine.append([round(float(v), 2) for v in (c[0], hoehe(e, *c), c[1])])
    return gauben[:6], kamine[:2]


def dachfarbe(datei, liste):
    """Mittlere Farbe jedes Dachs im Luftbild: rot (Ziegel) oder dunkel (Schiefer, Beton)"""
    bilder = {}
    with zipfile.ZipFile(datei) as f:
        namen = [n for n in f.namelist() if n.endswith(".jpg")]
        for b in liste:
            c = b["p"].representative_point()
            innen = b["p"].buffer(-0.8)
            q = innen if not innen.is_empty and innen.geom_type == "Polygon" else b["p"]
            x0, z0, x1, z1 = q.bounds
            w = []
            for x in np.linspace(x0, x1, 9):
                for z in np.linspace(z0, z1, 9):
                    if not q.contains(Point(x, z)):
                        continue
                    e, n = x + OST, NORD - z
                    k = "_%d_%d_" % (e // 1000, n // 1000)
                    if k not in bilder:
                        im = Image.open(io.BytesIO(f.read(next(m for m in namen if k in m)))).convert("RGB")
                        bilder[k] = np.asarray(im)
                    im = bilder[k]
                    s = im.shape[0] / 1000
                    w.append(im[min(int((1000 - n % 1000) * s), im.shape[0] - 1), min(int((e % 1000) * s), im.shape[1] - 1)])
            w = np.array(w, float).reshape(-1, 3)
            b["hell"] = float(np.median(w.sum(1))) if len(w) else 330.0
            # die sonnige Dachseite zeigt die Farbe, die Schattenseite ist immer grau
            b["rot"] = bool(len(w)) and float(np.quantile(w[:, 0] / (w[:, 2] + 8), 0.72)) > 1.22


def haeuser(liste, alt, dgm, dom, wege, aussehen=()):
    dorf = Doerfchen(liste)
    altp = [Polygon(b["footprint"]).buffer(0) for b in alt]
    altbaum = STRtree(altp)
    weg_mitte = MultiLineString([r["points"] for r in wege])
    gross = {}
    for b in liste:
        gross[b["haus"]] = max(gross.get(b["haus"], 0), b["p"].area)
    vergeben, out = set(), []
    for nr, b in enumerate(liste):
        p = b["p"]
        nah = max(((altp[i].intersection(p).area / min(p.area, altp[i].area), altp[i].intersection(p).area, int(i)) for i in altbaum.query(p)), key=lambda t: t[1], default=(0, 0, -1))
        if nah[2] >= 0 and alt[nah[2]]["id"] == "kirche" and nah[0] > 0.2 or p.intersects(Polygon([(-70, -8), (-22, -8), (-22, 15), (-70, 15)])) and b["nutzung"].startswith("304"):
            continue
        von = alt[nah[2]] if nah[0] > 0.3 else {}
        if weg_mitte.crosses(p) and b["form"] in FLACH and weg_mitte.intersection(p).length > 7 and max(y for f in dachflaechen(dorf, b) for y in f[1][1::3]) - b["unten"] < 3.2:
            continue                                # Brückenplatte, kein Haus
        haupt = p.area >= gross[b["haus"]] - 0.01
        ring, wd = waende(dorf, b)
        dach = dachflaechen(dorf, b)
        if not dach:
            continue
        first = max(max(d[1][1::3]) for d in dach)
        hoch = first - b["unten"]
        if b["nutzung"].startswith(("2", "9")):
            art = "scheune" if p.area > 70 and hoch > 5 else "anbau"
        else:
            art = "wohnhaus" if hoch > 4.2 and (haupt or p.area > 45) else "anbau"
        if b["nutzung"] == "1610":
            art = "dach"
        elif haupt and "wand" in von:
            art = von["art"]
        e = {"id": von["id"] if von.get("id") and von["id"] not in vergeben and haupt else "amt_%d" % nr, "name": von.get("name", art.capitalize()) if haupt else art.capitalize(),
             "art": art, "style": von.get("style", "fachwerk" if art == "scheune" and hash_(nr) < 0.5 else "putz"), "footprint": ring, "unten": round(float(b["unten"]), 2),
             "height": round(float(hoch), 2), "roof_color": "#7A2B30" if b["rot"] else "#3A3B40", "hell": round(min(max(b["hell"] / 330, 0.75), 1.2), 2), "waende": wd, "dach": dach}
        if b["form"] in FLACH:
            e["flach"] = True
            if art == "anbau":
                e["style"] = "putz"         # Garagen und flache Anbauten sind verputzt, kein Fachwerk
        if not haupt:
            e["neben"] = True
        for k in HAND:
            if k in von and (haupt or k in ("wand", "geschosse")) and (haupt or art != "anbau"):
                e[k] = von[k]
        if e["id"] == von.get("id"):
            vergeben.add(e["id"])
        if art != "dach" and b["form"] not in FLACH:
            ga, ka = aufbauten(dorf, b, dom)
            if art == "wohnhaus" and ga and "extra" not in e:
                e["gauben"] = ga
            if ka and art == "wohnhaus":
                e["kamine"] = ka
        out.append(e)
    # von Hand notiertes Aussehen einzelner Häuser, gefunden über einen Punkt im Umriss
    for a in aussehen:
        for e in out:
            if Polygon(e["footprint"]).contains(Point(a["pos"])):
                e.update({k: v for k, v in a.items() if k != "pos"})
    # ein besonderes Bauteil gehört an den größten Baukörper mit richtigem Dach
    for x in {e["extra"] for e in out if "extra" in e}:
        l = sorted((e for e in out if e.get("extra") == x), key=lambda e: (not e.get("flach"), Polygon(e["footprint"]).area), reverse=True)
        for e in l[1:]:
            e.pop("extra")
            e["neben"] = True
            e["id"], l[0]["id"] = sorted((e["id"], l[0]["id"]), key=lambda i: not i.startswith("amt_"), reverse=False)
    return out


def hash_(n):
    return (n * 2654435761 % 2 ** 32) / 2 ** 32


# ------------------------------------------------------------------ Bäume
def baeume(dgm, dom, liste, data, hof):
    """Baumkronen als Hochpunkte im Oberflächenmodell: [x, z, Höhe]"""
    h = glatt(np.nan_to_num(dom.z - dgm.z), 0.8)
    ho = np.max([np.roll(h, (i, j), (0, 1)) for i in range(-2, 3) for j in range(-2, 3) if i * i + j * j <= 5], 0)
    hoch = np.argwhere((h >= ho) & (h > 1.3))
    haus = STRtree([b["p"].buffer(1.2) for b in liste])
    wald = STRtree([Polygon(w["points"]).buffer(2) for w in data["waelder"]])
    weg = STRtree([LineString(r["points"]).buffer(r["width"] / 2 + 2.1) for r in data["roads"]] + [LineString(w["points"]).buffer(1.8) for w in data["water"]])
    # niedrige Hochpunkte auf Höfen und Parkplätzen sind Autos, keine Büsche
    pflaster = STRtree(list(shapely.get_parts(unary_union([hof.buffer(1.5)] + [Polygon(p["points"]) for p in data["plaetze"]]))))
    pts = sorted(((float(h[i, j]), j + 0.5 + dom.x0 - OST, NORD - (dom.y1 - i - 0.5)) for i, j in hoch), reverse=True)
    netz, out = {}, []
    for hh, x, z in pts:
        if not drin(x, z, 20) or hh > 38:
            continue
        ab = 3.2 if hh < 3 else 3.5 + hh * 0.16
        key = (int(x // 10), int(z // 10))
        if any(math.hypot(x - a, z - c) < max(ab, d) for i in (-1, 0, 1) for k in (-1, 0, 1) for a, c, d in netz.get((key[0] + i, key[1] + k), ())):
            continue
        pt = Point(x, z)
        if any(t.geometries[i].contains(pt) for t in (haus, wald, weg) for i in t.query(pt)):
            continue
        if hh < 2.8 and any(pflaster.geometries[i].contains(pt) for i in pflaster.query(pt)):
            continue
        netz.setdefault(key, []).append((x, z, ab))
        out.append([round(x, 1), round(z, 1), round(hh, 1)])
    return out


MODELLE = {}                                    # dgm und dom für die Unterprozesse


def _graue(datei, n):
    """Graue, ebene Flächen einer Luftbildkachel (1 km)"""
    dgm, dom = MODELLE["dgm"], MODELLE["dom"]
    s = 2.5                                     # Bildpunkte je Meter
    e, m = (int(v) * 1000 for v in n.split("_")[2:4])
    gx, gz = e - OST, NORD - m - 1000           # linke obere Ecke im Spiel
    if gx > WELT[2] or gz > WELT[3] or gx + 1000 < WELT[0] or gz + 1000 < WELT[1]:
        return []
    with zipfile.ZipFile(datei) as f:
        a = np.asarray(Image.open(io.BytesIO(f.read(n))).convert("RGB").resize((int(1000 * s),) * 2, Image.BOX)).astype(np.float32)
    r, g, b = a.transpose(2, 0, 1)
    summe = r + g + b + 1
    mitte = (np.arange(int(1000 * s)) + 0.5) / s
    x, z = np.meshgrid(np.clip(mitte + gx, WELT[0], WELT[2]), np.clip(mitte + gz, WELT[1], WELT[3]))
    grau = (np.abs(2 * g - r - b) / summe < 0.035) & (np.abs(r - b) / summe < 0.09) & (summe > 225)
    grau &= drin(x, z)
    grau[grau] = dom.at(x[grau], z[grau]) - dgm.at(x[grau], z[grau]) < 0.5
    q = [shape(q).buffer(0) for q, v in shapes(grau.astype(np.uint8), mask=grau, transform=Affine(1 / s, 0, gx, 0, 1 / s, gz)) if v]
    return [p for p in q if p.area > 6]


def hoefe(datei, dgm, dom, haeuser):
    """Gepflasterte Höfe und Plätze: graue, ebene Flächen im Luftbild rund um die Häuser"""
    nah = unary_union([Polygon(b["footprint"]).buffer(20, quad_segs=2) for b in haeuser])
    with zipfile.ZipFile(datei) as f:
        namen = [n for n in f.namelist() if n.endswith(".jpg")]
    MODELLE.update(dgm=dgm, dom=dom)
    # fork: die Höhenmodelle liegen schon im Speicher und werden nicht kopiert
    with ProcessPoolExecutor(3, mp_context=multiprocessing.get_context("fork")) as pool:
        flaechen = [p for l in pool.map(partial(_graue, datei), namen) for p in l]
    h = unary_union(flaechen).intersection(nah)
    h = h.buffer(0.7, quad_segs=2).buffer(-1.7, quad_segs=2).buffer(1.0, quad_segs=2)
    return unary_union([Polygon(p.exterior, [i for i in p.interiors if Polygon(i).area > 12]) for p in h.geoms if p.area > 30]).simplify(0.4)


def bach_ins_bett(baeche, dgm):
    """Bachläufe auf die tiefste Linie im Geländemodell rücken, höchstens 6 m zur Seite"""
    fein = glatt(dgm.z, 1.0)
    for w in baeche:
        ln = LineString(w["points"])
        n = max(2, int(ln.length / 4) + 1)
        p = np.array([ln.interpolate(v).coords[0] for v in np.linspace(0, ln.length, n)])
        t = np.gradient(p, axis=0)
        q = np.stack([-t[:, 1], t[:, 0]], 1) / np.maximum(np.hypot(*t.T), 1e-6)[:, None]
        ab = np.arange(-6, 6.1, 0.5)
        ort = p[:, None] + q[:, None] * ab[None, :, None]
        h = dgm.at(np.clip(ort[..., 0], WELT[0], WELT[2]), np.clip(ort[..., 1], WELT[1], WELT[3]), fein)
        v = ab[np.argmin(h + 0.012 * ab ** 2, 1)]
        for _ in range(6):                      # Ausreißer (Brücken, Durchlässe) weg und glätten
            v[1:-1] = np.median(np.stack([v[:-2], v[1:-1], v[2:]]), 0)
        for _ in range(4):
            v[1:-1] = (v[:-2] + 2 * v[1:-1] + v[2:]) / 4
        neu = LineString(p + q * v[:, None]).simplify(0.3)
        w["points"] = [[round(x, 2), round(z, 2)] for x, z in neu.coords]


def wege_freihalten(wege, haeuser):
    """Straßen, die nach der Karte ein Hauseck schneiden, neben dem Haus vorbeiführen"""
    ps = [Polygon(b["footprint"]).buffer(0) for b in haeuser if b["art"] != "dach"]
    baum = STRtree(ps)
    for r in wege:
        for _ in range(3):
            ln = LineString(r["points"])
            treffer = [ps[i] for i in baum.query(ln) if ln.intersection(ps[i]).length > 0.5]
            if not treffer:
                break
            for p in treffer:
                if ln.intersection(p).is_empty:
                    continue
                ab = r["width"] / 2 + 0.4
                m = ln.intersection(p).centroid
                rand = p.buffer(ab, join_style=2).exterior
                z = rand.interpolate(rand.project(m))
                pts = [q for q in r["points"] if not p.buffer(ab * 0.6).contains(Point(q))]
                w = [LineString(r["points"]).project(Point(q)) for q in pts]
                n = sum(v < ln.project(m) for v in w)
                pts.insert(n, [round(z.x, 2), round(z.y, 2)])
                if len(pts) > 1:
                    r["points"] = pts
                    ln = LineString(pts)
                    print("Straße verlegt:", r["name"] or "Weg", pts[n])


def main():
    ordner, datei = sys.argv[1:3]
    pfad = lambda n: os.path.join(ordner, n + ".zip")
    hdatei = os.path.join(os.path.dirname(datei), "hoehen.json")
    data = json.load(open(datei))
    dgm, dom = Raster(pfad("dgm")), Raster(pfad("dom"))
    gel = gelaende(dgm, json.load(open(hdatei)))
    liste = neubauten(lies_lod2(pfad("lod2")), data.get("neubauten", []), dgm)
    dachfarbe(pfad("dop"), liste)
    alt = data["buildings"]
    neu = haeuser(liste, alt, dgm, dom, data["roads"], data.get("aussehen", []))
    data["buildings"] = [b for b in alt if b["id"] == "kirche"] + neu
    wege_freihalten(data["roads"], neu)
    bach_ins_bett(data["water"], dgm)
    strassen.einebnen(gel, data["roads"], data["water"])
    hof = hoefe(pfad("dop"), dgm, dom, neu)
    data["belag"] = strassen.belag(data, gel, hof)
    data["baeume"] = baeume(dgm, dom, liste, data, hof)
    data["source"] = ("Gelände, Gebäude mit Dachformen, Baumstandorte und Dachfarben: Geobasisdaten der Hessischen Verwaltung für Bodenmanagement und "
                      "Geoinformation (HVBG), DGM1, DOM1, LoD2 und DOP20, Open Data. Straßen und Wirme im Ortskern nach dem Lageplan 1:500 (HVBG, Stand 2011). "
                      "Übrige Straßen, Bäche und Wald: © OpenStreetMap-Mitwirkende (ODbL), über Overture Maps. Umrisse leicht vereinfacht; Fachwerk, Fenster und Türen sind Gestaltung.")
    json.dump(data, open(datei, "w"), ensure_ascii=False, separators=(",", ":"))
    json.dump(gel, open(hdatei, "w"), separators=(",", ":"))
    ids = {b["id"] for b in data["buildings"]}
    print(len(neu), "Baukörper,", sum(len(b["waende"]) for b in neu), "Wände,", sum(len(b["dach"]) for b in neu), "Dachflächen,",
          sum(len(b.get("gauben", [])) for b in neu), "Gauben,", sum(len(b.get("kamine", [])) for b in neu), "Schornsteine")
    print(len(data["baeume"]), "Bäume, davon über 4 m:", sum(b[2] > 4 for b in data["baeume"]))
    print("Handeinträge verloren:", [b["id"] for b in alt if any(k in b for k in HAND) and b["id"] not in ids])
    print("rote Dächer:", sum(b["roof_color"] == "#7A2B30" for b in neu))


if __name__ == "__main__":
    main()
