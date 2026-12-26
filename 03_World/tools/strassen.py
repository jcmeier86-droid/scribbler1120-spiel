"""Straßen ins Gelände einbetten, aufgerufen von amtliche_daten.py.

einebnen()  legt das Gelände quer zur Fahrbahn waagerecht und lässt es neben der Straße weich auslaufen.
belag()     macht aus den Straßenlinien fertige Flächen (Fahrbahn mit runden Einmündungen, Gehweg, Bordstein, Rinne,
            Erdsaum, Feldweg, Bach), zerschnitten an den Maschen des Geländes. So liegt jede Fläche überall genau auf
            dem Boden und nichts schwebt oder versinkt.
"""
import base64
import zlib

import numpy as np
import shapely
from shapely.geometry import LineString, Polygon, box
from shapely.ops import unary_union

GEHWEG = 1.5          # Breite der Gehwege in Metern
SCHMAL = 1.1          # in den engen Straßen
BORD = 0.22           # Breite des Bordsteins
VIERTEL = 240          # Kantenlänge der Gebiete, wie VIERTEL in world_builder.gd
RINNE = 0.35          # Randsteine an Straßen ohne Gehweg
BETT = 0.6            # so tief liegt der Bach unter der Wiese
BACH = 1.5            # halbe Breite des Wassers, dazu 0,6 m Ufersteine


class Netz:
    """Beide Höhengitter aus hoehen.json, Dreiecke wie in terrain.gd (Diagonale von links oben nach rechts unten)"""

    def __init__(self, gel):
        k = gel["kern"]
        self.w0, self.grob, self.fein = (gel["x"], gel["z"]), gel["raster"], k["raster"]
        self.welt = np.array(gel["cm"], float).reshape(gel["nz"], gel["nx"]) / 100
        self.kern = np.array(k["cm"], float).reshape(k["nz"], k["nx"]) / 100
        self.k0 = (k["x"], k["z"])
        self.w1 = tuple(o + (n - 1) * self.grob for o, n in zip(self.w0, (gel["nx"], gel["nz"])))
        self.k1 = (k["x"] + (k["nx"] - 1) * self.fein, k["z"] + (k["nz"] - 1) * self.fein)

    def hoehe(self, x, z):
        def an(h, x0, z0, s):
            gx = np.clip((x - x0) / s, 0, h.shape[1] - 1.001)
            gz = np.clip((z - z0) / s, 0, h.shape[0] - 1.001)
            i, j = gz.astype(int), gx.astype(int)
            f, g = gz - i, gx - j
            return h[i, j] * (1 - f) * (1 - g) + h[i, j + 1] * (1 - f) * g + h[i + 1, j] * f * (1 - g) + h[i + 1, j + 1] * f * g
        innen = (x >= self.k0[0]) & (x <= self.k1[0]) & (z >= self.k0[1]) & (z <= self.k1[1])
        return np.where(innen, an(self.kern, *self.k0, self.fein), an(self.welt, *self.w0, self.grob))


def _verlauf(netz, wege, tiefer=0.0):
    """Stützpunkte mit geglätteter Höhe entlang jeder Linie: [halbe Breite, Punkte, Höhen]"""
    linien = []
    for r in wege:
        ln = LineString(r["points"])
        s = np.linspace(0, ln.length, max(2, int(ln.length / 2) + 1))
        p = shapely.get_coordinates(shapely.line_interpolate_point(ln, s))
        h = netz.hoehe(p[:, 0], p[:, 1])
        # Höhenverlauf entlang der Straße glätten; die Enden bleiben, damit Anschlüsse zusammenpassen
        for _ in range(12):
            h[1:-1] = (h[:-2] + 2 * h[1:-1] + h[2:]) / 4
        linien.append((r["width"] / 2, p, h - tiefer))
    return linien


def _angleichen(netz, linien):
    for feld, x0, z0, s in ((netz.welt, *netz.w0, netz.grob), (netz.kern, *netz.k0, netz.fein)):
        summe, gewicht, stark = np.zeros_like(feld), np.zeros_like(feld), np.zeros_like(feld)
        for halb, p, h in linien:
            eben, aus = halb + s * 0.6, 2.5 + s
            rand = eben + aus
            j0, i0 = np.maximum(np.floor((p.min(0) - rand - (x0, z0)) / s).astype(int), 0)
            j1, i1 = np.ceil((p.max(0) + rand - (x0, z0)) / s).astype(int) + 1
            i1, j1 = min(i1, feld.shape[0]), min(j1, feld.shape[1])
            if i1 <= i0 or j1 <= j0:
                continue
            zz, xx = np.mgrid[i0:i1, j0:j1]
            q = np.stack([xx.ravel() * s + x0, zz.ravel() * s + z0], 1)
            d, hh = np.full(len(q), 1e9), np.zeros(len(q))
            for a, b, ha, hb in zip(p[:-1], p[1:], h[:-1], h[1:]):
                ab = b - a
                t = np.clip(((q - a) @ ab) / max(ab @ ab, 1e-9), 0, 1)
                e = np.hypot(*(q - a - t[:, None] * ab).T)
                m = e < d
                d[m], hh[m] = e[m], (ha + t * (hb - ha))[m]
            g = np.clip(1 - d / rand, 0, 1) ** 2
            t = np.clip((rand - d) / aus, 0, 1)
            ij = (zz.ravel(), xx.ravel())
            summe[ij] += g * hh
            gewicht[ij] += g
            stark[ij] = np.maximum(stark[ij], t * t * (3 - 2 * t))
        ziel = np.divide(summe, gewicht, out=feld.copy(), where=gewicht > 0)
        feld += (ziel - feld) * stark


def einebnen(gel, wege, baeche):
    netz = Netz(gel)
    k = gel["kern"]
    strassen = _verlauf(netz, wege)           # vor dem Bachbett messen, damit Brücken nicht durchhängen
    _angleichen(netz, _verlauf(netz, [{"points": w["points"], "width": 1.0} for w in baeche], BETT))
    _angleichen(netz, strassen)
    # Rand des Kerns liegt genau auf dem groben Gitter
    f = netz.grob // netz.fein
    j, i = int((netz.k0[0] - netz.w0[0]) // netz.grob), int((netz.k0[1] - netz.w0[1]) // netz.grob)
    nz, nx = netz.kern.shape
    aussen = np.round(netz.welt[i:i + (nz - 1) // f + 1, j:j + (nx - 1) // f + 1], 2)
    for m in (0, -1):
        netz.kern[m] = np.interp(np.arange(nx), np.arange(0, nx, f), aussen[m])
        netz.kern[:, m] = np.interp(np.arange(nz), np.arange(0, nz, f), aussen[:, m])
    cm = lambda a: [int(v) for v in np.round(a * 100).ravel()]
    gel["cm"], k["cm"] = cm(netz.welt), cm(netz.kern)


def _teile(flaeche, kante):
    """Fläche in Kacheln zerlegen, damit der Zuschnitt schnell bleibt"""
    x0, z0, x1, z1 = flaeche.bounds
    if max(x1 - x0, z1 - z0) <= kante:
        return [flaeche]
    halb = (box(x0, z0, (x0 + x1) / 2, z1), box((x0 + x1) / 2, z0, x1, z1)) if x1 - x0 > z1 - z0 else (box(x0, z0, x1, (z0 + z1) / 2), box(x0, (z0 + z1) / 2, x1, z1))
    return [t for b in halb for g in [flaeche.intersection(b)] if not g.is_empty for t in _teile(g, kante)]


def _dreiecke(flaeche, netz):
    """Fläche an den Geländedreiecken zerschneiden: Punkte in cm, Dreiecke, freie Kanten"""
    kern = box(*netz.k0, *netz.k1)
    stuecke = []
    for teil, x0, z0, s in ((flaeche.intersection(kern), *netz.k0, netz.fein), (flaeche.difference(kern), *netz.w0, netz.grob)):
        for t in _teile(teil, 40) if not teil.is_empty else []:
            a, c, b, d = t.bounds
            xs, zs = np.meshgrid(np.arange((a - x0) // s, (b - x0) // s + 1) * s + x0, np.arange((c - z0) // s, (d - z0) // s + 1) * s + z0)
            xs, zs = xs.ravel(), zs.ravel()
            ecken = [np.stack([np.stack([xs + u * s, zs + v * s], 1) for u, v in e], 1) for e in (((0, 0), (1, 0), (1, 1), (0, 0)), ((0, 0), (1, 1), (0, 1), (0, 0)))]
            g = shapely.intersection(shapely.polygons(np.concatenate(ecken)), t)
            g = shapely.get_parts(g[~shapely.is_empty(g)])
            stuecke.append(g[shapely.area(g) > 0.003])
    if not stuecke:
        return None
    drei = shapely.get_parts(shapely.constrained_delaunay_triangles(np.concatenate(stuecke)))
    c = np.round(shapely.get_coordinates(drei).reshape(-1, 4, 2)[:, :3] * 100).astype(int)
    f = (c[:, 1, 0] - c[:, 0, 0]) * (c[:, 2, 1] - c[:, 0, 1]) - (c[:, 1, 1] - c[:, 0, 1]) * (c[:, 2, 0] - c[:, 0, 0])
    c = c[np.abs(f) > 20]
    c[f[np.abs(f) > 20] < 0] = c[f[np.abs(f) > 20] < 0][:, ::-1]        # alle gleich herum
    punkte, i = np.unique(c.reshape(-1, 2), axis=0, return_inverse=True)
    i = i.reshape(-1, 3)
    kanten = np.concatenate([i[:, [0, 1]], i[:, [1, 2]], i[:, [2, 0]]])
    alle = {(a, b) for a, b in kanten.tolist()}
    return {"p": punkte, "i": i, "k": np.array([k for k in kanten.tolist() if (k[1], k[0]) not in alle])}


def _packen(a):
    """[Länge in Bytes, Ganzzahlen (32 Bit) mit zlib gepackt als Base64], gelesen von world_builder.gd"""
    roh = np.ascontiguousarray(a, "<i4").tobytes()
    return [len(roh), base64.b64encode(zlib.compress(roh, 9)).decode()]


def _viertel(lagen):
    """Nach Gebieten teilen: das Spiel baut den Ortskern sofort und die Ränder danach. {"x|z": {Lage: {p, i, k}}}"""
    out = {}
    for name, d in lagen.items():
        for art in ("i", "k"):
            if art not in d or not len(d[art]):
                continue
            feld = np.floor(d["p"][d[art][:, 0]] / 100 / VIERTEL).astype(int)
            for f in np.unique(feld, axis=0):
                teil = d[art][(feld == f).all(1)]
                out.setdefault("%d|%d" % tuple(f), {}).setdefault(name, {})[art] = teil
        for v in out.values():
            if name in v:
                t = v[name]
                alle = np.concatenate([a.ravel() for a in t.values()])
                nr, neu = np.unique(alle, return_inverse=True)
                n = 0
                for art in list(t):
                    g = t[art].size
                    t[art] = _packen(neu[n:n + g])
                    n += g
                t["p"] = _packen(d["p"][nr])
    return out


def _sauber(g, r=0.25, klein=2.0):
    """Splitter entfernen"""
    g = g.buffer(-r, join_style=2).buffer(r, join_style=2)
    return unary_union([p for p in shapely.get_parts(g) if p.geom_type == "Polygon" and p.area > klein])


def belag(data, gel, hoefe):
    netz = Netz(gel)
    welt = box(*netz.w0, *netz.w1).buffer(-0.5)
    puffer = lambda r, plus=0.0: LineString(r["points"]).buffer(r["width"] / 2 + plus, quad_segs=4)
    strassen = [r for r in data["roads"] if not r.get("feldweg")]
    haus = unary_union([Polygon(b["footprint"]).buffer(0) for b in data["buildings"] if b.get("art") != "dach"])
    ort = haus.buffer(18, quad_segs=2)
    bach_mitte = unary_union([LineString(w["points"]) for w in data["water"]])
    ufer_breit = bach_mitte.buffer(BACH + 0.6, quad_segs=3)
    # Einmündungen ausrunden: aufblasen und wieder schrumpfen füllt die spitzen Winkel
    fahr = unary_union([puffer(r) for r in strassen])
    fahr = fahr.union(fahr.buffer(3.5, quad_segs=4).buffer(-3.5, quad_segs=4).difference(haus.buffer(0.6)).difference(ufer_breit)).simplify(0.04).intersection(welt)
    feld = unary_union([puffer(r) for r in data["roads"] if r.get("feldweg")]).simplify(0.05).difference(fahr).intersection(welt)
    geh = unary_union([puffer(r, GEHWEG if r["width"] >= 5 else SCHMAL) for r in strassen if r["width"] >= 4 and r["name"] and not r.get("aussen")])
    platz = unary_union([Polygon(p["points"]).buffer(-1).buffer(1) for p in data["plaetze"]]).difference(unary_union([fahr, haus, ufer_breit]))
    geh = _sauber(geh.simplify(0.04).intersection(ort).difference(unary_union([fahr, haus.buffer(0.05), ufer_breit, feld, platz])).intersection(welt), 0.3, 6.0)
    # Bordstein, Rinne und Erdsaum nur im Ortskern, weiter draußen sieht man sie kaum und Handys sparen sie
    kern = box(*netz.k0, *netz.k1)
    bord = geh.intersection(kern).intersection(fahr.buffer(BORD, quad_segs=2))
    rinne = _sauber(fahr.buffer(RINNE, quad_segs=2).difference(unary_union([fahr, geh, haus, platz])).intersection(kern), 0.1, 0.3)
    hof = _sauber(hoefe.difference(unary_union([fahr, geh, platz, rinne, haus, ufer_breit, feld])).intersection(welt), 0.35, 12.0)
    # Erdsaum mit unruhiger Kante zwischen Randstein und Wiese
    fest = unary_union([fahr, geh, rinne, platz, hof])
    zufall = np.random.default_rng(1120)
    unruhig = lambda ring: Polygon(shapely.get_coordinates(ring)[:-1] + zufall.uniform(-0.42, 0.42, (len(ring.coords) - 1, 2))).buffer(0)
    aussen = [unruhig(p.exterior).difference(unary_union([unruhig(i) for i in p.interiors if len(i.coords) > 4]))
              for p in shapely.get_parts(fest.buffer(0.5, quad_segs=2).segmentize(1.5))]
    saum = _sauber(fest.buffer(1.2).intersection(unary_union(aussen)).difference(unary_union([fest, haus, feld, ufer_breit])), 0.06, 0.4).intersection(kern)
    trocken = unary_union([fest, feld])
    bach = {"ufer": bach_mitte.buffer(BACH + 0.6, quad_segs=3).difference(bach_mitte.buffer(BACH, quad_segs=3)), "wasser": bach_mitte.buffer(BACH, quad_segs=3)}
    lagen = {"fahrbahn": fahr, "gehweg": geh.difference(bord), "bord": bord, "rinne": rinne, "saum": saum, "feldweg": feld, "platz": platz, "hof": hof,
             **{k: g.difference(trocken).intersection(welt) for k, g in bach.items()}}
    out = {k: _dreiecke(g, netz) for k, g in lagen.items() if not g.is_empty}
    for k, v in out.items():
        if k not in ("fahrbahn", "gehweg", "bord", "rinne", "platz", "hof", "wasser"):
            v.pop("k")
    print("Belag, Dreiecke:", {k: len(v["i"]) for k, v in out.items()})
    return _viertel(out)
