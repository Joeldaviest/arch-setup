# Installing Arch before setup.sh

This guide installs a vanilla Arch Linux base system with `archinstall`, in a
form that `./setup.sh` expects: UEFI, LUKS-encrypted Btrfs, Limine, `linux-zen`
plus `linux-lts`, and a sudo user. Everything else (Hyprland, SDDM, audio
tweaks, Wi-Fi, apps) is left to `setup.sh`, so keep the installer choices
minimal.

References: [archinstall docs](https://archinstall.archlinux.page/),
[ArchWiki: Archinstall](https://wiki.archlinux.org/title/Archinstall),
[source](https://github.com/archlinux/archinstall). Menu labels change between
archinstall releases; when this guide and the installer disagree, follow the
intent described here.

## 1. Before booting the ISO

- Download the latest ISO from <https://archlinux.org/download/> and write it
  to a USB stick. From an existing setup machine: `drive-write-iso image.iso /dev/sdX`.
- In the firmware settings:
  - Boot in **UEFI** mode (not CSM/legacy).
  - **Disable Secure Boot**. Limine is not signed.
  - On Intel machines with VMD/RAID storage mode, switch to **AHCI** if the
    disk is not visible in the installer.
- Back up anything on the target disk. The steps below wipe it.

## 2. Live ISO

Boot the USB stick and choose *Arch Linux install medium*.

Optional: a larger console font on HiDPI screens.

```bash
setfont ter-132b
```

Connect to the internet. Ethernet works automatically. For Wi-Fi:

```bash
iwctl
[iwd]# device list
[iwd]# station wlan0 scan
[iwd]# station wlan0 get-networks
[iwd]# station wlan0 connect "SSID"
[iwd]# exit
ping -c 3 archlinux.org
```

Confirm UEFI boot (the command must print `64`):

```bash
cat /sys/firmware/efi/fw_platform_size
```

Update archinstall, since the copy on an older ISO can be broken:

```bash
pacman -Sy archinstall
archinstall
```

## 3. archinstall menu

Go through the main menu top to bottom.

| Entry | Choose | Why |
| --- | --- | --- |
| Archinstall language | English (or yours) | Installer UI only. |
| Locales | Keyboard layout, e.g. `us` or `uk`. Locale `en_US.UTF-8` / `en_GB.UTF-8`, encoding `UTF-8`. | |
| Mirrors and repositories | Your country or nearby regions. Leave optional repositories off. | `setup.sh` enables `multilib` itself on home machines. |
| Disk configuration | See [Disk](#disk) below. | |
| Swap | **Swap on zram: enabled**, compression `zstd`. | `setup.sh` replaces the zram config anyway; hibernation swap is created later. |
| Bootloader | **Limine**. Unified kernel images: **off**. | `setup.sh` edits `limine.conf` to make `linux-zen` the default. |
| Kernels | **`linux-zen`** and **`linux-lts`**. Unselect `linux`. | Zen is the daily kernel, LTS the recovery kernel. |
| Additional firmware | Defaults. | `setup.sh` adds laptop firmware like `sof-firmware`. |
| Hostname | A name for this machine, e.g. `zen-desktop`. | |
| Authentication | See [Users](#users) below. | |
| Profile | **Minimal**. | `setup.sh` installs Hyprland, SDDM and the graphics drivers. A desktop profile here would pull a second desktop and display manager. |
| Applications | Audio: **pipewire**. Bluetooth: on. Others: off. | `setup.sh` configures printing, firewall and power profiles. |
| Network configuration | **Copy ISO network configuration to installation**. | Gives iwd + systemd-networkd + systemd-resolved, the same stack `setup.sh` uses. Do not choose NetworkManager; `setup.sh` disables it. |
| Pacman | Parallel downloads `5`, color on (optional). | |
| Additional packages | `git` | Needed to clone this repository. |
| Timezone | Your zone, e.g. `Europe/London`. | Laptops also derive the Wi-Fi country from it. |
| Automatic time sync (NTP) | Enabled. | |

### Disk

1. **Partitioning**: *Use a best-effort default partition layout*, then select
   the target disk.
2. **Filesystem**: **btrfs**.
3. **Btrfs subvolumes**: yes, use the default structure (`@`, `@home`, `@log`,
   `@pkg`, plus `@.snapshots` when offered). Do not add a separate `/swap`
   subvolume; laptop hibernation setup creates it.
4. **Compression**: yes (`compress=zstd`).
5. **Separate /home partition**: no. Btrfs subvolumes already split it.
6. **Disk encryption**: **LUKS**. Set a strong passphrase and select the root
   partition for encryption. Leave the EFI system partition unencrypted.
7. **Btrfs snapshots**, if the menu offers it: **Snapper**. `setup.sh` keeps
   the root config, removes the home config and enables cleanup.

You enter the LUKS passphrase at every boot, before Limine starts the kernel.

### Users

1. **Root password**: set one. It is the fallback if `sudo` breaks.
2. **User account**: add your user and answer **yes** to *superuser* (sudo).
   archinstall adds the user to `wheel` and enables it in sudoers, which is
   what `setup.sh` requires.
3. U2F login: skip.

## 4. Install and reboot

1. Optional: *Save configuration* to a USB stick, so the next machine can use
   `archinstall --config user_configuration.json`.
2. Select **Install** and confirm.
3. When asked to chroot into the new system, choose **no**.
4. Run `reboot` and remove the USB stick.

## 5. First boot

1. Pick the `linux-zen` entry in Limine if it is not first, then type the LUKS
   passphrase.
2. Log in on the TTY as your user (not root).
3. Reconnect Wi-Fi if needed; ethernet needs nothing:

   ```bash
   iwctl station wlan0 connect "SSID"
   ```

4. Check the prerequisites:

   ```bash
   sudo -v                # sudo works for your user
   uname -r               # ends in -zen
   findmnt -no FSTYPE /   # btrfs
   ```

5. Clone this repository and run the setup, as described in the
   [README](README.md#usage):

   ```bash
   git clone https://github.com/Joeldaviest/arch-setup.git ~/arch-setup
   cd ~/arch-setup
   ./setup.sh --check
   ./setup.sh --dry-run
   ./setup.sh
   ```

6. Reboot. SDDM starts and logs you into Hyprland.
