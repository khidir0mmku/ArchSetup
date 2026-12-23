# ArchSetup

Skrip pondasi sistem modular berbasis Bash untuk **Arch Linux** dan **CachyOS**. Repositori ini menyiapkan sistem dasar, driver GPU, layanan audio/jaringan/Bluetooth, serta pondasi Wayland/Hyprland **tanpa** menambahkan aplikasi sampah ataupun mengubah konfigurasi tampilan dotfiles. Setelah selesai, Anda bebas memasang repositori dotfiles mana pun (misalnya **MinimalDots**) menggunakan GNU Stow.

---

## Fitur & Prinsip Desain

- **Aman & Ketat**: seluruh skrip menggunakan `set -euo pipefail`.
- **Idempotent**: semua perintah instalasi (`pacman -S`, `paru -S`, `makepkg -si`) memakai `--needed`, sehingga aman dijalankan berulang kali tanpa memasang ulang paket yang sudah mutakhir.
- **Modular**: setiap komponen berada di skrip terpisah di `modules/` dan dapat dijalankan satuan, sebagian, atau sekaligus.
- **Mode Simulasi (`--dry-run`)**: melihat seluruh perintah yang akan dijalankan tanpa memodifikasi sistem.
- **Siap Laptop Hybrid**: modul GPU mendeteksi Intel, AMD, dan NVIDIA secara independen (misalnya Intel iGPU + NVIDIA GeForce 930MX).
- **Bersih dari Dotfiles**: tidak membuat atau menimpa berkas di `~/.config`.

---

## Prasyarat

- Sistem berbasis **Arch Linux** atau **CachyOS** dengan koneksi internet aktif.
- Akun **user biasa** yang memiliki akses `sudo` (jangan dijalankan sebagai `root` karena `makepkg`/`paru` menolak berjalan sebagai root).
- Opsional: aktifkan repositori `[multilib]` di `/etc/pacman.conf` jika membutuhkan pustaka `lib32-*` (otomatis terdeteksi oleh modul GPU).

---

## Struktur Repositori

```text
ArchSetup/
├── setup.sh                  # Skrip utama (menu interaktif, --all, --dry-run)
├── modules/
│   ├── 01-base.sh            # Update sistem, git, base-devel, stow, paru
│   ├── 02-gpu-driver.sh      # Deteksi GPU otomatis via lspci & instalasi driver
│   ├── 03-audio-net.sh       # PipeWire, WirePlumber, NetworkManager, BlueZ
│   ├── 04-wayland-core.sh    # Paket inti Wayland & Hyprland
│   ├── 05-fonts-utils.sh     # Font esensial & utilitas desktop minimal
│   └── 06-laptop-power.sh    # Opsional: manajemen daya & catatan suhu laptop
├── LICENSE                   # Lisensi MIT
└── README.md                 # Dokumentasi
```

---

## Cara Pakai

### 1. Clone Repositori

```bash
git clone https://github.com/khidir0mmku/ArchSetup.git
cd ArchSetup
chmod +x setup.sh modules/*.sh
```

### 2. Menjalankan `setup.sh`

```bash
# Menu interaktif (pilih satu nomor, beberapa nomor seperti '1 3 4' atau '1,3,4', 'a' semua, 'q' keluar)
./setup.sh

# Jalankan semua modul secara berurutan tanpa menu interaktif
./setup.sh --all

# Simulasikan perubahan tanpa menyentuh sistem
./setup.sh --dry-run
./setup.sh --all --dry-run

# Lihat bantuan opsi
./setup.sh --help
```

### 3. Menjalankan Modul Secara Langsung

Setiap modul bisa dieksekusi sendiri dan juga mendukung flag `--dry-run`:

```bash
./modules/01-base.sh
./modules/02-gpu-driver.sh --dry-run
./modules/03-audio-net.sh
./modules/04-wayland-core.sh
./modules/05-fonts-utils.sh
./modules/06-laptop-power.sh
```

---

## Rincian Modul

| Modul | Tujuan | Paket / Aksi Utama |
| --- | --- | --- |
| `01-base.sh` | Pondasi dasar sistem & AUR helper | `pacman -Syu`, `git`, `base-devel`, `stow`, serta cek/install `paru` (dari repo pacman jika tersedia/CachyOS, atau build dari AUR via `makepkg -si --needed` di folder sementara) |
| `02-gpu-driver.sh` | Deteksi GPU otomatis via `lspci` | Memasang `pciutils` bila `lspci` belum ada; mendeteksi Intel, AMD, NVIDIA modern, dan NVIDIA legacy (lihat rincian di bawah) |
| `03-audio-net.sh` | Audio, jaringan, Bluetooth & systemd | `pipewire`, `pipewire-pulse`, `pipewire-alsa`, `wireplumber`, `networkmanager`, `bluez`, `bluez-utils` + otomatis `enable --now` service sistem & user |
| `04-wayland-core.sh` | Pondasi inti Wayland / Hyprland | `hyprland`, `xdg-desktop-portal-hyprland`, `xdg-desktop-portal-gtk`, `qt5-wayland`, `qt6-wayland`, `hyprpolkitagent`, `wl-clipboard` |
| `05-fonts-utils.sh` | Font & utilitas esensial desktop | `ttf-jetbrains-mono-nerd`, `noto-fonts`, `noto-fonts-emoji`, `fastfetch`, `kitty`, `fish`, `nautilus`, `pavucontrol`, `grim`, `slurp`, `satty` + `fc-cache -f` |
| `06-laptop-power.sh` | Opsional: daya & catatan suhu laptop | Deteksi laptop (baterai/chassis DMI), cek konflik `tlp`/`auto-cpufreq`, konfirmasi pemasangan `power-profiles-daemon`, serta menampilkan panduan suhu & kipas |

### Catatan Khusus Modul `02-gpu-driver.sh`

- **Intel**: memasang `mesa`, `vulkan-intel`, `intel-media-driver` (+ `lib32-mesa`, `lib32-vulkan-intel` jika `[multilib]` aktif). Untuk GPU Intel pra-Broadwell (Gen7 ke bawah), gunakan `libva-intel-driver` bila VA-API tidak berjalan.
- **AMD**: memasang `mesa`, `vulkan-radeon` (+ `lib32-mesa`, `lib32-vulkan-radeon` jika `[multilib]` aktif).
- **NVIDIA Modern**: mendeteksi header kernel yang terpasang (`linux`, `linux-lts`, `linux-zen`, `linux-hardened`, `linux-cachyos*`), lalu menawarkan `nvidia-open-dkms` (atau fallback `nvidia-dkms`), `nvidia-utils`, `egl-wayland` (+ `lib32-nvidia-utils` jika `[multilib]` aktif).
- **NVIDIA Legacy** (mis. **GeForce 930MX / GM108**, Kepler, Maxwell awal): meminta konfirmasi pengguna sebelum memilih salah satu:
  1. Pasang `nvidia-470xx-dkms` + `nvidia-470xx-utils` dari AUR melalui `paru`.
  2. Pasang paket driver legacy dari repositori CachyOS (jika repo CachyOS aktif dan paket tersedia).
  3. Lewati (tetap gunakan `nouveau` atau atur manual nanti).
- **Hybrid GPU**: tiap vendor dievaluasi terpisah sehingga laptop Intel/AMD + NVIDIA sama-sama tertangani.
- **VM / fallback**: jika vendor tidak dikenali (mis. virtio/llvmpipe), skrip memasang `mesa`.

### Catatan Khusus Modul `03-audio-net.sh`

- Service sistem `NetworkManager.service` dan `bluetooth.service` langsung diaktifkan dengan `sudo systemctl enable --now`.
- Service user `pipewire.service`, `pipewire-pulse.service`, dan `wireplumber.service` diaktifkan otomatis jika sesi D-Bus user aktif (`$XDG_RUNTIME_DIR/bus`). Jika dijalankan dari TTY/chroot tanpa D-Bus, skrip otomatis fallback ke `systemctl --user enable` (atau memberi perintah manual).
- Memberi peringatan bila paket `pulseaudio` masih terpasang agar tidak berkonflik dengan `pipewire-pulse`.

### Catatan Khusus Modul `06-laptop-power.sh`

- Bersifat **opsional** dan selalu meminta konfirmasi sebelum memasang `power-profiles-daemon`.
- Mengecek apakah `tlp.service` atau `auto-cpufreq.service` sudah aktif/enabled karena dapat berkonflik dengan `power-profiles-daemon`.
- Menampilkan ringkasan perintah `powerprofilesctl`, `lm_sensors`, `thermald`, `fancontrol`/`nbfc-linux`, serta tips suhu untuk laptop hybrid.

---

## Verifikasi Setelah Instalasi

Lakukan **reboot** terlebih dahulu bila Anda baru memasang driver GPU atau memperbarui kernel, lalu periksa setiap komponen:

```bash
# 1. Alat dasar & AUR helper
git --version && stow --version && paru --version

# 2. GPU & modul kernel aktif
lspci -k | grep -A 3 -E 'VGA|3D|Display'

# 3. Audio (PipeWire & WirePlumber)
systemctl --user status pipewire pipewire-pulse wireplumber --no-pager
pactl info | grep 'Server Name'

# 4. Jaringan & Bluetooth
systemctl status NetworkManager bluetooth --no-pager

# 5. Wayland / Hyprland & font
hyprctl version
fc-list | grep -i 'JetBrainsMono' | head -n 5

# 6. Daya laptop (bila menjalankan modul 06)
powerprofilesctl list
```

---

## Integrasi dengan Dotfiles (GNU Stow / MinimalDots)

Karena `ArchSetup` tidak menyentuh `~/.config`, Anda dapat langsung memasang dotfiles favorit Anda setelah modul selesai:

```bash
git clone <url-repo-dotfiles> ~/.dotfiles
cd ~/.dotfiles
stow <nama-paket>
```

> Untuk `hyprpolkitagent`, Anda bisa mengaktifkannya lewat `systemctl --user enable --now hyprpolkitagent` atau langsung dari konfigurasi `exec-once` di dotfiles Hyprland Anda.

---

## Pemecahan Masalah Umum

- **Pesan error "Jangan jalankan skrip ini sebagai root"**  
  Jalankan kembali sebagai user biasa (`./setup.sh`), bukan dengan `sudo ./setup.sh`. Skrip akan meminta `sudo` hanya pada perintah yang memang membutuhkan hak akses root.
- **NVIDIA proprietary + Hyprland tidak tampil / berkedip**  
  Pastikan parameter kernel memuat `nvidia-drm.modeset=1` lalu perbarui konfigurasi bootloader/initramfs dan reboot.
- **`paru` tidak ditemukan saat memilih opsi AUR di modul GPU**  
  Jalankan `./modules/01-base.sh` terlebih dahulu untuk memasang `base-devel` dan `paru`.
- **Service PipeWire gagal start di TTY / chroot**  
  Lanjutkan setelah login ke sesi grafis/systemd user, lalu jalankan:
  ```bash
  systemctl --user enable --now pipewire.service pipewire-pulse.service wireplumber.service
  ```
- **Konflik `power-profiles-daemon` dengan `tlp` / `auto-cpufreq`**  
  Pilih satu saja sesuai kebutuhan; jangan mengaktifkan dua manajer daya secara bersamaan.

---

## Kontribusi

Untuk menguji perubahan skrip tanpa memodifikasi sistem:

```bash
chmod +x setup.sh modules/*.sh
for f in setup.sh modules/*.sh; do bash -n "$f" && echo "OK: $f"; done
./setup.sh --all --dry-run
```

---

## Lisensi

Proyek ini dirilis di bawah lisensi **MIT** — lihat berkas [LICENSE](LICENSE).
