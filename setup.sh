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
    step "Configuring repos & groups"
    sed -i 's|^#\(https\?://.*/main\)|\1|; s|^#\(https\?://.*/community\)|\1|' /etc/apk/repositories
    apk update -q
    apk add -q doas

    for grp in wheel audio video input seat netdev plugdev storage optical disk cdrom usb users; do
        addgroup "$grp" 2>/dev/null || true
    done

    for u in $(awk -F: '$3 >= 1000 && $1 != "nobody" {print $1}' /etc/passwd); do
        for g in $(awk -F: '$3 < 1000 && $1 !~ /^(wheel|audio|video|input|seat|netdev|plugdev|storage|optical|render|kvm|dialout|lpadmin|lp|disk|cdrom|floppy|tape|usb|games|users)$/{print $1}' /etc/group); do
            deluser "$u" "$g" 2>/dev/null || true
        done
        for grp in wheel audio video input seat netdev plugdev storage optical disk cdrom usb users; do
            addgroup "$u" "$grp" 2>/dev/null || true
        done
    done

    rm -rf /etc/polkit-1/rules.d/00-admin.rules /etc/polkit-1/rules.d/10-udisks2.rules 2>/dev/null || true
}

install_packages() {
    step "Installing iwd, firmware, storage & theme packages"
    setup-devd udev
    apk add -q \
        linux-firmware-other linux-firmware-rtl_nic linux-firmware-mediatek \
        wireless-regdb iwd openresolv iw dbus \
        fuse3 exfatprogs ntfs-3g dosfstools \
        papirus-icon-theme adwaita-icon-theme gsettings-desktop-schemas
    apk cache clean 2>/dev/null || rm -rf /var/cache/apk/*
}

configure_system() {
    step "Configuring services, runtime dir & dark theme"
    for svc in elogind polkit; do
        rc-service "$svc" stop >/dev/null 2>&1 || true
        rc-update del "$svc" boot default >/dev/null 2>&1 || true
    done
    apk del -q elogind polkit-elogind polkit dbus-x11 gvfs gvfs-fuse gvfs-mtp udisks2 2>/dev/null || true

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
    rm -f /etc/profile.d/99-dark-theme.sh

    mkdir -p "$USER_HOME/.config/gtk-3.0" "$USER_HOME/.config/gtk-4.0"
    printf "[Settings]\ngtk-theme-name=Adwaita-dark\ngtk-icon-theme-name=Papirus-Dark\ngtk-application-prefer-dark-theme=1\n" > "$USER_HOME/.config/gtk-3.0/settings.ini"
    printf "[Settings]\ngtk-theme-name=Adwaita-dark\ngtk-icon-theme-name=Papirus-Dark\ngtk-application-prefer-dark-theme=1\n\n[AdwStyleManager]\ncolor-scheme=ADW_COLOR_SCHEME_PREFER_DARK\n" > "$USER_HOME/.config/gtk-4.0/settings.ini"
    printf 'gtk-theme-name="Adwaita-dark"\ngtk-icon-theme-name="Papirus-Dark"\n' > "$USER_HOME/.gtkrc-2.0"
    chown -R "$USER_UID:$USER_GID" "$USER_HOME/.config" "$USER_HOME/.gtkrc-2.0"
}

migrate_wifi() {
    step "Configuring iwd & removing NetworkManager/wpa_supplicant"
    SAVED_SSID="$(awk -F'"' '/^[[:space:]]*ssid=/{print $2; exit}' /etc/wpa_supplicant/wpa_supplicant.conf 2>/dev/null || true)"
    SAVED_PSK="$(awk -F'"' '/^[[:space:]]*psk=/{print $2; exit}' /etc/wpa_supplicant/wpa_supplicant.conf 2>/dev/null || true)"

    if [ -z "$SAVED_SSID" ] && ls /etc/NetworkManager/system-connections/*.nmconnection >/dev/null 2>&1; then
        NM_FILE="$(ls /etc/NetworkManager/system-connections/*.nmconnection | head -n 1)"
        SAVED_SSID="$(awk -F'=' '/^ssid=/{print $2; exit}' "$NM_FILE" 2>/dev/null || true)"
        SAVED_PSK="$(awk -F'=' '/^psk=/{print $2; exit}' "$NM_FILE" 2>/dev/null || true)"
    fi

    mkdir -p /etc/iwd /var/lib/iwd
    chmod 0700 /var/lib/iwd

    cat << 'EOF' > /etc/iwd/main.conf
[General]
EnableNetworkConfiguration=true

[Network]
NameResolvingService=resolvconf
EOF

    if [ -n "$SAVED_SSID" ] && [ -n "$SAVED_PSK" ]; then
        cat << EOF > "/var/lib/iwd/${SAVED_SSID}.psk"
[Security]
Passphrase=${SAVED_PSK}
EOF
        chmod 0600 "/var/lib/iwd/${SAVED_SSID}.psk"
        sub "Imported $SAVED_SSID into /var/lib/iwd"
    fi

    rc-service networkmanager stop >/dev/null 2>&1 || true
    rc-update del networkmanager boot default >/dev/null 2>&1 || true
    rc-service wpa_supplicant stop >/dev/null 2>&1 || true
    rc-update del wpa_supplicant boot default >/dev/null 2>&1 || true
    rc-update del networking boot >/dev/null 2>&1 || true

    apk del -q networkmanager networkmanager-wifi networkmanager-tui wpa_supplicant 2>/dev/null || true

    rc-update add iwd boot >/dev/null 2>&1 || true
    rc-service iwd restart >/dev/null 2>&1 || rc-service iwd start >/dev/null 2>&1 || true
    sleep 3

    for iface in $(iw dev 2>/dev/null | awk '$1 == "Interface" {print $2}'); do
        ip link set "$iface" up 2>/dev/null || true
        iw dev "$iface" set power_save off 2>/dev/null || true
        [ -n "$SAVED_SSID" ] && iwctl station "$iface" connect "$SAVED_SSID" >/dev/null 2>&1 || true
    done
}

main() {
    detect_user
    sub "User: $USER_NAME ($USER_UID)"
    setup_privileges
    install_packages
    configure_system
    migrate_wifi
    ok "Setup complete"
    printf "   Reboot now? [y/N] "
    read -r ans || ans="n"
    case "$ans" in
        [yY]|[yY][eE][sS]) reboot ;;
        *) sub "Run iwctl to manage Wi-Fi" ;;
    esac
}

main "$@"
