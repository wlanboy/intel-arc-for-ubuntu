# Fix: Unsloth Studio erkennt Intel Arc Pro B60 nicht (rechnet auf CPU)

## Root Cause

Die GPU wird vom System korrekt erkannt, das Problem liegt komplett bei Unsloth Desktop / Studio:

- `lspci` zeigt die Karte korrekt: `Intel Corporation Battlemage G21 [Arc Pro B60]`
- Kernel-Treiber ist geladen (`/dev/dri/renderD128` existiert)
- Der User ist bereits in der `render`-Gruppe

Aber:

- Studios eigene, gebündelte venv unter `~/.unsloth/studio/unsloth_studio` hat **torch 2.10.0+cpu** installiert — die reine CPU-Version. Damit liefert `torch.xpu.is_available()` zwangsläufig `False`, egal wie gut der Treiber ist.
- Passend dazu: `~/.unsloth/stable-diffusion.cpp/.unsloth-sd-cpp-install.json` bestätigt `"accelerator": "cpu"` — Studio hat für die Bildgenerierung die CPU-Variante der sd.cpp-Engine heruntergeladen.
- Im Studio-Installer-Code (`install_python_stack.py`) steht explizit: *"Intel support is a pin, never autodetection"* — Intel-GPUs werden anders als CUDA/ROCm **nie automatisch erkannt**, sondern müssen per Umgebungsvariable angefordert werden.
- Zusätzlich fehlt die Intel Compute-Runtime (Level-Zero/OpenCL) auf OS-Ebene — `intel-opencl-icd` ist zwar in den apt-Quellen verfügbar (26.05.37020.3-1), aber nicht installiert.

Es gibt kein Verzeichnis, in dem `pip install .[intel-gpu-torch290]` Sinn ergibt — das ist die Anleitung für einen eigenständigen Checkout des `unslothai/unsloth`-GitHub-Repos, nicht für die von Unsloth Desktop verwaltete venv (dort liegt kein `pyproject.toml`, sondern fertig installierte Pakete).

## Fix

### 1. Intel Compute-Runtime installieren

Auf Ubuntu 26.04 ist keine PPA nötig — die Pakete liegen bereits in den Standard-Quellen (`universe`/`multiverse`). `intel-gsc` existiert dort **nicht** als Paket und wird auch nicht gebraucht.

```bash
sudo apt install -y intel-opencl-icd libze-intel-gpu1 intel-media-va-driver-non-free clinfo
sudo reboot
```

Danach prüfen:

```bash
clinfo
```

**Status auf diesem System: bereits erledigt.** Alle vier Pakete waren schon installiert (`26.05.37020.3-1` bzw. `26.1.2+ds1-1`), und `clinfo` erkennt die Karte bereits sauber als `Intel(R) OpenCL Graphics` / `Intel Corporation` Plattform. Schritt 1 kann also übersprungen werden — das eigentliche Problem liegt ausschließlich bei Schritt 2 (Studios torch-Build).

### 2. Unsloth Desktop komplett beenden

Dann im Terminal:

```bash
UNSLOTH_TORCH_INDEX_FAMILY=xpu unsloth studio update
```

Das triggert genau die Stelle im Installer (`_ensure_xpu_torch`), die torch/torchvision/torchaudio aus dem offiziellen PyTorch-XPU-Wheel-Index neu in die Studio-venv installiert.

### 3. Verifizieren

```bash
~/.unsloth/studio/unsloth_studio/bin/python -c "import torch; print(torch.xpu.is_available(), torch.xpu.get_device_name(0))"
```

Erwartete Ausgabe: `True Intel(R) Arc(TM) Pro B60 Graphics` (oder ähnlich).

### 4. Unsloth Desktop neu starten

Sobald `torch.xpu.is_available()` `True` liefert, wählt Studios `diffusion_engine_router.py` automatisch den diffusers/XPU-Pfad statt der CPU-sd.cpp-Fallback-Binary — daran muss nichts manuell geändert werden.

## Ergebnis des Updates (Live-Log)

Ausgabe von `UNSLOTH_TORCH_INDEX_FAMILY=xpu unsloth studio update` auf diesem System:

```
🦥 Unsloth Studio Setup
────────────────────────────────────────────────────
               cleared stale WebView caches (ai.unsloth.studio); settings and data kept
               installing isolated Node (system Node/npm left untouched)...
node           v24.18.0 | npm 11.16.0 (isolated)
frontend       up to date
python         unsloth 2026.8.18 is up to date
               XPU index pinned but torch does not match -- forcing dependency pass to repair...
deps           [===-----------------]  3/16  torch check (xpu)
 torch is not a supported XPU build but an explicit XPU index is pinned -- reinstalling XPU torch from https://download.pytorch.org/whl/xpu
 replacing triton 3.7.1 with triton-xpu==3.6.0 (Intel XPU)
deps           [=======-------------]  6/16  dependency overrides
               torch 2.10.0+xpu detected -- installing torchao==0.16.0
deps           [==========----------]  8/16  flash-attn
warning        No compatible flash-attn prebuilt wheel found
deps           [====================] 16/16  torch final (xpu)
 replacing triton 3.7.1 with triton-xpu==3.6.0 (Intel XPU)
deps           installed
transformers   5.3.0 pre-installed
transformers   5.5.0 pre-installed
transformers   5.10.2 pre-installed
gpu            Intel GPU (XPU runtime unavailable)
               PyTorch has the XPU build but cannot initialise it -- update the Intel GPU compute driver.
               Until then training and GPU inference are unavailable; chat and GGUF still work.
               installing prebuilt llama.cpp...
               existing install detected -- validating update
llama.cpp      prebuilt up to date and validated
               installed release: unslothai/llama.cpp@b10360-mix-87da1a2 (tag b10360)
whisper.cpp    prebuilt up to date
────────────────────────────────────────────────────
Unsloth Studio Installed
────────────────────────────────────────────────────
launch         unsloth studio -p 8888
               (add -H 0.0.0.0 for LAN / cloud access; exposes the raw port only, not a public URL)
               (add -H 0.0.0.0 --cloudflare for a public Cloudflare HTTPS link, or --secure to keep the raw port private; anyone with the API key can run code)

🦥 Unsloth Studio Installer
────────────────────────────────────────────────────
platform       linux
               Created Unsloth Studio shortcut
```

**Der Torch-Teil des Fixes hat funktioniert:** Studio hat sauber auf `torch 2.10.0+xpu` und `triton-xpu==3.6.0` gewechselt — Schritt 2/3 aus diesem Dokument sind damit erledigt.

**Aber:** Der Installer selbst meldet danach `gpu Intel GPU (XPU runtime unavailable)` — *"PyTorch has the XPU build but cannot initialise it -- update the Intel GPU compute driver."* Das heißt, die ursprüngliche Root-Cause-Analyse in diesem Dokument war unvollständig: `clinfo` (OpenCL) erfolgreich zu sehen reicht **nicht**, um zu bestätigen, dass die Compute-Runtime für PyTorch/SYCL (Level-Zero) tatsächlich läuft. `torch.xpu.is_available()` dürfte auf diesem System also weiterhin `False` liefern, obwohl der Torch-Build jetzt korrekt ist.

### Root Cause gefunden: `libze1` fehlt

Verifiziert direkt in der Studio-venv:

```bash
$ ~/.unsloth/studio/unsloth_studio/bin/python -c "import torch; print('xpu available:', torch.xpu.is_available())"
.../torch/xpu/__init__.py:62: UserWarning: XPU device count is zero! (Triggered internally at /pytorch/c10/xpu/XPUFunctions.cpp:113.)
xpu available: False
```

Diagnose der installierten Pakete zeigt die Lücke:

```
$ dpkg -l | grep -iE 'level-zero|libze'
ii  libze-intel-gpu-legacy1-1   24.35.30872.45-1   Intel oneAPI L0 support implementation for Intel legacy GPUs
ii  libze-intel-gpu1            26.05.37020.3-1    Intel oneAPI L0 support implementation for Intel GPUs -- shared library

$ apt-cache policy libze1
libze1:
  Installiert: (keine)
  Installationskandidat: 1.28.2-2
```

`libze-intel-gpu1` ist nur das **Intel-spezifische Treiber-Plugin** für Level-Zero. Der eigentliche, generische **Level-Zero-Loader** (`libze_loader.so.1`, Paket `libze1`) — den PyTorch/IPEX zur Laufzeit dlopen't, um überhaupt irgendeine L0-Implementierung zu finden — war schlicht nicht installiert. `intel-opencl-icd` deckt nur den OpenCL-Pfad ab (daher funktioniert `clinfo`), das ist ein komplett separater Stack von dem, was PyTorchs XPU-Backend (SYCL/Level-Zero) braucht. Kernel-Treiber ist korrekt `xe` (nicht das ältere `i915`), Reboot ist bereits erfolgt — beides war nicht die Ursache.

**Fix:**

```bash
sudo apt install -y libze1
```

Kein Reboot nötig (reiner Userspace-Loader). Danach erneut verifizieren:

```bash
~/.unsloth/studio/unsloth_studio/bin/python -c "import torch; print(torch.xpu.is_available(), torch.xpu.get_device_name(0))"
```

*(Noch nicht final verifiziert auf diesem System — `sudo` erfordert ein interaktives Terminal und konnte hier nicht ausgeführt werden.)*

## Bekanntes Folgeproblem: Unsloth-Import scheitert auf Battlemage-Karten

Auch wenn `torch.xpu.is_available()` nach dem obigen Fix `True` liefert, kann der eigentliche Trainings-/Inferenz-Code von Unsloth (nicht Studio, sondern das `unsloth`-Package selbst) auf Battlemage-GPUs (Arc B580/B60) noch scheitern — siehe [Issue #3533](https://github.com/unslothai/unsloth/issues/3533):

- `unsloth_zoo/temporary_patches/gpt_oss.py:540` ruft `torch.xpu.memory.mem_get_info()` auf — diese API ist auf Intel Arc (Battlemage) (noch) nicht implementiert und wirft einen Fehler beim Import.
- Community-Workaround: die Zeile lokal durch `torch.xpu.get_device_properties(0).total_memory` ersetzen.
- Danach tritt auf manchen Setups zusätzlich ein Triton-Fehler auf (`ImportError: cannot import name 'intel' from 'triton._C.libtriton'`) — meist eine falsch/inkompatibel installierte Intel-XPU-Triton-Version, betrifft primär Windows-Installationen.
- Ein Intel-Maintainer (`@leizhenyuan`) verweist als Zwischenlösung auf PR [#3168](https://github.com/unslothai/unsloth/pull/3168) (`pip install -e .[intel-gpu-torch290]`). Dort trat zuletzt aber ein neuer Bug auf: `verify_fp8_support_if_applicable()` ruft fälschlich `torch.cuda.get_device_capability()` statt der XPU-Variante auf → `AssertionError: Torch not compiled with CUDA enabled`.
- Stand des Issues (20.11.2025): noch offen, kein offizieller Fix gemerged. Bei akuten Problemen empfiehlt der Maintainer, auf eine ältere Unsloth-Release-Version zurückzugehen.

Relevant für dieses Setup, sobald tatsächlich mit Unsloth trainiert/inferiert wird (nicht nur Studio-GPU-Erkennung) — falls nach dem Fix aus diesem Dokument beim ersten Training ein Fehler rund um `mem_get_info` oder Triton auftaucht, ist das der bekannte Zusammenhang.

## Quellen

- [Intel Battlemage (BMG G21) ARC PRO 60 not detected on Ubuntu 26.04 · Issue #15827](https://github.com/ollama/ollama/issues/15827)
- [[Bug] Unsloth fails to import on Intel Arc B580 · Issue #3533](https://github.com/unslothai/unsloth/issues/3533)
