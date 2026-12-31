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
