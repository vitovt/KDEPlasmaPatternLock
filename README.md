# kde-plasma-pattern-lock

A KDE Plasma 6 lock screen PIN fallback for touchscreen systems where the virtual keyboard does not appear in `kscreenlocker`.

This project is tested only on KDE Neon. It installs a per-user Plasma shell override and adds a small PAM helper so the lock screen can accept a numeric `pin:` token while normal password unlock remains available.

### Screenshots
<img width="360" alt="KDE Lock screen with Padlock image 1" src="screenshots/screenshot01.png"> <img width="360" alt="KDE Lock screen with Padlock image 2" src="screenshots/screenshot02.png">
<img width="360" alt="KDE Lock screen with PIN code input block" src="screenshots/screenshot03.png">


## Status

Experimental. Use it only if you are comfortable recovering your Plasma lock screen configuration from a TTY or another user account.

## Repository Layout

```text
qml/
  PinPad.qml          # QML keypad component
  PatternPad.qml      # swipe pattern component, also emits pin tokens
  LockScreenUi.qml    # bundled KDE Neon Plasma 6 lock screen with PatternPad added
patches/
  LockScreenUi_001.patch
scripts/
  install.sh          # installer
  uninstall.sh        # uninstaller
  kde-pin-auth        # PAM helper
  kde-pin-set         # PIN setup command
  kde-pin-test        # installed settings test command
docs/
  manual-install.md
packaging/
  debian/             # planned .deb packaging
```

## Installation

Run the installer as your normal desktop user, without `sudo`. It confirms each step interactively and asks for `sudo` only after you approve a step that changes `/usr/local/bin`, `/etc/kde-pin-auth.json`, or PAM.

```sh
./scripts/install.sh
```

Options:

```sh
./scripts/install.sh --skip-pin-setup
./scripts/install.sh --force-ui-installation
./scripts/install.sh --force-pam-installation
```

The installer will copy the UI override to `~/.local/share/plasma/shells/org.kde.plasma.desktop`, install commands under `/usr/local/bin`, create backups, and ask before changing PAM unless `--force-pam-installation` is used.

The bundled lock screen uses `PatternPad` by default. To switch back to tap input, edit the installed `LockScreenUi.qml` in your home directory and replace `PatternPad` with `PinPad`.

Set or update a PIN later with:

```sh
sudo kde-pin-set --user "$USER"
```

Test the installed helper and system config with:

```sh
kde-pin-test
echo "1234" | kde-pin-test
```

Uninstall with:

```sh
./scripts/uninstall.sh
```

## Manual Installation

See [docs/manual-install.md](docs/manual-install.md). Manual setup is useful for understanding the moving parts, but the installer is the intended workflow.

## Security Notice

This is a convenience unlock method, not a replacement for a strong password. A short numeric PIN is weaker than your login password, and the current script helper requires `/etc/kde-pin-auth.json` to be readable by the lock screen process. Keep normal password unlock enabled and use this at your own risk.

## TODO

- Rewrite helpers in Go so the auth helper can use a setuid binary and keep the PIN config private.
- Make a `.deb` installer for more convenient setup on Kubuntu and KDE Neon.

## License

GPL-3.0. See [LICENSE](LICENSE).

The bundled `qml/LockScreenUi.qml` is derived from KDE Plasma and retains its upstream SPDX license header.
