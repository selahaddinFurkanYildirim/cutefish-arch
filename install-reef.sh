#!/usr/bin/env bash
#
# install-reef.sh — Install or update Cutefish Reef on Arch Linux.
#
# Reef is Cutefish's macOS application compatibility layer. Upstream publishes
# it as Debian trixie nightly packages, not as an Arch release asset. This
# script downloads the latest cutefish-reef/cutefish-toolkit/cutefish-webkit
# packages, adds the few Debian trixie compatibility libraries they need
# (ICU 76, LLVM 19, libxml2 soname 2, ...) in a private prefix, and wires the
# result into /usr so binfmt_misc, the desktop files and Reef's relative
# libexec paths work exactly like the Debian package layout.
#
# Re-running the script updates to the current nightly versions.
# Use --force to reinstall even when the version manifest is unchanged.

set -euo pipefail

REEF_INDEX_URL="https://download.cutefish.org/reef/dists/trixie-nightly/main/binary-amd64/Packages.gz"
CUTEFISH_INDEX_URL="https://download.cutefish.org/debian/dists/trixie-nightly/main/binary-amd64/Packages.gz"
DEBIAN_INDEX_URL="https://deb.debian.org/debian/dists/trixie/main/binary-amd64/Packages.gz"

REEF_REPO_URL="https://download.cutefish.org/reef/"
CUTEFISH_REPO_URL="https://download.cutefish.org/debian/"
DEBIAN_REPO_URL="https://deb.debian.org/debian/"

PREFIX="/opt/cutefish-reef"
MANIFEST="$PREFIX/VERSIONS"

# Debian trixie packages whose sonames are older than Arch's current ones.
# They are extracted into a private library directory; nothing here replaces
# Arch's own ICU/libxml2/libjpeg packages.
DEBIAN_COMPAT_PACKAGES=(
  libicu76
  libjpeg62-turbo
  libxml2
  libjxl0.11
  libharfbuzz-icu0
  libatomic1
  libllvm19
  libclang-cpp19
  libedit2
  libz3-4
)

# Runtime pieces Reef and its WebKit/Chromium processes exec or dlopen.
ARCH_PACKAGES=(
  curl tar gzip xz binutils coreutils gawk grep sed
  mesa libglvnd libepoxy wayland libxkbcommon
  fontconfig freetype2 harfbuzz libpng libjpeg-turbo libwebp libtiff
  glib2 expat libdrm
  gstreamer gst-plugins-base gst-plugins-good gst-plugins-bad gst-libav
  libpipewire libpulse libsndfile libcups libxslt hyphen libexttextcat
  libva openjpeg2
  bubblewrap xdg-dbus-proxy lsof rsync
  gnome-keyring enchant nuspell hunspell aspell libvoikko hspell
  inter-font noto-fonts noto-fonts-emoji
)

force=0
case "${1:-}" in
  "" ) ;;
  -f|--force ) force=1 ;;
  -h|--help )
    sed -n '2,21p' "$0"
    exit 0
    ;;
  * )
    printf 'Unknown option: %s\n' "$1" >&2
    printf 'Usage: %s [--force]\n' "$0" >&2
    exit 2
    ;;
esac

if [ "$(uname -m)" != "x86_64" ]; then
  printf 'Reef nightly packages are amd64 only; this machine is %s.\n' "$(uname -m)" >&2
  exit 1
fi

if ! command -v curl >/dev/null 2>&1; then
  printf 'curl is required. Install it with: sudo pacman -S curl\n' >&2
  exit 1
fi

if [ "$(id -u)" -eq 0 ]; then
  SUDO=""
else
  if ! command -v sudo >/dev/null 2>&1; then
    printf 'Run this script as root or install sudo.\n' >&2
    exit 1
  fi
  SUDO="sudo"
fi

log() { printf '\n\033[1;36m==>\033[0m %s\n' "$*"; }

log "Installing Arch runtime dependencies (already installed packages are skipped)"
$SUDO pacman -S --needed --noconfirm "${ARCH_PACKAGES[@]}"

work="$(mktemp -d /tmp/cutefish-reef-install.XXXXXX)"
trap 'rm -rf "$work"' EXIT

fetch_index() {
  local url=$1 destination=$2
  curl -fsSL --retry 3 --retry-all-errors --retry-delay 2 "$url" | gzip -dc > "$destination"
}

# Print one field ("Version", "Filename", "SHA256", ...) from a deb822
# paragraph for the requested package name.
pkg_field() {
  local index=$1 wanted=$2 field=$3
  awk -v wanted="$wanted" -v field="$field" '
    BEGIN { RS = ""; FS = "\n" }
    {
      name = ""
      for (i = 1; i <= NF; i++) {
        if ($i ~ /^Package: /) {
          name = substr($i, 10)
          break
        }
      }
      if (name == wanted) {
        prefix = field ": "
        for (i = 1; i <= NF; i++) {
          if (index($i, prefix) == 1) {
            print substr($i, length(prefix) + 1)
            exit
          }
        }
        exit
      }
    }
  ' "$index"
}

log "Reading latest package indexes"
fetch_index "$REEF_INDEX_URL" "$work/reef-Packages"
fetch_index "$CUTEFISH_INDEX_URL" "$work/cutefish-Packages"
fetch_index "$DEBIAN_INDEX_URL" "$work/debian-Packages"

reef_version="$(pkg_field "$work/reef-Packages" cutefish-reef Version)"
reef_file="$(pkg_field "$work/reef-Packages" cutefish-reef Filename)"
reef_sha256="$(pkg_field "$work/reef-Packages" cutefish-reef SHA256)"

toolkit_version="$(pkg_field "$work/cutefish-Packages" cutefish-toolkit Version)"
toolkit_file="$(pkg_field "$work/cutefish-Packages" cutefish-toolkit Filename)"
toolkit_sha256="$(pkg_field "$work/cutefish-Packages" cutefish-toolkit SHA256)"

webkit_version="$(pkg_field "$work/cutefish-Packages" cutefish-webkit Version)"
webkit_file="$(pkg_field "$work/cutefish-Packages" cutefish-webkit Filename)"
webkit_sha256="$(pkg_field "$work/cutefish-Packages" cutefish-webkit SHA256)"

for value in "$reef_version" "$reef_file" "$reef_sha256" \
             "$toolkit_version" "$toolkit_file" "$toolkit_sha256" \
             "$webkit_version" "$webkit_file" "$webkit_sha256"; do
  if [ -z "$value" ]; then
    printf 'Failed to parse the Cutefish package index.\n' >&2
    exit 1
  fi
done

# Records: name<TAB>version<TAB>filename<TAB>sha256<TAB>repo-base<TAB>destination
records="$work/records.tsv"
{
  printf 'cutefish-reef\t%s\t%s\t%s\t%s\troot\n' \
    "$reef_version" "$reef_file" "$reef_sha256" "$REEF_REPO_URL"
  printf 'cutefish-toolkit\t%s\t%s\t%s\t%s\troot\n' \
    "$toolkit_version" "$toolkit_file" "$toolkit_sha256" "$CUTEFISH_REPO_URL"
  printf 'cutefish-webkit\t%s\t%s\t%s\t%s\troot\n' \
    "$webkit_version" "$webkit_file" "$webkit_sha256" "$CUTEFISH_REPO_URL"
} > "$records"

manifest="$work/VERSIONS"
{
  printf 'cutefish-reef=%s\n' "$reef_version"
  printf 'cutefish-toolkit=%s\n' "$toolkit_version"
  printf 'cutefish-webkit=%s\n' "$webkit_version"
} > "$manifest"

for package in "${DEBIAN_COMPAT_PACKAGES[@]}"; do
  version="$(pkg_field "$work/debian-Packages" "$package" Version)"
  filename="$(pkg_field "$work/debian-Packages" "$package" Filename)"
  sha256="$(pkg_field "$work/debian-Packages" "$package" SHA256)"
  if [ -z "$version" ] || [ -z "$filename" ] || [ -z "$sha256" ]; then
    printf 'Failed to parse Debian package: %s\n' "$package" >&2
    exit 1
  fi
  printf 'debian:%s=%s\n' "$package" "$version" >> "$manifest"
  printf '%s\t%s\t%s\t%s\t%s\tcompat\n' \
    "$package" "$version" "$filename" "$sha256" "$DEBIAN_REPO_URL" >> "$records"
done

if [ "$force" -eq 0 ] && [ -f "$MANIFEST" ] && cmp -s "$manifest" "$MANIFEST"; then
  log "Reef is already at the latest versions recorded in $MANIFEST"
  printf 'Use --force to reinstall.\n'
  exit 0
fi

verify_sha256() {
  local expected=$1 file=$2
  printf '%s  %s\n' "$expected" "$file" | sha256sum -c - >/dev/null
}

extract_deb() {
  local deb=$1 destination=$2
  local extract_dir data_archive
  extract_dir="$(mktemp -d "$work/deb.XXXXXX")"
  (
    cd "$extract_dir"
    ar x "$deb"
  )
  data_archive="$(find "$extract_dir" -maxdepth 1 -name 'data.tar.*' -print -quit)"
  if [ -z "$data_archive" ]; then
    printf 'No data archive found in %s\n' "$deb" >&2
    exit 1
  fi
  mkdir -p "$destination"
  tar -xf "$data_archive" -C "$destination"
  rm -rf "$extract_dir"
}

log "Downloading and verifying packages"
mkdir -p "$work/root" "$work/compat"

while IFS=$'\t' read -r name version filename sha256 repo_base destination; do
  url="${repo_base}${filename}"
  deb_path="$work/$(basename "$filename")"
  printf '  - %s %s\n' "$name" "$version"
  curl -fsSL --retry 5 --retry-all-errors --retry-delay 5 "$url" -o "$deb_path" || {
    printf 'Failed to download %s from %s\n' "$name" "$url" >&2
    printf 'The nightly index and pool can be briefly out of sync during\n' >&2
    printf 'upstream republishing; nothing was installed, just rerun.\n' >&2
    exit 1
  }
  verify_sha256 "$sha256" "$deb_path"
  extract_deb "$deb_path" "$work/$destination"
  rm -f "$deb_path"
done < "$records"

if [ ! -x "$work/root/usr/bin/reef" ]; then
  printf 'The cutefish-reef package did not contain usr/bin/reef.\n' >&2
  exit 1
fi

log "Installing into $PREFIX"
$SUDO mkdir -p "$PREFIX"
$SUDO rm -rf "$PREFIX/root" "$PREFIX/compat"
$SUDO cp -a "$work/root" "$PREFIX/root"
$SUDO cp -a "$work/compat" "$PREFIX/compat"
$SUDO cp -a "$manifest" "$PREFIX/VERSIONS"
$SUDO chown -R root:root "$PREFIX"

log "Wiring binaries, helpers, desktop files and binfmt_misc"
for binary in "$PREFIX"/root/usr/bin/reef*; do
  $SUDO install -o root -g root -m 755 "$binary" "/usr/bin/$(basename "$binary")"
done

# Hybrid Intel + NVIDIA laptops often enumerate the NVIDIA EGL device first.
# Reef's Metal translator needs a working Mesa/Intel GL 4.5 context; the
# proprietary NVIDIA EGL path can leave Reef on its software renderer (slow).
# /usr/bin/reef stays the real ELF (binfmt_misc interpreter), and this
# wrapper in /usr/local/bin (earlier in PATH, and used by the desktop files)
# forces Mesa when an Intel render node exists. A pre-set
# __EGL_VENDOR_LIBRARY_FILENAMES always wins. Children launched through
# binfmt inherit the exported environment.
cat > "$work/reef-wrapper" <<'WRAPPER'
#!/bin/sh
if [ -z "${__EGL_VENDOR_LIBRARY_FILENAMES:-}" ] && [ -r /usr/share/glvnd/egl_vendor.d/50_mesa.json ]; then
  for vendor in /sys/class/drm/renderD*/device/vendor; do
    [ -r "$vendor" ] || continue
    if [ "$(cat "$vendor" 2>/dev/null)" = "0x8086" ]; then
      export __EGL_VENDOR_LIBRARY_FILENAMES=/usr/share/glvnd/egl_vendor.d/50_mesa.json
      export __GLX_VENDOR_LIBRARY_NAME=mesa
      export MESA_LOADER_DRIVER_OVERRIDE=iris
      break
    fi
  done
fi
exec "/usr/bin/$(basename "$0")" "$@"
WRAPPER
$SUDO install -o root -g root -m 755 "$work/reef-wrapper" /usr/local/bin/reef
$SUDO install -o root -g root -m 755 "$work/reef-wrapper" /usr/local/bin/reef-diagnose

for helper_dir in cutefish-reef cutefish-webkit; do
  if [ -d "$PREFIX/root/usr/libexec/$helper_dir" ]; then
    $SUDO rm -rf "/usr/libexec/$helper_dir"
    $SUDO cp -a "$PREFIX/root/usr/libexec/$helper_dir" "/usr/libexec/$helper_dir"
    $SUDO chown -R root:root "/usr/libexec/$helper_dir"
  fi
done

# /usr/bin/reef resolves its framework tree as ../lib/cutefish-reef.
$SUDO ln -sfn "$PREFIX/root/usr/lib/cutefish-reef" /usr/lib/cutefish-reef

$SUDO install -d /usr/share/applications /usr/share/thumbnailers /etc/binfmt.d
$SUDO cp -a "$PREFIX"/root/usr/share/applications/cutefish-reef*.desktop \
  /usr/share/applications/
# Desktop launches should go through the Mesa wrapper, not bare /usr/bin/reef.
if [ -f /usr/share/applications/cutefish-reef.desktop ]; then
  $SUDO sed -i \
    -e 's|^Exec=/usr/bin/reef |Exec=/usr/local/bin/reef |' \
    -e 's|^TryExec=/usr/bin/reef|TryExec=/usr/local/bin/reef|' \
    /usr/share/applications/cutefish-reef.desktop
fi
if [ -f "$PREFIX/root/usr/share/thumbnailers/cutefish-reef.thumbnailer" ]; then
  $SUDO cp -a "$PREFIX/root/usr/share/thumbnailers/cutefish-reef.thumbnailer" \
    /usr/share/thumbnailers/
fi
$SUDO install -m 644 \
  "$PREFIX/root/usr/lib/binfmt.d/cutefish-reef.conf" \
  /etc/binfmt.d/cutefish-reef.conf

# Reef's app bind namespace only reliably sees standard /usr paths, so the
# multiarch libraries must live in /usr/lib/x86_64-linux-gnu (the Debian
# layout), not only under the private /opt prefix. Pointing ldconfig at the
# /opt directories alone leaves sandboxed GPU/Network helpers unable to
# find the host libraries ("a host library function is missing", then the
# Chromium GPU process aborts and the browser dies with SIGTRAP).
$SUDO install -d /usr/lib/x86_64-linux-gnu
$SUDO cp -a "$PREFIX/compat/usr/lib/x86_64-linux-gnu/." /usr/lib/x86_64-linux-gnu/
$SUDO cp -a "$PREFIX/root/usr/lib/x86_64-linux-gnu/." /usr/lib/x86_64-linux-gnu/
cat > "$work/00-cutefish-reef.conf" <<EOF
/usr/lib/x86_64-linux-gnu
EOF
$SUDO install -m 644 "$work/00-cutefish-reef.conf" \
  /etc/ld.so.conf.d/00-cutefish-reef.conf

$SUDO ldconfig
$SUDO systemctl restart systemd-binfmt.service 2>/dev/null || true
$SUDO update-desktop-database /usr/share/applications 2>/dev/null || true

# Smoke-test toolkit/compositor compatibility. The toolkit requires a
# Wayland global that only a compositor from the same nightly build provides;
# a newer toolkit on an older compositor exits immediately with
# "the compositor lacks a required global". reef-diagnose initializes the
# toolkit, so a short run distinguishes that failure (fast) from a healthy
# start (still running GPU checks when the timeout hits). Only run it inside
# a graphical session; headless installs skip this check.
if [ -n "${WAYLAND_DISPLAY:-}" ] && [ -n "${XDG_RUNTIME_DIR:-}" ] && \
   [ -S "$XDG_RUNTIME_DIR/$WAYLAND_DISPLAY" ]; then
  log "Smoke-testing toolkit/compositor compatibility"
  smoke_log="$work/smoke.log"
  smoke_report="$work/smoke-report.txt"
  set +e
  timeout 30 /usr/bin/reef-diagnose "$smoke_report" >"$smoke_log" 2>&1
  smoke_status=$?
  set -e
  if grep -qE 'lacks a required global|cannot connect to the Wayland compositor' "$smoke_log" 2>/dev/null || \
     grep -qE 'lacks a required global|cannot connect to the Wayland compositor' "$smoke_report" 2>/dev/null; then
    printf 'Smoke test failed: the installed cutefish-toolkit does not match\n' >&2
    printf 'your cutefish-compositor build. Update every component to the same\n' >&2
    printf 'nightly with install.sh, then rerun this script.\n' >&2
    exit 1
  fi
  if ldd /usr/bin/reef-diagnose 2>/dev/null | grep -q 'not found'; then
    printf 'Smoke test failed: reef-diagnose has unresolved libraries:\n' >&2
    ldd /usr/bin/reef-diagnose 2>/dev/null | grep 'not found' >&2
    exit 1
  fi
  printf '  smoke test passed (reef-diagnose exit %s within 30s)\n' "$smoke_status"
else
  log "Skipping smoke test (no graphical session detected)"
fi

# Associate .app bundles with Reef and migrate per-user app launchers.
# reef-install-package creates ~/.local/share/cutefish-reef/bin/<App>
# symlinks pointing at the reef executable that installed the app. After a
# prefix migration or manual install, repoint those at /usr/bin/reef.
migrate_user_integration() {
  local user_home user_name group_name
  if [ "$(id -u)" -eq 0 ] && [ -n "${SUDO_USER:-}" ]; then
    user_name="$SUDO_USER"
    user_home="$(getent passwd "$user_name" | cut -d: -f6)"
    group_name="$(id -gn "$user_name")"
  else
    user_name="$(id -un)"
    user_home="$HOME"
    group_name="$(id -gn)"
  fi

  if command -v xdg-mime >/dev/null 2>&1; then
    if [ "$(id -u)" -eq 0 ]; then
      sudo -u "$user_name" xdg-mime default \
        cutefish-reef.desktop application/x-apple-app 2>/dev/null || true
    else
      xdg-mime default cutefish-reef.desktop application/x-apple-app 2>/dev/null || true
    fi
  fi

  # Replace any stale ~/.local/bin/reef (e.g. from an earlier manual prefix
  # install): its private library paths are not visible inside Reef's app
  # bind namespace, which breaks sandboxed helper processes (GPU/Network).
  mkdir -p "$user_home/.local/bin"
  ln -sfn /usr/local/bin/reef "$user_home/.local/bin/reef"
  ln -sfn /usr/local/bin/reef-diagnose "$user_home/.local/bin/reef-diagnose"
  if [ "$(id -u)" -eq 0 ]; then
    chown -h "$user_name:$group_name" \
      "$user_home/.local/bin/reef" "$user_home/.local/bin/reef-diagnose" \
      2>/dev/null || true
  fi

  # Keychain compatibility talks to the freedesktop Secret Service.
  # gnome-keyring is installed above; make sure its user socket is enabled
  # so the daemon activates on demand and silently (no KDE wallet needed).
  if [ "$(id -u)" -eq 0 ]; then
    sudo -u "$user_name" env XDG_RUNTIME_DIR="/run/user/$(id -u "$user_name")" \
      systemctl --user enable --now gnome-keyring-daemon.socket 2>/dev/null || true
  else
    systemctl --user enable --now gnome-keyring-daemon.socket 2>/dev/null || true
  fi

  local launcher_dir="$user_home/.local/share/cutefish-reef/bin"
  [ -d "$launcher_dir" ] || return 0

  find "$launcher_dir" -maxdepth 1 -type l -print0 2>/dev/null |
    while IFS= read -r -d '' link; do
      target="$(readlink "$link")"
      case "$target" in
        */reef) ln -sfn /usr/bin/reef "$link" ;;
      esac
    done

  if [ "$(id -u)" -eq 0 ]; then
    chown -R "$user_name:$group_name" "$user_home/.local/share/cutefish-reef" 2>/dev/null || true
  fi
}
migrate_user_integration

cat <<EOF

Done. Reef $(sed -n 's/^cutefish-reef=//p' "$manifest") is installed.

Run a macOS application bundle with:

    reef /path/to/App.app

Re-run this script to update. Use --force to reinstall this version.

Notes:
  * gnome-keyring provides the freedesktop Secret Service used by the
    macOS Keychain compatibility layer.
  * The first launch compiles/caches GPU shaders and can be slow.
  * cutefish-toolkit must be from the same nightly build as
    cutefish-compositor; a mismatch exits with "the compositor lacks a
    required global". Update all components together with install.sh.
  * If a specific bundle cannot find its data, launch it from the directory
    that contains the .app bundle, as upstream documents.
EOF
