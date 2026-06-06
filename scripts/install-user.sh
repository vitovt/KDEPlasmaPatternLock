#!/usr/bin/env bash
#
# SPDX-License-Identifier: GPL-3.0-only

set -euo pipefail

APP_NAME="kde-plasma-pattern-lock"
SYSTEM_SHELL_DIR="/usr/share/plasma/shells/org.kde.plasma.desktop"
SYSTEM_LOCKSCREEN="${SYSTEM_SHELL_DIR}/contents/lockscreen/LockScreenUi.qml"

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH= cd -- "${SCRIPT_DIR}/.." && pwd)"
EXPECTED_HASH_FILE="${REPO_ROOT}/qml/LockScreenUi.upstream.sha256"

FORCE_UI=false

usage() {
    cat <<USAGE
Usage: ./scripts/install-user.sh [options]

Options:
  --force-ui-installation  Replace an existing user Plasma shell override
  -h, --help               Show this help
USAGE
}

die() {
    printf 'install-user.sh: %s\n' "$*" >&2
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
            --force-ui-installation) FORCE_UI=true ;;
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
    INSTALL_HOME="$(getent passwd "$INSTALL_USER" | cut -d: -f6)"
    [[ -n "$INSTALL_HOME" ]] || die "could not resolve home for $INSTALL_USER"

    UI_PARENT="${INSTALL_HOME}/.local/share/plasma/shells"
    UI_TARGET="${UI_PARENT}/org.kde.plasma.desktop"
    STATE_DIR="${INSTALL_HOME}/.local/state/${APP_NAME}"
    BACKUP_DIR="${STATE_DIR}/backups/$(date +%Y%m%d-%H%M%S)"
    STATE_FILE="${STATE_DIR}/user-install.env"
}

hash_file() {
    sha256sum "$1" | awk '{print $1}'
}

verify_system_lockscreen() {
    [[ -f "$SYSTEM_LOCKSCREEN" ]] || die "missing system lock screen: $SYSTEM_LOCKSCREEN"
    [[ -f "$EXPECTED_HASH_FILE" ]] || die "missing hash file: $EXPECTED_HASH_FILE"

    local expected actual
    expected="$(awk '{print $1; exit}' "$EXPECTED_HASH_FILE")"
    actual="$(hash_file "$SYSTEM_LOCKSCREEN")"
    if [[ "$expected" != "$actual" ]]; then
        if [[ "$FORCE_UI" == true ]]; then
            printf 'Warning: system LockScreenUi.qml differs from the bundled KDE Neon source.\n' >&2
        else
            die "system LockScreenUi.qml differs from the bundled KDE Neon source; use --force-ui-installation to continue"
        fi
    fi
}

install_ui() {
    [[ -d "$SYSTEM_SHELL_DIR" ]] || die "missing Plasma shell directory: $SYSTEM_SHELL_DIR"
    verify_system_lockscreen

    if ! confirm_step "Install local Plasma lock screen override to ${UI_TARGET}?"; then
        return 1
    fi

    mkdir -p "$BACKUP_DIR/ui" "$UI_PARENT"
    chmod 700 "$STATE_DIR" "$BACKUP_DIR" "$BACKUP_DIR/ui"

    if [[ -e "$UI_TARGET" ]]; then
        if [[ ! -f "${UI_TARGET}/.kde-pin-lock-installed" && "$FORCE_UI" != true ]]; then
            die "existing Plasma shell override found at $UI_TARGET; use --force-ui-installation after backing it up"
        fi
        cp -a "$UI_TARGET" "${BACKUP_DIR}/ui/org.kde.plasma.desktop"
        rm -rf "$UI_TARGET"
    fi

    cp -a "$SYSTEM_SHELL_DIR" "$UI_PARENT/"
    install -m 0644 "${REPO_ROOT}/qml/PinPad.qml" \
        "${UI_TARGET}/contents/lockscreen/PinPad.qml"
    install -m 0644 "${REPO_ROOT}/qml/PatternPad.qml" \
        "${UI_TARGET}/contents/lockscreen/PatternPad.qml"
    install -m 0644 "${REPO_ROOT}/qml/LockScreenUi.qml" \
        "${UI_TARGET}/contents/lockscreen/LockScreenUi.qml"
    printf 'installed-by=%s\n' "$APP_NAME" >"${UI_TARGET}/.kde-pin-lock-installed"
}

write_state() {
    mkdir -p "$STATE_DIR"
    chmod 700 "$STATE_DIR"
    {
        printf 'BACKUP_DIR=%s\n' "$BACKUP_DIR"
        printf 'UI_TARGET=%s\n' "$UI_TARGET"
    } >"$STATE_FILE"
    chmod 600 "$STATE_FILE"
}

main() {
    parse_args "$@"
    require_command awk
    require_command cp
    require_command getent
    require_command id
    require_command install
    require_command sha256sum

    resolve_install_user
    if install_ui; then
        write_state
        printf 'Installed local lock screen UI for user %s.\n' "$INSTALL_USER"
        printf 'Restart the Plasma session or lock screen before testing.\n'
    else
        printf 'No local lock screen UI changes were made.\n'
    fi
}

main "$@"
