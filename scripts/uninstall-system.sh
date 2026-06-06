#!/usr/bin/env bash
#
# SPDX-License-Identifier: GPL-3.0-only

set -euo pipefail

APP_NAME="kde-plasma-pattern-lock"
PAM_LINE="auth sufficient pam_exec.so quiet expose_authtok seteuid /usr/local/bin/kde-pin-auth"
CONFIG_PATH="/etc/kde-pin-auth.json"
STATE_DIR="/var/lib/${APP_NAME}"
STATE_FILE="${STATE_DIR}/system-install.env"
UNINSTALL_BACKUP_DIR="/var/backups/${APP_NAME}/uninstall-$(date +%Y%m%d-%H%M%S)"

FORCE=false
REMOVE_CONFIG=false

usage() {
    cat <<USAGE
Usage: ./scripts/uninstall-system.sh [options]

Options:
  --force         Do not ask for confirmation
  --remove-config Remove /etc/kde-pin-auth.json if no backup is restored
  -h, --help      Show this help
USAGE
}

die() {
    printf 'uninstall-system.sh: %s\n' "$*" >&2
    exit 1
}

confirm() {
    local prompt="$1"
    local answer
    [[ "$FORCE" == true ]] && return 0
    printf '%s [y/N] ' "$prompt" >&2
    if ! read -r answer; then
        return 1
    fi
    case "$answer" in
        y|Y|yes|YES) return 0 ;;
        *) return 1 ;;
    esac
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

parse_args() {
    while (($#)); do
        case "$1" in
            --force) FORCE=true ;;
            --remove-config) REMOVE_CONFIG=true ;;
            -h|--help)
                usage
                exit 0
                ;;
            *) die "unknown option: $1" ;;
        esac
        shift
    done
}

require_root() {
    (( EUID == 0 )) || die "run this script as root via sudo or su"
}

load_state() {
    local key value

    [[ -f "$STATE_FILE" ]] || return 0
    while IFS='=' read -r key value; do
        case "$key" in
            BACKUP_DIR)
                if [[ "$value" == "/var/backups/${APP_NAME}/"* ]]; then
                    BACKUP_DIR="$value"
                fi
                ;;
            PAM_FILE)
                if [[ "$value" == /etc/pam.d/* ]]; then
                    PAM_FILE="$value"
                fi
                ;;
            CONFIG_PATH)
                if [[ "$value" == "/etc/kde-pin-auth.json" ]]; then
                    CONFIG_PATH="$value"
                fi
                ;;
        esac
    done <"$STATE_FILE"
}

backup_path() {
    local path="$1"
    local backup="${UNINSTALL_BACKUP_DIR}${path}"
    if [[ -e "$path" ]]; then
        mkdir -p "$(dirname "$backup")"
        cp -a "$path" "$backup"
    fi
}

restore_or_remove_command() {
    local path="$1"
    local backup="${BACKUP_DIR:-}${path}"

    if [[ -n "${BACKUP_DIR:-}" && -e "$backup" ]]; then
        if confirm "Restore ${path} from installer backup?"; then
            install -m 0755 "$backup" "$path"
            printf 'Restored %s from backup.\n' "$path"
        fi
    elif [[ -e "$path" ]]; then
        if confirm "Remove ${path}?"; then
            backup_path "$path"
            rm -f "$path"
            printf 'Removed %s.\n' "$path"
        fi
    fi
}

find_pam_file_with_line() {
    local candidate
    for candidate in \
        "${PAM_FILE:-}" \
        /etc/pam.d/kscreenlocker \
        /etc/pam.d/kde \
        /etc/pam.d/kde-plasma-lockscreen \
        /etc/pam.d/common-auth
    do
        [[ -n "$candidate" && -f "$candidate" ]] || continue
        if grep -Fqx "$PAM_LINE" "$candidate"; then
            printf '%s\n' "$candidate"
            return
        fi
    done
}

remove_pam_line() {
    local pam_file tmp_file
    pam_file="$(find_pam_file_with_line || true)"
    [[ -n "$pam_file" ]] || return 0

    if ! confirm "Remove PIN unlock PAM line from ${pam_file}?"; then
        printf 'Leaving PAM unchanged.\n'
        return
    fi

    backup_path "$pam_file"
    tmp_file="$(mktemp)"
    python3 - "$pam_file" "$PAM_LINE" >"$tmp_file" <<'PY'
import sys

path, line = sys.argv[1], sys.argv[2]
with open(path, "r", encoding="utf-8") as handle:
    lines = handle.read().splitlines()

sys.stdout.write("\n".join(item for item in lines if item != line) + "\n")
PY
    install -m 0644 "$tmp_file" "$pam_file"
    rm -f "$tmp_file"
    printf 'Removed PIN PAM line from %s.\n' "$pam_file"
}

restore_or_remove_config() {
    local backup="${BACKUP_DIR:-}${CONFIG_PATH}"

    if [[ -n "${BACKUP_DIR:-}" && -e "$backup" ]]; then
        if confirm "Restore ${CONFIG_PATH} from installer backup?"; then
            install -m 0644 "$backup" "$CONFIG_PATH"
            chown root:root "$CONFIG_PATH"
            printf 'Restored %s from backup.\n' "$CONFIG_PATH"
        fi
    elif [[ "$REMOVE_CONFIG" == true && -e "$CONFIG_PATH" ]]; then
        if confirm "Remove ${CONFIG_PATH}?"; then
            backup_path "$CONFIG_PATH"
            rm -f "$CONFIG_PATH"
            printf 'Removed %s.\n' "$CONFIG_PATH"
        fi
    else
        printf 'Leaving %s in place.\n' "$CONFIG_PATH"
    fi
}

remove_state() {
    if [[ -f "$STATE_FILE" ]] && confirm "Remove system installer state file ${STATE_FILE}?"; then
        rm -f "$STATE_FILE"
    fi
}

main() {
    parse_args "$@"
    require_root
    require_command grep
    require_command install
    require_command mktemp
    require_command python3

    load_state
    restore_or_remove_command /usr/local/bin/kde-pin-auth
    restore_or_remove_command /usr/local/bin/kde-pin-set
    restore_or_remove_command /usr/local/bin/kde-pin-test
    remove_pam_line
    restore_or_remove_config
    remove_state
}

main "$@"
