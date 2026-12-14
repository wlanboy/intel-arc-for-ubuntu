# Fix: Unsloth Studio erkennt Intel Arc Pro B60 nicht (rechnet auf CPU)

**Kurzfassung:** Unsloth Studio installiert standardmäßig eine reine CPU-Version von PyTorch, weil Intel-GPUs nicht automatisch erkannt werden. Außerdem fehlte auf OS-Ebene der Level-Zero-Loader `libze1`, ohne den PyTorch die XPU nicht findet. Gelöst wird das mit `sudo apt install libze1` (plus Intel Compute-Runtime) und einem Studio-Update mit `UNSLOTH_TORCH_INDEX_FAMILY=xpu`, das die XPU-Variante von PyTorch installiert. Danach liefert `torch.xpu.is_available()` `True` und Studio rechnet auf der Arc Pro B60.

## Root Cause

Die GPU wird vom System korrekt erkannt, das Problem liegt komplett bei Unsloth Desktop / Studio:

- `lspci` zeigt die Karte korrekt: `Intel Corporation Battlemage G21 [Arc Pro B60]`
- Kernel-Treiber ist geladen (`/dev/dri/renderD128` existiert)
- Der User ist bereits in der `render`-Gruppe

Aber:

- Studios eigene, gebündelte venv unter `~/.unsloth/studio/unsloth_studio` hat **torch 2.10.0+cpu** installiert — die reine CPU-Version. Damit liefert `torch.xpu.is_available()` zwangsläufig `False`, egal wie gut der Treiber ist.
- Passend dazu: `~/.unsloth/stable-diffusion.cpp/.unsloth-sd-cpp-install.json` bestätigt `"accelerator": "cpu"` — Studio hat für die Bildgenerierung die CPU-Variante der sd.cpp-Engine heruntergeladen.
- Im Studio-Installer-Code (`install_python_stack.py`) steht explizit: *"Intel support is a pin, never autodetection"* — Intel-GPUs werden anders als CUDA/ROCm **nie automatisch erkannt**, sondern müssen per Umgebungsvariable angefordert werden.
- Zusätzlich fehlt(e) ein Teil der Intel Compute-Runtime auf OS-Ebene: `intel-opencl-icd` (OpenCL-Pfad) war vorhanden, aber **`libze1`** — der generische oneAPI-Level-Zero-Loader (`libze_loader.so.1`), den PyTorchs XPU/SYCL-Backend zur Laufzeit lädt — fehlte. `libze-intel-gpu1` allein reicht nicht, das ist nur das Intel-spezifische Treiber-Plugin, das der Loader erst finden muss. Ohne `libze1` meldet `torch.xpu.is_available()` `False` mit der Warnung *"XPU device count is zero!"*, obwohl `clinfo` (OpenCL) bereits einwandfrei funktioniert — beide Runtimes sind unabhängige Stacks.

Es gibt kein Verzeichnis, in dem `pip install .[intel-gpu-torch290]` Sinn ergibt — das ist die Anleitung für einen eigenständigen Checkout des `unslothai/unsloth`-GitHub-Repos, nicht für die von Unsloth Desktop verwaltete venv (dort liegt kein `pyproject.toml`, sondern fertig installierte Pakete).

## Fix

### 1. Intel Compute-Runtime installieren

Auf Ubuntu 26.04 ist keine PPA nötig — die Pakete liegen bereits in den Standard-Quellen (`universe`/`multiverse`). `intel-gsc` existiert dort **nicht** als Paket und wird auch nicht gebraucht.

```bash
sudo apt install -y intel-opencl-icd libze-intel-gpu1 intel-media-va-driver-non-free clinfo libze1
sudo reboot
```

Danach prüfen:

```bash
clinfo
```

**Status auf diesem System:** `intel-opencl-icd`, `libze-intel-gpu1`, `intel-media-va-driver-non-free` und `clinfo` waren bereits installiert, und `clinfo` erkannte die Karte von Anfang an sauber als `Intel(R) OpenCL Graphics` / `Intel Corporation` Plattform. **Aber `libze1` fehlte** — das war letztlich die eigentliche Root Cause dafür, dass `torch.xpu.is_available()` trotz korrektem XPU-Torch-Build (Schritt 2) `False` blieb. Der obige Befehl installiert `libze1` deshalb explizit mit. Kein Reboot nötig, `libze1` ist ein reiner Userspace-Loader.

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

## Ergebnis (final, verifiziert)

Nach `sudo apt install -y libze1` meldet `UNSLOTH_TORCH_INDEX_FAMILY=xpu unsloth studio update`:

```
gpu            Intel GPU detected (XPU runtime)
               PyTorch XPU (SYCL) provides training and GPU inference on this GPU.
```

Und direkt verifiziert in der Studio-venv:

```bash
$ ~/.unsloth/studio/unsloth_studio/bin/python -c "import torch; print(torch.xpu.is_available(), torch.xpu.get_device_name(0))"
True Intel(R) Arc(TM) Pro B60 Graphics
```

Der erste Durchlauf (nur `torch 2.10.0+xpu` installiert, ohne `libze1`) hatte noch `gpu Intel GPU (XPU runtime unavailable)` gemeldet — Ursache war das fehlende `libze1`-Paket (siehe Root Cause oben). Mit `libze1` installiert läuft die XPU-Runtime jetzt vollständig.

## Bekanntes Folgeproblem: Unsloth-Import scheitert auf Battlemage-Karten

Auch wenn `torch.xpu.is_available()` nach dem obigen Fix `True` liefert, kann der eigentliche Trainings-/Inferenz-Code von Unsloth (nicht Studio, sondern das `unsloth`-Package selbst) auf Battlemage-GPUs (Arc B580/B60) noch scheitern — siehe [Issue #3533](https://github.com/unslothai/unsloth/issues/3533):

- `unsloth_zoo/temporary_patches/gpt_oss.py:540` ruft `torch.xpu.memory.mem_get_info()` auf — diese API ist auf Intel Arc (Battlemage) (noch) nicht implementiert und wirft einen Fehler beim Import.
- Community-Workaround: die Zeile lokal durch `torch.xpu.get_device_properties(0).total_memory` ersetzen.
- Danach tritt auf manchen Setups zusätzlich ein Triton-Fehler auf (`ImportError: cannot import name 'intel' from 'triton._C.libtriton'`) — meist eine falsch/inkompatibel installierte Intel-XPU-Triton-Version, betrifft primär Windows-Installationen.
- Ein Intel-Maintainer (`@leizhenyuan`) verweist als Zwischenlösung auf PR [#3168](https://github.com/unslothai/unsloth/pull/3168) (`pip install -e .[intel-gpu-torch290]`). Dort trat zuletzt aber ein neuer Bug auf: `verify_fp8_support_if_applicable()` ruft fälschlich `torch.cuda.get_device_capability()` statt der XPU-Variante auf → `AssertionError: Torch not compiled with CUDA enabled`.
- Stand des Issues: am 9.9.2026 als behoben geschlossen. Unsloth fragt den XPU-Speicher beim Import nicht mehr ab, sondern liest die Geräteeigenschaften erst nach einer `is_available`-Prüfung. Update mit `uv pip install --upgrade unsloth unsloth_zoo --force-reinstall --no-cache-dir`.
- Offen bleibt laut Maintainer ein ungeschützter Aufruf im Fused-Loss-Pfad, der erst beim Training auffallen kann. Tritt dort ein Fehler auf, das Issue wieder öffnen.

Relevant für dieses Setup, sobald tatsächlich mit Unsloth trainiert/inferiert wird (nicht nur Studio-GPU-Erkennung) — falls nach dem Fix aus diesem Dokument beim ersten Training ein Fehler rund um `mem_get_info` oder Triton auftaucht, ist das der bekannte Zusammenhang.

## Quellen

- [Intel Battlemage (BMG G21) ARC PRO 60 not detected on Ubuntu 26.04 · Issue #15827](https://github.com/ollama/ollama/issues/15827)
- [[Bug] Unsloth fails to import on Intel Arc B580 · Issue #3533](https://github.com/unslothai/unsloth/issues/3533)
