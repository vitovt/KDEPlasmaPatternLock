#!/usr/bin/env bash
#
# SPDX-License-Identifier: GPL-3.0-only

set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"

FORCE_UI=false
FORCE_PAM=false
SKIP_PIN_SETUP=false
SYSTEM_ONLY=false
USER_ONLY=false
INSTALL_USER=""

usage() {
    cat <<USAGE
Usage: ./scripts/install.sh [options]

Options:
  --system-only             Run only the root/system installer
  --user-only               Run only the current user's QML installer
  --skip-pin-setup          Do not run kde-pin-set during system installation
  --user USER               Desktop user for system PIN setup
  --force-ui-installation   Replace an existing user Plasma shell override
  --force-pam-installation  Edit PAM without prompting inside system installer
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
    if ! read -r answer; then
        return 1
    fi
    case "$answer" in
        y|Y|yes|YES) return 0 ;;
        *) return 1 ;;
    esac
}

parse_args() {
    while (($#)); do
        case "$1" in
            --system-only) SYSTEM_ONLY=true ;;
            --user-only) USER_ONLY=true ;;
            --skip-pin-setup) SKIP_PIN_SETUP=true ;;
            --user)
                shift
                (($#)) || die "--user requires a value"
                INSTALL_USER="$1"
                ;;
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

    if [[ "$SYSTEM_ONLY" == true && "$USER_ONLY" == true ]]; then
        die "--system-only and --user-only cannot be used together"
    fi
}

shell_join() {
    local command_string=""
    local part
    for part in "$@"; do
        command_string+="$(printf '%q' "$part") "
    done
    printf '%s' "$command_string"
}

run_root_command() {
    if (( EUID == 0 )); then
        "$@"
        return
    fi

    if command -v sudo >/dev/null 2>&1 && confirm "Run system installer with sudo?"; then
        sudo "$@"
        return
    fi

    command -v su >/dev/null 2>&1 || die "neither sudo nor su is available for system installation"

    if confirm "Run system installer with su?"; then
        su -c "$(shell_join "$@")"
        return
    fi

    printf 'Ask an administrator to run:\n%s\n' "$(shell_join "$@")"
}

current_user() {
    if [[ -n "$INSTALL_USER" ]]; then
        printf '%s\n' "$INSTALL_USER"
    elif (( EUID == 0 )); then
        [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]] || die "use --user USER when running as root"
        printf '%s\n' "$SUDO_USER"
    else
        id -un
    fi
}

run_system_install() {
    local args=("--user" "$(current_user)")
    [[ "$SKIP_PIN_SETUP" == true ]] && args+=("--skip-pin-setup")
    [[ "$FORCE_PAM" == true ]] && args+=("--force-pam-installation")
    run_root_command "${SCRIPT_DIR}/install-system.sh" "${args[@]}"
}

run_user_install() {
    local args=()
    [[ "$FORCE_UI" == true ]] && args+=("--force-ui-installation")
    "${SCRIPT_DIR}/install-user.sh" "${args[@]}"
}

main() {
    parse_args "$@"

    if [[ "$USER_ONLY" != true ]] && confirm "Install system files and PAM helper now?"; then
        run_system_install
    fi

    if [[ "$SYSTEM_ONLY" != true ]] && confirm "Install local lock screen UI for the current user?"; then
        run_user_install
    fi

    printf 'Installer finished.\n'
}

main "$@"
