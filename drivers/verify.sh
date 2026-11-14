#!/bin/bash
# Prüft nach der Installation, ob die Intel Arc Pro B60 auf allen Stufen erreichbar ist:
# Kernel-Treiber, Gruppen, Render-Node, OpenCL, Level Zero, VA-API und optional PyTorch-XPU.
#
# Aufruf:  ./verify.sh [--python PFAD]
#   --python PFAD   Python-Interpreter mit installiertem PyTorch, z. B.
#                   ~/.unsloth/studio/unsloth_studio/bin/python
#
# Exit-Code: 0 = alle Prüfungen OK oder übersprungen, 1 = mindestens eine Prüfung FEHLT,
#            2 = falscher Aufruf.
#
# Ohne set -e: Die einzelnen Prüfungen dürfen fehlschlagen, das Skript läuft trotzdem bis zum Ende.
set -uo pipefail

usage() {
    sed -n '5,7p' "$0" | sed 's/^# \{0,1\}//'
}

TORCH_PYTHON=""
while (($# > 0)); do
    case "$1" in
        --python)
            if (($# < 2)); then
                echo "FEHLER: --python braucht einen Pfad zum Interpreter." >&2
                exit 2
            fi
            TORCH_PYTHON="$2"
            shift 2
            ;;
        -h | --help)
            usage
            exit 0
            ;;
        *)
            echo "FEHLER: Unbekannte Option '$1'." >&2
            usage >&2
            exit 2
            ;;
    esac
done

# --- Ausgabe --------------------------------------------------------------------------
if [ -t 1 ]; then
    C_OK=$'\e[32m' C_FAIL=$'\e[31m' C_SKIP=$'\e[33m' C_OFF=$'\e[0m'
else
    C_OK="" C_FAIL="" C_SKIP="" C_OFF=""
fi
FAILED=0

ok()   { printf '[%s OK  %s] %-22s %s\n' "$C_OK" "$C_OFF" "$1" "$2"; }
fail() { printf '[%sFEHLT%s] %-22s %s\n' "$C_FAIL" "$C_OFF" "$1" "$2"; FAILED=1; }
skip() { printf '[%s --  %s] %-22s %s\n' "$C_SKIP" "$C_OFF" "$1" "$2"; }
hint() { printf '        %-22s → %s\n' "" "$1"; }

has_lib() { ldconfig -p 2>/dev/null | grep -q "[[:space:]]$1[[:space:]]"; }

if ((EUID == 0)); then
    echo "Hinweis: Das Skript läuft als root. Gruppen und Zugriffsrechte gelten dann nicht für deinen Benutzer."
    echo
fi

# --- 1. Kernel-Treiber xe -------------------------------------------------------------
# Battlemage wird nur vom Treiber xe unterstützt, nicht von i915.
XE_PCI=""
OTHER_INTEL=""
for dev in /sys/bus/pci/devices/*; do
    [ "$(cat "$dev/vendor" 2>/dev/null)" = "0x8086" ] || continue
    [[ "$(cat "$dev/class" 2>/dev/null)" == 0x03* ]] || continue
    slot=$(basename "$dev")
    driver=""
    [ -e "$dev/driver" ] && driver=$(basename "$(readlink -f "$dev/driver")")
    if [ "$driver" = "xe" ]; then
        XE_PCI="$slot"
        break
    fi
    OTHER_INTEL+="${slot} (${driver:-kein Treiber}) "
done

gpu_name() {
    if command -v lspci >/dev/null; then
        lspci -s "$1" 2>/dev/null | sed 's/^[^:]*:[^:]*: //'
    fi
}

if [ -n "$XE_PCI" ]; then
    ok "Kernel-Treiber xe" "$XE_PCI $(gpu_name "$XE_PCI")"
elif [ -n "$OTHER_INTEL" ]; then
    fail "Kernel-Treiber xe" "Intel-GPU ohne xe: ${OTHER_INTEL% }"
    hint "Kernel prüfen (uname -r). Auf 24.04 den HWE-Kernel installieren, danach neu starten."
else
    fail "Kernel-Treiber xe" "keine Intel-GPU gefunden"
    hint "lspci -k | grep -A 3 -i 'vga\|display' zeigt alle Grafikkarten samt Treiber."
fi

# --- 2. Render-Node ---------------------------------------------------------------------
RENDER_NODE=""
if [ -n "$XE_PCI" ]; then
    for node in /sys/bus/pci/devices/"$XE_PCI"/drm/renderD*; do
        [ -e "$node" ] && RENDER_NODE="/dev/dri/$(basename "$node")" && break
    done
fi

if [ -z "$XE_PCI" ]; then
    skip "Render-Node" "übersprungen, keine GPU mit xe"
elif [ -z "$RENDER_NODE" ]; then
    fail "Render-Node" "keine renderD*-Datei für $XE_PCI"
elif [ -r "$RENDER_NODE" ] && [ -w "$RENDER_NODE" ]; then
    ok "Render-Node" "$RENDER_NODE les- und schreibbar"
else
    fail "Render-Node" "$RENDER_NODE ohne Lese-/Schreibrecht"
    hint "Gruppen prüfen (siehe unten) und neu anmelden."
fi

# --- 3. Gruppen render und video --------------------------------------------------------
USER_NAME=$(id -un)
active_groups=" $(id -nG) "
configured_groups=" $(id -nG "$USER_NAME") "
missing=()
relogin=()
for grp in render video; do
    if [[ "$active_groups" == *" $grp "* ]]; then
        continue
    elif [[ "$configured_groups" == *" $grp "* ]]; then
        relogin+=("$grp")
    else
        missing+=("$grp")
    fi
done

if ((${#missing[@]} > 0)); then
    fail "Gruppen render/video" "$USER_NAME fehlt in: ${missing[*]}"
    hint "sudo usermod -aG render,video $USER_NAME, danach neu anmelden."
elif ((${#relogin[@]} > 0)); then
    fail "Gruppen render/video" "eingetragen, aber in dieser Sitzung noch nicht aktiv: ${relogin[*]}"
    hint "Ab- und wieder anmelden oder neu starten."
else
    ok "Gruppen render/video" "$USER_NAME ist Mitglied"
fi

# --- 4. OpenCL (clinfo -l) ---------------------------------------------------------------
if ! command -v clinfo >/dev/null; then
    fail "OpenCL (clinfo)" "clinfo ist nicht installiert"
    hint "sudo apt install clinfo"
else
    # Nur die GPU-Plattform von Intel zählt. OneAPI bringt zusätzlich CPU-Plattformen mit.
    cl_device=$(clinfo -l 2>/dev/null | awk '
        /^Platform #/ { intel = ($0 ~ /Intel\(R\) OpenCL Graphics/) ; next }
        intel && /Device #/ { sub(/^.*Device #[0-9]+: /, ""); print; exit }')
    if [ -n "$cl_device" ]; then
        ok "OpenCL (clinfo)" "$cl_device"
    else
        fail "OpenCL (clinfo)" "keine Plattform 'Intel(R) OpenCL Graphics' mit Gerät"
        if ! dpkg-query -W -f='${Status}' intel-opencl-icd 2>/dev/null | grep -q 'install ok installed'; then
            hint "sudo apt install intel-opencl-icd"
        else
            hint "Gruppen und Render-Node prüfen, nach der Installation neu starten."
        fi
    fi
fi

# --- 5. Level Zero ----------------------------------------------------------------------
# libze_loader.so.1 kommt aus libze1, libze_intel_gpu.so.1 aus libze-intel-gpu1 (oder neo.sh).
# Ohne den Loader findet PyTorch die XPU nicht, auch wenn clinfo funktioniert.
ze_missing=()
has_lib libze_loader.so.1 || ze_missing+=("libze_loader.so.1 (Paket libze1)")
has_lib libze_intel_gpu.so.1 || ze_missing+=("libze_intel_gpu.so.1 (Paket libze-intel-gpu1)")

if ((${#ze_missing[@]} > 0)); then
    fail "Level Zero" "Bibliothek fehlt: ${ze_missing[*]}"
    hint "sudo apt install libze1 libze-intel-gpu1"
else
    # Das Gerät selbst fragt nur sycl-ls aus OneAPI ab. Ohne OneAPI prüft das Skript nur die Bibliotheken.
    SETVARS=/opt/intel/oneapi/setvars.sh
    if command -v sycl-ls >/dev/null; then
        sycl_out=$(timeout 60 sycl-ls 2>/dev/null)
    elif [ -r "$SETVARS" ]; then
        # shellcheck disable=SC2016 # $1 wird erst in der Unter-Shell expandiert
        sycl_out=$(timeout 60 bash -c '. "$1" >/dev/null 2>&1; sycl-ls' _ "$SETVARS" 2>/dev/null)
    else
        sycl_out="(kein OneAPI)"
    fi

    if [ "$sycl_out" = "(kein OneAPI)" ]; then
        ok "Level Zero" "Loader und GPU-Treiber vorhanden (Gerät ohne OneAPI nicht geprüft)"
    else
        ze_device=$(grep -m1 'level_zero:gpu' <<<"$sycl_out")
        if [ -n "$ze_device" ]; then
            ok "Level Zero" "${ze_device#*] }"
        else
            fail "Level Zero" "sycl-ls zeigt kein Gerät level_zero:gpu"
            hint "Ausgabe von sycl-ls prüfen. Gruppen und Render-Node müssen OK sein."
        fi
    fi
fi

# --- 6. VA-API (vainfo) ------------------------------------------------------------------
if ! command -v vainfo >/dev/null; then
    skip "VA-API (vainfo)" "vainfo ist nicht installiert"
    hint "sudo apt install vainfo"
elif [ -z "$RENDER_NODE" ]; then
    skip "VA-API (vainfo)" "übersprungen, kein Render-Node"
else
    va_out=$(vainfo --display drm --device "$RENDER_NODE" 2>&1)
    va_rc=$?
    va_driver=$(sed -n 's/.*Driver version: //p' <<<"$va_out" | head -n1)
    va_profiles=$(grep -c 'VAProfile' <<<"$va_out")
    if ((va_rc == 0)) && ((va_profiles > 0)); then
        ok "VA-API (vainfo)" "${va_driver:-Treiber unbekannt}, $va_profiles Profile"
    else
        fail "VA-API (vainfo)" "vainfo auf $RENDER_NODE fehlgeschlagen (Exit $va_rc)"
        hint "sudo apt install intel-media-va-driver-non-free"
    fi
fi

# --- 7. PyTorch-XPU (optional) -----------------------------------------------------------
if [ -z "$TORCH_PYTHON" ]; then
    skip "PyTorch-XPU" "nicht geprüft, Interpreter mit --python angeben"
elif [ ! -x "$TORCH_PYTHON" ]; then
    fail "PyTorch-XPU" "$TORCH_PYTHON ist nicht ausführbar"
else
    torch_out=$(timeout 120 "$TORCH_PYTHON" -c '
import torch
ok = hasattr(torch, "xpu") and torch.xpu.is_available()
print(torch.__version__)
print(ok)
print(torch.xpu.get_device_name(0) if ok else "")
' 2>/dev/null)
    torch_rc=$?
    torch_version=$(sed -n 1p <<<"$torch_out")
    torch_ok=$(sed -n 2p <<<"$torch_out")
    torch_device=$(sed -n 3p <<<"$torch_out")
    if ((torch_rc != 0)) || [ -z "$torch_version" ]; then
        fail "PyTorch-XPU" "import torch mit $TORCH_PYTHON fehlgeschlagen"
    elif [ "$torch_ok" = "True" ]; then
        ok "PyTorch-XPU" "torch $torch_version, $torch_device"
    else
        fail "PyTorch-XPU" "torch $torch_version, torch.xpu.is_available() ist False"
        if [[ "$torch_version" == *+cpu ]]; then
            hint "CPU-Build installiert, XPU-Build aus https://download.pytorch.org/whl/xpu verwenden."
        elif ! has_lib libze_loader.so.1; then
            hint "Level-Zero-Loader fehlt: sudo apt install libze1"
        fi
    fi
fi

echo
if ((FAILED)); then
    echo "Ergebnis: mindestens eine Prüfung ist fehlgeschlagen."
    exit 1
fi
echo "Ergebnis: alle Prüfungen bestanden."
