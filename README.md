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
  PadConfig.qml       # user-editable input mode and visual settings
  UnlockPad.qml       # selects and configures the active input component
  PinPad.qml          # QML keypad component
  PatternPad.qml      # swipe pattern component, also emits pin tokens
patches/
  LockScreenUi.patch  # minimal changes applied to the installed KDE lock screen
scripts/
  install.sh          # interactive wrapper for user and system install
  install-user.sh     # installs only the per-user QML override
  install-system.sh   # installs only root-owned helpers, PIN config, and PAM
  uninstall.sh        # interactive wrapper for user and system uninstall
  uninstall-user.sh   # removes only the per-user QML override
  uninstall-system.sh # removes only root-owned helpers and PAM changes
  kde-pin-auth        # PAM helper
  kde-pin-set         # PIN setup command
  kde-pin-test        # installed settings test command
docs/
  manual-install.md
packaging/
  debian/             # planned .deb packaging
```

## Installation

Run the wrapper as your normal desktop user, without `sudo`. It confirms the user-level and system-level phases separately. If the system phase is selected, it can use either `sudo` or `su`; if neither path is approved, it prints the command an administrator should run.

```sh
./scripts/install.sh
```

Options:

```sh
./scripts/install.sh --skip-pin-setup
./scripts/install.sh --check-ui --user-only
./scripts/install.sh --show-ui-diff --user-only
./scripts/install.sh --update-ui --user-only
./scripts/install.sh --force-ui-reinstall --user-only
./scripts/install.sh --force-pam-installation
./scripts/install.sh --system-only --user "$USER"
./scripts/install.sh --user-only
```

The user phase copies the current KDE Plasma shell package, applies the project patch, and installs the result under `~/.local/share/plasma/shells/org.kde.plasma.desktop`. It never changes `/usr/share`. The system phase installs commands under `/usr/local/bin`, updates `/etc/kde-pin-auth.json`, changes PAM, and writes state under `/var/lib/kde-plasma-pattern-lock`.

If your account cannot use `sudo`, ask an administrator to run the system phase once:

```sh
su -c "./scripts/install-system.sh --user $USER"
```

After that, the desktop user can inspect or refresh only the local lock screen files:

```sh
./scripts/install-user.sh --check
./scripts/install-user.sh --show-diff
./scripts/install-user.sh --update
```

`--check` exits with status 0 when current, 1 when a refresh is available, and 2 when the patch is incompatible with the installed KDE version. `--update` and `--force-reinstall` still ask before replacing files; add `--yes` for intentional non-interactive use. Every replacement is backed up, and a failed patch never changes the active override.

Edit `~/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen/PadConfig.qml` to select `"pattern"` or `"pin"` input and adjust visual settings. Normal updates preserve this file. `--force-reinstall` resets it to the repository defaults.

PIN setup remains an administrator action for now. Set or update a PIN later with:

```sh
sudo kde-pin-set --user "$USER"
# or:
su -c "kde-pin-set --user $USER"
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

Use `./scripts/uninstall-user.sh` to remove only the home-directory UI override, or ask an administrator to run `./scripts/uninstall-system.sh` for system files and PAM cleanup.

## Manual Installation

See [docs/manual-install.md](docs/manual-install.md). Manual setup is useful for understanding the moving parts, but the installer is the intended workflow.

## Security Notice

This is a convenience unlock method, not a replacement for a strong password. A short numeric PIN is weaker than your login password, and the current script helper requires `/etc/kde-pin-auth.json` to be readable by the lock screen process. Keep normal password unlock enabled and use this at your own risk.

## TODO

- Rewrite helpers in Go so the auth helper can use a setuid binary and keep the PIN config private.
- Make a `.deb` installer for more convenient setup on Kubuntu and KDE Neon.

## License

GPL-3.0. See [LICENSE](LICENSE).

`patches/LockScreenUi.patch` modifies KDE Plasma's GPL-licensed lock screen source at installation time.
