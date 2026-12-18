#!/bin/sh

[ -f ~/.Xresources ] && xrdb -merge ~/.Xresources

if [ -z "${DBUS_SESSION_BUS_ADDRESS:-}" ] && command -v dbus-launch >/dev/null 2>&1; then
    eval "$(dbus-launch --sh-syntax --exit-with-session)"
fi

pipewire &
wireplumber &
pipewire-pulse &

(sleep 0.5 && wpctl set-volume @DEFAULT_AUDIO_SINK@ 0.50) &

while true; do
    ram=$(awk '/MemTotal/{t=$2} /MemAvailable/{a=$2; printf "%dMiB", (t-a)/1024; exit}' /proc/meminfo)

    vol=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null | awk '{
        if ($3 == "[MUTED]") print "MUTE";
        else if ($2 != "") printf "%.1fdb", $2 * 100;
    }')
    [ -z "$vol" ] && vol="50.0db"

    if [ -r /sys/class/power_supply/BAT1/capacity ]; then
        read -r cap < /sys/class/power_supply/BAT1/capacity
        bat="${cap}%"
    else
        bat="N/A"
    fi

    time=$(awk 'BEGIN {print strftime("%I:%M %p")}')

    xsetroot -name " ∙ $ram | $vol | $bat | $time "
    sleep 1
done &

xsetroot -solid "#1e1e2e" &
exec lswm
