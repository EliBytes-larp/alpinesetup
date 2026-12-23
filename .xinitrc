#!/bin/sh

pipewire &
pipewire-pulse &
wireplumber &

[ -f ~/.Xresources ] && xrdb ~/.Xresources &
xwallpaper --zoom ~/slatewm/slate.jpg &
exec slatewm
