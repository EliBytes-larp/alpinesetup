#!/bin/sh

[ -f ~/.Xresources ] && xrdb -merge ~/.Xresources

pipewire &
wireplumber &
pipewire-pulse &

while true; do
    ram=$(free -m | awk '/^Mem:/ {print $3 "MiB"}')

    vol=$(wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null | awk '{
        if ($3 == "[MUTED]") print "MUTE";
        else printf "%.0f%%", $2 * 100;
    }')

    if [ -f /sys/class/power_supply/BAT1/capacity ]; then
        bat="$(cat /sys/class/power_supply/BAT1/capacity)%"
    else
        bat="N/A"
    fi

    time=$(date "+%I:%M %p")

    xsetroot -name "∙ $ram || $vol || $bat || $time "
    sleep 1
done &

exec lswm
