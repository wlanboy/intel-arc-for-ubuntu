#!/bin/bash
set -euo pipefail

STEAM_DIR=/data/steam

sudo mkdir -p "$STEAM_DIR"
sudo chown -R "$USER:$USER" "$STEAM_DIR"

sudo apt-get update
sudo apt-get install -y flatpak steam-devices

flatpak remote-add --if-not-exists flathub https://flathub.org/repo/flathub.flatpakrepo
# Ist Steam schon installiert, meldet flatpak das nur und beendet sich mit 0.
flatpak install -y flathub com.valvesoftware.Steam

sudo flatpak override com.valvesoftware.Steam --filesystem="$STEAM_DIR"
# Entzieht den Zugriff auf den spezifischen Pfad wieder
#sudo flatpak override com.valvesoftware.Steam --nofilesystem=/data/steam
