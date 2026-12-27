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

## Amtliche Geodaten (Stand der Spielwelt)

`python3 amtliche_daten.py <ordner> ../Geographic_Data/dorfmitte.json`, immer als letzter Schritt nach `dorf_und_hoehen.py`. Ersetzt Gelände, Häuser und Bäume durch die Daten der Hessischen Verwaltung für Bodenmanagement und Geoinformation (HVBG). Sie sind Open Data und frei nutzbar.

Im Ordner liegen vier Downloads aus dem Downloadcenter von gds.hessen.de für die Gemeinde Diemelsee, Kacheln rund um Adorf:
- `dgm.zip`: Digitales Geländemodell 1 m (DGM1)
- `dom.zip`: Digitales Oberflächenmodell 1 m (DOM1), daraus Bäume, Gauben und Schornsteine
- `lod2.zip`: 3D-Gebäudemodelle (LoD2), daraus Umriss, Traufe, First und Dachflächen
- `dop.zip`: Luftbilder 20 cm (DOP20), nur für die Dachfarbe, landen nicht im Repo

Braucht `numpy`, `pillow`, `rasterio` und `shapely`. Spiel-Koordinaten: x = Ost − 486470,15, z = 5689909,09 − Nord (UTM 32), Höhe 0 = 340 m über NHN.

Was von Hand kommt, steht in `dorfmitte.json` und bleibt bei jedem Lauf erhalten:
- `aussehen`: Aussehen einzelner Häuser, gefunden über `pos` im Umriss. Felder `style`, `art`, `wand`, `giebel`, `tuer` (Kachelnamen), `eg` (Ladenfront im Erdgeschoss zur Straße), `farbe` (Putzton), `geschosse`, `roof_color`
- `extra`, `zur` an einzelnen Häusern für die Wahrzeichen

Das Aussehen im Ortskern ist nach Ortsansicht notiert (unter anderem Mapillary, Fotos CC BY-SA 4.0). Fotos selbst liegen nicht im Repo.

### Bis zur Grube und fehlende Häuser (`bis_zur_grube.py`)

`python3 bis_zur_grube.py <ordner mit Overture-GeoJSON> <dorfmitte.json> <lod2.zip>`, vor `amtliche_daten.py`. Ergänzt Straßen, Bäche und Wald bis zur Grube Christiane (Welt: x −1080 bis 960, z −1680 bis 960) und schreibt unter `neubauten` Häuser, die im amtlichen LoD2 noch fehlen (Umrisse aus OpenStreetMap und Microsoft über Overture, Höhe und Dach angenommen). Ausnahmen und Handwerte stehen oben im Werkzeug (`KEIN_HAUS`, `HAND`).

### Schilder, Karte und Testmodus

`schilder` (Text am Standort) und `orte` (Beschriftung der Gesamtkarte) stehen in `dorfmitte.json`. Betriebe tragen bewusst neutrale Namen, echte Firmennamen erst nach Zustimmung. Der Testmodus (`-- --testmodus` oder `?testmodus` in der Adresse) erlaubt Antippen der Karte zum Hinspringen.

`kapelle` (Portalmitte `pos`, Richtung `raus`), `gasthaus` (`zaun`, `schild`, `schirme`) und `frei` (Stellen ohne Bäume) stehen ebenfalls von Hand in `dorfmitte.json`.

### Straßen (`strassen.py`)

Wird von `amtliche_daten.py` aufgerufen. Das Gelände wird quer zur Fahrbahn waagerecht gelegt und läuft daneben weich aus. Aus den Straßenlinien entstehen fertige Flächen unter `belag` (Fahrbahn mit runden Einmündungen, Gehweg, Bordstein, Rinne, Erdsaum, Feldweg, Bach). Sie sind an den Maschen des Geländes zerschnitten und liegen deshalb überall auf dem Boden auf. Wer Straßen oder Höhen ändert, muss das Werkzeug neu laufen lassen. Lage und Breite der Gehwege sind Gestaltung, nicht vermessen. Gepflasterte Höfe werden aus dem Luftbild DOP20 abgelesen (graue, ebene Flächen an Häusern), Plätze stehen von Hand in `plaetze`. Bäche rücken auf die tiefste Linie im DGM1. Die Kirchhofmauer (`mauer` beim Gebäude `kirche`) folgt den Kanten im DGM1/DOM1.

Vorlage für das Aussehen einzelner Gebäude (Mühle, Kirche, Markt) waren freie Fotos aus der Kategorie „Adorf (Diemelsee)“ auf Wikimedia Commons, nur zum Ansehen, keine Bilder im Repo.
