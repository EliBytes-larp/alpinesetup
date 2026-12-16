#!/bin/sh
set -eu

[ -f "$0" ] && [ ! -x "$0" ] && chmod +x "$0" 2>/dev/null || true

if [ "$(id -u)" -ne 0 ]; then
    command -v doas >/dev/null 2>&1 && exec doas sh "$0" "$@"
    command -v sudo >/dev/null 2>&1 && exec sudo sh "$0" "$@"
    exec su -c "sh '$0' $*" root
fi

step() { printf "\n\033[1;36m->\033[0m \033[1m%s\033[0m\n" "$1"; }
sub()  { printf "   \033[2m->\033[0m %s\n" "$1"; }
ok()   { printf "\n\033[1;32m->\033[0m \033[1m%s\033[0m\n" "$1"; }
die()  { printf "\n\033[1;31m->\033[0m %s\n" "$1" >&2; exit 1; }
warn() { printf "   \033[1;33m->\033[0m %s\n" "$1" >&2; }

detect_user() {
    USER_NAME="${DOAS_USER:-${SUDO_USER:-$(awk -F: '$3 >= 1000 && $1 != "nobody" {print $1; exit}' /etc/passwd)}}"
    [ -n "$USER_NAME" ] && id "$USER_NAME" >/dev/null 2>&1 || die "No standard user found"
    USER_UID="$(id -u "$USER_NAME")"
    USER_GID="$(id -g "$USER_NAME")"
    USER_HOME="$(awk -F: -v u="$USER_NAME" '$1 == u {print $6; exit}' /etc/passwd)"
}

setup_privileges() {
    step "Configuring repositories, groups & doas"
    sed -i -E 's|^#(https?://.*/(main\|community))|\1|' /etc/apk/repositories
    apk update -q
    apk add -q --no-cache doas
    apk del -q mkrundir 2>/dev/null || true

    for grp in wheel audio video input netdev plugdev storage optical render kvm dialout lpadmin; do
        addgroup "$grp" 2>/dev/null || true
        addgroup "$USER_NAME" "$grp" 2>/dev/null || true
    done

    mkdir -p /etc/doas.d /etc/polkit-1/rules.d
    printf "permit nopass %s\n" "$USER_NAME" > "/etc/doas.d/10-$USER_NAME.conf"
    chmod 0644 "/etc/doas.d/10-$USER_NAME.conf"

    cat << EOF > /etc/polkit-1/rules.d/00-admin-all.rules
polkit.addRule(function(action, subject) {
    if (subject.user == "$USER_NAME" || subject.isInGroup("wheel")) return polkit.Result.YES;
});
EOF
}

install_packages() {
    step "Installing firmware, audio, storage, fonts & desktop packages"
    setup-devd udev
    apk add -q --no-cache \
        linux-firmware-other linux-firmware-rtl_nic linux-firmware-mediatek \
        wireless-regdb wpa_supplicant networkmanager networkmanager-wifi networkmanager-tui iw \
        dbus dbus-x11 elogind polkit-elogind \
        pipewire pipewire-pulse pipewire-alsa wireplumber pulseaudio-utils alsa-utils alsa-ucm-conf sof-firmware rtkit \
        pcmanfm gvfs gvfs-fuse gvfs-mtp udisks2 fuse3 exfatprogs ntfs-3g dosfstools \
        xterm helix fontconfig font-iosevka font-iosevka-base font-dejavu \
        papirus-icon-theme adwaita-icon-theme \
        gsettings-desktop-schemas xdg-desktop-portal xdg-desktop-portal-gtk
}

configure_services() {
    step "Enabling services & removable media rules"
    rc-update add cgroups boot >/dev/null 2>&1 || true
    rc-update del cgroups default >/dev/null 2>&1 || true
    rc-service cgroups start >/dev/null 2>&1 || true

    for svc in dbus elogind; do
        rc-update add "$svc" default >/dev/null 2>&1 || true
        rc-service "$svc" start >/dev/null 2>&1 || true
    done

    cat << 'EOF' > /etc/polkit-1/rules.d/10-udisks2.rules
polkit.addRule(function(action, subject) {
    if ((action.id == "org.freedesktop.udisks2.filesystem-mount-system" ||
         action.id == "org.freedesktop.udisks2.filesystem-mount" ||
         action.id == "org.freedesktop.udisks2.eject-media") &&
        subject.isInGroup("plugdev")) return polkit.Result.YES;
});
EOF
}
configure_session() {
    step "Configuring runtime environment, fonts, Xresources, ashrc & dark theme"

    cat << EOF > /etc/profile.d/99-user-runtime.sh
if [ "\$(id -u)" = "$USER_UID" ]; then
    export XDG_RUNTIME_DIR="/run/user/$USER_UID"
    if [ ! -d "\$XDG_RUNTIME_DIR" ]; then
        mkdir -p "\$XDG_RUNTIME_DIR" 2>/dev/null || true
        chmod 0700 "\$XDG_RUNTIME_DIR" 2>/dev/null || true
    fi
    [ -S "\$XDG_RUNTIME_DIR/bus" ] && export DBUS_SESSION_BUS_ADDRESS="unix:path=\$XDG_RUNTIME_DIR/bus"
fi
export GTK_THEME="Adwaita:dark"
export GTK2_RC_FILES="$USER_HOME/.gtkrc-2.0"
EOF
    chmod 0755 /etc/profile.d/99-user-runtime.sh

    touch "$USER_HOME/.profile"
    if ! grep -q "XDG_RUNTIME_DIR=" "$USER_HOME/.profile" 2>/dev/null; then
        cat << 'EOF' >> "$USER_HOME/.profile"

export XDG_RUNTIME_DIR="/run/user/$(id -u)"
if [ ! -d "$XDG_RUNTIME_DIR" ]; then
    mkdir -p "$XDG_RUNTIME_DIR" 2>/dev/null || export XDG_RUNTIME_DIR="/tmp/xdg-$(id -u)-runtime"
    mkdir -p "$XDG_RUNTIME_DIR"
    chmod 0700 "$XDG_RUNTIME_DIR"
fi
[ -S "$XDG_RUNTIME_DIR/bus" ] && export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
EOF
    fi
    grep -q 'ENV=' "$USER_HOME/.profile" 2>/dev/null || printf 'export ENV="$HOME/.ashrc"\n' >> "$USER_HOME/.profile"

    cat << 'EOF' > "$USER_HOME/.ashrc"
case $- in *i*) ;; *) return ;; esac

export EDITOR="hx"
export VISUAL="hx"
export PAGER="less -R"
export CLICOLOR=1
export PATH="$HOME/.local/bin:$PATH"
export HISTFILE="$HOME/.ash_history"
export HISTSIZE=5000

case "$TERM" in
    xterm*|rxvt*|alacritty|foot|tmux*) _t='\[\e]0;\w\a\]' ;;
    *) _t='' ;;
esac

[ "$(id -u)" -eq 0 ] && PS1="${_t}\[\e[1;37m\]\w \[\e[1;31m\]#\[\e[0m\] " || PS1="${_t}\[\e[1;37m\]\w \$\[\e[0m\] "
unset _t

alias ..='cd ..'
alias ...='cd ../..'
alias ls='ls --color=auto -h'
alias ll='ls --color=auto -lhA'
alias la='ls --color=auto -A'
alias cp='cp -iv'
alias mv='mv -iv'
alias rm='rm -iv'
alias mkdir='mkdir -pv'
alias grep='grep --color=auto'

alias apki='doas apk add'
alias apkr='doas apk del'
alias apku='doas apk update && doas apk upgrade'
alias apks='apk search -v'
alias apkl='apk info'

alias xreload='xrdb -load ~/.Xresources'
alias xcfg='hx ~/.Xresources && xrdb -load ~/.Xresources'
alias shcfg='hx ~/.ashrc && . ~/.ashrc'
alias sysinfo='pfetch'

extract() {
    [ -f "$1" ] || return 1
    case "$1" in
        *.tar.bz2|*.tbz2) tar xjf "$1" ;;
        *.tar.gz|*.tgz)   tar xzf "$1" ;;
        *.tar.xz|*.txz)   tar xJf "$1" ;;
        *.tar.zst)        tar --zstd -xf "$1" ;;
        *.tar)            tar xf "$1" ;;
        *.bz2)            bunzip2 "$1" ;;
        *.gz)             gunzip "$1" ;;
        *.zip)            unzip "$1" ;;
    esac
}
EOF

    cat << 'EOF' > "$USER_HOME/.Xresources"
Xft.dpi: 120
Xft.antialias: true
Xft.hinting: true
Xft.hintstyle: hintslight
Xft.rgba: rgb
Xft.lcdfilter: lcddefault

*faceName: Iosevka Fixed:weight=bold
*faceSize: 10
*scaleWidth: 1.0
*scaleHeight: 1.0
*forceBoxChars: true
*boldMode: true
*colorBDMode: true
*renderFont: true

*termName: xterm-256color
*locale: true
*utf8: 2

*saveLines: 10000
*scrollBar: false
*scrollTtyOutput: false
*scrollKey: true
*jumpScroll: true
*fastScroll: true
*visualBell: false
*bellIsUrgent: true

*metaSendsEscape: true
*altIsNotMeta: true
*altSendsEscape: true
*selectToClipboard: true
*disallowedWindowOps: 20,21,SetXProp
*translations: #override \n\
    Ctrl Shift <Key>C: copy-selection(CLIPBOARD) \n\
    Ctrl Shift <Key>V: insert-selection(CLIPBOARD) \n\
    Ctrl <Key>plus: larger-vt-font() \n\
    Ctrl <Key>minus: smaller-vt-font() \n\
    Ctrl <Key>0: set-vt-font(d)

*internalBorder: 2
*borderWidth: 0
*borderColor: #000000
*cursorBlink: true
*cursorUnderLine: true
*cursorOnTime: 600
*cursorOffTime: 400

*background: #000000
*foreground: #e6e6e6
*cursorColor: #ffffff
*pointerColor: #ffffff
*pointerColorBackground: #000000
*highlightColor: #262626
*highlightTextColor: #ffffff

*color0:  #1a1a1a
*color1:  #ff5f5f
*color2:  #5fd787
*color3:  #ffd75f
*color4:  #5fafff
*color5:  #d787ff
*color6:  #5fd7d7
*color7:  #d0d0d0
*color8:  #585858
*color9:  #ff8787
*color10: #87ffaf
*color11: #ffff87
*color12: #87d7ff
*color13: #ffafff
*color14: #87ffff
*color15: #ffffff
EOF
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
    rc-update add user-session default >/dev/null 2>&1
    rc-service user-session restart >/dev/null 2>&1 || rc-service user-session start >/dev/null 2>&1 || true

    mkdir -p "$USER_HOME/.config/autostart" "$USER_HOME/.config/gtk-3.0" "$USER_HOME/.config/gtk-4.0" "$USER_HOME/.config/xdg-desktop-portal" "$USER_HOME/.config/fontconfig"

    cat << 'EOF' > "$USER_HOME/.config/fontconfig/fonts.conf"
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
<fontconfig>
  <match target="font">
    <edit name="antialias" mode="assign"><bool>true</bool></edit>
    <edit name="hinting" mode="assign"><bool>true</bool></edit>
    <edit name="hintstyle" mode="assign"><const>hintslight</const></edit>
    <edit name="rgba" mode="assign"><const>rgb</const></edit>
    <edit name="lcdfilter" mode="assign"><const>lcddefault</const></edit>
  </match>
  <alias>
    <family>monospace</family>
    <prefer>
      <family>Iosevka Fixed</family>
      <family>Iosevka Term</family>
      <family>DejaVu Sans Mono</family>
    </prefer>
  </alias>
</fontconfig>
EOF

    printf "[Settings]\ngtk-theme-name=Adwaita-dark\ngtk-icon-theme-name=Papirus-Dark\ngtk-application-prefer-dark-theme=1\n" \
        > "$USER_HOME/.config/gtk-3.0/settings.ini"

    printf "[Settings]\ngtk-theme-name=Adwaita-dark\ngtk-icon-theme-name=Papirus-Dark\ngtk-application-prefer-dark-theme=1\n\n[AdwStyleManager]\ncolor-scheme=ADW_COLOR_SCHEME_PREFER_DARK\n" \
        > "$USER_HOME/.config/gtk-4.0/settings.ini"

    printf 'gtk-theme-name="Adwaita-dark"\ngtk-icon-theme-name="Papirus-Dark"\n' > "$USER_HOME/.gtkrc-2.0"
    printf "[preferred]\ndefault=gtk\n" > "$USER_HOME/.config/xdg-desktop-portal/portals.conf"

    su -s /bin/sh "$USER_NAME" -c '
        export XDG_RUNTIME_DIR="/run/user/'"$USER_UID"'"
        [ -S "$XDG_RUNTIME_DIR/bus" ] && export DBUS_SESSION_BUS_ADDRESS="unix:path=$XDG_RUNTIME_DIR/bus"
        gsettings set org.gnome.desktop.interface color-scheme "prefer-dark" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface gtk-theme "Adwaita-dark" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface icon-theme "Papirus-Dark" 2>/dev/null || true
        gsettings set org.gnome.desktop.interface monospace-font-name "Iosevka Fixed 10" 2>/dev/null || true
    '

    for app in pipewire wireplumber pipewire-pulse; do
        printf "[Desktop Entry]\nType=Application\nName=%s\nExec=/usr/bin/%s\n" "$app" "$app" > "$USER_HOME/.config/autostart/$app.desktop"
    done

    WM_EXEC="$(awk '/^[[:space:]]*exec[[:space:]]+/{sub(/^[[:space:]]*exec[[:space:]]+(dbus-run-session[[:space:]]+)?/, ""); print; exit}' "$USER_HOME/.xinitrc" 2>/dev/null || true)"
    [ -n "$WM_EXEC" ] || WM_EXEC="mwm"

    cat << EOF > "$USER_HOME/.xinitrc"
#!/bin/sh
[ -f "\$HOME/.Xresources" ] && xrdb -merge "\$HOME/.Xresources"
exec $WM_EXEC
EOF
    chmod +x "$USER_HOME/.xinitrc"

    chown -R "$USER_UID:$USER_GID" "$USER_HOME/.config" "$USER_HOME/.gtkrc-2.0" "$USER_HOME/.profile" "$USER_HOME/.ashrc" "$USER_HOME/.Xresources" "$USER_HOME/.xinitrc"
    fc-cache -f >/dev/null 2>&1 || true
}

setup_xorg() {
    step "Setting up Xorg & removing sshd"
    command -v setup-xorg-base >/dev/null 2>&1 && setup-xorg-base || warn "setup-xorg-base not found"
    rc-service sshd stop >/dev/null 2>&1 || true
    rc-update del sshd boot default >/dev/null 2>&1 || true
    apk del -q --no-cache openssh openssh-server 2>/dev/null || true
}

wifi_up() {
    for iface in $(iw dev 2>/dev/null | awk '$1 == "Interface" {print $2}'); do
        ip link set "$iface" up 2>/dev/null || true
        iw dev "$iface" set power_save off 2>/dev/null || true
    done
}

migrate_wifi() {
    step "Migrating Wi-Fi to NetworkManager"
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
        sub "Imported $SAVED_SSID"
    fi

    rc-service wpa_supplicant stop >/dev/null 2>&1 || true
    rc-update del wpa_supplicant boot default >/dev/null 2>&1 || true
    rc-update del networking boot >/dev/null 2>&1 || true
    rc-update add networkmanager default >/dev/null 2>&1
    rc-service networkmanager restart >/dev/null 2>&1 || rc-service networkmanager start >/dev/null 2>&1 || true
    sleep 3
    wifi_up
    [ -n "$SAVED_SSID" ] && nmcli connection up "$SAVED_SSID" >/dev/null 2>&1 || true
}

main() {
    detect_user
    sub "User: $USER_NAME ($USER_UID)"

    setup_privileges
    install_packages
    configure_services
    configure_session
    setup_xorg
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
