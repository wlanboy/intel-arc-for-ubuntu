# Intel Arc Pro B60 – Einrichtung unter Ubuntu 26.04 (Resolute Raccoon)

Diese Anleitung beschreibt die vollständige Einrichtung einer Intel Arc Pro B60 GPU
(Battlemage / Xe2-Architektur) unter Ubuntu 26.04 LTS, inklusive OpenCL/Level-Zero-Treiber,
GPU-Monitoring und Steam-Gaming-Setup.

---

## Inhaltsverzeichnis

1. [Voraussetzungen](#1-voraussetzungen)
2. [Intel GPU-Treiber installieren](#2-intel-gpu-treiber-installieren)
3. [Compute-Runtime manuell installieren (NEO)](#3-compute-runtime-manuell-installieren-neo)
4. [GPU-Monitoring mit nvtop](#4-gpu-monitoring-mit-nvtop)
5. [Steam via Flatpak einrichten](#5-steam-via-flatpak-einrichten)
6. [Verifikation & Fehlerbehebung](#6-verifikation--fehlerbehebung)
7. [LLM Scaler – LLM-Inferenz auf der B60](#7-llm-scaler--llm-inferenz-auf-der-b60)

---

## 1. Voraussetzungen

- Ubuntu 26.04 LTS (Resolute Raccoon), 64-Bit
- Intel Arc Pro B60 GPU installiert (PCIe)
- Internetverbindung
- Benutzer mit `sudo`-Rechten

Ubuntu 26.04 LTS wird mit Kernel 6.14+ ausgeliefert – Xe2/Battlemage-Unterstützung ist damit
bereits im GA-Kernel enthalten. HWE ist nur bei sehr alten Installationen erforderlich.

Kernel-Version prüfen:

```bash
uname -r
```

System aktualisieren:

```bash
sudo apt update && sudo apt upgrade -y
```

Falls die Kernel-Version dennoch unter 6.8 liegt (z.B. bei Upgrade-Pfad von 24.04), den
HWE-Kernel installieren:

```bash
sudo apt install linux-generic-hwe-26.04
sudo reboot
```

---

## 2. Intel GPU-Treiber installieren

Das Script [`drivers.sh`](drivers.sh) installiert alle notwendigen Treiber- und Laufzeit-Pakete.

> **Hinweis zu Ubuntu 26.04:** Ubuntu 26.04 bringt `intel-opencl-icd`, `libze-intel-gpu1`, `libze1`,
> `libigdgmm12` und `intel-media-va-driver-non-free` selbst mit (`universe`/`multiverse`). Ein
> Intel-GPU-Repository ist dafür nicht nötig. `drivers.sh` bindet das Intel-Repository nur ein, wenn
> Intel einen eigenen Stack für `resolute` anbietet. Das Repository für 24.04 (`noble`) wird auf
> 26.04 nicht verwendet, weil apt sonst Pakete beider Releases mischt. Stand Dezember 2026 gibt es
> kein Intel-Repository für `resolute`, wohl aber die Kobuk-PPA mit neueren Paketen (Abschnitt 2.3,
> Option C).

### Schritte im Detail

#### 2.1 Alte Repositories entfernen

Bestehende, möglicherweise fehlerhafte Intel-GPU-Quellen werden zuerst bereinigt:

```bash
sudo rm -f /etc/apt/sources.list.d/intel-graphics.list
sudo rm -f /etc/apt/sources.list.d/intel-gpu-resolute.list
sudo rm -f /etc/apt/sources.list.d/intel-gpu-resolute-raccoon.list
sudo rm -f /etc/apt/sources.list.d/intel-gpu-noble.list
```

Wer das Noble-Repository auf 26.04 schon eingebunden hatte, findet die daraus installierten Pakete
nach einem `sudo apt update` an der Endung `~24.04` in der Version:

```bash
apt list --installed 2>/dev/null | grep '~24.04'
```

Entferne diese Pakete und installiere danach die Treiber aus Abschnitt 2.5 neu.

#### 2.2 GPG-Schlüssel importieren

Den Schlüssel braucht nur Option A aus Abschnitt 2.3.

```bash
sudo mkdir -p /usr/share/keyrings
wget -qO - https://repositories.intel.com/gpu/intel-graphics.key | \
  sudo gpg --dearmor --yes --output /usr/share/keyrings/intel-graphics.gpg
sudo chmod 644 /usr/share/keyrings/intel-graphics.gpg
```

#### 2.3 Paketquelle für die GPU-Treiber wählen

**Option A: Intel-Repository für resolute, sobald Intel es anbietet**

Ob Intel den Stack anbietet, zeigt der HTTP-Status dieser Datei. Liefert der Aufruf `200`, ist der Stack verfügbar:

```bash
curl -s -o /dev/null -w "%{http_code}\n" \
  https://repositories.intel.com/gpu/ubuntu/dists/resolute/unified/binary-amd64/Packages
```

```bash
echo "deb [arch=amd64,i386 signed-by=/usr/share/keyrings/intel-graphics.gpg] \
  https://repositories.intel.com/gpu/ubuntu resolute unified" | \
  sudo tee /etc/apt/sources.list.d/intel-gpu-resolute.list
```

**Option B: Pakete aus dem Ubuntu-Archiv, Standard ohne Intel-Repository**

Hier bindest du kein zusätzliches Repository ein und überspringst Abschnitt 2.2. Die Pakete aus Abschnitt 2.5
kommen dann aus `universe` und `multiverse`. Prüfe vorher, ob beide Komponenten aktiv sind:

```bash
apt-cache policy intel-opencl-icd intel-media-va-driver-non-free
```

Zeigt einer der Einträge keinen Installationskandidaten, aktiviere die fehlende Komponente:

```bash
sudo add-apt-repository universe
sudo add-apt-repository multiverse
```

**Option C: Kobuk-PPA für einen neueren Paketstand**

Die PPA `ppa:kobuk-team/intel-graphics`, die Intel für Client-GPUs empfiehlt, baut seit November 2026
auch für `resolute`. Im Dezember 2026 liefert sie compute-runtime 26.40 und IGC 2.42, das Ubuntu-Archiv
steht bei compute-runtime 26.05. Auch hier überspringst du Abschnitt 2.2 und bindest kein Intel-Repository
parallel ein:

```bash
sudo rm -f /etc/apt/sources.list.d/intel-gpu-resolute.list
sudo apt-get install -y software-properties-common
sudo add-apt-repository -y ppa:kobuk-team/intel-graphics
```

Die Paketliste aus Abschnitt 2.5 bleibt gleich. Treiber, Level Zero und Media-Treiber kommen dann aus der
PPA, `clinfo`, `intel-gpu-tools` und `mesa-utils` aus dem Ubuntu-Archiv. `drivers.sh` bindet die PPA nicht ein.

#### 2.4 OneAPI-Repository hinzufügen (optional)

> **Wann nötig?** Das OneAPI-Repository wird nur benötigt, wenn du SYCL/DPC++-Entwicklung betreiben
> oder Intel-optimierte Bibliotheken (MKL, oneDNN) nutzen möchtest – z.B. für KI/ML-Workloads
> oder OpenVINO. Der LLM-Scaler-Container aus [Abschnitt 7](#7-llm-scaler--llm-inferenz-auf-der-b60) braucht es nicht.
> Für reines Gaming oder OpenCL-Nutzung ist dieses Repository nicht erforderlich.

```bash
wget -O- https://apt.repos.intel.com/intel-gpg-keys/GPG-PUB-KEY-INTEL-SW-PRODUCTS.PUB | \
  gpg --dearmor | sudo tee /usr/share/keyrings/oneapi-archive-keyring.gpg > /dev/null

echo "deb [signed-by=/usr/share/keyrings/oneapi-archive-keyring.gpg] \
  https://apt.repos.intel.com/oneapi all main" | \
  sudo tee /etc/apt/sources.list.d/oneAPI.list
```

#### 2.5 Pakete installieren

```bash
sudo apt update

sudo apt install -y \
    intel-opencl-icd \
    libze-intel-gpu1 \
    libze1 \
    intel-media-va-driver-non-free \
    libigdgmm12 \
    clinfo \
    intel-gpu-tools \
    mesa-utils
```

| Paket | Funktion |
| --- | --- |
| `intel-opencl-icd` | OpenCL-Treiber (ICD) für Intel GPU |
| `libze-intel-gpu1` | Level Zero GPU-Laufzeit |
| `libze1` | Level Zero API |
| `intel-media-va-driver-non-free` | Hardware-Videodekodierung (VA-API) |
| `libigdgmm12` | Intel Graphics Memory Management |
| `clinfo` | OpenCL-Informations-Tool |
| `intel-gpu-tools` | Diagnose-Tools (`intel_gpu_top` etc.) |
| `mesa-utils` | OpenGL-Diagnosewerkzeuge (`glxinfo`, `glxgears`) |

#### 2.6 OneAPI Entwicklungstools (optional)

Für SYCL/DPC++-Entwicklung und optimierte Mathematik-Bibliotheken:

```bash
sudo apt install -y intel-oneapi-compiler-dpcpp-cpp intel-oneapi-mkl
```

Nach der Installation die Umgebungsvariablen laden:

```bash
source /opt/intel/oneapi/setvars.sh
```

Um verfügbare SYCL-Geräte zu prüfen:

```bash
sycl-ls
```

#### 2.7 Benutzer den GPU-Gruppen hinzufügen

Damit die GPU ohne `sudo` genutzt werden kann:

```bash
sudo usermod -aG render $USER
sudo usermod -aG video $USER
```

**Neustart erforderlich**, damit die Gruppenmitgliedschaft aktiv wird.

#### Installation per Script ausführen

```bash
chmod +x drivers.sh
./drivers.sh
sudo reboot
```

---

## 3. Compute-Runtime manuell installieren (NEO)

Falls die Repository-Version veraltet ist oder Probleme auftreten, kann die Intel Compute-Runtime
direkt von GitHub installiert werden. Das Script [`neo.sh`](../oneapi/neo.sh) enthält die entsprechenden
Befehle. Ausführliche Beschreibung: [oneapi/oneapi.md](../oneapi/oneapi.md).

> **Wann nötig?** Bei neuen GPU-Generationen wie Battlemage dauert es oft, bis die Repository-Pakete
> aktuell sind. Manuelle Installation bietet immer die neueste Version.

### Installation im Detail

#### 3.1 Arbeitsverzeichnis anlegen

```bash
mkdir neo && cd neo
```

#### 3.2 Pakete herunterladen

Intel Graphics Compiler (IGC):

```bash
wget https://github.com/intel/intel-graphics-compiler/releases/download/v2.43.9/intel-igc-core-2_2.43.9+23453_amd64.deb
wget https://github.com/intel/intel-graphics-compiler/releases/download/v2.43.9/intel-igc-opencl-2_2.43.9+23453_amd64.deb
```

Intel Compute-Runtime (NEO):

```bash
wget https://github.com/intel/compute-runtime/releases/download/26.44.40734.8/intel-ocloc_26.44.40734.8-0_amd64.deb
wget https://github.com/intel/compute-runtime/releases/download/26.44.40734.8/intel-opencl-icd_26.44.40734.8-0_amd64.deb
wget https://github.com/intel/compute-runtime/releases/download/26.44.40734.8/libigdgmm12_22.10.2_amd64.deb
wget https://github.com/intel/compute-runtime/releases/download/26.44.40734.8/libze-intel-gpu1_26.44.40734.8-0_amd64.deb
```

> Aktuelle Versionen immer auf den GitHub-Release-Seiten prüfen:
> [intel/compute-runtime](https://github.com/intel/compute-runtime/releases) |
> [intel/intel-graphics-compiler](https://github.com/intel/intel-graphics-compiler/releases)

#### 3.3 Konflikte mit bestehenden Paketen lösen

Alte Repository-Pakete entfernen, um Konflikte zu vermeiden:

```bash
sudo apt install ocl-icd-libopencl1
sudo apt remove intel-opencl-icd intel-level-zero-gpu level-zero
sudo apt remove intel-igc-core intel-igc-opencl
sudo apt remove libigdgmm12
```

#### 3.4 Pakete installieren

```bash
sudo dpkg -i *.deb
```

Bei fehlenden Abhängigkeiten:

```bash
sudo apt install -f
```

---

## 4. GPU-Monitoring mit nvtop

`nvtop` ist ein interaktiver GPU-Monitor ähnlich `htop`. Ubuntu 26.04 liefert `nvtop` 3.2.0,
die erste Version, die den Treiber `xe` der B60 auslesen kann. Das Script
[`nvtop.sh`](../nvtop/nvtop.sh) installiert auf 26.04 deshalb das Paket. Ausführliche Beschreibung:
[nvtop/nvtop.md](../nvtop/nvtop.md).

```bash
sudo apt-get install -y nvtop
```

Den Build aus dem Quellcode braucht nur, wer eine neuere Version als 3.2.0 will. Das Script baut mit
`NVTOP_FROM_SOURCE=1 ./nvtop.sh` aus dem Quellcode. Die Befehle für den Build von Hand:

### Abhängigkeiten installieren

```bash
sudo apt install -y \
    cmake \
    libncurses5-dev \
    libncursesw5-dev \
    libdrm-dev \
    libsystemd-dev \
    pkg-config
```

### Aus Quellcode bauen und installieren

```bash
git clone --branch 3.4.0 --depth 1 https://github.com/Syllo/nvtop.git nvtop-3.4.0
cmake -S nvtop-3.4.0 -B nvtop-3.4.0/build -DENABLE_INTEL=ON -DENABLE_NVIDIA=OFF -DENABLE_AMDGPU=OFF
cmake --build nvtop-3.4.0/build -j"$(nproc)"
sudo cmake --install nvtop-3.4.0/build
```

> Gebaut wird ein festes Release-Tag statt `master`. Neuere Releases stehen unter
> <https://github.com/Syllo/nvtop/releases>.

> Die Flags `-DENABLE_NVIDIA=OFF -DENABLE_AMDGPU=OFF` sind optional. Wenn keine anderen GPUs
> verbaut sind, kann die Build-Zeit damit reduziert werden.

### nvtop starten

```bash
nvtop
```

Alternativ für schnelle Auslastungsanzeige ohne nvtop:

```bash
sudo intel_gpu_top
```

---

## 5. Steam via Flatpak einrichten

Das Script [`steam.sh`](../steam/steam.sh) installiert Steam als Flatpak-Anwendung mit einem eigenen
Speicherverzeichnis für Spiele. Ausführliche Beschreibung: [steam/steam.md](../steam/steam.md).

### 5.1 Spieleverzeichnis anlegen

```bash
sudo mkdir -p /data/steam
sudo chown -R "$USER:$USER" /data/steam
```

> `/data/steam` kann nach Bedarf angepasst werden, z.B. auf eine separate SSD/HDD.

### 5.2 Flatpak und Steam installieren

```bash
sudo apt-get update
sudo apt-get install -y flatpak
flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
flatpak install -y flathub com.valvesoftware.Steam
```

### 5.3 Zugriff auf das Spieleverzeichnis gewähren

```bash
sudo flatpak override com.valvesoftware.Steam --filesystem=/data/steam
```

Damit kann Steam Spiele in `/data/steam` installieren. In den Steam-Einstellungen unter
**Einstellungen → Downloads → Steam-Bibliotheksordner** den Pfad `/data/steam` hinzufügen.

Um den Zugriff wieder zu entziehen:

```bash
sudo flatpak override com.valvesoftware.Steam --nofilesystem=/data/steam
```

### 5.4 Steam-Geräteunterstützung installieren

```bash
sudo apt-get install -y steam-devices
```

Das Paket `steam-devices` enthält udev-Regeln für Controller, VR-Headsets und andere Steam-Hardware.

### 5.5 Proton / Steam Play für Linux-Kompatibilität

In Steam unter **Einstellungen → Steam Play** die Option
"Steam Play für alle anderen Titel aktivieren" einschalten und Proton Experimental oder die
neueste stabile Proton-Version auswählen.

Für optimale Leistung mit Intel Arc empfiehlt sich der Umgebungsvariable:

```bash
PROTON_ENABLE_NVAPI=0 %command%
```

Diese kann pro Spiel unter **Eigenschaften → Startoptionen** gesetzt werden.

---

## 6. Verifikation & Fehlerbehebung

### Alle Stufen auf einmal prüfen

[`verify.sh`](verify.sh) prüft nacheinander den Kernel-Treiber `xe`, den Render-Node, die Gruppen `render`/`video`, OpenCL (`clinfo -l`), Level Zero, VA-API (`vainfo`) und optional PyTorch-XPU. Für jede Stufe gibt das Skript `OK` oder `FEHLT` aus, `--` steht für eine übersprungene Prüfung. Unter jedem `FEHLT` nennt eine weitere Zeile den Befehl oder Schritt, der das Problem behebt.

```bash
./drivers/verify.sh
./drivers/verify.sh --python ~/.unsloth/studio/unsloth_studio/bin/python   # mit PyTorch-XPU
```

Ohne OneAPI prüft das Skript bei Level Zero nur, ob die Bibliotheken aus `libze1` und `libze-intel-gpu1` vorhanden sind. Mit OneAPI fragt es das Gerät über `sycl-ls` ab. Schlägt eine Stufe fehl, endet das Skript mit Exit-Code `1`.

### OpenCL prüfen

```bash
clinfo -l
```

Erwartete Ausgabe (gekürzt):

```text
Platform #0: Intel(R) OpenCL Graphics
 `-- Device #0: Intel(R) Arc(TM) Pro B60 Graphics
```

### Level Zero prüfen

```bash
sycl-ls
```

Erwartete Ausgabe (erfordert installiertes OneAPI):

```text
[opencl:gpu:0] Intel(R) OpenCL Graphics, Intel(R) Arc(TM) Pro B60 Graphics ...
[level_zero:gpu:0] Intel(R) Level-Zero, Intel(R) Arc(TM) Pro B60 Graphics ...
```

Ohne OneAPI alternativ via `clinfo`:

```bash
clinfo -l
```

DRI-Devices prüfen:

```bash
ls /dev/dri/
```

Es sollten Einträge wie `card0`, `renderD128` vorhanden sein.

### Mesa / OpenGL prüfen

```bash
glxinfo | grep "OpenGL renderer"
```

### Hardware-Video-Dekodierung prüfen (VA-API)

```bash
sudo apt install vainfo
vainfo
```

### GPU-Auslastung in Echtzeit

```bash
sudo intel_gpu_top
```

### Häufige Probleme

| Problem | Lösung |
| --- | --- |
| `clinfo` zeigt keine Intel-Plattform | Neustart prüfen; Benutzer in Gruppe `render` (`groups` prüfen) |
| `Permission denied` auf `/dev/dri/renderD128` | `sudo usermod -aG render $USER` und neu anmelden |
| Treiber-Paketkonflikt bei `dpkg -i` | `sudo apt install -f` ausführen |
| Intel GPU-Repository für `resolute` nicht gefunden (403/404) | Pakete aus dem Ubuntu-Archiv verwenden, kein Noble-Repository einbinden (siehe [Abschnitt 2.3](#23-paketquelle-für-die-gpu-treiber-wählen), Option B) |
| Steam startet nicht | `flatpak run com.valvesoftware.Steam` im Terminal starten, Fehlerausgabe prüfen |
| Niedrige Gaming-Performance | Mesa-Version prüfen (`glxinfo \| grep version`); ggf. neuere Mesa-PPA einbinden |

### Kernel-Module prüfen

```bash
lspci -k | grep -A 3 "Intel.*Graphics"
```

Das Modul `xe` (für Xe2/Battlemage) oder `i915` sollte als Kernel-Treiber angezeigt werden.

---

## 7. LLM Scaler – LLM-Inferenz auf der B60

**[intel/llm-scaler](https://github.com/intel/llm-scaler)** ist eine von Intel angepasste Version
von vLLM für Arc-Pro-Karten (B60, B70). Intel liefert sie als fertiges Container-Image
`intel/llm-scaler-vllm` auf Docker Hub aus, eine Installation per `pip` aus dem Git-Repository ist
nicht vorgesehen.

### Was es bietet

- vLLM-Server mit OpenAI-kompatibler API für Modelle von Hugging Face (z. B. Qwen, Llama, Gemma)
- Quantisierung nach FP8 oder INT4 beim Laden sowie vorquantisierte Modelle (AWQ, GPTQ, FP8)
- Tensor-Parallelität über mehrere GPUs, etwa auf Doppel-GPU-Karten mit zwei B60-Chips
- ein zweites Image `intel/llm-scaler-omni` für ComfyUI-Workflows (Bild, Video, Audio)

Eine B60 hat 24 GB GDDR6. Passen Gewichte und KV-Cache eines Modells nicht hinein, braucht es eine
zweite GPU (`-tp=2`) oder eine stärkere Quantisierung.

### Voraussetzungen

- Treiber aus [Abschnitt 2](#2-intel-gpu-treiber-installieren), `clinfo` zeigt die Karte
- Docker Engine
- Benutzer in den Gruppen `render` und `video` (siehe [Abschnitt 2.7](#27-benutzer-den-gpu-gruppen-hinzufügen))

Das Image bringt Compute-Runtime, oneAPI und PyTorch selbst mit. Vom Host braucht der Container nur
den Kernel-Treiber `xe` und die Gerätedateien unter `/dev/dri`, das oneAPI-Repository aus
Abschnitt 2.4 ist dafür nicht nötig.

> Intel testet llm-scaler nur auf Ubuntu 24.04, der Offline-Installer aus dem README unterstützt
> 26.04 nicht. Auf 26.04 nur den Container verwenden und den Installer nicht ausführen.

### Image laden

Intel rät vom Tag `latest` ab. Die aktuelle Version steht in der
[Release-Liste](https://github.com/intel/llm-scaler/blob/main/Releases.md), im Dezember 2026 ist
das stabile Release `1.5`. Es entspricht funktional dem Beta-Image `0.26.0-b2`.

```bash
LLM_SCALER_VERSION=1.5
docker pull intel/llm-scaler-vllm:${LLM_SCALER_VERSION}
```

### Container starten

Modelle liegen auf dem Host unter `~/models` und erscheinen im Container unter `/llm/models`:

```bash
mkdir -p ~/models
uvx --from huggingface_hub hf download deepseek-ai/DeepSeek-R1-Distill-Qwen-7B \
    --local-dir ~/models/DeepSeek-R1-Distill-Qwen-7B

docker run -td \
    --name llm-scaler \
    --net=host \
    --device /dev/dri \
    --shm-size=32g \
    -v ~/models:/llm/models \
    --entrypoint /bin/bash \
    intel/llm-scaler-vllm:${LLM_SCALER_VERSION}
```

Das README von llm-scaler startet den Container zusätzlich mit `--privileged`. Damit sieht der
Container alle Geräte des Hosts. Für den GPU-Zugriff reicht `--device /dev/dri`. Gibt es mit mehreren
GPUs Probleme bei der Kommunikation zwischen den Karten (oneCCL, P2P), die Variante mit
`--privileged` aus dem README verwenden.

### Modell bereitstellen

```bash
docker exec -it llm-scaler bash

# im Container
VLLM_WORKER_MULTIPROC_METHOD=spawn \
vllm serve \
    --model /llm/models/DeepSeek-R1-Distill-Qwen-7B \
    --served-model-name DeepSeek-R1-Distill-Qwen-7B \
    --dtype=float16 \
    --enforce-eager \
    --host 0.0.0.0 \
    --port 8000 \
    --trust-remote-code \
    --gpu-memory-util=0.9 \
    --max-model-len=8192 \
    --block-size 64 \
    --quantization fp8 \
    -tp=1
```

`-tp` gibt die Zahl der GPUs für die Tensor-Parallelität an. Auf einer Doppel-GPU-Karte `-tp=2`
setzen.

Test vom Host aus:

```bash
curl http://localhost:8000/v1/chat/completions \
  -H "Content-Type: application/json" \
  -d '{"model": "DeepSeek-R1-Distill-Qwen-7B",
       "messages": [{"role": "user", "content": "Hallo"}],
       "max_tokens": 64}'
```

> Die Startoptionen ändern sich von Version zu Version. Vor dem Wechsel auf ein neues Image das
> [vLLM-README von llm-scaler](https://github.com/intel/llm-scaler/blob/main/vllm/README.md) lesen.
