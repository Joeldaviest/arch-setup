#!/bin/bash

declare -a HARDWARE_PACKAGES=()
declare -a HARDWARE_AUR_PACKAGES=()

laptop_packages() {
  if [[ ${SETUP_PROFILE:-desktop} == laptop ]]; then
    read_manifest "$SETUP_ROOT/laptop/packages.txt"
  fi
}

# home_manifest packages|multilib|aur: home-use packages, skipped on work machines.
home_manifest() {
  if [[ ${SETUP_USAGE:-home} == home ]]; then
    read_manifest "$SETUP_ROOT/home/$1.txt"
  fi
}

check_package_manifests() {
  local manifest package
  for manifest in packages/official packages/aur-preinstall packages/aur packages/obsolete \
    laptop/packages home/packages home/multilib home/aur; do
    while IFS= read -r package; do
      [[ $package =~ ^[a-zA-Z0-9@._+-]+$ ]] || die "Invalid $manifest package name: $package"
    done < <(read_manifest "$SETUP_ROOT/$manifest.txt")
  done

  if command_exists pacman; then
    while IFS= read -r package; do
      pacman -Si "$package" >/dev/null 2>&1 || die "Official package is unavailable: $package"
    done < <(cat <(read_manifest "$SETUP_ROOT/packages/official.txt") \
      <(read_manifest "$SETUP_ROOT/laptop/packages.txt") <(read_manifest "$SETUP_ROOT/home/packages.txt"))

    if pacman-conf --repo-list | grep -qx multilib; then
      while IFS= read -r package; do
        pacman -Si "$package" >/dev/null 2>&1 || die "Multilib package is unavailable: $package"
      done < <(read_manifest "$SETUP_ROOT/home/multilib.txt")
    else
      note "multilib is disabled; its package resolution will be verified by pacman after setup enables it"
    fi
  else
    note "pacman unavailable; official package resolution deferred to Arch"
  fi

  if [[ -f /etc/arch-release ]] && command_exists curl; then
    for manifest in packages/aur-preinstall packages/aur home/aur; do
      while IFS= read -r package; do
        local count
        count=$(curl -fsSLG 'https://aur.archlinux.org/rpc/v5/info' --data-urlencode "arg[]=$package" | sed -n 's/.*"resultcount":\([0-9]*\).*/\1/p')
        [[ $count == "1" ]] || die "AUR package is unavailable: $package"
      done < <(read_manifest "$SETUP_ROOT/$manifest.txt")
    done
  else
    note "AUR resolution deferred to an Arch host with curl"
  fi
}

bootstrap_yay() {
  command_exists yay && return
  note "Bootstrapping yay-bin from the AUR"
  local build_dir
  build_dir=$(mktemp -d)
  git clone https://aur.archlinux.org/yay-bin.git "$build_dir/yay-bin"
  (cd "$build_dir/yay-bin" && makepkg -si --noconfirm)
  rm -rf "$build_dir"
}

install_claude_code() {
  if [[ -x $HOME/.local/bin/claude ]]; then
    note "Claude Code is already installed through Anthropic's native installer"
    return
  fi

  note "Installing Claude Code through Anthropic's native installer"
  curl -fsSL https://claude.ai/install.sh | bash
  [[ -x $HOME/.local/bin/claude ]] || die "Claude Code's native installer did not create ~/.local/bin/claude"
}

install_packages() {
  local -a official laptop multilib aur_preinstall aur obsolete installed_obsolete=()
  local package
  mapfile -t official < <(read_manifest "$SETUP_ROOT/packages/official.txt"; home_manifest packages)
  mapfile -t laptop < <(laptop_packages)
  mapfile -t multilib < <(home_manifest multilib)
  mapfile -t aur_preinstall < <(read_manifest "$SETUP_ROOT/packages/aur-preinstall.txt")
  mapfile -t aur < <(read_manifest "$SETUP_ROOT/packages/aur.txt"; home_manifest aur)
  mapfile -t obsolete < <(read_manifest "$SETUP_ROOT/packages/obsolete.txt")

  if ((${#multilib[@]})) && ! pacman-conf --repo-list | grep -qx multilib; then
    note "Enabling the Arch multilib repository for Steam and 32-bit graphics"
    if grep -q '^#\[multilib\]' /etc/pacman.conf; then
      sudo sed -i '/^#\[multilib\]/{s/^#//;n;s/^#//}' /etc/pacman.conf
    else
      printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' | sudo tee -a /etc/pacman.conf >/dev/null
    fi
  fi

  note "Updating Arch and installing official packages"
  sudo pacman -Syu --needed --noconfirm "${official[@]}" "${laptop[@]}" "${multilib[@]}" "${HARDWARE_PACKAGES[@]}"

  for package in "${obsolete[@]}"; do
    pacman -Q "$package" >/dev/null 2>&1 && installed_obsolete+=("$package")
  done
  if ((${#installed_obsolete[@]})); then
    note "Removing obsolete managed packages: ${installed_obsolete[*]}"
    sudo pacman -Rns --noconfirm "${installed_obsolete[@]}"
  fi

  bootstrap_yay

  if ((${#aur_preinstall[@]})); then
    note "Installing AUR dependency providers"
    yay -S --needed --noconfirm --answerclean None --answerdiff None "${aur_preinstall[@]}"
  fi

  note "Installing AUR packages"
  yay -S --needed --noconfirm --answerclean None --answerdiff None "${aur[@]}" "${HARDWARE_AUR_PACKAGES[@]}"

}

print_dry_run() {
  note "Official packages"
  read_manifest "$SETUP_ROOT/packages/official.txt"
  if [[ ${SETUP_PROFILE:-desktop} == laptop ]]; then
    note "Laptop profile packages"
    laptop_packages
  fi
  if [[ ${SETUP_USAGE:-home} == home ]]; then
    note "Home use packages"
    home_manifest packages
    note "Home use multilib packages (enables Arch's multilib repository)"
    home_manifest multilib
  fi
  note "AUR packages"
  read_manifest "$SETUP_ROOT/packages/aur-preinstall.txt"
  read_manifest "$SETUP_ROOT/packages/aur.txt"
  home_manifest aur
  printf '  %s\n' "${HARDWARE_AUR_PACKAGES[@]}"
  note "Obsolete packages removed during upgrades"
  read_manifest "$SETUP_ROOT/packages/obsolete.txt"
  note "Claude Code from Anthropic's native installer"
  print_hardware_summary
  note "Would back up conflicting dotfiles, stow configs, install system files, and enable services"
}
