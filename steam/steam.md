# Steam via Flatpak einrichten

Installiert Steam als Flatpak-Anwendung mit einem eigenen Spieleverzeichnis, das getrennt
vom Standard-Flatpak-Datenordner liegt (z.B. auf einer separaten SSD/HDD). Das Script
[`steam.sh`](steam.sh) automatisiert Verzeichnis, Installation und Berechtigungen.

## Voraussetzungen

- Intel GPU-Treiber installiert (siehe [`../drivers/`](../drivers/)) für Mesa/OpenGL-Beschleunigung
- Benutzer mit `sudo`-Rechten
- Internetverbindung

## Was das Script macht

1. Legt das Spieleverzeichnis `/data/steam` an und übergibt es dem aktuellen Benutzer
2. Installiert `flatpak` und `steam-devices` (udev-Regeln für Controller, VR-Headsets und andere
   Steam-Hardware)
3. Fügt das Flathub-Repository hinzu (`flatpak remote-add`)
4. Installiert Steam über Flathub (`com.valvesoftware.Steam`)
5. Gewährt der Steam-Flatpak-Sandbox Zugriff auf `/data/steam`
   (`flatpak override --filesystem=/data/steam`)

Das Script läuft ohne Rückfragen durch und lässt sich mehrfach ausführen.

> Der Pfad steht oben im Script in `STEAM_DIR`. Bei Bedarf vor der Ausführung anpassen.

## Installation

```bash
chmod +x steam.sh
./steam.sh
```

## Nach der Installation

In Steam unter **Einstellungen → Downloads → Steam-Bibliotheksordner** den Pfad
`/data/steam` als Bibliothek hinzufügen.

### Proton / Steam Play aktivieren

Unter **Einstellungen → Steam Play** die Option "Steam Play für alle anderen Titel
aktivieren" einschalten und Proton Experimental oder die neueste stabile Proton-Version
wählen.

Für optimale Leistung mit Intel Arc empfiehlt sich pro Spiel unter
**Eigenschaften → Startoptionen**:

```bash
PROTON_ENABLE_NVAPI=0 %command%
```

### Zugriff auf das Spieleverzeichnis wieder entziehen

```bash
sudo flatpak override com.valvesoftware.Steam --nofilesystem=/data/steam
```

## Fehlerbehebung

| Problem | Lösung |
| --- | --- |
| Steam startet nicht | Im Terminal `flatpak run com.valvesoftware.Steam` ausführen und Fehlerausgabe prüfen |
| Spiele werden nicht in `/data/steam` installiert | Bibliotheksordner in den Steam-Einstellungen prüfen/hinzufügen |
| Controller wird nicht erkannt | Prüfen, ob `steam-devices` installiert ist und System neu gestartet wurde |
| Niedrige Gaming-Performance | Mesa-Version prüfen (`glxinfo \| grep version`); ggf. neuere Mesa-PPA einbinden |
