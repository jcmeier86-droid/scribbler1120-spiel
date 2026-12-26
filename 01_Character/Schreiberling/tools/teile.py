"""Zerlegt die Rückansicht aus dem Charakterbogen in bewegliche Teile (Legetrick).
Es wird nichts dazugezeichnet: Alle Teile sind Ausschnitte der Originalzeichnung.
Aufruf im Projektordner: python3 01_Character/Schreiberling/tools/teile.py   (braucht Pillow und numpy)
Maße der Teile (Ort im Bild, Ort im Bogen) stehen in schreiberling_figur.gd und werden hier ausgegeben."""
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

BILDER = "02_Game/UI/bilder/"
bild = Image.open(BILDER + "schreiberling_rueck.png").convert("RGBA")
B, H = bild.size
rgb = np.array(bild)[..., :3]
alpha = np.array(bild)[..., 3]

# weiße Freistell-Reste am Rand entfernen (Kragen, Brille und Strümpfe bleiben)
hell = rgb.min(axis=2) > 95
bunt = rgb.max(axis=2).astype(int) - rgb.min(axis=2) > 70
for x0, y0, x1, y1 in [(112, 575, 150, 620), (490, 700, 562, 880), (300, 0, 352, 8), (212, 140, 242, 200), (0, 600, 8, 626)]:
    f = np.zeros_like(hell)
    f[y0:y1, x0:x1] = True
    weg = Image.fromarray(((hell & ~bunt & f) * 255).astype("uint8")).filter(ImageFilter.MaxFilter(5))
    alpha = np.where((np.array(weg) > 0) & f, 0, alpha)
# ausgefranste Kante glätten
weich = np.array(Image.fromarray(alpha.astype("uint8")).filter(ImageFilter.GaussianBlur(2.5))).astype(float)
alpha = np.clip((weich - 128) * 4 + 128, 0, 255)


def flaeche(punkte):
    m = Image.new("L", (B, H), 0)
    ImageDraw.Draw(m).polygon(punkte, fill=255)
    return np.array(m) > 0


SAUM = [(0, 1180), (11, 1180), (64, 1205), (181, 1232), (286, 1232), (484, 1230), (487, 1212), (574, 1190), (B, 1190)]
KRAGEN = [(150, 262), (205, 250), (232, 214), (250, 198), (300, 191), (345, 201), (375, 219), (399, 247), (440, 262)]
rechts = flaeche([(512, 298), (490, 335), (470, 385), (458, 450), (462, 500), (468, 560), (480, 640), (500, 700), (514, 735),
                  (508, 790), (532, 870), (546, 890), (554, 915), (554, 990), (B, 990), (B, 298)])
links = flaeche([(104, 298), (112, 340), (108, 400), (118, 500), (133, 590), (130, 660), (118, 720), (104, 762), (0, 762), (0, 298)])
kopf = flaeche([(150, 0), *KRAGEN, (500, 262), (500, 0)])
unten = flaeche([*SAUM, (B, H), (0, H)])
# Rockzipfel neben den Beinen gehören zum Rock
unten[:1260, :108] = False
unten[:1228, 470:] = False
rumpf = ~(rechts | links | kopf | unten)


def breiter(maske, n):
    return np.array(Image.fromarray((maske * 255).astype("uint8")).filter(ImageFilter.MaxFilter(2 * n + 1))) > 0


# unter den Ärmeln läuft der Rock ein Stück weiter, damit beim Schwingen keine Lücke entsteht
unter = np.zeros_like(rumpf)
unter[330:690] = (breiter(rumpf, 26) & (rechts | links))[330:690]
teile = {
    "bein_hinten": unten & (np.arange(B)[None, :] < 304),
    "bein_vorn": unten & (np.arange(B)[None, :] >= 304),
    "kopf": kopf | (breiter(kopf, 7) & rumpf),
    "rumpf": rumpf | unter,
    "arm_links": links,
    "arm_rechts": rechts,
}
PLATZ = {"rumpf": (0, 0), "arm_rechts": (620, 0), "arm_links": (850, 0), "kopf": (620, 740), "bein_hinten": (620, 1015), "bein_vorn": (830, 1015)}
bogen = Image.new("RGBA", (1024, 1536), (30, 30, 28, 0))
for name, maske in teile.items():
    a = np.where(maske, alpha, 0)
    ys, xs = np.where(a > 8)
    x0, y0, x1, y1 = xs.min(), ys.min(), xs.max() + 1, ys.max() + 1
    farbe = np.where((a > 0)[..., None], rgb, np.array([30, 30, 28], "uint8"))
    stueck = np.dstack([farbe, a]).astype("uint8")[y0:y1, x0:x1]
    px, py = PLATZ[name]
    assert px + x1 - x0 <= 1024 and py + y1 - y0 <= 1536, name
    bogen.paste(Image.fromarray(stueck), (px, py))
    print(f'"{name}": Rect2({x0}, {y0}, {x1 - x0}, {y1 - y0}) bei ({px}, {py})')
bogen.save(BILDER + "schreiberling_teile.png")
