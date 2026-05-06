#!/usr/bin/env bash
#
# SPDX-License-Identifier: GPL-3.0-only

set -euo pipefail

APP_NAME="kde-plasma-pattern-lock"
PAM_LINE="auth sufficient pam_exec.so quiet expose_authtok seteuid /usr/local/bin/kde-pin-auth"
CONFIG_PATH="/etc/kde-pin-auth.json"
FORCE=false
REMOVE_CONFIG=false

usage() {
    cat <<USAGE
Usage: ./scripts/uninstall.sh [options]

Options:
  --force          Do not ask for confirmation
  --remove-config  Remove /etc/kde-pin-auth.json
  -h, --help       Show this help
USAGE
}

die() {
    printf 'uninstall.sh: %s\n' "$*" >&2
    exit 1
}

confirm() {
    local prompt="$1"
    local answer
    [[ "$FORCE" == true ]] && return 0
    printf '%s [y/N] ' "$prompt" >&2
    read -r answer
    case "$answer" in
        y|Y|yes|YES) return 0 ;;
        *) return 1 ;;
    esac
}

as_root() {
    if (( EUID == 0 )); then
        "$@"
    else
        sudo "$@"
    fi
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

require_sudo() {
    if (( EUID == 0 )); then
        return
    fi
    require_command sudo
    sudo -v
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

resolve_install_user() {
    if (( EUID == 0 )); then
        die "run this as the desktop user without sudo; the uninstaller asks for sudo when needed"
    fi

    INSTALL_USER="${USER:-$(id -un)}"
    INSTALL_HOME="$(getent passwd "$INSTALL_USER" | cut -d: -f6)"
    [[ -n "$INSTALL_HOME" ]] || die "could not resolve home for $INSTALL_USER"

    UI_PARENT="${INSTALL_HOME}/.local/share/plasma/shells"
    UI_TARGET="${UI_PARENT}/org.kde.plasma.desktop"
    STATE_DIR="${INSTALL_HOME}/.local/state/${APP_NAME}"
    STATE_FILE="${STATE_DIR}/install.env"

    load_state
}

load_state() {
    local key value

    [[ -f "$STATE_FILE" ]] || return
    while IFS='=' read -r key value; do
        case "$key" in
            BACKUP_DIR)
                if [[ "$value" == "${STATE_DIR}/backups/"* ]]; then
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

restore_or_remove_command() {
    local path="$1"
    local backup="${BACKUP_DIR:-}/system${path}"
    require_sudo

    if [[ -n "${BACKUP_DIR:-}" && -e "$backup" ]]; then
        as_root install -m 0755 "$backup" "$path"
        printf 'Restored %s from backup.\n' "$path"
    elif as_root test -e "$path"; then
        as_root rm -f "$path"
        printf 'Removed %s.\n' "$path"
    fi
}

restore_ui() {
    local backup="${BACKUP_DIR:-}/ui/org.kde.plasma.desktop"
    if [[ -n "${BACKUP_DIR:-}" && -d "$backup" ]]; then
        rm -rf "$UI_TARGET"
        mkdir -p "$UI_PARENT"
        cp -a "$backup" "$UI_PARENT/"
        printf 'Restored Plasma shell override from backup.\n'
    elif [[ -f "${UI_TARGET}/.kde-pin-lock-installed" ]]; then
        rm -rf "$UI_TARGET"
        printf 'Removed Plasma shell override installed by %s.\n' "$APP_NAME"
    else
        printf 'No owned Plasma shell override found; leaving %s unchanged.\n' "$UI_TARGET"
    fi
}

remove_pam_line() {
    local pam_file="${PAM_FILE:-/etc/pam.d/common-auth}"
    local tmp_file

    if ! as_root test -f "$pam_file"; then
        return
    fi
    if ! as_root grep -Fqx "$PAM_LINE" "$pam_file"; then
        printf 'No PIN PAM line found in %s.\n' "$pam_file"
        return
    fi
    if ! confirm "Remove PIN unlock PAM line from ${pam_file}?"; then
        printf 'Leaving PAM unchanged.\n'
        return
    fi

    require_sudo
    tmp_file="$(mktemp)"
    grep -Fvx "$PAM_LINE" "$pam_file" >"$tmp_file"
    as_root install -m 0644 "$tmp_file" "$pam_file"
    rm -f "$tmp_file"
    printf 'Removed PIN PAM line from %s.\n' "$pam_file"
}

remove_config() {
    if [[ "$REMOVE_CONFIG" != true ]]; then
        printf 'Leaving %s in place. Use --remove-config to remove it.\n' "$CONFIG_PATH"
        return
    fi
    if ! as_root test -e "$CONFIG_PATH"; then
        return
    fi
    if confirm "Remove ${CONFIG_PATH}?"; then
        require_sudo
        as_root rm -f "$CONFIG_PATH"
        printf 'Removed %s.\n' "$CONFIG_PATH"
    fi
}

main() {
    parse_args "$@"
    require_command getent
    require_command grep
    require_command id
    require_command install
    require_command mktemp

    resolve_install_user
    restore_ui
    restore_or_remove_command /usr/local/bin/kde-pin-auth
    restore_or_remove_command /usr/local/bin/kde-pin-set
    restore_or_remove_command /usr/local/bin/kde-pin-test
    remove_pam_line
    remove_config
}

main "$@"
