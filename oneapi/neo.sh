#!/bin/bash
# Installiert Intel Compute-Runtime (NEO) und Graphics Compiler (IGC) direkt von GitHub.
# Versionen und Installationsschritte: https://github.com/intel/compute-runtime/releases
set -euo pipefail

# --- Versionen (bei einem neuen Release hier anpassen) ---------------------------------
NEO_VERSION=26.05.37020.3
GMM_VERSION=22.9.0
IGC_VERSION=2.28.4
IGC_BUILD=20760
# Die Prüfsummendatei heißt nach der Kalenderwoche im Release-Namen (26.05 -> ww05.sum).
NEO_SUMFILE="ww$(cut -d. -f2 <<<"$NEO_VERSION").sum"

# Das IGC-Release enthält keine Prüfsummendatei. Die Werte stammen aus den Asset-Digests
# von GitHub (Release-Seite oder: gh api repos/intel/intel-graphics-compiler/releases/tags/v<VERSION>).
IGC_CORE_SHA256=3eea502b74ca57d6050e259838a91f5384805b5bb73c9fcecc055c6f8d32389f
IGC_OPENCL_SHA256=9fae8175c95def354534e6d322dd1b2661eb92dec96916f50ee1f5d31c7a4f65
# ---------------------------------------------------------------------------------------

NEO_URL="https://github.com/intel/compute-runtime/releases/download/${NEO_VERSION}"
IGC_URL="https://github.com/intel/intel-graphics-compiler/releases/download/v${IGC_VERSION}"

IGC_CORE_DEB="intel-igc-core-2_${IGC_VERSION}+${IGC_BUILD}_amd64.deb"
IGC_OPENCL_DEB="intel-igc-opencl-2_${IGC_VERSION}+${IGC_BUILD}_amd64.deb"
NEO_DEBS=(
  "intel-ocloc_${NEO_VERSION}-0_amd64.deb"
  "intel-opencl-icd_${NEO_VERSION}-0_amd64.deb"
  "libigdgmm12_${GMM_VERSION}_amd64.deb"
  "libze-intel-gpu1_${NEO_VERSION}-0_amd64.deb"
)

# curl wird für die Downloads gebraucht (auf Minimal-Installationen nicht immer vorhanden)
command -v curl >/dev/null || sudo apt-get install -y curl

WORKDIR=$(mktemp -d)
trap 'rm -rf "$WORKDIR"' EXIT
cd "$WORKDIR"

# --- Download -------------------------------------------------------------------------
curl -fsSLO "${IGC_URL}/${IGC_CORE_DEB}"
curl -fsSLO "${IGC_URL}/${IGC_OPENCL_DEB}"
for deb in "${NEO_DEBS[@]}"; do
  curl -fsSLO "${NEO_URL}/${deb}"
done
curl -fsSLO "${NEO_URL}/${NEO_SUMFILE}"

# --- Prüfsummen -----------------------------------------------------------------------
# Liste nur mit den Paketen, die installiert werden. Fehlt ein Paket in der Summendatei
# von Intel, bricht das Skript ab, statt die Prüfung stillschweigend zu überspringen.
{
  echo "${IGC_CORE_SHA256}  ${IGC_CORE_DEB}"
  echo "${IGC_OPENCL_SHA256}  ${IGC_OPENCL_DEB}"
  for deb in "${NEO_DEBS[@]}"; do
    # Intel trennt Hash und Dateiname mit einem Leerzeichen, sha256sum erwartet zwei.
    line=$(awk -v f="$deb" '$2 == f { print $1 "  " $2 }' "$NEO_SUMFILE")
    if [[ -z "$line" ]]; then
      echo "Keine Prüfsumme für ${deb} in ${NEO_SUMFILE}" >&2
      exit 1
    fi
    echo "$line"
  done
} > checksums.sha256
sha256sum --check --strict checksums.sha256

# --- Installation ---------------------------------------------------------------------
sudo apt-get install -y ocl-icd-libopencl1

# Alte Pakete aus dem Repository entfernen, aber nur die, die tatsächlich installiert sind.
# apt-get remove bricht sonst bei Paketnamen ab, die es in den Quellen nicht gibt.
OLD_PACKAGES=(
  intel-opencl-icd intel-level-zero-gpu level-zero
  intel-igc-core intel-igc-opencl
  libigdgmm12
)
installed=()
for pkg in "${OLD_PACKAGES[@]}"; do
  if dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q 'install ok installed'; then
    installed+=("$pkg")
  fi
done
if ((${#installed[@]} > 0)); then
  sudo apt-get remove -y "${installed[@]}"
fi

sudo dpkg -i ./*.deb
