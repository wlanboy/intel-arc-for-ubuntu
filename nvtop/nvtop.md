# nvtop – GPU-Monitoring für Intel Arc

`nvtop` ist ein interaktiver GPU-Monitor ähnlich `htop`, der Auslastung, Speicherbelegung,
Temperatur und laufende Prozesse der GPU in Echtzeit im Terminal anzeigt. Da die vorgebaute
Paketversion oft ohne Intel-Unterstützung kompiliert ist, baut das Script
[`nvtop.sh`](nvtop.sh) `nvtop` aus dem Quellcode mit aktivierter Intel-GPU-Unterstützung.

## Voraussetzungen

- Intel GPU-Treiber installiert und funktionsfähig (siehe [`../drivers/`](../drivers/))
- Benutzer mit `sudo`-Rechten
- Internetverbindung (für `git clone` und Paketinstallation)

## Was das Script macht

1. Installiert die Build-Abhängigkeiten (`cmake`, `libncurses5-dev`, `libncursesw5-dev`,
   `libdrm-dev`, `libsystemd-dev`, `pkg-config`)
2. Klont das [nvtop-Repository](https://github.com/Syllo/nvtop) von GitHub
3. Konfiguriert den Build mit CMake, dabei `-DENABLE_INTEL=ON` und
   `-DENABLE_NVIDIA=OFF -DENABLE_AMDGPU=OFF` (reduziert Build-Zeit, da keine andere GPU verbaut ist)
4. Baut `nvtop` mit allen verfügbaren CPU-Kernen (`make -j$(nproc)`)
5. Installiert die gebaute Binary systemweit (`sudo make install`)

## Installation

```bash
chmod +x nvtop.sh
./nvtop.sh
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
| `nvtop: command not found` nach dem Build | `sudo make install` erneut ausführen bzw. `/usr/local/bin` im `PATH` prüfen |
