#!/bin/bash
set -euo pipefail

# curl wird für die Downloads gebraucht (auf Minimal-Installationen nicht immer vorhanden)
command -v curl >/dev/null || sudo apt install -y curl

# Ubuntu-Codename ermitteln
UBUNTU_CODENAME=$(. /etc/os-release 2>/dev/null && echo "${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}" || true)
if [ -z "$UBUNTU_CODENAME" ]; then
    UBUNTU_CODENAME=$(lsb_release -cs 2>/dev/null || true)
fi
if [ -z "$UBUNTU_CODENAME" ]; then
    echo "FEHLER: Ubuntu-Version konnte nicht ermittelt werden." >&2
    exit 1
fi

echo "Erkannte Ubuntu-Version: $UBUNTU_CODENAME"

# 1. Alte/fehlerhafte Repositories entfernen
#    intel-gpu-resolute.list kann aus früheren Läufen noch auf den Noble-Stack zeigen.
sudo rm -f /etc/apt/sources.list.d/intel-graphics.list
sudo rm -f /etc/apt/sources.list.d/intel-gpu-noble.list
sudo rm -f /etc/apt/sources.list.d/intel-gpu-resolute.list
sudo rm -f /etc/apt/sources.list.d/intel-gpu-resolute-raccoon.list  # Altlast: früher falscher Codename

# 2. Paketquelle für die GPU-Treiber festlegen
#    noble:    Intel-Repository.
#    resolute: Pakete aus dem Ubuntu-Archiv (universe/multiverse). Das Intel-Repository nur dann,
#              wenn Intel einen eigenen Stack für resolute anbietet. Pakete für 24.04 werden auf
#              26.04 nicht eingebunden.
INTEL_REPO_BASE="https://repositories.intel.com/gpu/ubuntu"

case "$UBUNTU_CODENAME" in
    noble)
        REPO_CODENAME="noble"
        ;;
    resolute)
        CHECK_URL="${INTEL_REPO_BASE}/dists/resolute/unified/binary-amd64/Packages"
        HTTP_CODE=$(curl -s -o /dev/null -w "%{http_code}" "$CHECK_URL" 2>/dev/null || echo "000")
        if [ "$HTTP_CODE" = "200" ]; then
            echo "Intel-Repository für resolute gefunden – verwende Intel-Stack."
            REPO_CODENAME="resolute"
        else
            echo "Kein Intel-Repository für resolute (HTTP $HTTP_CODE) – verwende Pakete aus dem Ubuntu-Archiv."
            REPO_CODENAME=""
        fi
        ;;
    *)
        echo "FEHLER: Ubuntu-Version '$UBUNTU_CODENAME' wird nicht unterstützt (nur noble und resolute)." >&2
        exit 1
        ;;
esac

# 3. Intel GPU Repository einrichten (nur wenn eines verwendet wird)
if [ -n "$REPO_CODENAME" ]; then
    sudo mkdir -p /usr/share/keyrings
    curl -fsSL https://repositories.intel.com/gpu/intel-graphics.key | \
        sudo gpg --dearmor --yes --output /usr/share/keyrings/intel-graphics.gpg
    sudo chmod 644 /usr/share/keyrings/intel-graphics.gpg

    echo "deb [arch=amd64,i386 signed-by=/usr/share/keyrings/intel-graphics.gpg] ${INTEL_REPO_BASE} ${REPO_CODENAME} unified" | \
        sudo tee "/etc/apt/sources.list.d/intel-gpu-${REPO_CODENAME}.list"
fi

# 4. OneAPI Repository hinzufügen
curl -fsSL https://apt.repos.intel.com/intel-gpg-keys/GPG-PUB-KEY-INTEL-SW-PRODUCTS.PUB | \
    gpg --dearmor | sudo tee /usr/share/keyrings/oneapi-archive-keyring.gpg > /dev/null
echo "deb [signed-by=/usr/share/keyrings/oneapi-archive-keyring.gpg] https://apt.repos.intel.com/oneapi all main" | \
    sudo tee /etc/apt/sources.list.d/oneAPI.list

# 5. System-Update
sudo apt update

# 6. Installation der Treiber-Komponenten
sudo apt install -y \
    intel-opencl-icd \
    libze-intel-gpu1 \
    libze1 \
    intel-media-va-driver-non-free \
    libigdgmm12 \
    clinfo \
    intel-gpu-tools \
    mesa-utils

# 7. Installation der OneAPI Entwicklungstools (optional, für KI/ML/SYCL)
sudo apt install -y intel-oneapi-compiler-dpcpp-cpp intel-oneapi-mkl

# 8. Benutzer zur Gruppe 'render' hinzufügen (Wichtig für Zugriff ohne sudo)
sudo usermod -aG render "$USER"
sudo usermod -aG video "$USER"

echo "-----------------------------------------------------------"
echo "Installation abgeschlossen!"
echo "  Ubuntu:    $UBUNTU_CODENAME"
echo "  Intel-Repo: ${REPO_CODENAME:-keins (Ubuntu-Archiv)}"
echo "WICHTIG: Starte deinen PC neu, damit alle Änderungen greifen."
echo "Nach dem Neustart prüft drivers/verify.sh alle Stufen der Installation."
echo "-----------------------------------------------------------"
#source /opt/intel/oneapi/setvars.sh
#sycl-ls
