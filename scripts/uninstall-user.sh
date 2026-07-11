#!/usr/bin/env bash
#
# SPDX-License-Identifier: GPL-3.0-only

set -euo pipefail

APP_NAME="kde-plasma-pattern-lock"
FORCE=false

usage() {
    cat <<USAGE
Usage: ./scripts/uninstall-user.sh [options]

Options:
  --force   Do not ask for confirmation
  -h, --help Show this help
USAGE
}

die() {
    printf 'uninstall-user.sh: %s\n' "$*" >&2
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
        die "run this as the desktop user, not as root"
    fi

    INSTALL_USER="${USER:-$(id -un)}"
    INSTALL_HOME="${KDE_PATTERN_INSTALL_HOME:-$(getent passwd "$INSTALL_USER" | cut -d: -f6)}"
    [[ -n "$INSTALL_HOME" ]] || die "could not resolve home for $INSTALL_USER"

    UI_PARENT="${INSTALL_HOME}/.local/share/plasma/shells"
    UI_TARGET="${UI_PARENT}/org.kde.plasma.desktop"
    STATE_DIR="${INSTALL_HOME}/.local/state/${APP_NAME}"
    STATE_FILE="${STATE_DIR}/user-install.env"
}

load_state() {
    local key value

    [[ -f "$STATE_FILE" ]] || return 0
    while IFS='=' read -r key value; do
        case "$key" in
            ORIGINAL_BACKUP_DIR)
                if [[ "$value" == "${STATE_DIR}/backups/"* ]]; then
                    BACKUP_DIR="$value"
                fi
                ;;
            BACKUP_DIR)
                if [[ -z "${BACKUP_DIR:-}" && "$value" == "${STATE_DIR}/backups/"* ]]; then
                    BACKUP_DIR="$value"
                fi
                ;;
            UI_TARGET)
                if [[ "$value" == "${UI_PARENT}/org.kde.plasma.desktop" ]]; then
                    UI_TARGET="$value"
                fi
                ;;
        esac
    done <"$STATE_FILE"
}

restore_ui() {
    local backup="${BACKUP_DIR:-}/ui/org.kde.plasma.desktop"

    if [[ ! -d "$backup" && -d "${BACKUP_DIR:-}/org.kde.plasma.desktop" ]]; then
        backup="${BACKUP_DIR}/org.kde.plasma.desktop"
    fi

    if [[ -n "${BACKUP_DIR:-}" && -d "$backup" ]]; then
        if confirm "Restore previous Plasma shell override from backup?"; then
            rm -rf "$UI_TARGET"
            mkdir -p "$UI_PARENT"
            cp -a "$backup" "$UI_PARENT/"
            printf 'Restored Plasma shell override from backup.\n'
        fi
    elif [[ -f "${UI_TARGET}/.kde-pin-lock-installed" ]]; then
        if confirm "Remove Plasma shell override installed by ${APP_NAME}?"; then
            rm -rf "$UI_TARGET"
            printf 'Removed Plasma shell override installed by %s.\n' "$APP_NAME"
        fi
    else
        printf 'No owned Plasma shell override found; leaving %s unchanged.\n' "$UI_TARGET"
    fi
}

remove_state() {
    if [[ -f "$STATE_FILE" ]] && confirm "Remove user installer state file ${STATE_FILE}?"; then
        rm -f "$STATE_FILE" "${STATE_DIR}/upstream-LockScreenUi.qml"
    fi
}

main() {
    parse_args "$@"
    require_command cp
    require_command getent
    require_command id

    resolve_install_user
    load_state
    restore_ui
    remove_state
}

main "$@"
