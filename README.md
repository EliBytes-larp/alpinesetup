# alpinesetup

> `setup-desktop` is bloat and all I need is Wi-Fi, sound, USB/Trash, and permissions—so here I am.

Minimal POSIX `/bin/sh` post-install script that turns a fresh Alpine Linux installation into an Arch-like base system with working Wi-Fi, PipeWire audio, USB automounting, Trash support, and full user permissions—starting automatically at boot via OpenRC without Xorg/Wayland bloat.

## Quick Run

On a fresh Alpine install (works out of the box with BusyBox `wget`):

```
wget https://github.com/EliBytes-larp/alpinesetup
sh ./setup.sh
```

Reboot once finished:

```sh
reboot
```

## What It Configures

- **Repositories & Device Management:** Enables `main` and `community` repos, switches from `mdev` to `eudev`, and sets up `dbus`, `elogind`, and `polkit`.
- **Wi-Fi:** Installs `NetworkManager` (`nmtui`), `wpa_supplicant`, and broad wireless firmware (`rtw88`, `mt76`, etc.) enabled at boot.
- **Audio:** Installs `pipewire`, `pipewire-pulse`, `pipewire-alsa`, `wireplumber`, and `sof-firmware`.
- **Storage & Trash:** Installs `gvfs`, `udisks2`, `fuse3`, and filesystem drivers (`exfat`, `ntfs-3g`, `vfat`) with passwordless Polkit mounting rules for `plugdev`.
- **Boot-Time User Session (`/etc/init.d/user-session`):** Automatically launches your user session D-Bus, PipeWire stack, and GVFS volume/trash daemons at boot—no `~/.xinitrc` hooks required.
- **Permissions:** Auto-detects your non-root user and adds it to all hardware and system groups (`wheel`, `audio`, `video`, `input`, `netdev`, `plugdev`, `rtkit`, `storage`, `optical`, `render`, `kvm`, etc.).

## Post-Reboot Quick Commands

- **Connect to Wi-Fi:**
  ```sh
  nmtui
  ```
- **Verify audio devices:**
  ```sh
  wpctl status
  ```
- **Volume keybind commands (for your WM):**
  ```sh
  wpctl set-volume -l 1.0 @DEFAULT_AUDIO_SINK@ 5%+
  wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%-
  wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle
  ```
- **Trash / USB CLI checks:**
  ```sh
  gio trash <file>
  udisksctl mount -b /dev/sdX1
  ```
