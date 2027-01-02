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

# appmenu-gtk-module's gtk-shell-wayland backend can replace the menu and
# action paths GTK exports itself with paths to empty exporters. Cutefish's
# compositor implements gtk_shell1, so keep the module's X11/AppMenu bridge
# and let native Wayland GTK clients use GTK's own D-Bus addresses.
configure_appmenu_module() {
    printf 'Configuring appmenu-gtk-module for Cutefish\n'
    sudo install -d -m 0755 /etc/xdg/appmenu-gtk-module
    sudo tee /etc/xdg/appmenu-gtk-module/cutefish.conf >/dev/null <<'EOF'
[Core]
backends-allowed=x11
EOF
}
configure_appmenu_module

# cutefish-dm needs Arch-specific user/PAM fixes before its greeter
# can start; otherwise it exits with "No login screen user
# cutefish-greeter" / PAM errors. Standalone version for already
# installed systems: fix-cutefish-dm-arch.sh in this repo.
fix_cutefish_dm() {
    if ! id cutefish-greeter >/dev/null 2>&1; then
        sudo useradd --system --home-dir /var/lib/cutefish-greeter \
            --shell /usr/bin/nologin cutefish-greeter
    fi
    sudo usermod -aG video cutefish-greeter
    sudo mkdir -p /var/lib/cutefish-greeter
    sudo chown cutefish-greeter:cutefish-greeter /var/lib/cutefish-greeter
    greeter_uid=$(id -u cutefish-greeter)
    printf 'd /run/user/%s 0700 cutefish-greeter cutefish-greeter -\n' \
        "$greeter_uid" | sudo tee /etc/tmpfiles.d/cutefish-greeter.conf >/dev/null
    sudo systemd-tmpfiles --create /etc/tmpfiles.d/cutefish-greeter.conf
    sudo mkdir -p "/run/user/$greeter_uid"
    sudo chown cutefish-greeter:cutefish-greeter "/run/user/$greeter_uid"
    sudo chmod 700 "/run/user/$greeter_uid"
    for pam in /etc/pam.d/cutefish-dm /etc/pam.d/cutefish-dm-greeter; do
        [ -f "$pam" ] || continue
        [ -f "$pam.bak" ] || sudo cp -a "$pam" "$pam.bak"
        sudo sed -i \
            -e 's/^@include[[:space:]]*common-auth/auth include system-auth/' \
            -e 's/^@include[[:space:]]*common-account/account include system-auth/' \
            -e 's/^@include[[:space:]]*common-session/session include system-auth/' \
            -e 's/^@include[[:space:]]*common-password/password include system-auth/' \
            -e '/pam_selinux/d' \
            "$pam"
        grep -q 'pam_systemd\.so' "$pam" || \
            sudo sed -i '/^session required[[:space:]]*pam_env.so$/i session optional pam_systemd.so' "$pam"
    done
    sudo systemctl disable greetd.service sddm.service lightdm.service 2>/dev/null || true
    sudo systemctl enable cutefish-dm.service
    sudo systemctl reset-failed cutefish-dm.service 2>/dev/null || true
}
fix_cutefish_dm

printf '\nDone. Reboot to start Cutefish with cutefish-dm.\n'
