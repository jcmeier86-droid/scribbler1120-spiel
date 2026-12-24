# Werkzeuge für die Spielwelt

## OpenStreetMap -> Ortsteil
1. Auf openstreetmap.org den Ortsteil heranzoomen, „Exportieren“ → Datei `map.osm`.
2. `python3 osm_to_json.py map.osm dorfmitte "Dorfmitte" --merge ../Geographic_Data/dorfmitte.json`
3. Spiel starten – Gebäude, Straßen und Bäche stehen an ihrer echten Stelle. Stationen und Startpunkt werden aus der alten Datei übernommen (Koordinaten ggf. nachziehen).

## Lageplan 1:500 -> echte Häuser im Ortskern
`python3 lageplan_to_json.py grundkarte.pdf luftbild.png ../Geographic_Data/dorfmitte.json` liest die Gebäudeflächen aus dem Vektor-PDF (Vereins-Drive, „Adorf Ortskern Grundkarte A1 M500“) und teilt sie in rechteckige Baukörper. Bauart: `wohnhaus`, `scheune`, `anbau`. Straßen und Wirme sind von Hand nach demselben Plan gesetzt. Das Rechteck `plan` in der Ortsteil-Datei markiert den Bereich mit echten Häusern; nur außerhalb davon füllt das Spiel die Straßenränder mit geschätzten Häusern. Nach einem neuen Lauf müssen `herrenhaus` und `gemeindeamt` wieder benannt werden. Die Pläne selbst nicht ins Repo legen.

## Gezeichnete Fassaden
Bild aus der Bildwerkstatt (Masterprompt, gerade Fassadenansicht) als `03_World/Buildings/<gebaeude-id>/fassade.png` ablegen.
Das Spiel legt es automatisch auf die Wände dieses Gebäudes. Die Gebäude-IDs stehen in der Ortsteil-Datei.

## Höhen
Das Gelände wird derzeit aus den Tallinien (Rhene, Wirme) geschätzt. Nächster Schritt: echtes Höhenraster (z. B. Hessen DGM1 oder SRTM) einlesen.
