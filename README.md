# alpinesetup

`setup-desktop` drags in way too much stuff. this script gives a fresh alpine install working wifi, pipewire audio, usb automounting, trash support, and full user perms on openrc—with zero xorg/wayland bloat or something like that o algo 

## run it

```sh
git clone https://github.com/EliBytes-larp/alpinesetup && cd alpinesetup
doas sh ./setup.sh
reboot
```

## what it sets up

- **repos & session stack:** turns on `main` and `community`, switches from `mdev` to `udev`, and starts `dbus`, `elogind`, and `polkit`.
- **wifi:** installs `networkmanager` (`nmtui`), `wpa_supplicant`, `iw`, and common wireless firmware (`rtw88`, `mt76`, etc.), disables wifi power saving so it doesn't drop mid-setup, and keeps `networkmanager` on at boot.
- **audio:** sets up `pipewire`, `pipewire-pulse`, `pipewire-alsa`, `wireplumber`, and `sof-firmware`.
- **usb & trash:** installs `gvfs`, `udisks2`, `fuse3`, and `exfat`/`ntfs-3g`/`vfat` drivers with passwordless polkit mounting rules for `plugdev`.
- **boot service (`/etc/init.d/user-session`):** starts user d-bus, pipewire, wireplumber, and gvfs daemons automatically at boot for your user.
- **groups & perms:** auto-detects your non-root user, adds all 12 groups (`wheel`, `audio`, `video`, `input`, `netdev`, `plugdev`, `storage`, `optical`, `render`, `kvm`, `dialout`, `lpadmin`), and configures passwordless `doas`/`sudo` + polkit rules.

## after reboot

connect wifi:
```sh
nmtui
```

check audio & wm volume binds:
```sh
wpctl status
wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+
wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-
wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
```

test trash & usb mounts:
```sh
gio trash <file>
udisksctl mount -b /dev/sdX1
```
