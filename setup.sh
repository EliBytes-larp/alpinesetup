#!/bin/sh
set -eu

[ -f "$0" ] && [ ! -x "$0" ] && chmod +x "$0" 2>/dev/null || true

if [ "$(id -u)" -ne 0 ]; then
    command -v doas >/dev/null 2>&1 && exec doas sh "$0" "$@"
    command -v sudo >/dev/null 2>&1 && exec sudo sh "$0" "$@"
    exec su -c "sh '$0' $*" root
fi

step() { printf "\n\033[1;34m◆\033[0m \033[1m%s\033[0m\n" "$1"; }
sub()  { printf "  \033[2m└─\033[0m %s\n" "$1"; }
ok()   { printf "\n\033[1;32m✔\033[0m \033[1m%s\033[0m\n" "$1"; }
die()  { printf "\n\033[1;31m✘\033[0m %s\n" "$1" >&2; exit 1; }

detect_user() {
    USER_NAME="${DOAS_USER:-${SUDO_USER:-$(awk -F: '$3 >= 1000 && $1 != "nobody" {print $1; exit}' /etc/passwd)}}"
    [ -n "$USER_NAME" ] && id "$USER_NAME" >/dev/null 2>&1 || die "No standard user found"
    USER_UID="$(id -u "$USER_NAME")"
    USER_GID="$(id -g "$USER_NAME")"
    USER_HOME="$(awk -F: -v u="$USER_NAME" '$1 == u {print $6; exit}' /etc/passwd)"
}

setup_privileges() {
    step "Configuring repos, doas & groups"
    sed -i 's|^#\(https\?://.*/\(main\|community\)\)|\1|' /etc/apk/repositories
    apk update -q && apk add -q doas

    mkdir -p /etc/doas.d
    printf "permit persist :wheel\npermit nopass :wheel cmd blkid\npermit nopass :wheel cmd mount\npermit nopass :wheel cmd umount\n" > /etc/doas.d/doas.conf
    chmod 0600 /etc/doas.d/doas.conf

    for grp in wheel audio video input seat netdev plugdev storage optical disk cdrom usb users dialout lp kvm render tty; do
        addgroup "$grp" 2>/dev/null || true
        addgroup "$USER_NAME" "$grp" 2>/dev/null || true
    done
}

install_packages() {
    step "Installing core system, firmware, iwd, PCManFM & GVfs/UDisks"
    setup-devd udev
    apk add -q \
        linux-firmware-other linux-firmware-rtl_nic linux-firmware-mediatek \
        wireless-regdb iwd openresolv iw dbus \
        pcmanfm gvfs gvfs-fuse gvfs-mtp gvfs-gphoto2 gvfs-smb gvfs-archive \
        udisks2 polkit exfatprogs ntfs-3g dosfstools \
        adwaita-icon-theme gsettings-desktop-schemas
    rm -rf /var/cache/apk/*
}

configure_system() {
    step "Configuring environment, Polkit rules, helpers & dark theme"
    rc-update add dbus default >/dev/null 2>&1 || true
    rc-service dbus start >/dev/null 2>&1 || true

    mkdir -p /etc/polkit-1/rules.d
    printf 'polkit.addRule(function(a,s){if((s.isInGroup("wheel")||s.isInGroup("storage")||s.isInGroup("plugdev"))&&a.id.indexOf("org.freedesktop.udisks2.")===0)return polkit.Result.YES;});\n' > /etc/polkit-1/rules.d/50-udisks.rules
    chmod 0644 /etc/polkit-1/rules.d/50-udisks.rules

    mkdir -p /mnt/usb "$USER_HOME/.local/share/Trash/files" "$USER_HOME/.local/share/Trash/info"
    chmod 0755 /mnt/usb
    chmod 0700 "$USER_HOME/.local/share/Trash"

    printf '#!/bin/sh\n[ -z "${1:-}" ] && exec doas blkid\ndev="/dev/${1#/dev/}"\ndoas mount -o "uid=$(id -u),gid=$(id -g)" "$dev" /mnt/usb 2>/dev/null || doas mount "$dev" /mnt/usb\nprintf "\\033[1;32m✔\\033[0m Mounted %%s -> /mnt/usb\\n" "$dev"\n' > /usr/local/bin/mnt
    printf '#!/bin/sh\ndoas umount /mnt/usb && printf "\\033[1;32m✔\\033[0m Unmounted /mnt/usb\\n"\n' > /usr/local/bin/umnt
    printf '#!/bin/sh\nrm -rf "$HOME/.local/share/Trash/files/"* "$HOME/.local/share/Trash/info/"* 2>/dev/null || true\nprintf "\\033[1;32m✔\\033[0m Trash emptied\\n"\n' > /usr/local/bin/emptytrash
    chmod 0755 /usr/local/bin/mnt /usr/local/bin/umnt /usr/local/bin/emptytrash

    printf 'export GTK_THEME="Adwaita:dark"\nexport GTK2_RC_FILES="$HOME/.gtkrc-2.0"\n[ -z "${XDG_RUNTIME_DIR:-}" ] && export XDG_RUNTIME_DIR="/tmp/$(id -u)-runtime-dir" && mkdir -p "$XDG_RUNTIME_DIR" && chmod 0700 "$XDG_RUNTIME_DIR"\n' > /etc/profile.d/99-env.sh
    chmod 0755 /etc/profile.d/99-env.sh

    mkdir -p "$USER_HOME/.config/gtk-3.0" "$USER_HOME/.config/gtk-4.0"
    printf "[Settings]\ngtk-theme-name=Adwaita-dark\ngtk-icon-theme-name=Adwaita\ngtk-application-prefer-dark-theme=1\n" > "$USER_HOME/.config/gtk-3.0/settings.ini"
    printf "[Settings]\ngtk-theme-name=Adwaita-dark\ngtk-icon-theme-name=Adwaita\ngtk-application-prefer-dark-theme=1\n\n[AdwStyleManager]\ncolor-scheme=ADW_COLOR_SCHEME_PREFER_DARK\n" > "$USER_HOME/.config/gtk-4.0/settings.ini"
    printf 'gtk-theme-name="Adwaita-dark"\ngtk-icon-theme-name="Adwaita"\n' > "$USER_HOME/.gtkrc-2.0"
    chown -R "$USER_UID:$USER_GID" "$USER_HOME/.config" "$USER_HOME/.local" "$USER_HOME/.gtkrc-2.0"
}

setup_iwd() {
    step "Configuring iwd & boot network"
    SAVED_SSID="$(awk -F'"' '/^[[:space:]]*ssid=/{print $2; exit}' /etc/wpa_supplicant/wpa_supplicant.conf 2>/dev/null || true)"
    SAVED_PSK="$(awk -F'"' '/^[[:space:]]*psk=/{print $2; exit}' /etc/wpa_supplicant/wpa_supplicant.conf 2>/dev/null || true)"

    mkdir -p /etc/iwd /var/lib/iwd
    chmod 0700 /var/lib/iwd
    printf "[General]\nEnableNetworkConfiguration=true\n\n[Network]\nNameResolvingService=resolvconf\n" > /etc/iwd/main.conf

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
    install_packages
    configure_system
    setup_iwd
    ok "Setup complete"
    printf "  \033[2m└─\033[0m Reboot now? [y/N] "
    read -r ans || ans="n"
    case "$ans" in
        [yY]|[yY][eE][sS]) reboot ;;
        *) sub "Use 'iwctl' to scan/connect to Wi-Fi" ;;
    esac
}

main "$@"
