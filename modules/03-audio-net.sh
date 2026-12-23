#!/usr/bin/env bash
set -euo pipefail

# Module 03: Audio (PipeWire/WirePlumber), networking (NetworkManager), Bluetooth (BlueZ), and systemd services

DRY_RUN="${DRY_RUN:-0}"

readonly GREEN='\033[0;32m'
readonly YELLOW='\033[1;33m'
readonly RED='\033[0;31m'
readonly BLUE='\033[0;34m'
readonly BOLD='\033[1m'
readonly RESET='\033[0m'

log_info()  { printf '%b[INFO]%b %s\n' "${BLUE}" "${RESET}" "$*"; }
log_ok()    { printf '%b[OK]%b %s\n' "${GREEN}" "${RESET}" "$*"; }
log_warn()  { printf '%b[WARN]%b %s\n' "${YELLOW}" "${RESET}" "$*"; }
log_error() { printf '%b[ERROR]%b %s\n' "${RED}" "${RESET}" "$*" >&2; }

for arg in "$@"; do
    case "${arg}" in
        --dry-run) DRY_RUN=1 ;;
        -h|--help)
            echo "Usage: $(basename "$0") [--dry-run]"
            exit 0
            ;;
        *)
            log_error "Unknown option: ${arg}"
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

is_pkg_installed() {
    local pkg="$1"
    command -v pacman >/dev/null 2>&1 && pacman -Qq "${pkg}" >/dev/null 2>&1
}

analyze_packages() {
    local -a requested=("$@")
    ALREADY_INSTALLED=()
    TO_INSTALL=()

    local pkg
    for pkg in "${requested[@]}"; do
        if is_pkg_installed "${pkg}"; then
            ALREADY_INSTALLED+=("${pkg}")
        else
            TO_INSTALL+=("${pkg}")
        fi
    done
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
        log_info "Enabling and starting PipeWire/WirePlumber user services..."
        run_cmd systemctl --user enable --now "${user_services[@]}"
    else
        log_warn "User D-Bus session not detected (e.g. TTY/chroot). Enabling units without --now..."
        if ! systemctl --user enable "${user_services[@]}" 2>/dev/null; then
            log_warn "Could not enable user services right now. PipeWire/WirePlumber will start on login, or run manually: systemctl --user enable --now ${user_services[*]}"
        fi
    fi
}

main() {
    log_info "Starting module 03-audio-net.sh (audio, networking, and Bluetooth)."

    local -a pkgs=(
        pipewire
        pipewire-pulse
        pipewire-alsa
        wireplumber
        networkmanager
        bluez
        bluez-utils
    )

    local -a ALREADY_INSTALLED=()
    local -a TO_INSTALL=()
    analyze_packages "${pkgs[@]}"

    local pulse_conflict="none"
    if is_pkg_installed pulseaudio; then
        pulse_conflict="WARNING: 'pulseaudio' is installed and may conflict with pipewire-pulse"
    fi

    local dbus_status="not detected (will fallback to enable without --now)"
    if [[ -n "${XDG_RUNTIME_DIR:-}" && -S "${XDG_RUNTIME_DIR}/bus" ]]; then
        dbus_status="active"
    fi

    printf '\n%b--- Analysis Summary: 03-audio-net.sh ---%b\n' "${BOLD}" "${RESET}"
    printf '  Already installed : %s\n' "${ALREADY_INSTALLED[*]:-none}"
    printf '  To install        : %s\n' "${TO_INSTALL[*]:-none (all already installed)}"
    printf '  System services   : NetworkManager.service, bluetooth.service\n'
    printf '  User services     : pipewire.service, pipewire-pulse.service, wireplumber.service\n'
    printf '  User D-Bus bus    : %s\n' "${dbus_status}"
    printf '  Conflicts         : %s\n' "${pulse_conflict}"
    printf '%b-----------------------------------------%b\n\n' "${BOLD}" "${RESET}"

    if [[ "${DRY_RUN}" -eq 0 && -t 0 ]]; then
        local confirm=""
        read -r -p "Proceed with audio, network, and Bluetooth setup? [Y/n]: " confirm
        if [[ "${confirm}" =~ ^[Nn]$ ]]; then
            log_info "Module 03-audio-net.sh skipped by user."
            return 0
        fi
    fi

    log_info "Installing packages: ${pkgs[*]}"
    run_cmd sudo pacman -S --needed "${pkgs[@]}"

    log_info "Enabling NetworkManager and Bluetooth system services..."
    run_cmd sudo systemctl enable --now NetworkManager.service
    run_cmd sudo systemctl enable --now bluetooth.service

    enable_user_services

    log_ok "Module 03-audio-net.sh complete."
}

main "$@"
