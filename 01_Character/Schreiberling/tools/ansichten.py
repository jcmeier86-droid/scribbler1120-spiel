"""Setzt aus den sitzenden Zeichnungen des Charakterbogens stehende Ansichten von vorn und von der Seite zusammen.
Alle Flächen stammen aus den Originalzeichnungen (Reference/sitzend_vorn.png, sitzend_seite.png); Rockschöße und
Hosenbeine sind in die Länge gezogen, die Beine gerade gestellt. Ergebnis: je ein Bogen mit den beweglichen Teilen.
Aufruf im Projektordner: python3 01_Character/Schreiberling/tools/ansichten.py   (braucht Pillow und numpy)
Die ausgegebenen Maße stehen in schreiberling_figur.gd."""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

REF = "01_Character/Schreiberling/Reference/"
ZIEL = "02_Game/UI/bilder/"
HOCH, BREIT, MITTE = 1688, 1000, 500      # Zeichenfläche, Mitte zwischen den Füßen
vorn = Image.open(REF + "sitzend_vorn.png").convert("RGBA")
seite = Image.open(REF + "sitzend_seite.png").convert("RGBA")


def schnitt(bild, punkte):
    """Vieleck ausschneiden (4-fach geglättet)"""
    m = Image.new("L", (bild.width * 4, bild.height * 4), 0)
    ImageDraw.Draw(m).polygon([(x * 4, y * 4) for x, y in punkte], fill=255)
    m = m.resize(bild.size, Image.BOX)
    aus = bild.copy()
    a = np.minimum(np.array(bild)[..., 3], np.array(m))
    # halb durchsichtige Freistellränder hart machen
    aus.putalpha(Image.fromarray(np.where(a > 150, 255, np.where(a < 90, 0, (a.astype(int) - 90) * 4)).clip(0, 255).astype("uint8")))
    return aus


def flaeche():
    return Image.new("RGBA", (BREIT, HOCH), (30, 30, 28, 0))


def lege(ziel, bild, abbildung):
    """abbildung: 2x3-Matrix Zeichnung -> Zeichenfläche"""
    a = np.vstack([np.array(abbildung, float), [0, 0, 1]])
    inv = np.linalg.inv(a)[:2].ravel()
    # vormultipliziert abtasten, sonst entstehen helle Säume
    v = np.array(bild).astype(float)
    v[..., :3] *= v[..., 3:] / 255
    t = np.array(Image.fromarray(v.round().astype("uint8")).transform(ziel.size, Image.AFFINE, inv, Image.BICUBIC)).astype(float)
    t[..., :3] = np.where(t[..., 3:] > 0, t[..., :3] * 255 / np.maximum(t[..., 3:], 1), 30).clip(0, 255)
    ziel.alpha_composite(Image.fromarray(t.astype("uint8")))


def lage(sx, sy, von, nach, grad=0.0):
    """strecken um sx/sy, drehen (Uhrzeigersinn), Punkt von -> nach"""
    w = np.radians(grad)
    m = np.array([[np.cos(w), -np.sin(w)], [np.sin(w), np.cos(w)]]) @ np.diag([sx, sy])
    o = np.array(nach) - m @ np.array(von)
    return [[*m[0], o[0]], [*m[1], o[1]]]


def ziehe(ziel, bild, von, nach, normal=0.0, tempo=1.0):
    """Stoffbahn aus dem Viereck von (oben links, oben rechts, unten rechts, unten links) in das Viereck nach ziehen.
    Die ersten `normal` (Anteil der Zielhöhe) laufen mit `tempo` durch die Vorlage: dort bleiben Knöpfe rund."""
    n = np.array(nach, float)
    x0, x1 = int(n[:, 0].min()) - 2, int(n[:, 0].max()) + 3
    y0, y1 = int(n[:, 1].min()), int(n[:, 1].max()) + 1
    X, Y = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1))
    u, v = np.full(X.shape, 0.5), np.full(X.shape, 0.5)
    for _ in range(12):                   # Umkehrung der Viereck-Abbildung
        oben_x, oben_y = n[0, 0] + (n[1, 0] - n[0, 0]) * u, n[0, 1] + (n[1, 1] - n[0, 1]) * u
        unten_x, unten_y = n[3, 0] + (n[2, 0] - n[3, 0]) * u, n[3, 1] + (n[2, 1] - n[3, 1]) * u
        v = (Y - oben_y) / (unten_y - oben_y)
        li, re = n[0, 0] + (n[3, 0] - n[0, 0]) * v, n[1, 0] + (n[2, 0] - n[1, 0]) * v
        u = (X - li) / (re - li)
    w = np.where(v < normal, v * tempo, normal * tempo + (v - normal) * (1 - normal * tempo) / (1 - normal)) if normal else v
    q = np.array(von, float)
    ox, oy = q[0, 0] + (q[1, 0] - q[0, 0]) * u, q[0, 1] + (q[1, 1] - q[0, 1]) * u
    ux, uy = q[3, 0] + (q[2, 0] - q[3, 0]) * u, q[3, 1] + (q[2, 1] - q[3, 1]) * u
    sx, sy = ox + (ux - ox) * w, oy + (uy - oy) * w
    a = np.array(bild).astype(float)
    a[..., :3] *= a[..., 3:] / 255
    h, b = a.shape[:2]
    gut = (sx >= 0) & (sy >= 0) & (sx < b - 1) & (sy < h - 1) & (v >= 0) & (v <= 1)
    sx, sy = np.where(gut, sx, 0), np.where(gut, sy, 0)
    ix, iy = sx.astype(int), sy.astype(int)
    fx, fy = (sx - ix)[..., None], (sy - iy)[..., None]
    t = (a[iy, ix] * (1 - fx) + a[iy, ix + 1] * fx) * (1 - fy) + (a[iy + 1, ix] * (1 - fx) + a[iy + 1, ix + 1] * fx) * fy
    t[~gut] = 0
    t[..., :3] = np.where(t[..., 3:] > 0, t[..., :3] * 255 / np.maximum(t[..., 3:], 1), 30).clip(0, 255)
    stueck = Image.fromarray(t.astype("uint8"))
    ziel.alpha_composite(stueck, (x0, y0))


def weich(w, a, b):
    t = np.clip((w - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def biege(bild, feld):
    """Bild weich verziehen: feld(X, Y) liefert die Verschiebung (rechts, runter) in Bildpunkten"""
    a = np.array(bild).astype(float)
    a[..., :3] *= a[..., 3:] / 255
    Y, X = np.mgrid[0:a.shape[0], 0:a.shape[1]].astype(float)
    dx, dy = feld(X, Y)
    sx, sy = np.clip(X - dx, 0, a.shape[1] - 2), np.clip(Y - dy, 0, a.shape[0] - 2)
    ix, iy = sx.astype(int), sy.astype(int)
    fx, fy = (sx - ix)[..., None], (sy - iy)[..., None]
    t = (a[iy, ix] * (1 - fx) + a[iy, ix + 1] * fx) * (1 - fy) + (a[iy + 1, ix] * (1 - fx) + a[iy + 1, ix + 1] * fx) * fy
    t[..., :3] = np.where(t[..., 3:] > 0, t[..., :3] * 255 / np.maximum(t[..., 3:], 1), 30).clip(0, 255)
    return Image.fromarray(t.astype("uint8"))


def tusche(bild, breite=7):
    """dunkle Kontur um Schnittkanten, wie sie die Zeichnung überall hat"""
    a = np.array(bild)
    innen = np.array(Image.fromarray(a[..., 3]).filter(ImageFilter.MinFilter(breite))) / 255.0
    innen = np.array(Image.fromarray((innen * 255).astype("uint8")).filter(ImageFilter.GaussianBlur(1.2))) / 255.0
    rgb = a[..., :3] * innen[..., None] + np.array([22, 22, 24]) * (1 - innen[..., None])
    return Image.fromarray(np.dstack([rgb, a[..., 3]]).astype("uint8"))


# ------------------------------------------------------------------ von vorn
S = 1.54
MX = 218                                  # Körpermitte in der Zeichnung
def fv(x, y):
    return (MITTE + (x - MX) * S, y * S)

oben = schnitt(vorn, [(0, 0), (483, 0), (483, 330), (374, 335), (376, 366), (345, 400), (318, 419), (262, 422), (262, 440),
                      (170, 440), (168, 480), (0, 480)])
schoss = schnitt(vorn, [(0, 392), (180, 392), (176, 430), (168, 460), (157, 480), (150, 510), (146, 560), (143, 600), (139, 640), (136, 684), (0, 690)])
rumpf = flaeche()
# Hose zwischen den Schößen: der stehende Oberschenkel, daneben gespiegelt
stoff = schnitt(vorn, [(150, 470), (258, 470), (290, 560), (300, 640), (150, 640)])
for sp in (-1, 1):
    lege(rumpf, stoff, lage(sp * S * 0.95, 3.45, (225, 470), (MITTE + 40 * -sp, 655)))
halb = np.array(rumpf); halb[1234:, :, 3] = 0; rumpf = Image.fromarray(halb)
BAHN = [(22, 462), (163, 462), (137, 686), (-2, 583)]
# rechter Schoß: der linke gespiegelt
ziehe(rumpf, schoss, BAHN, [(714, 590), (566, 612), (612, 1234), (752, 1196)])
ziehe(rumpf, schoss, BAHN, [fv(22, 462), fv(163, 462), (fv(137, 0)[0], 1238), (fv(-2, 0)[0] - 4, 1198)])
lege(rumpf, oben, lage(S, S, (0, 0), fv(0, 0)))
bein = schnitt(vorn, [(176, 600), (306, 600), (315, 668), (296, 684), (300, 780), (312, 820), (380, 900), (380, 940), (290, 945), (262, 912), (243, 897), (240, 845),
                      (246, 820), (230, 770), (205, 706), (176, 706)])
teile_v = {}
for name, sp in (("bein_l", -1), ("bein_r", 1)):
    f = flaeche()
    lege(f, bein, lage(sp * S, S * 0.965, (246, 684), (MITTE + sp * 82, 1278), sp * 9))
    teile_v[name] = f


def aufrecht_vorn(X, Y):
    """Im Sitzen steckt der Kopf zwischen den Schultern: Kopf hoch, Schultern runter"""
    ab = np.abs(X - 505)
    kopf = np.maximum(1 - weich(ab, 105, 190), 1 - weich(Y, 138, 178))
    hoch = -34 * kopf * (1 - weich(Y, 300, 640))
    schulter = np.where(X < 505, 66, 44) * weich(ab, 95, 215) * (1 - weich(Y, 300, 720)) * weich(Y, 138, 178)
    # die hochgezogene Schulter steht auch zu weit außen
    ein = np.where(X < 505, 34, -14) * weich(ab, 120, 300) * (1 - weich(Y, 380, 760)) * weich(Y, 138, 178)
    return ein, hoch + schulter


# oben Platz schaffen: der Kopf rückt über den Bildrand hinaus, deshalb erst nach dem Verziehen einpassen
hoeher = Image.new("RGBA", (BREIT, HOCH + 60), (30, 30, 28, 0))
hoeher.paste(rumpf, (0, 60))
rumpf = biege(hoeher, lambda X, Y: aufrecht_vorn(X, Y - 60))
teile_v["rumpf"] = tusche(rumpf, 7)

# ------------------------------------------------------------------ von der Seite (blickt nach rechts)
K = 1.8
rumpf_s = flaeche()
WX, WY = 72, 322                          # Taille in der Zeichnung
TX, TY = 478, 640                         # und auf der Zeichenfläche
ziehe(rumpf_s, schoss, [(34, 392), (184, 392), (139, 690), (-6, 580)], [(362, 604), (616, 604), (634, 1238), (322, 1232)], 0.24, 0.72)
# Papierrest zwischen Feder und Rock ausstanzen
loch = np.array(schnitt(seite, [(174, 219), (186, 226), (200, 243), (181, 254), (175, 241)]))[..., 3]
ohne = np.array(seite); ohne[..., 3] = np.where(loch > 0, 0, ohne[..., 3]); seite = Image.fromarray(ohne)
koerper = schnitt(seite, [(0, 0), (279, 0), (279, 262), (262, 288), (250, 298), (240, 299), (143, 325), (134, 322), (118, 334), (60, 338), (22, 330), (5, 318)])
lege(rumpf_s, koerper, lage(K, K, (WX, WY), (TX, TY), -9))
stiefel = [(338, 640), (330, 692), (375, 700), (408, 714), (440, 719), (481, 712), (483, 690), (440, 650), (408, 620), (402, 600), (432, 500), (437, 478)]
unter = schnitt(vorn, [(350, 498), (352, 560), (347, 610), *stiefel])
knie = schnitt(vorn, [(340, 400), (400, 385), (440, 392), (461, 455), (450, 500), (438, 503), (432, 478), (405, 492), (356, 507), (342, 500)])
f = flaeche()
lege(f, unter, lage(S, S, (394, 490), (MITTE, 1290)))
teile_s = {"unten": f}
f = flaeche()
schenkel = schnitt(vorn, [(160, 470), (256, 470), (290, 560), (290, 640), (160, 640)])
lege(f, schenkel, lage(1.25, 2.4, (225, 640), (MITTE - 2, 1235)))
lege(f, knie, lage(S, S, (394, 490), (MITTE, 1290)))
teile_s["oben"] = tusche(f, 5)


def aufrecht_seite(X, Y):
    """Runder Schreibrücken wird gerade: Kopf zurück und hoch, Blick etwas heben, Rücken einziehen"""
    kopf = 1 - weich(Y, 170, 330)
    w = np.radians(-7)
    rx, ry = X - 470, Y - 230
    dx = -66 * (1 - weich(Y, 230, 560)) + kopf * (rx * np.cos(w) - ry * np.sin(w) - rx)
    dy = -30 * (1 - weich(Y, 200, 440)) + kopf * (rx * np.sin(w) + ry * np.cos(w) - ry)
    dx += 46 * np.exp(-((Y - 390) / 135) ** 2) * (1 - weich(X, 320, 450))
    return dx, dy


hoeher = Image.new("RGBA", (BREIT, HOCH + 60), (30, 30, 28, 0))
hoeher.paste(rumpf_s, (0, 60))
teile_s["rumpf"] = tusche(biege(hoeher, lambda X, Y: aufrecht_seite(X, Y - 60)), 7)


RAND = 60                                 # die Rümpfe sind oben um so viel höher als die Zeichenfläche


def bogen(datei, teile, breite):
    x = y = zeile = 0
    platz = []
    for name, t in teile.items():
        a = np.array(t)
        ys, xs = np.where(a[..., 3] > 8)
        x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
        if x + x1 - x0 > breite:
            x, y, zeile = 0, y + zeile + 12, 0
        platz.append((name, t.crop((x0, y0, x1, y1)), x, y))
        print(f'{datei} {name}: Rect2({x0}, {y0 - (RAND if name == "rumpf" else 0)}, {x1 - x0}, {y1 - y0}) bei ({x}, {y})')
        x += x1 - x0 + 12
        zeile = max(zeile, y1 - y0)
    b = Image.new("RGBA", (breite, (y + zeile + 3) // 4 * 4), (30, 30, 28, 0))
    for _, t, px, py in platz:
        b.paste(t, (px, py))
    b.save(ZIEL + datei)


bogen("schreiberling_vorn.png", {k: teile_v[k] for k in ("rumpf", "bein_l", "bein_r")}, 1024)
bogen("schreiberling_seite.png", {k: teile_s[k] for k in ("rumpf", "oben", "unten")}, 1024)
if len(sys.argv) > 1:                     # Vorschau
    g = Image.new("RGBA", (1700, HOCH + 80), (221, 224, 214, 255))
    for i, folge in enumerate([[teile_v["bein_l"], teile_v["bein_r"], teile_v["rumpf"]], [teile_s["oben"], teile_s["unten"], teile_s["rumpf"]]]):
        for t in folge:
            r = t.height - HOCH
            g.alpha_composite(t.crop((100, 0, 900, t.height)), (i * 800 + 20, 70 - r))
    g.save(sys.argv[1])
