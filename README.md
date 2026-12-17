# Arch Setup

A personal, reproducible Arch Linux post-install setup for a Tokyo Night
Hyprland desktop. It uses only Arch Linux repositories and the AUR, with its
own setup scripts, desktop utilities, configuration, and upgrade workflow.

## Prerequisites

New machine? Follow [INSTALL.md](INSTALL.md) to install Arch with
`archinstall` in the layout this setup expects, then come back here.

- Bootable x86-64 vanilla Arch Linux
- A non-root user in `wheel`, with `sudo` configured
- Working internet access
- A supported kernel (`linux`, `linux-lts`, `linux-zen`, or `linux-hardened`)

The setup deliberately does not change partitions, encryption, mkinitcpio
hooks, Plymouth, or hibernation. It does not deploy a bootloader, but when an
existing Limine configuration contains a `linux-zen` entry it makes that entry
the persistent default and keeps `linux-lts` second as the recovery kernel. It
installs the packages needed for the planned encrypted-Btrfs and Snapper layout,
but does not create a Snapper configuration until that layout has been validated
during the installation work.

## Usage

```bash
./setup.sh --check
./setup.sh --dry-run
./setup.sh
```

### Desktop and laptop profiles

The first `./setup.sh` asks whether the machine is a desktop or a laptop. The
default comes from battery detection. The choice is saved in
`~/.local/state/arch-setup/profile`, so later runs and `./upgrade.sh` do not
ask again. Pass `--profile desktop|laptop` to change it, for example
`./setup.sh --dry-run --profile laptop`. Without a terminal, setup uses the
detected profile.

Everything laptop-only lives in `laptop/` and `scripts/configure-laptop.sh`.

- **Packages** (`laptop/packages.txt` and `scripts/lib/hardware.sh`):
  - `sof-firmware` (Intel audio DSPs) and `iw`.
  - Intel laptops: `thermald`, except on ThinkPads that use DYTC lap mode.
  - Intel Alder Lake and newer: `intel-lpmd`.
  - All Intel GPUs: `intel-media-driver` with oneVPL, or `libva-intel-driver`
    for older GMA graphics.
- **Dotfiles** (`laptop/dotfiles/laptop`): linked with Stow only on laptops,
  and unlinked when the profile is desktop.
  - `~/.config/hypr/laptop.lua`: lid binds, natural scrolling, a 3-finger
    workspace swipe and TrackPoint acceleration.
- **Lid and external displays** (`clamshell`):
  - Closing the lid without an external display locks the screen at once.
  - Closing it while an external display is in use turns the internal panel
    off and keeps the laptop awake. This also works for USB-C displays that
    logind does not count as docked.
  - A hotplug watcher re-checks the displays, including when you log in with
    the lid already closed.
  - On AC a closed lid never suspends (`laptop/system/logind.conf`).
- **Low battery** (`battery-monitor`): one "Time to recharge!" warning at 10%
  while discharging. It warns again only after the level is back above 10%.
- **Charge limit** (`battery-limit`, through UPower): charging resumes below
  75% and stops at 80%.
  - `battery-limit once` charges to 100% once. The limit comes back after the
    top-up or when you unplug.
  - Middle-click the Waybar battery to toggle the limit.
- **Wi-Fi power saving** (`laptop/system/wifi-powersave`): on battery only,
  and only on radios that are known to stay stable with it. Intel Wi-Fi 7 and
  unverified Realtek, MediaTek and Broadcom cards stay off.
- **Hibernation** (`laptop/hibernation.sh`):
  - Setup asks before using RAM-sized disk space for a swapfile in a `/swap`
    Btrfs subvolume. The answer is saved in
    `~/.local/state/arch-setup/hibernation`; delete that file to be asked
    again.
  - It adds the resume parameters and the initramfs hook. On s2idle laptops
    it also adds `rtc_cmos.use_acpi_alarm=1`, so the machine wakes up to
    hibernate.
  - On battery, closing the lid and the idle timeout suspend, then hibernate
    after 90 minutes. The power menu shows Hibernate.
- **Sleep battery drain**: a system-sleep hook records the drain and the S0ix
  residency of every suspend. View them with `sleep-stats`.
- **Fingerprint**: when a reader exists, sudo and polkit accept a fingerprint.
  The fingerprint step is skipped while the lid is closed, and fprintd is
  restarted after resume. Enroll a finger with `fprintd-enroll`.
- **Wi-Fi country**: the regulatory domain is set from the timezone.
- Reboot once after the first laptop setup, so the lid, sleep and kernel
  changes take effect.

### Home and work

After desktop/laptop, setup asks whether the machine is for **home** or
**work** (default: home). The answer is saved in
`~/.local/state/arch-setup/usage`. Pass `--usage home|work` to change it, for
example `./setup.sh --dry-run --usage work`.

Work machines skip everything in `home/`:

- **Gaming** (`home/packages.txt`, `home/multilib.txt`, `home/aur.txt`): Steam,
  Lutris, Wine, gamescope, gamemode, MangoHud and its config, ProtonPlus,
  umu-launcher, and the xpadneo Xbox controller driver. The multilib
  repository and 32-bit graphics drivers are not enabled.
- **Media and downloads**: the Navidrome music server, its launcher and the
  Super+Shift+M binding (`scripts/configure-home.sh`,
  `home/dotfiles/home/.config/hypr/home.lua`), Transmission, JDownloader2 and
  yt-dlp.

Switching from home to work stops installing these and unlinks the home
dotfiles. Packages that are already installed stay; remove them with
`sudo pacman -Rns` if you want them gone.

Model-specific fixes are keyed on DMI tags from `scripts/lib/hardware.sh`:

- Framework (`laptop/models/framework.sh`):
  - `framework_tool` (`framework-system`) and `qmk-hid` are installed.
  - Framework 16: the keyboard can be used with `qmk_hid` without sudo.
  - Framework 13 12th Gen: `hid_sensor_hub` is blacklisted so the brightness
    keys work. The ambient light sensor stops working.
  - Framework 13 AMD: the internal microphones are enabled. This needs a
    running desktop session.
- Intel (`laptop/models/intel.sh`):
  - Enables `intel-lpmd`.
  - Lunar Lake, Arrow Lake-H, Panther Lake and Wildcat Lake: all cores stay
    available for 25 s after wake.
  - Meteor Lake: a tuned `intel-lpmd` config is used.
  - Panther Lake: `fred=on` is added to the kernel command line.
- Dell XPS (`laptop/models/dell-xps.sh`):
  - Wi-Fi 7 is disabled on Intel BE200/BE211 cards, because the iwlwifi
    driver's Wi-Fi 7 rate drops to its lowest.
  - XPS 13 (DX13260): text is scaled down slightly.
  - The haptic touchpad and IPU7 camera drivers are only in omarchy's own
    package repository, so they are not set up.
- ThinkPad:
  - The TrackPoint uses adaptive acceleration (`laptop.lua`).
  - `thermald` is skipped where Lenovo's DYTC lap mode manages heat.
  - Older Validity fingerprint readers (06cb:009a, 138a:0097) need the AUR
    package `python-validity`. Install it by hand, because it conflicts with
    `fprintd`.

To pull repository changes onto an already-set-up machine and re-apply them:

```bash
./upgrade.sh
```

It fetches and fast-forwards the current branch (refusing on local changes or
a diverged branch), then re-runs `setup.sh`, which is safe to repeat.

Repository tests can be run on a non-Arch development machine:

```bash
./tests/run.sh
```

A complete installation can be exercised in a disposable, headless Arch VM:

```bash
./tests/vm.sh
```

The VM test requires QEMU/KVM, `qemu-img`, OVMF firmware, `xorriso`, `curl`,
and OpenSSH. It downloads and verifies the latest official Arch cloud image,
runs setup, reboots, checks packages, services, wired networking, DNS, Docker,
dotfiles, and wallpapers, then runs setup again to test idempotency. The base
image is cached under `~/.cache/arch-setup-vm`; successful disposable runs are
removed. Failed runs and logs are preserved automatically. Use
`./tests/vm.sh --keep` to preserve a successful VM as well.

The setup installs the complete package set, detects applicable graphics and
hardware packages, backs up conflicting dotfiles, links the tracked dotfiles
with GNU Stow, and configures services. Firefox is installed and configured as
the default handler for HTTP, HTTPS, and `mailto:` links. Navidrome has a
conventional desktop entry and `SUPER+SHIFT+M` binding that open it in a normal
Firefox tab.

`~/.config/wallpapers` is a symlink to `assets/wallpapers` in this repository,
so wallpapers are managed in one place. Each Hyprland session chooses a random
wallpaper, updates the `~/.config/wallpapers/current` symlink, and asks the
session's `awww` daemon to display it with a short fade transition.

IWD manages Wi-Fi and its network configuration. systemd-networkd supplies
DHCP for wired interfaces matching `en*` or `eth*`; it does not claim Wi-Fi
interfaces. systemd-resolved provides DNS for both paths.

Conflicting files are backed up below:

```text
~/.local/state/arch-setup/backups/<timestamp>/
```

Machine-specific Hyprland settings live outside Git:

```text
~/.config/hypr/local/monitors.lua
~/.config/hypr/local/input.lua
~/.config/hypr/local/environment.lua
~/.config/hypr/local/autostart.lua
```

The tracked defaults work on a generic display. Use `nwg-displays` to generate
monitor rules or edit `local/monitors.lua` directly (e.g. `hl.monitor({ output
= "eDP-1", position = "0x0" })`).

Firmware updates use `fwupd`; `fwupd-refresh.timer` keeps LVFS metadata current
in the background. Run `desktop-firmware check` to list pending updates or
`desktop-firmware update` to apply them, or pick Firmware from the power menu
(`SUPER+SHIFT+E`).

The waybar weather module (`weather-status`) auto-detects location by IP
(ipinfo.io) and fetches forecasts from Open-Meteo. The bar shows only the current temperature; hover for conditions and
a short forecast, left-click for the detailed forecast, or right-click to pick
an exact location. The picker searches Open-Meteo's worldwide geocoder, keeps
recent choices, and can restore automatic IP detection. It stores precise
coordinates under `~/.config/weather-status/`, so unusual ISP routing does not
affect a selected location. Successful responses are cached for 15 minutes and
remain available when a refresh temporarily fails.

## opencode

`opencode` is installed from the official repositories, and its config is in
`dotfiles/opencode`. It uses Claude through your Claude subscription, via
opencode's Claude Agent provider, which runs the local Claude Code login. Set
it up once:

```bash
claude auth login
opencode auth login claude-agent   # or /connect > Claude Agent in the TUI
```

`o` is a shell alias for `opencode`. Agents (`shift+tab` cycles them; each
switches to its own model):

| Agent | Model | What it does |
| --- | --- | --- |
| `build` (default) | Sonnet, medium | Normal coding with full tool access. |
| `opusplan-high` | Opus, high | Plans read-only and saves the plan to `~/.opencode/plan/`. |
| `opusplan-med` | Opus, medium | The same, at lower effort. |
| `discuss` | Opus, high | Read-only discussion. No edits; shell commands ask first. |
| `executor` (subagent) | Sonnet, medium | Implements an approved plan. |

After a plan, either reply "approved" so the planner hands it to `executor`
(fresh context, Sonnet), or press `shift+tab` to `build` to implement it in the
same session (full context, Sonnet). `/opusplan-high <task>`,
`/opusplan-med <task>` and `/discuss <topic>` start a mode directly.
`ctrl+t` cycles the effort of the current model. The built-in `plan` agent is
disabled. Project rules come from both `AGENTS.md` and `CLAUDE.md`.

After changing agents, run `opencode service restart`: the background server
keeps the config it started with.

## Windows VM

`windows-vm` runs Windows in a Docker container (`dockurr/windows`, KVM-accelerated
QEMU) and connects to it fullscreen over RDP. Setup only installs this command; it does
not create a VM. Run it yourself, from any directory:

```bash
windows-vm install   # configure RAM/CPU/disk/credentials, then download and boot Windows 10 LTSC
windows-vm launch     # start the VM if needed and connect (add -k/--keep-alive to leave it running)
windows-vm stop
windows-vm status
windows-vm remove     # tear down the VM and its data (keeps ~/Windows)
```

A "Windows" launcher is also added to the app menu. RDP and the setup web viewer
(`http://127.0.0.1:8006`) are bound to loopback only. `~/Windows` is shared into the VM as
a drive; the Windows version is fixed to `10-ltsc` and can be changed afterwards by
editing `~/.config/windows-vm/vm.env` and re-running `windows-vm render`.

There is no GPU passthrough, so this setup is not suitable for gaming or video editing.

USB devices can be passed through while the VM is stopped:

```bash
windows-vm usb add       # pick a device with lsusb
windows-vm usb list
windows-vm usb remove
```

Attaching a USB mass-storage device before Windows Setup has finished can cause the
installer to fail, or format that drive as the VM's system disk. `usb add` refuses to run
until the VM has booted successfully once; pass `--force` to override.

## Package policy

`packages/official.txt` is installed with pacman. `home/multilib.txt`
contains official packages that require Arch's disabled-by-default multilib
repository; setup enables it before installation, on home machines only. `packages/aur.txt` is
installed with `yay`, bootstrapped from the AUR when necessary. Packages in
`packages/aur-preinstall.txt` are installed in an earlier AUR transaction when
they provide a dependency that yay would otherwise resolve to a conflicting
package. `packages/flatpak.txt` contains applications installed system-wide
from Flathub. Claude Code is installed per-user with Anthropic's native
installer and subsequently maintained by its built-in updater; an existing AUR
installation is removed during migration. Hardware-only packages are selected
at runtime.

The managed kernel set is `linux-zen` for normal use and `linux-lts` as the
fallback. Existing Limine installations are ordered accordingly, with Zen as a
named default so alphabetical ordering and the last selected entry cannot make
LTS boot automatically. Headers for both are retained so every managed DKMS
module is built for both kernels. Recovery packages include Limine, Btrfs tools,
Snapper, snap-pac, and pacman-contrib. The weekly `paccache.timer` keeps the three
newest cached package versions. On a Btrfs root, the monthly scrub timer is
enabled; Snapper cleanup is enabled only after a valid root configuration exists.

Arch is rolling release: this repository reproduces package selection and
configuration, not historic binary versions. `./setup.sh --check` verifies that
all listed package sources are currently available.

## Safety

Disk utilities are intentionally separate from setup. Destructive operations
require a whole-disk block device and typing its exact path for confirmation:

```bash
drive-write-iso image.iso /dev/sdX
drive-format-exfat /dev/sdX LABEL
drive-luks-password /dev/nvme0n1p2
```

Review the selected device with `lsblk` before confirming.
