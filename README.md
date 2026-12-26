# Scribbler1120 – Adorf entdecken (Godot)

Jump & Run mit dem Schreiberling durch das heutige Adorf, gezeichnet im Scribbler1120-Stil.
Die Welt wird Ortsteil für Ortsteil aus Kartendaten aufgebaut.

## Spielen
Neueste Version im Browser (auch am Handy): https://jcmeier86-droid.github.io/scribbler1120-spiel/

Windows-Version zum Herunterladen: unter „Actions“ den neuesten Lauf öffnen → „Scribbler1120-Windows“.

## Lokal starten
1. Godot 4.7.2 (Standardversion ohne .NET) von godotengine.org laden.
2. Godot öffnen → „Importieren“ → diesen Ordner wählen → Abspielen (F5).

Steuerung: WASD/Pfeile laufen · Leertaste springen · Enter/F Geschichte lesen · Q/E oder rechte Maustaste Kamera drehen · Gamepad geht auch.

## Stand (Meilenstein 2 – Spielwelt und Geschichten)
- Start auf der Hauptstraße mit Blick auf die Kirche (Zielbild), Kamera hinter dem Schreiberling, der als gezeichnete Figur geht
- Häuser aus selbst gezeichneten Kacheln (Fachwerk, Putz, Ziegel, Schiefer), Kirche und Wehrkirchhof nach der Ortschronik (S. 70, 169–172)
- 13 Geschichten mit Quellenangabe und Quizfrage, Wegweiser, Notizbuch, Klänge, Spielstand, Schluss mit der Kehrwiederglocke
- Hoch- und Querformat am Handy
- Aussehen nach Fotos der Ortschronik (nur als Vorlage, keine Fotos im Repo): Farben und Giebel der Häuser, Kirche (S. 179), Burggut (S. 385), Postamt (S. 370), Dorfplatz (S. 419), Geländer an der Wirme (S. 424). Bauteile in `wahrzeichen.gd`; je Haus in der Ortsteil-Datei `wand`, `giebel`, `tuer`, `extra`, `zur`
- Offen: Vorder- und Seitenansicht des Schreiberlings, gezeichnete Fassaden einzelner Häuser

Testen: `godot --headless --path . -- --probelauf` spielt alle Geschichten durch;
`godot --path . -- "--shots=/tmp:a,-41.5,-63,160"` macht Bilder (Name, x, z, Drehung).
Kacheln, Figur und Klänge entstehen aus den Skripten in `03_World/tools`.
Alle Hauskacheln liegen gemeinsam in `kacheln.png` (Reihenfolge wie `KACHELN` in `batch.gd`); nach Änderungen an einer Kachel `texturen_zeichnen.py` neu laufen lassen.
Handys starten in einer leichteren Stufe und schalten bei Ruckeln selbst weiter herunter (`leistung.gd`). Stufe zum Ansehen festlegen: `-- --handy --stufe=0` bis `3`.

## Ordner
00_Concept (Stil, Referenzen) · 01_Character (Schreiberling) · 02_Game (Szenen, Skripte, Shader) · 03_World (Kartendaten, Fassaden, Werkzeuge) · 04_Documentation

Kartendaten: Lage nach OpenStreetMap (© OpenStreetMap-Mitwirkende, ODbL).

## Laufquiz (Übung)
Vom Titelblatt aus: alle starten am selben Ort, laufen zum Ziel, bekommen Punkte nach Tempo (1–5) und beantworten dort
eine Frage (+2). Nach fünf Runden steht der König von Adorf fest. „Als Spielleiter zuschauen“ zeigt die Karte mit allen.
Die Mitspieler steuert bisher der Computer. Test im Zeitraffer: `godot --headless --path . -- --quiztest`
