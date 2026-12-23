#!/bin/sh

rm -f /tmp/gamemode

[ -f ~/.Xresources ] && xrdb ~/.Xresources

xwallpaper --zoom ~/slatewm/slate.jpg
exec slatewm
