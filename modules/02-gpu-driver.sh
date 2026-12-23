#!/usr/bin/env bash
set -euo pipefail

# Modul 02: Deteksi otomatis GPU via lspci dan instalasi driver (Intel, AMD, NVIDIA modern & legacy)

DRY_RUN="${DRY_RUN:-0}"

readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly RED='\033[0;31m'
readonly BLUE='\033[0;34m'
readonly RESET='\033[0m'

log_info()  { printf '%b[INFO]%b %s\n' "${BLUE}" "${RESET}" "$*"; }
log_ok()    { printf '%b[OK]%b %s\n' "${GREEN}" "${RESET}" "$*"; }
log_warn()  { printf '%b[WARN]%b %s\n' "${YELLOW}" "${RESET}" "$*"; }
log_error() { printf '%b[ERROR]%b %s\n' "${RED}" "${RESET}" "$*" >&2; }

for arg in "$@"; do
    case "${arg}" in
        --dry-run) DRY_RUN=1 ;;
        -h|--help)
            echo "Penggunaan: $(basename "$0") [--dry-run]"
            exit 0
            ;;
        *)
            log_error "Opsi tidak dikenal: ${arg}"
            exit 1
            ;;
    esac
done

run_cmd() {
    if [[ "${DRY_RUN}" -eq 1 ]]; then
        printf '[DRY-RUN] %s\n' "$*"
        return 0
    fi
    "$@"
}

is_multilib_enabled() {
    [[ -f /etc/pacman.conf ]] && grep -qE '^[[:space:]]*\[multilib\]' /etc/pacman.conf
}

has_cachyos_repo() {
    [[ -f /etc/pacman.conf ]] && grep -qE '^[[:space:]]*\[cachyos' /etc/pacman.conf
}

pkg_in_repo() {
    local pkg="$1"
    command -v pacman >/dev/null 2>&1 && pacman -Si "${pkg}" >/dev/null 2>&1
}

detect_kernel_headers() {
    local -a headers=()
    if command -v pacman >/dev/null 2>&1; then
        local k
        for k in linux linux-lts linux-zen linux-hardened linux-cachyos linux-cachyos-lts linux-cachyos-bore; do
            if pacman -Qq "${k}" >/dev/null 2>&1; then
                headers+=("${k}-headers")
            fi
        done
    fi
    if [[ "${#headers[@]}" -eq 0 ]]; then
        headers=("linux-headers")
    fi
    printf '%s\n' "${headers[@]}"
}

install_intel() {
    local -a pkgs=(mesa vulkan-intel intel-media-driver)
    if is_multilib_enabled; then
        pkgs+=(lib32-mesa lib32-vulkan-intel)
    fi

    log_info "GPU Intel terdeteksi. Memasang paket: ${pkgs[*]}"
    run_cmd sudo pacman -S --needed "${pkgs[@]}"
    log_info "Catatan Intel lawas (pra-Broadwell/Gen7 ke bawah): gunakan 'libva-intel-driver' bila VA-API tidak berjalan."
}

install_amd() {
    local -a pkgs=(mesa vulkan-radeon)
    if is_multilib_enabled; then
        pkgs+=(lib32-mesa lib32-vulkan-radeon)
    fi

    log_info "GPU AMD terdeteksi. Memasang paket: ${pkgs[*]}"
    run_cmd sudo pacman -S --needed "${pkgs[@]}"
}

install_nvidia_legacy() {
    local gpu_line="$1"
    local -a headers=()
    mapfile -t headers < <(detect_kernel_headers)

    log_warn "GPU NVIDIA legacy terdeteksi: ${gpu_line}"
    log_warn "GPU seperti GeForce 930MX (GM108) / Kepler / Maxwell lawas TIDAK lagi didukung driver NVIDIA terbaru."
    log_warn "Pastikan versi kernel cocok dengan DKMS sebelum memasang."

    local cachyos_pkg=""
    if has_cachyos_repo; then
        for candidate in nvidia-470xx-dkms nvidia-580xx-dkms; do
            if pkg_in_repo "${candidate}"; then
                cachyos_pkg="${candidate}"
                break
            fi
        done
    fi

    if [[ "${DRY_RUN}" -eq 1 ]]; then
        log_info "[DRY-RUN] Akan meminta konfirmasi pengguna sebelum memasang driver NVIDIA legacy:"
        printf '[DRY-RUN] Opsi 1 (AUR/paru): sudo pacman -S --needed %s && paru -S --needed nvidia-470xx-dkms nvidia-470xx-utils\n' "${headers[*]}"
        if [[ -n "${cachyos_pkg}" ]]; then
            printf '[DRY-RUN] Opsi 2 (CachyOS repo): sudo pacman -S --needed %s %s\n' "${headers[*]}" "${cachyos_pkg}"
        elif has_cachyos_repo; then
            printf '[DRY-RUN] Opsi 2 (CachyOS repo): cek ketersediaan paket driver legacy di repo CachyOS sebelum memasang\n'
        fi
        printf '[DRY-RUN] Opsi 3: Lewati instalasi driver NVIDIA legacy\n'
        return 0
    fi

    if [[ ! -t 0 ]]; then
        log_warn "Input non-interaktif terdeteksi. Melewati instalasi driver NVIDIA legacy demi keamanan."
        return 0
    fi

    printf '\nPilih tindakan untuk NVIDIA legacy:\n'
    printf '  1) Pasang nvidia-470xx-dkms + nvidia-470xx-utils (via paru/AUR)\n'
    if [[ -n "${cachyos_pkg}" ]]; then
        printf '  2) Pasang %s dari repositori CachyOS\n' "${cachyos_pkg}"
    elif has_cachyos_repo; then
        printf '  2) Coba pasang nvidia-470xx-dkms dari repositori CachyOS\n'
    else
        printf '  2) Coba pasang driver repo CachyOS (jika repo CachyOS aktif)\n'
    fi
    printf '  3) Lewati (tetap gunakan nouveau / atur manual nanti)\n\n'

    local choice=""
    read -r -p "Masukkan pilihan [1/2/3] (default: 3): " choice
    choice="${choice:-3}"

    case "${choice}" in
        1)
            local confirm=""
            read -r -p "Konfirmasi pemasangan ${headers[*]} + nvidia-470xx-dkms dari AUR? [y/N]: " confirm
            if [[ ! "${confirm}" =~ ^[Yy]$ ]]; then
                log_info "Instalasi nvidia-470xx-dkms dibatalkan."
                return 0
            fi
            if ! command -v paru >/dev/null 2>&1; then
                log_error "paru belum terpasang. Jalankan modules/01-base.sh terlebih dahulu."
                return 1
            fi
            run_cmd sudo pacman -S --needed "${headers[@]}"
            local -a aur_pkgs=(nvidia-470xx-dkms nvidia-470xx-utils)
            if is_multilib_enabled; then
                aur_pkgs+=(lib32-nvidia-470xx-utils)
            fi
            run_cmd paru -S --needed "${aur_pkgs[@]}"
            log_ok "Driver NVIDIA legacy (470xx) selesai dipasang."
            ;;
        2)
            if ! has_cachyos_repo; then
                log_warn "Repositori CachyOS tidak terdeteksi di /etc/pacman.conf. Melewati opsi ini."
                return 0
            fi
            local target_pkg="${cachyos_pkg:-nvidia-470xx-dkms}"
            if ! pkg_in_repo "${target_pkg}"; then
                log_error "Paket ${target_pkg} tidak ditemukan di repositori aktif. Periksa dengan 'pacman -Ss nvidia'."
                return 0
            fi
            local confirm=""
            read -r -p "Konfirmasi pemasangan ${headers[*]} + ${target_pkg} dari repo CachyOS? [y/N]: " confirm
            if [[ ! "${confirm}" =~ ^[Yy]$ ]]; then
                log_info "Instalasi driver repo CachyOS dibatalkan."
                return 0
            fi
            local -a cachy_pkgs=("${headers[@]}" "${target_pkg}")
            if [[ "${target_pkg}" == "nvidia-470xx-dkms" ]] && pkg_in_repo "nvidia-470xx-utils"; then
                cachy_pkgs+=(nvidia-470xx-utils)
                if is_multilib_enabled && pkg_in_repo "lib32-nvidia-470xx-utils"; then
                    cachy_pkgs+=(lib32-nvidia-470xx-utils)
                fi
            elif [[ "${target_pkg}" == "nvidia-580xx-dkms" ]] && pkg_in_repo "nvidia-580xx-utils"; then
                cachy_pkgs+=(nvidia-580xx-utils)
                if is_multilib_enabled && pkg_in_repo "lib32-nvidia-580xx-utils"; then
                    cachy_pkgs+=(lib32-nvidia-580xx-utils)
                fi
            fi
            run_cmd sudo pacman -S --needed "${cachy_pkgs[@]}"
            log_ok "Driver NVIDIA dari repositori CachyOS selesai dipasang."
            ;;
        3)
            log_info "Instalasi driver NVIDIA legacy dilewati."
            ;;
        *)
            log_warn "Pilihan tidak valid (${choice}). Instalasi driver NVIDIA legacy dilewati."
            ;;
    esac

    log_info "Catatan Wayland + NVIDIA legacy: tambahkan 'nvidia-drm.modeset=1' pada parameter kernel bila memakai driver proprietary."
}

install_nvidia_modern() {
    local gpu_line="$1"
    local -a headers=()
    mapfile -t headers < <(detect_kernel_headers)

    log_info "GPU NVIDIA modern terdeteksi: ${gpu_line}"

    local driver_pkg="nvidia-open-dkms"
    if has_cachyos_repo && pkg_in_repo "nvidia-open-dkms"; then
        driver_pkg="nvidia-open-dkms"
    elif ! pkg_in_repo "nvidia-open-dkms" && pkg_in_repo "nvidia-dkms"; then
        driver_pkg="nvidia-dkms"
    fi

    local -a pkgs=("${headers[@]}" "${driver_pkg}" nvidia-utils egl-wayland)
    if is_multilib_enabled; then
        pkgs+=(lib32-nvidia-utils)
    fi

    if [[ "${DRY_RUN}" -eq 1 ]]; then
        printf '[DRY-RUN] sudo pacman -S --needed %s\n' "${pkgs[*]}"
        log_info "Catatan: pastikan parameter kernel memuat 'nvidia-drm.modeset=1' untuk Hyprland/Wayland."
        return 0
    fi

    if [[ -t 0 ]]; then
        local confirm=""
        read -r -p "Pasang paket NVIDIA modern (${pkgs[*]})? [Y/n]: " confirm
        if [[ "${confirm}" =~ ^[Nn]$ ]]; then
            log_info "Instalasi driver NVIDIA modern dilewati."
            return 0
        fi
    fi

    run_cmd sudo pacman -S --needed "${pkgs[@]}"
    log_ok "Driver NVIDIA modern selesai dipasang."
    log_info "Catatan: pastikan parameter kernel memuat 'nvidia-drm.modeset=1' untuk Hyprland/Wayland."
}

main() {
    log_info "Memulai modul 02-gpu-driver.sh (deteksi GPU otomatis)."

    if ! command -v lspci >/dev/null 2>&1; then
        if [[ "${DRY_RUN}" -eq 1 ]]; then
            log_warn "lspci tidak ditemukan. Dalam mode normal akan memasang 'pciutils'."
            printf '[DRY-RUN] sudo pacman -S --needed pciutils\n'
            printf '[DRY-RUN] lspci -nn | grep -iE "VGA|3D|Display"\n'
            log_ok "Modul 02-gpu-driver.sh (dry-run) selesai."
            return 0
        fi
        log_info "lspci belum tersedia, memasang pciutils..."
        run_cmd sudo pacman -S --needed pciutils
    fi

    local gpu_output
    gpu_output="$(lspci -nn | grep -iE 'VGA|3D|Display' || true)"

    if [[ -z "${gpu_output}" ]]; then
        log_warn "Tidak ada GPU VGA/3D/Display yang terdeteksi via lspci."
        return 0
    fi

    log_info "GPU terdeteksi:"
    while IFS= read -r line; do
        printf '  - %s\n' "${line}"
    done <<< "${gpu_output}"

    local found_intel=0 found_amd=0 found_nvidia=0
    local nvidia_line=""

    while IFS= read -r line; do
        if printf '%s\n' "${line}" | grep -qiE '\bintel\b'; then
            found_intel=1
        fi
        if printf '%s\n' "${line}" | grep -qiE '\b(amd|radeon|ati)\b|advanced micro devices'; then
            found_amd=1
        fi
        if printf '%s\n' "${line}" | grep -qiE '\bnvidia\b'; then
            found_nvidia=1
            nvidia_line="${line}"
        fi
    done <<< "${gpu_output}"

    # Evaluasi terpisah agar sistem hybrid (mis. Intel + NVIDIA) keduanya tertangani
    if [[ "${found_intel}" -eq 1 ]]; then
        install_intel
    fi

    if [[ "${found_amd}" -eq 1 ]]; then
        install_amd
    fi

    if [[ "${found_nvidia}" -eq 1 ]]; then
        # Pola GPU NVIDIA legacy (Kepler, Maxwell awal termasuk GeForce 930MX/GM108, dll.)
        local legacy_regex='(930MX|940MX|920MX|930M|940M|920M|8[0-9]{2}M|7[0-9]{2}M|6[0-9]{2}M|GT[[:space:]]*[67][0-9]{2}|GTX[[:space:]]*[67][0-9]{2}|GM108|GM107|GK[0-9]+|Kepler|Quadro[[:space:]]*K[0-9]+|Tesla[[:space:]]*K[0-9]+)'
        if printf '%s\n' "${nvidia_line}" | grep -qiE "${legacy_regex}"; then
            install_nvidia_legacy "${nvidia_line}"
        else
            install_nvidia_modern "${nvidia_line}"
        fi
    fi

    if [[ "${found_intel}" -eq 0 && "${found_amd}" -eq 0 && "${found_nvidia}" -eq 0 ]]; then
        log_warn "Vendor GPU tidak dikenali secara otomatis (kemungkinan VM/virtio/llvmpipe). Memasang mesa sebagai fallback."
        run_cmd sudo pacman -S --needed mesa
    fi

    log_ok "Modul 02-gpu-driver.sh selesai."
}

main "$@"
