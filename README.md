# alpinesetup

Minimal post-install script for Alpine Linux. Configures Wi-Fi (with power-save stabilization), PipeWire audio, USB/disk mounting, trash support, boot/X11 autostart, all 12 hardware groups, passwordless privileges, and `doas setup-xorg-base`, while removing `sshd`.

## Usage

```sh
git clone https://github.com/EliBytes-larp/alpinesetup && cd alpinesetup
doas sh ./setup.sh
```

At the end of the script, choose `y` when prompted to reboot (or `n` to reboot later with `doas reboot`).

## Features

- Enables `main` and `community` repositories
- Adds user to all 12 groups (`wheel`, `audio`, `video`, `input`, `netdev`, `plugdev`, `storage`, `optical`, `render`, `kvm`, `dialout`, `lpadmin`) and configures passwordless `doas`/`sudo` + Polkit rules
- Stabilizes Wi-Fi during and after setup (`networkmanager`, `wpa_supplicant`, `iw`, firmware, `wifi.powersave=2`, `iw dev ... set power_save off`, and avoiding mid-install `apk upgrade`)
- Switches from `mdev` to `udev` (`dbus`, `dbus-x11`, `elogind`, `polkit-elogind`)
- Sets up PipeWire audio (`pipewire`, `pipewire-pulse`, `pipewire-alsa`, `wireplumber`, `pulseaudio-utils`, `alsa-utils`, `alsa-ucm-conf`, `sof-firmware`, `rtkit`)
- Adds USB/disk mounting and trash support (`gvfs`, `gvfs-fuse`, `gvfs-mtp`, `udisks2`, `fuse3`, `exfatprogs`, `ntfs-3g`, `dosfstools`, and `plugdev` udisks2 Polkit rule)
- Configures boot and X11 autostart (`/etc/profile.d/99-user-runtime.sh`, `/etc/init.d/user-session`, `~/.config/autostart/*.desktop`, and `~/.xinitrc` PipeWire startup)
- Runs `doas -u <user> setup-xorg-base` automatically and stops/removes `sshd` (`openssh`, `openssh-server`)
- Prompts to reboot (`[y/n]`) upon completion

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
