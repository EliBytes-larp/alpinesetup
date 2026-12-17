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
    step "Configuring repos, groups & polkit"
    sed -i 's|^#\(https\?://.*/main\)|\1|; s|^#\(https\?://.*/community\)|\1|' /etc/apk/repositories
    apk update -q
    apk add -q doas
    apk del -q mkrundir 2>/dev/null || true

    for grp in wheel input netdev plugdev storage optical disk cdrom usb users; do
        addgroup "$grp" 2>/dev/null || true
    done

    for u in $(awk -F: '$3 >= 1000 && $1 != "nobody" {print $1}' /etc/passwd); do
        for g in $(awk -F: '$3 < 1000 && $1 !~ /^(wheel|audio|video|input|netdev|plugdev|storage|optical|render|kvm|dialout|lpadmin|lp|disk|cdrom|floppy|tape|usb|games|users)$/{print $1}' /etc/group); do
            deluser "$u" "$g" 2>/dev/null || true
        done
        for grp in wheel input netdev plugdev storage optical disk cdrom usb users; do
            addgroup "$u" "$grp" 2>/dev/null || true
        done
    done

    mkdir -p /etc/polkit-1/rules.d
    cat << 'EOF' > /etc/polkit-1/rules.d/00-admin.rules
polkit.addRule(function(action, subject) {
    if (subject.isInGroup("wheel")) return polkit.Result.YES;
});
EOF

    cat << 'EOF' > /etc/polkit-1/rules.d/10-udisks2.rules
polkit.addRule(function(action, subject) {
    if ((action.id == "org.freedesktop.udisks2.filesystem-mount-system" ||
         action.id == "org.freedesktop.udisks2.filesystem-mount" ||
         action.id == "org.freedesktop.udisks2.eject-media") &&
        subject.isInGroup("plugdev")) return polkit.Result.YES;
});
EOF
}

install_packages() {
    step "Installing Wi-Fi, USB, storage & theme packages"
    setup-devd udev
    apk add -q \
        linux-firmware-other linux-firmware-rtl_nic linux-firmware-mediatek \
        wireless-regdb wpa_supplicant networkmanager networkmanager-wifi networkmanager-tui iw \
        dbus dbus-x11 elogind polkit-elogind \
        gvfs gvfs-fuse gvfs-mtp udisks2 fuse3 exfatprogs ntfs-3g dosfstools \
        papirus-icon-theme adwaita-icon-theme gsettings-desktop-schemas
    apk cache clean 2>/dev/null || rm -rf /var/cache/apk/*
}
configure_system() {
    step "Enabling services & dark theme"
    rc-update add cgroups boot >/dev/null 2>&1 || true
    rc-update del cgroups default >/dev/null 2>&1 || true
    rc-service cgroups start >/dev/null 2>&1 || true

    for svc in dbus elogind; do
        rc-update add "$svc" default >/dev/null 2>&1 || true
        rc-service "$svc" start >/dev/null 2>&1 || true
    done

    cat << 'EOF' > /etc/profile.d/99-dark-theme.sh
export GTK_THEME="Adwaita:dark"
export GTK2_RC_FILES="$HOME/.gtkrc-2.0"
EOF
    chmod 0755 /etc/profile.d/99-dark-theme.sh

    mkdir -p "$USER_HOME/.config/gtk-3.0" "$USER_HOME/.config/gtk-4.0"
    printf "[Settings]\ngtk-theme-name=Adwaita-dark\ngtk-icon-theme-name=Papirus-Dark\ngtk-application-prefer-dark-theme=1\n" > "$USER_HOME/.config/gtk-3.0/settings.ini"
    printf "[Settings]\ngtk-theme-name=Adwaita-dark\ngtk-icon-theme-name=Papirus-Dark\ngtk-application-prefer-dark-theme=1\n\n[AdwStyleManager]\ncolor-scheme=ADW_COLOR_SCHEME_PREFER_DARK\n" > "$USER_HOME/.config/gtk-4.0/settings.ini"
    printf 'gtk-theme-name="Adwaita-dark"\ngtk-icon-theme-name="Papirus-Dark"\n' > "$USER_HOME/.gtkrc-2.0"
    chown -R "$USER_UID:$USER_GID" "$USER_HOME/.config" "$USER_HOME/.gtkrc-2.0"
}

migrate_wifi() {
    step "Configuring NetworkManager"
    SAVED_SSID="$(awk -F'"' '/^[[:space:]]*ssid=/{print $2; exit}' /etc/wpa_supplicant/wpa_supplicant.conf 2>/dev/null || true)"
    SAVED_PSK="$(awk -F'"' '/^[[:space:]]*psk=/{print $2; exit}' /etc/wpa_supplicant/wpa_supplicant.conf 2>/dev/null || true)"

    mkdir -p /etc/NetworkManager/conf.d /etc/NetworkManager/system-connections
    cat << 'EOF' > /etc/NetworkManager/conf.d/wifi.conf
[main]
dhcp=internal
plugins=ifupdown,keyfile

[ifupdown]
managed=true

[device]
wifi.backend=wpa_supplicant
wifi.scan-rand-mac-address=no

[connection]
wifi.powersave=2

[connectivity]
interval=0
EOF

    if [ -n "$SAVED_SSID" ]; then
        SAFE_ID="$(printf '%s' "$SAVED_SSID" | tr -cs 'A-Za-z0-9._-' '_')"
        [ -n "$SAFE_ID" ] || SAFE_ID="wifi-default"
        cat << EOF > "/etc/NetworkManager/system-connections/${SAFE_ID}.nmconnection"
[connection]
id=${SAVED_SSID}
type=wifi
autoconnect=true

[wifi]
mode=infrastructure
ssid=${SAVED_SSID}

[wifi-security]
key-mgmt=wpa-psk
psk=${SAVED_PSK}

[ipv4]
method=auto

[ipv6]
method=auto
EOF
        chmod 0600 "/etc/NetworkManager/system-connections/${SAFE_ID}.nmconnection"
        sub "Imported $SAVED_SSID"
    fi

    rc-service wpa_supplicant stop >/dev/null 2>&1 || true
    rc-update del wpa_supplicant boot default >/dev/null 2>&1 || true
    rc-update del networking boot >/dev/null 2>&1 || true
    rc-update add networkmanager default >/dev/null 2>&1
    rc-service networkmanager restart >/dev/null 2>&1 || rc-service networkmanager start >/dev/null 2>&1 || true
    sleep 3

    for iface in $(iw dev 2>/dev/null | awk '$1 == "Interface" {print $2}'); do
        ip link set "$iface" up 2>/dev/null || true
        iw dev "$iface" set power_save off 2>/dev/null || true
    done
    [ -n "$SAVED_SSID" ] && nmcli connection up "$SAVED_SSID" >/dev/null 2>&1 || true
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
        *) sub "Run nmtui to manage Wi-Fi" ;;
    esac
}

main "$@"
