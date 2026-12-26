#!/bin/sh

pipewire &
pipewire-pulse &
wireplumber &

[ -f ~/.Xresources ] && xrdb ~/.Xresources &
xbg ~/slatewm/slate.jpg &
exec slatewm
