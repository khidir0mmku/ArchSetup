#!/usr/bin/env bash
set -euo pipefail

# Modul 01: Update sistem dan instalasi alat dasar (paru, git, base-devel, stow)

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

is_cachyos() {
    if [[ -f /etc/os-release ]] && grep -qi 'cachyos' /etc/os-release; then
        return 0
    fi
    if [[ -f /etc/pacman.conf ]] && grep -qE '^\[cachyos' /etc/pacman.conf; then
        return 0
    fi
    return 1
}

install_paru() {
    if command -v paru >/dev/null 2>&1; then
        log_ok "paru sudah terpasang ($(paru --version | head -n 1))."
        return 0
    fi

    # Jika paru tersedia di repo resmi (umumnya di CachyOS), pasang via pacman
    if command -v pacman >/dev/null 2>&1 && pacman -Si paru >/dev/null 2>&1; then
        log_info "Memasang paru dari repositori pacman (CachyOS/extra)..."
        run_cmd sudo pacman -S --needed paru
        log_ok "paru berhasil dipasang."
        return 0
    fi

    if is_cachyos; then
        log_info "CachyOS terdeteksi; mencoba memasang paru dari repositori pacman..."
        run_cmd sudo pacman -S --needed paru
        log_ok "paru berhasil dipasang."
        return 0
    fi

    log_info "paru belum terpasang dan tidak ditemukan di repo pacman. Membangun dari AUR..."
    if [[ "${DRY_RUN}" -eq 1 ]]; then
        printf '[DRY-RUN] git clone https://aur.archlinux.org/paru.git <tmpdir>/paru\n'
        printf '[DRY-RUN] (cd <tmpdir>/paru && makepkg -si --needed)\n'
        printf '[DRY-RUN] rm -rf <tmpdir>\n'
        return 0
    fi

    if [[ "${EUID}" -eq 0 ]]; then
        log_error "Tidak dapat menjalankan makepkg sebagai root. Jalankan sebagai user biasa."
        exit 1
    fi

    local tmpdir
    tmpdir="$(mktemp -d)"
    trap 'rm -rf "${tmpdir}"' RETURN

    run_cmd git clone --depth 1 https://aur.archlinux.org/paru.git "${tmpdir}/paru"
    (
        cd "${tmpdir}/paru"
        run_cmd makepkg -si --needed
    )
    log_ok "paru berhasil dibangun dan dipasang dari AUR."
}

main() {
    log_info "Memulai modul 01-base.sh (pondasi dasar sistem)."

    if is_cachyos; then
        log_info "Distro terdeteksi: CachyOS"
    else
        log_info "Distro terdeteksi: Arch Linux / turunan"
    fi

    log_info "Memperbarui basis data paket dan sistem..."
    run_cmd sudo pacman -Syu

    local -a base_pkgs=(git base-devel stow)
    log_info "Memasang paket dasar: ${base_pkgs[*]}"
    run_cmd sudo pacman -S --needed "${base_pkgs[@]}"

    install_paru

    log_ok "Modul 01-base.sh selesai."
}

main "$@"
