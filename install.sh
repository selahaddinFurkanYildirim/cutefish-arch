#!/usr/bin/env bash
# Install every Cutefish component on Arch Linux from the fork prebuilt releases.
set -eu

owner=selahaddinFurkanYildirim

# Every asset is a plain /usr tree, so extraction order does not matter.
repos=(
  cutefish-core
  cutefish-toolkit
  cutefish-framework
  qt-plugins
  icons
  wallpapers
  xdg-desktop-portal-cutefish
  cutefish-dm
  cutefish-computer-use
  calculator
  calendar
  clock
  disk-utility
  filemanager
  preview
  settings
  system-monitor
  terminal
  text-editor
  video-player
  cutefish-compositor-CustomRes
)

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

for repo in "${repos[@]}"; do
  url=$(curl -fsSL "https://api.github.com/repos/$owner/$repo/releases/latest" \
    | grep -oE 'https://[^"]+-archlinux-x86_64\.tar\.gz' | head -n 1)
  if [ -z "$url" ]; then
    printf 'No archlinux asset found for %s\n' "$repo" >&2
    exit 1
  fi
  printf 'Installing %s\n' "$repo"
  curl -fsSL "$url" -o "$work/$repo.tar.gz"
  sudo tar -xzf "$work/$repo.tar.gz" -C /
done

sudo ldconfig || true
printf '\nDone. Log out and back in to start Cutefish.\n'
