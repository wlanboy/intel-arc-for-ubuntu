# NEO – Intel Compute-Runtime manuell installieren

Die Intel Compute-Runtime (NEO) stellt OpenCL- und Level-Zero-Unterstützung für Intel GPUs
bereit. Bei neuen GPU-Generationen wie Battlemage (Arc Pro B60) dauert es oft, bis aktuelle
Treiberversionen in den Ubuntu-Repositories ankommen. Das Script [`neo.sh`](neo.sh)
installiert Compute-Runtime und Graphics Compiler direkt von den offiziellen GitHub-Releases,
statt über `apt`.

## Voraussetzungen

- Intel GPU-Repository/Basistreiber bereits eingerichtet (siehe [`../drivers/`](../drivers/))
- Benutzer mit `sudo`-Rechten
- Internetverbindung (für die Downloads von GitHub per `curl`)

## Was das Script macht

1. Legt ein temporäres Arbeitsverzeichnis mit `mktemp -d` an und löscht es am Ende wieder
2. Lädt die `.deb`-Pakete herunter:
   - **Intel Graphics Compiler (IGC)**: `intel-igc-core`, `intel-igc-opencl`
   - **Intel Compute-Runtime**: `intel-ocloc`, `intel-opencl-icd`, `libigdgmm12`, `libze-intel-gpu1`
3. Prüft die SHA256-Summen aller Pakete. Für die Compute-Runtime nimmt es die Summendatei
   `ww<KW>.sum` aus dem Release, für IGC die im Script hinterlegten Werte. Stimmt eine Summe nicht,
   bricht das Script vor jeder Änderung am System ab.
4. Installiert `ocl-icd-libopencl1` als OpenCL-Loader-Abhängigkeit
5. Entfernt konfliktbehaftete, aus dem Repository installierte Pakete
   (`intel-opencl-icd`, `intel-level-zero-gpu`, `level-zero`, `intel-igc-core`,
   `intel-igc-opencl`, `libigdgmm12`), soweit sie installiert sind. `apt-get remove -y` fragt nicht
   nach und entfernt auch Pakete, die von diesen abhängen.
6. Installiert die heruntergeladenen Pakete mit `dpkg -i`

> **Aktuelle Versionen prüfen:** Die im Script hinterlegten Versionsnummern veralten schnell.
> Vor der Ausführung auf den Release-Seiten nachsehen:
> [intel/compute-runtime](https://github.com/intel/compute-runtime/releases) |
> [intel/intel-graphics-compiler](https://github.com/intel/intel-graphics-compiler/releases)
>
> Für ein Update die Variablen oben im Script anpassen: `NEO_VERSION`, `GMM_VERSION`,
> `IGC_VERSION`, `IGC_BUILD` sowie `IGC_CORE_SHA256` und `IGC_OPENCL_SHA256`. Die IGC-Summen zeigt
> die Release-Seite bei jedem Asset an, alternativ:
>
> ```bash
> gh api repos/intel/intel-graphics-compiler/releases/tags/v<VERSION> -q '.assets[] | "\(.digest) \(.name)"'
> ```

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
| Download-Links liefern 404 | Die Versionsnummern im Script sind veraltet. Die Variablen oben im Script an das aktuelle Release anpassen. |
| `sha256sum: WARNING: ... did NOT match` | Der Download ist beschädigt, oder die IGC-Summen passen nicht zur Version. `IGC_*_SHA256` aktualisieren. |
| `Keine Prüfsumme für ... in ww<KW>.sum` | Ein Paketname hat sich im neuen Release geändert. Die Dateinamen in `NEO_DEBS` prüfen. |
| Konflikt mit Repository-Paketen | Sicherstellen, dass Schritt 4 (Entfernen alter Pakete) ohne Fehler durchgelaufen ist |
