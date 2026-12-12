#!/bin/bash
# Intel laptops; sourced by scripts/configure-laptop.sh. Packages (thermald,
# intel-lpmd, media drivers) are selected by scripts/lib/hardware.sh.
# Adapted from omarchy (MIT): install/hardware/intel/{lpmd,fred}.sh

cpu_model=$(grep -m1 '^model[[:space:]]*:' /proc/cpuinfo 2>/dev/null | cut -d: -f2 | tr -d ' ')

if pacman -Q intel-lpmd >/dev/null 2>&1; then
  note "Enabling the Intel Low Power Mode Daemon"
  sudo systemctl enable intel_lpmd.service

  # Lunar Lake, Arrow Lake-H, Panther Lake and Wildcat Lake confine work to the
  # low-power cores while a freshly resumed system still looks idle; hold all
  # cores open for 25 s after wake.
  if [[ $cpu_model =~ ^(189|197|204|213)$ ]]; then
    sudo install -Dm755 "$SETUP_ROOT/laptop/system/sleep/intel-lpmd-wake-boost" \
      /usr/lib/systemd/system-sleep/arch-setup-intel-lpmd-wake-boost
  fi

  # Upstream ships Meteor Lake (model 170) disabled; point intel_lpmd at a
  # config that enables it. Passed with -c so package upgrades never overwrite it.
  if [[ $cpu_model == 170 ]]; then
    sudo install -Dm644 "$SETUP_ROOT/laptop/system/intel-lpmd-mtl.xml" /etc/intel_lpmd/arch-setup-mtl.xml
    printf '%s\n' '[Service]' 'ExecStart=' \
      'ExecStart=/usr/bin/intel_lpmd --systemd --dbus-enable -c /etc/intel_lpmd/arch-setup-mtl.xml' |
      sudo install -Dm644 /dev/stdin /etc/systemd/system/intel_lpmd.service.d/10-arch-setup-mtl.conf
    sudo systemctl daemon-reload
  fi
fi

# Flexible Return and Event Delivery on Panther Lake.
if [[ ${HARDWARE_SUMMARY:-} == *" Intel-Panther-Lake"* ]]; then
  ensure_kernel_params "fred=on"
fi
