# Intel Arc Pro B60 – Setup für Ubuntu

Dieses Repository enthält Skripte und Anleitungen zur vollständigen Einrichtung einer
**Intel Arc Pro B60** GPU (Battlemage / Xe2-Architektur) unter Ubuntu.

## Ubuntu-Versionen

| Version | Anleitung |
|---------|-----------|
| Ubuntu 24.04 LTS (Noble Numbat) | [drivers/intel-arc-noble.md](drivers/intel-arc-noble.md) |
| Ubuntu 26.04 LTS (Resolute Raccoon) | [drivers/intel-arc-resolute-raccoon.md](drivers/intel-arc-resolute-raccoon.md) |

## Skripte

| Skript | Anleitung | Funktion |
|--------|-----------|----------|
| [`drivers/drivers.sh`](drivers/drivers.sh) | siehe Ubuntu-Versionen oben | Treiber installieren, auf 24.04 aus dem Intel GPU-Repository (Noble/unified Stack), auf 26.04 aus dem Ubuntu-Archiv |
| [`drivers/verify.sh`](drivers/verify.sh) | Abschnitt 6 der Anleitungen | Prüft die Installation: Kernel-Treiber `xe`, Gruppen, OpenCL, Level Zero, VA-API und optional PyTorch-XPU, mit OK/FEHLT pro Stufe |
| [`oneapi/neo.sh`](oneapi/neo.sh) | [oneapi/openapi.md](oneapi/openapi.md) | Intel Compute-Runtime (NEO) manuell von GitHub installieren – für neuere Versionen als im Repo verfügbar |
| [`nvtop/nvtop.sh`](nvtop/nvtop.sh) | [nvtop/nvtop.md](nvtop/nvtop.md) | `nvtop` aus dem Quellcode bauen mit Intel-GPU-Unterstützung |
| [`steam/steam.sh`](steam/steam.sh) | [steam/steam.md](steam/steam.md) | Steam via Flatpak installieren mit eigenem Spieleverzeichnis unter `/data/steam` |
| – | [unsloth/fix-unsloth-studio.md](unsloth/fix-unsloth-studio.md) | Unsloth Studio auf der B60 statt auf der CPU rechnen lassen: Level-Zero-Loader `libze1` nachinstallieren und die XPU-Variante von PyTorch einspielen |

## Was die Anleitungen abdecken

- **Treiber-Installation** – Intel GPU-Repository, GPG-Schlüssel, Paketinstallation (OpenCL, Level Zero, VA-API)
- **Compute-Runtime (NEO)** – Manuelle Installation direkt von GitHub, wenn das Repository veraltet ist
- **GPU-Monitoring** – `nvtop` und `intel_gpu_top` zur Echtzeitüberwachung der GPU-Auslastung
- **Steam / Gaming** – Flatpak-Installation, Proton/Steam Play, Startoptionen für Intel Arc
- **Verifikation** – `clinfo`, `sycl-ls`, `vainfo`, `glxinfo` zur Funktionsprüfung
- **LLM-Inferenz** – vLLM-Container `intel/llm-scaler-vllm` von Intel mit OpenAI-kompatibler API
- **Unsloth Studio** – Fix, wenn Studio die B60 nicht erkennt und auf der CPU rechnet

## Voraussetzungen

- Ubuntu 24.04 LTS oder 26.04 LTS, 64-Bit
- Intel Arc Pro B60 GPU (PCIe, Battlemage / Xe2)
- Kernel 6.8+ (Ubuntu 24.04: HWE-Kernel empfohlen; Ubuntu 26.04: GA-Kernel ausreichend)
- Benutzer mit `sudo`-Rechten
