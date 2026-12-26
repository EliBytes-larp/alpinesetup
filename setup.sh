#!/bin/sh
set -eu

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
    step "Configuring repos, doas & user groups"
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

install_packages() {
    step "Switching to udev, matching firmware & ensuring C build tools"
    setup-devd udev

    HW_IDS="$(cat /sys/bus/pci/devices/*/vendor /sys/bus/usb/devices/*/idVendor 2>/dev/null | tr '[:upper:]' '[:lower:]' || true)"
    FW_PKGS=""

    printf "%s\n" "$HW_IDS" | grep -qE "0x8086|8086" && FW_PKGS="$FW_PKGS linux-firmware-i915 linux-firmware-intel"
    printf "%s\n" "$HW_IDS" | grep -qE "0x10ec|0bda" && FW_PKGS="$FW_PKGS linux-firmware-rtl_nic linux-firmware-rtw88 linux-firmware-rtl_bt"
    printf "%s\n" "$HW_IDS" | grep -qE "0x14c3|0e8d|13d3" && FW_PKGS="$FW_PKGS linux-firmware-mediatek"
    printf "%s\n" "$HW_IDS" | grep -qE "0x1002" && FW_PKGS="$FW_PKGS linux-firmware-amdgpu linux-firmware-amd"

    [ -n "$FW_PKGS" ] && sub "Matched firmware:$FW_PKGS"

    apk add -q \
        $FW_PKGS \
        build-base linux-headers \
        wireless-regdb iwd openresolv iw dbus
}

debloat_system() {
    step "Debloating daemons, packages, firmware & dead files"

    for svc in crond sshd chronyd klogd syslog acpid hwdrivers networking wpa_supplicant seedrng swap; do
        rc-service "$svc" stop >/dev/null 2>&1 || true
        rc-update del "$svc" boot default sysinit shutdown >/dev/null 2>&1 || true
    done

    sed -i 's|^tty\([3-6]\):|#tty\1:|' /etc/inittab 2>/dev/null || true

    ALL_FW="$(apk info 2>/dev/null | grep -E '^linux-firmware-' || true)"
    for pkg in $ALL_FW; do
        case " $FW_PKGS " in
            *" $pkg "*) ;;
            *) apk del -q "$pkg" 2>/dev/null || true ;;
        esac
    done

    DOC_PKGS="$(apk info 2>/dev/null | grep -E -- '-doc$|^docs$|^mandoc|^man-pages|^groff|^texinfo' || true)"
    apk del -q --purge \
        $DOC_PKGS \
        alpine-conf vim vim-common neovim nano \
        openssh openssh-server openssh-client openssh-sftp-server openssh-keygen \
        chrony sudo wpa_supplicant \
        adwaita-icon-theme papirus-icon-theme gsettings-desktop-schemas \
        2>/dev/null || true

    rm -rf \
        /usr/share/man \
        /usr/share/doc \
        /usr/share/info \
        /usr/share/gtk-doc \
        /usr/share/locale \
        /usr/share/i18n \
        /usr/share/zoneinfo \
        /usr/share/icons/Adwaita \
        /usr/share/terminfo/[a-z0-9] \
        /var/cache/apk/* \
        /var/log/* \
        /tmp/*

    mkdir -p /usr/share/terminfo/l /usr/share/terminfo/x /usr/share/terminfo/a /usr/share/terminfo/t
    apk fix -q ncurses-terminfo-base 2>/dev/null || true

    KVER="$(uname -r)"
    if [ -d "/lib/modules/$KVER/kernel" ]; then
        rm -rf \
            "/lib/modules/$KVER/kernel/drivers/infiniband" \
            "/lib/modules/$KVER/kernel/drivers/isdn" \
            "/lib/modules/$KVER/kernel/drivers/media" \
            "/lib/modules/$KVER/kernel/drivers/firewire" \
            "/lib/modules/$KVER/kernel/drivers/pcmcia" \
            "/lib/modules/$KVER/kernel/drivers/parport" \
            "/lib/modules/$KVER/kernel/drivers/staging" \
            "/lib/modules/$KVER/kernel/drivers/accessibility" \
            "/lib/modules/$KVER/kernel/net/hamradio" \
            "/lib/modules/$KVER/kernel/net/ceph" \
            "/lib/modules/$KVER/kernel/net/can" \
            "/lib/modules/$KVER/kernel/net/nfc" \
            "/lib/modules/$KVER/kernel/net/wimax" \
            "/lib/modules/$KVER/kernel/fs/ceph" \
            "/lib/modules/$KVER/kernel/fs/cifs" \
            "/lib/modules/$KVER/kernel/fs/nfs" \
            "/lib/modules/$KVER/kernel/fs/nfsd" \
            "/lib/modules/$KVER/kernel/fs/ocfs2" \
            "/lib/modules/$KVER/kernel/fs/xfs" \
            "/lib/modules/$KVER/kernel/fs/btrfs" \
            "/lib/modules/$KVER/kernel/fs/jfs" \
            "/lib/modules/$KVER/kernel/fs/reiserfs" \
            2>/dev/null || true
        depmod "$KVER" 2>/dev/null || true
    fi

    mkdir -p /etc/apk
    grep -q '!-doc' /etc/apk/world 2>/dev/null || echo '!-doc' >> /etc/apk/world || true
}

configure_system() {
    step "Configuring environment, runtime dir & dark theme"
    rc-update add dbus default >/dev/null 2>&1 || true
    rc-service dbus start >/dev/null 2>&1 || true

    cat << 'EOF' > /etc/profile.d/99-env.sh
export GTK_THEME="Adwaita:dark"
export ADW_DEBUG_COLOR_SCHEME="prefer-dark"
export GTK2_RC_FILES="$HOME/.gtkrc-2.0"
export QT_STYLE_OVERRIDE="Fusion"
if [ -z "${XDG_RUNTIME_DIR:-}" ]; then
    export XDG_RUNTIME_DIR="/tmp/$(id -u)-runtime-dir"
    mkdir -p "$XDG_RUNTIME_DIR"
    chmod 0700 "$XDG_RUNTIME_DIR"
fi
EOF
    chmod 0755 /etc/profile.d/99-env.sh

    mkdir -p "$USER_HOME/.config/gtk-3.0" "$USER_HOME/.config/gtk-4.0"
    printf "[Settings]\ngtk-application-prefer-dark-theme=1\n" > "$USER_HOME/.config/gtk-3.0/settings.ini"
    printf "[Settings]\ngtk-application-prefer-dark-theme=1\n\n[AdwStyleManager]\ncolor-scheme=ADW_COLOR_SCHEME_PREFER_DARK\n" > "$USER_HOME/.config/gtk-4.0/settings.ini"
    cat << 'EOF' > "$USER_HOME/.gtkrc-2.0"
style "dark" {
    bg[NORMAL] = "#1e1e1e"
    bg[PRELIGHT] = "#2a2a2a"
    bg[ACTIVE] = "#151515"
    bg[SELECTED] = "#3584e4"
    bg[INSENSITIVE] = "#1e1e1e"
    fg[NORMAL] = "#eeeeee"
    fg[PRELIGHT] = "#ffffff"
    fg[ACTIVE] = "#eeeeee"
    fg[SELECTED] = "#ffffff"
    fg[INSENSITIVE] = "#777777"
    base[NORMAL] = "#181818"
    base[PRELIGHT] = "#2a2a2a"
    base[ACTIVE] = "#252525"
    base[SELECTED] = "#3584e4"
    base[INSENSITIVE] = "#181818"
    text[NORMAL] = "#eeeeee"
    text[PRELIGHT] = "#ffffff"
    text[ACTIVE] = "#eeeeee"
    text[SELECTED] = "#ffffff"
    text[INSENSITIVE] = "#777777"
}
class "GtkWidget" style "dark"
EOF

    chown -R "$USER_UID:$USER_GID" "$USER_HOME/.config" "$USER_HOME/.gtkrc-2.0"
}

setup_iwd() {
    step "Configuring iwd & eliminating udhcpc boot delay"
    SAVED_SSID="$(awk -F'"' '/^[[:space:]]*ssid=/{print $2; exit}' /etc/wpa_supplicant/wpa_supplicant.conf 2>/dev/null || true)"
    SAVED_PSK="$(awk -F'"' '/^[[:space:]]*psk=/{print $2; exit}' /etc/wpa_supplicant/wpa_supplicant.conf 2>/dev/null || true)"

    mkdir -p /etc/iwd /var/lib/iwd
    chmod 0700 /etc/iwd /var/lib/iwd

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
        sub "Imported Wi-Fi credentials for $SAVED_SSID"
    fi

    killall udhcpc 2>/dev/null || true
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
    debloat_system
    configure_system
    setup_iwd
    ok "Fresh debloated setup complete"
    printf "   Reboot now? [y/N] "
    read -r ans || ans="n"
    case "$ans" in
        [yY]|[yY][eE][sS]) reboot ;;
        *) sub "Use 'iwctl' to scan/connect to Wi-Fi" ;;
    esac
}

main "$@"
