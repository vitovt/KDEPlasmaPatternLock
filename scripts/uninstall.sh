#!/usr/bin/env bash
#
# SPDX-License-Identifier: GPL-3.0-only

set -euo pipefail

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"

FORCE=false
REMOVE_CONFIG=false
SYSTEM_ONLY=false
USER_ONLY=false

usage() {
    cat <<USAGE
Usage: ./scripts/uninstall.sh [options]

Options:
  --system-only   Run only the root/system uninstaller
  --user-only     Run only the current user's QML uninstaller
  --force         Do not ask for confirmation inside uninstallers
  --remove-config Remove /etc/kde-pin-auth.json if no backup is restored
  -h, --help      Show this help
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

    if command -v sudo >/dev/null 2>&1 && confirm "Run system uninstaller with sudo?"; then
        sudo "$@"
        return
    fi

    command -v su >/dev/null 2>&1 || die "neither sudo nor su is available for system uninstall"

    if confirm "Run system uninstaller with su?"; then
        su -c "$(shell_join "$@")"
        return
    fi

    printf 'Ask an administrator to run:\n%s\n' "$(shell_join "$@")"
}

run_user_uninstall() {
    local args=()
    [[ "$FORCE" == true ]] && args+=("--force")
    "${SCRIPT_DIR}/uninstall-user.sh" "${args[@]}"
}

run_system_uninstall() {
    local args=()
    [[ "$FORCE" == true ]] && args+=("--force")
    [[ "$REMOVE_CONFIG" == true ]] && args+=("--remove-config")
    run_root_command "${SCRIPT_DIR}/uninstall-system.sh" "${args[@]}"
}

main() {
    parse_args "$@"

    if [[ "$SYSTEM_ONLY" != true ]] && confirm "Remove local lock screen UI for the current user?"; then
        run_user_uninstall
    fi

    if [[ "$USER_ONLY" != true ]] && confirm "Remove system files and PAM helper?"; then
        run_system_uninstall
    fi

    printf 'Uninstaller finished.\n'
}

main "$@"
