#!/usr/bin/env bash
set -euo pipefail

# Modul 03: Audio (PipeWire/WirePlumber), jaringan (NetworkManager), Bluetooth (BlueZ), dan service systemd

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

enable_user_services() {
    local -a user_services=(
        pipewire.service
        pipewire-pulse.service
        wireplumber.service
    )

    if [[ "${DRY_RUN}" -eq 1 ]]; then
        run_cmd systemctl --user enable --now "${user_services[@]}"
        return 0
    fi

    if [[ -n "${XDG_RUNTIME_DIR:-}" && -S "${XDG_RUNTIME_DIR}/bus" ]]; then
        log_info "Mengaktifkan dan menjalankan service user PipeWire/WirePlumber..."
        run_cmd systemctl --user enable --now "${user_services[@]}"
    else
        log_warn "Sesi user D-Bus tidak terdeteksi (mis. TTY/chroot). Mengaktifkan unit tanpa --now..."
        if ! systemctl --user enable "${user_services[@]}" 2>/dev/null; then
            log_warn "Gagal enable service user sekarang. PipeWire/WirePlumber akan aktif saat login atau jalankan manual: systemctl --user enable --now ${user_services[*]}"
        fi
    fi
}

main() {
    log_info "Memulai modul 03-audio-net.sh (audio, jaringan, dan Bluetooth)."

    local -a pkgs=(
        pipewire
        pipewire-pulse
        pipewire-alsa
        wireplumber
        networkmanager
        bluez
        bluez-utils
    )

    log_info "Memasang paket: ${pkgs[*]}"
    run_cmd sudo pacman -S --needed "${pkgs[@]}"

    if [[ "${DRY_RUN}" -eq 0 ]] && command -v pacman >/dev/null 2>&1 && pacman -Qq pulseaudio >/dev/null 2>&1; then
        log_warn "Paket 'pulseaudio' terdeteksi. pipewire-pulse menggantikan pulseaudio; pastikan tidak ada konflik."
    fi

    log_info "Mengaktifkan service sistem NetworkManager dan Bluetooth..."
    run_cmd sudo systemctl enable --now NetworkManager.service
    run_cmd sudo systemctl enable --now bluetooth.service

    enable_user_services

    log_ok "Modul 03-audio-net.sh selesai."
}

main "$@"
