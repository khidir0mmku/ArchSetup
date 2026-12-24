# ArchSetup

A modular Bash system foundation script for **Arch Linux**. This repository prepares the base system, GPU drivers, audio/networking/Bluetooth services, and the Wayland/Hyprland foundation **without** adding bloat or modifying your dotfile appearance. Once finished, you can apply any dotfile repository (such as **MinimalDots**) using GNU Stow.

---

## Features & Design Principles

- **Safe & Strict**: every script runs with `set -euo pipefail`.
- **Idempotent**: all package installs (`pacman -S`, `paru -S`, `makepkg -si`) use `--needed`, making them safe to re-run without reinstalling up-to-date packages.
- **Analysis Before Install**: `setup.sh` displays a **System Analysis Summary**, and each module prints a dedicated **Analysis Summary** (already installed vs. missing packages, hardware/service state, and potential conflicts) before installing anything.
- **Modular**: every component lives in its own script under `modules/` and can be run individually, selectively, or all at once.
- **Dry-Run Mode (`--dry-run`)**: preview every command that would run without making changes to your system.
- **Hybrid GPU Ready**: the GPU module evaluates Intel, AMD, and NVIDIA independently (for example, Intel iGPU + NVIDIA GeForce 930MX).
- **Dotfile-Free**: never creates or overwrites files in `~/.config`.

---

## Prerequisites

- An **Arch Linux** installation with an active internet connection.
- A **regular user account** with `sudo` privileges (do not run as `root`, since `makepkg`/`paru` refuse to run as root).
- Optional: enable `[multilib]` in `/etc/pacman.conf` if you need `lib32-*` libraries (automatically detected by the GPU module).

---

## Repository Structure

```text
ArchSetup/
├── setup.sh                  # Main script (interactive menu, --all, --dry-run)
├── modules/
│   ├── 01-base.sh            # System update, git, base-devel, stow, paru
│   ├── 02-gpu-driver.sh      # Auto-detect GPUs via lspci & install drivers
│   ├── 03-audio-net.sh       # PipeWire, WirePlumber, NetworkManager, BlueZ
│   ├── 04-wayland-core.sh    # Core Wayland & Hyprland packages
│   ├── 05-fonts-utils.sh     # Essential fonts & minimal desktop utilities
│   └── 06-laptop-power.sh    # Optional: laptop power management & thermal notes
├── LICENSE                   # MIT License
└── README.md                 # Documentation
```

---

## Usage

### 1. Clone the Repository

```bash
git clone https://github.com/khidir0mmku/ArchSetup.git
cd ArchSetup
chmod +x setup.sh modules/*.sh
```

### 2. Run `setup.sh`

```bash
# Interactive menu (choose one number, multiple like '1 3 4' or '1,3,4', 'a' for all, 'q' to quit)
./setup.sh

# Run all modules sequentially without the interactive menu
./setup.sh --all

# Preview actions without modifying the system
./setup.sh --dry-run
./setup.sh --all --dry-run

# Show help options
./setup.sh --help
```

### 3. Run Individual Modules

Each module can be executed directly and also supports `--dry-run`:

```bash
./modules/01-base.sh
./modules/02-gpu-driver.sh --dry-run
./modules/03-audio-net.sh
./modules/04-wayland-core.sh
./modules/05-fonts-utils.sh
./modules/06-laptop-power.sh
```

---

## Module Overview

| Module | Purpose | Packages / Actions |
| --- | --- | --- |
| `01-base.sh` | Base system & AUR helper | `pacman -Syu`, `git`, `base-devel`, `stow`, and check/install `paru` (from pacman repos if available, or build from the AUR via `makepkg -si --needed` in a temp directory) |
| `02-gpu-driver.sh` | Auto-detect GPU via `lspci` | Installs `pciutils` if `lspci` is missing; handles Intel, AMD, modern NVIDIA, and legacy NVIDIA (see details below) |
| `03-audio-net.sh` | Audio, networking, Bluetooth & systemd | `pipewire`, `pipewire-pulse`, `pipewire-alsa`, `wireplumber`, `networkmanager`, `bluez`, `bluez-utils` + auto-enable system and user services |
| `04-wayland-core.sh` | Core Wayland / Hyprland foundation | `hyprland`, `xdg-desktop-portal-hyprland`, `xdg-desktop-portal-gtk`, `qt5-wayland`, `qt6-wayland`, `hyprpolkitagent`, `wl-clipboard` |
| `05-fonts-utils.sh` | Fonts & essential desktop utilities | `ttf-jetbrains-mono-nerd`, `noto-fonts`, `noto-fonts-emoji`, `fastfetch`, `kitty`, `fish`, `nautilus`, `pavucontrol`, `brightnessctl`, `playerctl`, `libnotify`, `grim`, `slurp`, `satty` + `fc-cache -f` |
| `06-laptop-power.sh` | Optional: laptop power & thermal notes | Laptop detection (battery/DMI chassis), `tlp`/`auto-cpufreq` conflict check, confirmation to install `power-profiles-daemon`, and thermal/fan notes |

### Notes on `02-gpu-driver.sh`

- **Intel**: installs `mesa`, `vulkan-intel`, `intel-media-driver` (+ `lib32-mesa`, `lib32-vulkan-intel` when `[multilib]` is enabled). For older Intel GPUs (pre-Broadwell / Gen7 or earlier), install `libva-intel-driver` if VA-API does not work.
- **AMD**: installs `mesa`, `vulkan-radeon` (+ `lib32-mesa`, `lib32-vulkan-radeon` when `[multilib]` is enabled).
- **Modern NVIDIA**: detects installed Arch kernel headers (`linux`, `linux-lts`, `linux-zen`, `linux-hardened`), then offers `nvidia-open-dkms` (or `nvidia-dkms` fallback), `nvidia-utils`, and `egl-wayland` (+ `lib32-nvidia-utils` when `[multilib]` is enabled).
- **Legacy NVIDIA** (e.g., **GeForce 930MX / GM108**, Kepler, early Maxwell): asks for confirmation before choosing one of:
  1. Install `nvidia-470xx-dkms` + `nvidia-470xx-utils` (+ `lib32-nvidia-470xx-utils` if `[multilib]` is enabled) from the AUR via `paru`.
  2. Skip (keep `nouveau` or configure manually later).
- **Hybrid GPU**: each vendor is evaluated separately so Intel/AMD + NVIDIA laptops are both configured.
- **VM / fallback**: if no known vendor matches (e.g., virtio/llvmpipe), `mesa` is installed as a fallback.

### Notes on `03-audio-net.sh`

- Enables system services `NetworkManager.service` and `bluetooth.service` with `sudo systemctl enable --now`.
- Enables user services `pipewire.service`, `pipewire-pulse.service`, and `wireplumber.service` automatically when a user D-Bus session is active (`$XDG_RUNTIME_DIR/bus`). In TTY/chroot environments without D-Bus, it falls back to `systemctl --user enable` (or prints the manual command).
- Reports a conflict warning in the analysis summary if `pulseaudio` is still installed.
- `wireplumber` provides `wpctl` for volume up/down, speaker mute, and microphone mute controls.

### Notes on `05-fonts-utils.sh`

- Includes hardware/media key utilities: `brightnessctl` (screen backlight brightness), `playerctl` (media playback controls: play/pause, next, previous), and `libnotify` (pop-up notifications for volume/brightness changes).

### Notes on `06-laptop-power.sh`

- **Optional** and always asks for confirmation before installing `power-profiles-daemon`.
- Checks whether `tlp.service` or `auto-cpufreq.service` is active/enabled since they conflict with `power-profiles-daemon`.
- Prints quick-reference notes for `powerprofilesctl`, `lm_sensors`, `thermald`, `fancontrol`/`nbfc-linux`, and hybrid GPU thermal tips.

---

## Post-Install Verification

**Reboot** first if you installed GPU drivers or updated the kernel, then verify each component:

```bash
# 1. Base tools & AUR helper
git --version && stow --version && paru --version

# 2. GPU & active kernel module
lspci -k | grep -A 3 -E 'VGA|3D|Display'

# 3. Audio (PipeWire & WirePlumber)
systemctl --user status pipewire pipewire-pulse wireplumber --no-pager
pactl info | grep 'Server Name'

# 4. Networking & Bluetooth
systemctl status NetworkManager bluetooth --no-pager

# 5. Wayland / Hyprland & fonts
hyprctl version
fc-list | grep -i 'JetBrainsMono' | head -n 5

# 6. Laptop power (if you ran module 06)
powerprofilesctl list
```

---

## Using with Dotfiles (GNU Stow / MinimalDots)

Because `ArchSetup` does not touch `~/.config`, you can immediately apply your preferred dotfiles afterward:

```bash
git clone <dotfiles-repo-url> ~/.dotfiles
cd ~/.dotfiles
stow <package-name>
```

> For `hyprpolkitagent`, enable it via `systemctl --user enable --now hyprpolkitagent` or launch it from your Hyprland `exec-once` configuration.

---

## Troubleshooting

- **"Do not run this script as root"**  
  Run it as a regular user (`./setup.sh`), not with `sudo ./setup.sh`. The script invokes `sudo` only for commands that require root privileges.
- **Proprietary NVIDIA + Hyprland fails to display / flickers**  
  Ensure `nvidia-drm.modeset=1` is present in your kernel parameters, regenerate your bootloader/initramfs if needed, and reboot.
- **`paru` not found when choosing the AUR option in the GPU module**  
  Run `./modules/01-base.sh` first to install `base-devel` and `paru`.
- **PipeWire user services fail to start in TTY / chroot**  
  Log in to a graphical/systemd user session and run:
  ```bash
  systemctl --user enable --now pipewire.service pipewire-pulse.service wireplumber.service
  ```
- **Conflict between `power-profiles-daemon` and `tlp` / `auto-cpufreq`**  
  Enable only one power manager at a time.

---

## Contributing & Verification

To validate changes without modifying your system:

```bash
chmod +x setup.sh modules/*.sh
for f in setup.sh modules/*.sh; do bash -n "$f" && echo "OK: $f"; done
./setup.sh --all --dry-run
```

---

## License

Released under the **MIT** License — see [LICENSE](LICENSE).
