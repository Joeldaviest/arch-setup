#!/bin/bash
# Laptop profile only; run by setup.sh after configure-system.sh.

set -Eeuo pipefail
source "$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)/scripts/lib/common.sh"
source "$SETUP_ROOT/scripts/lib/limine.sh"

if pacman -Q thermald >/dev/null 2>&1; then
  note "Enabling thermald for Intel thermal management"
  sudo systemctl enable thermald.service
fi

note "Configuring lid handling: a docked lid is left to the clamshell helper"
sudo install -Dm755 "$SETUP_ROOT/laptop/system/lid-closed" /usr/local/bin/arch-setup-lid-closed
sudo install -Dm644 "$SETUP_ROOT/laptop/system/logind.conf" /etc/systemd/logind.conf.d/90-arch-setup.conf

note "Recording battery drain across sleep (view with: sleep-stats)"
sudo install -Dm755 "$SETUP_ROOT/laptop/system/sleep/sleep-stats" /usr/lib/systemd/system-sleep/arch-setup-sleep-stats
sudo install -Dm755 "$SETUP_ROOT/laptop/system/sleep/unmount-fuse" /usr/lib/systemd/system-sleep/arch-setup-unmount-fuse

# UPower owns the charge limit now (battery-limit); drop the earlier udev rule.
sudo rm -f /etc/udev/rules.d/90-arch-setup-battery-limit.rules
if "$SETUP_ROOT/laptop/dotfiles/laptop/.local/bin/battery-limit" on 2>/dev/null; then
  note "Battery charge limit on (75-80%); toggle with battery-limit or middle-click the battery"
else
  note "Battery charge limit unsupported here, or UPower refused (run battery-limit on from the desktop)"
fi

note "Enabling Wi-Fi power saving on battery"
sudo install -Dm755 "$SETUP_ROOT/laptop/system/wifi-powersave" /usr/local/bin/arch-setup-wifi-powersave
sudo install -Dm644 "$SETUP_ROOT/laptop/system/wifi-powersave.rules" /etc/udev/rules.d/90-arch-setup-wifi-powersave.rules
sudo udevadm control --reload
sudo /usr/local/bin/arch-setup-wifi-powersave auto

# Only wire PAM when a reader exists, so sudo never waits on a missing device.
# A lid gate skips the fingerprint step while the lid is shut (docked), where the
# reader cannot be reached. Adapted from omarchy (MIT): bin/omarchy-apply-fingerprint-pam
fprint_devices=$(LC_ALL=C fprintd-list "$USER" 2>&1 || true)
if grep -Eq 'found [1-9][0-9]* devices' <<<"$fprint_devices"; then
  note "Enabling fingerprint authentication for sudo and polkit"
  [[ -f /etc/pam.d/polkit-1 || ! -f /usr/lib/pam.d/polkit-1 ]] || sudo cp /usr/lib/pam.d/polkit-1 /etc/pam.d/polkit-1
  for pam_file in /etc/pam.d/sudo /etc/pam.d/polkit-1; do
    [[ -f $pam_file ]] || continue
    sudo grep -q pam_fprintd "$pam_file" || sudo sed -i '1i auth      sufficient pam_fprintd.so max-tries=1 timeout=10' "$pam_file"
    # success=1 skips exactly the pam_fprintd line that follows it.
    sudo grep -q arch-setup-lid-closed "$pam_file" ||
      sudo sed -i '/pam_fprintd\.so/i auth      [success=1 default=ignore] pam_exec.so quiet /usr/local/bin/arch-setup-lid-closed' "$pam_file"
  done
  # Suspend can wedge fprintd's device claim; restart it after resume and stop it quickly.
  sudo install -Dm755 "$SETUP_ROOT/laptop/system/sleep/fprintd-resume" /usr/lib/systemd/system-sleep/arch-setup-fprintd-resume
  printf '%s\n' '# Adapted from omarchy (MIT): a stale device handle can make fprintd ignore SIGTERM after resume.' \
    '[Service]' 'TimeoutStopSec=3s' | sudo install -Dm644 /dev/stdin /etc/systemd/system/fprintd.service.d/10-arch-setup-stop-timeout.conf
  sudo systemctl daemon-reload
  note "Enroll a finger with: fprintd-enroll"
else
  note "No fingerprint reader found; skipping fingerprint authentication"
fi

"$SETUP_ROOT/laptop/hibernation.sh"

# Model-specific fixes, keyed on the tags scripts/lib/hardware.sh detected.
[[ ${HARDWARE_SUMMARY:-} != *" Intel-CPU"* ]] || source "$SETUP_ROOT/laptop/models/intel.sh"
[[ ${HARDWARE_SUMMARY:-} != *" Framework"* ]] || source "$SETUP_ROOT/laptop/models/framework.sh"
[[ ${HARDWARE_SUMMARY:-} != *" Dell-XPS"* ]] || source "$SETUP_ROOT/laptop/models/dell-xps.sh"

# Kernel parameters added by the model fixes above (hibernation.sh rebuilds its own).
[[ $KERNEL_PARAMS_CHANGED == false ]] || rebuild_boot_images
note "Lid, sleep and kernel changes apply after a reboot"
