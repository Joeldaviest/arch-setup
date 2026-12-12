#!/bin/bash

set -Eeuo pipefail

SETUP_ROOT=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)
export SETUP_ROOT

source "$SETUP_ROOT/scripts/lib/common.sh"
source "$SETUP_ROOT/scripts/lib/packages.sh"
source "$SETUP_ROOT/scripts/lib/hardware.sh"
source "$SETUP_ROOT/scripts/lib/profile.sh"

usage="Usage: ./setup.sh [--check|--dry-run] [--profile desktop|laptop] [--usage home|work]"
mode=apply
profile=""
machine_use=""
while (($#)); do
  case $1 in
    --check) mode=check ;;
    --dry-run) mode=dry-run ;;
    --profile) (($# >= 2)) || die "$usage"; profile=$2; shift ;;
    --profile=*) profile=${1#*=} ;;
    --usage) (($# >= 2)) || die "$usage"; machine_use=$2; shift ;;
    --usage=*) machine_use=${1#*=} ;;
    *) die "$usage" ;;
  esac
  shift
done
export SETUP_MODE=$mode

check_host
select_profile "$profile"
select_usage "$machine_use"
classify_hardware

if [[ $mode == "check" ]]; then
  check_repository
  check_package_manifests
  print_hardware_summary
  success "Repository and host checks passed"
  exit 0
fi

if [[ $mode == "dry-run" ]]; then
  print_dry_run
  exit 0
fi

log_dir="${XDG_STATE_HOME:-$HOME/.local/state}/arch-setup"
mkdir -p "$log_dir"
log_file="$log_dir/setup-$(date +%Y%m%d-%H%M%S).log"
ln -sfn "$log_file" "$log_dir/latest.log"
exec > >(tee -a "$log_file") 2> >(tee -a "$log_file" >&2)
note "Logging this run to $log_file"

sudo -v
save_profile
note "Setting up for the $SETUP_PROFILE profile ($SETUP_USAGE)"
install_packages
install_claude_code
"$SETUP_ROOT/scripts/configure-dotfiles.sh"
"$SETUP_ROOT/scripts/configure-system.sh"
if [[ $SETUP_PROFILE == laptop ]]; then
  "$SETUP_ROOT/scripts/configure-laptop.sh"
fi
"$SETUP_ROOT/scripts/configure-user.sh"
if [[ $SETUP_USAGE == home ]]; then
  "$SETUP_ROOT/scripts/configure-home.sh"
fi

success "Setup complete"
note "Log out and back in (or reboot) before starting the Hyprland session."
