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
