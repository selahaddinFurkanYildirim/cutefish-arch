# Cutefish Arch Installer

Unofficial Arch Linux prebuilt releases of the Cutefish desktop components.
Each component lives in its own fork under
[selahaddinFurkanYildirim](https://github.com/selahaddinFurkanYildirim),
forked from [cutefishos](https://github.com/cutefishos), and carries one
`fork-YYYY.MM.DD` release with an `archlinux` tarball asset.

## Install everything with one command

```bash
curl -fsSL https://raw.githubusercontent.com/selahaddinFurkanYildirim/cutefish-arch/main/install.sh | bash
```

The script downloads the latest `archlinux` asset of every component
(including the compositor from `cutefish-compositor-CustomRes`) and extracts
it under `/` with `sudo tar`. Log out and back in afterwards.

Requirements: Arch Linux x86_64 with the Qt 6 runtime and Skia available
(the usual Qt/KDE-capable Arch or CachyOS setup), plus `curl` and `sudo`.

## Reef: run macOS applications

[Reef](https://cutefish.org/reef) is Cutefish's compatibility layer for
macOS `.app` bundles. Upstream publishes it only as Debian trixie nightly
packages, so this repository has a separate installer that downloads the
latest `cutefish-reef`, `cutefish-toolkit` and `cutefish-webkit` packages,
adds the older Debian sonames they require in a private prefix, and wires
everything into the normal `/usr` layout:

```bash
curl -fsSL https://raw.githubusercontent.com/selahaddinFurkanYildirim/cutefish-arch/main/install-reef.sh | bash
```

The script verifies package SHA256 checksums, installs runtime dependencies
with `pacman` (bubblewrap, xdg-dbus-proxy, lsof, rsync, GStreamer,
gnome-keyring, fonts), places Reef under `/opt/cutefish-reef`, installs the
`/usr/bin/reef` launchers, helpers, desktop files and binfmt_misc handler,
then runs `ldconfig`. The multiarch libraries are also copied to
`/usr/lib/x86_64-linux-gnu`: Reef's app bind namespace does not reliably
see the private `/opt` prefix, and helpers that cannot find the host
libraries abort (Chromium bundles then die with SIGTRAP). Note the toolkit
must match the installed compositor build — a newer toolkit exits with
"the compositor lacks a required global" on an older compositor.

Run an app bundle with:

```bash
reef /path/to/App.app
```

Re-run the same command to update; installed versions are recorded in
`/opt/cutefish-reef/VERSIONS`. Pass `--force` to reinstall the current
versions. `gnome-keyring` supplies the Secret Service used by the Keychain
compatibility layer (the installer enables its user socket), and the first
launch can be slow while GPU shaders are cached.

On hybrid Intel + NVIDIA machines the installer puts a small wrapper at
`/usr/local/bin/reef` (the real ELF stays at `/usr/bin/reef`, which is also
the binfmt_misc interpreter) that forces Mesa and the Intel Iris driver
when an Intel render node exists. Without this, Reef can pick the
proprietary NVIDIA EGL device, fail its OpenGL 4.5/Metal checks and fall
back to slow software rendering. Exporting
`__EGL_VENDOR_LIBRARY_FILENAMES` yourself overrides the wrapper. The
installer also replaces a stale `~/.local/bin/reef` from earlier manual
prefix installs with a symlink to this wrapper: library paths under
`~/.local/share/...` are not visible inside Reef's app bind namespace and
break its sandboxed GPU/Network helper processes.

If a Chromium-based bundle (e.g. Helium) still shows a macOS Keychain
dialog, close its other instances first; passing `--use-mock-keychain`
for that launch bypasses the system keychain entirely. Reef's own
compatibility list does not include Chromium browsers — they are the
heaviest Metal/ANGLE translation case and can remain slow even when Reef
itself is installed correctly. For everyday browsing on Arch, prefer the
native Linux browser package.

## Display manager fix (cutefish-dm on Arch)

The `cutefish-dm` prebuilt ships Debian PAM templates and assumes a
`cutefish-greeter` system user that Arch packages do not create, so
out of the box the greeter dies with `No login screen user
cutefish-greeter`, PAM `@include common-*` errors, and
`XDG_RUNTIME_DIR is invalid` (Arch's `system-auth` session stack has
no `pam_systemd.so`, and the greeter session bypasses logind's
runtime-dir creation).

`install.sh` applies the fix automatically after extracting the
components: it creates the `cutefish-greeter` user, recreates
`/run/user/<uid>` via tmpfiles, rewrites the PAM files to Arch's
`system-auth` stack (dropping the absent `pam_selinux.so` lines,
adding `pam_systemd.so`), and enables `cutefish-dm` as the display
manager (disabling greetd/sddm/lightdm if present).

Already installed? Run the same fix standalone (idempotent):

```bash
sudo ./fix-cutefish-dm-arch.sh
sudo systemctl restart cutefish-dm   # or reboot
```

## Global application menus

When `appmenu-gtk-module` is installed, its `gtk-shell-wayland` backend can
replace the menu and action object paths that native Wayland GTK applications
export themselves with paths to empty exporters. Applications such as
Xournal++ then show only their name in the Cutefish menu bar.

`install.sh` writes `/etc/xdg/appmenu-gtk-module/cutefish.conf` with
`backends-allowed=x11`, keeping the module's X11/AppMenu bridge while letting
native Wayland GTK applications use their own working `org.gtk.Menus` and
`org.gtk.Actions` paths. Log out and back in after changing this setting.

## Components

Libraries: `cutefish-core`, `cutefish-toolkit`, `cutefish-framework`,
`qt-plugins`, `icons`, `wallpapers`.

Session and portals: `cutefish-dm`, `cutefish-computer-use`,
`xdg-desktop-portal-cutefish`, `cutefish-compositor-CustomRes`.

Applications: `calculator`, `calendar`, `clock`, `disk-utility`,
`filemanager`, `preview`, `settings`, `system-monitor`, `terminal`,
`text-editor`, `video-player`.

Each component keeps its own license. This installer repository is
BSD-3-Clause; see [LICENSE](LICENSE).
