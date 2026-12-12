#!/bin/bash

find_limine_zen_entry() {
  awk '
    function finish_entry() {
      if (!found && entry_path != "" && entry_text ~ /(^|[^[:alnum:]])linux-zen([^[:alnum:]]|$)/ &&
          tolower(entry_path) !~ /fallback/) {
        found = 1
        print entry_path
        exit
      }
    }

    /^[[:space:]]*\/+[^\/]/ {
      finish_entry()

      line = $0
      sub(/^[[:space:]]*/, "", line)
      level = 0
      while (substr(line, level + 1, 1) == "/") level++

      title = substr(line, level + 1)
      sub(/^\+/, "", title)
      sub(/[[:space:]]+$/, "", title)
      titles[level] = title
      for (i = level + 1; i <= max_level; i++) delete titles[i]
      if (level > max_level) max_level = level

      entry_path = titles[1]
      for (i = 2; i <= level; i++) entry_path = entry_path "/" titles[i]
      entry_text = tolower(title)
      next
    }

    {
      if (entry_path != "") entry_text = entry_text "\n" tolower($0)
    }

    END { finish_entry() }
  ' "$1"
}

write_limine_zen_default() {
  local source=$1
  local destination=$2
  local entry=$3
  local has_default=false
  local has_remember=false

  grep -qiE '^[[:space:]]*default_entry[[:space:]]*:' "$source" && has_default=true
  grep -qiE '^[[:space:]]*remember_last_entry[[:space:]]*:' "$source" && has_remember=true

  awk -v entry="$entry" -v has_default="$has_default" -v has_remember="$has_remember" '
    BEGIN {
      if (has_default == "false") print "default_entry: " entry
      if (has_remember == "false") print "remember_last_entry: no"
    }
    /^[[:space:]]*default_entry[[:space:]]*:/ {
      if (!wrote_default++) print "default_entry: " entry
      next
    }
    /^[[:space:]]*remember_last_entry[[:space:]]*:/ {
      if (!wrote_remember++) print "remember_last_entry: no"
      next
    }
    { print }
  ' "$source" >"$destination"
}

# UEFI Limine prefers a config beside its executable, while BIOS and older UEFI
# installations commonly use one of the /boot locations.
limine_config_paths() {
  printf '%s\n' \
    /boot/EFI/limine/limine.conf \
    /boot/EFI/BOOT/limine.conf \
    /boot/limine/limine.conf \
    /boot/limine.conf
}

# Append each "key=value" parameter whose key is missing to every Limine
# cmdline line. Lines that already carry the key keep their value.
add_limine_cmdline_params() {
  local source=$1
  local destination=$2
  local params=$3

  awk -v params="$params" -v every_line="${4:-0}" '
    BEGIN { count = split(params, wanted, " ") }
    every_line == 1 || /^[[:space:]]*(kernel_)?cmdline[[:space:]]*:/ {
      line = $0
      sub(/[[:space:]]+$/, "", line)
      for (i = 1; i <= count; i++) {
        key = wanted[i]
        sub(/=.*/, "", key)
        if (index(" " line " ", " " key "=") == 0 && index(line, ":" key "=") == 0) line = line " " wanted[i]
      }
      print line
      next
    }
    { print }
  ' "$source" >"$destination"
}

# Add parameters to /etc/kernel/cmdline (read by limine-entry-tool) and to every
# existing Limine config. Sets KERNEL_PARAMS_CHANGED=true when anything changed;
# the caller rebuilds once with rebuild_boot_images.
KERNEL_PARAMS_CHANGED=false
ensure_kernel_params() {
  local params=$1 source output config
  source=$(mktemp)
  output=$(mktemp)

  if [[ -f /etc/kernel/cmdline ]]; then
    add_limine_cmdline_params /etc/kernel/cmdline "$output" "$params" 1
    if ! cmp -s /etc/kernel/cmdline "$output"; then
      note "Adding kernel parameters to /etc/kernel/cmdline: $params"
      sudo install -m644 "$output" /etc/kernel/cmdline
      KERNEL_PARAMS_CHANGED=true
    fi
  fi

  while IFS= read -r config <&3; do
    sudo test -f "$config" || continue
    sudo cat "$config" >"$source"
    add_limine_cmdline_params "$source" "$output" "$params"
    cmp -s "$source" "$output" && continue
    note "Adding kernel parameters to $config: $params"
    sudo test -e "$config.arch-setup.bak" || sudo cp -a "$config" "$config.arch-setup.bak"
    sudo install -m "$(sudo stat -c '%a' "$config")" "$output" "$config"
    KERNEL_PARAMS_CHANGED=true
  done 3< <(limine_config_paths)

  rm -f "$source" "$output"
}

# limine-update regenerates the initramfs and the entries from /etc/kernel/cmdline.
rebuild_boot_images() {
  if command_exists limine-update; then
    sudo limine-update
  else
    note "Rebuilding initramfs images"
    sudo mkinitcpio -P
  fi
}
