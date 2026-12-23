#!/usr/bin/env bash
set -euo pipefail

# Module 04: Core Wayland & Hyprland foundation (no dotfile appearance changes)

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

main() {
    log_info "Starting module 04-wayland-core.sh (core Wayland/Hyprland foundation)."

    local -a pkgs=(
        hyprland
        xdg-desktop-portal-hyprland
        xdg-desktop-portal-gtk
        qt5-wayland
        qt6-wayland
        hyprpolkitagent
        wl-clipboard
    )

    local -a ALREADY_INSTALLED=()
    local -a TO_INSTALL=()
    analyze_packages "${pkgs[@]}"

    printf '\n%b--- Analysis Summary: 04-wayland-core.sh ---%b\n' "${BOLD}" "${RESET}"
    printf '  Already installed : %s\n' "${ALREADY_INSTALLED[*]:-none}"
    printf '  To install        : %s\n' "${TO_INSTALL[*]:-none (all already installed)}"
    printf '  Dotfiles touched  : no\n'
    printf '%b--------------------------------------------%b\n\n' "${BOLD}" "${RESET}"

    if [[ "${DRY_RUN}" -eq 0 && -t 0 ]]; then
        local confirm=""
        read -r -p "Proceed with core Wayland/Hyprland installation? [Y/n]: " confirm
        if [[ "${confirm}" =~ ^[Nn]$ ]]; then
            log_info "Module 04-wayland-core.sh skipped by user."
            return 0
        fi
    fi

    log_info "Installing core Wayland/Hyprland packages: ${pkgs[*]}"
    run_cmd sudo pacman -S --needed "${pkgs[@]}"

    log_info "No appearance or dotfile configurations were modified."
    log_info "Note: enable 'systemctl --user enable --now hyprpolkitagent' or launch it from your Hyprland dotfiles (e.g. MinimalDots)."

    log_ok "Module 04-wayland-core.sh complete."
}

main "$@"
