#!/usr/bin/env bash
#
# SPDX-License-Identifier: GPL-3.0-only

set -euo pipefail

APP_NAME="kde-plasma-pattern-lock"
SYSTEM_SHELL_DIR="${KDE_PATTERN_SYSTEM_SHELL_DIR:-/usr/share/plasma/shells/org.kde.plasma.desktop}"
SYSTEM_LOCKSCREEN="${SYSTEM_SHELL_DIR}/contents/lockscreen/LockScreenUi.qml"

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
REPO_ROOT="$(CDPATH= cd -- "${SCRIPT_DIR}/.." && pwd)"
PATCH_FILE="${REPO_ROOT}/patches/LockScreenUi.patch"
PROJECT_QML=(PadConfig.qml UnlockPad.qml PinPad.qml PatternPad.qml)

ACTION="install"
ACTION_SET=false
ASSUME_YES=false
WORK_DIR=""

usage() {
    cat <<USAGE
Usage: ./scripts/install-user.sh [action] [options]

Actions:
  --check             Report whether the installed override needs refreshing
  --show-diff         Show upstream KDE changes and the candidate UI patch
  --update            Refresh the override only when changes are detected
  --force-reinstall   Rebuild and replace the override regardless of status

Options:
  --yes               Confirm the selected install action non-interactively
  -h, --help          Show this help

With no action, the script installs or refreshes the override after confirmation.
USAGE
}

die() {
    printf 'install-user.sh: %s\n' "$*" >&2
    exit 1
}

cleanup() {
    if [[ -n "$WORK_DIR" && -d "$WORK_DIR" ]]; then
        rm -rf "$WORK_DIR"
    fi
}

confirm() {
    local prompt="$1"
    local answer

    [[ "$ASSUME_YES" == true ]] && return 0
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

set_action() {
    if [[ "$ACTION_SET" == true ]]; then
        die "select only one action"
    fi
    ACTION="$1"
    ACTION_SET=true
}

parse_args() {
    while (($#)); do
        case "$1" in
            --check) set_action check ;;
            --show-diff) set_action diff ;;
            --update) set_action update ;;
            --force-reinstall) set_action reinstall ;;
            --yes) ASSUME_YES=true ;;
            -h|--help)
                usage
                exit 0
                ;;
            *) die "unknown option: $1" ;;
        esac
        shift
    done

    if [[ "$ASSUME_YES" == true && "$ACTION" == "check" ]]; then
        die "--yes is not meaningful with --check"
    fi
    if [[ "$ASSUME_YES" == true && "$ACTION" == "diff" ]]; then
        die "--yes is not meaningful with --show-diff"
    fi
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
    INSTALLED_LOCKSCREEN="${UI_TARGET}/contents/lockscreen/LockScreenUi.qml"
    MARKER_FILE="${UI_TARGET}/.kde-pin-lock-installed"
    STATE_DIR="${INSTALL_HOME}/.local/state/${APP_NAME}"
    STATE_FILE="${STATE_DIR}/user-install.env"
    UPSTREAM_SNAPSHOT="${STATE_DIR}/upstream-LockScreenUi.qml"
}

hash_file() {
    sha256sum "$1" | awk '{print $1}'
}

hash_tree() {
    local directory="$1"
    (
        cd "$directory"
        find . -type f -print0 | sort -z | xargs -0 sha256sum | sha256sum | awk '{print $1}'
    )
}

valid_hash() {
    [[ "$1" =~ ^[0-9a-f]{64}$ ]]
}

load_state() {
    local key value

    RECORDED_SOURCE_HASH=""
    RECORDED_PACKAGE_HASH=""
    RECORDED_PATCH_HASH=""
    ORIGINAL_BACKUP_DIR=""
    LEGACY_BACKUP_DIR=""

    [[ -f "$STATE_FILE" ]] || return 0
    while IFS='=' read -r key value; do
        case "$key" in
            SOURCE_LOCKSCREEN_SHA256)
                valid_hash "$value" && RECORDED_SOURCE_HASH="$value"
                ;;
            SOURCE_PACKAGE_SHA256)
                valid_hash "$value" && RECORDED_PACKAGE_HASH="$value"
                ;;
            PATCH_SHA256)
                valid_hash "$value" && RECORDED_PATCH_HASH="$value"
                ;;
            ORIGINAL_BACKUP_DIR)
                [[ "$value" == "${STATE_DIR}/backups/"* ]] && ORIGINAL_BACKUP_DIR="$value"
                ;;
            BACKUP_DIR)
                [[ "$value" == "${STATE_DIR}/backups/"* ]] && LEGACY_BACKUP_DIR="$value"
                ;;
        esac
    done <"$STATE_FILE"

    if [[ -z "$ORIGINAL_BACKUP_DIR" && -n "$LEGACY_BACKUP_DIR" ]]; then
        ORIGINAL_BACKUP_DIR="$LEGACY_BACKUP_DIR"
    fi
}

is_owned_install() {
    [[ -f "$MARKER_FILE" ]]
}

qt6_tool() {
    local name="$1"
    local path version

    path="/usr/lib/qt6/bin/${name}"
    if [[ -x "$path" ]]; then
        printf '%s\n' "$path"
        return 0
    fi

    path="$(command -v "$name" 2>/dev/null || true)"
    [[ -n "$path" ]] || return 1
    version="$("$path" --version 2>/dev/null || true)"
    [[ "$version" == *" 6."* ]] || return 1
    printf '%s\n' "$path"
}

validate_qml() {
    local lockscreen_dir="$1"
    local file
    local formatter=""
    local linter=""

    formatter="$(qt6_tool qmlformat || true)"

    if [[ -z "$formatter" ]]; then
        printf 'Warning: qmlformat is unavailable; skipping QML parser validation.\n' >&2
    else
        "$formatter" "${lockscreen_dir}/LockScreenUi.qml" >/dev/null
        for file in "${PROJECT_QML[@]}"; do
            "$formatter" "${lockscreen_dir}/${file}" >/dev/null
        done
    fi

    linter="$(qt6_tool qmllint || true)"

    if [[ -z "$linter" ]]; then
        printf 'Warning: qmllint is unavailable; skipping QML type validation.\n' >&2
        return 0
    fi

    if ! "$linter" -I "$lockscreen_dir" \
        --import error \
        --incompatible-type error \
        --missing-type error \
        --unresolved-type error \
        "${lockscreen_dir}/PadConfig.qml" \
        "${lockscreen_dir}/UnlockPad.qml" \
        "${lockscreen_dir}/PinPad.qml" \
        "${lockscreen_dir}/PatternPad.qml" >"${WORK_DIR}/qmllint.log" 2>&1; then
        printf 'QML type validation failed:\n' >&2
        sed -n '1,160p' "${WORK_DIR}/qmllint.log" >&2
        return 1
    fi
}

valid_pad_config() {
    local config_file="$1"
    local linter=""

    linter="$(qt6_tool qmllint || true)"
    if [[ -z "$linter" ]]; then
        return 0
    fi

    "$linter" --import error --incompatible-type error \
        --missing-type error --unresolved-type error "$config_file" >/dev/null 2>&1
}

build_candidate() {
    local lockscreen_dir file

    [[ -d "$SYSTEM_SHELL_DIR" ]] || die "missing Plasma shell directory: $SYSTEM_SHELL_DIR"
    [[ -f "$SYSTEM_LOCKSCREEN" ]] || die "missing system lock screen: $SYSTEM_LOCKSCREEN"
    [[ -f "$PATCH_FILE" ]] || die "missing lock screen patch: $PATCH_FILE"

    WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/${APP_NAME}.XXXXXX")"
    CANDIDATE="${WORK_DIR}/org.kde.plasma.desktop"
    cp -a "$SYSTEM_SHELL_DIR" "$CANDIDATE"
    lockscreen_dir="${CANDIDATE}/contents/lockscreen"

    if ! patch --batch --forward --fuzz=0 --reject-file=- -d "$lockscreen_dir" -p0 <"$PATCH_FILE" >"${WORK_DIR}/patch.log" 2>&1; then
        printf 'The project patch does not apply to the current KDE LockScreenUi.qml.\n' >&2
        sed -n '1,160p' "${WORK_DIR}/patch.log" >&2
        return 1
    fi

    for file in "${PROJECT_QML[@]}"; do
        install -m 0644 "${REPO_ROOT}/qml/${file}" "${lockscreen_dir}/${file}"
    done

    if [[ "$ACTION" != "reinstall" ]] && is_owned_install \
        && [[ -f "${UI_TARGET}/contents/lockscreen/PadConfig.qml" ]]; then
        if valid_pad_config "${UI_TARGET}/contents/lockscreen/PadConfig.qml"; then
            install -m 0644 "${UI_TARGET}/contents/lockscreen/PadConfig.qml" \
                "${lockscreen_dir}/PadConfig.qml"
        else
            printf 'Warning: installed PadConfig.qml is invalid; using repository defaults.\n' >&2
        fi
    fi

    validate_qml "$lockscreen_dir"
}

calculate_current_values() {
    [[ -d "$SYSTEM_SHELL_DIR" ]] || die "missing Plasma shell directory: $SYSTEM_SHELL_DIR"
    [[ -f "$SYSTEM_LOCKSCREEN" ]] || die "missing system lock screen: $SYSTEM_LOCKSCREEN"
    [[ -f "$PATCH_FILE" ]] || die "missing lock screen patch: $PATCH_FILE"
    CURRENT_SOURCE_HASH="$(hash_file "$SYSTEM_LOCKSCREEN")"
    CURRENT_PACKAGE_HASH="$(hash_tree "$SYSTEM_SHELL_DIR")"
    CURRENT_PATCH_HASH="$(hash_file "$PATCH_FILE")"
}

calculate_status() {
    UPDATE_REQUIRED=false
    STATUS_REASON=""

    if [[ ! -d "$UI_TARGET" ]]; then
        UPDATE_REQUIRED=true
        STATUS_REASON="not installed"
    elif ! is_owned_install; then
        UPDATE_REQUIRED=true
        STATUS_REASON="an unowned Plasma shell override exists"
    elif [[ "$RECORDED_SOURCE_HASH" != "$CURRENT_SOURCE_HASH" ]]; then
        UPDATE_REQUIRED=true
        STATUS_REASON="KDE LockScreenUi.qml changed"
    elif [[ "$RECORDED_PACKAGE_HASH" != "$CURRENT_PACKAGE_HASH" ]]; then
        UPDATE_REQUIRED=true
        STATUS_REASON="the KDE Plasma shell package changed"
    elif [[ "$RECORDED_PATCH_HASH" != "$CURRENT_PATCH_HASH" ]]; then
        UPDATE_REQUIRED=true
        STATUS_REASON="the project patch changed"
    elif [[ ! -f "$INSTALLED_LOCKSCREEN" ]] || ! cmp -s \
        "${CANDIDATE}/contents/lockscreen/LockScreenUi.qml" "$INSTALLED_LOCKSCREEN"; then
        UPDATE_REQUIRED=true
        STATUS_REASON="the installed lock screen differs from the candidate"
    else
        local file
        for file in UnlockPad.qml PinPad.qml PatternPad.qml; do
            if [[ ! -f "${UI_TARGET}/contents/lockscreen/${file}" ]] || ! cmp -s \
                "${CANDIDATE}/contents/lockscreen/${file}" \
                "${UI_TARGET}/contents/lockscreen/${file}"; then
                UPDATE_REQUIRED=true
                STATUS_REASON="installed project QML files changed"
                break
            fi
        done
    fi
}

print_status() {
    printf 'Current KDE LockScreenUi checksum: %s\n' "$CURRENT_SOURCE_HASH"
    if [[ -n "$RECORDED_SOURCE_HASH" ]]; then
        printf 'Recorded KDE LockScreenUi checksum: %s\n' "$RECORDED_SOURCE_HASH"
    else
        printf 'Recorded KDE LockScreenUi checksum: none\n'
    fi

    if [[ "$UPDATE_REQUIRED" == true ]]; then
        printf 'Status: refresh required (%s).\n' "$STATUS_REASON"
    else
        printf 'Status: installed override is current.\n'
    fi
}

show_upstream_diff() {
    if [[ -f "$UPSTREAM_SNAPSHOT" ]]; then
        printf '\nUpstream KDE changes since the recorded installation:\n'
        diff -u --label recorded/LockScreenUi.qml --label current/LockScreenUi.qml \
            "$UPSTREAM_SNAPSHOT" "$SYSTEM_LOCKSCREEN" || true
    else
        printf '\nNo recorded upstream file is available for comparison.\n'
    fi
}

show_diff() {
    show_upstream_diff

    printf '\nProject changes applied to the current KDE lock screen:\n'
    diff -u --label kde/LockScreenUi.qml --label candidate/LockScreenUi.qml \
        "$SYSTEM_LOCKSCREEN" "${CANDIDATE}/contents/lockscreen/LockScreenUi.qml" || true

    if [[ -f "$INSTALLED_LOCKSCREEN" ]]; then
        printf '\nInstalled lock screen compared with the new candidate:\n'
        diff -u --label installed/LockScreenUi.qml --label candidate/LockScreenUi.qml \
            "$INSTALLED_LOCKSCREEN" "${CANDIDATE}/contents/lockscreen/LockScreenUi.qml" || true
    fi
}

write_state() {
    local latest_backup="$1"

    mkdir -p "$STATE_DIR"
    chmod 700 "$STATE_DIR"
    install -m 0600 "$SYSTEM_LOCKSCREEN" "$UPSTREAM_SNAPSHOT"
    {
        printf 'SOURCE_LOCKSCREEN_SHA256=%s\n' "$CURRENT_SOURCE_HASH"
        printf 'SOURCE_PACKAGE_SHA256=%s\n' "$CURRENT_PACKAGE_HASH"
        printf 'PATCH_SHA256=%s\n' "$CURRENT_PATCH_HASH"
        printf 'ORIGINAL_BACKUP_DIR=%s\n' "$ORIGINAL_BACKUP_DIR"
        printf 'LAST_BACKUP_DIR=%s\n' "$latest_backup"
        printf 'UI_TARGET=%s\n' "$UI_TARGET"
    } >"$STATE_FILE"
    chmod 600 "$STATE_FILE"
}

install_candidate() {
    local backup_dir="" parent_stage target_owned=false

    if [[ -d "$UI_TARGET" ]] && ! is_owned_install && [[ "$ACTION" != "reinstall" ]]; then
        die "existing unowned override found at $UI_TARGET; inspect it and use --force-reinstall to replace it"
    fi
    if is_owned_install; then
        target_owned=true
    fi

    if ! confirm "Replace the local Plasma shell override at ${UI_TARGET}?"; then
        printf 'No local lock screen UI changes were made.\n'
        return 0
    fi

    mkdir -p "$UI_PARENT" "${STATE_DIR}/backups"
    chmod 700 "$STATE_DIR" "${STATE_DIR}/backups"
    parent_stage="$(mktemp -d "${UI_PARENT}/.${APP_NAME}.stage.XXXXXX")"
    cp -a "${CANDIDATE}/." "$parent_stage/"

    if [[ -d "$UI_TARGET" ]]; then
        backup_dir="$(mktemp -d "${STATE_DIR}/backups/$(date +%Y%m%d-%H%M%S).XXXXXX")"
        chmod 700 "$backup_dir"
        mkdir -p "${backup_dir}/ui"
        mv "$UI_TARGET" "${backup_dir}/ui/org.kde.plasma.desktop"
        if [[ -z "$ORIGINAL_BACKUP_DIR" && "$target_owned" == false ]]; then
            ORIGINAL_BACKUP_DIR="$backup_dir"
        fi
    fi

    if ! mv "$parent_stage" "$UI_TARGET"; then
        if [[ -n "$backup_dir" && -d "${backup_dir}/ui/org.kde.plasma.desktop" ]]; then
            mv "${backup_dir}/ui/org.kde.plasma.desktop" "$UI_TARGET"
        fi
        die "could not activate candidate; the previous override was restored"
    fi

    {
        printf 'installed-by=%s\n' "$APP_NAME"
        printf 'source-lockscreen-sha256=%s\n' "$CURRENT_SOURCE_HASH"
        printf 'patch-sha256=%s\n' "$CURRENT_PATCH_HASH"
    } >"$MARKER_FILE"
    write_state "$backup_dir"

    printf 'Installed refreshed lock screen UI for user %s.\n' "$INSTALL_USER"
    printf 'Restart the Plasma session or lock the screen before testing.\n'
}

main() {
    trap cleanup EXIT
    parse_args "$@"
    require_command awk
    require_command cmp
    require_command cp
    require_command diff
    require_command find
    require_command getent
    require_command id
    require_command install
    require_command mktemp
    require_command patch
    require_command sed
    require_command sha256sum
    require_command sort
    require_command xargs

    resolve_install_user
    load_state
    calculate_current_values
    if ! build_candidate; then
        printf 'Current KDE LockScreenUi checksum: %s\n' "$CURRENT_SOURCE_HASH"
        printf 'Recorded KDE LockScreenUi checksum: %s\n' "${RECORDED_SOURCE_HASH:-none}"
        if [[ "$ACTION" == "diff" ]]; then
            show_upstream_diff
        fi
        exit 2
    fi
    calculate_status

    case "$ACTION" in
        check)
            print_status
            [[ "$UPDATE_REQUIRED" == false ]]
            ;;
        diff)
            print_status
            show_diff
            ;;
        update)
            print_status
            if [[ "$UPDATE_REQUIRED" == false ]]; then
                exit 0
            fi
            install_candidate
            ;;
        reinstall)
            print_status
            install_candidate
            ;;
        install)
            print_status
            if [[ "$UPDATE_REQUIRED" == false ]]; then
                exit 0
            fi
            install_candidate
            ;;
    esac
}

main "$@"
