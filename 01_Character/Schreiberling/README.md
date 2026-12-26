# Spielfigur: der Schreiberling

- `Reference/charakterbogen.png` – verbindliche Vorlage (Scribbler1120)
- `Reference/rueckansicht_freigestellt.png` – die Rückansicht, so läuft er im Spiel
- `tools/teile.py` – schneidet die Rückansicht in bewegliche Teile (Kopf, Rock, Arme, Beine) → `02_Game/UI/bilder/schreiberling_teile.png`
- `Reference/sitzend_vorn.png`, `Reference/sitzend_seite.png` – die sitzenden Zeichnungen aus dem Charakterbogen (freigestellt)
- `tools/ansichten.py` – setzt daraus die stehende Vorder- und Seitenansicht zusammen → `schreiberling_vorn.png`, `schreiberling_seite.png`

**Entscheidung Jan (26.12.2026):** Der Schreiberling muss aussehen wie im Charakterbogen. Keine aus Formen gebaute 3D-Figur.

## Weg zum 3D-Modell (Meilenstein 2)
1. Aus dem Charakterbogen per KI ein erstes Modell erzeugen (z. B. Meshy oder Tripo, Eingabe: Vorder-, Seiten- und Rückansicht).
2. In Mixamo hochladen, automatisch riggen, Animationen „Idle“, „Walk“, „Jump“ hinzufügen.
3. In Blender nacharbeiten (Proportionen, Farben Trachtblau #1A2E61, Türrot #7A2B30), als GLB exportieren:
   `Export/schreiberling.glb` – Animationen genau „Idle“, „Walk“, „Jump“ benennen.
4. Das Spiel erkennt die Datei automatisch und ersetzt den Platzhalter. Der Tusche-Shader sorgt für Konturen.
