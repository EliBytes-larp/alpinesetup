#!/bin/sh
set -eu

[ -f "$0" ] && [ ! -x "$0" ] && chmod +x "$0" 2>/dev/null || true

if [ "$(id -u)" -ne 0 ]; then
    command -v doas >/dev/null 2>&1 && exec doas sh "$0" "$@"
    command -v sudo >/dev/null 2>&1 && exec sudo sh "$0" "$@"
    exec su -c "sh '$0' $*" root
fi

USER_NAME="${DOAS_USER:-${SUDO_USER:-$(awk -F: '$3 >= 1000 && $1 != "nobody" {print $1; exit}' /etc/passwd)}}"
[ -n "$USER_NAME" ] && id "$USER_NAME" >/dev/null 2>&1 || { echo "No user >= 1000 found" >&2; exit 1; }

USER_UID="$(id -u "$USER_NAME")"
USER_GID="$(id -g "$USER_NAME")"
USER_HOME="$(awk -F: -v u="$USER_NAME" '$1 == u {print $6; exit}' /etc/passwd)"
GROUPS="wheel audio video input netdev plugdev storage optical render kvm dialout lpadmin"

wifi_up() {
    for i in $(iw dev 2>/dev/null | awk '$1 == "Interface" {print $2}'); do
        ip link set "$i" up 2>/dev/null || true
        iw dev "$i" set power_save off 2>/dev/null || true
    done
}

echo "-> Repos, groups & permissions"
sed -i -E 's|^#(https?://.*/(main\|community))|\1|' /etc/apk/repositories
apk update
apk add --no-cache doas
for g in $GROUPS; do addgroup "$g" 2>/dev/null || true; addgroup "$USER_NAME" "$g" 2>/dev/null || true; done
mkdir -p /etc/doas.d /etc/polkit-1/rules.d
printf "permit nopass %s\n" "$USER_NAME" > "/etc/doas.d/10-$USER_NAME.conf"
chmod 0644 "/etc/doas.d/10-$USER_NAME.conf"
cat << EOF > /etc/polkit-1/rules.d/00-admin-all.rules
polkit.addRule(function(action, subject) {
    if (subject.user == "$USER_NAME" || subject.isInGroup("wheel")) return polkit.Result.YES;
});
EOF

echo "-> Installing all packages while current Wi-Fi is still active"
setup-devd udev
apk add --no-cache \
    linux-firmware-other linux-firmware-rtl_nic linux-firmware-mediatek \
    wireless-regdb wpa_supplicant networkmanager networkmanager-wifi networkmanager-tui iw \
    dbus dbus-x11 elogind polkit-elogind \
    pipewire pipewire-pulse pipewire-alsa wireplumber pulseaudio-utils alsa-utils alsa-ucm-conf sof-firmware rtkit \
    gvfs gvfs-fuse gvfs-mtp udisks2 fuse3 exfatprogs ntfs-3g dosfstools

echo "-> Sound, USBs, disks & trash config"
rc-update add cgroups boot 2>/dev/null || true
rc-update add dbus default
rc-update add elogind default
rc-service cgroups start 2>/dev/null || true
rc-service dbus start 2>/dev/null || true
rc-service elogind start 2>/dev/null || true

cat << 'EOF' > /etc/polkit-1/rules.d/10-udisks2.rules
polkit.addRule(function(action, subject) {
    if ((action.id == "org.freedesktop.udisks2.filesystem-mount-system" ||
         action.id == "org.freedesktop.udisks2.filesystem-mount" ||
         action.id == "org.freedesktop.udisks2.eject-media") &&
        subject.isInGroup("plugdev")) return polkit.Result.YES;
});
EOF

echo "-> Boot & X11 autostart"
cat << EOF > /etc/profile.d/99-user-runtime.sh
if [ "\$(id -u)" = "$USER_UID" ]; then
    export XDG_RUNTIME_DIR="/run/user/$USER_UID"
    [ -S "\$XDG_RUNTIME_DIR/bus" ] && export DBUS_SESSION_BUS_ADDRESS="unix:path=\$XDG_RUNTIME_DIR/bus"
fi
EOF
chmod 0755 /etc/profile.d/99-user-runtime.sh

cat << EOF > /etc/init.d/user-session
#!/sbin/openrc-run
depend() {
    need dbus elogind
    after localmount
}
start() {
    ebegin "Starting user session for $USER_NAME"
    if [ ! -d "/run/user/$USER_UID" ]; then
        mkdir -p "/run/user/$USER_UID"
        chown "$USER_UID:$USER_GID" "/run/user/$USER_UID"
        chmod 0700 "/run/user/$USER_UID"
    fi
    su -s /bin/sh "$USER_NAME" -c '
        export XDG_RUNTIME_DIR="/run/user/$USER_UID"
        if [ ! -S "\$XDG_RUNTIME_DIR/bus" ]; then
            dbus-daemon --session --address="unix:path=\$XDG_RUNTIME_DIR/bus" --nofork --nopidfile --syslog-only >/dev/null 2>&1 &
            sleep 0.3
        fi
        export DBUS_SESSION_BUS_ADDRESS="unix:path=\$XDG_RUNTIME_DIR/bus"
        pgrep -u "$USER_NAME" -x pipewire >/dev/null 2>&1 || /usr/bin/pipewire >/dev/null 2>&1 &
        sleep 0.3
        pgrep -u "$USER_NAME" -x pipewire-pulse >/dev/null 2>&1 || /usr/bin/pipewire-pulse >/dev/null 2>&1 &
        pgrep -u "$USER_NAME" -x wireplumber >/dev/null 2>&1 || /usr/bin/wireplumber >/dev/null 2>&1 &
        [ -x /usr/libexec/gvfsd ] && ! pgrep -u "$USER_NAME" -x gvfsd >/dev/null 2>&1 && /usr/libexec/gvfsd >/dev/null 2>&1 &
        [ -x /usr/libexec/gvfs-udisks2-volume-monitor ] && ! pgrep -u "$USER_NAME" -x gvfs-udisks2-volume-monitor >/dev/null 2>&1 && /usr/libexec/gvfs-udisks2-volume-monitor >/dev/null 2>&1 &
    '
    eend \$?
}
stop() {
    ebegin "Stopping user session for $USER_NAME"
    pkill -u "$USER_NAME" -x gvfs-udisks2-volume-monitor gvfsd wireplumber pipewire-pulse pipewire 2>/dev/null || true
    eend 0
}
EOF
chmod 0755 /etc/init.d/user-session
rc-update add user-session default
rc-service user-session start 2>/dev/null || true

mkdir -p "$USER_HOME/.config/autostart"
for app in pipewire wireplumber pipewire-pulse; do
    printf "[Desktop Entry]\nType=Application\nName=%s\nExec=/usr/bin/%s\n" "$app" "$app" > "$USER_HOME/.config/autostart/$app.desktop"
done
if [ -f "$USER_HOME/.xinitrc" ] && ! grep -q "/usr/bin/pipewire" "$USER_HOME/.xinitrc"; then
    sed -i '1i dbus-update-activation-environment --all\npgrep -u "$USER" -x pipewire >/dev/null || /usr/bin/pipewire &\npgrep -u "$USER" -x wireplumber >/dev/null || /usr/bin/wireplumber &\npgrep -u "$USER" -x pipewire-pulse >/dev/null || /usr/bin/pipewire-pulse &' "$USER_HOME/.xinitrc"
fi
chown -R "$USER_UID:$USER_GID" "$USER_HOME/.config"
[ -f "$USER_HOME/.xinitrc" ] && chown "$USER_UID:$USER_GID" "$USER_HOME/.xinitrc"

echo "-> Xorg base & removing sshd"
command -v setup-xorg-base >/dev/null 2>&1 && setup-xorg-base || echo "setup-xorg-base not found" >&2
rc-service sshd stop 2>/dev/null || true
rc-update del sshd boot default 2>/dev/null || true
apk del --no-cache openssh openssh-server 2>/dev/null || true

echo "-> Switching Wi-Fi to NetworkManager & migrating existing SSID"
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
    cat << EOF > "/etc/NetworkManager/system-connections/${SAVED_SSID}.nmconnection"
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
    chmod 0600 "/etc/NetworkManager/system-connections/${SAVED_SSID}.nmconnection"
fi

rc-service wpa_supplicant stop 2>/dev/null || true
rc-update del wpa_supplicant boot default 2>/dev/null || true
rc-update del networking boot 2>/dev/null || true
rc-update add networkmanager default
rc-service networkmanager restart 2>/dev/null || rc-service networkmanager start 2>/dev/null || true
sleep 3
wifi_up
[ -n "$SAVED_SSID" ] && nmcli connection up "$SAVED_SSID" 2>/dev/null || true

echo "=> Done for $USER_NAME."
printf "Reboot now? [y/n] "
read -r ans || ans="n"
case "$ans" in
    [yY]|[yY][eE][sS]) reboot ;;
    *) echo "=> Skipping reboot. Run 'nmtui' if you need to switch Wi-Fi networks." ;;
esac
