# NEO – Intel Compute-Runtime manuell installieren

Die Intel Compute-Runtime (NEO) stellt OpenCL- und Level-Zero-Unterstützung für Intel GPUs
bereit. Bei neuen GPU-Generationen wie Battlemage (Arc Pro B60) dauert es oft, bis aktuelle
Treiberversionen in den Ubuntu-Repositories ankommen. Das Script [`neo.sh`](neo.sh)
installiert Compute-Runtime und Graphics Compiler direkt von den offiziellen GitHub-Releases,
statt über `apt`.

## Voraussetzungen

- Intel GPU-Repository/Basistreiber bereits eingerichtet (siehe [`../drivers/`](../drivers/))
- Benutzer mit `sudo`-Rechten
- Internetverbindung (für `wget`-Downloads von GitHub)

## Was das Script macht

1. Legt ein Arbeitsverzeichnis `neo/` an
2. Lädt die aktuellen `.deb`-Pakete herunter:
   - **Intel Graphics Compiler (IGC)**: `intel-igc-core`, `intel-igc-opencl`
   - **Intel Compute-Runtime**: `intel-ocloc`, `intel-opencl-icd`, `libigdgmm12`, `libze-intel-gpu1`
     (jeweils inkl. `-dbgsym`-Debug-Paketen)
3. Installiert `ocl-icd-libopencl1` als OpenCL-Loader-Abhängigkeit
4. Entfernt konfliktbehaftete, aus dem Repository installierte Pakete
   (`intel-opencl-icd`, `intel-level-zero-gpu`, `level-zero`, `intel-igc-core`,
   `intel-igc-opencl`, `libigdgmm12`)
5. Installiert alle heruntergeladenen `.deb`-Pakete mit `dpkg -i *.deb`

> **Aktuelle Versionen prüfen:** Die im Script hinterlegten Versionsnummern veralten schnell.
> Vor der Ausführung auf den Release-Seiten nachsehen und die URLs bei Bedarf anpassen:
> [intel/compute-runtime](https://github.com/intel/compute-runtime/releases) |
> [intel/intel-graphics-compiler](https://github.com/intel/intel-graphics-compiler/releases)

## Installation

```bash
chmod +x neo.sh
./neo.sh
```

Bei fehlenden Abhängigkeiten nach der `dpkg`-Installation:

```bash
sudo apt install -f
```

## Verifikation

```bash
clinfo -l
sycl-ls
```

Beide Befehle sollten die Intel Arc GPU als OpenCL- bzw. Level-Zero-Gerät auflisten.

## Fehlerbehebung

| Problem | Lösung |
| --- | --- |
| `dpkg: dependency problems` | `sudo apt install -f` ausführen, um fehlende Abhängigkeiten nachzuinstallieren |
| Download-Links liefern 404 | Versionsnummern im Script veraltet – aktuelle URLs von den GitHub-Release-Seiten übernehmen |
| Konflikt mit Repository-Paketen | Sicherstellen, dass Schritt 4 (Entfernen alter Pakete) ohne Fehler durchgelaufen ist |
