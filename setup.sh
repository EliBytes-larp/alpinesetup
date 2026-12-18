#!/bin/sh
set -eu

[ -f "$0" ] && [ ! -x "$0" ] && chmod +x "$0" 2>/dev/null || true

if [ "$(id -u)" -ne 0 ]; then
    command -v doas >/dev/null 2>&1 && exec doas sh "$0" "$@"
    command -v sudo >/dev/null 2>&1 && exec sudo sh "$0" "$@"
    exec su -c "sh '$0' $*" root
fi

step() { printf "\n\033[1;34m->\033[0m \033[1m%s\033[0m\n" "$1"; }
sub()  { printf "   \033[2m->\033[0m %s\n" "$1"; }
ok()   { printf "\n\033[1;36m->\033[0m \033[1m%s\033[0m\n" "$1"; }
die()  { printf "\n\033[1;31m->\033[0m %s\n" "$1" >&2; exit 1; }

detect_user() {
    USER_NAME="${DOAS_USER:-${SUDO_USER:-$(awk -F: '$3 >= 1000 && $1 != "nobody" {print $1; exit}' /etc/passwd)}}"
    [ -n "$USER_NAME" ] && id "$USER_NAME" >/dev/null 2>&1 || die "No standard user found"
    USER_UID="$(id -u "$USER_NAME")"
    USER_GID="$(id -g "$USER_NAME")"
    USER_HOME="$(awk -F: -v u="$USER_NAME" '$1 == u {print $6; exit}' /etc/passwd)"
}

setup_privileges() {
    step "Configuring repos, doas & all user groups"
    sed -i 's|^#\(https\?://.*/main\)|\1|; s|^#\(https\?://.*/community\)|\1|' /etc/apk/repositories
    apk update -q && apk add -q doas

    mkdir -p /etc/doas.d
    [ -f /etc/doas.d/doas.conf ] || echo "permit persist :wheel" > /etc/doas.d/doas.conf
    chown root:root /etc/doas.d/doas.conf
    chmod 0600 /etc/doas.d/doas.conf

    for grp in root wheel adm audio video input seat netdev plugdev storage optical disk cdrom floppy tape usb users dialout lp kvm render tty games ftp; do
        addgroup "$grp" 2>/dev/null || true
        addgroup "$USER_NAME" "$grp" 2>/dev/null || true
    done
}

debloat_system() {
    step "Removing unused setup scripts, boot daemons & bloatware"
    for svc in udisks2 polkit crond sshd chronyd klogd syslog acpid; do
        rc-service "$svc" stop >/dev/null 2>&1 || true
        rc-update del "$svc" boot default sysinit >/dev/null 2>&1 || true
    done

    sed -i 's|^tty\([3-6]\):|#tty\1:|' /etc/inittab 2>/dev/null || true

    apk del -q \
        papirus-icon-theme \
        udiskie udisks2 udisks2-openrc \
        xterm xarchiver \
        linux-firmware-dell linux-firmware-hp linux-firmware-lenovo \
        gvfs gvfs-fuse gvfs-mtp gvfs-gphoto2 gvfs-smb gvfs-archive \
        chrony openssh-server \
        2>/dev/null || true

    rm -f \
        /usr/sbin/setup-alpine \
        /usr/sbin/setup-apkcache \
        /usr/sbin/setup-apkrepos \
        /usr/sbin/setup-bootable \
        /usr/sbin/setup-desktop \
        /usr/sbin/setup-disk \
        /usr/sbin/setup-dns \
        /usr/sbin/setup-hostname \
        /usr/sbin/setup-interfaces \
        /usr/sbin/setup-keymap \
        /usr/sbin/setup-lbu \
        /usr/sbin/setup-mta \
        /usr/sbin/setup-ntp \
        /usr/sbin/setup-proxy \
        /usr/sbin/setup-sshd \
        /usr/sbin/setup-timezone \
        /usr/sbin/setup-user \
        /usr/sbin/setup-wayland-base \
        /usr/sbin/setup-xen-dom0 \
        /usr/sbin/setup-xorg-base
}

install_packages() {
    step "Installing udev, firmware, iwd, filesystem & Adwaita"
    setup-devd udev
    apk add -q \
        linux-firmware-other linux-firmware-rtl_nic linux-firmware-mediatek \
        wireless-regdb iwd openresolv iw dbus \
        exfatprogs ntfs-3g dosfstools \
        adwaita-icon-theme
    rm -rf /var/cache/apk/* /tmp/*
}

configure_system() {
    step "Configuring environment, runtime dir & dark theme"
    rc-update add dbus default >/dev/null 2>&1 || true
    rc-service dbus start >/dev/null 2>&1 || true

    cat << 'EOF' > /etc/profile.d/99-env.sh
export GTK_THEME="Adwaita:dark"
export GTK2_RC_FILES="$HOME/.gtkrc-2.0"
if [ -z "${XDG_RUNTIME_DIR:-}" ]; then
    export XDG_RUNTIME_DIR="/tmp/$(id -u)-runtime-dir"
    mkdir -p "$XDG_RUNTIME_DIR"
    chmod 0700 "$XDG_RUNTIME_DIR"
fi
EOF
    chmod 0755 /etc/profile.d/99-env.sh

    mkdir -p "$USER_HOME/.config/gtk-3.0" "$USER_HOME/.config/gtk-4.0"
    printf "[Settings]\ngtk-theme-name=Adwaita-dark\ngtk-icon-theme-name=Adwaita\ngtk-application-prefer-dark-theme=1\n" > "$USER_HOME/.config/gtk-3.0/settings.ini"
    printf "[Settings]\ngtk-theme-name=Adwaita-dark\ngtk-icon-theme-name=Adwaita\ngtk-application-prefer-dark-theme=1\n\n[AdwStyleManager]\ncolor-scheme=ADW_COLOR_SCHEME_PREFER_DARK\n" > "$USER_HOME/.config/gtk-4.0/settings.ini"
    printf 'gtk-theme-name="Adwaita-dark"\ngtk-icon-theme-name="Adwaita"\n' > "$USER_HOME/.gtkrc-2.0"
    chown -R "$USER_UID:$USER_GID" "$USER_HOME/.config" "$USER_HOME/.gtkrc-2.0"
}

setup_iwd() {
    step "Configuring iwd & eliminating udhcpc boot delay"
    SAVED_SSID="$(awk -F'"' '/^[[:space:]]*ssid=/{print $2; exit}' /etc/wpa_supplicant/wpa_supplicant.conf 2>/dev/null || true)"
    SAVED_PSK="$(awk -F'"' '/^[[:space:]]*psk=/{print $2; exit}' /etc/wpa_supplicant/wpa_supplicant.conf 2>/dev/null || true)"

    mkdir -p /etc/iwd /var/lib/iwd
    chmod 0700 /var/lib/iwd

    cat << 'EOF' > /etc/iwd/main.conf
[General]
EnableNetworkConfiguration=true

[Network]
NameResolvingService=resolvconf
EOF

    if [ -n "$SAVED_SSID" ] && [ -n "$SAVED_PSK" ]; then
        printf "[Security]\nPassphrase=%s\n" "$SAVED_PSK" > "/var/lib/iwd/${SAVED_SSID}.psk"
        chmod 0600 "/var/lib/iwd/${SAVED_SSID}.psk"
        sub "Imported Wi-Fi credentials for $SAVED_SSID"
    fi

    for svc in wpa_supplicant networking; do
        rc-service "$svc" stop >/dev/null 2>&1 || true
        rc-update del "$svc" boot default >/dev/null 2>&1 || true
    done
    killall udhcpc 2>/dev/null || true
    apk del -q wpa_supplicant 2>/dev/null || true

    printf "auto lo\niface lo inet loopback\n" > /etc/network/interfaces

    rc-update add iwd default >/dev/null 2>&1 || true
    rc-service iwd start >/dev/null 2>&1 || true
    sleep 2

    for iface in $(iw dev 2>/dev/null | awk '$1 == "Interface" {print $2}'); do
        ip link set "$iface" up 2>/dev/null || true
        iw dev "$iface" set power_save off 2>/dev/null || true
        [ -n "$SAVED_SSID" ] && iwctl station "$iface" connect "$SAVED_SSID" >/dev/null 2>&1 || true
    done
}

main() {
    detect_user
    sub "Target user: $USER_NAME ($USER_UID)"
    setup_privileges
    debloat_system
    install_packages
    configure_system
    setup_iwd
    ok "Fresh setup complete"
    printf "   Reboot now? [y/N] "
    read -r ans || ans="n"
    case "$ans" in
        [yY]|[yY][eE][sS]) reboot ;;
        *) sub "Use 'iwctl' to scan/connect to Wi-Fi" ;;
    esac
}

main "$@"
