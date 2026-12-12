#!/bin/bash
# Two setup choices, each resolved in the same order: the command-line flag,
# then the saved choice, then an interactive prompt (apply mode on a TTY), then
# a default.
#   SETUP_PROFILE  desktop | laptop  (--profile; default from battery detection)
#   SETUP_USAGE    home | work       (--usage; default home; work skips home/)

profile_file() {
  printf '%s/arch-setup/%s\n' "${XDG_STATE_HOME:-$HOME/.local/state}" "${1:-profile}"
}

# choose_option <name> <requested> <default> <prompt> <first> <second>
# Prints the choice; the first letter of each option is accepted as an answer.
choose_option() {
  local name=$1 requested=$2 default=$3 prompt=$4 first=$5 second=$6 saved="" answer file
  file=$(profile_file "$name")
  if [[ -n $requested ]]; then
    answer=$requested
  elif [[ -r $file ]] && read -r saved <"$file" && [[ $saved == "$first" || $saved == "$second" ]]; then
    answer=$saved
  elif [[ -t 0 && ${SETUP_MODE:-apply} == apply ]]; then
    read -rp "$prompt [${first:0:1}]${first:1}/[${second:0:1}]${second:1} (default: $default): " answer
    answer=${answer,,}
    case $answer in
      "") answer=$default ;;
      "${first:0:1}") answer=$first ;;
      "${second:0:1}") answer=$second ;;
    esac
  else
    answer=$default
  fi
  [[ $answer == "$first" || $answer == "$second" ]] || die "--$name must be $first or $second, not: $answer"
  printf '%s\n' "$answer"
}

select_profile() {
  local detected=desktop
  has_system_battery && detected=laptop
  SETUP_PROFILE=$(choose_option profile "${1:-}" "$detected" "Target machine" desktop laptop) || exit 1
  [[ $SETUP_PROFILE == "$detected" ]] || note "Profile $SETUP_PROFILE differs from detected hardware ($detected)"
  export SETUP_PROFILE
}

select_usage() {
  SETUP_USAGE=$(choose_option usage "${1:-}" home "Machine use" home work) || exit 1
  export SETUP_USAGE
}

save_profile() {
  local file
  file=$(profile_file profile)
  mkdir -p "$(dirname "$file")"
  printf '%s\n' "$SETUP_PROFILE" >"$file"
  printf '%s\n' "${SETUP_USAGE:-home}" >"$(profile_file usage)"
}
