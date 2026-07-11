# Repository Guidelines

## Project Structure & Module Organization

This repository contains a KDE Plasma 6 lock screen PIN fallback prototype.

- `qml/PadConfig.qml` contains user-editable pad selection and visual settings.
- `qml/UnlockPad.qml` selects and configures `PinPad` or `PatternPad`.
- `qml/PinPad.qml` is the reusable QML keypad component. Keep UI behavior and token emission here.
- `qml/PatternPad.qml` is the reusable swipe-pattern component. It still emits `pin:<digits>`.
- `patches/LockScreenUi.patch` contains the minimal changes applied to the current KDE lock screen.
- `docs/manual-install.md` documents the current manual installation and PAM helper setup.
- `scripts/` contains wrapper installers plus separate user/system install and uninstall commands.
- `README.md` is the short project overview.

There is no generated source tree, build directory, or automated test directory yet.

## Build, Test, and Development Commands

There is no compiled build step.

- `qmlscene qml/PinPad.qml` and `qmlscene qml/PatternPad.qml` preview the QML components when Qt tooling is installed.
- `scripts/install-user.sh --check` compares the current KDE package and installed override with recorded state.
- `scripts/install-user.sh --show-diff` displays upstream KDE changes and the candidate patch.
- `bash -n scripts/install.sh scripts/install-user.sh scripts/install-system.sh scripts/uninstall.sh scripts/uninstall-user.sh scripts/uninstall-system.sh scripts/kde-pin-test` checks shell script syntax.
- `python3 -m py_compile scripts/kde-pin-auth scripts/kde-pin-set` checks Python helper syntax.
- `bash -n scripts/kde-pin-test` checks the PIN test command syntax.
- `patch --dry-run -d /usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen -p0 < patches/LockScreenUi.patch` checks whether the lock screen patch applies cleanly.
- `scripts/install-user.sh --update` safely rebuilds the local override from the current KDE package.

After changing lock screen files, restart the Plasma session or test in a disposable user account before relying on the modified lock screen.

## Coding Style & Naming Conventions

Use QML/JavaScript conventions: 4-space indentation, `PascalCase` component filenames, `camelCase` ids and properties, and lower-camel signal names such as `done`. Keep user-visible strings short because the component is displayed on the lock screen. Preserve the `pin:` token prefix unless the PAM helper and documentation are updated in the same change.

## Testing Guidelines

No automated framework is configured. For every UI change, manually verify that repeated digits are accepted, the `OK` button remains disabled before four digits, `Clear` resets the state, and `done("pin:<digits>")` is emitted only after confirmation. Test on KDE Neon when possible, as that is the documented environment.

## Commit & Pull Request Guidelines

This repository currently has no commit history to infer from. Use Conventional Commits for new work, for example `feat: add pin keypad component` or `docs: clarify Plasma shell install steps`. Keep commits small and logically separate.

Pull requests should describe the tested Plasma version, whether testing was on X11 or Wayland, and include screenshots or a short screen recording for visible lock screen changes. Mention any required system-file or PAM changes explicitly.
