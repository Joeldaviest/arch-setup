#!/bin/bash

declare HARDWARE_SUMMARY="generic"

installed_kernel_headers() {
  local kernel
  local found=false
  for kernel in linux linux-lts linux-zen linux-hardened; do
    if command_exists pacman && pacman -Q "$kernel" >/dev/null 2>&1; then
      printf '%s-headers\n' "$kernel"
      found=true
    fi
  done
  [[ $found == true ]] || printf '%s\n' linux-headers
}

add_installed_kernel_headers() {
  local headers
  while IFS= read -r headers; do
    [[ -n $headers ]] && HARDWARE_PACKAGES+=("$headers")
  done < <(installed_kernel_headers)
}

classify_hardware() {
  local pci=${ARCH_SETUP_TEST_PCI:-}
  local cpu_vendor=${ARCH_SETUP_TEST_CPU_VENDOR:-}
  local gpu_driver_selected=false
  if [[ -z $pci ]] && command_exists lspci; then
    pci=$(lspci -nn)
  fi
  if [[ -z $cpu_vendor && -r /proc/cpuinfo ]]; then
    cpu_vendor=$(sed -n 's/^vendor_id[[:space:]]*: //p' /proc/cpuinfo | head -1)
  fi

  case $cpu_vendor in
    AuthenticAMD)
      HARDWARE_PACKAGES+=(amd-ucode)
      HARDWARE_SUMMARY+=" AMD-CPU"
      ;;
    GenuineIntel)
      HARDWARE_PACKAGES+=(intel-ucode)
      HARDWARE_SUMMARY+=" Intel-CPU"
      ;;
  esac

  # xpadneo-dkms (home/aur.txt) and other DKMS modules need the running
  # kernels' headers even when no other DKMS hardware is found.
  add_installed_kernel_headers

  if grep -qiE '(VGA|Display).*AMD|AMD.*(VGA|Display)' <<<"$pci"; then
    HARDWARE_PACKAGES+=(mesa lib32-mesa vulkan-radeon lib32-vulkan-radeon)
    HARDWARE_SUMMARY+=" AMD-GPU"
    gpu_driver_selected=true
  fi

  local intel_gpu
  intel_gpu=$(grep -iE '(VGA|Display|3D).*Intel|Intel.*(VGA|Display|3D)' <<<"$pci" || true)
  if [[ -n $intel_gpu ]]; then
    HARDWARE_PACKAGES+=(vulkan-intel lib32-vulkan-intel)
    HARDWARE_SUMMARY+=" Intel-GPU"
    gpu_driver_selected=true
    # Video acceleration, adapted from omarchy (MIT): install/hardware/intel/video-acceleration.sh
    # HD/UHD/Iris/Xe/Arc and the newer "[Intel Graphics]" parts use the media
    # driver with oneVPL; GMA (2008 to ~2017) uses the older VA-API driver.
    if [[ ${intel_gpu,,} =~ (hd\ graphics|uhd\ graphics|xe|iris|arc|panther\ lake|\[intel\ graphics) ]]; then
      HARDWARE_PACKAGES+=(intel-media-driver libvpl vpl-gpu-rt)
    elif [[ ${intel_gpu,,} =~ gma ]]; then
      HARDWARE_PACKAGES+=(libva-intel-driver)
    fi
    if [[ ${intel_gpu,,} == *"panther lake"* ]]; then
      HARDWARE_SUMMARY+=" Intel-Panther-Lake"
    fi
  fi

  if grep -qi nvidia <<<"$pci"; then
    if grep -i nvidia <<<"$pci" | grep -qE 'GTX (9[0-9]{2}|10[0-9]{2})|GT 10[0-9]{2}|Quadro [PM][0-9]{3,4}|Quadro GV100|MX *[0-9]+|Titan (X|Xp|V)|Tesla V100'; then
      add_installed_kernel_headers
      HARDWARE_AUR_PACKAGES+=(nvidia-580xx-dkms nvidia-580xx-utils lib32-nvidia-580xx-utils)
      HARDWARE_SUMMARY+=" legacy-NVIDIA-GPU"
    else
      add_installed_kernel_headers
      HARDWARE_PACKAGES+=(nvidia-open-dkms nvidia-utils lib32-nvidia-utils libva-nvidia-driver)
      HARDWARE_SUMMARY+=" NVIDIA-GPU"
    fi
    gpu_driver_selected=true
  fi

  # Steam requires explicit 64-bit and 32-bit Vulkan providers. Without a
  # recognized physical GPU (for example in the headless VM), pacman otherwise
  # selects the first provider noninteractively, which is currently NVIDIA.
  if [[ $gpu_driver_selected == false ]]; then
    HARDWARE_PACKAGES+=(vulkan-swrast lib32-vulkan-swrast)
    HARDWARE_SUMMARY+=" software-Vulkan"
  fi

  if grep -qi 'Broadcom.*Network' <<<"$pci"; then
    HARDWARE_PACKAGES+=(broadcom-wl-dkms)
    add_installed_kernel_headers
    HARDWARE_SUMMARY+=" Broadcom-WiFi"
  fi

  if grep -qi '1f0a:6801\|YT6801' <<<"$pci"; then
    add_installed_kernel_headers
    HARDWARE_AUR_PACKAGES+=(yt6801-dkms)
    HARDWARE_SUMMARY+=" YT6801-Ethernet"
  fi

  local dmi_vendor dmi_product
  dmi_vendor=${ARCH_SETUP_TEST_DMI_VENDOR:-$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null)}
  dmi_product=${ARCH_SETUP_TEST_DMI_PRODUCT:-$(cat /sys/class/dmi/id/product_name /sys/class/dmi/id/product_version 2>/dev/null | tr '\n' ' ')}

  if [[ $dmi_vendor == "Framework" ]]; then
    HARDWARE_PACKAGES+=(framework-system)
    HARDWARE_AUR_PACKAGES+=(qmk-hid)
    HARDWARE_SUMMARY+=" Framework"
    case $dmi_product in
      *"Laptop 16"*) HARDWARE_SUMMARY+=" Framework-16" ;;
      *"12th Gen"*) HARDWARE_SUMMARY+=" Framework-13-Intel-12th" ;;
      *"AMD Ryzen 7040"* | *"AI 300"*) HARDWARE_SUMMARY+=" Framework-13-AMD" ;;
    esac
  fi

  # Model tags read by scripts/configure-laptop.sh and laptop/models/.
  if [[ $dmi_vendor == LENOVO && $dmi_product == *ThinkPad* ]]; then
    HARDWARE_SUMMARY+=" ThinkPad"
  fi
  if [[ $dmi_vendor == "Dell Inc." && $dmi_product == *XPS* ]]; then
    HARDWARE_SUMMARY+=" Dell-XPS"
  fi

  if has_system_battery; then
    HARDWARE_SUMMARY+=" laptop"
  fi

  if [[ ${SETUP_PROFILE:-desktop} == laptop && $cpu_vendor == GenuineIntel ]]; then
    # thermald refuses to run on ThinkPads that use Lenovo's DYTC lap mode.
    [[ -e /sys/devices/platform/thinkpad_acpi/dytc_lapmode ]] || HARDWARE_PACKAGES+=(thermald)
    # Intel Low Power Mode Daemon for hybrid CPUs (Alder Lake and newer); see laptop/models/intel.sh.
    # Adapted from omarchy (MIT): install/hardware/intel/lpmd.sh
    local cpu_model=${ARCH_SETUP_TEST_CPU_MODEL:-$(grep -m1 '^model[[:space:]]*:' /proc/cpuinfo 2>/dev/null | cut -d: -f2 | tr -d ' ')}
    if [[ $cpu_model =~ ^(151|154|170|172|181|183|186|189|191|197|204|213)$ ]]; then
      HARDWARE_PACKAGES+=(intel-lpmd)
    fi
  fi

  # Work machines skip home/ (Steam), so the multilib repository is never
  # enabled there and 32-bit graphics packages cannot be installed.
  local drop='^$'
  [[ ${SETUP_USAGE:-home} == work ]] && drop='^$|^lib32-'
  mapfile -t HARDWARE_PACKAGES < <(printf '%s\n' "${HARDWARE_PACKAGES[@]}" | grep -Ev "$drop" | sort -u)
  mapfile -t HARDWARE_AUR_PACKAGES < <(printf '%s\n' "${HARDWARE_AUR_PACKAGES[@]}" | grep -Ev "$drop" | sort -u)
  export HARDWARE_SUMMARY
}

print_hardware_summary() {
  note "Profile: ${SETUP_PROFILE:-desktop}, ${SETUP_USAGE:-home}"
  note "Detected hardware:$HARDWARE_SUMMARY"
  if ((${#HARDWARE_PACKAGES[@]})); then
    printf '  %s\n' "${HARDWARE_PACKAGES[@]}"
  fi
  if ((${#HARDWARE_AUR_PACKAGES[@]})); then
    printf '  AUR: %s\n' "${HARDWARE_AUR_PACKAGES[@]}"
  fi
}
