#!/usr/bin/env bash
set -euo pipefail

# Module 06 (Optional): Laptop power management and thermal/fan configuration notes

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

is_laptop() {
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

print_thermal_notes() {
    cat <<'EOF'

--- Laptop Thermal & Fan Configuration Notes ---
1. Power profiles (power-profiles-daemon):
   - List profiles : powerprofilesctl list
   - Power saver   : powerprofilesctl set power-saver
   - Balanced      : powerprofilesctl set balanced
   - Performance   : powerprofilesctl set performance

2. Temperature monitoring (optional):
   - Install `lm_sensors` and run:
       sudo pacman -S --needed lm_sensors
       sudo sensors-detect
       sensors

3. Advanced thermal/fan control (choose based on your hardware):
   - Intel CPUs       : consider `thermald` to avoid aggressive throttling.
   - Manual fan curve : `fancontrol` (via pwmconfig) or `nbfc-linux` if your EC is supported.
   - Alternatives     : `tlp` or `auto-cpufreq` can REPLACE `power-profiles-daemon`
                        (do not enable them together, as they will conflict).

4. Hybrid laptop tips (Intel/AMD + NVIDIA):
   - Ensure the dGPU does not stay powered on while idle to keep temps and battery drain low.
   - Keep vents clean and consider repasting if idle temperatures remain high.
------------------------------------------------
EOF
}

main() {
    log_info "Starting module 06-laptop-power.sh (optional: laptop power management)."

    local laptop_status="no (no BAT* battery or laptop chassis detected)"
    if is_laptop; then
        laptop_status="yes (battery/laptop chassis detected)"
    fi

    local ppd_status="not installed"
    if is_pkg_installed power-profiles-daemon; then
        ppd_status="already installed"
    fi

    local conflicts=()
    if command -v systemctl >/dev/null 2>&1; then
        if systemctl is-active --quiet tlp.service 2>/dev/null || systemctl is-enabled --quiet tlp.service 2>/dev/null; then
            conflicts+=("tlp.service")
        fi
        if systemctl is-active --quiet auto-cpufreq.service 2>/dev/null || systemctl is-enabled --quiet auto-cpufreq.service 2>/dev/null; then
            conflicts+=("auto-cpufreq.service")
        fi
    fi

    printf '\n%b--- Analysis Summary: 06-laptop-power.sh ---%b\n' "${BOLD}" "${RESET}"
    printf '  Laptop detected       : %s\n' "${laptop_status}"
    printf '  power-profiles-daemon : %s\n' "${ppd_status}"
    printf '  System service        : power-profiles-daemon.service\n'
    if [[ "${#conflicts[@]}" -gt 0 ]]; then
        printf '  Conflicts detected    : %s (may conflict with power-profiles-daemon)\n' "${conflicts[*]}"
    else
        printf '  Conflicts detected    : none\n'
    fi
    printf '%b--------------------------------------------%b\n\n' "${BOLD}" "${RESET}"

    if [[ "${DRY_RUN}" -eq 1 ]]; then
        run_cmd sudo pacman -S --needed power-profiles-daemon
        run_cmd sudo systemctl enable --now power-profiles-daemon.service
        print_thermal_notes
        log_ok "Module 06-laptop-power.sh (dry-run) complete."
        return 0
    fi

    if [[ -t 0 ]]; then
        local confirm=""
        read -r -p "Install and enable power-profiles-daemon? [y/N]: " confirm
        if [[ ! "${confirm}" =~ ^[Yy]$ ]]; then
            log_info "power-profiles-daemon installation skipped."
            print_thermal_notes
            return 0
        fi
    else
        log_warn "Non-interactive input detected. Skipping optional module 06-laptop-power.sh."
        print_thermal_notes
        return 0
    fi

    log_info "Installing power-profiles-daemon..."
    run_cmd sudo pacman -S --needed power-profiles-daemon
    run_cmd sudo systemctl enable --now power-profiles-daemon.service

    print_thermal_notes
    log_ok "Module 06-laptop-power.sh complete."
}

main "$@"
