# Manual Installation

This document records the manual setup that inspired the installer. It targets KDE Neon with Plasma 6 and uses a per-user Plasma shell override so the distro files in `/usr/share` are not modified.

## 1. Install the lock screen UI override

Create a local Plasma shell copy:

```sh
mkdir -p ~/.local/share/plasma/shells
cp -r /usr/share/plasma/shells/org.kde.plasma.desktop \
  ~/.local/share/plasma/shells/
```

Copy the PIN pad component into the lock screen folder:

```sh
cp qml/PinPad.qml \
  ~/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen/PinPad.qml
cp qml/PatternPad.qml \
  ~/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen/PatternPad.qml
cp qml/PadConfig.qml qml/UnlockPad.qml \
  ~/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen/
```

Apply the project changes to the freshly copied KDE lock screen:

```sh
patch --batch --forward \
  -d ~/.local/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen \
  -p0 < patches/LockScreenUi.patch
```

Edit the installed `PadConfig.qml` and set `inputMode` to `"pattern"` or `"pin"`. The same file contains pattern visualization, dimensions, colors, and button-size settings.

After KDE updates, rebuild the local override from the new `/usr/share` package and reapply the patch. `scripts/install-user.sh --check`, `--show-diff`, and `--update` automate this process and refuse to replace the working override if the patch no longer applies.

## 2. Install the commands

Install the helper and setup commands as root. Use `sudo` or open a root shell with `su`; the commands are the same either way.

```sh
sudo install -m 0755 scripts/kde-pin-auth /usr/local/bin/kde-pin-auth
sudo install -m 0755 scripts/kde-pin-set /usr/local/bin/kde-pin-set
sudo install -m 0755 scripts/kde-pin-test /usr/local/bin/kde-pin-test
```

`kde-pin-auth` reads the PAM token from stdin and accepts only values with the `pin:` prefix.

## 3. Set a PIN

Create or update the PIN database as root:

```sh
sudo kde-pin-set --user "$USER"
# or:
su -c "kde-pin-set --user $USER"
```

The PIN database should be owned by root:

```sh
sudo chown root:root /etc/kde-pin-auth.json
sudo chmod 0644 /etc/kde-pin-auth.json
```

The current script helper runs as the desktop user under `kscreenlocker`, so the config must be readable by that process. This exposes salted PIN hashes to local users; use this as a convenience fallback, not a strong authentication replacement. The current UI accepts digits `1-9`, requires at least four digits, and allows repeated digits.

Test the current system settings:

```sh
kde-pin-test
echo "1234" | kde-pin-test
```

## 4. Configure PAM

Use `seteuid` in `pam_exec.so` so the helper can read the root-owned file:

```pam
auth sufficient pam_exec.so quiet expose_authtok seteuid /usr/local/bin/kde-pin-auth
```

Add this line before the normal password modules. On KDE Neon, the working prototype used `/etc/pam.d/common-auth`. Prefer a KDE screen-locker-specific PAM file if your system provides one.

## 5. Safety Notes

This PIN unlock method is a convenience fallback for touchscreen systems where the virtual keyboard is unavailable. It is weaker than a normal password. Keep normal password unlock enabled and test changes before depending on the lock screen.

The automated installer is split into two parts:

```sh
./scripts/install-user.sh
su -c "./scripts/install-system.sh --user $USER"
```

`scripts/install.sh` is a convenience wrapper around both parts and supports either `sudo` or `su` for the system phase. After the system phase has been installed by an administrator, the desktop user can rerun `scripts/install-user.sh` independently to refresh only `~/.local` lock screen files.
