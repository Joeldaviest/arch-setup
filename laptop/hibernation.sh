#!/bin/bash
# Laptop profile: hibernate to a Btrfs swapfile; a lid closed on battery and
# the battery idle timeout then suspend-then-hibernate. Run by
# scripts/configure-laptop.sh; safe to repeat.
# Adapted from omarchy (MIT): bin/omarchy-hibernation-setup
# ponytail: the swapfile keeps its first size if RAM changes later; swapoff and
# delete /swap/swapfile, then re-run setup to resize.

set -Eeuo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/scripts/lib/common.sh"
source "$SETUP_ROOT/scripts/lib/limine.sh"

swap_dir=/swap
swap_file=$swap_dir/swapfile
choice_file="${XDG_STATE_HOME:-$HOME/.local/state}/arch-setup/hibernation"

if [[ $(findmnt -nro FSTYPE /) != btrfs ]]; then
  note "Hibernation skipped: root is not Btrfs"
  exit 0
fi
# The kernel drops "disk" whenever it would refuse: lockdown, nohibernate, ...
if ! grep -qw disk /sys/power/state 2>/dev/null; then
  note "Hibernation skipped: the kernel does not allow it (Secure Boot lockdown?)"
  exit 0
fi

mem_kib=$(awk '/^MemTotal:/ { print $2 }' /proc/meminfo)
mem_gib=$(((mem_kib + 1024 * 1024 - 1) / 1024 / 1024))

if ! sudo test -f "$swap_file"; then
  choice=""
  [[ -r $choice_file ]] && read -r choice <"$choice_file"
  if [[ -z $choice && -t 0 ]]; then
    read -rp "Use $mem_gib GiB on boot drive to make hibernation available? [y/N] " answer
    [[ ${answer,,} == y || ${answer,,} == yes ]] && choice=yes || choice=no
    mkdir -p "$(dirname "$choice_file")"
    printf '%s\n' "$choice" >"$choice_file"
  fi
  if [[ $choice != yes ]]; then
    note "Hibernation not set up (answer saved in $choice_file; delete it to be asked again)"
    exit 0
  fi

  free_kib=$(df --output=avail -k / | tail -1 | tr -d ' ')
  if ((free_kib < mem_kib + 10 * 1024 * 1024)); then
    note "Hibernation skipped: needs $((mem_gib + 10)) GiB free on /"
    exit 0
  fi
  note "Creating a $mem_gib GiB swapfile for hibernation"
  # A nested subvolume keeps the swapfile out of snapshots of the root subvolume.
  sudo btrfs subvolume show "$swap_dir" >/dev/null 2>&1 || sudo btrfs subvolume create "$swap_dir"
  sudo chattr +C "$swap_dir"
  sudo btrfs filesystem mkswapfile --size "${mem_kib}k" "$swap_file"
fi

if ! grep -qE "^[[:space:]]*$swap_file[[:space:]]" /etc/fstab; then
  sudo cp -a /etc/fstab "/etc/fstab.arch-setup.$(date +%Y%m%d%H%M%S).bak"
  printf '\n# Btrfs swapfile for hibernation; zram (priority 100) stays the working swap\n%s none swap defaults,pri=0 0 0\n' "$swap_file" |
    sudo tee -a /etc/fstab >/dev/null
fi
swapon --show=NAME --noheadings | grep -qxF "$swap_file" || sudo swapon -p 0 "$swap_file"

# A LUKS root resumes from its mapper device; otherwise name it by UUID.
root_source=$(findmnt -nro SOURCE / | sed 's/\[.*\]//')
if [[ $root_source == /dev/mapper/* ]]; then
  resume_device=$root_source
else
  resume_device="UUID=$(findmnt -nro UUID /)"
fi
resume_offset=$(sudo btrfs inspect-internal map-swapfile -r "$swap_file")
[[ $resume_device != "UUID=" && $resume_offset =~ ^[0-9]+$ ]] || die "Could not determine resume parameters for $swap_file"

params="resume=$resume_device resume_offset=$resume_offset"
# s2idle laptops need the ACPI RTC alarm so suspend-then-hibernate wakes up to
# hibernate instead of draining the battery while suspended.
grep -q '\[s2idle\]' /sys/power/mem_sleep 2>/dev/null && params+=" rtc_cmos.use_acpi_alarm=1"
ensure_kernel_params "$params"

# A systemd initramfs resumes on its own; the busybox one needs the resume hook.
if ! grep -qE '^HOOKS=.*\b(systemd|resume)\b' /etc/mkinitcpio.conf && [[ ! -f /etc/mkinitcpio.conf.d/arch-setup-resume.conf ]]; then
  note "Adding the resume hook to the initramfs"
  printf 'HOOKS+=(resume)\n' | sudo install -Dm644 /dev/stdin /etc/mkinitcpio.conf.d/arch-setup-resume.conf
  KERNEL_PARAMS_CHANGED=true
fi
[[ $KERNEL_PARAMS_CHANGED == false ]] || rebuild_boot_images

sudo install -Dm755 "$SETUP_ROOT/laptop/system/sleep/keyboard-backlight" /usr/lib/systemd/system-sleep/arch-setup-keyboard-backlight
sudo install -Dm644 "$SETUP_ROOT/laptop/system/sleep.conf" /etc/systemd/sleep.conf.d/90-arch-setup.conf
sudo install -Dm644 "$SETUP_ROOT/laptop/system/logind-hibernate.conf" /etc/systemd/logind.conf.d/91-arch-setup-hibernate.conf
note "Hibernation ready after a reboot ($params)"
