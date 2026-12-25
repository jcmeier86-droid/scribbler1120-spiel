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

## Ganzes Dorf und echte Höhen
`python3 dorf_und_hoehen.py <ordner> ../Geographic_Data/dorfmitte.json`, immer nach `lageplan_to_json.py`. Quellen im Ordner:
- `building`, `segment`, `water`, `land`, `land_use` als `.geojson`: Overture Maps, Ausschnitt 8.785,51.352,8.82,51.376 (Parquet unter `s3://overturemaps-us-west-2/release/<stand>/`, Stand 2026-12-16.0)
- `cop.tif`: `https://copernicus-dem-30m.s3.amazonaws.com/Copernicus_DSM_COG_10_N51_00_E008_00_DEM/Copernicus_DSM_COG_10_N51_00_E008_00_DEM.tif`
- `N51E008.hgt`: `https://s3.amazonaws.com/elevation-tiles-prod/skadi/N51/N51E008.hgt.gz` (entpacken)

Das Werkzeug richtet die Karte an den Häusern des Lageplans aus, schreibt Straßen, Bäche, Häuser und Wald in die Ortsteil-Datei und das Gelände nach `hoehen.json` (1,92 × 1,92 km, Raster 12 m, Höhe 0 = 340 m ü. NHN). Die Höhenmodelle haben etwa 30 m Auflösung. Genauer wäre das Hessen-DGM1 (1 m).

Beim Neuaufbau gehen die Handeinträge `wand`, `giebel`, `tuer`, `extra`, `zur` einzelner Häuser sowie `dorfplatz`, `weiden` und `ortsschilder` verloren, sie danach wieder eintragen. Der Lageplan führt die Kirche auch als Scheune (`plan_4a`, `plan_4b`): diese beiden löschen.

Die Namensnennung der Karten und Höhendaten steht auf dem Titelblatt und muss dort bleiben.
