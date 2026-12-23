#!/usr/bin/env bash
set -euo pipefail

# Module 01: System update and base tools (paru, git, base-devel, stow) for Arch Linux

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

install_paru() {
    if command -v paru >/dev/null 2>&1; then
        log_ok "paru is already installed ($(paru --version | head -n 1))."
        return 0
    fi

    if command -v pacman >/dev/null 2>&1 && pacman -Si paru >/dev/null 2>&1; then
        log_info "Installing paru from pacman repositories..."
        run_cmd sudo pacman -S --needed paru
        log_ok "paru installed successfully."
        return 0
    fi

    log_info "paru is not installed and was not found in pacman repositories. Building from AUR..."
    if [[ "${DRY_RUN}" -eq 1 ]]; then
        printf '[DRY-RUN] git clone --depth 1 https://aur.archlinux.org/paru.git <tmpdir>/paru\n'
        printf '[DRY-RUN] (cd <tmpdir>/paru && makepkg -si --needed)\n'
        printf '[DRY-RUN] rm -rf <tmpdir>\n'
        return 0
    fi

    if [[ "${EUID}" -eq 0 ]]; then
        log_error "Cannot run makepkg as root. Please run this script as a regular user."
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
    log_ok "paru was built and installed from the AUR."
}

main() {
    log_info "Starting module 01-base.sh (base system foundation)."

    local -a base_pkgs=(git base-devel stow)
    local -a ALREADY_INSTALLED=()
    local -a TO_INSTALL=()
    analyze_packages "${base_pkgs[@]}"

    local paru_action="install (AUR build or pacman repo)"
    if command -v paru >/dev/null 2>&1; then
        paru_action="already installed ($(paru --version | head -n 1))"
    elif command -v pacman >/dev/null 2>&1 && pacman -Si paru >/dev/null 2>&1; then
        paru_action="install from pacman repository"
    fi

    printf '\n%b--- Analysis Summary: 01-base.sh ---%b\n' "${BOLD}" "${RESET}"
    printf '  System update     : sudo pacman -Syu\n'
    printf '  Already installed : %s\n' "${ALREADY_INSTALLED[*]:-none}"
    printf '  To install        : %s\n' "${TO_INSTALL[*]:-none (all already installed)}"
    printf '  paru (AUR helper) : %s\n' "${paru_action}"
    printf '%b------------------------------------%b\n\n' "${BOLD}" "${RESET}"

    if [[ "${DRY_RUN}" -eq 0 && -t 0 ]]; then
        local confirm=""
        read -r -p "Proceed with system update and base tool installation? [Y/n]: " confirm
        if [[ "${confirm}" =~ ^[Nn]$ ]]; then
            log_info "Module 01-base.sh skipped by user."
            return 0
        fi
    fi

    log_info "Updating package database and system..."
    run_cmd sudo pacman -Syu

    log_info "Installing base packages: ${base_pkgs[*]}"
    run_cmd sudo pacman -S --needed "${base_pkgs[@]}"

    install_paru

    log_ok "Module 01-base.sh complete."
}

main "$@"
