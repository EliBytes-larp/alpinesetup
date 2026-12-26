#!/bin/sh

[ -z "$DBUS_SESSION_BUS_ADDRESS" ] && eval "$(dbus-launch --sh-syntax --exit-with-session)"

[ -f ~/.Xresources ] && xrdb ~/.Xresources

pipewire &
pipewire-pulse &
(sleep 0.5 && wireplumber) &

xbg ~/slatewm/slate.jpg &
exec slatewm
