#!/bin/bash
# Framework laptops; sourced by scripts/configure-laptop.sh. framework-system
# (framework_tool) and qmk-hid are installed by scripts/lib/hardware.sh.

if [[ $HARDWARE_SUMMARY == *" Framework-16"* ]]; then
  note "Framework 16: allowing qmk_hid keyboard access without sudo"
  sudo install -Dm644 "$SETUP_ROOT/laptop/system/framework16-qmk-hid.rules" /etc/udev/rules.d/50-framework16-qmk-hid.rules
  sudo udevadm control --reload
fi

if [[ $HARDWARE_SUMMARY == *" Framework-13-Intel-12th"* ]]; then
  # The sensor hub claims the brightness keys on 12th Gen boards; blacklisting
  # it restores them at the cost of the ambient light sensor.
  note "Framework 13 (12th Gen): blacklisting hid_sensor_hub so brightness keys work"
  printf '%s\n' '# Framework 13 12th Gen: brightness keys instead of the ambient light sensor' 'blacklist hid_sensor_hub' |
    sudo tee /etc/modprobe.d/arch-setup-framework.conf >/dev/null
fi

if [[ $HARDWARE_SUMMARY == *" Framework-13-AMD"* ]]; then
  # The default profile leaves the internal microphones out. WirePlumber
  # remembers the chosen profile. Needs a running PipeWire session.
  card=$(pactl list cards 2>/dev/null | grep -B20 'Family 17h/19h' | awk '/Name: / { print $2 }' | head -1 || true)
  if [[ -n $card ]] && pactl set-card-profile "$card" "HiFi (Mic1, Mic2, Speaker)" 2>/dev/null; then
    note "Framework 13 AMD: enabled the internal microphones"
  else
    note "Framework 13 AMD: log in to the desktop and re-run setup to enable the internal microphones"
  fi
fi
