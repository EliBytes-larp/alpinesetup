#!/bin/sh
set -eu

[ -f "$0" ] && [ ! -x "$0" ] && chmod +x "$0" 2>/dev/null || true

if [ "$(id -u)" -ne 0 ]; then
    if command -v doas >/dev/null 2>&1; then
        exec doas sh "$0" "$@"
    elif command -v sudo >/dev/null 2>&1; then
        exec sudo sh "$0" "$@"
    else
        exec su -c "sh '$0' $*" root
    fi
fi

TARGET_USER="${DOAS_USER:-${SUDO_USER:-$(awk -F: '$3 >= 1000 && $1 != "nobody" {print $1; exit}' /etc/passwd)}}"

if [ -z "$TARGET_USER" ] || ! id "$TARGET_USER" >/dev/null 2>&1; then
    printf "Error: Could not auto-detect a non-root user. Create one first with 'adduser <name>'.\n" >&2
    exit 1
fi

TARGET_UID="$(id -u "$TARGET_USER")"
TARGET_GID="$(id -g "$TARGET_USER")"
TARGET_HOME="$(awk -F: -v u="$TARGET_USER" '$1 == u {print $6; exit}' /etc/passwd)"

USER_GROUPS="wheel audio video input netdev plugdev storage optical render kvm dialout lpadmin"

step() {
    printf "\n==> [%s] %s\n" "$1" "$2"
}

stabilize_wifi_now() {
    for iface in $(iw dev 2>/dev/null | awk '$1 == "Interface" {print $2}'); do
        ip link set "$iface" up 2>/dev/null || true
        iw dev "$iface" set power_save off 2>/dev/null || true
    done
}

step "01/10" "Enabling Alpine repositories & updating package index"
sed -i -E 's|^#(https?://.*/(main\|community))|\1|' /etc/apk/repositories
stabilize_wifi_now
apk update

step "02/10" "Installing Wi-Fi firmware & NetworkManager"
apk add --no-cache \
    linux-firmware-other linux-firmware-rtl_nic linux-firmware-mediatek \
    wireless-regdb wpa_supplicant networkmanager networkmanager-wifi networkmanager-tui iw

mkdir -p /etc/NetworkManager/conf.d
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

stabilize_wifi_now

rc-update del wpa_supplicant boot 2>/dev/null || true
rc-update del wpa_supplicant default 2>/dev/null || true
rc-update del networking boot 2>/dev/null || true
rc-update add networkmanager default

if ! rc-service networkmanager status >/dev/null 2>&1; then
    rc-service networkmanager start 2>/dev/null || true
    sleep 2
    stabilize_wifi_now
fi

step "03/10" "Upgrading system packages"
stabilize_wifi_now
apk upgrade --available
stabilize_wifi_now

step "04/10" "Configuring udev, D-Bus, elogind & Polkit"
setup-devd udev
apk add --no-cache dbus dbus-x11 elogind polkit-elogind

rc-update add dbus default
rc-update add elogind default
rc-service dbus start 2>/dev/null || true
rc-service elogind start 2>/dev/null || true
stabilize_wifi_now

step "05/10" "Installing PipeWire, WirePlumber, audio tools & storage support"
apk add --no-cache \
    pipewire pipewire-pulse pipewire-alsa wireplumber pulseaudio-utils \
    alsa-utils alsa-ucm-conf sof-firmware rtkit \
    gvfs gvfs-fuse gvfs-mtp udisks2 fuse3 exfatprogs ntfs-3g dosfstools

mkdir -p /etc/polkit-1/rules.d
cat << 'EOF' > /etc/polkit-1/rules.d/10-udisks2.rules
polkit.addRule(function(action, subject) {
    if ((action.id == "org.freedesktop.udisks2.filesystem-mount-system" ||
         action.id == "org.freedesktop.udisks2.filesystem-mount" ||
         action.id == "org.freedesktop.udisks2.eject-media") &&
        subject.isInGroup("plugdev")) {
        return polkit.Result.YES;
    }
});
EOF

step "06/10" "Installing JetBrains Mono Nerd Font, Paper GTK & Papirus Icons"
apk add --no-cache fontconfig font-jetbrains-mono-nerd paper-gtk-theme papirus-icon-theme gtk+3.0
fc-cache -f

step "07/10" "Configuring runtime environment, OpenRC user runlevels & session service"
cat << EOF > /etc/profile.d/99-user-runtime.sh
if [ "\$(id -u)" = "$TARGET_UID" ]; then
    export XDG_RUNTIME_DIR="/run/user/$TARGET_UID"
    [ -S "\$XDG_RUNTIME_DIR/bus" ] && export DBUS_SESSION_BUS_ADDRESS="unix:path=\$XDG_RUNTIME_DIR/bus"
fi
EOF
chmod 0755 /etc/profile.d/99-user-runtime.sh

mkdir -p "$TARGET_HOME/.config/rc/runlevels/default"

cat << EOF > /etc/init.d/user-session
#!/sbin/openrc-run

description="User D-Bus, PipeWire Audio, GVFS Trash & Udisks2 Automounting for $TARGET_USER"

depend() {
    need dbus elogind
    after sound localmount
}

start() {
    ebegin "Starting user session services for $TARGET_USER"
    mkdir -p /run/user/$TARGET_UID
    chown $TARGET_UID:$TARGET_GID /run/user/$TARGET_UID
    chmod 0700 /run/user/$TARGET_UID

    su -s /bin/sh "$TARGET_USER" -c '
        export XDG_RUNTIME_DIR="/run/user/$TARGET_UID"
        if [ ! -S "\$XDG_RUNTIME_DIR/bus" ]; then
            dbus-daemon --session --address="unix:path=\$XDG_RUNTIME_DIR/bus" --nofork --nopidfile --syslog-only >/dev/null 2>&1 &
            sleep 0.3
        fi
        export DBUS_SESSION_BUS_ADDRESS="unix:path=\$XDG_RUNTIME_DIR/bus"
        pgrep -u "$TARGET_USER" -x pipewire >/dev/null 2>&1 || /usr/bin/pipewire >/dev/null 2>&1 &
        sleep 0.3
        pgrep -u "$TARGET_USER" -x pipewire-pulse >/dev/null 2>&1 || /usr/bin/pipewire-pulse >/dev/null 2>&1 &
        pgrep -u "$TARGET_USER" -x wireplumber >/dev/null 2>&1 || /usr/bin/wireplumber >/dev/null 2>&1 &
        [ -x /usr/libexec/gvfsd ] && ! pgrep -u "$TARGET_USER" -x gvfsd >/dev/null 2>&1 && /usr/libexec/gvfsd >/dev/null 2>&1 &
        [ -x /usr/libexec/gvfs-udisks2-volume-monitor ] && ! pgrep -u "$TARGET_USER" -x gvfs-udisks2-volume-monitor >/dev/null 2>&1 && /usr/libexec/gvfs-udisks2-volume-monitor >/dev/null 2>&1 &
    '
    eend \$?
}

stop() {
    ebegin "Stopping user session services for $TARGET_USER"
    pkill -u "$TARGET_USER" -x gvfs-udisks2-volume-monitor 2>/dev/null || true
    pkill -u "$TARGET_USER" -x gvfsd 2>/dev/null || true
    pkill -u "$TARGET_USER" -x wireplumber 2>/dev/null || true
    pkill -u "$TARGET_USER" -x pipewire-pulse 2>/dev/null || true
    pkill -u "$TARGET_USER" -x pipewire 2>/dev/null || true
    eend 0
}
EOF
chmod 0755 /etc/init.d/user-session
rc-update add user-session default
rc-service user-session start 2>/dev/null || true

step "08/10" "Configuring X11 autostart fallback (.xinitrc & XDG entries)"
mkdir -p "$TARGET_HOME/.config/autostart"

cat << 'EOF' > "$TARGET_HOME/.config/autostart/pipewire.desktop"
[Desktop Entry]
Type=Application
Name=PipeWire
Exec=/usr/bin/pipewire
EOF

cat << 'EOF' > "$TARGET_HOME/.config/autostart/wireplumber.desktop"
[Desktop Entry]
Type=Application
Name=WirePlumber
Exec=/usr/bin/wireplumber
EOF

cat << 'EOF' > "$TARGET_HOME/.config/autostart/pipewire-pulse.desktop"
[Desktop Entry]
Type=Application
Name=PipeWire Pulse
Exec=/usr/bin/pipewire-pulse
EOF

if [ -f "$TARGET_HOME/.xinitrc" ] && ! grep -q "/usr/bin/pipewire" "$TARGET_HOME/.xinitrc"; then
    sed -i '1i dbus-update-activation-environment --all\npgrep -u "$USER" -x pipewire >/dev/null || /usr/bin/pipewire &\npgrep -u "$USER" -x wireplumber >/dev/null || /usr/bin/wireplumber &\npgrep -u "$USER" -x pipewire-pulse >/dev/null || /usr/bin/pipewire-pulse &' "$TARGET_HOME/.xinitrc"
fi

chown -R "$TARGET_UID:$TARGET_GID" "$TARGET_HOME/.config"
[ -f "$TARGET_HOME/.xinitrc" ] && chown "$TARGET_UID:$TARGET_GID" "$TARGET_HOME/.xinitrc"

step "09/10" "Applying all 12 user groups & full system permissions"
for grp in $USER_GROUPS; do
    addgroup "$grp" 2>/dev/null || true
    addgroup "$TARGET_USER" "$grp" 2>/dev/null || true
done

if command -v doas >/dev/null 2>&1; then
    mkdir -p /etc/doas.d
    printf "permit nopass %s\n" "$TARGET_USER" > "/etc/doas.d/10-$TARGET_USER.conf"
    chmod 0644 "/etc/doas.d/10-$TARGET_USER.conf"
fi

if command -v sudo >/dev/null 2>&1; then
    mkdir -p /etc/sudoers.d
    printf "%s ALL=(ALL:ALL) NOPASSWD: ALL\n" "$TARGET_USER" > "/etc/sudoers.d/99-$TARGET_USER"
    chmod 0440 "/etc/sudoers.d/99-$TARGET_USER"
fi

mkdir -p /etc/polkit-1/rules.d
cat << EOF > /etc/polkit-1/rules.d/00-admin-all.rules
polkit.addRule(function(action, subject) {
    if (subject.user == "$TARGET_USER" || subject.isInGroup("wheel")) {
        return polkit.Result.YES;
    }
});
EOF

step "10/10" "Hardening & disabling SSH"
if rc-service sshd status >/dev/null 2>&1 || [ -f /etc/init.d/sshd ]; then
    rc-service sshd stop 2>/dev/null || true
    rc-update del sshd default 2>/dev/null || true
    rc-update del sshd boot 2>/dev/null || true
fi
if [ -f /etc/ssh/sshd_config ]; then
    sed -i 's/^#*PermitRootLogin.*/PermitRootLogin no/' /etc/ssh/sshd_config
    sed -i 's/^#*PasswordAuthentication.*/PasswordAuthentication no/' /etc/ssh/sshd_config
fi

printf "\n==================================================================\n"
printf "Alpine base setup complete for '%s' (UID %s)\n" "$TARGET_USER" "$TARGET_UID"
printf "Groups   : %s\n" "$USER_GROUPS"
printf "Access   : Passwordless doas/sudo + full Polkit privileges\n"
printf "Next     : Run 'doas reboot', then connect Wi-Fi with 'nmtui'\n"
printf "==================================================================\n"
