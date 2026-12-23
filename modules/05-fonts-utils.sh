#!/usr/bin/env bash
set -euo pipefail

# Modul 05: Font dan utilitas esensial desktop Wayland (tanpa aplikasi sampah/dotfiles)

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
    log_info "Memulai modul 05-fonts-utils.sh (font dan utilitas esensial)."

    local -a pkgs=(
        ttf-jetbrains-mono-nerd
        noto-fonts
        noto-fonts-emoji
        fastfetch
        kitty
        fish
        nautilus
        pavucontrol
        grim
        slurp
        satty
    )

    log_info "Memasang font & utilitas: ${pkgs[*]}"
    run_cmd sudo pacman -S --needed "${pkgs[@]}"

    if command -v fc-cache >/dev/null 2>&1 || [[ "${DRY_RUN}" -eq 1 ]]; then
        log_info "Memperbarui cache font..."
        run_cmd fc-cache -f
    fi

    log_ok "Modul 05-fonts-utils.sh selesai."
}

main "$@"
