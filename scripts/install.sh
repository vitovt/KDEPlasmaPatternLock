#!/usr/bin/env bash
#
# SPDX-License-Identifier: GPL-3.0-only

set -euo pipefail

APP_NAME="kde-plasma-pattern-lock"
CONFIG_PATH="/etc/kde-pin-auth.json"
PAM_LINE="auth sufficient pam_exec.so quiet expose_authtok seteuid /usr/local/bin/kde-pin-auth"
SYSTEM_SHELL_DIR="/usr/share/plasma/shells/org.kde.plasma.desktop"
SYSTEM_LOCKSCREEN="${SYSTEM_SHELL_DIR}/contents/lockscreen/LockScreenUi.qml"

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH= cd -- "${SCRIPT_DIR}/.." && pwd)"
EXPECTED_HASH_FILE="${REPO_ROOT}/qml/LockScreenUi.upstream.sha256"

FORCE_UI=false
FORCE_PAM=false
SKIP_PIN_SETUP=false

usage() {
    cat <<USAGE
Usage: ./scripts/install.sh [options]

Options:
  --skip-pin-setup          Do not run kde-pin-set during installation
  --force-ui-installation   Replace an existing user Plasma shell override
  --force-pam-installation  Edit PAM without prompting
  -h, --help                Show this help
USAGE
}

die() {
    printf 'install.sh: %s\n' "$*" >&2
    exit 1
}

confirm() {
    local prompt="$1"
    local answer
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
        require_command sudo
        sudo "$@"
    fi
}

require_command() {
    command -v "$1" >/dev/null 2>&1 || die "required command not found: $1"
}

confirm_step() {
    local prompt="$1"
    if confirm "$prompt"; then
        return 0
    fi
    printf 'Skipped.\n'
    return 1
}

parse_args() {
    while (($#)); do
        case "$1" in
            --skip-pin-setup) SKIP_PIN_SETUP=true ;;
            --force-ui-installation) FORCE_UI=true ;;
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
    if (( EUID == 0 )); then
        die "run this as the desktop user without sudo; the installer asks for sudo when needed"
    fi

    INSTALL_USER="${USER:-$(id -un)}"
    INSTALL_HOME="$(getent passwd "$INSTALL_USER" | cut -d: -f6)"
    [[ -n "$INSTALL_HOME" ]] || die "could not resolve home for $INSTALL_USER"

    UI_PARENT="${INSTALL_HOME}/.local/share/plasma/shells"
    UI_TARGET="${UI_PARENT}/org.kde.plasma.desktop"
    STATE_DIR="${INSTALL_HOME}/.local/state/${APP_NAME}"
    BACKUP_DIR="${STATE_DIR}/backups/$(date +%Y%m%d-%H%M%S)"
    STATE_FILE="${STATE_DIR}/install.env"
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

backup_path() {
    local path="$1"
    local backup="${BACKUP_DIR}/system${path}"
    if as_root test -e "$path"; then
        mkdir -p "$(dirname "$backup")"
        as_root cp -a "$path" "$backup"
    fi
}

install_ui() {
    [[ -d "$SYSTEM_SHELL_DIR" ]] || die "missing Plasma shell directory: $SYSTEM_SHELL_DIR"
    verify_system_lockscreen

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

install_commands() {
    if ! confirm_step "Install helper commands to /usr/local/bin?"; then
        return
    fi

    backup_path "/usr/local/bin/kde-pin-auth"
    backup_path "/usr/local/bin/kde-pin-set"
    backup_path "/usr/local/bin/kde-pin-test"

    as_root install -m 0755 "${REPO_ROOT}/scripts/kde-pin-auth" /usr/local/bin/kde-pin-auth
    as_root install -m 0755 "${REPO_ROOT}/scripts/kde-pin-set" /usr/local/bin/kde-pin-set
    as_root install -m 0755 "${REPO_ROOT}/scripts/kde-pin-test" /usr/local/bin/kde-pin-test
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
    as_root install -m 0644 "$tmp_file" "$pam_file"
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
    if [[ "$SKIP_PIN_SETUP" == true ]]; then
        printf 'Skipping PIN setup. Run sudo kde-pin-set --user %s later.\n' "$INSTALL_USER"
        return
    fi

    if [[ -f "$CONFIG_PATH" ]]; then
        if ! confirm_step "Update existing PIN config at ${CONFIG_PATH} for ${INSTALL_USER}?"; then
            return
        fi
        printf 'Update PIN for %s.\n' "$INSTALL_USER"
        as_root /usr/local/bin/kde-pin-set --user "$INSTALL_USER"
        return
    fi

    if ! confirm_step "Set initial PIN for ${INSTALL_USER}?"; then
        return
    fi

    printf 'Set initial PIN for %s.\n' "$INSTALL_USER"
    as_root /usr/local/bin/kde-pin-set --user "$INSTALL_USER"
}

fix_config_permissions() {
    if [[ ! -f "$CONFIG_PATH" ]]; then
        return
    fi

    if ! confirm_step "Set ${CONFIG_PATH} ownership to root:root and mode to 0644?"; then
        return
    fi

    as_root chown root:root "$CONFIG_PATH"
    as_root chmod 0644 "$CONFIG_PATH"
}

write_state() {
    if ! confirm_step "Write installer state to ${STATE_FILE}?"; then
        return
    fi

    mkdir -p "$STATE_DIR"
    chmod 700 "$STATE_DIR"
    {
        printf 'BACKUP_DIR=%s\n' "$BACKUP_DIR"
        printf 'PAM_FILE=%s\n' "${PAM_FILE:-}"
        printf 'CONFIG_PATH=%s\n' "$CONFIG_PATH"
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
    require_command mktemp
    require_command python3
    require_command sha256sum

    resolve_install_user

    if confirm_step "Install Plasma lock screen UI override for ${INSTALL_USER}?"; then
        install_ui
    fi
    install_commands
    run_pin_setup
    fix_config_permissions
    install_pam_line
    write_state

    printf 'Finished %s installer for user %s.\n' "$APP_NAME" "$INSTALL_USER"
    printf 'Restart the Plasma session or lock screen before testing.\n'
}

main "$@"
