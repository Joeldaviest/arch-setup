#!/bin/bash
# Dell XPS; sourced by scripts/configure-laptop.sh.
# Wi-Fi 7 fix adapted from omarchy (MIT): install/hardware/intel/fix-wifi7-eht.sh
# Not automated: the XPS 14/16 haptic touchpad and IPU7 MIPI camera drivers are
# not packaged in the Arch repositories or the AUR.

# Intel BE200/BE211 (XPS 14/16, Panther Lake): iwlwifi's Wi-Fi 7 (EHT) receive
# path drops to the lowest rate. Wi-Fi 6 runs at full speed. Remove this file
# once a kernel fixes it.
pci=${ARCH_SETUP_TEST_PCI:-$(lspci -nn 2>/dev/null)}
if grep -qiE '8086:(e440|272b)' <<<"$pci"; then
  note "Dell XPS: disabling Wi-Fi 7 (EHT) on the Intel BE200/BE211 card"
  printf '%s\n' '# Dell XPS 14/16: broken iwlwifi EHT rate adaptation; remove once fixed upstream' 'options iwlwifi disable_11be=Y' |
    sudo tee /etc/modprobe.d/arch-setup-iwlwifi-eht.conf >/dev/null
fi

# XPS 13 (DX13260, 2026): its 2560x1600 panel renders the default text a touch
# large; nudge GTK text down by one point (12 -> 11).
# Adapted from omarchy (MIT): install/user/hardware/dell/xps13-text-scaling.sh
dmi_product=${ARCH_SETUP_TEST_DMI_PRODUCT:-$(cat /sys/class/dmi/id/product_name /sys/class/dmi/id/product_version 2>/dev/null | tr '\n' ' ')}
if [[ $dmi_product == *DX13260* ]]; then
  note "Dell XPS 13 (DX13260): reducing text scaling slightly"
  gsettings set org.gnome.desktop.interface text-scaling-factor 0.92 || true
fi
