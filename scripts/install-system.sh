#!/usr/bin/env bash
#
# SPDX-License-Identifier: GPL-3.0-only

set -euo pipefail

APP_NAME="kde-plasma-pattern-lock"
CONFIG_PATH="/etc/kde-pin-auth.json"
PAM_LINE="auth sufficient pam_exec.so quiet expose_authtok seteuid /usr/local/bin/kde-pin-auth"

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH= cd -- "${SCRIPT_DIR}/.." && pwd)"
STATE_DIR="/var/lib/${APP_NAME}"
BACKUP_DIR="/var/backups/${APP_NAME}/$(date +%Y%m%d-%H%M%S)"
STATE_FILE="${STATE_DIR}/system-install.env"

FORCE_PAM=false
SKIP_PIN_SETUP=false
INSTALL_USER=""

usage() {
    cat <<USAGE
Usage: ./scripts/install-system.sh --user USER [options]

Options:
  --user USER               User whose PIN should be configured
  --skip-pin-setup          Do not run kde-pin-set during installation
  --force-pam-installation  Edit PAM without prompting
  -h, --help                Show this help
USAGE
}

die() {
    printf 'install-system.sh: %s\n' "$*" >&2
    exit 1
}

confirm() {
    local prompt="$1"
    local answer
    printf '%s [y/N] ' "$prompt" >&2
    if ! read -r answer; then
        return 1
    fi
    case "$answer" in
        y|Y|yes|YES) return 0 ;;
        *) return 1 ;;
    esac
}

confirm_step() {
    local prompt="$1"
    if confirm "$prompt"; then
        return 0
    fi
    printf 'Skipped.\n'
    return 1
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

parse_args() {
    while (($#)); do
        case "$1" in
            --user)
                shift
                (($#)) || die "--user requires a value"
                INSTALL_USER="$1"
                ;;
            --skip-pin-setup) SKIP_PIN_SETUP=true ;;
            --force-pam-installation) FORCE_PAM=true ;;
            -h|--help)
                usage
                exit 0
                ;;
            *) die "unknown option: $1" ;;
        esac
        shift
    done
}

resolve_install_user() {
    if (( EUID != 0 )); then
        die "run this script as root via sudo or su"
    fi

    if [[ -z "$INSTALL_USER" ]]; then
        INSTALL_USER="${SUDO_USER:-}"
    fi
    [[ -n "$INSTALL_USER" && "$INSTALL_USER" != "root" ]] || die "--user USER is required when not running through sudo"
    getent passwd "$INSTALL_USER" >/dev/null || die "unknown user: $INSTALL_USER"
}

backup_path() {
    local path="$1"
    local backup="${BACKUP_DIR}${path}"
    if [[ -e "$path" ]]; then
        mkdir -p "$(dirname "$backup")"
        cp -a "$path" "$backup"
    fi
}

install_commands() {
    if ! confirm_step "Install helper commands to /usr/local/bin?"; then
        return
    fi

    backup_path "/usr/local/bin/kde-pin-auth"
    backup_path "/usr/local/bin/kde-pin-set"
    backup_path "/usr/local/bin/kde-pin-test"

    install -m 0755 "${REPO_ROOT}/scripts/kde-pin-auth" /usr/local/bin/kde-pin-auth
    install -m 0755 "${REPO_ROOT}/scripts/kde-pin-set" /usr/local/bin/kde-pin-set
    install -m 0755 "${REPO_ROOT}/scripts/kde-pin-test" /usr/local/bin/kde-pin-test
}

select_pam_file() {
    local candidate
    for candidate in \
        /etc/pam.d/kscreenlocker \
        /etc/pam.d/kde \
        /etc/pam.d/kde-plasma-lockscreen
    do
        if [[ -f "$candidate" ]]; then
            printf '%s\n' "$candidate"
            return
        fi
    done
    printf '%s\n' /etc/pam.d/common-auth
}

write_pam_with_line() {
    local pam_file="$1"
    local tmp_file
    tmp_file="$(mktemp)"
    python3 - "$pam_file" "$PAM_LINE" >"$tmp_file" <<'PY'
import sys

path, line = sys.argv[1], sys.argv[2]
with open(path, "r", encoding="utf-8") as handle:
    lines = handle.read().splitlines()

if line in lines:
    output = lines
else:
    output = []
    inserted = False
    for item in lines:
        if not inserted and item.startswith("# here are the per-package modules"):
            output.append(line)
            inserted = True
        output.append(item)
    if not inserted:
        for index, item in enumerate(output):
            if item.startswith("auth") and "pam_" in item:
                output.insert(index, line)
                inserted = True
                break
    if not inserted:
        output.append(line)

sys.stdout.write("\n".join(output) + "\n")
PY
    install -m 0644 "$tmp_file" "$pam_file"
    rm -f "$tmp_file"
}

install_pam_line() {
    local pam_file
    pam_file="$(select_pam_file)"
    PAM_FILE="$pam_file"

    if grep -Fqx "$PAM_LINE" "$pam_file"; then
        printf 'PAM line already installed in %s\n' "$pam_file"
        return
    fi

    if [[ "$pam_file" == "/etc/pam.d/common-auth" ]]; then
        printf 'Warning: no KDE-specific PAM file was found; using /etc/pam.d/common-auth.\n' >&2
    fi

    if [[ "$FORCE_PAM" != true ]] && ! confirm "Install PIN unlock PAM line into ${pam_file}?"; then
        printf 'Add this line manually before the normal password modules if desired:\n%s\n' "$PAM_LINE"
        return
    fi

    backup_path "$pam_file"
    write_pam_with_line "$pam_file"
}

run_pin_setup() {
    local pin_set_command="/usr/local/bin/kde-pin-set"

    if [[ "$SKIP_PIN_SETUP" == true ]]; then
        printf 'Skipping PIN setup. Run kde-pin-set as root later.\n'
        return
    fi

    if [[ ! -x "$pin_set_command" ]]; then
        pin_set_command="${REPO_ROOT}/scripts/kde-pin-set"
    fi
    [[ -x "$pin_set_command" ]] || die "PIN setup command is not executable: $pin_set_command"

    if [[ -f "$CONFIG_PATH" ]]; then
        if ! confirm_step "Update existing PIN config at ${CONFIG_PATH} for ${INSTALL_USER}?"; then
            return
        fi
        backup_path "$CONFIG_PATH"
        printf 'Update PIN for %s.\n' "$INSTALL_USER"
        "$pin_set_command" --user "$INSTALL_USER"
        return
    fi

    if ! confirm_step "Set initial PIN for ${INSTALL_USER}?"; then
        return
    fi

    printf 'Set initial PIN for %s.\n' "$INSTALL_USER"
    "$pin_set_command" --user "$INSTALL_USER"
}

fix_config_permissions() {
    if [[ ! -f "$CONFIG_PATH" ]]; then
        return
    fi

    if ! confirm_step "Set ${CONFIG_PATH} ownership to root:root and mode to 0644?"; then
        return
    fi

    chown root:root "$CONFIG_PATH"
    chmod 0644 "$CONFIG_PATH"
}

write_state() {
    if ! confirm_step "Write system installer state to ${STATE_FILE}?"; then
        return
    fi

    mkdir -p "$STATE_DIR"
    chmod 700 "$STATE_DIR"
    {
        printf 'BACKUP_DIR=%s\n' "$BACKUP_DIR"
        printf 'PAM_FILE=%s\n' "${PAM_FILE:-}"
        printf 'CONFIG_PATH=%s\n' "$CONFIG_PATH"
        printf 'INSTALL_USER=%s\n' "$INSTALL_USER"
    } >"$STATE_FILE"
    chmod 600 "$STATE_FILE"
}

main() {
    parse_args "$@"
    require_command getent
    require_command install
    require_command mktemp
    require_command python3

    resolve_install_user
    install_commands
    run_pin_setup
    fix_config_permissions
    install_pam_line
    write_state

    printf 'Installed system files for %s.\n' "$APP_NAME"
}

main "$@"
