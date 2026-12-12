#!/bin/bash
# Home use only (./setup.sh --usage home); run by setup.sh after configure-user.sh.

set -Eeuo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/scripts/lib/common.sh"

note "Loading the xpadneo Xbox controller driver at boot"
sudo install -Dm644 "$SETUP_ROOT/system/xpadneo.conf" /etc/modules-load.d/xpadneo.conf

note "Starting Navidrome"
mkdir -p "$HOME/.local/share/navidrome" "$HOME/Music"
install -Dm644 "$SETUP_ROOT/docker/navidrome/docker-compose.yaml" "$HOME/.local/share/navidrome/docker-compose.yaml"
sudo -E docker compose -f "$HOME/.local/share/navidrome/docker-compose.yaml" up -d

app_dir="$HOME/.local/share/applications"

note "Installing Navidrome launcher"
navidrome_icon="$app_dir/icons/Navidrome.png"
install -Dm644 "$SETUP_ROOT/assets/icons/Navidrome.png" "$navidrome_icon"
{
  printf '%s\n' '[Desktop Entry]' 'Version=1.0' 'Type=Application' 'Name=Navidrome' 'Comment=Navidrome'
  printf '%s\n' 'Exec=firefox --new-tab http://127.0.0.1:4533/' "Icon=$navidrome_icon"
  printf '%s\n' 'Terminal=false' 'Categories=AudioVideo;Audio;Network;' 'StartupNotify=true'
} >"$app_dir/firefox-navidrome.desktop"
chmod 0755 "$app_dir/firefox-navidrome.desktop"

update-desktop-database "$app_dir"
