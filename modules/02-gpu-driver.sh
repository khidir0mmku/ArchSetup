#!/usr/bin/env bash
set -euo pipefail

# Module 02: Auto-detect GPU via lspci and install drivers (Intel, AMD, modern & legacy NVIDIA) for Arch Linux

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

is_multilib_enabled() {
    [[ -f /etc/pacman.conf ]] && grep -qE '^[[:space:]]*\[multilib\]' /etc/pacman.conf
}

is_pkg_installed() {
    local pkg="$1"
    command -v pacman >/dev/null 2>&1 && pacman -Qq "${pkg}" >/dev/null 2>&1
}

pkg_in_repo() {
    local pkg="$1"
    command -v pacman >/dev/null 2>&1 && pacman -Si "${pkg}" >/dev/null 2>&1
}

split_installed_missing() {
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

detect_kernel_headers() {
    local -a headers=()
    if command -v pacman >/dev/null 2>&1; then
        local k
        for k in linux linux-lts linux-zen linux-hardened; do
            if pacman -Qq "${k}" >/dev/null 2>&1; then
                headers+=("${k}-headers")
            fi
        done
    fi
    if [[ "${#headers[@]}" -eq 0 ]]; then
        headers=("linux-headers")
    fi
    printf '%s\n' "${headers[@]}"
}

install_intel() {
    local -a pkgs=("$@")
    log_info "Installing Intel GPU packages: ${pkgs[*]}"
    run_cmd sudo pacman -S --needed "${pkgs[@]}"
    log_info "Note for older Intel GPUs (pre-Broadwell / Gen7 or earlier): install 'libva-intel-driver' if VA-API does not work."
}

install_amd() {
    local -a pkgs=("$@")
    log_info "Installing AMD GPU packages: ${pkgs[*]}"
    run_cmd sudo pacman -S --needed "${pkgs[@]}"
}

install_nvidia_legacy() {
    local gpu_line="$1"
    local -a headers=()
    mapfile -t headers < <(detect_kernel_headers)

    log_warn "Legacy NVIDIA GPU detected: ${gpu_line}"
    log_warn "GPUs such as GeForce 930MX (GM108) / Kepler / early Maxwell are NO longer supported by the latest NVIDIA driver."
    log_warn "Make sure your installed kernel version is compatible with DKMS before installing."

    local -a aur_pkgs=(nvidia-470xx-dkms nvidia-470xx-utils)
    if is_multilib_enabled; then
        aur_pkgs+=(lib32-nvidia-470xx-utils)
    fi

    if [[ "${DRY_RUN}" -eq 1 ]]; then
        log_info "[DRY-RUN] Would prompt for user confirmation before installing legacy NVIDIA drivers:"
        printf '[DRY-RUN] Option 1 (AUR/paru): sudo pacman -S --needed %s && paru -S --needed %s\n' "${headers[*]}" "${aur_pkgs[*]}"
        printf '[DRY-RUN] Option 2: Skip legacy NVIDIA driver installation\n'
        return 0
    fi

    if [[ ! -t 0 ]]; then
        log_warn "Non-interactive input detected. Skipping legacy NVIDIA driver installation for safety."
        return 0
    fi

    printf '\nSelect an action for legacy NVIDIA:\n'
    printf '  1) Install %s (via paru/AUR)\n' "${aur_pkgs[*]}"
    printf '  2) Skip (keep nouveau / configure manually later)\n\n'

    local choice=""
    read -r -p "Enter choice [1/2] (default: 2): " choice
    choice="${choice:-2}"

    case "${choice}" in
        1)
            local confirm=""
            read -r -p "Confirm installing ${headers[*]} + ${aur_pkgs[*]} from the AUR? [y/N]: " confirm
            if [[ ! "${confirm}" =~ ^[Yy]$ ]]; then
                log_info "Legacy NVIDIA (nvidia-470xx-dkms) installation canceled."
                return 0
            fi
            if ! command -v paru >/dev/null 2>&1; then
                log_error "paru is not installed. Run modules/01-base.sh first."
                return 1
            fi
            run_cmd sudo pacman -S --needed "${headers[@]}"
            run_cmd paru -S --needed "${aur_pkgs[@]}"
            log_ok "Legacy NVIDIA (470xx) drivers installed."
            ;;
        2)
            log_info "Legacy NVIDIA driver installation skipped."
            ;;
        *)
            log_warn "Invalid choice (${choice}). Legacy NVIDIA driver installation skipped."
            ;;
    esac

    log_info "Wayland + legacy NVIDIA note: add 'nvidia-drm.modeset=1' to your kernel parameters when using the proprietary driver."
}

install_nvidia_modern() {
    local -a pkgs=("$@")

    if [[ "${DRY_RUN}" -eq 1 ]]; then
        printf '[DRY-RUN] sudo pacman -S --needed %s\n' "${pkgs[*]}"
        log_info "Note: ensure 'nvidia-drm.modeset=1' is set in your kernel parameters for Hyprland/Wayland."
        return 0
    fi

    run_cmd sudo pacman -S --needed "${pkgs[@]}"
    log_ok "Modern NVIDIA drivers installed."
    log_info "Note: ensure 'nvidia-drm.modeset=1' is set in your kernel parameters for Hyprland/Wayland."
}

main() {
    log_info "Starting module 02-gpu-driver.sh (automatic GPU detection)."

    if ! command -v lspci >/dev/null 2>&1; then
        printf '\n%b--- Analysis Summary: 02-gpu-driver.sh ---%b\n' "${BOLD}" "${RESET}"
        printf '  lspci             : not found (pciutils must be installed first)\n'
        printf '  Next step         : install pciutils, then detect GPUs via lspci\n'
        printf '%b------------------------------------------%b\n\n' "${BOLD}" "${RESET}"

        if [[ "${DRY_RUN}" -eq 1 ]]; then
            printf '[DRY-RUN] sudo pacman -S --needed pciutils\n'
            printf '[DRY-RUN] lspci -nn | grep -iE "VGA|3D|Display"\n'
            log_ok "Module 02-gpu-driver.sh (dry-run) complete."
            return 0
        fi
        log_info "Installing pciutils..."
        run_cmd sudo pacman -S --needed pciutils
    fi

    local gpu_output
    gpu_output="$(lspci -nn | grep -iE 'VGA|3D|Display' || true)"

    if [[ -z "${gpu_output}" ]]; then
        log_warn "No VGA/3D/Display GPUs were detected via lspci."
        return 0
    fi

    local found_intel=0 found_amd=0 found_nvidia=0
    local nvidia_line=""
    local nvidia_is_legacy=0

    while IFS= read -r line; do
        if printf '%s\n' "${line}" | grep -qiE '\bintel\b'; then
            found_intel=1
        fi
        if printf '%s\n' "${line}" | grep -qiE '\b(amd|radeon|ati)\b|advanced micro devices'; then
            found_amd=1
        fi
        if printf '%s\n' "${line}" | grep -qiE '\bnvidia\b'; then
            found_nvidia=1
            nvidia_line="${line}"
        fi
    done <<< "${gpu_output}"

    local -a intel_pkgs=()
    local -a amd_pkgs=()
    local -a nvidia_modern_pkgs=()
    local -a fallback_pkgs=()
    local -a all_planned_pkgs=()
    local -a headers=()
    mapfile -t headers < <(detect_kernel_headers)

    if [[ "${found_intel}" -eq 1 ]]; then
        intel_pkgs=(mesa vulkan-intel intel-media-driver)
        if is_multilib_enabled; then
            intel_pkgs+=(lib32-mesa lib32-vulkan-intel)
        fi
        all_planned_pkgs+=("${intel_pkgs[@]}")
    fi

    if [[ "${found_amd}" -eq 1 ]]; then
        amd_pkgs=(mesa vulkan-radeon)
        if is_multilib_enabled; then
            amd_pkgs+=(lib32-mesa lib32-vulkan-radeon)
        fi
        all_planned_pkgs+=("${amd_pkgs[@]}")
    fi

    if [[ "${found_nvidia}" -eq 1 ]]; then
        # Legacy NVIDIA pattern (Kepler, early Maxwell including GeForce 930MX/GM108, etc.)
        local legacy_regex='(930MX|940MX|920MX|930M|940M|920M|8[0-9]{2}M|7[0-9]{2}M|6[0-9]{2}M|GT[[:space:]]*[67][0-9]{2}|GTX[[:space:]]*[67][0-9]{2}|GM108|GM107|GK[0-9]+|Kepler|Quadro[[:space:]]*K[0-9]+|Tesla[[:space:]]*K[0-9]+)'
        if printf '%s\n' "${nvidia_line}" | grep -qiE "${legacy_regex}"; then
            nvidia_is_legacy=1
        else
            local driver_pkg="nvidia-open-dkms"
            if ! pkg_in_repo "nvidia-open-dkms" && pkg_in_repo "nvidia-dkms"; then
                driver_pkg="nvidia-dkms"
            fi
            nvidia_modern_pkgs=("${headers[@]}" "${driver_pkg}" nvidia-utils egl-wayland)
            if is_multilib_enabled; then
                nvidia_modern_pkgs+=(lib32-nvidia-utils)
            fi
            all_planned_pkgs+=("${nvidia_modern_pkgs[@]}")
        fi
    fi

    if [[ "${found_intel}" -eq 0 && "${found_amd}" -eq 0 && "${found_nvidia}" -eq 0 ]]; then
        fallback_pkgs=(mesa)
        all_planned_pkgs+=("${fallback_pkgs[@]}")
    fi

    # Deduplicate planned package list for display
    local -a unique_planned=()
    local seen="" pkg
    for pkg in "${all_planned_pkgs[@]}"; do
        if [[ " ${seen} " == *" ${pkg} "* ]]; then
            continue
        fi
        seen+=" ${pkg}"
        unique_planned+=("${pkg}")
    done

    local -a ALREADY_INSTALLED=()
    local -a TO_INSTALL=()
    if [[ "${#unique_planned[@]}" -gt 0 ]]; then
        split_installed_missing "${unique_planned[@]}"
    fi

    printf '\n%b--- Analysis Summary: 02-gpu-driver.sh ---%b\n' "${BOLD}" "${RESET}"
    printf '  Detected GPU(s)   :\n'
    while IFS= read -r line; do
        printf '    - %s\n' "${line}"
    done <<< "${gpu_output}"
    printf '  multilib          : %s\n' "$(is_multilib_enabled && echo "enabled" || echo "disabled")"
    printf '  Kernel headers    : %s\n' "${headers[*]}"
    if [[ "${found_intel}" -eq 1 && "${found_nvidia}" -eq 1 ]] || [[ "${found_amd}" -eq 1 && "${found_nvidia}" -eq 1 ]]; then
        printf '  Hybrid GPU        : yes (both GPUs will be handled)\n'
    fi
    if [[ "${found_nvidia}" -eq 1 && "${nvidia_is_legacy}" -eq 1 ]]; then
        printf '  NVIDIA profile    : legacy (requires separate confirmation for nvidia-470xx-dkms)\n'
    elif [[ "${found_nvidia}" -eq 1 ]]; then
        printf '  NVIDIA profile    : modern\n'
    fi
    printf '  Already installed : %s\n' "${ALREADY_INSTALLED[*]:-none}"
    printf '  To install (repo) : %s\n' "${TO_INSTALL[*]:-none}"
    printf '%b------------------------------------------%b\n\n' "${BOLD}" "${RESET}"

    if [[ "${DRY_RUN}" -eq 0 && -t 0 && "${#unique_planned[@]}" -gt 0 ]]; then
        local confirm=""
        read -r -p "Proceed with GPU driver installation? [Y/n]: " confirm
        if [[ "${confirm}" =~ ^[Nn]$ ]]; then
            log_info "Repository GPU driver installation skipped by user."
            if [[ "${found_nvidia}" -eq 1 && "${nvidia_is_legacy}" -eq 1 ]]; then
                install_nvidia_legacy "${nvidia_line}"
            fi
            return 0
        fi
    fi

    # Evaluate independently so hybrid setups (e.g. Intel + NVIDIA) are both handled
    if [[ "${found_intel}" -eq 1 ]]; then
        install_intel "${intel_pkgs[@]}"
    fi

    if [[ "${found_amd}" -eq 1 ]]; then
        install_amd "${amd_pkgs[@]}"
    fi

    if [[ "${found_nvidia}" -eq 1 ]]; then
        if [[ "${nvidia_is_legacy}" -eq 1 ]]; then
            install_nvidia_legacy "${nvidia_line}"
        else
            install_nvidia_modern "${nvidia_modern_pkgs[@]}"
        fi
    fi

    if [[ "${#fallback_pkgs[@]}" -gt 0 ]]; then
        log_warn "GPU vendor was not recognized automatically (likely a VM / virtio / llvmpipe). Installing mesa as fallback."
        run_cmd sudo pacman -S --needed "${fallback_pkgs[@]}"
    fi

    log_ok "Module 02-gpu-driver.sh complete."
}

main "$@"
