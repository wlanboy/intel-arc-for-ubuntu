#!/bin/bash
set -euo pipefail

# Release-Tag für den Build aus dem Quellcode (https://github.com/Syllo/nvtop/releases)
NVTOP_VERSION="3.4.0"

UBUNTU_CODENAME=$(. /etc/os-release 2>/dev/null && echo "${UBUNTU_CODENAME:-${VERSION_CODENAME:-}}" || true)

# nvtop kann den xe-Treiber der B60 erst ab 3.2.0 auslesen. Ubuntu 26.04 liefert 3.2.0,
# Ubuntu 24.04 nur 3.0.2. Auf 24.04 wird deshalb aus dem Quellcode gebaut.
# NVTOP_FROM_SOURCE=1 erzwingt den Build auch auf neueren Versionen.
if [ "$UBUNTU_CODENAME" != "noble" ] && [ "${NVTOP_FROM_SOURCE:-0}" != "1" ]; then
    sudo apt-get update
    sudo apt-get install -y nvtop
    exit 0
fi

sudo apt-get install -y \
    git \
    cmake \
    libncurses5-dev \
    libncursesw5-dev \
    libdrm-dev \
    libsystemd-dev \
    pkg-config

SRC_DIR="nvtop-${NVTOP_VERSION}"
if [ ! -d "$SRC_DIR/.git" ]; then
    git clone --branch "$NVTOP_VERSION" --depth 1 https://github.com/Syllo/nvtop.git "$SRC_DIR"
fi

cmake -S "$SRC_DIR" -B "$SRC_DIR/build" -DENABLE_INTEL=ON -DENABLE_NVIDIA=OFF -DENABLE_AMDGPU=OFF
cmake --build "$SRC_DIR/build" -j"$(nproc)"
sudo cmake --install "$SRC_DIR/build"
