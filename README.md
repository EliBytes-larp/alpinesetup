# alpinesetup

Minimal post-install script for Alpine Linux. Configures Wi-Fi, PipeWire audio, USB mounting, trash support, and user permissions without Xorg or Wayland.

## Usage

```sh
git clone https://github.com/EliBytes-larp/alpinesetup && cd alpinesetup
doas sh ./setup.sh
reboot
```

## Features

- Enables `main` and `community` repositories
- Switches from `mdev` to `udev` (`dbus`, `elogind`, `polkit`)
- Configures Wi-Fi (`networkmanager`, `wpa_supplicant`, `iw`, firmware)
- Sets up PipeWire audio (`pipewire`, `wireplumber`, `sof-firmware`)
- Adds USB automounting and trash (`gvfs`, `udisks2`, `fuse3`, filesystem drivers)
- Creates `/etc/init.d/user-session` to auto-start user daemons at boot
- Adds user to hardware groups and enables passwordless `doas`/`sudo`

## Post-Reboot Commands

Connect to Wi-Fi:
```sh
nmtui
```

Adjust audio:
```sh
wpctl status
wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+
wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-
wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
```

Mount drives and manage trash:
```sh
udisksctl mount -b /dev/sdX1
gio trash <file>
```
