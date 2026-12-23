#!/usr/bin/env bash
set -euo pipefail

# ArchSetup - Skrip pondasi sistem modular untuk Arch Linux / CachyOS

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
MODULES_DIR="${SCRIPT_DIR}/modules"

DRY_RUN="${DRY_RUN:-0}"
RUN_ALL=0

readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly RED='\033[0;31m'
readonly BLUE='\033[0;34m'
readonly BOLD='\033[1m'
readonly RESET='\033[0m'

log_info() {
    printf '%b[INFO]%b %s\n' "${BLUE}" "${RESET}" "$*"
}

log_ok() {
    printf '%b[OK]%b %s\n' "${GREEN}" "${RESET}" "$*"
}

log_warn() {
    printf '%b[WARN]%b %s\n' "${YELLOW}" "${RESET}" "$*"
}

log_error() {
    printf '%b[ERROR]%b %s\n' "${RED}" "${RESET}" "$*" >&2
}

usage() {
    cat <<EOF
Penggunaan: $(basename "$0") [OPSI]

Skrip utama ArchSetup untuk menjalankan modul pondasi sistem Arch Linux / CachyOS.

Opsi:
  --all       Jalankan semua modul secara berurutan tanpa menu interaktif
  --dry-run   Simulasikan perintah tanpa mengubah sistem
  -h, --help  Tampilkan bantuan ini

Contoh:
  ./setup.sh                  # Menu interaktif
  ./setup.sh --all            # Jalankan semua modul
  ./setup.sh --all --dry-run  # Simulasikan semua modul
  ./setup.sh --dry-run        # Menu interaktif dalam mode simulasi
EOF
}

parse_args() {
    while (($# > 0)); do
        case "$1" in
            --all)
                RUN_ALL=1
                ;;
            --dry-run)
                DRY_RUN=1
                ;;
            -h|--help)
                usage
                exit 0
                ;;
            *)
                log_error "Opsi tidak dikenal: $1"
                usage
                exit 1
                ;;
        esac
        shift
    done
}

# Daftar modul yang tersedia: "nama_file|deskripsi"
MODULES=(
    "01-base.sh|Update sistem, cek/install paru, git, base-devel, stow"
    "02-gpu-driver.sh|Deteksi GPU via lspci (Intel, AMD, NVIDIA modern & legacy)"
    "03-audio-net.sh|PipeWire, WirePlumber, NetworkManager, BlueZ + systemd"
    "04-wayland-core.sh|Hyprland, portal XDG, Qt Wayland, hyprpolkitagent, wl-clipboard"
    "05-fonts-utils.sh|Font Nerd/Noto, fastfetch, kitty, fish, nautilus, screenshot"
    "06-laptop-power.sh|Opsional: power-profiles-daemon & catatan suhu/kipas laptop"
)

run_module() {
    local file="$1"
    local module_path="${MODULES_DIR}/${file}"

    if [[ ! -f "${module_path}" ]]; then
        log_error "Modul tidak ditemukan: ${module_path}"
        return 1
    fi

    if [[ ! -x "${module_path}" ]]; then
        log_warn "Modul belum executable, menjalankan dengan bash: ${file}"
    fi

    printf '\n%b==> Menjalankan modul: %s%b\n' "${BOLD}" "${file}" "${RESET}"

    local -a module_args=()
    if [[ "${DRY_RUN}" -eq 1 ]]; then
        module_args+=(--dry-run)
    fi

    if [[ -x "${module_path}" ]]; then
        DRY_RUN="${DRY_RUN}" "${module_path}" "${module_args[@]}"
    else
        DRY_RUN="${DRY_RUN}" bash "${module_path}" "${module_args[@]}"
    fi
}

run_all_modules() {
    local entry file
    for entry in "${MODULES[@]}"; do
        file="${entry%%|*}"
        run_module "${file}"
    done
}

show_banner() {
    printf '%b=== ArchSetup: Pondasi Sistem Modular Arch Linux / CachyOS ===%b\n' "${BOLD}" "${RESET}"
    if [[ "${DRY_RUN}" -eq 1 ]]; then
        log_warn "Mode DRY-RUN aktif: tidak ada perubahan yang akan dilakukan pada sistem."
    fi
}

check_environment() {
    if [[ "${EUID}" -eq 0 && "${DRY_RUN}" -eq 0 ]]; then
        log_error "Jangan jalankan skrip ini sebagai root. Gunakan user biasa dengan akses sudo (diperlukan untuk makepkg/paru)."
        exit 1
    fi

    if [[ "${DRY_RUN}" -eq 0 && ! -f /etc/arch-release ]]; then
        log_warn "Sistem ini tidak terdeteksi sebagai Arch Linux / CachyOS (/etc/arch-release tidak ditemukan)."
        local confirm=""
        if [[ -t 0 ]]; then
            read -r -p "Tetap lanjutkan? [y/N]: " confirm
        fi
        if [[ ! "${confirm}" =~ ^[Yy]$ ]]; then
            log_info "Dibatalkan."
            exit 0
        fi
    fi
}

interactive_menu() {
    local i=1 entry file desc choice token idx
    local -a selected_files=()

    while true; do
        printf '\n%bPilih modul yang ingin dijalankan:%b\n' "${BOLD}" "${RESET}"
        i=1
        for entry in "${MODULES[@]}"; do
            file="${entry%%|*}"
            desc="${entry#*|}"
            printf '  %d) %-22s - %s\n' "${i}" "${file}" "${desc}"
            i=$((i + 1))
        done
        printf '  a) Jalankan semua modul\n'
        printf '  q) Keluar\n\n'

        read -r -p "Pilihan (contoh: 1, 1 3 4, a, q): " choice

        case "${choice}" in
            q|Q)
                log_info "Keluar tanpa menjalankan modul tambahan."
                return 0
                ;;
            a|A)
                run_all_modules
                return 0
                ;;
            "")
                log_warn "Masukkan nomor modul, 'a', atau 'q'."
                continue
                ;;
        esac

        selected_files=()
        local valid=1
        # Terima pemisah spasi maupun koma
        for token in ${choice//,/ }; do
            if [[ "${token}" =~ ^[0-9]+$ ]] && ((token >= 1 && token <= ${#MODULES[@]})); then
                idx=$((token - 1))
                entry="${MODULES[${idx}]}"
                file="${entry%%|*}"
                selected_files+=("${file}")
            else
                log_error "Pilihan tidak valid: ${token}"
                valid=0
                break
            fi
        done

        if [[ "${valid}" -eq 0 || "${#selected_files[@]}" -eq 0 ]]; then
            continue
        fi

        # Hindari duplikat sambil mempertahankan urutan pilihan
        local seen=""
        for file in "${selected_files[@]}"; do
            if [[ " ${seen} " == *" ${file} "* ]]; then
                continue
            fi
            seen="${seen} ${file}"
            run_module "${file}"
        done

        printf '\n'
        log_ok "Modul terpilih selesai diproses."
        return 0
    done
}

main() {
    parse_args "$@"
    show_banner
    check_environment

    if [[ "${RUN_ALL}" -eq 1 ]]; then
        run_all_modules
        printf '\n'
        log_ok "Semua modul selesai diproses."
    else
        interactive_menu
    fi
}

main "$@"
