#!/usr/bin/env bash
# Make cutefish-dm usable as the display manager on Arch Linux.
# Idempotent; safe to re-run. Run as root: sudo ./fix-cutefish-dm-arch.sh
set -eu

if [ "$EUID" -ne 0 ]; then
    printf 'Run as root: sudo %s\n' "$0" >&2
    exit 1
fi

# 1. cutefish-dm runs the login screen as its own system user; the
# prebuilt packages do not create it on Arch ("No login screen user
# cutefish-greeter").
if ! id cutefish-greeter >/dev/null 2>&1; then
    useradd --system --home-dir /var/lib/cutefish-greeter \
        --shell /usr/bin/nologin cutefish-greeter
fi
usermod -aG video cutefish-greeter
mkdir -p /var/lib/cutefish-greeter
chown cutefish-greeter:cutefish-greeter /var/lib/cutefish-greeter
greeter_uid=$(id -u cutefish-greeter)

# 2. logind normally creates /run/user/<uid> for sessions, but the
# greeter PAM session bypasses it, leaving XDG_RUNTIME_DIR unset and
# the greeter compositor unable to create its Wayland socket.
printf 'd /run/user/%s 0700 cutefish-greeter cutefish-greeter -\n' \
    "$greeter_uid" > /etc/tmpfiles.d/cutefish-greeter.conf
systemd-tmpfiles --create /etc/tmpfiles.d/cutefish-greeter.conf
mkdir -p "/run/user/$greeter_uid"
chown cutefish-greeter:cutefish-greeter "/run/user/$greeter_uid"
chmod 700 "/run/user/$greeter_uid"

# 3. The shipped PAM files are Debian templates: "@include common-*"
# does not exist on Arch and pam_selinux.so is absent. Point them at
# Arch's system-auth stack, drop the SELinux lines, and add
# pam_systemd.so so sessions get XDG_RUNTIME_DIR (Arch's system-auth
# session stack has none).
for pam in /etc/pam.d/cutefish-dm /etc/pam.d/cutefish-dm-greeter; do
    [ -f "$pam" ] || continue
    [ -f "$pam.bak" ] || cp -a "$pam" "$pam.bak"
    sed -i \
        -e 's/^@include[[:space:]]*common-auth/auth include system-auth/' \
        -e 's/^@include[[:space:]]*common-account/account include system-auth/' \
        -e 's/^@include[[:space:]]*common-session/session include system-auth/' \
        -e 's/^@include[[:space:]]*common-password/password include system-auth/' \
        -e '/pam_selinux/d' \
        "$pam"
    grep -q 'pam_systemd\.so' "$pam" || \
        sed -i '/^session required[[:space:]]*pam_env.so$/i session optional pam_systemd.so' "$pam"
done

# 4. Make cutefish-dm the display manager.
systemctl disable greetd.service sddm.service lightdm.service 2>/dev/null || true
systemctl enable cutefish-dm.service
systemctl reset-failed cutefish-dm.service 2>/dev/null || true

printf '\nDone. Reboot, or restart the greeter now:\n  sudo systemctl restart cutefish-dm\n'
