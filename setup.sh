#!/usr/bin/env bash
set -euo pipefail

# ArchSetup - Modular system foundation script for Arch Linux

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
Usage: $(basename "$0") [OPTIONS]

Main ArchSetup script to run modular system foundation steps for Arch Linux.

Options:
  --all       Run all modules sequentially without the interactive menu
  --dry-run   Simulate commands without modifying the system
  -h, --help  Show this help message

Examples:
  ./setup.sh                  # Interactive menu
  ./setup.sh --all            # Run all modules
  ./setup.sh --all --dry-run  # Simulate all modules
  ./setup.sh --dry-run        # Interactive menu in dry-run mode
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
                log_error "Unknown option: $1"
                usage
                exit 1
                ;;
        esac
        shift
    done
}

# Available modules: "filename|description"
MODULES=(
    "01-base.sh|System update, check/install paru, git, base-devel, stow"
    "02-gpu-driver.sh|Auto-detect GPU via lspci (Intel, AMD, modern & legacy NVIDIA)"
    "03-audio-net.sh|PipeWire, WirePlumber, NetworkManager, BlueZ + systemd"
    "04-wayland-core.sh|Hyprland, XDG portals, Qt Wayland, hyprpolkitagent, wl-clipboard"
    "05-fonts-utils.sh|Nerd/Noto fonts, fastfetch, kitty, fish, nautilus, screenshot tools"
    "06-laptop-power.sh|Optional: power-profiles-daemon & laptop thermal/fan notes"
)

show_banner() {
    printf '%b=== ArchSetup: Modular System Foundation for Arch Linux ===%b\n' "${BOLD}" "${RESET}"
    if [[ "${DRY_RUN}" -eq 1 ]]; then
        log_warn "DRY-RUN mode is enabled: no changes will be made to the system."
    fi
}

check_environment() {
    if [[ "${EUID}" -eq 0 && "${DRY_RUN}" -eq 0 ]]; then
        log_error "Do not run this script as root. Use a regular user with sudo privileges (required for makepkg/paru)."
        exit 1
    fi

    if [[ "${DRY_RUN}" -eq 0 && ! -f /etc/arch-release ]]; then
        log_warn "This system does not appear to be Arch Linux (/etc/arch-release not found)."
        local confirm=""
        if [[ -t 0 ]]; then
            read -r -p "Continue anyway? [y/N]: " confirm
        fi
        if [[ ! "${confirm}" =~ ^[Yy]$ ]]; then
            log_info "Canceled."
            exit 0
        fi
    fi
}

detect_is_laptop() {
    local bat
    for bat in /sys/class/power_supply/BAT*; do
        if [[ -e "${bat}" ]]; then
            return 0
        fi
    done

    if [[ -r /sys/class/dmi/id/chassis_type ]]; then
        local chassis
        chassis="$(< /sys/class/dmi/id/chassis_type)"
        case "${chassis}" in
            8|9|10|14) return 0 ;;
        esac
    fi
    return 1
}

show_system_analysis() {
    local os_name="Unknown"
    if [[ -f /etc/os-release ]]; then
        os_name="$(grep -E '^PRETTY_NAME=' /etc/os-release | head -n 1 | cut -d= -f2- | tr -d '"')"
        os_name="${os_name:-Unknown}"
    fi

    local arch_name kernel_ver
    arch_name="$(uname -m)"
    kernel_ver="$(uname -r)"

    local multilib_status="disabled"
    if [[ -f /etc/pacman.conf ]] && grep -qE '^[[:space:]]*\[multilib\]' /etc/pacman.conf; then
        multilib_status="enabled"
    fi

    local paru_status="not installed"
    if command -v paru >/dev/null 2>&1; then
        paru_status="installed ($(paru --version | head -n 1))"
    fi

    local laptop_status="no (desktop/VM)"
    if detect_is_laptop; then
        laptop_status="yes (battery/laptop chassis detected)"
    fi

    local gpu_summary="lspci not available (pciutils required)"
    if command -v lspci >/dev/null 2>&1; then
        local gpu_lines
        gpu_lines="$(lspci -nn | grep -iE 'VGA|3D|Display' || true)"
        if [[ -n "${gpu_lines}" ]]; then
            gpu_summary=""
            while IFS= read -r line; do
                if [[ -z "${gpu_summary}" ]]; then
                    gpu_summary="${line}"
                else
                    gpu_summary+=$'\n'"                  ${line}"
                fi
            done <<< "${gpu_lines}"
        else
            gpu_summary="none detected"
        fi
    fi

    printf '\n%b--- System Analysis Summary ---%b\n' "${BOLD}" "${RESET}"
    printf '  OS            : %s\n' "${os_name}"
    printf '  Architecture  : %s\n' "${arch_name}"
    printf '  Kernel        : %s\n' "${kernel_ver}"
    printf '  multilib      : %s\n' "${multilib_status}"
    printf '  AUR helper    : paru (%s)\n' "${paru_status}"
    printf '  Laptop        : %s\n' "${laptop_status}"
    printf '  GPU(s)        : %s\n' "${gpu_summary}"
    printf '  Dry-run mode  : %s\n' "$([[ "${DRY_RUN}" -eq 1 ]] && echo "yes" || echo "no")"
    printf '%b-------------------------------%b\n' "${BOLD}" "${RESET}"
}

confirm_execution() {
    local -a files=("$@")

    printf '\n%bPlanned modules to run:%b\n' "${BOLD}" "${RESET}"
    local f
    for f in "${files[@]}"; do
        printf '  - %s\n' "${f}"
    done

    if [[ "${DRY_RUN}" -eq 1 ]]; then
        return 0
    fi

    if [[ ! -t 0 ]]; then
        log_info "Non-interactive input detected; proceeding without confirmation prompt."
        return 0
    fi

    printf '\n'
    local confirm=""
    read -r -p "Proceed with running the selected module(s)? [Y/n]: " confirm
    if [[ "${confirm}" =~ ^[Nn]$ ]]; then
        log_info "Canceled by user."
        return 1
    fi
    return 0
}

run_module() {
    local file="$1"
    local module_path="${MODULES_DIR}/${file}"

    if [[ ! -f "${module_path}" ]]; then
        log_error "Module not found: ${module_path}"
        return 1
    fi

    if [[ ! -x "${module_path}" ]]; then
        log_warn "Module is not executable; running with bash: ${file}"
    fi

    printf '\n%b==> Running module: %s%b\n' "${BOLD}" "${file}" "${RESET}"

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

run_selected_modules() {
    local -a files=("$@")

    if ! confirm_execution "${files[@]}"; then
        return 0
    fi

    local file
    for file in "${files[@]}"; do
        run_module "${file}"
    done
}

interactive_menu() {
    local i=1 entry file desc choice token idx
    local -a selected_files=()
    local -a unique_files=()

    while true; do
        printf '\n%bSelect module(s) to run:%b\n' "${BOLD}" "${RESET}"
        i=1
        for entry in "${MODULES[@]}"; do
            file="${entry%%|*}"
            desc="${entry#*|}"
            printf '  %d) %-22s - %s\n' "${i}" "${file}" "${desc}"
            i=$((i + 1))
        done
        printf '  a) Run all modules\n'
        printf '  q) Quit\n\n'

        read -r -p "Choice (example: 1, 1 3 4, a, q): " choice

        case "${choice}" in
            q|Q)
                log_info "Exiting without running any modules."
                return 0
                ;;
            a|A)
                unique_files=()
                for entry in "${MODULES[@]}"; do
                    unique_files+=("${entry%%|*}")
                done
                run_selected_modules "${unique_files[@]}"
                return 0
                ;;
            "")
                log_warn "Enter module number(s), 'a', or 'q'."
                continue
                ;;
        esac

        selected_files=()
        local valid=1
        # Accept space or comma delimiters
        for token in ${choice//,/ }; do
            if [[ "${token}" =~ ^[0-9]+$ ]] && ((token >= 1 && token <= ${#MODULES[@]})); then
                idx=$((token - 1))
                entry="${MODULES[${idx}]}"
                file="${entry%%|*}"
                selected_files+=("${file}")
            else
                log_error "Invalid choice: ${token}"
                valid=0
                break
            fi
        done

        if [[ "${valid}" -eq 0 || "${#selected_files[@]}" -eq 0 ]]; then
            continue
        fi

        # Deduplicate while preserving order
        unique_files=()
        local seen=""
        for file in "${selected_files[@]}"; do
            if [[ " ${seen} " == *" ${file} "* ]]; then
                continue
            fi
            seen="${seen} ${file}"
            unique_files+=("${file}")
        done

        run_selected_modules "${unique_files[@]}"

        printf '\n'
        log_ok "Selected module(s) finished."
        return 0
    done
}

main() {
    parse_args "$@"
    show_banner
    check_environment
    show_system_analysis

    if [[ "${RUN_ALL}" -eq 1 ]]; then
        local -a all_files=()
        local entry
        for entry in "${MODULES[@]}"; do
            all_files+=("${entry%%|*}")
        done
        run_selected_modules "${all_files[@]}"
        printf '\n'
        log_ok "All modules finished."
    else
        interactive_menu
    fi
}

main "$@"
