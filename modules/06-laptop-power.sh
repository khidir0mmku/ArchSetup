#!/usr/bin/env bash
set -euo pipefail

# Modul 06 (Opsional): Manajemen daya laptop & catatan konfigurasi suhu/kipas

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

--- Catatan Konfigurasi Suhu & Kipas Laptop ---
1. Profil daya (power-profiles-daemon):
   - Cek profil aktif : powerprofilesctl list
   - Hemat daya       : powerprofilesctl set power-saver
   - Seimbang         : powerprofilesctl set balanced
   - Performa         : powerprofilesctl set performance

2. Pemantauan suhu (opsional):
   - Pasang `lm_sensors` lalu jalankan:
       sudo pacman -S --needed lm_sensors
       sudo sensors-detect
       sensors

3. Kontrol suhu/kipas lanjutan (pilih sesuai kebutuhan & perangkat):
   - CPU Intel        : pertimbangkan `thermald` untuk menghindari throttling agresif.
   - Kipas manual     : `fancontrol` (via pwmconfig) atau `nbfc-linux` jika EC laptop didukung.
   - Alternatif daya  : `tlp` atau `auto-cpufreq` dapat dipakai sebagai PENGGANTI
                        `power-profiles-daemon` (jangan diaktifkan bersamaan karena konflik).

4. Tips laptop hybrid (Intel/AMD + NVIDIA):
   - Pastikan dGPU tidak terus aktif saat idle agar suhu & konsumsi baterai tetap rendah.
   - Periksa ventilasi dan pertimbangkan penggantian thermal paste jika suhu idle tinggi.
-----------------------------------------------
EOF
}

main() {
    log_info "Memulai modul 06-laptop-power.sh (opsional: manajemen daya laptop)."

    if is_laptop; then
        log_info "Perangkat terdeteksi sebagai laptop (baterai/chassis portable ditemukan)."
    else
        log_warn "Perangkat tidak terdeteksi sebagai laptop (tidak ada baterai BAT*)."
    fi

    if [[ "${DRY_RUN}" -eq 0 ]]; then
        if systemctl is-active --quiet tlp.service 2>/dev/null || systemctl is-enabled --quiet tlp.service 2>/dev/null; then
            log_warn "Service 'tlp' terdeteksi aktif/enabled. power-profiles-daemon dapat berkonflik dengan tlp."
        fi
        if systemctl is-active --quiet auto-cpufreq.service 2>/dev/null || systemctl is-enabled --quiet auto-cpufreq.service 2>/dev/null; then
            log_warn "Service 'auto-cpufreq' terdeteksi aktif/enabled. power-profiles-daemon dapat berkonflik dengannya."
        fi
    fi

    if [[ "${DRY_RUN}" -eq 1 ]]; then
        run_cmd sudo pacman -S --needed power-profiles-daemon
        run_cmd sudo systemctl enable --now power-profiles-daemon.service
        print_thermal_notes
        log_ok "Modul 06-laptop-power.sh (dry-run) selesai."
        return 0
    fi

    if [[ -t 0 ]]; then
        local confirm=""
        read -r -p "Pasang dan aktifkan power-profiles-daemon? [y/N]: " confirm
        if [[ ! "${confirm}" =~ ^[Yy]$ ]]; then
            log_info "Instalasi power-profiles-daemon dilewati."
            print_thermal_notes
            return 0
        fi
    else
        log_warn "Input non-interaktif terdeteksi. Melewati modul opsional 06-laptop-power.sh."
        print_thermal_notes
        return 0
    fi

    log_info "Memasang power-profiles-daemon..."
    run_cmd sudo pacman -S --needed power-profiles-daemon
    run_cmd sudo systemctl enable --now power-profiles-daemon.service

    print_thermal_notes
    log_ok "Modul 06-laptop-power.sh selesai."
}

main "$@"
