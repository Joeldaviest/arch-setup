#!/bin/bash

set -Eeuo pipefail

root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
profile=${ARCH_SETUP_VM_PROFILE:-desktop}
machine_use=${ARCH_SETUP_VM_USAGE:-home}

fail() {
  printf 'Guest assertion failed: %s\n' "$*" >&2
  exit 1
}

read_manifest() {
  sed -E 's/[[:space:]]+#.*$//' "$1" | sed -E '/^[[:space:]]*(#|$)/d'
}

[[ -f /etc/arch-release ]] || fail 'guest is not Arch Linux'

manifests=(packages/official packages/aur-preinstall packages/aur)
[[ $machine_use == home ]] && manifests+=(home/packages home/multilib home/aur)
[[ $profile == laptop ]] && manifests+=(laptop/packages)
for manifest in "${manifests[@]}"; do
  while IFS= read -r package; do
    pacman -Q "$package" >/dev/null 2>&1 || fail "package is not installed: $package"
  done < <(read_manifest "$root/$manifest.txt")
done

while IFS= read -r package; do
  if pacman -Q "$package" >/dev/null 2>&1; then
    fail "obsolete managed package is still installed: $package"
  fi
done < <(read_manifest "$root/packages/obsolete.txt")

pci=$(lspci -nn)
if ! grep -qiE '(VGA|Display).*(AMD|Intel|NVIDIA)|(AMD|Intel|NVIDIA).*(VGA|Display)' <<<"$pci"; then
  pacman -Q vulkan-swrast >/dev/null 2>&1 || fail 'software Vulkan provider is missing for the virtual GPU'
  if [[ $machine_use == home ]]; then
    pacman -Q lib32-vulkan-swrast >/dev/null 2>&1 || fail '32-bit software Vulkan provider is missing for the virtual GPU'
  fi
  if pacman -Q nvidia-utils >/dev/null 2>&1; then
    fail 'NVIDIA Vulkan provider was selected for a non-NVIDIA virtual GPU'
  fi
fi

kernel_release=$(uname -r)
[[ -e /usr/lib/modules/$kernel_release/build ]] || fail "kernel headers are missing for $kernel_release"
if [[ $machine_use == home ]]; then
  find "/usr/lib/modules/$kernel_release" -type f -name 'hid-xpadneo.ko*' -print -quit | grep -q . || \
    fail "xpadneo DKMS module was not built for $kernel_release"
fi

enabled_services=(
  systemd-networkd.service systemd-resolved.service iwd.service bluetooth.service
  cups.service cups-browsed.service avahi-daemon.service ufw.service docker.socket
  power-profiles-daemon.service scx-lavd-balanced.service sddm.service
)
for service in "${enabled_services[@]}"; do
  systemctl is-enabled --quiet "$service" || fail "service is not enabled: $service"
done

systemctl is-active --quiet systemd-networkd.service || fail 'systemd-networkd is not active'
systemctl is-active --quiet systemd-resolved.service || fail 'systemd-resolved is not active'
if systemctl is-enabled --quiet systemd-networkd-wait-online.service; then
  fail 'systemd-networkd wait-online service should not delay desktop boot'
fi

[[ -f /etc/systemd/network/20-wired.network ]] || fail 'wired networkd configuration is missing'
grep -qF 'Name=en* eth*' /etc/systemd/network/20-wired.network || fail 'wired interface match is incorrect'
grep -qF 'DHCP=yes' /etc/systemd/network/20-wired.network || fail 'wired DHCP is not enabled'

wired_interface=$(ip -o link show | awk -F': ' '$2 ~ /^(en|eth)/ {print $2; exit}')
[[ -n $wired_interface ]] || fail 'no wired interface was found'
networkctl status "$wired_interface" | grep -q 'State:.*routable' || fail "$wired_interface is not routable"
ip -4 route show default | grep -q "dev $wired_interface" || fail 'wired interface does not provide the IPv4 default route'

[[ -L /etc/resolv.conf ]] || fail '/etc/resolv.conf is not a symlink'
[[ $(readlink -f /etc/resolv.conf) == /run/systemd/resolve/stub-resolv.conf ]] || fail '/etc/resolv.conf does not use systemd-resolved'
getent hosts archlinux.org >/dev/null || fail 'host DNS resolution failed'

sudo ufw status | grep -q '^Status: active' || fail 'UFW is not active'
sudo docker run --rm alpine:latest nslookup archlinux.org >/dev/null || fail 'Docker DNS resolution failed'

[[ -f /usr/share/wayland-sessions/arch-setup.desktop ]] || fail 'Hyprland session entry is missing'
[[ -L $HOME/.zshrc ]] || fail '.zshrc is not managed by Stow'
[[ -L $HOME/.config/hypr/hyprland.lua ]] || fail 'Hyprland configuration is not managed by Stow'

wallpaper_dir="$HOME/.config/wallpapers"
[[ -d $wallpaper_dir ]] || fail 'local wallpaper directory is missing'
[[ -L $wallpaper_dir/current ]] || fail 'active background is not a symlink'
background=$(readlink -f "$wallpaper_dir/current")
[[ $background == "$(readlink -f "$wallpaper_dir")/"* && -f $background ]] || fail 'active background does not point to a local wallpaper'

[[ $(<"$HOME/.local/state/arch-setup/profile") == "$profile" ]] || fail "saved profile is not $profile"
[[ $(<"$HOME/.local/state/arch-setup/usage") == "$machine_use" ]] || fail "saved usage is not $machine_use"

if [[ $machine_use == work ]]; then
  for package in steam lutris wine-staging transmission-gtk jdownloader2 xpadneo-dkms; do
    if pacman -Q "$package" >/dev/null 2>&1; then
      fail "work machine installed home package: $package"
    fi
  done
  if pacman-conf --repo-list | grep -qx multilib; then
    fail 'work machine enabled the multilib repository'
  fi
  [[ ! -e $HOME/.config/hypr/home.lua ]] || fail 'work machine linked home dotfiles'
  [[ ! -e /etc/modules-load.d/xpadneo.conf ]] || fail 'work machine loads xpadneo'
else
  [[ -L $HOME/.config/hypr/home.lua ]] || fail 'home dotfiles are not linked'
  [[ -L $HOME/.config/MangoHud/MangoHud.conf ]] || fail 'MangoHud config is not linked'
fi

if [[ $profile == laptop ]]; then
  # The fake battery from test_power (see tests/vm.sh) has no scope attribute,
  # like a real ACPI battery.
  fake=/sys/module/test_power/parameters
  [[ -d /sys/class/power_supply/test_battery ]] || fail 'test_power fake battery is missing'
  [[ -L $HOME/.config/hypr/laptop.lua ]] || fail 'laptop dotfiles are not linked'
  for helper in clamshell battery-monitor battery-limit sleep-stats; do
    [[ -x $HOME/.local/bin/$helper ]] || fail "laptop helper is missing: $helper"
  done
  for file in /etc/systemd/logind.conf.d/90-arch-setup.conf /usr/local/bin/arch-setup-lid-closed \
    /usr/local/bin/arch-setup-wifi-powersave /etc/udev/rules.d/90-arch-setup-wifi-powersave.rules \
    /usr/lib/systemd/system-sleep/arch-setup-sleep-stats /usr/lib/systemd/system-sleep/arch-setup-unmount-fuse; do
    [[ -e $file ]] || fail "laptop system file is missing: $file"
  done
  [[ $(systemd-analyze cat-config systemd/logind.conf | grep '^HandleLidSwitchExternalPower=' | tail -1) == 'HandleLidSwitchExternalPower=ignore' ]] ||
    fail 'logind does not leave a docked lid on AC to the clamshell helper'
  if /usr/local/bin/arch-setup-lid-closed; then
    fail 'lid-closed reports a closed lid on a VM without a lid'
  fi
  sudo /usr/local/bin/arch-setup-wifi-powersave auto || fail 'wifi-powersave failed'

  # Unplug the fake charger and drain the fake battery, then check the idle
  # policy and the low-battery warning against the real sysfs layout.
  mock=$(mktemp -d)
  trap 'rm -rf "$mock"; echo on | sudo tee "$fake/ac_online" >/dev/null; echo charging | sudo tee "$fake/battery_status" >/dev/null; echo 50 | sudo tee "$fake/battery_capacity" >/dev/null' EXIT
  printf '%s\n' '#!/bin/bash' 'printf "%s\n" "$*" >>"$MOCK_LOG"' >"$mock/systemctl"
  cp "$mock/systemctl" "$mock/notify-send"
  chmod +x "$mock/systemctl" "$mock/notify-send"
  echo off | sudo tee "$fake/ac_online" "$fake/usb_online" >/dev/null
  echo discharging | sudo tee "$fake/battery_status" >/dev/null
  echo 5 | sudo tee "$fake/battery_capacity" >/dev/null
  MOCK_LOG="$mock/log" PATH="$mock:$PATH" "$HOME/.local/bin/desktop-power" idle-suspend
  grep -qx suspend-then-hibernate "$mock/log" || fail 'idle policy did not suspend the unplugged laptop'
  MOCK_LOG="$mock/log" PATH="$mock:$PATH" ARCH_SETUP_BATTERY_STATE_DIR="$mock/state" "$HOME/.local/bin/battery-monitor" --once
  grep -qF 'Time to recharge!' "$mock/log" || fail 'battery-monitor did not warn at 5%'

  if [[ $(findmnt -nro FSTYPE /) == btrfs ]] && grep -qw disk /sys/power/state; then
    swapon --show=NAME --noheadings | grep -qxF /swap/swapfile || fail 'hibernation swapfile is not active'
    grep -qE '^/swap/swapfile[[:space:]]' /etc/fstab || fail 'hibernation swapfile is not in fstab'
    [[ -f /etc/systemd/logind.conf.d/91-arch-setup-hibernate.conf ]] || fail 'lid suspend-then-hibernate is not configured'
    [[ -f /etc/systemd/sleep.conf.d/90-arch-setup.conf ]] || fail 'HibernateDelaySec is not configured'
  else
    echo 'Note: hibernation not checked (root is not Btrfs or the kernel refuses hibernation)'
  fi
fi

if systemctl --failed --no-legend --plain | grep -q .; then
  systemctl --failed --no-legend --plain >&2
  fail 'systemd has failed units'
fi

echo 'Guest assertions passed'
