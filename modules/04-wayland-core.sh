#!/usr/bin/env bash
set -euo pipefail

# Modul 04: Pondasi inti Wayland & Hyprland (tanpa konfigurasi tampilan dotfiles)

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

main() {
    log_info "Memulai modul 04-wayland-core.sh (pondasi inti Wayland/Hyprland)."

    local -a pkgs=(
        hyprland
        xdg-desktop-portal-hyprland
        xdg-desktop-portal-gtk
        qt5-wayland
        qt6-wayland
        hyprpolkitagent
        wl-clipboard
    )

    log_info "Memasang paket inti Wayland/Hyprland: ${pkgs[*]}"
    run_cmd sudo pacman -S --needed "${pkgs[@]}"

    log_info "Tidak ada konfigurasi tampilan/dotfiles yang diubah."
    log_info "Catatan: jalankan 'systemctl --user enable --now hyprpolkitagent' atau dari config Hyprland dotfiles Anda (mis. MinimalDots)."

    log_ok "Modul 04-wayland-core.sh selesai."
}

main "$@"
