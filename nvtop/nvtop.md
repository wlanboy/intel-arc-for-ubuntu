# nvtop – GPU-Monitoring für Intel Arc

`nvtop` ist ein interaktiver GPU-Monitor ähnlich `htop`, der Auslastung, Speicherbelegung,
Temperatur und laufende Prozesse der GPU in Echtzeit im Terminal anzeigt. Die B60 läuft mit dem
Kernel-Treiber `xe`, den `nvtop` erst ab Version 3.2.0 auslesen kann. Ubuntu 26.04 liefert 3.2.0
als Paket, Ubuntu 24.04 nur 3.0.2. Das Script [`nvtop.sh`](nvtop.sh) installiert deshalb auf 26.04
das Paket und baut auf 24.04 ein festes Release aus dem Quellcode.

## Voraussetzungen

- Intel GPU-Treiber installiert und funktionsfähig (siehe [`../drivers/`](../drivers/))
- Benutzer mit `sudo`-Rechten
- Internetverbindung (für Paketinstallation und `git clone`)

## Was das Script macht

Auf Ubuntu 26.04 installiert das Script das Paket `nvtop` und ist damit fertig.

Auf Ubuntu 24.04 (oder mit `NVTOP_FROM_SOURCE=1`) baut es aus dem Quellcode:

1. Installiert die Build-Abhängigkeiten (`git`, `cmake`, `libncurses5-dev`, `libncursesw5-dev`,
   `libdrm-dev`, `libsystemd-dev`, `pkg-config`)
2. Klont das Release-Tag aus `NVTOP_VERSION` (aktuell `3.4.0`) aus dem
   [nvtop-Repository](https://github.com/Syllo/nvtop) nach `nvtop-<Version>/`. Liegt das
   Verzeichnis schon vor, entfällt der Clone.
3. Konfiguriert den Build mit CMake, dabei `-DENABLE_INTEL=ON` und
   `-DENABLE_NVIDIA=OFF -DENABLE_AMDGPU=OFF` (kürzere Build-Zeit, wenn keine andere GPU verbaut ist)
4. Baut `nvtop` mit allen verfügbaren CPU-Kernen
5. Installiert die Binary nach `/usr/local/bin`

Das Script lässt sich mehrfach ausführen. Für eine neuere nvtop-Version `NVTOP_VERSION` oben im
Script anpassen.

## Installation

```bash
chmod +x nvtop.sh
./nvtop.sh

# Auf 26.04 trotzdem aus dem Quellcode bauen
NVTOP_FROM_SOURCE=1 ./nvtop.sh
```

## Nutzung

```bash
nvtop
```

Steuerung: Pfeiltasten zum Navigieren, `F10`/`q` zum Beenden. Über die Optionsleiste am
unteren Rand lassen sich Sortierung und Darstellung anpassen.

Alternative für eine schnelle Auslastungsanzeige ohne `nvtop`:

```bash
sudo intel_gpu_top
```

## Fehlerbehebung

| Problem | Lösung |
| --- | --- |
| CMake-Fehler `Intel backend requested but libdrm not found` | `libdrm-dev` fehlt – Build-Abhängigkeiten erneut installieren |
| Keine GPU-Auslastung sichtbar | Prüfen, ob der Benutzer in der Gruppe `render` ist (`groups`), ggf. neu anmelden |
| `nvtop: command not found` nach dem Build | Script erneut ausführen bzw. `/usr/local/bin` im `PATH` prüfen |
| GPU wird nicht angezeigt (Treiber `xe`) | `nvtop --version` prüfen, ab 3.2.0 wird `xe` unterstützt. Ein altes Paket mit `sudo apt remove nvtop` entfernen |
